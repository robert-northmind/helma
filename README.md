# GPi music player

A kids' music and audiobook player built from a Retroflag GPi Case 2W and a Raspberry Pi Zero 2 W.

## Parts

- Retroflag GPi Case 2W (3″ 640×480 screen, D-pad and buttons, volume wheel, speaker, 2800 mAh battery, USB-to-DC cable)
- Raspberry Pi Zero 2 W **without a soldered header**. The case contacts the GPIO pads with pogo pins, so a Zero 2 WH won't fit.
- microSD card, 16 GB or more. A high-endurance card is recommended.
- 5 V USB-A charger for the case's USB-to-DC cable
- For setup: a computer with a microSD reader, and a micro-USB cable for the first boot outside the case

No soldering needed. The case includes a screwdriver.

## Getting started

The project is a proof of concept. Its working docs live in [docs/poc/](docs/poc/) and will be replaced by a proper setup guide once it's clear what works.

1. Read [docs/poc/plan.md](docs/poc/plan.md): goals, stack, power safety, updates, stages.
2. Follow [docs/poc/stage1-guide.md](docs/poc/stage1-guide.md) to assemble the case and get the display, audio, buttons and safe shutdown working.
3. Run the player: UI in [app/](app/README.md), device service in [service/](service/README.md); results in [docs/poc/stage2-results.md](docs/poc/stage2-results.md).
4. Install it on the device so it starts on boot, with a boot splash:
   - once, on the Pi: copy `scripts/`, `system/` and `app/assets/` over and run `sudo sh scripts/setup_device.sh`;
   - for each new version, on the Mac: `scripts/build_release.sh app`, then `scripts/deploy.sh <ssh target>`.

   Details in [docs/poc/stage3-results.md](docs/poc/stage3-results.md).

Stack: Raspberry Pi OS Lite 64-bit, Flutter UI via flutter-pi, Python device service (MPD, evdev, NetworkManager, BlueZ, updater).
