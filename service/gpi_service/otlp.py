"""OTLP settings from the standard OTEL_* environment, and a small OTLP/JSON
metrics sender that needs only the standard library.

The device service uses the OpenTelemetry SDK (telemetry.py); powerlog uses
MetricSender, so the power log stays a small process that a crash or a slow
network can't hold up: sends run on their own thread, at most one waits,
and a failed send is dropped (the JSONL file stays the full record).
"""

import json
import os
import queue
import socket
import sys
import threading
import time
import urllib.error
import urllib.request
from collections.abc import Mapping
from pathlib import Path
from urllib.parse import unquote


def configured(env: Mapping[str, str] = os.environ) -> bool:
    """Telemetry is on: an OTLP endpoint is set and the SDK isn't disabled."""
    return bool(env.get("OTEL_EXPORTER_OTLP_ENDPOINT", "").strip()) and env.get(
        "OTEL_SDK_DISABLED", ""
    ).strip().lower() != "true"


def _pairs(text: str) -> dict[str, str]:
    """`k=v,k2=v2` with URL-encoded values (OTEL_*_HEADERS, OTEL_RESOURCE_ATTRIBUTES)."""
    out = {}
    for part in text.split(","):
        key, sep, value = part.partition("=")
        if sep and key.strip():
            out[unquote(key.strip())] = unquote(value.strip())
    return out


def device_model(path: Path = Path("/proc/device-tree/model")) -> str | None:
    """"Raspberry Pi Zero 2 W Rev 1.0", or None off a board."""
    try:
        return path.read_bytes().split(b"\0")[0].decode().strip() or None
    except OSError:
        return None


def resource_attributes(service_name: str, env: Mapping[str, str] = os.environ) -> dict[str, str]:
    """service.name, service.version (GPI_RELEASE), host and device.
    OTEL_SERVICE_NAME and OTEL_RESOURCE_ATTRIBUTES win (the SDK merges them
    in itself; resource() here does it for MetricSender)."""
    attrs = {
        "service.name": service_name,
        "service.version": env.get("GPI_RELEASE") or "dev",
        "host.name": socket.gethostname(),
        "os.type": sys.platform,
    }
    model = device_model()
    if model:
        attrs["device.model.name"] = model
        attrs["device.manufacturer"] = "Raspberry Pi" if model.startswith("Raspberry Pi") else model.split()[0]
    return attrs


def resource(service_name: str, env: Mapping[str, str] = os.environ) -> dict[str, str]:
    attrs = {**resource_attributes(service_name, env), **_pairs(env.get("OTEL_RESOURCE_ATTRIBUTES", ""))}
    if env.get("OTEL_SERVICE_NAME"):
        attrs["service.name"] = env["OTEL_SERVICE_NAME"]
    return attrs


def metrics_endpoint(env: Mapping[str, str] = os.environ) -> str:
    """OTEL_EXPORTER_OTLP_METRICS_ENDPOINT as is, else
    OTEL_EXPORTER_OTLP_ENDPOINT + /v1/metrics."""
    own = env.get("OTEL_EXPORTER_OTLP_METRICS_ENDPOINT", "").strip()
    if own:
        return own
    return env.get("OTEL_EXPORTER_OTLP_ENDPOINT", "").strip().rstrip("/") + "/v1/metrics"


def metrics_headers(env: Mapping[str, str] = os.environ) -> dict[str, str]:
    return {
        **_pairs(env.get("OTEL_EXPORTER_OTLP_HEADERS", "")),
        **_pairs(env.get("OTEL_EXPORTER_OTLP_METRICS_HEADERS", "")),
    }


def _value(key: str, value) -> dict:
    if isinstance(value, bool):
        return {"key": key, "value": {"boolValue": value}}
    if isinstance(value, int):
        return {"key": key, "value": {"intValue": str(value)}}
    if isinstance(value, float):
        return {"key": key, "value": {"doubleValue": value}}
    return {"key": key, "value": {"stringValue": str(value)}}


def gauges_payload(
    resource_attrs: Mapping[str, str],
    gauges: list[tuple[str, str, float, Mapping[str, str]]],
    scope: str,
    time_ns: int,
) -> dict:
    """An OTLP/JSON ExportMetricsServiceRequest of gauges: (name, unit,
    value, attributes)."""
    metrics: dict[tuple[str, str], list] = {}
    for name, unit, value, attrs in gauges:
        point = {
            "timeUnixNano": str(time_ns),
            "asDouble": float(value),
            "attributes": [_value(k, v) for k, v in attrs.items()],
        }
        metrics.setdefault((name, unit), []).append(point)
    return {
        "resourceMetrics": [
            {
                "resource": {"attributes": [_value(k, v) for k, v in resource_attrs.items()]},
                "scopeMetrics": [
                    {
                        "scope": {"name": scope},
                        "metrics": [
                            {"name": name, "unit": unit, "gauge": {"dataPoints": points}}
                            for (name, unit), points in metrics.items()
                        ],
                    }
                ],
            }
        ]
    }


class MetricSender:
    """Sends gauges as OTLP/JSON on a thread of its own. send() never
    blocks: with one send waiting already, the new one is dropped."""

    def __init__(self, service_name: str, scope: str, env: Mapping[str, str] = os.environ, timeout: float = 10):
        self.url = metrics_endpoint(env)
        self.headers = {**metrics_headers(env), "Content-Type": "application/json"}
        self.resource = resource(service_name, env)
        self.scope = scope
        self.timeout = timeout
        self.failures = 0
        self._queue: queue.Queue[bytes | None] = queue.Queue(maxsize=1)
        self._thread = threading.Thread(target=self._run, name="otlp-metrics", daemon=True)
        self._thread.start()

    def send(self, gauges: list[tuple[str, str, float, Mapping[str, str]]]):
        gauges = [g for g in gauges if g[2] is not None]
        if not gauges:
            return
        body = json.dumps(gauges_payload(self.resource, gauges, self.scope, time.time_ns())).encode()
        try:
            self._queue.put_nowait(body)
        except queue.Full:
            pass

    def close(self):
        try:
            self._queue.put_nowait(None)
        except queue.Full:
            pass

    def _run(self):
        while (body := self._queue.get()) is not None:
            request = urllib.request.Request(self.url, data=body, headers=self.headers, method="POST")
            try:
                with urllib.request.urlopen(request, timeout=self.timeout) as response:
                    response.read()
                if self.failures:
                    print(f"otlp: sending again after {self.failures} failed", file=sys.stderr)
                self.failures = 0
            except (OSError, urllib.error.URLError) as err:
                if self.failures == 0:
                    print(f"otlp: send failed: {err}", file=sys.stderr)
                self.failures += 1
