"""A Soloist that behaves like the real one did on the device (docs/poc/
spotify.md), without a socket: commands change its playback and report it.

Time doesn't pass on its own: positions only move by `seek` and `at()`.
"""

import asyncio
import time

from gpi_service.soloist import Soloist


def entity(uri: str, name: str, duration: float = 0.0) -> dict:
    kind = uri.split(":")[1]
    decorations = {"identity": {"name": name}, "creators": [{"entity": {"uri": "spotify:artist:a", "decorations": {"identity": {"name": "Some Artist"}}}}], "visual_identity": {"cover": [{"url": f"https://covers/{uri}", "size": "large"}]}}
    if duration:
        decorations["playback"] = {"duration_ms": int(duration * 1000)}
    return {"uri": uri, "entity_type": kind, "decorations": decorations}


class FakeSoloist(Soloist):
    def __init__(self, contexts: dict[str, tuple[str, list[tuple[str, str, float]]]]):
        # {context uri: (name, [(track uri, title, duration)])}
        super().__init__("ws://fake")
        self.contexts = contexts
        self.connected = True
        self.logged_in = True
        self.sent: list[tuple] = []  # commands, as (name, fields)
        self.context_now: str | None = None
        self.index = 0
        self.state = "idle"
        self.ms = 0
        self.vol = 40
        self.shuffled = False
        # Audiobooks: {context uri: track to start at, position in ms}
        self.own_place: dict[str, tuple[int, int]] = {}
        self.placeholders = 0  # answers to queue() before the chapters are looked up
        self.late_item = False  # started while paused, a context first shows with an empty item
        self._report()

    def _tracks(self):
        return self.contexts[self.context_now][1] if self.context_now else []

    def _report(self):
        if not self.context_now:
            self.playback = {"status": "idle", "volume": self.vol, "options": {"shuffle": self.shuffled, "repeat": "off"}}
        else:
            uri, title, duration = self._tracks()[self.index]
            self.playback = {
                "type": "playback_state",
                "status": self.state,
                "item": entity(uri, title, duration),
                "context": entity(self.context_now, self.contexts[self.context_now][0]),
                # Speed 0 also while playing: the tests' time stands still.
                "position": {"position_ms": self.ms, "timestamp_ms": time.time() * 1000, "speed": 0},
                "volume": self.vol,
                "options": {"shuffle": self.shuffled, "repeat": "off"},
            }
        self.on_change()

    async def command(self, name: str, **fields) -> bool:
        if not self.available:
            return False
        self.sent.append((name, fields))
        match name:
            case "play":
                if "uri" in fields and fields["uri"] not in self.contexts:
                    return True  # like the real one: accepted, nothing happens
                if "uri" in fields:
                    if self.late_item and self.state == "paused" and self.context_now != fields["uri"]:
                        self.playback = self.playback | {"status": "playing", "context": entity(fields["uri"], self.contexts[fields["uri"]][0]), "item": {"uri": "", "decorations": {}}}
                        self.context_now, (self.index, self.ms) = fields["uri"], self.own_place.get(fields["uri"], (0, 0))
                        self.state = "playing"
                        asyncio.get_running_loop().call_later(0.1, self._report)
                        return True
                    self.context_now, (self.index, self.ms) = fields["uri"], self.own_place.get(fields["uri"], (0, 0))
                if self.context_now:
                    self.state = "playing"
            case "pause":
                if self.context_now:
                    self.state = "paused"
            case "skip_next":
                if self.index + 1 < len(self._tracks()):
                    self.index, self.ms = self.index + 1, 0
                else:
                    self.finish()
                    return True
            case "skip_prev":
                if self.ms > 3000 or self.index == 0:
                    self.ms = 0
                else:
                    self.index, self.ms = self.index - 1, 0
            case "seek":
                self.ms = fields["position_ms"]
            case "set_volume":
                self.vol = fields["volume"]
            case "set_shuffle":
                self.shuffled = fields["enabled"]
        self._report()
        return True

    async def queue(self):
        if not self.context_now:
            return None
        tracks = self._tracks()
        if not self.context_now.startswith("spotify:show:"):
            return [entity(*t) for t in tracks]
        # An audiobook: only the chapters around the current one have names,
        # and at first the others aren't there at all.
        if self.placeholders:
            self.placeholders -= 1
            hole = {"uri": "spotify:meta:node_rules_placeholder", "decorations": {}}
            return [hole, entity(*tracks[self.index]), hole]
        return [entity(t[0], t[1], t[2] if n == self.index else 0) if abs(n - self.index) <= 1 else {"uri": t[0], "entity_type": "episode", "decorations": {}} for n, t in enumerate(tracks)]

    # For tests

    def at(self, seconds: float):
        """Playback got this far into the track."""
        self.ms = int(seconds * 1000)
        self._report()

    def track_ends(self):
        """The current track played to its end."""
        if self.index + 1 < len(self._tracks()):
            self.index, self.ms = self.index + 1, 0
            self._report()
        else:
            self.finish()

    def finish(self):
        """The end of the context: back to its first track, paused."""
        self.index, self.ms, self.state = 0, 0, "paused"
        self._report()

    def cast(self, uri: str):
        """A phone starts something on Helma."""
        self.context_now, self.index, self.ms, self.state = uri, 0, 0, "playing"
        self._report()

    def phone_volume(self, volume: int):
        self.vol = volume
        self._report()

    def drop(self):
        """Soloist stopped, or Wi-Fi went."""
        self.connected, self.logged_in, self.playback = False, False, {}
        self.on_change()
