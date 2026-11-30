"""Fallback for the case's power switch: power off when it reads off.

Normally the kernel turns the switch (GPIO26, low when off) into a power key
and logind shuts down at once (gpio-shutdown in config.txt). But some
pictures on the display (the Manage library QR code) make GPIO26 flicker
tens of thousands of times a second while the switch is off: the key's
debounce never settles, no key press arrives, and the case cuts power only
after its own timeout, up to minutes later. The level still reads low
almost always, so this samples it and powers off once it has read low for
a second.

The pin belongs to the kernel's driver, so it is read straight from the GPIO
level register through /dev/gpiomem (group gpio).
"""

import asyncio
import logging
import mmap
import os
import struct
from collections.abc import Awaitable, Callable

log = logging.getLogger(__name__)

GPIOMEM = "/dev/gpiomem"
GPLEV0 = 0x34  # BCM2835 GPIO pin level register, pins 0-31
PIN = 26
INTERVAL = 0.1  # s between samples
OFF_FOR = 1.0  # s of low readings before powering off


class GpioMem:
    """Reads a pin's level without claiming it."""

    def __init__(self, path: str = GPIOMEM):
        fd = os.open(path, os.O_RDWR | os.O_SYNC)
        try:
            self._mem = mmap.mmap(fd, 4096)
        finally:
            os.close(fd)

    def level(self, pin: int) -> bool:
        return bool(struct.unpack_from("<I", self._mem, GPLEV0)[0] >> pin & 1)


async def power_off():
    proc = await asyncio.create_subprocess_exec("systemctl", "poweroff", "--no-wall")
    await proc.wait()


async def run(
    level: Callable[[], bool],
    off: Callable[[], Awaitable[None]] = power_off,
    interval: float = INTERVAL,
    off_for: float = OFF_FOR,
):
    """Powers off after `off_for` seconds of the switch reading off."""
    low = 0
    while True:
        low = 0 if level() else low + 1
        if low * interval >= off_for:
            log.info("power switch off for %.1f s without a shutdown: powering off", off_for)
            await off()
            return
        await asyncio.sleep(interval)


def reader() -> Callable[[], bool] | None:
    """Reads the switch's level (False: off). None without /dev/gpiomem
    (the Mac)."""
    if not os.path.exists(GPIOMEM):
        return None
    try:
        gpio = GpioMem()
    except OSError as err:
        log.warning("can't read the power switch: %s", err)
        return None
    return lambda: gpio.level(PIN)


async def is_off(level: Callable[[], bool] | None, reads: int = 5, interval: float = 0.01) -> bool:
    """Whether the switch reads off now: most of a few reads, since it may
    flicker (see above). False when it can't be read."""
    if level is None:
        return False
    low = 0
    for _ in range(reads):
        low += not level()
        await asyncio.sleep(interval)
    return low * 2 > reads


async def watch(level: Callable[[], bool] | None):
    """Does nothing when the switch can't be read. Never returns (the
    service stops when a task ends); after powering off it waits for the
    SIGTERM."""
    if level is not None:
        await run(level)
    await asyncio.Event().wait()
