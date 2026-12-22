# Helma device service

Python asyncio service that owns playback, so a UI crash or restart doesn't stop the music. It plays through MPD, keeps the library index, resume positions and settings in SQLite, reads the case's gamepad with evdev, and serves the UI on loopback only (`127.0.0.1:8765`). The API is documented at the top of [`gpi_service/api.py`](gpi_service/api.py).

## Library

```
<data>/library/<id>/      one folder per cover; MPD's music_directory
    01 Intro.mp3 ...      played in file-name order
    cover.jpg             optional (also cover.png, folder.jpg); resized to 240×240
    item.json             optional: {"title": "...", "kind": "album" | "audiobook", "series": "..."}
<data>/library/<id>/      a Spotify item: no audio files
    item.json             {"source": "spotify", "uri": "spotify:album:...", "tracks": [{"uri", "title", "duration"}], plus title, kind, series as above}
    cover.jpg             Spotify's cover when it was saved, or one set since
<data>/library/.series/<slug>.jpg   optional: a series' own cover
<data>/gpi.db             SQLite: items (with a source, `local` for folders), tracks, resume, settings
<data>/cache/             resized covers, MPD database and state
```

Without `item.json`, the title is the folder name and a folder with `.m4b` files is an audiobook. A folder whose `item.json` says `"source": "spotify"` is a Spotify item: its tracks are the ones listed there, streamed by Spotify's player, and it stands on the shelves and in series next to local items. The library is rescanned at service start and after changes from the upload page.

Kinds: `audiobook` is a story (audiobooks, radio plays), `album` is music (albums, mixes); an old `playlist` reads as `album`. Both play in file-name order and resume where they stopped. A `series` name ("Cleo", "Penny Pig") groups items of one kind into one cover on Helma; its cover is its own (`.series/<slug>.jpg`) or else its first episode's. Episodes sort by title with numbers in order ("Folge 2" before "Folge 10"). `/api/library` reports when each item last played, for most-recent-first order.

## Managing the library

From a phone or computer on the same Wi-Fi: on Helma, Settings → Parent mode → **Manage library** shows a QR code, an address (`<hostname>.local:8080`) and a 4-digit code. Scanning the QR code opens the upload page; on a computer, open the address and enter the code once (the browser keeps a cookie). On the page:

- create a story or a music album, optionally in a series, and upload audio files (`.mp3 .m4a .m4b .aac .ogg .opus .flac .wav`; any size, streamed to the data partition)
- rename, change the kind or series, delete files or whole items, several items at once; rename or ungroup a series
- reorder an item's tracks, rename them as shown on Helma, move them to another item or split them off into a new one
- set a cover for an item or a series: upload a picture, or search Apple's and Deezer's catalogues by title and pick one
- add from Spotify (below)

Organising happens only here, never on Helma.

### Spotify

When Spotify is set up (the service runs with `--soloist`), **New** offers "From audio files" and "From Spotify". The Spotify sheet follows `GET /api/spotify`, asked every 3 s while the sheet is open:

