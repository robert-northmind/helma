"""Playback of Spotify items through Soloist (soloist.py).

A Spotify item is a library item with source "spotify" and a Spotify URI
(an album, playlist or audiobook: Soloist's "context"); its tracks are
indexed like a local item's, with the track URI as the file. Same rules as
the MPD player (player.py): never autoplay, at start the last item is only
cued, and resume points (track and time) are saved on pause, track change,
item change and every RESUME_EVERY seconds while playing.

Soloist can't start a context at a given track: an album or playlist starts
at its first, an audiobook wherever Spotify thinks its account stopped
listening. To continue at a saved point the player starts it muted, skips
track by track to the right one, seeks, and turns the volume back up. When
Soloist still has the item loaded (the usual case: the same story as last
time) a plain resume is enough.

At the end of a context Soloist goes back to its first track, paused, so
the resume point saved on that pause is the start: no special case.

Soloist is also a Spotify Connect speaker: a phone can start anything on
it. Playing a saved item's album from a phone shows as that item; anything
else plays with no item (itemId null).
"""

import asyncio
import itertools
import logging
import time
from collections.abc import Awaitable, Callable

from .soloist import Soloist, duration_of, is_placeholder, name_of
from .store import Store, Track, volume_cap
from .telemetry import TELEMETRY

log = logging.getLogger(__name__)

