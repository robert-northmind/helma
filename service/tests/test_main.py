import os
import socket
import subprocess
import sys
import time
from pathlib import Path

SERVICE = Path(__file__).resolve().parent.parent


def _free_port() -> int:
    with socket.socket() as s:
        s.bind(("127.0.0.1", 0))
        return s.getsockname()[1]


def test_service_keeps_running(tmp_path):
    """The whole service, without MPD (it retries for 30 s) or telemetry:
    tasks that finish early, like starting telemetry, mustn't stop it."""
    env = {k: v for k, v in os.environ.items() if not k.startswith("OTEL_")}
    proc = subprocess.Popen(
        [sys.executable, "-m", "gpi_service", "--data", str(tmp_path), "--no-pad",
         "--port", str(_free_port()), "--upload-port", "0", "--mpd-port", str(_free_port())],
        cwd=SERVICE, env=env, stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
    )
    try:
        time.sleep(3)
        assert proc.poll() is None, proc.stdout.read().decode()
    finally:
        proc.terminate()
        proc.wait(10)
