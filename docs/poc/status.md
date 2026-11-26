# Status

Stage 1 parts 1–8 done (display, audio, buttons, safe shutdown, flutter-pi). Release build works (about 51 MB). Stage 1: [guide](stage1-guide.md), [results](stage1-results.md).

Stage 2 (offline player) in progress:

- [x] Flutter UI with a fake backend and keyboard controls ([app/](../../app/README.md))
- [x] Device service skeleton (MPD, SQLite, loopback API, evdev) ([service/](../../service/README.md)); pad input reaches the UI as service messages, no uinput
- [x] Both on the device; memory re-measured with covers ([results](stage2-results.md)): 224 MB used, 190 MB available

Open for stage 2's "done when": cold boot without Wi-Fi and state surviving power-off need autostart (stage 3); volume cap not checked by ear.

Open from stage 1: switch-off while charging not tested; buttons need a uinput bridge to reach flutter-pi; the Pi can't turn the backlight off.

## Stage 1 checklist

- [x] Pi has 40 empty GPIO holes (listing says headerless; check the board)
- [x] Flash Raspberry Pi OS Lite 64-bit with Raspberry Pi Imager (2.4 GHz Wi-Fi + SSH set in Imager)
- [x] Boot the Pi outside the case and SSH in
- [x] Assemble case, first boot in the case, SSH in
- [x] Display works at correct 640×480 orientation (KMS)
- [x] Audio works through speaker and headphones
- [x] Known whether the Pi can turn the screen/backlight dark, and how to wake it
- [x] All buttons and volume wheel show up via evdev
- [x] Power switch triggers safe shutdown and power-on boots
- [x] flutter-pi renders a test screen
- [x] Record OS, kernel, flutter-pi and Flutter engine versions in `docs/poc/stage1-results.md`

Stage 3 (boot, robustness, battery) in progress ([results](stage3-results.md)):

- [x] Autostart on boot as a `gpi` user; boot splash at about 10 s after switch-on (from the initramfs), home at about 25 s
- [x] Screen sleep after 2 min (black screen, first press only wakes)
- [x] Auto power-off checked and dropped for now: the case keeps power after a software poweroff while its switch is on
- [x] Read-only root (overlayroot) + data partition, from a re-flash with the setup script
- [ ] 20 switch-offs mid-playback without damage (postponed)
- [x] Battery readable? No: no level, charging state or low-battery signal reaches the Pi, not even at the end of a drain; power log on `/data` ([results](battery-results.md))


Open for stage 4 (Wi-Fi settings): the status bar's Wi-Fi states other than connected (searching, not connected, off) and the hidden clock after a boot without Wi-Fi are only covered by tests; check them on the device.

Stage 7 (Spotify): installed on the device (2026-11-26) with Spotify's official client Soloist: casting from a phone, saving from the GPi and starting saved albums and playlists work; audiobooks and Bluetooth headphones are open ([findings](spotify.md)).

Managing the library from a phone or Mac (web page, QR code on the GPi; Stories/Music, series): on the GPi. Still to try: uploading from an iPhone.

Learning games (Learn on the home screen): eight spoken games for numbers, the clock and letters, in German, Swedish and English (Y on the Learn screen goes to the next language), on the GPi since 2026-11-26 ([what they are](../../app/README.md#learn)).

Next:

- [ ] The games' voice through Bluetooth headphones: it always comes from the case's speaker (`output_device()` in `service/gpi_service/speech.py`); follows the Bluetooth work, which decides where sound goes
- [x] Swedish and English: each with its own letter order, words, clock phrases and recorded clips, not a translation of the German
- [ ] Swedish and English are on the GPi; play them through there with the child, and listen to the German letter prompts, which were silent on the device before (the German clips were never checked by listening back, see `--listen` in [the app's README](../../app/README.md#learn))

Later:

- [ ] Letters: blending sounds into a word, then reading short words
- [ ] Clock: quarter hours, then five-minute steps (for age 7–8)
- [ ] Numbers: to 20, pairs that make ten, tens and ones (German number words above 20 need both shown)