1. **No API key yet:** it lists what is needed (a Spotify Premium account, a "Soloist API key" from <https://developer.spotify.com/dashboard/soloist>) and takes the key. Saving it downloads Spotify's player the first time, which can take a minute. The key goes to Helma in the body of one request and is kept only there.
2. **Key stored, not logged in:** it says to open the Spotify app on a phone on the same Wi-Fi and choose "Helma" as the speaker, and waits. If Spotify's player hasn't started after 20 s it says the key may be wrong and offers to enter it again.
3. **Ready:** it adds an album, a playlist or an audiobook to a shelf, optionally into a series and under another title. Either what Spotify is playing on Helma now (started from the Spotify app with Helma as the speaker; the shelf in view also shows it with a "Put it on a shelf" button), or a pasted share link. Adding takes a few seconds, during which Spotify on Helma pauses. What is on Helma already opens instead of being added twice. "Change the API key" replaces the key.

A Spotify item has Spotify's mark on its cover and "From Spotify" where others say how many tracks they have. Its title, shelf, series and cover are changed, and it is deleted (from Helma only), like any other item. It has no files: its page has no track list and takes no uploads, files dropped on it are refused, and tracks of other items can't be moved into it.

The page, including the code entry and the "open Manage library" notice, is in Helma's language (English, Swedish or German; Settings → Language). A picker at the bottom of the page can choose another language for that browser only; it doesn't change Helma.

The page is only open while the Manage library screen is shown on Helma and for 15 minutes after that screen closes or the page was last used (an upload in progress keeps it open); otherwise the address only says to open that screen. Changes show on Helma about two seconds after the last one. "New code" on Helma replaces the link and code; browsers paired before have to enter the new code. Copying folders over SSH (`/var/lib/gpi/library`, then `systemctl restart gpi-service`) still works.

The page listens on all interfaces, port 8080, and serves nothing without the token cookie (the rest of the API stays on loopback). Cover searches send the search text to Apple and Deezer; nothing else leaves the device. The API is documented at the top of [`gpi_service/upload.py`](gpi_service/upload.py).

## Behaviour

- `/api/library` includes each item's resume point (track, track title, position).
- Never autoplays. At start the last played item is cued: reported as paused at its resume point while MPD stays empty, until the UI sends play or toggle.
- Resume position (track and time) per item, saved on pause, track change, item change, every 15 s while playing and on stop. Finishing an item rewinds it to the start; a playback error (e.g. the sound card failing to open) keeps the resume point. If MPD is already gone at shutdown, the position is extrapolated from its last status.
- The UI's look is the `theme` setting (`pocket`, `book` or `cassette`; default `pocket`), read and set over `GET`/`POST /api/theme`. It is also kept in `<data>/look.env` (`GPI_LOOK=<theme>`), which the boot splash and the UI's unit read before the service runs.
- Software volume is held at a cap; the hardware wheel turns down from there. There are three, `volume_cap` for the speaker (default 70), `volume_cap_headphones` for headphones on the jack (default 50) and `volume_cap_bluetooth` for Bluetooth headphones and speakers (default 50). `volume_output` says which of the first two applies (`speaker` by default): the case switches between speaker and jack mechanically and reports nothing, so a parent picks it in the UI's Parent mode → Max volume (`GET`/`POST /api/max-volume`, caps 10 to 100, applied at once to both players). The Bluetooth cap applies by itself while the sound goes there; the wheel doesn't reach Bluetooth, the device's own buttons turn down from the cap. The learning games' and the timer's clips are turned down to the same cap, from the next clip on.
- Screen sleep: after `screen_sleep_s` seconds without a press (setting, default 120, 0 = never; set from the UI's Settings → Screen timeout over `GET`/`POST /api/screen-sleep`, applied at once) the UI is told `{"type": "screen", "on": false}` and draws black; music keeps playing. The first press while asleep only wakes the screen and isn't sent as a button.
- Status bar: every 10 s while the screen is on (and when it wakes), Wi-Fi state and signal bars from NetworkManager, and whether the clock has synced this boot, sent as `{"type": "status", ...}` on change. Without a clock battery the time is only right after an NTP sync, so the UI hides it until then.
- Power switch fallback: some pictures on the display (the Manage library QR code) make the switch line (GPIO26) flicker so fast while the switch is off that the kernel's power key never fires, and the case cuts power only after its own timeout. The service reads the pin's level through `/dev/gpiomem` (the `gpio` group) and powers off once it has read off for a second ([`switch.py`](gpi_service/switch.py)).
- Parent PIN: Parent mode in the UI asks for a 4-digit PIN, checked here (`/api/parent-pin`, [`parent_pin.py`](gpi_service/parent_pin.py)). It is stored salted and hashed in the settings; after three wrong PINs in a row each try waits 30 s, then twice as long each time (at most 15 min), also across restarts. A forgotten PIN is reset over SSH, after which Parent mode asks for a new one:

  ```sh
  cd /opt/gpi/current/service && sudo -u gpi python3 -m gpi_service.parent_pin --data /var/lib/gpi reset
  ```
- Listening timer ([`listen_timer.py`](gpi_service/listen_timer.py)): `POST /api/timer {"minutes", "mode"}` starts one (`alarm` or `lock`), `DELETE` ends it and any lock, the UI hears `{"type": "timer", ...}` on each change. Two minutes before the end playback pauses for the `timer_chime` and `timer_soon` clips and goes on. At the end both players fade out over 4 s and pause, the learning games' speech stops, and `timer_jingle` and `timer_up` play (the learning games' clips, in the player's language, to the case's speaker). `alarm` then reports `done` until the UI dismisses it. `lock` reports `locked`: play, toggle, skip and seek are refused, Spotify started from a phone is paused at once, and `/api/learn/say` says nothing, until the UI cancels it or starts another timer (after the parent PIN, which the UI checks with `/api/parent-pin/check`). It counts on the monotonic clock and is kept in the settings with the boot's id: a service restart carries on with the time left; after a reboot a lock timer locks at once and an alarm one is dropped. The lock itself survives restarts and reboots.
- Power sounds ([`power_sounds.py`](gpi_service/power_sounds.py)): `power_on` plays once for each boot, when the service is ready (the `power_on_boot` setting keeps the boot's id). `power_off` plays when the service is told to stop and the switch (read as above) is off, while the rest of the service stops; it holds up the shutdown for 3 s at most. Deploys, service restarts and reboots are silent. Both are clips like the learning games' and follow the volume cap.
- Wi-Fi: Parent mode → Wi-Fi lists saved networks (NetworkManager's Wi-Fi profiles, kept on the data partition) and others nearby, joins one, forgets one (never the last) and switches Wi-Fi off and on (`wifi_enabled` setting, applied again at start) over `/api/wifi` ([`wifi.py`](gpi_service/wifi.py)). The UI hears `{"type": "wifi"}` when a connect starts or ends. Adding a network with a password: the UI picks one nearby (`POST /api/wifi/add`), a phone sends only its password to the upload site's `/wifi` page (same cookie and code as Manage library). The service makes the profile with the password on `nmcli connection edit`'s stdin and keeps it only when joining worked, so a wrong password can be sent again. Without a shared network, `POST /api/wifi/hotspot` opens Helma's own Wi-Fi meanwhile (NetworkManager's shared mode at 10.42.0.1, a profile never written to disk); it closes after 10 minutes, when adding stops, before any connect, and at service start. Network names stay out of logs and telemetry; passwords never go on a command line.
- Bluetooth: Parent mode → Bluetooth switches Bluetooth on and off (`bluetooth_enabled`, off by default, applied again at start), searches for headphones and speakers nearby (30 s, classic Bluetooth only, devices that play sound and have a name), pairs and connects one, disconnects and forgets paired ones, over `/api/bluetooth` ([`bluetooth.py`](gpi_service/bluetooth.py), BlueZ over D-Bus with python3-dbus-fast in [`bluez.py`](gpi_service/bluez.py)). The UI hears `{"type": "bluetooth"}` on changes. One device is connected at a time; paired ones are trusted and connect by themselves when switched on, and the one connected last is tried once at start. Only Helma starts a pairing: it isn't discoverable, is pairable only while it pairs, and its agent refuses any other pairing. Device names and addresses stay out of logs and telemetry (the API and logs use random ids, new each start).
- Where the sound goes ([`audio.py`](gpi_service/audio.py)): once BlueZ has an audio stream to a device (A2DP, taken by PulseAudio's Bluetooth module in `gpi-pulse.service`, the PulseAudio Spotify uses), what plays pauses and the sound moves there: the device's sink becomes PulseAudio's default, and MPD's `Bluetooth` output, Spotify's stream and the learning games' clips all play to it, at the Bluetooth cap. PulseAudio's speaker sink is muted meanwhile. When the device drops out or is disconnected, what plays pauses and the sound goes back to the speaker. A device that stays connected without a stream (PulseAudio restarted) is asked for one again. The status bar shows it (`audio` in the `status` message).
- Software update ([`update.py`](gpi_service/update.py)): Parent mode → Software update asks GitHub for the repository's newest releases (`POST /api/update/check`), offers the one with the highest build whose manifest is signed by a key in `/etc/gpi/release-signers`, and on `POST /api/update/install` downloads its tarball to `<data>/update/inbox` and starts `gpi-update.service`. The service installs nothing itself and never looks in the background; the root updater ([`system/update/gpi-update`](../system/update/gpi-update)) checks the release again, switches to it, and switches back if `GET /api/health` doesn't report the new version with a UI connected. `GET /api/update` and `{"type": "update"}` messages carry the progress: of the download while it downloads, then the updater's `step` (`copy`, `unpack`, `link`, `restart`, `check`, `rollback`) and its progress over the whole install (both null with an updater that doesn't report them). After the restart an install ends with, the result stays in `notice` until the UI says a parent has seen it (`POST /api/update/seen`). Settings in `<data>/update.env` ([`config/update.env.example`](../config/update.env.example)). The whole flow: [`docs/releases.md`](../docs/releases.md).
- Device info: `GET /api/device` reads free space on the data partition, memory, temperature, under-voltage (`vcgencmd get_throttled`), the Wi-Fi network and address (`nmcli`), uptime and the release's name, on request only, for the UI's Settings → Device info ([`device.py`](gpi_service/device.py)).
- Spotify: items with `"source": "spotify"` in their `item.json` play through Spotify's headless client Soloist instead of MPD ([`spotify.py`](gpi_service/spotify.py), over Soloist's loopback WebSocket API, [`soloist.py`](gpi_service/soloist.py)). They follow the same rules as local items: never autoplay, resume points, the volume cap. Spotify's volume is held at the cap: the Spotify app's volume slider is put back, so the wheel is the only volume control. Only one of MPD and Soloist plays ([`players.py`](gpi_service/players.py)): starting an item of the other kind, or casting to Helma from the Spotify app, makes the first go silent and keep its resume point. Soloist can only start an album at its first track, so continuing at a saved point starts it muted, skips ahead and seeks (about a second). From the play command until it is heard, the state sent to the UI carries `"starting": true`. `/api/spotify` says what Spotify has loaded and saves it as an item ([`spotify_shelf.py`](gpi_service/spotify_shelf.py)). A Spotify item that doesn't start is reported to the UI as `playFailed` with a reason: `offline` (no Wi-Fi: not tried, since Soloist doesn't notice being offline, and what plays keeps playing), `unavailable` (no Soloist or no Spotify session) or `not_loaded` (Spotify didn't load it within 10 s). Without Soloist running (no API key yet, see [docs/poc/spotify.md](../docs/poc/spotify.md)) Spotify items stay on the shelves but don't start; `--soloist ''` turns Spotify off.
- Learning games: their progress is one JSON string that only the UI reads, kept in the `learn_progress` setting over `GET`/`POST /api/learn/progress` (`null` before the first save; more than 200 kB is refused). `POST /api/learn/say {"clips": ["fx_start", "menu"], "language": "sv"}` speaks clips one after the other ([`speech.py`](gpi_service/speech.py)): it pauses playback, plays each `<language>/<name>.wav` with `aplay` to the case's speaker and answers when the last one has ended. A newer call cuts the one still speaking, which then answers too; an empty list only stops. `language` is the one the games speak, which may differ from the player's (a child can change it on the Learn screen); without it the stored language is used. The clips come from the UI's bundle (`--learn-clips`, default `/opt/gpi/current/ui/assets/learn`, a folder for each language); one without a file is skipped, so without clips the games run silently.
- Gamepad presses and releases go to the UI as `{"type": "button", "pressed": …}` messages over the WebSocket, so the UI can tell taps from holds. `seek` moves within the current track.

## Telemetry

Off unless configured. Settings live in `/var/lib/gpi/otel.env` on the data partition (template and steps in [`config/otel.env.example`](../config/otel.env.example)), read by the `gpi-service`, `gpi-powerlog` and `gpi-ui` units. They are standard OpenTelemetry variables plus two Faro collector URLs, so any OTLP endpoint and Faro receiver work; Grafana Cloud sends straight to its OTLP gateway and Frontend Observability, with no collector on the Pi. `service.version` (and the Faro app version) is the release's version, `<pubspec version>+<build>` such as `0.1.0+42` (the build is the number of commits), from `/opt/gpi/current/release.env` written by `scripts/deploy.sh`.

| Part | Sends | How |
|---|---|---|
| Device service | a span per HTTP request (route template, no query or body) and per UI command, library scans, starting a Spotify item (`spotify.start`, with `gpi.spotify.outcome`); metrics `gpi.library.*`, `gpi.upload.bytes`, `gpi.playback.errors`, `gpi.spotify.start.duration` (by outcome), `gpi.spotify.play.failures` (by reason), `gpi.spotify.soloist.errors` (by Soloist's error text), `gpi.spotify.soloist.disconnects`, `gpi.spotify.stalls` (playing but standing still, by last command); its log records (INFO and up) | OpenTelemetry SDK, OTLP/HTTP ([`telemetry.py`](gpi_service/telemetry.py)) |
| Power log | each sample and change as gauges: `gpi.power.*` (under-voltage, throttling flags), `gpi.soc.*`, `gpi.cpu.*`, `gpi.memory.available`, `gpi.wifi.*`, `gpi.player.*` | OTLP/JSON, standard library only ([`otlp.py`](gpi_service/otlp.py)) |
| UI | sessions, screens (route patterns, no item ids), HTTP calls to the service, errors | Faro Flutter SDK (`GPI_FARO_UI_URL`) |
| Upload page | page loads, errors, fetches (method, address and status, no bodies: the Spotify API key is not sent); cover-search text is removed before sending | Faro Web SDK from unpkg.com (`GPI_FARO_WEB_URL`) |

A `traceparent` from the UI (HTTP header or a field of a WebSocket command) and from the upload page continues the trace in the service. The service and power log start sending once the clock has synced this boot, since timestamps are wrong before that. Nothing is kept on disk except the UI's: while offline the service drops what doesn't fit its in-memory queues and the power log drops failed sends, while the UI caches events in `/var/lib/gpi/rum_log.json` and sends them when back online (up to 3 days old).

The service loads the OpenTelemetry SDK only when telemetry is on, from `service/vendor/` (Debian trixie has no packages for it): `scripts/vendor_service.sh` fetches it on the Mac, `scripts/deploy.sh` copies it. With it on, the service uses about 14 MB more memory and the power log about 3 MB (measured on the Pi Zero 2 W); the UI with Faro about 5–14 MB.

Log records and span routes can hold item ids and file names, which come from titles.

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
.venv/bin/python -m tests.dev_server          # API on :8765 with a fake MPD and sample covers, upload page on :8080
```

With the dev server running, `flutter run -d macos --dart-define=GPI_BACKEND=service` in `app/` uses the real API.
