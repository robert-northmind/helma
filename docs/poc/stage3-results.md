# Stage 3 results

Boot, robustness and battery. No usernames, hostnames, IPs or Wi-Fi details.

## Autostart

[`scripts/setup_device.sh`](../../scripts/setup_device.sh) (run once with sudo on the Pi) creates a `gpi` system user, `/opt/gpi` and `/var/lib/gpi`, and installs the units in [`system/`](../../system/). [`scripts/deploy.sh`](../../scripts/deploy.sh) installs a release from the Mac without sudo: `/opt/gpi/releases/<version>`, an atomic switch of `/opt/gpi/current`, restart of the units (allowed by a polkit rule for the `sudo` group), newest three releases kept.

| Unit | Runs | Starts after |
|---|---|---|
| `gpi-ui` | `flutter-pi --release` | the display device (`dev-dri-card0.device`), not `basic.target` or the network |
| `gpi-service` | `python3 -m gpi_service` | root remounted read-write and udev; answers from the saved library at once, connects to MPD in the background |
| `gpi-mpd` | MPD with [`system/mpd.conf`](../../system/mpd.conf) | `sound.target` |

All three run as `gpi` (groups `audio`, `input`, `video`, `render`). The login prompt on the panel and boot messages are off (`console=tty3 quiet`).

## Boot time

Times from kernel start (firmware before it adds a few seconds). Cold boot from the case switch works without anything else; reboots over SSH were used for the measurements.

| Step | Stage 2 setup (first try) | Now |
|---|---|---|
| UI (flutter-pi) starts | 41.8 s | 15.0 s |
| Service answers (splash → home) | 30.6 s | 17.2 s |
| MPD ready | ~27 s | 27.7 s (playback commands wait for it) |

What made the difference:

- The UI no longer waited for `network.target` (NetworkManager takes over 20 s to report up).
- cloud-init disabled: it only applies Raspberry Pi Imager's first-boot settings; Wi-Fi comes from `/etc/netplan` and keeps working.
- Not needed on the player and disabled: `e2scrub_reap` (10 s of disk I/O), `udisks2`, `keyboard-setup`, `console-setup`, `NetworkManager-wait-online`, `bluetooth` (until stage 4), apt and man-db timers.
- The service starts in parallel with MPD and imports Pillow and the MPD client only when needed.

## Boot splash

The panel only lights up when the `vc4` GPU driver binds; from root that happened at about 14 s. Pi OS already boots through an initramfs (`auto_initramfs=1`), so [`system/initramfs/`](../../system/initramfs/) adds `vc4` and `panel-simple` to it, and an `init-top` script draws the splash picture straight into the framebuffer (`/dev/fb0`, 16 bpp) in the background. It never blocks or fails the boot; the original initramfs is kept as `initramfs8.before-gpi` on the boot partition (copy it back over `initramfs8` to undo).

The picture is the app's [`assets/splash.png`](../../app/assets/splash.png) (rendered from the `SplashArt` widget by `test/tools/render_splash_test.dart`), and the Flutter splash screen shows the same PNG, so the handover looks the same.

| From switch-on (observed) / kernel start (log) | Before | Now |
|---|---|---|
| Firmware loads kernel + initramfs (panel dark) | about 7 s | about 7 s |
| Splash on the panel | about 20 s (Flutter) | about 10.5 s / 3.7 s |
| flutter-pi starts | | 13.2 s (log) |
| Flutter's first frame (same splash) | | about 24 s |
| Home | about 25 s | about 26 s |

flutter-pi starts only once udev has given `/dev/dri/card0` its group (it runs as `gpi`), and needs about 4 s for its first frame while the rest of the system boots. Its mode switch shows as a short flicker between the boot splash and Flutter's splash; avoiding it would need a change in flutter-pi.

## Screen sleep

The service (`gpi_service/screen.py`) restarts one timer on every pad press or release. After `screen_sleep_s` seconds (setting in SQLite, default 120, 0 = never) it sends `{"type": "screen", "on": false}`; the UI then draws black, keeps its screens underneath (Offstage) and stops animations and the progress tick, so nothing redraws. Music keeps playing. The first press while asleep sends `on: true` and is swallowed with its release, so it can't skip or pause. The UI gets the current screen state on every WebSocket connect.

Checked on the device with 15 s: sleeps while playing, Right wakes without skipping, the next Right skips, A on a cover's page only wakes. The backlight stays on (stage 1), so the saving is small.

## Auto power-off

Dropped for now. `systemctl poweroff` as `gpi` is allowed by the polkit rule and shuts down cleanly (journal reaches `poweroff.target`, no ext4 recovery on the next boot), and `sudo poweroff` behaves the same. But with the case switch on, the case keeps power: the Pi halts (off the network), the backlight and the case's green LED stay on, and the screen shows lit black. Switch off cuts power at once; switch on boots normally. The case evidently cuts power only when the switch is off and GPIO27 drops.

## Audio card order

Since the initramfs loads `vc4` for the boot splash, the vc4 HDMI audio card registers first (card 0) and the speaker/headphone card is card 1. MPD's `device "default"` then opened HDMI and failed ("Unknown error 524"), skipping every track. [`system/mpd.conf`](../../system/mpd.conf) now names the card: `plughw:CARD=Headphones,DEV=0`.

## Service stop and resume

- A restart (deploy, shutdown) used to hit the 10 s stop limit and get killed: aiohttp waited for the UI's WebSocket, which never closes on its own. The service now closes the sockets on shutdown; it stops in about 1 s and the UI reconnects.
- MPD and the service stop in parallel, so MPD can be gone before the final save. The service then saves the position extrapolated from its last MPD status. Checked on the device: restart of both at 1:19 into an audiobook, cued at 1:19 afterwards.
- MPD reports a failed track (e.g. the sound card not opening) as played and stops with an error. That no longer counts as the end of the item, so the resume point stays.

