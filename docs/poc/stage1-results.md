# Stage 1 results

Findings from the hardware spike ([guide](stage1-guide.md)). No usernames, hostnames, IPs, Wi-Fi details or serials.

## Versions

| Item | Value | Date |
|---|---|---|
| OS | Raspberry Pi OS Lite 64-bit, Debian 13 (trixie), after `apt full-upgrade` | 2026-11-22 |
| Kernel | `6.18.50+rpt-rpi-v8` | 2026-11-22 |
| Board | Raspberry Pi Zero 2 W Rev 1.0 | 2026-11-22 |
| flutter-pi | | |
| Flutter / engine | | |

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
  | Round button with star icon (Home) | `BTN_MODE` (316) |
  | Round button with flag icon | no event (likely the case's turbo button, handled in hardware; to confirm) |

  Each press gives one press and one release, no auto-repeat. No shoulder buttons on the front; no `BTN_TL/TR` events seen. The volume wheel sends no events: it works in the case's hardware, so software can't read it. A parent volume limit has to cap the software (ALSA) level; the wheel only turns down from there. Device also advertises `BTN_TL/TR`, `BTN_THUMBL/R`, analog sticks and rumble that the case doesn't have.
