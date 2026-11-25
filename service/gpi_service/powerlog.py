"""Power log: what the Pi sees about its power, kept on the data partition.

The case gives the Pi no battery level or charging state
(docs/poc/battery-results.md). This log records what is readable, so the
end of a run on battery can be examined after the power cut: whether the
under-voltage flag or throttling showed up first, and how long before.

    python3 -m gpi_service.powerlog --dir /var/lib/gpi/powerlog

One JSON object per line, one file per boot (0001.jsonl, 0002.jsonl, ...,
newest KEEP kept). Every line is fsynced, so a power cut loses at most the
line being written.

    {"ev": "start", "boot": ..., "prev": "clean"|"cut"|"none", ...}
        prev: whether the previous boot's log ended with a stop line
    {"ev": "sample", ...}   every SAMPLE_S seconds
    {"ev": "change", ...}   at once when the under-voltage alarm or the
                            throttled flags change (checked every few seconds)
    {"ev": "stop", ...}     on SIGTERM (shutdown); missing after a power cut

With telemetry configured (OTEL_EXPORTER_OTLP_ENDPOINT, see
config/otel.env.example), each sample and change also goes out as OTLP
gauges (gpi.power.*, gpi.soc.*, ...; see gauges()), once the clock has
synced; a send that fails is dropped. The file stays the full record.

Sample fields: t (seconds since boot), wall (UTC; wrong offline until
sync is true), uv (hwmon under-voltage alarm), thr (vcgencmd get_throttled),
arm_mhz, temp_c, core_v, load1, cpu_pct, mem_mb (available), mpd (play,
pause, stop or null), vol, wifi (operstate), wifi_dbm. Screen sleep and
shutdown reasons are in the journal (gpi-service logs "screen on/off").
"""

import argparse
import json
import os
import signal
import socket
import subprocess
import sys
import threading
import time
from datetime import datetime, timezone
from pathlib import Path

from . import otlp

SAMPLE_S = 30
UV_CHECK_S = 2  # sysfs read, cheap
THR_CHECK_S = 6  # vcgencmd call, about 4 ms
KEEP = 60

UV_ALARM = Path("/sys/devices/platform/soc/soc:firmware/raspberrypi-hwmon/hwmon")
TEMP = Path("/sys/class/thermal/thermal_zone0/temp")
SYNCED = Path("/run/systemd/timesync/synchronized")


def _read(path: Path) -> str | None:
    try:
        return path.read_text().strip()
    except OSError:
        return None


def _uv_alarm_path() -> Path | None:
    for p in UV_ALARM.glob("hwmon*/in0_lcrit_alarm"):
        return p
    return None


def _uv(path: Path | None) -> int | None:
    value = _read(path) if path else None
    return int(value) if value and value.isdigit() else None


def _vcgencmd(*args: str) -> str | None:
    try:
        out = subprocess.run(["vcgencmd", *args], capture_output=True, text=True, timeout=2)
    except (OSError, subprocess.TimeoutExpired):
        return None
    if out.returncode != 0:
        return None
    return out.stdout.strip().partition("=")[2] or None


def _number(text: str | None, strip: str = "") -> float | None:
    try:
        return float(text.rstrip(strip)) if text else None
    except ValueError:
        return None


def _mpd_status() -> dict:
    try:
        with socket.create_connection(("127.0.0.1", 6600), timeout=1) as s:
            f = s.makefile("rwb")
            f.readline()  # greeting
            f.write(b"status\n")
            f.flush()
            status = {}
            for line in f:
                line = line.decode(errors="replace").strip()
                if line == "OK" or line.startswith("ACK"):
                    break
                key, _, value = line.partition(": ")
                status[key] = value
    except OSError:
        return {"mpd": None, "vol": None}
    return {"mpd": status.get("state"), "vol": _number(status.get("volume"))}


def _wifi() -> dict:
    dbm = None
    for line in (_read(Path("/proc/net/wireless")) or "").splitlines():
        parts = line.split()
        if parts and parts[0] == "wlan0:":
            dbm = _number(parts[3], ".")
    return {"wifi": _read(Path("/sys/class/net/wlan0/operstate")), "wifi_dbm": dbm}


class CpuUsage:
    def __init__(self):
        self.last = self._times()

    @staticmethod
    def _times() -> tuple[int, int] | None:
        line = (_read(Path("/proc/stat")) or "").partition("\n")[0].split()
        if not line or line[0] != "cpu":
            return None
        values = [int(v) for v in line[1:]]
        return sum(values), values[3] + values[4]  # total, idle + iowait

    def percent(self) -> float | None:
        now, last = self._times(), self.last
        self.last = now
        if now is None or last is None or now[0] == last[0]:
            return None
        return round(100 * (1 - (now[1] - last[1]) / (now[0] - last[0])), 1)


def _mem_available_mb() -> int | None:
    for line in (_read(Path("/proc/meminfo")) or "").splitlines():
        if line.startswith("MemAvailable:"):
            return int(line.split()[1]) // 1024
    return None


def base() -> dict:
    return {
        "t": round(time.clock_gettime(time.CLOCK_BOOTTIME), 1),
        "wall": datetime.now(timezone.utc).isoformat(timespec="seconds"),
        "sync": SYNCED.exists(),
    }


def sample(cpu: CpuUsage, uv: int | None, thr: str | None) -> dict:
    arm = _number(_vcgencmd("measure_clock", "arm"))
    temp = _number(_read(TEMP))
    load = (_read(Path("/proc/loadavg")) or "").split()
    return {
        **base(),
        "uv": uv,
        "thr": thr,
        "arm_mhz": round(arm / 1e6) if arm else None,
        "temp_c": round(temp / 1000, 1) if temp is not None else None,
        "core_v": _number(_vcgencmd("measure_volts", "core"), "V"),
        "load1": _number(load[0]) if load else None,
        "cpu_pct": cpu.percent(),
        "mem_mb": _mem_available_mb(),
        **_mpd_status(),
        **_wifi(),
    }


