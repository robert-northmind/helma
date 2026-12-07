# Plan

A kids' music and audiobook player: Retroflag GPi Case 2W + headerless Raspberry Pi Zero 2 W. Nothing below is verified on the hardware yet unless marked.

## Goals

- The case's hardware switch turns the device off without corrupting the system.
- On power-up: a splash screen, then a home screen with **Music** and **Settings**.
- Music: browse parent-approved covers, play/pause, skip, volume. Works offline after a cold boot. Resumes position per audiobook/album. Never autoplays after boot.
- Settings: Wi-Fi, Bluetooth, software update, and later a parent mode (PIN-protected) for library and volume limit.
- Long battery life: the screen sleeps after a configurable idle time (e.g. 2 min) and wakes on any button; software stays cheap when nothing happens. (Auto power-off after a long idle: dropped for now, see Battery life.)
- Updates without taking out the SD card.
- Open source: no personal data, credentials or device identifiers in the repo.

## Hardware (in hand)

| Part | Notes |
|---|---|
| Retroflag GPi Case 2W | 3″ 640×480 DPI screen, D-pad + buttons, volume wheel, speaker, headphone jack, 2800 mAh battery, charging, USB-to-DC cable |
| Raspberry Pi Zero 2 W, headerless | Quad-core Cortex-A53 @ 1 GHz, 512 MB RAM, Wi-Fi 2.4 GHz b/g/n only, Bluetooth 4.2/BLE |
| SanDisk High Endurance 64 GB microSDXC | V30/U3 |
| 5 V USB-A charger | For the case's USB-to-DC cable |

Battery: stock 2800 mAh. Revisit only if measured runtime is too short.

## Software stack

```
Flutter UI (flutter-pi, KMS, no desktop)
   ⇅ local HTTP/WebSocket on loopback
Python device service (systemd)
   ├─ MPD .................. local audio playback
   ├─ SQLite ............... library, resume positions, settings
   ├─ evdev ................ buttons and volume wheel → semantic actions
   ├─ NetworkManager (D-Bus) Wi-Fi scan/connect
   ├─ BlueZ (D-Bus) ........ Bluetooth pairing/audio
   ├─ power ................ safe-shutdown handshake, battery (if readable),
   │                         idle timers (screen sleep, auto power-off)
   └─ updater .............. check/download/verify/install releases
```

- **OS:** Raspberry Pi OS Lite 64-bit.
- **UI: Flutter via [flutter-pi](https://github.com/ardera/flutter-pi).** Easy to build screens; develop on the Mac with keyboard controls and a fake backend. Flutter can't reach Wi-Fi/Bluetooth/GPIO directly on flutter-pi, so all device access goes through the Python service. Risks: 512 MB RAM and getting KMS working on the case's DPI panel. Fallback if stage 1 fails or memory runs out: Slint (Rust, a few MB, draws straight to KMS) talking to the same service API.
- **Why a separate service:** the backend owns playback state, so a UI crash or restart doesn't stop the music. Privileged work (GPIO, network, updates) stays out of the UI.

## Power and corruption safety

1. **Shutdown handshake.** The case's switch is reported to signal on GPIO26 and the Pi holds power via GPIO27 (verify in stage 1). A systemd service watches the switch and runs a clean shutdown; the case cuts power after.
2. **Read-only root.** The system partition is mounted read-only with an overlay (`overlayroot`, as Pi OS `raspi-config` uses), so a sudden power loss can't damage it. Done in stage 3.
3. **Separate data partition.** Library, settings and resume positions live on their own writable ext4 partition, written atomically (write temp file, `fsync`, rename).
4. **Low battery.** Shut down cleanly before the battery cuts out. Needs a battery signal. The stock case exposes none, and a drain showed no under-voltage before the cut ([battery results](battery-results.md)). Accepted for now: read-only root and data partition survive the cut; a hardware mod (red LED to a GPIO) is the fallback.

## Battery life

The stack barely affects battery. Power goes mostly to the Pi being on, the screen backlight, the speaker amp and the radios, so savings come from turning those off, not from a different toolkit. Flutter draws nothing when the screen doesn't change, and an event-driven Python service uses almost no CPU while waiting.

**Screen sleep** after a configurable idle time (default about 2 min, set in Settings). Music keeps playing.

**Stage 1 result:** options 1 and 2 don't work as-is. There is no backlight device, and turning the display output off leaves the backlight glowing. So screen sleep shows black (option 3) and the real saving comes from **auto power-off**. A hardware mod to switch the backlight from a spare GPIO is a possible later investigation, only if measurements show the backlight is a big share of the draw.

Options, best to worst:

1. **Backlight off.** Only if the Pi can control the case's backlight (GPIO, PWM or the case's controller). Unknown.
2. **Display output off** (KMS DPMS). Saves power only if the backlight goes dark with it. flutter-pi holds the display, so the UI may need to do this rather than the service.
3. **Black screen.** Always works, saves little because the backlight stays on.

