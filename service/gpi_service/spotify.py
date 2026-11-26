"""Playback of Spotify items through Soloist (soloist.py).

A Spotify item is a library item with source "spotify" and a Spotify URI
(an album, playlist or audiobook: Soloist's "context"); its tracks are
indexed like a local item's, with the track URI as the file. Same rules as
the MPD player (player.py): never autoplay, at start the last item is only
cued, and resume points (track and time) are saved on pause, track change,
item change and every RESUME_EVERY seconds while playing.

Soloist can only start a context at its first track. To continue at a saved
point the player starts it muted, skips ahead track by track, seeks, and
turns the volume back up. When Soloist still has the item loaded (the usual
case: the same story as last time) a plain resume is enough.

At the end of a context Soloist goes back to its first track, paused, so
the resume point saved on that pause is the start: no special case.

Soloist is also a Spotify Connect speaker: a phone can start anything on
it. Playing a saved item's album from a phone shows as that item; anything
else plays with no item (itemId null).
"""

import asyncio
import logging
import time
from collections.abc import Callable

from .soloist import Soloist, duration_of, name_of
from .store import Store, Track, volume_cap
from .telemetry import TELEMETRY

log = logging.getLogger(__name__)

RESUME_EVERY = 15.0  # s
RESTART_WITHIN = 3.0  # s; "previous" later than this restarts the track
LOAD_TIMEOUT = 10.0  # s for Soloist to load a context
SKIP_TIMEOUT = 4.0  # s for one skip to show
SHOW_TIMEOUT = 3.0  # s for a seek and play to show
SEEK_SLACK = 5.0  # s around the wanted position that count as there
SETTLE = 3.0  # s after a pause we sent in which "playing" is old news
PLAYING = ("playing", "buffering")  # buffering: between tracks, after a seek