def _flags(thr: str | None) -> int | None:
    try:
        return int(thr, 16) if thr else None
    except ValueError:
        return None


def gauges(fields: dict) -> list[tuple[str, str, float | None, dict]]:
    """A sample as OTLP gauges: (name, unit, value, attributes). Units in
    braces are counts or states: Prometheus names get no unit suffix."""
    flags = _flags(fields.get("thr"))
    mpd = fields.get("mpd")
    wifi = fields.get("wifi")
    cpu = fields.get("cpu_pct")
    mem = fields.get("mem_mb")
    out = [
        ("gpi.power.undervoltage", "{state}", fields.get("uv"), {}),
        # vcgencmd get_throttled bits: 0 under-voltage, 1 ARM frequency
        # capped, 2 throttled, 3 soft temperature limit; +16: has occurred.
        ("gpi.power.throttled_flags", "{flags}", flags, {}),
        ("gpi.power.undervoltage_occurred", "{state}", None if flags is None else (flags >> 16) & 1, {}),
        ("gpi.soc.temperature", "Cel", fields.get("temp_c"), {}),
        ("gpi.soc.core_voltage", "V", fields.get("core_v"), {}),
        ("gpi.cpu.frequency", "MHz", fields.get("arm_mhz"), {}),
        ("gpi.cpu.utilization", "1", None if cpu is None else cpu / 100, {}),
        ("gpi.cpu.load_1m", "{thread}", fields.get("load1"), {}),
        ("gpi.memory.available", "By", None if mem is None else mem * 1024 * 1024, {}),
        ("gpi.wifi.up", "{state}", None if wifi is None else int(wifi == "up"), {}),
        ("gpi.wifi.signal", "dBm", fields.get("wifi_dbm"), {}),
        ("gpi.player.volume", "%", fields.get("vol"), {}),
    ]
    if mpd is not None:
        out += [("gpi.player.state", "{state}", int(mpd == state), {"state": state}) for state in ("play", "pause", "stop")]
    return out


class Metrics:
    """Sends samples once telemetry is configured and the clock is set."""

    def __init__(self, env=os.environ):
        self.sender = otlp.MetricSender("gpi-powerlog", "gpi_service.powerlog", env) if otlp.configured(env) else None

    def send(self, fields: dict):
        if self.sender is not None and SYNCED.exists():
            self.sender.send(gauges(fields))

    def close(self):
        if self.sender is not None:
            self.sender.close()


def previous_end(logs: list[Path]) -> str:
    """'clean' if the newest log ends with a stop line, 'cut' if not, 'none'."""
    if not logs:
        return "none"
    lines = logs[-1].read_bytes().splitlines()
    for line in reversed(lines):
        try:
            return "clean" if json.loads(line).get("ev") == "stop" else "cut"
        except ValueError:
            continue  # half-written line from a power cut
    return "cut"


def open_log(directory: Path) -> tuple[Path, str]:
    """Next numbered file; deletes the oldest beyond KEEP."""
    directory.mkdir(parents=True, exist_ok=True)
    logs = sorted(p for p in directory.glob("*.jsonl") if p.stem.isdigit())
    prev = previous_end(logs)
    number = int(logs[-1].stem) + 1 if logs else 1
    for old in logs[: max(0, len(logs) + 1 - KEEP)]:
        old.unlink()
    return directory / f"{number:04d}.jsonl", prev


class Log:
    def __init__(self, path: Path):
        self.file = open(path, "a", encoding="utf-8")
        fd = os.open(path.parent, os.O_RDONLY)
        try:
            os.fsync(fd)  # the new file's directory entry survives a cut
        finally:
            os.close(fd)

    def write(self, event: str, fields: dict):
        self.file.write(json.dumps({"ev": event, **fields}) + "\n")
        self.file.flush()
        os.fsync(self.file.fileno())


def run(directory: Path):
    path, prev = open_log(directory)
    log = Log(path)
    stop = threading.Event()
    signal.signal(signal.SIGTERM, lambda *_: stop.set())
    signal.signal(signal.SIGINT, lambda *_: stop.set())

    metrics = Metrics()
    uv_path = _uv_alarm_path()
    cpu = CpuUsage()
    uv = _uv(uv_path)
    thr = _vcgencmd("get_throttled")
    log.write("start", {**base(), "boot": _read(Path("/proc/sys/kernel/random/boot_id")),
                        "prev": prev, "uv": uv, "thr": thr})

    next_sample = next_thr = time.monotonic()
    while not stop.is_set():
        now = time.monotonic()
        changed = False
        if uv_path:
            new = _uv(uv_path)
            changed |= new != uv
            uv = new
        if now >= next_thr:
            next_thr = now + THR_CHECK_S
            new = _vcgencmd("get_throttled")
            changed |= new != thr
            thr = new
        if changed:
            fields = sample(cpu, uv, thr)
            log.write("change", fields)
            metrics.send(fields)
        if now >= next_sample:
            next_sample = now + SAMPLE_S
            fields = sample(cpu, uv, thr)
            log.write("sample", fields)
            metrics.send(fields)
        stop.wait(UV_CHECK_S)
    log.write("stop", {**base(), "uv": uv, "thr": thr})
    metrics.close()


def main():
    parser = argparse.ArgumentParser(description=__doc__.partition("\n")[0])
    parser.add_argument("--dir", required=True, type=Path)
    run(parser.parse_args().dir)


if __name__ == "__main__":
    sys.exit(main())