**Wake:** the service keeps reading buttons while the screen sleeps. The first press only wakes the screen and is not passed on as an action, so a child can't skip a track by accident. The volume wheel keeps working without waking.

**Auto power-off:** dropped for now. Stage 3 result: the case cuts power only when its switch is off; after a software `poweroff` with the switch on, Linux halts but the case and backlight stay on (lit, blank screen) until the switch goes off and on. Revisit with measurements (halted vs idle draw) or a hardware mod.

**Rules for the software:**

- No polling loops: the service waits on evdev, MPD, D-Bus and timers.
- No endless animations, blur or video in the UI; pre-size cover art.
- Bluetooth off unless in use; Wi-Fi power-save on, and off entirely when not needed.
- Disable unused system services; default CPU governor, no overclock.

**Measure, don't guess:** inline USB power meter on the charge input once the battery is full, to compare screen on vs off, Wi-Fi on vs off, playing vs idle. Then full runtime and switched-off drain tests (stage 6).

## Updates

Stage A (for development): update over SSH from the Mac, keeping a known-good SD image as backup.

Stage B (OTA), from Settings → Parent mode → Software update; how it works and how releases are made is in [../releases.md](../releases.md):

1. `scripts/make_release.sh` builds a release on the Mac: Flutter bundle + Python service + `system/`, as `helma-<version>.tar.gz` with a manifest (version, build, SHA-256) signed with an SSH key (`ssh-keygen -Y sign`), and publishes it as a GitHub release.
2. The device asks the GitHub Releases API when the screen opens and shows a newer, signed version.
3. It downloads the tarball; a root updater checks the signature against the public keys on the read-only system, the checksum, and that the build is newer.
4. It unpacks to `/opt/gpi/releases/<version>` on the data partition (synced before the switch), then switches the `/opt/gpi/current` symlink atomically and restarts the services.
5. If the new version doesn't report healthy within two minutes, it switches the symlink back.
6. Keeps the last two versions. OS packages and everything else `setup_device.sh` installs update via `gpi-maint` (root writable underneath, applied on reboot), separately from app releases.

The signing key's private half stays out of the repo and off GitHub: releases are signed on the Mac.

## Controls (initial)

| Input | Library | Now playing |
|---|---|---|
| D-pad left/right | Previous/next cover | Tap: previous/next track; hold: seek back/forward, faster the longer it's held |
| A | Open the cover's page (shows where it would continue; playback unchanged) | On a cover's page: play it. Otherwise play/pause |
| B | Back | Back to the previous screen, keep playing |
| X | Now playing (from any screen) | Nothing (already there) |
| Start / star | Play/pause | Play/pause |
| Home (flag button) | Library | Library |
| Volume wheel | Volume, capped by parent limit | Same |
| Power switch | Safe shutdown / power on | Same |

Turn off turbo/button-swap. Raw evdev codes are in [stage1-results.md](stage1-results.md) (Part 7). The star button sends the same code as Start. flutter-pi ignores the pad (libinput skips joysticks), so the device service reads it and sends button messages to the UI over its WebSocket.

## Spotify

In progress with Spotify's official headless client, Soloist; the open-source receivers no longer get audio. Findings and open questions: [spotify.md](spotify.md).

## Stages

| # | Stage | Done when |
|---|---|---|
| 1 | Hardware spike ([guide](stage1-guide.md)) | KMS display, audio, all buttons, safe switch off/on, flutter-pi renders; known whether the Pi can turn the screen dark; baseline power draw recorded; versions recorded |
| 2 | Offline player | Cold boot without Wi-Fi; browse, play, skip, resume; volume cap; state survives reboot |
| 3 | Boot, robustness and battery | Splash → app on boot; read-only root + data partition; 20 switch-offs mid-playback without damage; screen sleeps after idle and the first press only wakes it; auto power-off checked (dropped: the case keeps power with the switch on) |
| 4 | Settings | Wi-Fi scan/connect and Bluetooth pairing from the D-pad; parent PIN; screen sleep time |
| 5 | Updates | Signed GitHub release installs from Settings; rollback works |
| 6 | Portable acceptance | Runtime (screen on vs sleeping), charge time, off drain, temperature, low-battery behaviour measured |
| 7 | Spotify | Saved Spotify albums, playlists and audiobooks start from Helma without a phone ([findings](spotify.md)) |

Desktop UI work (stage 2's screens with a fake backend) can start before stage 1 finishes.

## Open-source hygiene

- `.gitignore` is an allowlist: only intended file types are committed.
- Device config is committed as `config/*.example` with placeholders (`<wifi>`, `<user>`, `<hostname>`).
- Never commit: Wi-Fi details, passwords, SSH keys, tokens, IPs, hostnames, serials, SD images, raw logs.
- Before the first public push: run a secret scanner (e.g. `gitleaks detect`) over the full history and review author emails (done 2026-12-05; the remaining steps are in [status.md](status.md)).
