"""Device info for Settings → Device info: what a parent might want to check.

Read on request only (the screen asks every few seconds while it is open);
each field is null where it can't be read, e.g. on the Mac. Commands that
hang are killed after 2 s, so an answer always comes.

    storageFree, storageTotal   bytes on the data partition (the library's)
    memoryFree, memoryTotal     bytes; free is MemAvailable
    temperature                 SoC, °C
    power                       "ok" | "low" (under-voltage now) |
                                "wasLow" (under-voltage since boot)
    wifiConnected               whether Wi-Fi is connected; null when
                                NetworkManager didn't answer (unknown)
    wifi                        the network's name (SSID), or null
    address                     IPv4 address on wlan0, or null
    uptime                      seconds since boot
    version                     the release's version (GPI_RELEASE), e.g.
                                0.1.0+42
"""

import asyncio
import os
import shutil
from pathlib import Path

_MEMINFO = Path("/proc/meminfo")
_TEMP = Path("/sys/class/thermal/thermal_zone0/temp")
_UPTIME = Path("/proc/uptime")

# vcgencmd get_throttled bits.
_UNDER_VOLTAGE_NOW = 1 << 0
_UNDER_VOLTAGE_SINCE_BOOT = 1 << 16


def _read(path: Path) -> str | None:
    try:
        return path.read_text()
    except OSError:
        return None


def storage(path: Path) -> tuple[int | None, int | None]:
    try:
        usage = shutil.disk_usage(path)
    except OSError:
        return None, None
    return usage.free, usage.total


def memory(meminfo: Path = _MEMINFO) -> tuple[int | None, int | None]:
    values = {}
    for line in (_read(meminfo) or "").splitlines():
        key, _, rest = line.partition(":")
        parts = rest.split()
        if parts and parts[0].isdigit():
            values[key] = int(parts[0]) * 1024  # kB
    return values.get("MemAvailable"), values.get("MemTotal")


def temperature(path: Path = _TEMP) -> float | None:
    try:
        return round(int((_read(path) or "").strip()) / 1000, 1)
    except ValueError:
        return None


def uptime(path: Path = _UPTIME) -> int | None:
    try:
        return int(float((_read(path) or "").split()[0]))
    except (IndexError, ValueError):
        return None


def power(throttled: str | None) -> str | None:
    """From `vcgencmd get_throttled` output ("throttled=0x50005")."""
    try:
        flags = int((throttled or "").strip().partition("=")[2], 16)
    except ValueError:
        return None
    if flags & _UNDER_VOLTAGE_NOW:
        return "low"
    if flags & _UNDER_VOLTAGE_SINCE_BOOT:
        return "wasLow"
    return "ok"


async def _run(*args: str, timeout: float = 2) -> str | None:
    """Output of a command, or None if it fails, is missing or takes longer
    than `timeout` seconds (then it is killed)."""
    try:
        proc = await asyncio.create_subprocess_exec(
            *args,
            stdout=asyncio.subprocess.PIPE,
            stderr=asyncio.subprocess.DEVNULL,
            env={**os.environ, "LC_ALL": "C"},
        )
    except OSError:
        return None
    try:
        out, _ = await asyncio.wait_for(proc.communicate(), timeout)
    except TimeoutError:
        proc.kill()
        await proc.wait()
        return None
    return out.decode(errors="replace") if proc.returncode == 0 else None


def ssid(wifi_list: str | None) -> str | None:
    """The network in use from `nmcli -t -f IN-USE,SSID device wifi list`
    (`*:<ssid>`; colons in the name come escaped as `\\:`)."""
    for line in (wifi_list or "").splitlines():
        if line.startswith("*:"):
            return line[2:].replace("\\:", ":").replace("\\\\", "\\") or None
    return None


def address(device_show: str | None) -> str | None:
    """From `nmcli -t -f IP4.ADDRESS device show wlan0`
    (`IP4.ADDRESS[1]:192.168.1.5/24`)."""
    for line in (device_show or "").splitlines():
        key, _, value = line.partition(":")
        if key.startswith("IP4.ADDRESS") and value:
            return value.partition("/")[0]
    return None


async def info(data: Path, run=_run) -> dict:
    storage_free, storage_total = storage(data)
    memory_free, memory_total = memory()
    throttled, wifi_list, device_show = await asyncio.gather(
        run("vcgencmd", "get_throttled"),
        run("nmcli", "-t", "-f", "IN-USE,SSID", "device", "wifi", "list", "--rescan", "no"),
        run("nmcli", "-t", "-f", "IP4.ADDRESS", "device", "show", "wlan0"),
    )
    return {
        "storageFree": storage_free,
        "storageTotal": storage_total,
        "memoryFree": memory_free,
        "memoryTotal": memory_total,
        "temperature": temperature(),
        "power": power(throttled),
        "wifiConnected": None if wifi_list is None else ssid(wifi_list) is not None,
        "wifi": ssid(wifi_list),
        "address": address(device_show),
        "uptime": uptime(),
        "version": os.environ.get("GPI_RELEASE") or None,
    }
