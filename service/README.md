# GPi device service

Python asyncio service that owns playback, so a UI crash or restart doesn't stop the music. It plays through MPD, keeps the library index, resume positions and settings in SQLite, reads the case's gamepad with evdev, and serves the UI on loopback only (`127.0.0.1:8765`). The API is documented at the top of [`gpi_service/api.py`](gpi_service/api.py).

## Library

```
<data>/library/<id>/      one folder per cover (album or audiobook); MPD's music_directory
    01 Intro.mp3 ...      played in file-name order
    cover.jpg             optional (also cover.png, folder.jpg); resized to 240×240
    item.json             optional: {"title": "...", "kind": "album" | "audiobook"}
<data>/gpi.db             SQLite: items (with a source, `local` for folders), tracks, resume, settings
<data>/cache/             resized covers, MPD database and state
```

Without `item.json`, the title is the folder name and a folder with `.m4b` files is an audiobook. The library is rescanned at service start.

## Behaviour

- `/api/library` includes each item's resume point (track, track title, position).
- Never autoplays. At start the last played item is cued: reported as paused at its resume point while MPD stays empty, until the UI sends play or toggle.
- Resume position (track and time) per item, saved on pause, track change, item change, every 15 s while playing and on stop. Finishing an item rewinds it to the start; a playback error (e.g. the sound card failing to open) keeps the resume point. If MPD is already gone at shutdown, the position is extrapolated from its last status.
- Software volume is capped by the `volume_cap` setting (default 70); the hardware wheel turns down from there.
- Screen sleep: after `screen_sleep_s` seconds without a press (setting, default 120, 0 = never) the UI is told `{"type": "screen", "on": false}` and draws black; music keeps playing. The first press while asleep only wakes the screen and isn't sent as a button.
- Status bar: every 10 s while the screen is on (and when it wakes), Wi-Fi state and signal bars from NetworkManager, and whether the clock has synced this boot, sent as `{"type": "status", ...}` on change. Without a clock battery the time is only right after an NTP sync, so the UI hides it until then.
- Gamepad presses and releases go to the UI as `{"type": "button", "pressed": …}` messages over the WebSocket, so the UI can tell taps from holds. `seek` moves within the current track.

## Run on the Pi

On the device it runs as `gpi-service.service` ([`system/systemd/`](../system/systemd/)), installed by `scripts/setup_device.sh` and `scripts/deploy.sh`. It answers the UI from the library saved by the last scan before MPD is connected; commands wait until MPD is ready, and a `{"type": "library"}` message tells the UI when the rescan changed something.

A separate unit, `gpi-powerlog.service`, runs `python3 -m gpi_service.powerlog --dir /var/lib/gpi/powerlog`: one JSON line per event about power (under-voltage alarm, throttled flags, CPU clock, temperature, load, MPD and Wi-Fi state), one file per boot, kept on the data partition. It exists to examine a run that ended in a power cut; fields are listed at the top of [`powerlog.py`](gpi_service/powerlog.py), findings in [`docs/poc/battery-results.md`](../docs/poc/battery-results.md).

By hand it needs `mpd python3-aiohttp python3-mpd python3-pil python3-evdev` from apt, MPD running with [`config/mpd.conf.example`](../config/mpd.conf.example), and read access to the gamepad (`input` group).

```sh
python3 -m gpi_service --data <data dir>     # from service/; --no-pad, -v
```

## Develop on the Mac

```sh
uv venv --python 3.13 .venv && uv pip install --python .venv aiohttp python-mpd2 pillow pytest pytest-aiohttp
.venv/bin/python -m pytest                    # fake MPD, no audio
.venv/bin/python -m tests.dev_server          # API on :8765 with a fake MPD and sample covers
```

With the dev server running, `flutter run -d macos --dart-define=GPI_BACKEND=service` in `app/` uses the real API.
