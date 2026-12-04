"""Just enough of python-mpd2's asyncio client for the tests.

Time doesn't pass on its own: tests move playback with `finish_song()`.
"""

import asyncio


class FakeMPD:
    def __init__(self, songs: dict[str, list[tuple[str, str, float]]]):
        # {directory: [(file, title, duration)]}
        self.songs = songs
        self.queue: list[str] = []
        self.state = "stop"
        self.song = 0
        self.elapsed = 0.0
        self.volume = 100
        # Like system/mpd.conf; tests may change them.
        self.outputs_on = {"GPi speaker/headphones": True, "Bluetooth": False}
        self._events: asyncio.Queue[list[str]] = asyncio.Queue()

    def _changed(self, *subsystems):
        self._events.put_nowait(list(subsystems))

    def _duration(self, file):
        # 0 for a queued file deleted since (MPD keeps what it knew).
        return next((d for songs in self.songs.values() for f, _, d in songs if f == file), 0.0)

    error: str | None = None  # set by tests: an output error
    connected = True

    async def status(self):
        if not self.connected:
            raise ConnectionError("Can not send command to disconnected client")
        s = {"state": self.state, "volume": str(self.volume), "playlistlength": str(len(self.queue))}
        if self.error:
            s["error"] = self.error
        if self.queue and self.state != "stop":
            s |= {
                "song": str(self.song),
                "elapsed": f"{self.elapsed:.3f}",
                "duration": f"{self._duration(self.queue[self.song]):.3f}",
            }
        return s

    async def clearerror(self):
        self.error = None

    def fail_output(self, error="Failed to open ALSA device"):
        """Like MPD when the sound card fails: stop with an error."""
        self.state, self.elapsed, self.error = "stop", 0.0, error
        self._changed("player")

    async def update(self):
        return "1"

    async def lsinfo(self):
        return [{"directory": d} for d in self.songs]

    async def listallinfo(self, directory):
        return [{"directory": directory}] + [
            {"file": f, "title": t, "duration": str(d)} for f, t, d in self.songs[directory]
        ]

    async def idle(self, subsystems):
        while True:
            changed = [s for s in await self._events.get() if s in subsystems]
            if changed:
                yield changed

    async def stop(self):
        self.state, self.elapsed = "stop", 0.0
        self._changed("player")

    async def clear(self):
        self.queue, self.state = [], "stop"
        self._changed("playlist", "player")

    async def add(self, file):
        self.queue.append(file)

    async def seek(self, song, position):
        # Like MPD: starts a stopped player, but a paused one stays paused.
        self.song, self.elapsed = int(song), float(position)
        self.state = "pause" if self.state == "pause" else "play"
        self._changed("player")

    async def seekcur(self, position):
        self.elapsed = float(position)
        self._changed("player")

    async def play(self, song=None):
        if song is not None:
            self.song, self.elapsed = int(song), 0.0
        self.state = "play"
        self._changed("player")

    async def pause(self, on):
        self.state = "pause" if int(on) else "play"
        self._changed("player")

    async def next(self):
        if self.song + 1 < len(self.queue):
            self.song, self.elapsed = self.song + 1, 0.0
        else:
            self.state, self.elapsed = "stop", 0.0
        self._changed("player")

    async def previous(self):
        self.song, self.elapsed = max(0, self.song - 1), 0.0
        self._changed("player")

    async def outputs(self):
        return [
            {"outputid": str(i), "outputname": name, "plugin": "alsa", "outputenabled": "1" if on else "0"}
            for i, (name, on) in enumerate(self.outputs_on.items())
        ]

    async def enableoutput(self, output_id):
        name = list(self.outputs_on)[int(output_id)]
        self.outputs_on[name] = True
        self._changed("output")

    async def disableoutput(self, output_id):
        name = list(self.outputs_on)[int(output_id)]
        self.outputs_on[name] = False
        self._changed("output")

    async def setvol(self, volume):
        self.volume = int(volume)
        self._changed("mixer")

    def advance(self, seconds: float):
        self.elapsed += seconds

    async def finish_song(self):
        await self.next()

    def disconnect(self):
        pass
