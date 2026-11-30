"""A small sound when the GPi starts and one when it is switched off.

The clips (`power_on`, `power_off`) are kept with the learning games' and
play like them, held to the max volume (speech.py).

On: once for each boot, when the service is ready (the UI shows home about
then), so not after a deploy or a crash. Off: when the service is told to
stop and the case's switch reads off, so not for a deploy, a restart or a
reboot. The shutdown waits for it, OFF_TIMEOUT at most.
"""

import asyncio
import logging
from collections.abc import Awaitable, Callable
from pathlib import Path

from .store import Store, current_language

log = logging.getLogger(__name__)

# There once the sound card is: the service may start before it.
CARD = Path("/proc/asound/Headphones")
CARD_TIMEOUT = 10.0  # s
OFF_TIMEOUT = 3.0  # s; well within gpi-service.service's TimeoutStopSec


class PowerSounds:
    def __init__(
        self,
        store: Store,
        speech,
        switched_off: Callable[[], Awaitable[bool]],
        boot: str,
        card: Path = CARD,
    ):
        """speech: say() (speech.py), one of its own: the games' is stopped
        when the service stops. boot: changes with every boot; "": no
        sound at start (the Mac)."""
        self.store = store
        self.speech = speech
        self.switched_off = switched_off
        self.boot = boot
        self.card = card

    async def on(self):
        if not self.boot or self.store.setting("power_on_boot") == self.boot:
            return
        # Before it plays, so a service that keeps crashing doesn't repeat it.
        self.store.set_setting("power_on_boot", self.boot)
        try:
            async with asyncio.timeout(CARD_TIMEOUT):
                while not self.card.exists():
                    await asyncio.sleep(0.2)
            if not await self.switched_off():
                await self._say("power_on")
        except Exception as err:  # a sound never takes the service down
            log.warning("start sound: %r", err)

    async def off(self):
        try:
            async with asyncio.timeout(OFF_TIMEOUT):
                if await self.switched_off():
                    await self._say("power_off")
        except Exception as err:  # nor keeps it from stopping
            log.warning("switch-off sound: %r", err)

    async def _say(self, clip: str):
        log.info("playing %s", clip)
        await self.speech.say([clip], current_language(self.store))
