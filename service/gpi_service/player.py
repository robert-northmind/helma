"""Playback through MPD.

The service owns what is loaded: MPD's queue always holds exactly the tracks
of one item, so MPD's song index is the track index. At start the last played
item is only "cued": reported as paused at its resume point while MPD stays
empty, so nothing can play until a button press. Resume positions are
saved on pause, track change, item change, every RESUME_EVERY seconds while
playing, and on shutdown. If MPD is already gone (it stops in parallel with
the service), the position is extrapolated from the last status.

Only a real end of the item (MPD stops after its last track, without an
error) rewinds it; an output error (e.g. the sound card failed to open)
keeps the resume point.
"""

import asyncio
import logging
import time
from collections.abc import Callable

from .store import Store, volume_cap
from .telemetry import TELEMETRY

log = logging.getLogger(__name__)

RESUME_EVERY = 15.0  # s
RESTART_WITHIN = 3.0  # s; "previous" later than this restarts the track

# MPD's outputs (system/mpd.conf) for each place the sound can go (audio.py).
OUTPUTS = {"speaker": "GPi speaker/headphones", "bluetooth": "Bluetooth"}


class Player:
    def __init__(self, mpd, store: Store, on_state: Callable[[dict], None]):
        self.mpd = mpd
        self.store = store
        self.on_state = on_state
        self.item_id: str | None = None
        self._status: dict = {}
        self._status_at = 0.0  # monotonic time of _status
        self._saver: asyncio.Task | None = None
        self._sent: tuple[dict, float] | None = None  # last state sent, monotonic time
        self._cued: tuple[int, float] | None = None  # (track, position) while cued
        # Set once MPD is connected and start() ran; commands wait for it.
        self.ready = asyncio.Event()
        # Part of the cap to play at, 0 to 1: the listening timer fades out.
        self.fade = 1.0

    async def start(self):
        """Start idle: nothing loaded, nothing playing (never autoplay)."""
        await self.mpd.stop()
        await self.mpd.clear()
        # MPD's state file brings back the outputs of its last run: here the
        # ones for where the sound goes now.
        route = self.store.audio_route
        await self.use_output(route)
        last = self.store.last_played()
        if last is not None:
            self.item_id = last
            self._cued = self.store.resume(last)
        await self._refresh()
        self.ready.set()
        if self.store.audio_route != route:  # moved meanwhile (Bluetooth at boot)
            await self.use_output(self.store.audio_route)

    async def apply_volume_cap(self, always: bool = False):
        """MPD's volume stays at the cap: the case's wheel turns down from
        there, and nothing else changes it. always: also when MPD reports it
        already (an output just switched on may not be there yet)."""
        cap = round(volume_cap(self.store) * self.fade)
        status = await self.mpd.status()
        if always or int(status.get("volume", -1)) != cap:
            await self.mpd.setvol(cap)

    async def use_output(self, route: str):
        """Plays through the output for `route` ("speaker" or "bluetooth")
        only, at its cap. The new one is on before the old one goes off."""
        outputs = {o.get("outputname"): o for o in await self.mpd.outputs()}
        want = OUTPUTS.get(route, OUTPUTS["speaker"])
        if want not in outputs:
            log.warning("MPD has no output %r; using the speaker", want)
            want = OUTPUTS["speaker"]
        ordered = sorted(outputs.items(), key=lambda o: o[0] != want)
        for name, output in ordered:
            on = name == want
            if (output.get("outputenabled") == "1") != on:
                switch = self.mpd.enableoutput if on else self.mpd.disableoutput
                await switch(int(output["outputid"]))
        await self.apply_volume_cap(always=True)

    async def watch(self):
        """Follow MPD events until cancelled."""
        async for changed in self.mpd.idle(["player", "mixer"]):
            if "mixer" in changed:
                await self.apply_volume_cap()
            if "player" in changed:
                await self._refresh()

    # Commands

    async def play(self, item_id: str, track: int | None = None):
        """Loads [item_id] at its resume point, or at the start of [track]
        (a song picked from its list), and plays. Already loaded: only
        resumes, or jumps to [track]."""
        await self.ready.wait()
        tracks = self.store.tracks(item_id)
        if track is not None and not 0 <= track < len(tracks):
            log.warning("play: no track %r in %r", track, item_id)
            return
        if item_id == self.item_id and self._cued is None:
            if track is not None:
                # Not seek: that keeps a paused player paused.
                await self.mpd.play(track)
                await self._refresh()
            elif self._status.get("state") != "play":
                await self.toggle()
            return
        if not tracks:
            log.warning("play: unknown or empty item %r", item_id)
            return
        if self._cued is None:
            await self.save_resume()
        self._cued = None
        if track is not None:
            position = 0.0
        else:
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
        await self.ready.wait()
        state = self._status.get("state")
        if self.item_id is None:
            return
        if self._cued is not None:
            await self.play(self.item_id)
            return
        if state == "play":
            await self.mpd.pause(1)
        elif state == "pause":
            await self.mpd.pause(0)
        else:
            await self.mpd.play(0)

    async def release(self):
        """Another player takes over (spotify.py): keep the resume point,
        stop, and let go of the item."""
        if self.item_id is None:
            return
        loaded = self._cued is None and self.ready.is_set()
        if loaded:
            await self.save_resume()
        self.item_id, self._cued = None, None
        if loaded:
            await self.mpd.stop()
            await self.mpd.clear()
            await self._refresh()

    async def pause(self):
        """Stop the sound if it plays; nothing else changes."""
        await self.ready.wait()
        if self.item_id is not None and self._cued is None and self._status.get("state") == "play":
            await self.mpd.pause(1)

    async def forget_missing(self):
        """After a rescan: the loaded item was deleted (upload page)."""
        if self.item_id is None or self.store.item(self.item_id) is not None:
            return
        self.item_id, self._cued = None, None
        if self.ready.is_set():
            await self.mpd.stop()
            await self.mpd.clear()
            await self._refresh()
        else:
            self._send_if_changed(self.state())

    async def next(self):
        await self.ready.wait()
        if self.item_id is None or self._cued is not None:
            return
        song = int(self._status.get("song", 0))
        if song + 1 < int(self._status.get("playlistlength", 0)):
            await self.mpd.next()

    async def seek_by(self, delta: float):
        """Move within the current track (hold left/right); stays inside it."""
        await self.ready.wait()
        if self.item_id is None or self._cued is not None or self._status.get("state") == "stop":
            return
        elapsed = float(self._status.get("elapsed", 0))
        duration = float(self._status.get("duration", 0))
        target = max(0.0, elapsed + delta)
        if duration:
            target = min(target, max(0.0, duration - 1))
        await self.mpd.seekcur(f"{target:.1f}")

    async def previous(self):
        await self.ready.wait()
        if self.item_id is None or self._cued is not None:
            return
        if float(self._status.get("elapsed", 0)) > RESTART_WITHIN or int(self._status.get("song", 0)) == 0:
            await self.mpd.seekcur("0")
        else:
            await self.mpd.previous()

    async def save_resume(self):
        if self.item_id is None or self._cued is not None:
            return
        try:
            status = await self.mpd.status()
        except Exception as err:  # MPD gone: python-mpd2's ConnectionError
            log.warning("MPD unreachable (%r); saving the last known position", err)
            status = self._extrapolated()
        if status.get("state") == "stop":
            return  # finished or never started: _refresh already handled it
        self.store.save_resume(self.item_id, int(status.get("song", 0)), float(status.get("elapsed", 0)))

    # State

    def state(self) -> dict:
        s = self._status
        tracks = self.store.tracks(self.item_id) if self.item_id else []
        if self._cued is not None:
            index, position = self._cued
            s = {"song": index, "elapsed": position, "state": "pause"}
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

    def _extrapolated(self) -> dict:
        s = dict(self._status)
        if s.get("state") == "play":
            elapsed = float(s.get("elapsed", 0)) + time.monotonic() - self._status_at
            duration = float(s.get("duration") or 0)
            s["elapsed"] = min(elapsed, duration) if duration else elapsed
        return s

    async def _refresh(self):
        old = self._status
        self._status = await self.mpd.status()
        self._status_at = time.monotonic()
        new = self._status
        if self.item_id is not None and self._cued is None:
            if "error" in new:
                log.warning("MPD error: %s", new["error"])
                TELEMETRY.count("gpi.playback.errors", unit="{error}", description="MPD playback errors")
                await self.mpd.clearerror()
            if new.get("state") == "stop" and old.get("state") in ("play", "pause"):
                last = int(old.get("song", -1)) == int(old.get("playlistlength", 0)) - 1
                if last and "error" not in new:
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
        """Save the position before the service exits."""
        if self._saver:
            self._saver.cancel()
        if self.ready.is_set():
            await self.save_resume()
        log.info("saved resume at %s", time.strftime("%H:%M:%S"))
