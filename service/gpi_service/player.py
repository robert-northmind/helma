"""Playback through MPD.

The service owns what is loaded: MPD's queue always holds exactly the tracks
of one item, so MPD's song index is the track index. Resume positions are
saved on pause, track change, item change, every RESUME_EVERY seconds while
playing, and on shutdown.
"""

import asyncio
import logging
import time
from collections.abc import Callable

from .store import Store

log = logging.getLogger(__name__)

RESUME_EVERY = 15.0  # s
RESTART_WITHIN = 3.0  # s; "previous" later than this restarts the track


class Player:
    def __init__(self, mpd, store: Store, on_state: Callable[[dict], None]):
        self.mpd = mpd
        self.store = store
        self.on_state = on_state
        self.item_id: str | None = None
        self._status: dict = {}
        self._saver: asyncio.Task | None = None
        self._sent: tuple[dict, float] | None = None  # last state sent, monotonic time

    async def start(self):
        """Start idle: nothing loaded, nothing playing (never autoplay)."""
        await self.mpd.stop()
        await self.mpd.clear()
        await self.apply_volume_cap()
        await self._refresh()

    async def apply_volume_cap(self):
        cap = int(self.store.setting("volume_cap"))
        status = await self.mpd.status()
        volume = int(status.get("volume", -1))
        if volume < 0 or volume > cap:
            await self.mpd.setvol(cap)

    async def watch(self):
        """Follow MPD events until cancelled."""
        async for changed in self.mpd.idle(["player", "mixer"]):
            if "mixer" in changed:
                await self.apply_volume_cap()
            if "player" in changed:
                await self._refresh()

    # Commands

    async def play(self, item_id: str):
        if item_id == self.item_id:
            if self._status.get("state") != "play":
                await self.toggle()
            return
        tracks = self.store.tracks(item_id)
        if not tracks:
            log.warning("play: unknown or empty item %r", item_id)
            return
        await self.save_resume()
        track, position = self.store.resume(item_id)
        if track >= len(tracks):
            track, position = 0, 0.0
        self.item_id = None  # the stop below isn't the old item finishing
        await self.mpd.stop()
        await self.mpd.clear()
        for t in tracks:
            await self.mpd.add(t.file)
        self.item_id = item_id
        await self.mpd.seek(track, f"{position:.1f}")  # also starts playback
        await self._refresh()

    async def toggle(self):
        state = self._status.get("state")
        if self.item_id is None:
            return
        if state == "play":
            await self.mpd.pause(1)
        elif state == "pause":
            await self.mpd.pause(0)
        else:
            await self.mpd.play(0)

    async def next(self):
        if self.item_id is None:
            return
        song = int(self._status.get("song", 0))
        if song + 1 < int(self._status.get("playlistlength", 0)):
            await self.mpd.next()

    async def previous(self):
        if self.item_id is None:
            return
        if float(self._status.get("elapsed", 0)) > RESTART_WITHIN or int(self._status.get("song", 0)) == 0:
            await self.mpd.seekcur("0")
        else:
            await self.mpd.previous()

    async def save_resume(self):
        if self.item_id is None:
            return
        status = await self.mpd.status()
        if status.get("state") == "stop":
            return  # finished or never started: _refresh already handled it
        self.store.save_resume(self.item_id, int(status.get("song", 0)), float(status.get("elapsed", 0)))

    # State

    def state(self) -> dict:
        s = self._status
        tracks = self.store.tracks(self.item_id) if self.item_id else []
        index = int(s.get("song", 0)) if tracks else 0
        track = tracks[index] if index < len(tracks) else None
        return {
            "type": "state",
            "itemId": self.item_id,
            "trackIndex": index,
            "trackCount": len(tracks),
            "trackTitle": track.title if track else "",
            "position": float(s.get("elapsed", 0)),
            "duration": float(s.get("duration") or (track.duration if track else 0)),
            "playing": s.get("state") == "play",
        }

    async def _refresh(self):
        old = self._status
        self._status = await self.mpd.status()
        new = self._status
        if self.item_id is not None:
            if new.get("state") == "stop" and old.get("state") in ("play", "pause"):
                # Ran off the end of the item: next time start from the top.
                self.store.save_resume(self.item_id, 0, 0.0)
            elif (old.get("state") == "play" and new.get("state") == "pause") or old.get("song") != new.get("song"):
                await self.save_resume()
        self._run_saver(new.get("state") == "play")
        self._send_if_changed(self.state())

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

    def _run_saver(self, playing: bool):
        if playing and self._saver is None:
            self._saver = asyncio.create_task(self._save_periodically())
        elif not playing and self._saver is not None:
            self._saver.cancel()
            self._saver = None

    async def _save_periodically(self):
        while True:
            await asyncio.sleep(RESUME_EVERY)
            await self.save_resume()

    async def stop(self):
        """Save the position and pause before the service exits."""
        if self._saver:
            self._saver.cancel()
        await self.save_resume()
        log.info("saved resume at %s", time.strftime("%H:%M:%S"))
