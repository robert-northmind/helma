"""Status bar data: Wi-Fi state and signal, and whether the clock is set.

Checked every `every` seconds while the screen is on, and at once when it
wakes; a message goes out only when something changed. Nothing runs while
the screen sleeps. Wi-Fi comes from NetworkManager (`nmcli`), signal from
/proc/net/wireless.

The Pi has no clock battery and the root filesystem is read-only, so after
a boot without Wi-Fi the clock is wrong until NTP syncs: `clock` stays
false until systemd-timesyncd has synced once this boot.
"""

import asyncio
import logging
import os
from collections.abc import Awaitable, Callable
from pathlib import Path

log = logging.getLogger(__name__)

# NetworkManager device states (NM_DEVICE_STATE_*).
_DISCONNECTED = 30
_CONNECTED = 100

_SYNCED = Path("/run/systemd/timesync/synchronized")
_WIRELESS = Path("/proc/net/wireless")


async def nmcli(*args: str) -> str | None:
    """Output of `nmcli -t <args>`, or None if it fails or is missing."""
    try:
        proc = await asyncio.create_subprocess_exec(
            "nmcli",
            "-t",
            *args,
            stdout=asyncio.subprocess.PIPE,
            stderr=asyncio.subprocess.DEVNULL,
            env={**os.environ, "LC_ALL": "C"},
        )
        out, _ = await proc.communicate()
    except OSError:
        return None
    return out.decode() if proc.returncode == 0 else None


def clock_synced(synced: Path = _SYNCED) -> bool:
    """Whether systemd-timesyncd has synced the clock this boot. No systemd
    (dev machine): the clock is the host's, assume it's set."""
    return synced.exists() or not synced.parent.parent.exists()


def bars(dbm: float | None) -> int:
    """Signal level in dBm as 1–4 bars; 0 if unknown."""
    if dbm is None:
        return 0
    return 4 if dbm >= -55 else 3 if dbm >= -65 else 2 if dbm >= -75 else 1


class Status:
    def __init__(
        self,
        send: Callable[[dict], None],
        every: float = 10.0,
        run: Callable[..., Awaitable[str | None]] = nmcli,
        wireless: Path = _WIRELESS,
        synced: Path = _SYNCED,
        utc_offset: Callable[[], int | None] = lambda: None,
    ):
        self.send = send
        self.every = every
        self._nmcli = run
        self._wireless = wireless
        self._synced = synced
        # Minutes the clock is ahead of UTC in the zone picked; None: none
        # picked, the UI shows the system's local time (timezone.py).
        self._utc_offset = utc_offset
        self.wifi = "off"  # connected | searching | disconnected | off
        self.bars = 0
        self.clock = False
        self.audio = "speaker"  # or "bluetooth": set by audio.py's owner
        self._wake = asyncio.Event()
        self._sent = self.message()

    def message(self) -> dict:
        message = {"type": "status", "wifi": self.wifi, "bars": self.bars, "clock": self.clock, "audio": self.audio}
        offset = self._utc_offset()
        return message if offset is None else {**message, "utcOffset": offset}

    def set_audio(self, route: str):
        """Where the sound goes now (the status bar shows Bluetooth)."""
        if route != self.audio:
            self.audio = route
            self._sent = self.message()
            self.send(self._sent)

    def wake(self):
        """Check now (the screen came on)."""
        self._wake.set()

    async def run(self, active: Callable[[], bool]):
        while True:
            if active():
                try:
                    await self.check()
                except Exception:  # a status bar glitch mustn't stop the service
                    log.exception("status check failed")
            self._wake.clear()
            try:
                await asyncio.wait_for(self._wake.wait(), self.every)
            except TimeoutError:
                pass

    async def check(self):
        self.wifi, self.bars = await self._read_wifi()
        self.clock = self.clock or clock_synced(self._synced)
        # Against what went out last: the time zone changes from outside.
        message = self.message()
        if message != self._sent:
            self._sent = message
            log.info("status: wifi %s, %d bars, clock %s", self.wifi, self.bars, self.clock)
            self.send(message)

    async def _read_wifi(self) -> tuple[str, int]:
        out = await self._nmcli("-f", "GENERAL.STATE", "device", "show", "wlan0")
        try:
            state = int((out or "").partition(":")[2].split()[0])
        except (IndexError, ValueError):
            return "off", 0  # no NetworkManager or no wlan0
        if state == _CONNECTED:
            return "connected", max(bars(self._dbm()), 1)
        if state == _DISCONNECTED:
            # NetworkManager keeps scanning for saved networks it may join.
            saved = await self._nmcli("-f", "TYPE,AUTOCONNECT", "connection", "show") or ""
            return ("searching" if "802-11-wireless:yes" in saved else "disconnected"), 0
        if state < _DISCONNECTED:
            return "off", 0  # unmanaged or unavailable (radio off)
        return "searching", 0  # connecting, or failed and retrying

    def _dbm(self) -> float | None:
        try:
            for line in self._wireless.read_text().splitlines():
                parts = line.split()
                if parts and parts[0] == "wlan0:":
                    return float(parts[3].rstrip("."))
        except (OSError, IndexError, ValueError):
            pass
        return None
