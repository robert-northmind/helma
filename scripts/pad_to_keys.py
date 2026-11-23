#!/usr/bin/env python3
"""Stage 1 probe: re-emit the GPi case gamepad as keyboard keys.

flutter-pi reads input through libinput, which ignores joysticks, so the
case's X-Box 360-style pad never reaches a Flutter app. This reads the pad
with evdev and sends key events through a virtual uinput keyboard.

Needs python3-evdev and write access to /dev/uinput (run with sudo).
"""

import sys

import evdev
from evdev import UInput, ecodes as e

PAD_NAME = "Microsoft X-Box 360 pad"

BUTTONS = {
    e.BTN_SOUTH: e.KEY_ENTER,  # A
    e.BTN_EAST: e.KEY_ESC,  # B
    e.BTN_NORTH: e.KEY_X,  # X
    e.BTN_WEST: e.KEY_Y,  # Y
    e.BTN_SELECT: e.KEY_TAB,
    e.BTN_START: e.KEY_SPACE,
    e.BTN_MODE: e.KEY_HOME,
}
HATS = {
    e.ABS_HAT0X: (e.KEY_LEFT, e.KEY_RIGHT),
    e.ABS_HAT0Y: (e.KEY_UP, e.KEY_DOWN),
}


def find_pad():
    for path in evdev.list_devices():
        dev = evdev.InputDevice(path)
        if dev.name == PAD_NAME:
            return dev
    sys.exit(f"{PAD_NAME!r} not found")


def main():
    pad = find_pad()
    keys = list(BUTTONS.values()) + [k for pair in HATS.values() for k in pair]
    ui = UInput({e.EV_KEY: keys}, name="gpi-pad-keys")
    held = {}  # hat axis -> key currently down
    print(f"{pad.path} -> {ui.device.path}", flush=True)
    for ev in pad.read_loop():
        if ev.type == e.EV_KEY and ev.code in BUTTONS and ev.value in (0, 1):
            ui.write(e.EV_KEY, BUTTONS[ev.code], ev.value)
        elif ev.type == e.EV_ABS and ev.code in HATS:
            if ev.code in held:
                ui.write(e.EV_KEY, held.pop(ev.code), 0)
            if ev.value:
                key = HATS[ev.code][0 if ev.value < 0 else 1]
                ui.write(e.EV_KEY, key, 1)
                held[ev.code] = key
        else:
            continue
        ui.syn()


if __name__ == "__main__":
    main()
