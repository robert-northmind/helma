"""Listening timer: "you can listen for 20 more minutes".

A parent starts it from the UI's Parent mode → Timer with a length and what
happens at the end (`mode`):

- `alarm`: the sound fades out and stops, a jingle and "Time's up!" play,
  and the UI shows "Time's up" until a button is pressed. Then the GPi
  works as before; the jingle is for the grown-ups to hear.
- `lock`: the same, and then the GPi stays locked: nothing plays (not from
  the Spotify app either, nor the learning games' speech) and the UI shows
  a lock screen until the parent PIN is entered there. That cancels the
  timer, or starts another one ("10 more minutes").

Two minutes before the end (when the timer is longer than that) a chime and
"Two more minutes!" play: playback pauses for them and goes on afterwards.

The timer counts on the monotonic clock: the Pi has no clock battery, so
the wall clock can jump when it syncs. A service restart within the same
boot carries on with the time left. Switching the GPi off doesn't stop
the timer: a lock timer that ran across a boot locks at start, and an
alarm one ends without the alarm.

Settings: `timer` "<boot id> <monotonic deadline> <mode>" while one runs,
`timer_locked` "1" while locked, `timer_minutes` and `timer_mode` the
lengths and mode picked last (the UI's starting values).
"""

import asyncio
import logging
import time
from collections.abc import Callable
from pathlib import Path

from .store import Store, current_language

log = logging.getLogger(__name__)

MODES = ("alarm", "lock")
MAX_MINUTES = 180
WARN_S = 120  # the chime, this long before the end
FADE_S = 4.0  # the sound fades out over this long at the end
# Clip names (app/assets/learn/<language>/, scripts/make_learn_speech.py).
WARN_CLIPS = ["timer_chime", "timer_soon"]
END_CLIPS = ["timer_jingle", "timer_up"]

_BOOT_ID = Path("/proc/sys/kernel/random/boot_id")


def boot_id() -> str:
    """Changes with every boot; "" where there is none (the Mac)."""
    try:
        return _BOOT_ID.read_text().strip()
    except OSError:
        return ""


