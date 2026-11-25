"""Telemetry: traces, metrics and logs over OTLP/HTTP, when configured.

On only when OTEL_EXPORTER_OTLP_ENDPOINT is set; on the device the units
read it from /var/lib/gpi/otel.env (config/otel.env.example). The standard
OTEL_* variables configure the export (endpoint, headers, protocol,
intervals, OTEL_RESOURCE_ATTRIBUTES); service.version is GPI_RELEASE, the
release's version, e.g. 0.1.0+42 (/opt/gpi/current/release.env, written by deploy.sh).

The SDK is loaded only then, from service/vendor (scripts/vendor_service.sh)
appended to sys.path, so apt's packages win where both have one. It starts
once the clock has synced this boot (status.clock_synced): before that the
Pi's time is wrong and so would every timestamp be. Until it starts, and
when it's off, everything here does nothing.

What is sent: a span per HTTP request (route template, method, status;
no query strings or bodies) on the UI's API and the upload site, a span per
UI command over the WebSocket, library scans; metrics for scans, the
library's size, uploads and playback errors; and the service's log
records (INFO and up; they can hold item ids and file names). A
`traceparent` from the UI (header, or field of a WebSocket command) makes
the span part of the UI's trace.

Nothing is kept on disk: while offline, the SDK's queues hold up to 2048
spans and log records, and then drop.
"""

import asyncio
import logging
import sys
import time
import warnings
from collections.abc import Callable, Iterator
from contextlib import contextmanager
from pathlib import Path

from aiohttp import web

from .otlp import configured, resource_attributes

log = logging.getLogger(__name__)

VENDOR = Path(__file__).resolve().parent.parent / "vendor"



