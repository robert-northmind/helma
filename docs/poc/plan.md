# Plan

A kids' music and audiobook player: Retroflag GPi Case 2W + headerless Raspberry Pi Zero 2 W. Nothing below is verified on the hardware yet unless marked.

## Goals

- The case's hardware switch turns the device off without corrupting the system.
- On power-up: a splash screen, then a home screen with **Music** and **Settings**.
- Music: browse parent-approved covers, play/pause, skip, volume. Works offline after a cold boot. Resumes position per audiobook/album. Never autoplays after boot.
- Settings: Wi-Fi, Bluetooth, software update, and later a parent mode (PIN-protected) for library and volume limit.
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
   ├─ power ................ safe-shutdown handshake, battery (if readable)
   └─ updater .............. check/download/verify/install releases
```

- **OS:** Raspberry Pi OS Lite 64-bit.
- **UI: Flutter via [flutter-pi](https://github.com/ardera/flutter-pi).** Easy to build screens; develop on the Mac with keyboard controls and a fake backend. Flutter can't reach Wi-Fi/Bluetooth/GPIO directly on flutter-pi, so all device access goes through the Python service. Risks: 512 MB RAM and getting KMS working on the case's DPI panel. Fallback if stage 1 fails: a lighter toolkit (Qt Quick or Slint) talking to the same service API.
- **Why a separate service:** the backend owns playback state, so a UI crash or restart doesn't stop the music. Privileged work (GPIO, network, updates) stays out of the UI.

## Power and corruption safety

1. **Shutdown handshake.** The case's switch is reported to signal on GPIO26 and the Pi holds power via GPIO27 (verify in stage 1). A systemd service watches the switch and runs a clean shutdown; the case cuts power after.
2. **Read-only root.** The system partition is mounted read-only with an overlay (Pi OS `raspi-config` overlay filesystem or equivalent), so a sudden power loss can't damage it.
3. **Separate data partition.** Library, settings and resume positions live on their own writable ext4 partition, written atomically (write temp file, `fsync`, rename).
4. **Low battery.** Shut down cleanly before the battery cuts out. Needs a battery signal; if the case doesn't expose one, this is an open problem.

## Updates

Stage A (now): update over SSH from the Mac, keeping a known-good SD image as backup.

Stage B (OTA, later), from Settings → Update:

1. A GitHub Actions workflow builds an arm64 release: Flutter bundle + Python service, as `gpi-player-<version>.tar.gz` with a SHA-256 checksum and a signature (e.g. minisign).
2. The device calls the GitHub Releases API for the latest version and shows "Update available".
3. It downloads, checks the checksum and the signature against a public key baked into the image.
4. It unpacks to `/opt/gpi/releases/<version>` on the data partition, then switches the `/opt/gpi/current` symlink atomically and restarts the services.
5. If the new version doesn't report healthy within a set time, it switches the symlink back.
6. Keep the last two versions. OS packages update via `apt` (temporarily remounting root read-write), separately from app releases.

The signing key's private half stays out of the repo (GitHub Actions secret).

## Controls (initial)

| Input | Library | Now playing |
|---|---|---|
| D-pad left/right | Previous/next cover | Previous/next track |
| A | Open and play | Play/pause |
| B | Back | Back to library, keep playing |
| Home | Library | Library |
| Volume wheel | Volume, capped by parent limit | Same |
| Power switch | Safe shutdown / power on | Same |

Turn off turbo/button-swap. Map raw evdev codes to actions after stage 1 records them.

## Spotify

Optional and conditional. Account playback, the Web API and Spotify's developer policy on child-targeted products each need to be resolved first. Local audio is the core and doesn't depend on it.

## Stages

| # | Stage | Done when |
|---|---|---|
| 1 | Hardware spike ([guide](stage1-guide.md)) | KMS display, audio, all buttons, safe switch off/on, flutter-pi renders; versions recorded |
| 2 | Offline player | Cold boot without Wi-Fi; browse, play, skip, resume; volume cap; state survives reboot |
| 3 | Boot and robustness | Splash → app on boot; read-only root + data partition; 20 switch-offs mid-playback without damage |
| 4 | Settings | Wi-Fi scan/connect and Bluetooth pairing from the D-pad; parent PIN |
| 5 | Updates | Signed GitHub release installs from Settings; rollback works |
| 6 | Portable acceptance | Runtime, charge time, off drain, temperature, low-battery behaviour measured |
| 7 | Spotify (conditional) | See above |

Desktop UI work (stage 2's screens with a fake backend) can start before stage 1 finishes.

## Open-source hygiene

- `.gitignore` is an allowlist: only intended file types are committed.
- Device config is committed as `config/*.example` with placeholders (`<wifi>`, `<user>`, `<hostname>`).
- Never commit: Wi-Fi details, passwords, SSH keys, tokens, IPs, hostnames, serials, SD images, raw logs.
- Before the first public push: run a secret scanner (e.g. `gitleaks detect`) over the full history and review author emails.
