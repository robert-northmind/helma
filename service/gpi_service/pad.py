"""Read the case's gamepad with evdev and report semantic button actions.

The case's controller is an X-Box 360-style USB pad (see docs/poc/
stage1-results.md, Part 7). The star button sends BTN_START like Start; the
flag button is BTN_MODE. Only presses are reported, not releases.
"""

import asyncio
import logging
from collections.abc import Callable

log = logging.getLogger(__name__)

PAD_NAME = "Microsoft X-Box 360 pad"
RETRY = 2.0  # s between attempts while the pad is missing


async def run(on_action: Callable[[str], None], name: str = PAD_NAME):
    import evdev  # Linux only; imported here so the rest runs on the Mac
    from evdev import ecodes as e

    buttons = {
        e.BTN_SOUTH: "a",
        e.BTN_EAST: "b",
        e.BTN_NORTH: "x",
        e.BTN_WEST: "y",
        e.BTN_SELECT: "select",
        e.BTN_START: "start",
        e.BTN_MODE: "home",
    }
    hats = {e.ABS_HAT0X: ("left", "right"), e.ABS_HAT0Y: ("up", "down")}

    while True:
        pad = next((d for d in map(evdev.InputDevice, evdev.list_devices()) if d.name == name), None)
        if pad is None:
            await asyncio.sleep(RETRY)
            continue
        log.info("pad: %s", pad.path)
        try:
            async for ev in pad.async_read_loop():
                if ev.type == e.EV_KEY and ev.value == 1 and ev.code in buttons:
                    on_action(buttons[ev.code])
                elif ev.type == e.EV_ABS and ev.code in hats and ev.value:
                    on_action(hats[ev.code][0 if ev.value < 0 else 1])
        except OSError as err:  # unplugged or the case reset its controller
            log.warning("pad lost: %s", err)
        finally:
            pad.close()
