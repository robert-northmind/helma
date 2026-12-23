"""Notices when Spotify says it plays but no sound comes, and when its
position stands still.

Both happen now and then and the cause isn't known (docs/poc/spotify.md).

Silent: Soloist reports "playing", mostly with the position moving on, but
sends PulseAudio nothing. Its stream is then empty, paused or missing; while
it really plays, about 1.8 s of sound wait in it, also in a quiet passage.
Pausing doesn't help, restarting Soloist does: that is done here, and the
item plays on from where there last was sound.

Frozen: the position stands still. Soloist reports no error and only sends
positions on changes, so its real position is asked for. This alone is only
logged and counted.

Both are logged with what may explain them: the last commands, Wi-Fi, and
what PulseAudio does with Soloist's stream.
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
SILENT_AFTER = 15.0  # s of "playing" without sound before Soloist is restarted
BUFFERING_AFTER = 40.0  # s, while it says it is loading: slow Wi-Fi may be why
EMPTY = 50_000  # us of waiting sound that count as none
BACKOFF = (120.0, 1800.0)  # s between restarts that didn't help: first, at most (doubling)
HEALTHY = 60.0  # s of sound after which a restart did help


async def _yes() -> bool:
    return True


def _field(text: str, name: str) -> str:
    match = re.search(rf"^\s*{name}: ([^\n,]+)", text, re.MULTILINE)
    return match.group(1).strip() if match else "?"


def _soloists(streams: str) -> str | None:
    """Soloist's stream in `pactl list sink-inputs`: MPD and the clips may
    have one too."""
    return next((t for t in streams.split("Sink Input #") if 'application.process.binary = "soloist"' in t), None)


def has_sound(streams: str) -> bool:
    stream = _soloists(streams)
    if stream is None or _field(stream, "Corked") == "yes":
        return False
    waiting = re.match(r"\d+", _field(stream, "Buffer Latency"))
    return waiting is None or int(waiting[0]) >= EMPTY


class StallWatch:
    def __init__(
        self,
        player: SpotifyPlayer,
        pactl: Callable[..., Awaitable[tuple[int, str]]] = run_pactl,
        dbm: Callable[[], float | None] = lambda: None,
        clock: Callable[[], float] = time.monotonic,
        restart: Callable[[], Awaitable[bool]] | None = None,
        online: Callable[[], Awaitable[bool]] = _yes,
    ):
        """`restart` restarts Soloist (None: a silence is only logged);
        `online`: the internet is there, without which it wouldn't help."""
        self._player = player
        self._soloist = player.soloist
        self._pactl = pactl
        self._dbm = dbm
        self._clock = clock
        self._restart = restart
        self._online = online
        self._last: tuple[str | None, float] | None = None  # (track, ms) at the last look
        self._since = 0.0  # when the position last moved
        self._told = False  # this freeze is logged
        self._place: tuple[str, int, float] | None = None  # where there last was sound
        self._silent_since: float | None = None
        self._silence_told = False  # this silence is logged
        self._sound_since: float | None = None
        self._not_before, self._wait = 0.0, BACKOFF[0]

    async def run(self):
        while True:
            await asyncio.sleep(EVERY)
            # While the player starts or reads an item it moves things itself.
            # Playing elsewhere, Spotify's sound isn't ours to miss.
            here = self._soloist.playback.get("is_active", True)
            if self._player.busy or not here or self._soloist.status not in PLAYING:
                self._end("stopped")
                self._sound_again()
                self._sound_since = None
                continue
            # The answer is a playback_state, there at the next look.
            await self.look()
            await self.listen()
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

    async def listen(self):
        """Whether Soloist sends sound; restarts it when it hasn't for a while."""
        code, streams = await self._pactl("list", "sink-inputs")
        if self._player.busy or self._soloist.status not in PLAYING:
            return  # changed meanwhile
        now = self._clock()
        place = self._player.place()
        if code != 0 or has_sound(streams):
            self._sound_again()
            if code != 0:
                return  # PulseAudio can't be asked: no telling
            self._place = place
            if self._sound_since is None:
                self._sound_since = now
            elif now - self._sound_since >= HEALTHY:
                self._not_before, self._wait = 0.0, BACKOFF[0]
            return
        self._sound_since = None
        # Another item or track than the one with sound: from where it was
        # first seen (the position moves on without sound too).
        if place is None or self._place is None or place[:2] != self._place[:2]:
            self._place = place
        if self._silent_since is None:
            self._silent_since = now
        silent = now - self._silent_since
        if silent < (SILENT_AFTER if self._soloist.status == "playing" else BUFFERING_AFTER):
            return
        if not self._silence_told:
            self._silence_told = True
            log.warning(
                "spotify: no sound for %.0f s while %s %s (last commands %s; Wi-Fi %s dBm; %s)",
                silent, self._soloist.status, self._soloist.item_uri, self._commands(), self._dbm(), await self._sound(),
            )  # fmt: skip
            name, _ = self._soloist.last_command or ("none", now)
            TELEMETRY.count(
                "gpi.spotify.silences",
                attributes={"last_command": name},
                unit="{silence}",
                description="Times Spotify said it played but sent no sound",
            )
        if self._restart is None or now < self._not_before or not await self._online():
            return
        if self._player.busy or self._soloist.status not in PLAYING:
            return
        self._not_before, self._wait = now + self._wait, min(self._wait * 2, BACKOFF[1])
        log.warning("spotify: restarting Soloist to get the sound back")
        outcome = await self._player.recover(self._restart, self._place)
        log.info("spotify: after %.0f s: %s", self._clock() - now, outcome)
        TELEMETRY.count(
            "gpi.spotify.recoveries",
            attributes={"outcome": outcome},
            unit="{recovery}",
            description="Soloist restarted because it played without sound",
        )
        self._silent_since, self._silence_told = None, False

    def _sound_again(self):
        self._silent_since, self._silence_told = None, False

    def _commands(self) -> str:
        now = time.monotonic()
        return ", ".join(f"{name} {now - sent:.0f} s ago" for name, sent in self._soloist.commands) or "none"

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
        stream = _soloists(streams)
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