RESUME_EVERY = 15.0  # s
RESTART_WITHIN = 3.0  # s; "previous" later than this restarts the track
LOAD_TIMEOUT = 10.0  # s for Soloist to load a context
LIST_TIMEOUT = 8.0  # s for the queue to name all tracks of a context
LIST_EVERY = 0.5  # s between looks at it
LONG = 50  # tracks: a list cut after this many is Soloist's limit, not a gap
TITLES_TIMEOUT = 20.0  # s to step through a context for its tracks' titles
SKIP_TIMEOUT = 4.0  # s for one skip to show
LENGTH_TIMEOUT = 1.0  # s for a track's length to follow its title
SHOW_TIMEOUT = 3.0  # s for a seek and play to show
SEEK_SLACK = 5.0  # s around the wanted position that count as there
GONE_TIMEOUT = 20.0  # s for a restarted Soloist to go away
BACK_TIMEOUT = 60.0  # s for it to come back with its Spotify session
SETTLE = 3.0  # s after a pause we sent in which "playing" is old news
PLAYING = ("playing", "buffering")  # buffering: between tracks, after a seek
OWN_PLACE = ("show", "audiobook")  # contexts Spotify starts where it left off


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
        self._recovering = False  # while recover() is working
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

    @property
    def busy(self) -> bool:
        """play(), read_tracks() or recover() is moving Soloist around."""
        return self._target is not None or self._reading or self._recovering

    def _uri(self) -> str | None:
        item = self.store.item(self.item_id) if self.item_id else None
        return item.uri if item else None

    def _loaded(self) -> bool:
        """Soloist has our item as its context."""
        return self.item_id is not None and self.soloist.context_uri == self._uri()

    def _tracks(self) -> list[Track]:
        return self.store.tracks(self.item_id) if self.item_id else []

    def _find(self) -> int | None:
        """The current track's place in the item; None for one that isn't
        in it (playlists change)."""
        uri = self.soloist.item_uri
        return next((n for n, track in enumerate(self._tracks()) if track.file == uri), None)

    def _index(self) -> int:
        """Like _find(); a track we don't know counts as the one last seen."""
        found = self._find()
        return self._seen[0] if found is None else found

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
        self._stop_recovering()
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
            self._target = self._seen = (track, position)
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
        loaded = s.context_uri == uri and self._find() is not None
        own_place = uri.split(":")[1] in OWN_PLACE
        quiet = not loaded and (track > 0 or position > 1 or own_place)
        try:
            if not loaded:
                if s.shuffle:
                    await s.command("set_shuffle", enabled=False)
                if s.repeat != "off":
                    await s.command("set_repeat_track", enabled=False)
                    await s.command("set_repeat_context", enabled=False)
                if quiet:
                    await s.command("set_volume", volume=0)
                if not await self._load(uri):
                    log.warning("play: Spotify didn't load %s", uri)
                    return "not_loaded"
            at = self._find() or 0  # not in the item: a changed playlist's new first track
            while at != track:
                step = 1 if track > at else -1
                if step < 0:
                    await self._rewind()
                await s.command("skip_next" if step > 0 else "skip_prev")
                expected = tracks[at + step].file
                if not await self._until(lambda: s.item_uri == expected, SKIP_TIMEOUT):
                    log.warning("play: track %d of %s didn't come up", at + step, uri)
                    outcome = "track_missing"
                    break
                at += step
            if position > 1 or loaded or own_place:
                # Spotify refuses to seek in a track that is still loading.
                await self._until(lambda: s.status != "buffering", SHOW_TIMEOUT)
                await s.command("seek", position_ms=int(position * 1000))
            if s.status != "playing":
                await s.command("play")
            # Until Soloist shows it: the UI shouldn't see the moment before.
            await self._until(lambda: s.status in PLAYING and abs(s.position() - position) < SEEK_SLACK, SHOW_TIMEOUT)
            return outcome
        finally:
            if quiet:
                await s.command("set_volume", volume=self.volume_cap())

    async def _load(self, uri: str) -> bool:
        """Start a context; False when Spotify doesn't load it. Soloist
        reports the new context first and its track a moment later."""
        s = self.soloist
        await s.command("play", uri=uri)
        return await self._until(lambda: s.context_uri == uri and s.item_uri is not None, LOAD_TIMEOUT)

    async def _rewind(self):
        """To the start of the track, where "previous" goes to the one before
        (later in a track it only restarts it)."""
        await self._until(lambda: self.soloist.status != "buffering", SHOW_TIMEOUT)
        await self.soloist.command("seek", position_ms=0)
        await self._until(lambda: self.soloist.position() < RESTART_WITHIN, SHOW_TIMEOUT)

    async def _until(self, condition: Callable[[], bool], timeout: float) -> bool:
        deadline = time.monotonic() + timeout
        while not condition():
            if time.monotonic() >= deadline or not self.soloist.available:
                return False
            await asyncio.sleep(0.05)
        return True

    async def read_tracks(self, uri: str) -> list[dict] | None:
        """The tracks of an album, playlist or audiobook as Soloist entities
        in play order, or None when Spotify doesn't load it or doesn't list
        them. The only way to ask is to play it, muted and unshuffled. Leaves
        it loaded and paused at any track, and this player without an item.
        Soloist lists at most about 80 tracks."""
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
                if not await self._load(uri):
                    log.warning("Spotify didn't load %s", uri)
                    return None
                listed = await self._list()
                if listed is None:
                    log.warning("Spotify didn't list the tracks of %s", uri)
                    return None
                return await self._with_titles(listed)
            finally:
                self._quiet_until = time.monotonic() + SETTLE
                await s.command("pause")
                await self._until(lambda: s.status not in PLAYING, SHOW_TIMEOUT)
                await s.command("set_volume", volume=self.volume_cap())
                self._reading = False

    async def _list(self) -> list[dict] | None:
        """The loaded context's tracks. An audiobook's chapters are
        placeholders at first, until Soloist has looked them up. A very long
        context stays cut at the end; None when tracks are missing otherwise."""
        deadline = time.monotonic() + LIST_TIMEOUT
        while True:
            listed = await self.soloist.queue()
            if listed and not any(is_placeholder(e) for e in listed):
                return listed
            if time.monotonic() >= deadline or not self.soloist.available:
                start = list(itertools.takewhile(lambda e: not is_placeholder(e), listed or []))
                return start if len(start) >= LONG else None
            await asyncio.sleep(LIST_EVERY)

    async def _with_titles(self, listed: list[dict]) -> list[dict]:
        """`listed` with titles and durations. Of an audiobook Soloist only
        knows the current chapter fully (and the titles next to it): step
        through the others (after the last one comes the first). Any still
        missing after TITLES_TIMEOUT stay without."""
        s = self.soloist
        known = {e["uri"]: e for e in listed if name_of(e) and duration_of(e)}
        deadline = time.monotonic() + TITLES_TIMEOUT
        for _ in listed:
            if all(e["uri"] in known for e in listed) or time.monotonic() >= deadline:
                break
            last = s.item_uri
            await s.command("skip_next")
            if not await self._until(lambda: s.item_uri != last and name_of(s.playback.get("item")), SKIP_TIMEOUT):
                break
            await self._until(lambda: duration_of(s.playback.get("item")) > 0, LENGTH_TIMEOUT)
            known[s.item_uri] = s.playback["item"]
        return [known.get(e["uri"], e) for e in listed]

    @property
    def needs_start(self) -> bool:
        """Play/pause would have to load the item from Spotify first."""
        return self.item_id is not None and (self._cued is not None or not self._loaded())

    async def toggle(self) -> str | None:
        """Returns why a cued item didn't start, like play()."""
        s = self.soloist
        if self._stop_recovering():
            return None  # it shows as playing: this press is a pause
        if self.needs_start:
            return await self.play(self.item_id)
        elif s.status in PLAYING:
            await s.command("pause")
        else:
            await s.command("play")

    async def pause(self):
        """Stop the sound, whatever plays; nothing else changes."""
        self._stop_recovering()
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
        self._stop_recovering()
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

    # Getting a stuck Soloist going again

    def place(self) -> tuple[str, int, float] | None:
        """(item, track, position) now, while Soloist has our item."""
        return (self.item_id, self._index(), self.soloist.position()) if self._live() else None

    async def recover(self, restart: Callable[[], Awaitable[bool]], place: tuple[str, int, float] | None) -> str:
        """Soloist plays without a sound (spotify_stall.py): restart it and
        play on from `place`, where there last was one. Shows as starting
        meanwhile; a pause, or playing something else, ends it. What a phone
        started and isn't an item of ours stops: Helma can't start that at
        its place. Returns "resumed", "stopped" (nothing to play on),
        "cancelled", or what failed."""
        s = self.soloist
        item_id = self.item_id
        if item_id is not None:
            if place is None or place[0] != item_id:
                place = (item_id, *self._seen)
            self._target = self._seen = place[1:]
            self.store.save_resume(item_id, *self._seen)
        self._recovering = True
        self._run_saver(False)
        self.on_change()
        try:
            if not await restart():
                return "restart_failed"
            if not await self._while_recovering(lambda: not s.available, GONE_TIMEOUT):
                return "restart_failed" if self._recovering else "cancelled"
            if not await self._while_recovering(lambda: s.available, BACK_TIMEOUT):
                return "not_back" if self._recovering else "cancelled"
        finally:
            going_on = self._stop_recovering()
        if not going_on:
            return "cancelled"
        if item_id is None:
            return "stopped"
        return await self.play(item_id) or "resumed"

    async def _while_recovering(self, condition: Callable[[], bool], timeout: float) -> bool:
        deadline = time.monotonic() + timeout
        while self._recovering and not condition():
            if time.monotonic() >= deadline:
                return False
            await asyncio.sleep(0.05)
        return self._recovering

    def _stop_recovering(self) -> bool:
        """End recover(), if it is at work. The item is cued where there last
        was sound: Soloist comes back with it loaded, but further on."""
        if not self._recovering:
            return False
        self._cued = self._target
        self._recovering, self._target = False, None
        self.on_change()
        return True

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
