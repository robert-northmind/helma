# Battery results

Can software on the Pi know the battery level and whether the case is charging? Checked on the device (2026-11-23) and against published work. No usernames, hostnames, IPs or Wi-Fi details.

## Answer

**No, not with the stock case.** The Pi sees no battery level, no charging state and no low-battery warning. Only the case LED shows charging.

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

## Open

- What happens at the end of a full drain: LED behaviour, whether `get_throttled` trips before the power cuts, and how long before. To be measured in the stage 6 runtime test, logging to `/data`.
- Whether the cartridge connector has spare contacts (matters only for a hardware mod).
