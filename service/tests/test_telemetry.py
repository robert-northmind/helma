"""Telemetry with the SDK loaded and in-memory exporters (skipped without
the SDK: uv pip install opentelemetry-sdk)."""

import asyncio
import logging

import pytest

pytest.importorskip("opentelemetry.sdk")

from opentelemetry.sdk._logs.export import InMemoryLogRecordExporter
from opentelemetry.sdk.metrics.export import InMemoryMetricReader
from opentelemetry.sdk.trace.export.in_memory_span_exporter import InMemorySpanExporter
from opentelemetry.trace import SpanKind, StatusCode

from gpi_service import otlp
from gpi_service.telemetry import TELEMETRY

from .test_service import _until, env  # noqa: F401  (fixture)

UI_TRACE = "4bf92f3577b34da6a3ce929d0e0e4736"
UI_PARENT = f"00-{UI_TRACE}-00f067aa0ba902b7-01"

_spans = InMemorySpanExporter()
_metrics = InMemoryMetricReader()
_logs = InMemoryLogRecordExporter()


@pytest.fixture(scope="module", autouse=True)
def sdk():
    # Global providers can be set once per process: one start for the module.
    TELEMETRY.start("gpi-service-test", span_exporter=_spans, metric_reader=_metrics, log_exporter=_logs)
    yield
    TELEMETRY.shutdown()


@pytest.fixture(autouse=True)
def clear():
    _spans.clear()


def _flush():
    for provider in TELEMETRY._providers:
        if hasattr(provider, "force_flush"):
            provider.force_flush()


async def test_http_spans_use_route_templates_and_join_the_ui_trace(env):  # noqa: F811
    *_, client, _, _ = env
    await client.get("/api/items/Fox/tracks", headers={"traceparent": UI_PARENT})
    await client.get("/api/items/nope/tracks")
    _flush()
    spans = {s.attributes["http.response.status_code"]: s for s in _spans.get_finished_spans()}
    ok, missing = spans[200], spans[404]
    assert ok.name == "GET /api/items/{id}/tracks"
    assert ok.kind == SpanKind.SERVER
    assert ok.attributes["http.route"] == "/api/items/{id}/tracks"
    assert format(ok.context.trace_id, "032x") == UI_TRACE
    assert format(ok.parent.span_id, "016x") == "00f067aa0ba902b7"
    # A 404 is an answer, not a failure of the service.
    assert missing.status.status_code != StatusCode.ERROR
    assert missing.context.trace_id != ok.context.trace_id


async def test_ui_commands_are_spans_and_websockets_are_not(env):  # noqa: F811
    mpd, *_, client, _, _ = env
    ws = await client.ws_connect("/api/ws")
    await ws.send_json({"type": "play", "itemId": "Fox", "traceparent": UI_PARENT})
    await _until(lambda: mpd.state == "play")
    await ws.close()
    await asyncio.sleep(0.05)
    _flush()
    spans = _spans.get_finished_spans()
    assert [s.name for s in spans] == ["ui play"]
    assert format(spans[0].context.trace_id, "032x") == UI_TRACE


async def test_metrics_and_logs():
    TELEMETRY.count("gpi.playback.errors")
    TELEMETRY.gauge("gpi.library.items", 3, {"kind": "album"})
    logger = logging.getLogger("gpi_service.test")
    logger.setLevel(logging.INFO)  # the service sets INFO; pytest leaves WARNING
    logger.info("hello telemetry")
    _flush()
    names = {
        m.name
        for rm in _metrics.get_metrics_data().resource_metrics
        for sm in rm.scope_metrics
        for m in sm.metrics
    }
    assert {"gpi.playback.errors", "gpi.library.items"} <= names
    bodies = [r.log_record.body for r in _logs.get_finished_logs()]
    assert "hello telemetry" in bodies


def test_resource_attributes():
    attrs = otlp.resource_attributes("gpi-service", {"GPI_RELEASE": "20261125-1200-abc1234"})
    assert attrs["service.name"] == "gpi-service"
    assert attrs["service.version"] == "20261125-1200-abc1234"


def test_configured():
    assert not otlp.configured({})
    assert otlp.configured({"OTEL_EXPORTER_OTLP_ENDPOINT": "https://example.test/otlp"})
    assert not otlp.configured(
        {"OTEL_EXPORTER_OTLP_ENDPOINT": "https://example.test/otlp", "OTEL_SDK_DISABLED": "true"}
    )
