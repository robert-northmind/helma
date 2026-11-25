import json
import threading
from http.server import BaseHTTPRequestHandler, HTTPServer

from gpi_service import otlp, powerlog

ENV = {
    "OTEL_EXPORTER_OTLP_ENDPOINT": "https://otlp.example.test/otlp/",
    "OTEL_EXPORTER_OTLP_HEADERS": "Authorization=Basic%20abc%3D,X-Extra=1",
    "OTEL_RESOURCE_ATTRIBUTES": "service.namespace=gpi-player,deployment.environment=home",
    "GPI_RELEASE": "20261125-120000-abc1234",
}


def test_settings_from_the_environment():
    assert otlp.metrics_endpoint(ENV) == "https://otlp.example.test/otlp/v1/metrics"
    assert otlp.metrics_endpoint({**ENV, "OTEL_EXPORTER_OTLP_METRICS_ENDPOINT": "http://m/x"}) == "http://m/x"
    assert otlp.metrics_headers(ENV) == {"Authorization": "Basic abc=", "X-Extra": "1"}
    res = otlp.resource("gpi-powerlog", ENV)
    assert res["service.name"] == "gpi-powerlog"
    assert res["service.version"] == "20261125-120000-abc1234"
    assert res["service.namespace"] == "gpi-player"
    assert otlp.resource("x", {**ENV, "OTEL_SERVICE_NAME": "other"})["service.name"] == "other"


def test_powerlog_sample_as_gauges():
    fields = {"uv": 0, "thr": "0x50005", "temp_c": 51.5, "arm_mhz": 1000, "cpu_pct": 12.5,
              "mem_mb": 200, "wifi": "up", "wifi_dbm": -61.0, "vol": 70.0, "mpd": "play",
              "core_v": 1.2, "load1": 0.4}
    got = {(name, tuple(attrs.items())): value for name, _, value, attrs in powerlog.gauges(fields)}
    assert got[("gpi.power.throttled_flags", ())] == 0x50005
    assert got[("gpi.power.undervoltage_occurred", ())] == 1
    assert got[("gpi.cpu.utilization", ())] == 0.125
    assert got[("gpi.memory.available", ())] == 200 * 1024 * 1024
    assert got[("gpi.wifi.up", ())] == 1
    assert got[("gpi.player.state", (("state", "play"),))] == 1
    assert got[("gpi.player.state", (("state", "stop"),))] == 0


def test_sender_posts_otlp_json():
    received = []

    class Collector(BaseHTTPRequestHandler):
        def do_POST(self):
            body = self.rfile.read(int(self.headers["Content-Length"]))
            received.append((self.path, self.headers["Authorization"], json.loads(body)))
            self.send_response(200)
            self.end_headers()

        def log_message(self, *args):
            pass

    server = HTTPServer(("127.0.0.1", 0), Collector)
    thread = threading.Thread(target=server.handle_request, daemon=True)
    thread.start()
    env = {**ENV, "OTEL_EXPORTER_OTLP_ENDPOINT": f"http://127.0.0.1:{server.server_port}/otlp"}
    sender = otlp.MetricSender("gpi-powerlog", "test", env)
    sender.send([("gpi.soc.temperature", "Cel", 51.5, {}), ("gpi.wifi.signal", "dBm", None, {})])
    thread.join(5)
    sender.close()
    server.server_close()

    path, auth, body = received[0]
    assert path == "/otlp/v1/metrics" and auth == "Basic abc="
    resource = {a["key"]: a["value"]["stringValue"] for a in body["resourceMetrics"][0]["resource"]["attributes"]}
    assert resource["service.name"] == "gpi-powerlog"
    metrics = body["resourceMetrics"][0]["scopeMetrics"][0]["metrics"]
    # None values aren't sent.
    assert [(m["name"], m["unit"], m["gauge"]["dataPoints"][0]["asDouble"]) for m in metrics] == [
        ("gpi.soc.temperature", "Cel", 51.5)
    ]
