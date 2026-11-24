# Battery results

Can software on the Pi know the battery level and whether the case is charging? Checked on the device (2026-11-23) and against published work. No usernames, hostnames, IPs or Wi-Fi details.

## Answer

**No, not with the stock case.** The Pi sees no battery level, no charging state and no low-battery warning, not even at the very end (see [First drain](#first-drain-2026-11-23)). Only the case LED shows charging and low battery.

## On the device

| Check | Result |
|---|---|
| `/sys/class/power_supply/` | Empty: no fuel gauge or charger driver |
| Hardware I²C | Not usable: GPIO0–3 (I²C0 and I²C1) carry the display (DPI). The only bus present, `i2c-2`, is the internal HDMI DDC bus |
| Spare GPIOs | Only **GPIO10 and GPIO11** (header pins 19 and 23). GPIO0–9, 12–17 and 20–25 are DPI, 18/19 audio, 26/27 power switch. Both spare pins follow whichever pull is set, so the case drives neither of them |
| GPIO10/11 (pulled up), GPIO26, throttled flags while plugging and unplugging the charger, twice | No change |
| `vcgencmd get_throttled` | `0x0` throughout, including the sticky "has occurred" bits: no under-voltage on plug or unplug |
| The case's USB gamepad (`RetroFlag` / `GPi Case`, shown as an Xbox 360 pad) | Raw reports (usbmon) during plug and unplug: none. A button-press test confirmed the capture works; the report's unused bytes stay zero |

**LEDs:** the power LED is green on battery. With the charger plugged in it turns red. Unplugging it: off for about 1 s, then green. The Pi kept running through that gap (no reboot, no under-voltage).

## Published work

From a web search of Retroflag's repos, community scripts, distro trackers, reviews and forums:

- Retroflag's scripts and the 2W display patch use only GPIO26/27; none reads the battery ([retroflag-picase](https://github.com/RetroFlag/retroflag-picase), [GPiCase2-Script](https://github.com/RetroFlag/GPiCase2-Script), [GPICASE2W-display-patch](https://github.com/RetroFlag/GPICASE2W-display-patch)).
- No software battery display exists for any GPi case. A [review](https://raspberrytips.com/gpi-case-2w-review/) names it as the one missing feature, and a [Recalbox request](https://gitlab.com/recalbox/recalbox/-/issues/2369) for it has no replies.
- Battery: built-in 2800 mAh Li-ion, charged through the DC jack ([Retroflag](https://retroflag.com/gpi_case_2w.html)). Single cell is likely but not documented.
- Not found: a schematic, teardown, the charger chip, whether the pack is socketed, what happens at low charge.
- Battery mods exist for other Pi handhelds: an ADS1115 ADC or a low-battery LED wired to a GPIO ([retropie-status-overlay](https://github.com/bverc/retropie-status-overlay), [Silver-Boy](https://github.com/nsilveri/Silver-Boy), [GBZ-Power-Monitor](https://github.com/thinkflo/GBZ-Power-Monitor)). None is documented for the 2W.

## Options

| Option | Gives | Cost |
|---|---|---|
| **None** (stock) | Nothing in software; the LED shows charging | — |
| **Under-voltage flag as a last warning** | Maybe a few seconds' notice before cutoff, maybe none: unknown until a drain test | Software only |
| **Runtime estimate** | Rough "time on battery since last charge" | Software only. Drifts, and can't tell when the charger was plugged in |
| **Fuel gauge mod** (e.g. MAX17048 on the cell, bit-banged I²C with `i2c-gpio` on GPIO10/11) | Percentage and voltage; charging inferred from rising voltage | Open the case, find the battery pads, 4 wires. The battery is in the main body and the Pi is in the cartridge, so wires would cross the cartridge slot unless the connector has spare contacts (unknown) |
| **Charge LED mod** (red LED signal to a GPIO through a level shifter) | Charging yes/no | Same wiring problem as the fuel gauge mod, for less information |

The read-only root already limits the damage when a flat battery cuts power without a clean shutdown.

## Power log

The CPU doesn't slow down as the battery drains: the case boosts the cell to a steady 5 V. The only software-visible sign would be that 5 V sagging below about 4.63 V near empty, which sets the under-voltage flag and throttles the CPU. The first drain showed it doesn't.

To find out without a special test mode, `gpi-powerlog.service` always runs ([`powerlog.py`](../../service/gpi_service/powerlog.py)). It writes to `/var/lib/gpi/powerlog/NNNN.jsonl`, one file per boot (newest 60 kept), every line synced to disk:

- a sample every 30 s: time since boot, wall clock and whether it's NTP-synced, under-voltage alarm, `get_throttled` flags, CPU clock, temperature, core voltage, load, CPU %, free memory, MPD state and volume, Wi-Fi state and signal
- a line at once when the under-voltage alarm or the throttled flags change (checked every 2 s and 6 s)
- a stop line on shutdown; each start line says whether the previous boot ended with one (`clean`) or not (`cut`)

Screen sleep and shutdown reasons are in the journal, also on `/data`. To examine a drain: use the device until it dies, charge it, boot, then read the last lines of the file before the newest one (its start line says `"prev": "cut"`) and the previous boot's journal (`journalctl -b -1`).

## First drain (2026-11-23)

Used normally on battery until it died, screen asleep most of the time, MPD stopped at the end (light load).

**LED, last minutes:**

1. Blinking red, at least about 5 min before the cut. The Pi ran normally.
2. Alternating green and red; each time it's red the screen goes dark. The Pi kept running (no reboot, nothing in the logs), so only the case's backlight was dropping out.
3. Screen dark, LED blinking red only, then off: power cut.

**Power log, to the last line** (written 2 s after the last journal entry, a button press):

- under-voltage alarm 0 and `get_throttled` `0x0` in every line. The alarm is checked every 2 s and logged at once, so it didn't trip earlier than about 2 s before the cut, if at all
- CPU clock normal (600–1000 MHz with the governor), core voltage, temperature and load unchanged
- the next boot's start line says `"prev": "cut"`; `/data` mounted with no ext4 recovery, and the read-only root was untouched

**Conclusion:** the case holds 5 V until its protection cuts the power, so there is no software-visible warning. The only advance warning is the blinking red LED, at least 5 min ahead, which doesn't reach the Pi. Runtime isn't known yet: the starting charge wasn't full and the device was off between sessions.

## Options for a clean low-battery shutdown

| Option | Notes |
|---|---|
| **Accept the risk** (current choice) | Read-only root and an ext4 data partition survive the cut; at most the last few seconds of state (resume position is saved every 15 s while playing) are lost |
| **Red LED to GPIO10** | The service would shut down when the LED starts blinking, about 5 min ahead. Needs the case opened, the LED signal located and level-shifted, and a wire from the case body to the Pi in the cartridge |
| **Fuel gauge mod** | See [Options](#options); same wiring problem, gives a level for a status bar too |

## Open

- Runtime from a full charge (screen asleep, playing vs idle): charge to full, use continuously until empty, read the power log.
- How long exactly the red LED blinks before the cut (matters for the LED mod).
- Whether the cartridge connector has spare contacts (matters only for a hardware mod).
