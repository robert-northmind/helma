# Stage 1 results

Findings from the hardware spike ([guide](stage1-guide.md)). No usernames, hostnames, IPs, Wi-Fi details or serials.

## Versions

| Item | Value | Date |
|---|---|---|
| OS | Raspberry Pi OS Lite 64-bit, Debian 13 (trixie), after `apt full-upgrade` | 2026-11-22 |
| Kernel | `6.18.60+rpt-rpi-v8` (was `6.18.50` before a later apt upgrade) | 2026-11-23 |
| Board | Raspberry Pi Zero 2 W Rev 1.0 | 2026-11-22 |
| flutter-pi | `release/1.1.1` (prebuilt binary bundled by `flutterpi_tool`) | 2026-11-23 |
| flutterpi_tool | git `248d799` (reports 0.12.0) | 2026-11-23 |
| Flutter / engine | Flutter 3.47.6 (`5fc3468`), engine `692136c`, Dart 3.13.5 | 2026-11-23 |
| Mesa / GPU | Mesa 26.2.7, `VC4 V3D 2.1`, OpenGL ES 2.0 | 2026-11-23 |

## Findings

- Part 1: board is headerless (40 empty holes).
- Part 2–3: Imager flash with Wi-Fi + SSH key works; first boot outside the case reaches SSH over 2.4 GHz Wi-Fi.
- Part 4: case assembled following the paper manual; SAFE SHUTDOWN switch left OFF.
- Part 5c: **KMS display works** on first try: boot console and login prompt shown on the panel with:

  ```
  dtoverlay=vc4-kms-dpi-generic,rgb666-padhi
  dtparam=hactive=640,hfp=20,hsync=1,hbp=20
  dtparam=vactive=480,vfp=1,vsync=1,vbp=2
  dtparam=clock-frequency=19200000
  ```

  Orientation correct, not mirrored, text sharp, background black. Text sits right at the left edge but is fully visible (the console has no margin; the UI will add padding). RGB order correct (red, green, blue, white blocks show as expected): `rgb666-padhi` confirmed.
- Part 5d: **speaker audio works** with `dtoverlay=audremap,pins_18_19,swap_lr`. ALSA card 0 is `bcm2835 Headphones` (default device). First test was silent only because the volume wheel was turned down. Card 1 `vc4hdmi` exists but is unused (disable later). Headphones (switches automatically when plugged in) and volume wheel work. Whether software can read the wheel: check in Part 7.
- Part 5e: **the Pi can't turn the backlight off.** `/sys/class/backlight/` is empty. Blanking the display (`echo 4 > /sys/class/graphics/fb0/blank`, KMS display off) clears the picture but the backlight keeps glowing at the same brightness; `echo 0` restores it. Screen sleep can therefore only show black for now; the real battery saving must come from auto power-off. Open: measure how much the backlight draws, and whether the case's backlight could be switched by a spare GPIO (hardware mod, later).
- Part 6: **safe shutdown works** with kernel overlays only, no script (SAFE SHUTDOWN switch ON):

  ```
  gpio=27=op,dh
  dtoverlay=gpio-poweroff,gpiopin=27,active_low=1
  dtoverlay=gpio-shutdown,gpio_pin=26,active_low=1,gpio_pull=up
  ```

  `pinctrl`: GPIO26 input, reads high with the switch on (pull shows `--`, the case seems to drive it); GPIO27 output high. Flipping the main switch off: shutdown messages on screen, power cuts about 1–2 s later. Previous-boot journal shows `systemd-poweroff`, all filesystems unmounted, `umount.target` and `poweroff.target` reached, `systemd-shutdown` syncing. Next boot: no ext4 recovery/orphan messages (3 clean switch-offs so far).
  Pi OS keeps the journal in RAM (`/usr/lib/systemd/journald.conf.d/40-rpi-volatile-storage.conf`); for testing it is overridden with `/etc/systemd/journald.conf.d/90-gpi-testing.conf` (`Storage=persistent`). Revisit in stage 3 (read-only root).
  Switch off about 10 s into boot: clean poweroff, no ext4 recovery.
  Skipped for now (assumed to work, not verified): more idle cycles, switch-off while playing, switch-off while charging. Re-check in stage 3 (20 switch-offs mid-playback) and stage 6 (charging).