class SpotifyPlayer:
    def __init__(self, soloist: Soloist, store: Store, on_change: Callable[[], None]):
        """`on_change` runs when state() may have changed."""
        self.soloist = soloist
        soloist.on_change = self._changed
        self.store = store
        self.on_change = on_change
        self.item_id: str | None = None
        self._cued: tuple[int, float] | None = None  # (track, position) while cued
        self._target: tuple[int, float] | None = None  # while play() is working
        self._reading = False  # while read_tracks() is working
        self._seen: tuple[int, float] = (0, 0.0)  # where the item was when last known
        self._was: tuple[int, bool] | None = None  # (track, playing) at the last change
        self._lock = asyncio.Lock()
        self._saver: asyncio.Task | None = None
        self._quiet_until = 0.0  # monotonic; see SETTLE
        self._tasks: set[asyncio.Task] = set()
        # Part of the cap to play at, 0 to 1: the listening timer fades out.
        self.fade = 1.0

    # What plays

    @property
    def playing(self) -> bool:
        """Soloist is playing, whatever started it."""
        if self._target is not None:
            return True
        if self._reading:
            return False
        return self.soloist.status in PLAYING and time.monotonic() >= self._quiet_until

    def _uri(self) -> str | None:
        item = self.store.item(self.item_id) if self.item_id else None
        return item.uri if item else None

    def _loaded(self) -> bool:
        """Soloist has our item as its context."""
        return self.item_id is not None and self.soloist.context_uri == self._uri()

    def _tracks(self) -> list[Track]:
        return self.store.tracks(self.item_id) if self.item_id else []

    def _index(self) -> int:
        """The current track's place in the item (playlists change: a track
        we don't know counts as the one last seen)."""
        uri = self.soloist.item_uri
        for n, track in enumerate(self._tracks()):
            if track.file == uri:
                return n
        return self._seen[0]

    def state(self) -> dict:
        s = self.soloist
        tracks = self._tracks()
        live = self._loaded() and self._cued is None and self._target is None
        if self._target is not None:
            (index, position), playing = self._target, True
        elif self._cued is not None:
            (index, position), playing = self._cued, False
        elif live:
            index, position, playing = self._index(), s.position(), self.playing
        elif self.item_id is None:
            index, position, playing = 0, s.position(), self.playing
        else:  # our item, but Soloist is gone or has something else loaded
            (index, position), playing = self._seen, False
        track = tracks[index] if index < len(tracks) else None
        current = s.playback.get("item") if live or self.item_id is None else None
        duration = duration_of(current) or (track.duration if track else 0.0)
        return {
            "type": "state",
            "itemId": self.item_id,
            "trackIndex": index if tracks else 0,
            "trackCount": len(tracks),
            "trackTitle": track.title if track else name_of(current),
            "position": min(position, duration) if duration else position,
            "duration": duration,
            "playing": playing,
            # Asked to play and not heard yet: Spotify is loading it.
            "starting": self._target is not None,
        }

    # Commands

    def cue(self, item_id: str):
        """At start: show [item_id] paused at its resume point; nothing plays."""
        self.item_id = item_id
        self._cued = self.store.resume(item_id)

    async def play(self, item_id: str, track: int | None = None) -> str | None:
        """Plays [item_id] from its resume point, or from the start of
        [track]. Already playing it: only resumes, or jumps to [track].
        Returns why it didn't start ("unavailable": no Soloist or no Spotify
        session; "not_loaded": Spotify didn't load it in time), else None."""
        item = self.store.item(item_id)
        tracks = self.store.tracks(item_id)
        if item is None or not item.uri or not tracks:
            log.warning("play: unknown or empty item %r", item_id)
            return
        if track is not None and not 0 <= track < len(tracks):
            log.warning("play: no track %r in %r", track, item_id)
            return
        s = self.soloist
        if not s.available:
            log.warning("play: Spotify isn't available (connected %s, logged in %s)", s.connected, s.logged_in)
            self.on_change()
            return "unavailable"
        async with self._lock:
            same = item_id == self.item_id and self._cued is None and self._loaded()
            if same and track is None:
                if s.status != "playing":
                    await s.command("play")
                return
            if track is not None:
                position = 0.0
            elif item_id == self.item_id and self._cued is not None:
                track, position = self._cued
            else:
                track, position = self.store.resume(item_id)
            if track >= len(tracks):
                track, position = 0, 0.0
            if not same:
                self._save()
            self.item_id, self._cued = item_id, None
            self._target = (track, position)
            self._run_saver(False)
            self.on_change()
            started = time.monotonic()
            outcome = "error"
            try:
                with TELEMETRY.span("spotify.start", {"gpi.item": item_id, "gpi.track": track}) as span:
                    outcome = await self._start(item.uri, tracks, track, position)
                    if span is not None:
                        span.set_attribute("gpi.spotify.outcome", outcome)
                    if outcome != "started":
                        TELEMETRY.fail(span, outcome)
            finally:
                self._target = None
                self._was = None
                TELEMETRY.record(
                    "gpi.spotify.start.duration",
                    time.monotonic() - started,
                    {"outcome": outcome},
                    description="Starting a Spotify item, from the command until it plays",
                )
        self._changed()
        return "not_loaded" if outcome == "not_loaded" else None

    async def _start(self, uri: str, tracks: list[Track], track: int, position: float) -> str:
        """Returns "started", "not_loaded" (nothing plays) or "track_missing"
        (plays, but not the wanted track)."""
        outcome = "started"
        s = self.soloist
        self._quiet_until = 0.0
        loaded = s.context_uri == uri and s.item_uri in [t.file for t in tracks]
        steps = track - self._index() if loaded else track
        quiet = not loaded and (track > 0 or position > 1)
        try:
            if not loaded:
                if s.shuffle:
                    await s.command("set_shuffle", enabled=False)
                if s.repeat != "off":
                    await s.command("set_repeat_track", enabled=False)
                    await s.command("set_repeat_context", enabled=False)
                if quiet:
                    await s.command("set_volume", volume=0)
                await s.command("play", uri=uri)
                if not await self._until(lambda: s.context_uri == uri and s.item_uri is not None, LOAD_TIMEOUT):
                    log.warning("play: Spotify didn't load %s", uri)
                    return "not_loaded"
                steps = track - self._index()
            at = track - steps
            while at != track:
                step = 1 if track > at else -1
                if step < 0:
                    # Later in a track, "previous" only restarts it.
                    await s.command("seek", position_ms=0)
                await s.command("skip_next" if step > 0 else "skip_prev")
                expected = tracks[at + step].file
                if not await self._until(lambda: s.item_uri == expected, SKIP_TIMEOUT):
                    log.warning("play: track %d of %s didn't come up", at + step, uri)
                    outcome = "track_missing"
                    break
                at += step
            if position > 1 or loaded:
                await s.command("seek", position_ms=int(position * 1000))
            if s.status != "playing":
                await s.command("play")
            # Until Soloist shows it: the UI shouldn't see the moment before.
            await self._until(lambda: s.status in PLAYING and abs(s.position() - position) < SEEK_SLACK, SHOW_TIMEOUT)
            return outcome
        finally:
            if quiet:
                await s.command("set_volume", volume=self.volume_cap())

    async def _until(self, condition: Callable[[], bool], timeout: float) -> bool:
        deadline = time.monotonic() + timeout
        while not condition():
            if time.monotonic() >= deadline or not self.soloist.available:
                return False
            await asyncio.sleep(0.05)
        return True

    async def read_tracks(self, uri: str) -> list[dict] | None:
        """The tracks of an album, playlist or audiobook as Soloist entities
        in play order, or None when Spotify doesn't load it. The only way to
        ask is to play it: from its start (played tracks aren't all listed
        otherwise), muted and unshuffled. Leaves it loaded and paused, and
        this player without an item. Soloist lists at most about 80 tracks."""
        s = self.soloist
        if not s.available:
            return None
        async with self._lock:
            self._save()
            self.item_id, self._cued, self._was = None, None, None
            self._run_saver(False)
            self._reading = True
            try:
                if s.shuffle:
                    await s.command("set_shuffle", enabled=False)
                    await self._until(lambda: not s.shuffle, SHOW_TIMEOUT)
                await s.command("set_volume", volume=0)
                await s.command("play", uri=uri)
                if not await self._until(lambda: s.context_uri == uri and s.item_uri is not None, LOAD_TIMEOUT):
                    log.warning("Spotify didn't load %s", uri)
                    return None
                return await s.queue()
            finally:
                self._quiet_until = time.monotonic() + SETTLE
                await s.command("pause")
                await self._until(lambda: s.status not in PLAYING, SHOW_TIMEOUT)
                await s.command("set_volume", volume=self.volume_cap())
                self._reading = False

    @property
    def needs_start(self) -> bool:
        """Play/pause would have to load the item from Spotify first."""
        return self.item_id is not None and (self._cued is not None or not self._loaded())

    async def toggle(self) -> str | None:
        """Returns why a cued item didn't start, like play()."""
        s = self.soloist
        if self.needs_start:
            return await self.play(self.item_id)
        elif s.status in PLAYING:
            await s.command("pause")
        else:
            await s.command("play")

    async def pause(self):
        """Stop the sound, whatever plays; nothing else changes."""
        if self.soloist.status in PLAYING and self._target is None:
            await self.soloist.command("pause")

    async def next(self):
        if self._cast():
            await self.soloist.command("skip_next")
        elif self._live() and self._index() + 1 < len(self._tracks()):
            await self.soloist.command("skip_next")

    async def previous(self):
        s = self.soloist
        if self._cast():
            await s.command("skip_prev")  # Spotify's own: restarts, or goes back
            return
        if not self._live():
            return
        restart = s.position() > RESTART_WITHIN or self._index() == 0
        await s.command("seek", position_ms=0)
        if not restart:
            await s.command("skip_prev")

    async def seek_by(self, delta: float):
        """Move within the current track; stays inside it."""
        if not self._live() and not self._cast():
            return
        s = self.soloist
        duration = duration_of(s.playback.get("item"))
        target = max(0.0, s.position() + delta)
        if duration:
            target = min(target, max(0.0, duration - 1))
        await s.command("seek", position_ms=int(target * 1000))

    def _cast(self) -> bool:
        """Something started from a phone that is no item of ours."""
        return self.item_id is None and self._target is None and not self._reading and self.soloist.status != "idle"

    def _live(self) -> bool:
        return self._loaded() and self._cued is None and self._target is None

    async def release(self):
        """Another player takes over: keep the resume point, stop the sound,
        let go of the item."""
        async with self._lock:
            self._save()
            if self.soloist.status in PLAYING:
                self._quiet_until = time.monotonic() + SETTLE
                await self.soloist.command("pause")
            self.item_id, self._cued, self._was = None, None, None
            self._run_saver(False)

    async def forget_missing(self):
        """After a rescan: the item was deleted."""
        if self.item_id is not None and self.store.item(self.item_id) is None:
            await self.release()
            self.on_change()

    async def stop(self):
        """Before the service exits."""
        self._run_saver(False)
        self._save()

    # Following Soloist

    def volume_cap(self) -> int:
        """The cap, turned down while the listening timer fades out."""
        return round(volume_cap(self.store) * self.fade)

    async def apply_volume_cap(self):
        """The cap changed. While play() or read_tracks() has the sound
        muted they set it themselves when done."""
        s = self.soloist
        if s.available and s.playback and self._target is None and not self._reading:
            await s.command("set_volume", volume=self.volume_cap())

    def _changed(self):
        s = self.soloist
        if self._target is not None or self._reading:
            return  # play() is moving things; it calls again when done
        if s.status not in PLAYING:
            self._quiet_until = 0.0
        # Spotify's volume stays at the cap, like the local player's: the
        # case's wheel is the volume control. The Spotify app's slider moves
        # it (and Soloist remembers that), so it is put back. 1 of slack in
        # case Soloist rounds.
        if s.available and s.playback and abs(s.volume - self.volume_cap()) > 1:
            self._spawn(s.command("set_volume", volume=self.volume_cap()))
        if self.playing and not self._live():
            # Started from a phone: one of our items, or something else.
            item = self.store.item_by_uri(s.context_uri) if s.context_uri else None
            self.item_id, self._cued, self._was = (item.id if item else None), None, None
        if self._live():
            now = (self._index(), self.playing)
            if self._was is not None and (now[0] != self._was[0] or (self._was[1] and not now[1])):
                self._save()
            self._was = now
            self._seen = (now[0], s.position())
        else:
            self._was = None
        self._run_saver(self._live() and self.playing)
        self.on_change()

    def _save(self):
        if not self._live() or self.soloist.status == "idle":
            return
        self._seen = (self._index(), self.soloist.position())
        self.store.save_resume(self.item_id, *self._seen)

    def _run_saver(self, playing: bool):
        if playing and self._saver is None:
            self._saver = asyncio.create_task(self._save_periodically())
        elif not playing and self._saver is not None:
            self._saver.cancel()
            self._saver = None

    async def _save_periodically(self):
        while True:
            await asyncio.sleep(RESUME_EVERY)
            self._save()

    def _spawn(self, coro):
        task = asyncio.create_task(coro)
        self._tasks.add(task)
        task.add_done_callback(self._tasks.discard)
