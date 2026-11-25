# Stage 3 results

Boot, robustness and battery. No usernames, hostnames, IPs or Wi-Fi details.

## Autostart

[`scripts/setup_device.sh`](../../scripts/setup_device.sh) (run once with sudo on the Pi, see [Read-only root](#read-only-root-and-data-partition)) creates a `gpi` system user, `/opt/gpi` and `/var/lib/gpi`, and installs the units in [`system/`](../../system/). [`scripts/deploy.sh`](../../scripts/deploy.sh) installs a release from the Mac without sudo: `/opt/gpi/releases/<version>-<commit>-<time>`, an atomic switch of `/opt/gpi/current`, restart of the units (allowed by a polkit rule for the `sudo` group), newest three releases kept.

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
- cloud-init disabled: it only applies Raspberry Pi Imager's first-boot settings; Wi-Fi keeps working (see the data partition below).
- Not needed on the player and disabled: `e2scrub_reap` (10 s of disk I/O), `udisks2`, `keyboard-setup`, `console-setup`, `NetworkManager-wait-online`, `bluetooth` (until stage 4), apt and man-db timers.
- The service starts in parallel with MPD and imports Pillow and the MPD client only when needed.

## Boot splash

The panel only lights up when the `vc4` GPU driver binds; from root that happened at about 14 s. Pi OS already boots through an initramfs (`auto_initramfs=1`), so [`system/initramfs/`](../../system/initramfs/) adds `vc4` and `panel-simple` to it, and an `init-top` script draws the splash picture straight into the framebuffer (`/dev/fb0`, 16 bpp) in the background. It never blocks or fails the boot; the original initramfs is kept as `initramfs8.before-gpi` on the boot partition (copy it back over `initramfs8` to undo).

The picture is the app's `assets/splash.png` (now one per look in [`assets/splash/`](../../app/assets/splash/)) (rendered from the `SplashArt` widget by `test/tools/render_splash_test.dart`), and the Flutter splash screen shows the same PNG, so the handover looks the same.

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


## Read-only root and data partition

The card is set up from scratch, not converted:

1. Flash Raspberry Pi OS Lite 64-bit (trixie, 2026-10-06 image) with Raspberry Pi Imager: user, SSH key, hostname, Wi-Fi.
2. Before the first boot, on the Mac: [`scripts/prepare_card.sh`](../../scripts/prepare_card.sh). It removes `resize` from `cmdline.txt`, so the first boot doesn't grow root over the whole card.
3. Boot (first boot about 4 min, panel dark: the case's display config isn't there yet), copy `scripts/`, `system/`, `config/` and `app/assets/` over, run `sudo sh scripts/setup_device.sh` (about 25 min, mostly `apt full-upgrade`), reboot.
4. `scripts/deploy.sh` from the Mac, copy the library into `/var/lib/gpi/library`.

| Partition | Size | Mounted |
|---|---|---|
| 1 `bootfs` (vfat) | 512 MB | `/boot/firmware`, read-only |
| 2 root (ext4) | 8 GB (3.1 GB used) | read-only under `overlayroot=tmpfs:recurse=0`: writes go to RAM and are gone after a reboot |
| 3 `gpidata` (ext4) | rest (51 GB on 64 GB) | `/data`, read-write |

Kept on `/data` and bind-mounted to the usual paths (fstab), so units, MPD config and deploys are unchanged:

| `/data/…` | Mounted at | Holds |
|---|---|---|
| `gpi` | `/var/lib/gpi` | library, `gpi.db`, cache (covers, MPD database and state) |
| `opt-gpi` | `/opt/gpi` | releases and the `current` link; `deploy.sh` now syncs around the switch |
| `journal` | `/var/log/journal` | persistent journal, capped at 50 MB ([`system/journald-gpi.conf`](../../system/journald-gpi.conf)) |
| `timesync` | `/var/lib/systemd/timesync` | last known time, so the clock doesn't go back on an offline boot |
| `nm-connections` | `/etc/NetworkManager/system-connections` | saved Wi-Fi networks, including Imager's (moved there from netplan, so Settings can forget it; its netplan file is kept in `setup/netplan-moved`) |
| `setup` | | copies of the setup files for reruns |

Stays fixed on root: SSH host keys, machine-id, units and polkit rules. Swap is zram only ([`system/swap-gpi.conf`](../../system/swap-gpi.conf)): the default zram+file mode would write `/var/swap` and, under the overlay, copy it into RAM.

**Maintenance** with [`gpi-maint`](../../system/gpi-maint) (installed to `/usr/local/sbin`):

- `sudo gpi-maint [command]`: a shell (or the command) in a chroot on the real root, writable, with `/boot/firmware` and `/data`; for `apt` or rerunning the setup (`sudo gpi-maint sh /data/setup/scripts/setup_device.sh`). Reboot afterwards: the running system may keep seeing the old version of a replaced file. On exit it drops the kernel's inode cache, since ext4 won't go read-only again while replaced files are still cached.
- `sudo gpi-maint off` / `on`: reboot with a normal writable root, or back.
- From another computer: delete `overlayroot=…` from `cmdline.txt` on the boot partition.

**Checked on the device:**

- Root `overlay` over a read-only `mmcblk0p2`, boot partition `ro`, `/data` and its binds `rw`. The overlay holds about 40 KB; RAM available with the UI running is 190 MB, as before.
- Case switch off and on: clean shutdown (journal reaches the stop jobs), no ext4 recovery, splash and home as before, resume point and sound fine. A file in the home folder is gone after the reboot, one on `/data` stays.
- Deploys work with the root read-only.
- `gpi-maint`: a file written in the chroot lands on the real root, apt and a setup rerun work there, and afterwards no mounts are left and the real root is read-only again. `off` boots with a writable ext4 root, `on` with the overlay again.
- Boot: `gpi-ui` starts 12.6 s after kernel start (was 15 s). Checking and mounting `/data` takes about 1.7 s.

**Known:**

- `systemd-remount-fs.service` shows as failed: it tries to remount the overlay root with the options overlayroot writes into its generated fstab. Harmless (root is already mounted; the gpi units only order after it).
- The clock at boot starts from the time saved on root (systemd reads it before `/data` is mounted); timesyncd then moves it forward from `/data`, and NTP corrects it when online.
- Wi-Fi networks added at runtime are kept: NetworkManager saves them as keyfiles in `/etc/NetworkManager/system-connections`, which is on `/data` (stage 4). Netplan only holds Ethernet now. Moving that folder took a rerun of the NetworkManager part of `setup_device.sh` in `gpi-maint` and a reboot.
- Backups of the stage-1–3 card (full image and the data folder) are kept off the repo.