class ListenTimer:
    def __init__(
        self,
        store: Store,
        players,
        speech,
        send: Callable[[dict], None],
        *,
        boot: str | None = None,
        clock: Callable[[], float] = time.monotonic,
        warn_s: float = WARN_S,
        fade_s: float = FADE_S,
    ):
        """players: pause(), resume(), playing, fade_out(seconds) and an
        `allowed` hook this sets (players.py). speech: say() and stop()
        (speech.py), or None for silence. send: the UI's WebSocket."""
        self.store = store
        self.players = players
        self.speech = speech
        self.send = send
        self.boot = boot_id() if boot is None else boot
        self.clock = clock
        self.warn_s = warn_s
        self.fade_s = fade_s
        self.state = "off"  # off | running | done | locked
        self.mode = self.last_mode()
        self._deadline = 0.0
        self._task: asyncio.Task | None = None
        self._sound: asyncio.Task | None = None
        players.allowed = lambda: self.state != "locked"

    # What the UI asks for

    def last_minutes(self) -> int:
        try:
            return min(MAX_MINUTES, max(1, int(self.store.setting("timer_minutes"))))
        except ValueError:
            return 20

    def last_mode(self) -> str:
        mode = self.store.setting("timer_mode")
        return mode if mode in MODES else MODES[0]

    def left_s(self) -> int | None:
        if self.state != "running":
            return None
        return max(0, round(self._deadline - self.clock()))

    def message(self) -> dict:
        """The UI's view, also sent on each change: state, mode (the
        running or last one) and seconds left while running."""
        return {"type": "timer", "state": self.state, "mode": self.mode, "left": self.left_s()}

    def info(self) -> dict:
        """GET /api/timer: message() and the lengths picked last."""
        return {**self.message(), "minutes": self.last_minutes(), "lastMode": self.last_mode()}

    # Starting and stopping

    def resume(self):
        """At service start: carry on with what was stored."""
        if self.store.setting("timer_locked") == "1":
            self.mode = "lock"
            self.state = "locked"
            return
        stored = self.store.setting("timer").split()
        if len(stored) != 3 or stored[2] not in MODES:
            return
        boot, deadline, mode = stored
        try:
            deadline_s = float(deadline)
        except ValueError:
            return
        self.mode = mode
        if boot != self.boot:
            # Switched off meanwhile: no telling how long ago.
            self.store.set_setting("timer", "")
            if mode == "lock":
                log.info("timer: ran across a boot, locked")
                self._lock()
            return
        self._run(deadline_s)

    def start(self, seconds: float, mode: str):
        """A new timer; replaces one that runs and ends a lock."""
        if mode not in MODES:
            raise ValueError(f"mode must be one of {', '.join(MODES)}")
        self._cancel_task()
        self.mode = mode
        self.store.set_setting("timer_locked", "")
        deadline = self.clock() + seconds
        self.store.set_setting("timer", f"{self.boot} {deadline:.3f} {mode}")
        log.info("timer: %d s, %s", seconds, mode)
        self._run(deadline)

    def remember(self, minutes: int, mode: str):
        self.store.set_setting("timer_minutes", str(minutes))
        self.store.set_setting("timer_mode", mode)

    def cancel(self):
        """No timer and no lock (the PIN was given, or a parent changed
        their mind)."""
        was = self.state
        self._cancel_task()
        self.store.set_setting("timer", "")
        self.store.set_setting("timer_locked", "")
        self.state = "off"
        if was != "off":
            log.info("timer: cancelled (%s)", was)
            self.send(self.message())

    def dismiss(self):
        """The alarm's "Time's up" was seen."""
        if self.state == "done":
            self.state = "off"
            self.send(self.message())

    async def close(self):
        self._cancel_task()
        if self._sound is not None:
            self._sound.cancel()

    # Running

    def _run(self, deadline: float):
        self._deadline = deadline
        self.state = "running"
        self.send(self.message())
        self._task = asyncio.create_task(self._wait())

    def _cancel_task(self):
        if self._task is not None and self._task is not asyncio.current_task():
            self._task.cancel()
        self._task = None

    async def _wait(self):
        warn_in = self._deadline - self.warn_s - self.clock()
        if warn_in > 0:
            await asyncio.sleep(warn_in)
            self._play_sound(self._warn())
        await asyncio.sleep(max(0.0, self._deadline - self.clock()))
        await self._end()

    async def _warn(self):
        was_playing = self.players.playing
        await self._say(WARN_CLIPS)
        if was_playing and self.state == "running":
            await self.players.resume()

    async def _end(self):
        self._task = None
        self.store.set_setting("timer", "")
        log.info("timer: time's up (%s)", self.mode)
        if self.mode == "lock":
            self._lock()
        else:
            self.state = "done"
            self.send(self.message())
        if self._sound is not None:
            self._sound.cancel()  # the warning, on a short timer
        if self.speech is not None:
            await self.speech.stop()  # a learning game
        await self.players.fade_out(self.fade_s)
        self._play_sound(self._say(END_CLIPS))

    def _lock(self):
        self.state = "locked"
        self.store.set_setting("timer_locked", "1")
        self.send(self.message())

    async def _say(self, clips: list[str]):
        if self.speech is None:
            return
        try:
            await self.speech.say(clips, current_language(self.store), before=self.players.pause)
        except Exception as err:  # never let a sound take the timer down
            log.warning("timer sound: %s", err)

    def _play_sound(self, coro):
        """Sounds run on their own, so cancelling the timer doesn't cut the
        jingle, and a newer sound replaces an older one."""
        if self._sound is not None:
            self._sound.cancel()
        self._sound = asyncio.create_task(coro)
