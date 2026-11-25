"""Screen sleep: the UI shows black after a while without a button press.

The Pi can't turn the case's backlight off (docs/poc/stage1-results.md,
Part 5e), so "asleep" only means the UI draws black; music keeps playing.
The first press while asleep only wakes the screen: it and its release are
swallowed, so a child can't skip a track by accident. The volume wheel is
hardware-only and never seen here.

One timer, restarted on each press or release; nothing runs while waiting.
"""

import asyncio
import logging
from collections.abc import Callable

log = logging.getLogger(__name__)


class Screen:
    def __init__(self, sleep_after: float, send: Callable[[dict], None]):
        """`sleep_after` seconds without input; 0 or less: never sleep."""
        self.sleep_after = sleep_after
        self.send = send
        self.on = True
        self._swallow: set[str] = set()  # wake presses whose release is still due
        self._timer: asyncio.TimerHandle | None = None
        self._restart()

    def message(self) -> dict:
        return {"type": "screen", "on": self.on}

    def button(self, action: str, pressed: bool) -> bool:
        """Note a press or release; returns whether to pass it on to the UI."""
        self._restart()
        if not pressed:
            if action in self._swallow:
                self._swallow.discard(action)
                return False
            return True
        if self.on:
            return True
        self.on = True
        self._swallow.add(action)
        log.info("screen on")
        self.send(self.message())
        return False

    def set_sleep_after(self, seconds: float):
        """A new setting: counts from now. Never puts the screen to sleep at
        once (it is on while Settings shows)."""
        self.sleep_after = seconds
        self._restart()

    def close(self):
        if self._timer is not None:
            self._timer.cancel()

    def _restart(self):
        self.close()
        if self.sleep_after > 0:
            self._timer = asyncio.get_running_loop().call_later(self.sleep_after, self._sleep)

    def _sleep(self):
        self._timer = None
        if self.on:
            self.on = False
            log.info("screen off")
            self.send(self.message())