- Part 7: **buttons work, no driver needed.** The case's controller is a USB gamepad identifying as `Microsoft X-Box 360 pad` (vendor `0x045e`, product `0x028e`, kernel `xpad` driver), `/dev/input/event1`. `/dev/input/event0` is `soc:shutdown_button` (the power switch from Part 6).

  | Physical input | evdev event |
  |---|---|
  | D-pad up / down | `ABS_HAT0Y` −1 / +1 (0 on release) |
  | D-pad left / right | `ABS_HAT0X` −1 / +1 (0 on release) |
  | A | `BTN_SOUTH` (304) |
  | B | `BTN_EAST` (305) |
  | X | `BTN_NORTH` (307) |
  | Y | `BTN_WEST` (308) |
  | Select (grey pill, left) | `BTN_SELECT` (314) |
  | Start (grey pill, right) | `BTN_START` (315) |
  | Round button with star icon | `BTN_START` (315), same as Start |
  | Round button with flag icon (Home) | `BTN_MODE` (316) |

  Each press gives one press and one release, no auto-repeat. No shoulder buttons on the front; no `BTN_TL/TR` events seen. The volume wheel sends no events: it works in the case's hardware, so software can't read it. A parent volume limit has to cap the software (ALSA) level; the wheel only turns down from there. Device also advertises `BTN_TL/TR`, `BTN_THUMBL/R`, analog sticks and rumble that the case doesn't have.

  Correction from Part 8 (re-captured with evdev, 2026-11-23): the star button sends `BTN_START` like Start, and the flag button sends `BTN_MODE`. The first Part 7 capture had these two wrong.
- Part 8: **flutter-pi renders the probe correctly** on the panel (debug build from the Mac). 640×480 at 58.25 Hz, correct orientation, all four border edges visible, colour bars correct. No flutter-pi source build needed: `flutterpi_tool build` puts a prebuilt `flutter-pi` binary and the engine into the bundle; the Pi only needs runtime libraries:

  ```
  sudo apt install --no-install-recommends libgbm1 libinput10 libxkbcommon0 libegl1 libgles2 \
    libvulkan1 libgl1-mesa-dri libgstreamer1.0-0 libgstreamer-plugins-base1.0-0 fonts-dejavu-core fontconfig
  ```

  Run with `./flutter-pi <bundle dir>` (debug is the default; there is no `--debug` flag). flutter-pi reports physical size 154×83 mm (wrong for a 3″ panel) and a device pixel ratio of 1.09; pass `-d` to fix the ratio if layouts need it. Harmless log lines: unknown DRM properties `panel orientation` and `BACKGROUND_COLOR`, "non-square pixels".
  **Buttons don't reach flutter-pi directly**: the pad is tagged `ID_INPUT_JOYSTICK` only, and libinput (used by flutter-pi) ignores joysticks. A uinput bridge ([`scripts/pad_to_keys.py`](../../scripts/pad_to_keys.py), needs `python3-evdev` and root) re-emits the pad as keyboard keys; with it all buttons reach the app (D-pad → arrows, A → Enter, B → Escape, X/Y → X/Y, Select → Tab, Start and star → Space, flag → Home).
  Memory (debug build, JIT): system total 415 MB; used 124 MB before start, 242 MB while the probe runs; flutter-pi RSS about 215 MB. CPU at idle: 0%. - Part 8 release build: **works on the panel**, same picture, buttons instant (with the bridge). Built natively in a linux/arm64 Docker container on the Mac ([`tools/release_builder`](../../tools/release_builder/Dockerfile), [`scripts/build_release.sh`](../../scripts/build_release.sh)); `flutterpi_tool` ships a `linux-arm64` host `gen_snapshot`, so no Rosetta or x86 emulation is needed. Bundle: `app.so` 3.3 MB, release `libflutter_engine.so` 20 MB (debug: 48 MB engine + 43 MB kernel blob). Run with `flutter-pi --release <bundle dir>`.

  | | Debug (JIT) | Release (AOT) |
  |---|---|---|
  | System memory used, before → running | 124 → 242 MB (+118) | 131 → 182 MB (+51) |
  | flutter-pi RSS | about 215 MB | about 99 MB (72 MB shared) |
  | CPU at idle | 0% | 0% |

  Memory is no longer a blocker for flutter-pi on 512 MB: about 230 MB stays available with the probe running. Re-measure with the real UI (cover art) in stage 2.
