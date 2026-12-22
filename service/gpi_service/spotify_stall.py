"""Notices when Spotify says it plays but the position stands still.

This happens now and then, mostly after a skip or when a phone moves the
playback here, and the cause isn't known (docs/poc/spotify.md). Soloist
reports no error and only sends positions on changes, so its real position
is asked for. A freeze is only logged and counted, with what may explain it:
the last command, Wi-Fi, and what PulseAudio does with Soloist's stream.
"""

import asyncio
import logging
import re
import time
from collections.abc import Awaitable, Callable

from .audio import SPEAKER_SINK, run_pactl
from .spotify import PLAYING, SpotifyPlayer
from .telemetry import TELEMETRY

log = logging.getLogger(__name__)

EVERY = 5.0  # s between looks while Spotify plays
STALLED_AFTER = 10.0  # s without moving that count as a freeze
MOVED = 1000  # ms of progress between looks that count as playing


def _field(text: str, name: str) -> str:
    match = re.search(rf"^\s*{name}: ([^\n,]+)", text, re.MULTILINE)
    return match.group(1).strip() if match else "?"


class StallWatch:
    def __init__(
        self,
        player: SpotifyPlayer,
        pactl: Callable[..., Awaitable[tuple[int, str]]] = run_pactl,
        dbm: Callable[[], float | None] = lambda: None,
        clock: Callable[[], float] = time.monotonic,
    ):
        self._player = player
        self._soloist = player.soloist
        self._pactl = pactl
        self._dbm = dbm
        self._clock = clock
        self._last: tuple[str | None, float] | None = None  # (track, ms) at the last look
        self._since = 0.0  # when the position last moved
        self._told = False  # this freeze is logged

    async def run(self):
        while True:
            await asyncio.sleep(EVERY)
            # While the player starts or reads an item it moves things itself.
            if self._player.busy or self._soloist.status not in PLAYING:
                self._end("stopped")
                continue
            # The answer is a playback_state, there at the next look.
            await self.look()
            await self._soloist.command("get_state")

    async def look(self):
        s = self._soloist
        now = self._clock()
        at = (s.item_uri, float((s.playback.get("position") or {}).get("position_ms") or 0))
        last, self._last = self._last, at
        if last is None:
            self._since = now
        elif at[0] != last[0] or abs(at[1] - last[1]) >= MOVED:
            self._end("moves again")
            self._last, self._since = at, now
        elif now - self._since >= STALLED_AFTER and not self._told:
            self._told = True
            await self._tell(at, now)

    async def _tell(self, at: tuple[str | None, float], now: float):
        s = self._soloist
        name, sent = s.last_command or ("none", now)
        log.warning(
            "spotify: frozen at %.1f s of %s for %.0f s (%s; last command %s %.0f s ago; Wi-Fi %s dBm; %s)",
            at[1] / 1000, at[0], now - self._since, s.status, name, now - sent, self._dbm(), await self._sound(),
        )  # fmt: skip
        TELEMETRY.count(
            "gpi.spotify.stalls",
            attributes={"last_command": name},
            unit="{stall}",
            description="Times Spotify said it played but stood still",
        )

    async def _sound(self) -> str:
        """What PulseAudio does. No sink names: a Bluetooth one holds the
        device's address."""
        _, sinks = await self._pactl("list", "short", "sinks")
        _, streams = await self._pactl("list", "sink-inputs")
        states = []
        for line in sinks.splitlines():
            parts = line.split("\t")
            if len(parts) >= 5:
                states.append(f"{'speaker' if parts[1] == SPEAKER_SINK else 'bluetooth'} {parts[-1]}")
        # Only Soloist's stream: MPD and the clips may have one too.
        stream = next((t for t in streams.split("Sink Input #") if 'application.process.binary = "soloist"' in t), None)
        if stream is None:
            return f"sinks: {', '.join(states) or 'none'}; no stream"
        return (
            f"sinks: {', '.join(states) or 'none'}; stream corked {_field(stream, 'Corked')}, "
            f"buffered {_field(stream, 'Buffer Latency')}, in the sink {_field(stream, 'Sink Latency')}"
        )

    def _end(self, how: str):
        if self._told:
            log.info("spotify: %s after %.0f s frozen", how, self._clock() - self._since)
        self._last, self._told = None, False
