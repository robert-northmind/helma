"""One player for the API, two behind it: MPD for local items (player.py)
and Soloist for Spotify items (spotify.py).

Exactly one of them holds the item the UI sees. Playing an item of the
other kind makes the first one let go (it keeps its resume point and goes
silent) before the second starts. Spotify playback started from a phone
takes over the same way.
"""

import asyncio
import logging
import time
from collections.abc import Callable

from .player import Player
from .soloist import Soloist
from .spotify import SpotifyPlayer
from .store import Store
from .telemetry import TELEMETRY

log = logging.getLogger(__name__)


class Players:
    def __init__(self, mpd, store: Store, on_state: Callable[[dict], None], soloist: Soloist | None = None):
        """Without `soloist` there is only the local player."""
        self.store = store
        self.on_state = on_state
        self.local = Player(mpd, store, self._local_state)
        self.spotify = SpotifyPlayer(soloist, store, self._spotify_changed) if soloist else None
        self.on_spotify_change: Callable[[], None] = lambda: None  # for spotify_shelf.py
        # Set by __main__: whether Wi-Fi is connected, and telling the UI
        # that an item didn't start (item id, reason).
        self.online: Callable[[], bool] = lambda: True
        self.on_play_failed: Callable[[str, str], None] = lambda item_id, reason: None
        self._on_spotify = False
        self._sent: tuple[dict, float] | None = None  # last Spotify state sent, monotonic time
        self._switch = asyncio.Lock()
        self._tasks: set[asyncio.Task] = set()

    # What __main__ needs of the local player.

    @property
    def mpd(self):
        return self.local.mpd

    @mpd.setter
    def mpd(self, mpd):
        self.local.mpd = mpd

    @property
    def ready(self) -> asyncio.Event:
        return self.local.ready

    async def start(self):
        """Start idle, the last played item cued (never autoplay)."""
        await self.local.start()
        last = self.store.item(self.store.last_played() or "")
        if self.spotify and last is not None and last.source == "spotify":
            self._on_spotify = True
            await self.local.release()
            self.spotify.cue(last.id)
            self._spotify_changed()

    async def watch(self):
        await self.local.watch()

    # Commands

    async def play(self, item_id: str, track: int | None = None):
        item = self.store.item(item_id)
        if item is None:
            log.warning("play: unknown item %r", item_id)
            return
        if item.source == "spotify":
            if self.spotify is None:
                log.warning("play: %r is a Spotify item and Spotify is off", item_id)
                return
            if not self.online():
                # Soloist doesn't notice being offline: it would try for
                # LOAD_TIMEOUT. What plays keeps playing.
                self._failed(item_id, "offline")
                return
            if not self.spotify.soloist.available:
                self._failed(item_id, await self.spotify.play(item_id, track) or "unavailable")
                return
            async with self._switch:
                await self.local.ready.wait()
                self._on_spotify = True  # first: the local player's goodbye isn't sent on
                await self.local.release()
            reason = await self.spotify.play(item_id, track)
            if reason:
                self._failed(item_id, reason)
        else:
            async with self._switch:
                if self.spotify:
                    await self.spotify.release()
                self._on_spotify = False
            await self.local.play(item_id, track)

    def _failed(self, item_id: str, reason: str):
        """A Spotify item didn't start: "offline" (no Wi-Fi, not tried),
        "unavailable" (no Soloist or no Spotify session) or "not_loaded"."""
        log.warning("play: %r didn't start: %s", item_id, reason)
        TELEMETRY.count(
            "gpi.spotify.play.failures",
            attributes={"reason": reason},
            unit="{failure}",
            description="Spotify items that didn't start",
        )
        self.on_play_failed(item_id, reason)

    @property
    def _current(self):
        return self.spotify if self._on_spotify else self.local

    async def toggle(self):
        sp = self.spotify
        if self._on_spotify and sp.needs_start and not self.online():
            self._failed(sp.item_id, "offline")
            return
        reason = await self._current.toggle()
        if reason:
            self._failed(sp.item_id, reason)

    async def apply_volume_cap(self):
        """The max volume changed (a cap, or which one is in use): both
        players go to it now."""
        if self.local.ready.is_set():
            await self.local.apply_volume_cap()
        if self.spotify:
            await self.spotify.apply_volume_cap()

    async def pause(self):
        """Stop the sound, whichever player has it (for whoever needs the
        speaker to itself). Does nothing when nothing plays."""
        await self._current.pause()

    async def next(self):
        await self._current.next()

    async def previous(self):
        await self._current.previous()

    async def seek_by(self, delta: float):
        await self._current.seek_by(delta)

    async def forget_missing(self):
        await self.local.forget_missing()
        if self.spotify:
            await self.spotify.forget_missing()

    async def stop(self):
        """Save the position before the service exits."""
        if self.spotify:
            await self.spotify.stop()
        await self.local.stop()

    # State

    def state(self) -> dict:
        return self._current.state()

    def _local_state(self, state: dict):
        if not self._on_spotify:
            self._sent = None
            self.on_state(state)

    def _spotify_changed(self):
        self.on_spotify_change()
        if not self._on_spotify:
            if not self.spotify.playing:
                return
            # Started from a phone while the local player had the item.
            self._spawn(self._to_spotify())
            return
        self._send_if_changed(self.spotify.state())

    async def _to_spotify(self):
        async with self._switch:
            if self._on_spotify or not self.spotify.playing:
                return
            self._on_spotify = True
            if self.local.ready.is_set():
                await self.local.release()
        self._send_if_changed(self.spotify.state())

    def _send_if_changed(self, state: dict):
        """Skip states the UI can already predict by extrapolating position."""
        now = time.monotonic()
        if self._sent is not None:
            last, at = self._sent
            expected = last["position"] + (now - at if last["playing"] else 0)
            same = all(state[k] == last[k] for k in state if k != "position")
            if same and abs(state["position"] - expected) < 1.0:
                return
        self._sent = (state, now)
        self.on_state(state)

    def _spawn(self, coro):
        task = asyncio.create_task(coro)
        self._tasks.add(task)
        task.add_done_callback(self._tasks.discard)