class Telemetry:
    """The service's telemetry; a no-op until start()."""

    def __init__(self):
        self._tracer = None
        self._meter = None
        self._instruments: dict[str, object] = {}
        self._providers: list = []
        self._handler: logging.Handler | None = None
        self._otel = None  # opentelemetry modules, once started

    @property
    def active(self) -> bool:
        return self._tracer is not None

    @contextmanager
    def span(
        self,
        name: str,
        attributes: dict | None = None,
        traceparent: str | None = None,
        exceptions_fail: bool = True,
        server: bool = False,
    ) -> Iterator[object]:
        """A span around the block, a child of the current one or of
        `traceparent`. Yields the span (None when off). An exception out of
        the block marks it failed unless `exceptions_fail` is false (HTTP
        answers are exceptions in aiohttp). `server`: the span answers a
        request (HTTP, a UI command), which Tempo's service graph and span
        metrics count."""
        if self._tracer is None:
            yield None
            return
        context = None
        if traceparent:
            context = self._otel.propagate.extract({"traceparent": traceparent})
        with self._tracer.start_as_current_span(
            name,
            context=context,
            attributes=attributes,
            record_exception=exceptions_fail,
            set_status_on_exception=exceptions_fail,
            kind=self._otel.SpanKind.SERVER if server else self._otel.SpanKind.INTERNAL,
        ) as span:
            yield span

    def fail(self, span, description: str | None = None):
        if span is not None:
            span.set_status(self._otel.Status(self._otel.StatusCode.ERROR, description))

    def count(self, name: str, value: float = 1, attributes: dict | None = None, unit: str = "1", description: str = ""):
        if self._meter is not None:
            self._instrument("counter", name, unit, description).add(value, attributes)

    def record(self, name: str, value: float, attributes: dict | None = None, unit: str = "s", description: str = ""):
        """A histogram value (durations, sizes)."""
        if self._meter is not None:
            self._instrument("histogram", name, unit, description).record(value, attributes)

    def gauge(self, name: str, value: float, attributes: dict | None = None, unit: str = "1", description: str = ""):
        """The current value of something (last one set wins)."""
        if self._meter is not None:
            self._instrument("gauge", name, unit, description).set(value, attributes)

    def _instrument(self, kind: str, name: str, unit: str, description: str):
        inst = self._instruments.get(name)
        if inst is None:
            create = {
                "counter": self._meter.create_counter,
                "histogram": self._meter.create_histogram,
                "gauge": self._meter.create_gauge,
            }[kind]
            inst = self._instruments[name] = create(name, unit=unit, description=description)
        return inst

    def start(self, service_name: str, *, span_exporter=None, metric_reader=None, log_exporter=None):
        """Load the SDK and start exporting. Blocking (imports): run it in a
        thread. The exporters are for tests; default OTLP/HTTP."""
        if str(VENDOR) not in sys.path and VENDOR.is_dir():
            sys.path.append(str(VENDOR))
        started = time.monotonic()
        import opentelemetry.propagate as propagate
        from opentelemetry import metrics, trace
        from opentelemetry._logs import set_logger_provider
        from opentelemetry.sdk._logs import LoggerProvider, LoggingHandler
        from opentelemetry.sdk._logs.export import BatchLogRecordProcessor
        from opentelemetry.sdk.metrics import MeterProvider
        from opentelemetry.sdk.metrics.export import PeriodicExportingMetricReader
        from opentelemetry.sdk.resources import Resource
        from opentelemetry.sdk.trace import TracerProvider
        from opentelemetry.sdk.trace.export import BatchSpanProcessor
        from opentelemetry.trace import SpanKind, Status, StatusCode

        if span_exporter is None:
            from opentelemetry.exporter.otlp.proto.http._log_exporter import OTLPLogExporter
            from opentelemetry.exporter.otlp.proto.http.metric_exporter import OTLPMetricExporter
            from opentelemetry.exporter.otlp.proto.http.trace_exporter import OTLPSpanExporter

            span_exporter = OTLPSpanExporter()
            metric_reader = PeriodicExportingMetricReader(OTLPMetricExporter())
            log_exporter = OTLPLogExporter()
        # Failed exports while offline: one line when it gives up, not one
        # per retry.
        for name in ("opentelemetry", "urllib3"):
            logging.getLogger(name).setLevel(logging.ERROR)

        resource = Resource.create(resource_attributes(service_name))
        tracer_provider = TracerProvider(resource=resource)
        tracer_provider.add_span_processor(BatchSpanProcessor(span_exporter))
        meter_provider = MeterProvider(resource=resource, metric_readers=[metric_reader])
        logger_provider = LoggerProvider(resource=resource)
        logger_provider.add_log_record_processor(BatchLogRecordProcessor(log_exporter))
        trace.set_tracer_provider(tracer_provider)
        metrics.set_meter_provider(meter_provider)
        set_logger_provider(logger_provider)

        self._otel = type("Otel", (), {})()
        self._otel.propagate = propagate
        self._otel.Status = Status
        self._otel.StatusCode = StatusCode
        self._otel.SpanKind = SpanKind
        self._providers = [tracer_provider, meter_provider, logger_provider]
        # Deprecated for opentelemetry-instrumentation-logging, which would
        # bring more packages; this one does what's needed (version pinned).
        with warnings.catch_warnings():
            warnings.simplefilter("ignore", DeprecationWarning)
            self._handler = LoggingHandler(level=logging.INFO, logger_provider=logger_provider)
        logging.getLogger().addHandler(self._handler)
        self._meter = metrics.get_meter("gpi_service")
        self._tracer = trace.get_tracer("gpi_service")
        log.info("telemetry on (%.1f s to load)", time.monotonic() - started)

    def shutdown(self):
        """Send what's queued (briefly) and stop."""
        if self._handler is not None:
            logging.getLogger().removeHandler(self._handler)
            self._handler = None
        self._tracer = None
        self._meter = None
        for provider in self._providers:
            try:
                if hasattr(provider, "force_flush"):
                    provider.force_flush(2000)
                provider.shutdown()
            except Exception:  # shutting down: nothing left to do about it
                pass
        self._providers = []


TELEMETRY = Telemetry()


async def start_when_clock_set(service_name: str, clock_synced: Callable[[], bool], every: float = 10.0):
    """Start TELEMETRY once the clock has synced (never, if it doesn't)."""
    if not configured():
        return
    while not clock_synced():
        await asyncio.sleep(every)
    try:
        await asyncio.to_thread(TELEMETRY.start, service_name)
    except Exception:  # missing vendor/ or a bad setting: run without it
        log.exception("telemetry failed to start")


@web.middleware
async def trace_requests(request: web.Request, handler):
    """A span per HTTP request (not WebSockets: one lives for hours)."""
    if not TELEMETRY.active or request.headers.get("Upgrade", "").lower() == "websocket":
        return await handler(request)
    resource = request.match_info.route.resource
    route = resource.canonical if resource is not None else "unmatched"
    attributes = {"http.request.method": request.method, "http.route": route}
    name = f"{request.method} {route}"
    with TELEMETRY.span(name, attributes, request.headers.get("traceparent"), exceptions_fail=False, server=True) as span:
        status = 500
        try:
            response = await handler(request)
            status = response.status
            return response
        except web.HTTPException as err:  # also redirects and 4xx answers
            status = err.status
            raise
        finally:
            span.set_attribute("http.response.status_code", status)
            if status >= 500:
                TELEMETRY.fail(span, f"HTTP {status}")
