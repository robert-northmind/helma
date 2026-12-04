"""Where the sound goes: the case's speaker (or its headphone jack, which
the case switches to by itself) or a Bluetooth device (bluetooth.py).

Bluetooth sound goes through the service's PulseAudio (gpi-pulse.service,
the one Spotify plays to): its Bluetooth module (system/pulse/gpi.pa) makes
a sink for a connected device, `bluez_sink.<address>.a2dp_sink`. While the
sound goes there, that sink is PulseAudio's default, and MPD's `Bluetooth`
output (system/mpd.conf), Spotify and the learning games' clips (speech.py)
all play to the default sink. The speaker stays as it was: MPD and the clips
open the sound card themselves, Spotify plays to the `speaker` sink.

Moving the sound pauses what plays first (Robert's choice: headphones that
connect or drop out never surprise anyone with sound from the other place),
then switches MPD's outputs and PulseAudio's default sink, and applies the
cap of the new place (store.volume_cap). While on Bluetooth, PulseAudio's
speaker sink is muted: when the device drops out, PulseAudio moves Spotify's
stream to the speaker by itself, a moment before the pause.

The sink's name holds the device's address: it is never logged.
"""

import asyncio
import logging
import os
from collections.abc import Awaitable, Callable

from .store import Store
from .telemetry import TELEMETRY

log = logging.getLogger(__name__)

PULSE_SERVER = "unix:/run/gpi-pulse/native"
SPEAKER_SINK = "speaker"
# PulseAudio makes the sink a moment after BlueZ's audio stream shows up:
# how often and how far apart to look for it.
SINK_ATTEMPTS = 10
SINK_EVERY_S = 0.5


async def run_pactl(*args: str) -> tuple[int, str]:
    """`pactl <args>` on the GPi's PulseAudio: (exit status, stdout)."""
    try:
        proc = await asyncio.create_subprocess_exec(
            "pactl",
            *args,
            stdout=asyncio.subprocess.PIPE,
            stderr=asyncio.subprocess.DEVNULL,
            env={**os.environ, "PULSE_SERVER": PULSE_SERVER, "LC_ALL": "C"},
        )
        out, _ = await proc.communicate()
    except OSError:
        return 127, ""
    return proc.returncode or 0, out.decode(errors="replace")


def bluetooth_sink(address: str) -> str:
    """PulseAudio's sink for the Bluetooth device at `address`."""
    return f"bluez_sink.{address.replace(':', '_')}.a2dp_sink"


class AudioRoute:
    def __init__(
        self,
        store: Store,
        players,
        changed: Callable[[str], None] = lambda route: None,
        pactl: Callable[..., Awaitable[tuple[int, str]]] = run_pactl,
        sleep: Callable[[float], Awaitable[None]] = asyncio.sleep,
    ):
        """players: players.Players. changed(route): the sound moved (the
        status bar shows it)."""
        self._store = store
        self._players = players
        self._changed = changed
        self._pactl = pactl
        self._sleep = sleep
        self._lock = asyncio.Lock()
        self._sink: str | None = None  # the Bluetooth sink, while the sound goes there

    @property
    def route(self) -> str:
        return self._store.audio_route

    async def settle(self):
        """Once Bluetooth has looked whether a device streams (at service
        start): PulseAudio plays where the sound goes, whatever it did
        before (the service restarted, or PulseAudio did)."""
        async with self._lock:
            if self._store.audio_route == "speaker":
                await self._to(SPEAKER_SINK)
        await self.ensure()

    async def settle_early(self):
        """At service start, before Bluetooth has looked: with no Bluetooth
        sink in PulseAudio there is nothing to keep, so PulseAudio plays to
        the speaker (unmuted) right away, however long Bluetooth takes."""
        async with self._lock:
            if self._store.audio_route == "speaker" and not any(
                s.startswith("bluez_sink.") for s in await self._sinks()
            ):
                await self._to(SPEAKER_SINK)

    async def set(self, route: str, address: str | None = None) -> str:
        """Moves the sound to "speaker" or "bluetooth" (the device at
        `address`), pausing what plays. Returns where it went: "speaker"
        when PulseAudio has no sink for the device."""
        async with self._lock:
            sink = bluetooth_sink(address or "") if route == "bluetooth" else SPEAKER_SINK
            if route == self._store.audio_route and sink == (self._sink or SPEAKER_SINK):
                return route
            if route == "bluetooth" and not await self._wait_for(sink):
                # Before pausing: this can take seconds, and a press of play
                # meanwhile would still go to the old place.
                log.warning("audio: no Bluetooth sink; the sound stays where it was")
                TELEMETRY.count(
                    "gpi.audio.route.failures",
                    unit="{failure}",
                    description="Sound that couldn't move to Bluetooth",
                )
                if self._store.audio_route == "speaker":
                    return "speaker"
                route, sink = "speaker", SPEAKER_SINK
            if self._players.playing:
                await self._players.pause()
            self._store.audio_route = route
            self._sink = sink if route == "bluetooth" else None
            # PulseAudio first: MPD's Bluetooth output plays to its default sink.
            await self._to(sink)
            await self._players.use_output(route)
            log.info("audio: %s", route)
        self._changed(route)
        return route

    async def ensure(self):
        """Before anything plays: while the sound goes to Bluetooth, PulseAudio
        still plays there (it may have restarted meanwhile)."""
        if self._store.audio_route != "bluetooth" or self._sink is None:
            return
        async with self._lock:
            sink = self._sink
            if self._store.audio_route != "bluetooth" or sink is None:
                return
            code, out = await self._pactl("get-default-sink")
            if code == 0 and out.strip() == sink:
                return
            if sink in await self._sinks():
                log.info("audio: PulseAudio back on Bluetooth")
                await self._to(sink)

    async def _sinks(self) -> list[str]:
        code, out = await self._pactl("list", "short", "sinks")
        if code != 0:
            return []
        return [parts[1] for line in out.splitlines() if len(parts := line.split("\t")) >= 2]

    async def _wait_for(self, sink: str) -> bool:
        for attempt in range(SINK_ATTEMPTS):
            if sink in await self._sinks():
                return True
            if attempt < SINK_ATTEMPTS - 1:
                await self._sleep(SINK_EVERY_S)
        return False

    async def _to(self, sink: str):
        """PulseAudio's new streams (Soloist's next one, the clips) and the
        ones that play now go to `sink`; the speaker sink is muted unless it
        is that."""
        bluetooth = sink != SPEAKER_SINK
        if bluetooth:
            await self._pactl("set-sink-mute", SPEAKER_SINK, "1")
        await self._pactl("set-default-sink", sink)
        code, out = await self._pactl("list", "short", "sink-inputs")
        if code == 0:
            for line in out.splitlines():
                index = line.split("\t", 1)[0]
                if index.isdigit():
                    await self._pactl("move-sink-input", index, sink)
        if not bluetooth:
            await self._pactl("set-sink-mute", SPEAKER_SINK, "0")
