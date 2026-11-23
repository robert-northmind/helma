# Stage 1 guide: hardware spike

Goal: GPi Case 2W + Pi Zero 2 W boots, shows a 640×480 screen, plays audio, reads buttons, and the power switch shuts down safely. Also find out whether the Pi can turn the screen dark (for battery-saving screen sleep).

Rules while following this guide:

- Do one part at a time. Don't continue until the check passes.
- Never commit Wi-Fi names/passwords, your username, SSH keys, IPs or logs. Use `<user>`, `<hostname>`, `<wifi>` in notes.
- Write results in `docs/poc/stage1-results.md` (versions, what worked, what didn't).

Assembly steps below come from the paper manual in the box (steps 1–10). Retroflag's pages and the patch repo are the sources for the software parts. Items marked **VERIFY** are unproven for this exact setup.

**Verified so far (2026-11-22):** parts 1–7 work; see [stage1-results.md](stage1-results.md). The working boot config is in [`config/config.txt.example`](../../config/config.txt.example).

---

## Part 0: What you need

- [x] GPi Case 2W (box says Zero / Zero W / Zero 2 W)
- [x] Pi Zero 2 W, headerless (listing: "unbestückter 40-Pin GPIO Connector")
- [x] microSD card: SanDisk High Endurance 64 GB microSDXC (V30, U3), with SD adapter
- [ ] USB-to-DC cable from the case + 5 V USB-A charger
- [ ] Micro-USB cable + USB power for the first boot outside the case
- [ ] Mac with a microSD reader (the card's SD adapter works in an SD slot)
- [ ] Small screwdriver (in the case box)
- [ ] Raspberry Pi Imager: https://www.raspberrypi.com/software/

---

## Part 1: Check the Pi header

The case connects to the Pi through pogo pins, so the Pi must have **no soldered header**: just 40 empty holes.

The shop listing says the header is unpopulated. Still check the board itself, since listing photos can be generic.

- [ ] Look at the Pi. Empty holes along the long edge = good.
- [ ] If there are soldered pins, stop. The Pi probably won't fit the case.

Note the model printed on the board: Zero 2 W. (A Pi Zero W or Zero 1 also fits the case but is far too slow for this plan.)

---

## Part 2: Flash the SD card

1. Insert the card into your Mac.
2. Open Raspberry Pi Imager.
3. **Device**: Raspberry Pi Zero 2 W.
4. **OS**: Raspberry Pi OS (other) → **Raspberry Pi OS Lite (64-bit)**.
5. **Storage**: your card. Check the size; this erases it.
6. In the customisation screen set:
   - Hostname: e.g. `gpi-music`
   - Username + password: pick your own. Don't reuse a real password.
   - Wi-Fi: your **2.4 GHz** network (the Zero 2 W only does 802.11 b/g/n at 2.4 GHz). A router that uses one name for both bands normally works. Set the country.
   - Locale and timezone.
   - Enable SSH. Prefer **public key**: paste the output of `cat ~/.ssh/id_ed25519.pub`. If you have no key: `ssh-keygen -t ed25519`.
7. Write and wait for verify to finish.

Check:
- [ ] Imager says the write finished and verified.

Don't eject yet.

---

## Part 3: Boot the Pi alone first (no case)

This proves the Pi, card and Wi-Fi work before you add anything else.

1. Eject the card, put it in the Pi's microSD slot.
2. Power the Pi from a micro-USB cable in the port marked **PWR IN** (at the board's end). The middle port marked **USB** is for data only.
3. Wait about 2 minutes (the first boot is slow).
4. On the Mac: `ssh <user>@<hostname>.local`

Check:
- [ ] You get a shell prompt.

If it fails:
- Wait 5 minutes and try again.
- Check your router's device list for the hostname.
- Re-flash and re-check the Wi-Fi name, password and country.
- The network must be 2.4 GHz.

Then run these on the Pi and save the output in `docs/poc/stage1-results.md`:

```sh
sudo apt update && sudo apt full-upgrade -y
cat /etc/os-release | head -3
uname -r
cat /proc/device-tree/model; echo
```

Reboot if it asks, then `sudo poweroff`. Wait until the green LED stops blinking, then unplug.

---

## Part 4: Assemble the case

Work on a table with the switch on the case set to **OFF**. Don't force anything.

1. Case switch to **OFF**. Slide the cartridge-style top cover off (manual step 1). Leave the small **SAFE SHUTDOWN** switch on **OFF** (default) until Part 6.

   The manual's step 1 (safe shutdown script) and step 2 (GPi Case patch) are software. Skip them here: this guide does them in Part 5 (display/audio) and Part 6 (shutdown), adapted for current Pi OS.
2. Open the two shells. Take out the PCB **[A]** and the SD extension cover **[B]** from shell 1 (manual step 2).
3. Fit the small black FPC adapter **[C]** onto the Pi's **camera connector**, next to the micro-USB ports. Lift the connector latch, insert the adapter, press the latch down (manual step 3).
4. Lay the Pi in shell 1. The pogo-pin side faces the pin holes along the bottom edge. The Pi's holes line up with the 4 corner posts (manual step 4).
5. Place the PCB **[A]** over it. Connect its flat cable to adapter **[C]** (manual steps 5–6). The ribbon must be fully seated and the latch closed.
6. Insert the microSD extension **[B]** into the Pi's card slot and seat it in shell 1's side slot (manual step 7).
7. Close shell 2 on top (manual step 8).
8. Fit the 4 screws **[D]**. Snug only; don't over-tighten (manual step 9).
9. Slide the cartridge cover back on (manual step 10).

Photos help: take one after step 5 before closing the shells.

Check:
- [ ] Shells close flat with no pinched cables.
- [ ] The microSD extension sticks out of the side slot.

The microSD card goes into this **side slot** (card contacts facing the manual's drawing).

---

## Part 5: Display, audio and power config

**Important:** Retroflag's patch targets Recalbox and RetroPie. It uses legacy display settings that Flutter can't use. Plain Pi OS needs a KMS-compatible DPI config. This part is an experiment: record each attempt.

What Retroflag's `config.txt` for the Zero 2 W uses (from their GitHub patch repo, Recalbox version):

```
dtoverlay=dpi-pizero-gpicase
enable_dpi_lcd=1
display_default_lcd=1
dpi_group=2
dpi_mode=87
dpi_output_format=0x00016
hdmi_timings=640 0 20 1 20 480 0 1 1 2 0 0 0 60 0 19200000 1
framebuffer_width=640
framebuffer_height=480
dtoverlay=pwm-audio-pizero-gpicase
audio_pwm_mode=2
disable_pvt=1
dtparam=audio=on
```

Timings in plain numbers: 640×480 at 60 Hz, 19.2 MHz pixel clock, horizontal front/sync/back = 20/1/20, vertical = 1/1/2.

The overlays `dpi-pizero-gpicase` and `pwm-audio-pizero-gpicase` are **not part of stock Pi OS**, so they must be taken from Retroflag's zip.

### 5a. Get the manufacturer files

On the Mac:

1. Open https://support.retroflag.com and find "GPi Case 2W" downloads (also see https://github.com/RetroFlag/GPICASE2W-display-patch).
2. Download the RetroPie + Zero 2 patch zip and the safe shutdown script for the 2W.
3. Unzip into a **new empty folder** (outside this repo). **Read** every file before using it.
4. Note where the `.dtbo` overlay files and any `config.txt` lines are.

Check:
- [ ] You can describe what the patch changes in 3 lines.

### 5b. Legacy config (only if 5c shows nothing)

Skip this unless the KMS config stays black. It then helps tell a wiring problem from a config problem.

1. Power the Pi off, pull the card, put it in the Mac.
2. Open the `bootfs` volume on the card.
3. Copy the `.dtbo` files from the zip into `bootfs/overlays/`.
4. Back up `config.txt` as `config.txt.orig`.
5. Append the patch's display and audio settings to `config.txt`. Don't copy kernel overclock lines.
6. Put the card in the case's side slot, switch **ON**.

Check:
- [ ] The screen shows boot text at the right orientation, 640×480.
- [ ] You can still `ssh` in.

Screen black? Wait 2 minutes, then SSH in and look at `dmesg | grep -i -E "dpi|drm|panel"`. Use the **power cable only** while testing (DC input on the case).

### 5c. KMS display (what Flutter needs)

Pi OS defaults to `dtoverlay=vc4-kms-v3d`. A DPI panel on KMS uses `vc4-kms-dpi-generic` with timings. The candidate below is translated from Retroflag's patch ([commit `19a2ac5`](https://github.com/RetroFlag/GPICASE2W-display-patch/tree/19a2ac5d8c067a84e6eb4174aad8e86857c99401)) using the [overlay docs](https://github.com/raspberrypi/linux/blob/rpi-6.12.y/arch/arm/boot/dts/overlays/README), and is **untested on the real panel**.

Experiment on the Pi: back up `/boot/firmware/config.txt`, **remove** the legacy DPI lines (don't layer both), and try:

```
dtoverlay=vc4-kms-v3d
# RGB666 padded pin map: GPIO0-9, 12-17, 20-25.
# Leaves GPIO18/19 for PWM audio and GPIO26/27 for the case power switch.
dtoverlay=vc4-kms-dpi-generic,rgb666-padhi
dtparam=hactive=640,hfp=20,hsync=1,hbp=20
dtparam=vactive=480,vfp=1,vsync=1,vbp=2
dtparam=clock-frequency=19200000
```

Pin map rules:

- Keep `rgb666-padhi`. The unpadded RGB666 map collides with PWM audio (GPIO18/19).
- **Don't use `rgb888`/24-bit**: it claims GPIO26/27, which the power switch needs.
- If colours are swapped, try `bgr666-padhi` before anything else.

Confirmed from the patch zip (`GPiCase2Wpatch_retropie+zero2.zip`, `config.txt`): `hdmi_timings=640 0 20 1 20 480 0 1 1 2 0 0 0 60 0 19200000 1` (so `hfp=20`, about 59 Hz) and `dpi_output_format=0x00016` (18-bit RGB666 "configuration 2", RGB order), which matches `rgb666-padhi`. The zip's other files: a RetroPie `dpi24.dtbo`, an unused `pwm-audio-pi-zero.dtbo`, and Windows `.bat` installers. None are needed for KMS.

Test:

```sh
sudo apt install kmscube libdrm-tests
modetest -c        # DPI connector listed with a 640x480 mode
kmscube            # spinning cube on the panel
```

Record: working overlay lines, orientation, colour order, `modetest -c` output. If nothing works after an afternoon, stop and note the blocker (the plan says to revisit the embedder choice).

### 5d. Audio

PWM audio on the Zero is on GPIO 18/19 (that's why 5c uses the padded pin map). Try:

```
dtoverlay=audremap,pins_18_19,swap_lr
```

This is the line from Retroflag's patch (`swap_lr` swaps left/right). Keep `dtparam=audio=on`. Test:

```sh
sudo apt install alsa-utils
aplay -l
speaker-test -t sine -f 440 -c 2
```

Check:
- [ ] A tone from the speaker.
- [ ] The tone also reaches headphones (plug them in).
- [ ] The wheel changes volume. If not, note it for later.

### 5e. Can the Pi turn the screen dark?

This decides how screen sleep works (see "Battery life" in the plan). Run it in a dark room so you can see whether the backlight glows. Nothing else should be using the display (stop `kmscube`).

1. Look for a backlight device:

   ```sh
   ls /sys/class/backlight/
   ```

   If something is listed, try `echo 0 | sudo tee /sys/class/backlight/*/brightness`, then set it back to the value from `cat .../max_brightness`.
2. Blank the console (this asks KMS to turn the display output off):

   ```sh
   sudo setterm --blank force --term /dev/tty1 < /dev/tty1
   # wake again:
   sudo setterm --blank poke --term /dev/tty1 < /dev/tty1
   ```

3. **VERIFY** alternative: find the connector ID with `modetest -c`, then `sudo modetest -M vc4 -w <id>:DPMS:3` (off) and `:DPMS:0` (on).
4. Check Retroflag's patch files from 5a for any backlight GPIO or brightness setting.

Check (record each in the results):
- [ ] Backlight goes fully dark, stays lit with a black picture, or something else?
- [ ] The display comes back correctly after waking.
- [ ] The case's own brightness control (if any): how it's operated.

If you have an inline USB power meter: with the battery full, note the draw with screen on, screen blanked, and Wi-Fi off (`sudo rfkill block wifi`, only from the local console, not over SSH).

---

## Part 6: Safe shutdown

Do this before building anything else. The switch must shut the OS down cleanly and cut power.

**What the case does** (from Retroflag's [`SafeShutdown_gpi.py`](https://github.com/RetroFlag/retroflag-picase/blob/master/SafeShutdown_gpi.py)):

- The case has a small **SAFE SHUTDOWN** slide switch (on the back near the top, see the manual drawing; default **OFF**). With it OFF, the power switch cuts power instantly. With it ON, the case lets the Pi shut down first.
- **GPIO26** = power switch. It reads low when the switch is turned off (internal pull-up).
- **GPIO27** = power hold. The Pi keeps it high while running; when it drops, the case cuts power.

**Don't use Retroflag's installer** (`install_gpi.sh`). It is for RetroPie: it pipes a script into `sudo bash`, downloads with certificate checks disabled, relies on `/etc/rc.local` (not on current Pi OS), and its handler calls `reboot` instead of a shutdown.

**Our approach: kernel overlays, no script.** **VERIFY** on the hardware. Add to `/boot/firmware/config.txt`:

```
# GPi Case safe shutdown
gpio=27=op,dh                                              # hold power on from early boot
dtoverlay=gpio-poweroff,gpiopin=27,active_low=1            # drop GPIO27 only at the very end of poweroff
dtoverlay=gpio-shutdown,gpio_pin=26,active_low=1,gpio_pull=up   # switch off = power key = clean shutdown
```

- `gpio-shutdown` turns the switch into a power key; systemd-logind runs a normal `poweroff`.
- `gpio-poweroff` releases the power hold only after filesystems are unmounted, so power can't be cut mid-shutdown. A `reboot` doesn't touch it.
- A Python script that holds GPIO27 would release it when systemd stops the script, which can be before the disks are unmounted.

Steps:

1. Add the lines, then `sudo reboot` with the SAFE SHUTDOWN switch still **OFF**.
2. Check: `pinctrl get 26,27` shows 26 as input with pull-up (high), 27 as output high.
3. `sudo poweroff`, unplug, then set SAFE SHUTDOWN to **ON** and power on with the main switch.
4. Watch over SSH: `journalctl -f`. Flip the main switch to OFF. Expect "Power key pressed" and a normal shutdown, then the screen goes dark and power cuts.

If it doesn't work: set SAFE SHUTDOWN back to OFF, remove the three lines, and report what happened. Fallback is a small systemd service with gpiozero that watches GPIO26 and runs `systemctl poweroff`, keeping the `gpio-poweroff` line for the power cut.

Check, repeat each **5 times**:
- [ ] Switch to OFF while idle: logs show a clean shutdown, power cuts, screen goes dark.
- [ ] Switch to ON: it boots again.
- [ ] Flip OFF during boot.
- [ ] Flip OFF while on the charger.
- [ ] After all this, `sudo journalctl -b -1 | tail` shows no filesystem errors.

Only `dmesg` and `journalctl` outputs with no private data go into the results doc.

---

## Part 7: Buttons

```sh
sudo apt install evtest
sudo evtest
```

Choose the device that shows the GPi buttons (could be GPIO keys, or none, depending on the case wiring: **VERIFY**). Press every button and the D-pad; note the key names. Also check the volume wheel.

Check:
- [ ] Table in results: physical input → key code.
- [ ] Turbo/swap features: a held button doesn't auto-repeat (turbo off).

---

## Part 8: flutter-pi test

Only start after display (5c) works.

Known from testing on an Apple Silicon Mac:

- With Flutter 3.47.6, the released `flutterpi_tool` 0.12.0 doesn't compile. Upstream commit [`248d799`](https://github.com/ardera/flutterpi_tool/commit/248d79914b84ce89b44435ad8f104e81a37e1ffc) works.
- `flutterpi_tool build --arch=arm64 --debug` works on the Mac. A **release** build doesn't (its macOS `gen_snapshot` is x86_64). Build release in a linux/arm64 container instead: `scripts/build_release.sh tools/display_probe` (needs Docker; runs natively on Apple Silicon).
- Test with a small display probe app: a border on all four edges, colour bars, and a label that changes on left/right and A/Enter.

Steps:

1. On the Mac, install the pinned tool in its own pub cache:

   ```sh
   export PUB_CACHE=~/.cache/gpi-flutterpi-pub-cache
   flutter pub global activate --source git https://github.com/ardera/flutterpi_tool.git \
     --git-ref 248d79914b84ce89b44435ad8f104e81a37e1ffc
   ```

2. Build the probe in [`tools/display_probe`](../../tools/display_probe/): `$PUB_CACHE/bin/flutterpi_tool build --arch=arm64 --debug`. The bundle in `build/flutter-pi/aarch64-generic/` already contains a prebuilt `flutter-pi` and the engine, so flutter-pi doesn't need building on the Pi.
3. On the Pi, install the runtime libraries (list in [stage1-results.md](stage1-results.md), Part 8), copy the bundle over (`rsync -a build/flutter-pi/aarch64-generic/ <user>@<hostname>.local:gpi-probe/`) and run `./flutter-pi gpi-probe` over SSH. Check `ldd ./flutter-pi | grep "not found"` is empty first.
4. Release: `scripts/build_release.sh tools/display_probe`, copy the bundle the same way (without the debug `kernel_blob.bin`), run `./flutter-pi --release <bundle dir>`.
5. For buttons, also run `sudo python3 scripts/pad_to_keys.py` (needs `python3-evdev`) before starting flutter-pi. **Record** Flutter, engine, flutter-pi and tool versions.

Check:
- [x] Image at the correct 640×480 orientation; all four border edges visible; colour bars correct.
- [x] Button presses reach the app (via the uinput bridge).
- [x] Idle memory and CPU recorded with `free -m` and `top` (debug build).

---

## Part 9: Wrap up

- [ ] Fill in `docs/poc/stage1-results.md`: OS, kernel, working config, overlays, script, button table, screen-dark result, power readings.
- [ ] Tick off `docs/poc/status.md`.
- [ ] Run a secret check before committing (look for Wi-Fi, passwords, keys, hostnames, IPs, serials).
- [ ] Commit only text/config examples, e.g. `config/config.txt.example`.

Then: stage 2 (offline player).

---

## Problems you may hit

| Symptom | Likely cause |
|---|---|
| No SSH after first boot | Wrong Wi-Fi, 5 GHz network, wrong country, card not flashed |
| Black screen in case | Display ribbon not seated, wrong overlay, KMS config not matching |
| Wrong colours | Wrong RGB mode in the DPI overlay (try `bgr666-padhi`) |
| Power switch stops working after display change | Display pin map claims GPIO26/27 (don't use `rgb888`) |
| Sound stops after display change | Display pin map claims GPIO18/19 (use a padded map) |
| No sound | Wrong audio overlay / PWM pins |
| Power stays on after OFF | SAFE SHUTDOWN switch is OFF, or GPIO27 isn't released at poweroff |
| Turns off by itself shortly after boot | SAFE SHUTDOWN is ON but nothing holds GPIO27 high yet |
| Won't power on | Switch OFF, empty battery (charge first), cable in wrong port |
