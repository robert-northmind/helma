# Stage 2 results

Offline player on the device: Flutter UI ([app/](../../app/README.md)) and Python device service ([service/](../../service/README.md)). No usernames, hostnames, IPs or Wi-Fi details.

## Setup on the Pi (manual, for now)

- `sudo apt install --no-install-recommends mpd python3-aiohttp python3-mpd python3-pil` (`python3-evdev` was already there). Versions: MPD 0.24.4, aiohttp 3.11.16, python-mpd2 3.1.1, Pillow 11.1.0, evdev 1.9.1, Python 3.13.5.
- Debian's system MPD is disabled (`systemctl disable --now mpd.service mpd.socket`); MPD runs as the login user with [`config/mpd.conf.example`](../../config/mpd.conf.example) and a data dir in the home folder. The login user is already in the `audio` and `input` groups, so neither MPD nor the pad needs root. The uinput bridge from stage 1 is no longer used.
- Started by hand over SSH: `mpd <data>/mpd.conf`, `python3 -m gpi_service --data <data>` (from `service/`), `./flutter-pi --release <bundle>`. Autostart on boot is stage 3.

## Findings

- Release bundle: 26 MB. Pad → service → WebSocket → UI works for every button; presses feel instant.
- Library: 10 covers (2 single-file `.m4a` audiobooks without tags or embedded art, 8 generated test albums) with 1400–3000 px source JPEGs. The first scan took about 20 s on the Zero 2 W, mostly resizing covers to 240×240; later starts reuse the resized covers and take about 4 s.
- Playback, skip, pause, hold-to-seek and resume work. Stopping the service (SIGTERM) saves the position; after a restart the last item is cued (paused at its resume point, MPD empty) and nothing plays until A or Start.
- Memory, release build, UI + MPD + service running, all covers viewed, audiobook playing:

  | | Value |
  |---|---|
  | System memory used / available | 224 MB / 190 MB (of 415 MB) |
  | flutter-pi RSS | 92 MB (35 MB anonymous) |
  | MPD RSS | 33 MB |
  | Service RSS | 30 MB |

  Stage 1's probe alone used 182 MB, so the real UI with covers, MPD and the service add about 40 MB.

- Screen transitions (200 ms slides) on the device, release build with `GPI_FRAME_LOG`, 256 frames while moving through all screens: build time median 0 ms, p95 2 ms; raster time median and p95 17 ms, which is the panel's 58 Hz frame pacing (flutter-pi waits for vsync), with a few one-off spikes up to 78 ms. CPU returns to idle after each transition. They look smooth on the panel.

## Not verified yet

- Cold boot without Wi-Fi and state surviving a power-off (needs autostart and the data partition, stage 3).
- Volume cap by ear (the service sets MPD's software volume to the cap; the wheel worked as before).
