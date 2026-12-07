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

Stage 7 (Spotify): installed on the device (2026-11-26) with Spotify's official client Soloist: casting from a phone, saving from Helma and starting saved albums and playlists work; audiobooks are open; Spotify follows the sound to Bluetooth ([findings](spotify.md)).

Stage 5 (updates): done 2026-12-07. Parent mode → Software update installs signed GitHub releases ([how](../releases.md)). Checked on the device: install from the screen, a broken release switches back by itself, a power cut during the check switches back at the next boot, and releases with the wrong key, changed files or an older build are refused. An install takes about 2.5 min after the download on the Pi Zero 2 W. While the repository is private the device reads releases with a read-only token (`/var/lib/gpi/update.env`; its expiry date is on GitHub).

Next: make the repository public.

- [x] Secret and personal-data scan of the full history (gitleaks, trufflehog, manual): nothing to remove, no history rewrite
- [x] `LICENSE` (MIT) and the assets' own licences in the README
- [x] Skim `docs/poc/*-results.md` once more for personal details: none; a home network address in a test and a name in a comment replaced
- [ ] Push only `main` (never `--all`/`--mirror`: the local clone has tool checkpoint refs), then switch the repository to public
- [ ] Delete the token's line from `/var/lib/gpi/update.env` on the device and revoke the token on GitHub; check that Software update still finds releases
- [ ] First real release with `scripts/make_release.sh --notes-file <notes>`: a few plain lines for parents, shown before installing
- [ ] Next time `setup_device.sh` runs on the device: it brings the updater's boot-check fix (commit "Don't mark the boot check failed…")
- [ ] Later: the learning games' speech is about 200 MB in Git LFS; each clone downloads it

Managing the library from a phone or Mac (web page, QR code on Helma; Stories/Music, series): on Helma. Still to try: uploading from an iPhone.

Learning games (Learn on the home screen): eight spoken games for numbers, the clock and letters, in German, Swedish and English (Y on the Learn screen goes to the next language), on Helma since 2026-11-26 ([what they are](../../app/README.md#learn)).

Next:

- [x] The games' voice through Bluetooth headphones: clips follow the sound to Bluetooth (`service/gpi_service/audio.py`)
- [x] Swedish and English: each with its own letter order, words, clock phrases and recorded clips, not a translation of the German
- [ ] Swedish and English are on Helma; play them through there with the child, and listen to the German letter prompts on the device (re-recorded and checked by ear on the Mac, see `--listen` in [the app's README](../../app/README.md#learn))

Later:

- [ ] Letters: blending sounds into a word, then reading short words
- [ ] Clock: quarter hours, then five-minute steps (for age 7–8)
- [ ] Numbers: to 20, pairs that make ten, tens and ones (German number words above 20 need both shown)
