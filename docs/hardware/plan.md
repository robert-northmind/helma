# Own hardware: plan

Working doc for giving Helma its own hardware. Written 2026-12-15. Nothing is bought, built or measured yet. Prices and stock are a snapshot of that day.

**New here? Read [Where things stand](#where-things-stand), then start at [Next steps](#next-steps).**

## Why

- The Retroflag GPi Case 2W ended production in August 2025.
- The Raspberry Pi Zero 2 W is out of stock across the EU (Berrybase and Reichelt on 2026-12-15). It is not discontinued: production is promised until at least January 2030.

## The target

A small portrait pocket player with the screen on top, buttons below and a volume wheel on the side. The reference for size and layout is the [Hidizs AP30](https://www.hidizs.net/products/hidizs-ap30-music-boy-the-truly-wearable-palm-sized-hi-res-music-player): 68 × 53 × 17 mm, 2.0" screen, 1200 mAh, volume wheel. Helma gets its own shell in that spirit, not a copy of it.

What it must have:

| Need | Detail |
|---|---|
| Spotify | Soloist runs only on Linux (64-bit or 32-bit ARM, glibc, PulseAudio or PipeWire). So: a Cortex-A chip, 512 MB RAM or more, Wi-Fi. See [spotify.md](../poc/spotify.md) |
| Screen | 2.0" to 2.8", with a display the Flutter UI can drive (flutter-pi needs DRM/KMS) |
| Speaker | Built in. About as loud as the GPi's |
| Controls | D-pad, A, B, X, Y, volume wheel, power. That is all the UI uses ([first steps](../guide/first-steps.md)) |
| Charging | USB-C, and it plays while charging |
| Battery | Long enough that neither child nor parent is annoyed by charging. Working target: about 10 h of playing, so about one charge a week at 1–1.5 h a day (an assumption) |
| Auto power-off | Switches itself off when left idle. The GPi case can't: it keeps power after a software shutdown ([stage 3](../poc/stage3-results.md)) |
| Battery level | Shown on screen, with a low-battery warning. Today the Pi sees nothing ([battery results](../poc/battery-results.md)) |
| Look | Neutral, for small children. Not a gaming handheld |

## Where things stand

### The AP30's exact size is out

The AP30 is that small and runs 10–12 h because it has a small audio chip, no Linux and no Wi-Fi. Helma needs Linux and Wi-Fi, which draw several times more. In an AP30-size body a 1200 mAh cell would last about 2 to 3.5 h, with no room for a speaker. Both were rejected. So the look stays and the body grows.

![Four sizes to scale: AP30, Helma at 1.25× and 1.5×, and the GPi Case 2W](../images/hardware/sizes.svg)

The aim is the 1.25× body (red). Whether a 5000 mAh cell fits in it is the main open question; the 1.5× body is the fallback.

### Power budget

Calculated, not measured. Assumptions: Pi 200 mA, speaker amp 80 mA, backlight 50–100 mA, all at 5 V; cell at 3.7 V; 85% through the boost converter.

| Cell | Screen on (about 1.65 W) | Screen asleep (about 1.4 W) |
|---|---|---|
| 1200 mAh | 2.3 h | 2.7 h |
| 3000 mAh | 5.7 h | 6.7 h |
| 5000 mAh | 9.5 h | 11.2 h |

Published measurements of the Pi Zero 2 W suggest the Pi part may be lower than assumed:

- Idle with Wi-Fi connected: about 120 mA ([CNX Software](https://www.cnx-software.com/2021/12/09/raspberry-pi-zero-2-w-power-consumption/), [pidramble](https://www.pidramble.com/wiki/benchmarks/power-consumption)).
- All four cores busy: 370–460 mA ([Jeff Geerling](https://www.jeffgeerling.com/blog/2021/disabling-cores-reduce-pi-zero-2-ws-power-consumption-half/)).
- Wi-Fi under heavy traffic: about +190 mA (CNX Software).
- Halted after a shutdown: about 45 mA ([Hackaday](https://hackaday.com/2021/11/01/the-pi-zero-2-w-is-the-most-efficient-pi)). So "off" needs a board that cuts the power.
- No suspend-to-RAM on the Zero 2 W. Raspberry Pi previews it for the Pi 5 family only ([raspberrypi.com](https://www.raspberrypi.com/news/suspend-to-ram-comes-to-raspberry-pi-5/)).

Not found anywhere: the draw while streaming audio over Wi-Fi. Step 1 below measures it.

## Three routes

### A. Module build

A Pi Zero 2 W with bought boards (power board with gauge, small screen, I2S amp, speaker, buttons, wheel) in a printed shell.

- For: same software as today. Spotify on the platform it is tested on. Little or no PCB design.
- Against: needs the Pi that is out of stock. Stacked boards make it thick (about 25 mm). No sleep, only on and off.
- Unknown: whether flutter-pi works on a small SPI screen; which cell, power board and speaker fit. **The parts research for this route was started and stopped on 2026-12-15 with no results** (see step 4).

### B. Donor handheld

Buy a finished small Linux handheld for €50–90, put a Helma image on it, and later move its board, screen and battery into an own shell. It brings screen, speaker, battery, USB-C charging, a battery gauge and 1 GB RAM on one tested board.

Findings from the research on 2026-12-15 (pages opened unless marked):

| Device | Size (mm) | Chip | Battery | Linux | Note |
|---|---|---|---|---|---|
| [Anbernic RG353VS](https://rocknix.org/devices/anbernic/rg353pmvvs/) | 126 × 83 × 21 | RK3566 | 3200 mAh | Mainline kernel, open GPU driver (Panfrost), battery gauge and Wi-Fi all upstream | Best software base. $78 from China, no EU stock found. One speaker. 2022 product |
| [Anbernic RG35XX Plus](https://rocknix.org/devices/anbernic/rg35xx-plus/) | 117 × 81 × 22 | H700 | 3300 mAh | Mainline plus ROCKNIX patches for the screen; battery gauge upstream | Closest ready-made portrait body. Looks discontinued at Anbernic; about €68–84 in EU shops (snippets) |
| [Anbernic RG35XX H](https://anbernic.com/en-de/products/rg35xx-h) | 145 × 69 × 16 | H700 | 3300 mAh | Same board family. Debian 13 with Wayland runs on it ([Handtop](https://github.com/junsulee119/handtop)) | Landscape, so only a test bed. $55, ships to the EU |
| [Miyoo Flip V2](https://github.com/apommel/FlipBase) | 84 × 80 × 24.5 closed | RK3566 | 3000 mAh | FlipBase: mainline kernel, Buildroot, Panfrost, boots from the card | Clamshell, so internals only. One or two maintainers. EU stock unclear |
| [TrimUI Brick](https://knulli.org/devices/trimui/brick/) | 110 × 73 × 20 | A133P | 3000 mAh | Vendor kernel only; PowerVR GPU without a usable open driver | **Ruled out**: the ideal shape, but flutter-pi can't run on it |

Also ruled out: anything without Wi-Fi (RG28XX, GKD Pixel 2, Powkiddy V10, RG Nano) or with too little RAM (Miyoo Mini Plus).

- For: cheapest complete hardware. Suspend-to-RAM exists on these chips, so a press could wake it at once instead of a 25 s boot. Battery level readable from Linux. No Pi needed.
- Against: Soloist is untested off a Raspberry Pi. Nobody was found running flutter-pi on these. It rests on community kernels (ROCKNIX). Sleep is young on the H700: about 3% per hour, merged September 2026 ([PR](https://github.com/ROCKNIX/distribution/pull/3316)). The stock bodies look like game consoles, and each model sells for only a few years.

### C. Own board

A carrier board made to order, holding the computer module, charger, gauge, amp and buttons, in an own shell. The thinnest result and the only route to a real product.

- Module: the Raspberry Pi CM0 is the Zero 2 W's chip on a 39 × 33 mm solder-down module. Not officially sold outside China; about $33–35 on AliExpress ([CNX Software](https://www.cnx-software.com/2026/04/27/raspberry-pi-cm0-system-on-module-is-now-sold-for-33-and-up-on-aliexpress/)).
- Cost of assembled boards: a comparable 4-layer board with 75 part types was quoted by JLCPCB at $475 for 5 and $594 for 10, before shipping ([JLCPCB](https://jlcpcb.com/blog/reduce-pcb-assembly-cost-prototype)).
- No design to fork was found that is small, portrait, Zero-based and permissively licensed. Nearest: [Beepy](https://github.com/sqfmi/beepy-hardware) and [Hackberry Pi Zero](https://github.com/ZitaoTech/Hackberry-Pi_Zero) (both MIT), [PiPod](https://github.com/BramRausch/PiPod) (a Pi Zero music player).
- Buttons: custom silicone pads need tooling from about $1,500, too much for a handful of units. Use a printed TPU pad over tact switches, or Game Boy replacement buttons and pads (a few euros a set).
- Shell: about $14 of nylon (MJF PA12) per shell at JLC3DP's price per gram, an estimate before minimums and shipping.

### How they fit together

They are not rivals. B is the fastest way to a working device in the hand. A is the safest software path. C is where either ends up if it becomes a product. The first three steps below are cheap and decide between A and B.

## Ideas to try

- **Print the empty shells first.** Both sizes as weighted dummies, in a child's hands, before any electronics. A few euros, and it settles the size argument.
- **A charging dock.** If the device lives on a bedside dock (magnetic contacts or a cradle), charging stops being a chore, and runtime matters less than any battery size can make it. The dock could show the clock.
- **Sleep, not off.** On route B a press could wake the device in a second. At 3% per hour asleep it still needs to switch itself off after some hours.
- **Radio off for saved audio.** Wi-Fi is one of the larger loads. Local audiobooks could play with Wi-Fi off.
- **A battery behind a screwed lid.** Safer for children, replaceable, and the EU is set to ask for user-removable batteries from February 2027 (to be checked).
- **A strap loop and a soft bumper ring** in the shell design from the start.
- **Publish the shell files** with the guides, like the rest of Helma.

## Next steps

In order. Steps 1 to 3 need no decision and cost under €100 together.

1. **Measure the real power draw.** Charge the GPi to full, play until it dies, read the power log (how: [battery results](../poc/battery-results.md#power-log)). 2800 mAh divided by the runtime gives the watts and replaces the calculated table above. Needs Robert and the device. Free.
2. **Print two dummy shells** (85 × 66 × 24 mm and 102 × 80 × 25 mm, rounded, weighted to about 120 g and 170 g). Model them in code (for example OpenSCAD or CadQuery) so the real shell grows from the same file. Decide the size by hand feel.
3. **Run two software spikes, in parallel:**
   - *Small screen on the current Pi:* a 2.0"–2.4" SPI screen (about €10–15) with flutter-pi. Check flutter-pi's issues on SPI screens first. If it fails, the small-screen options for routes A and C shrink to DPI or HDMI panels.
   - *Donor handheld:* buy one RK3566 or H700 device and boot Helma's stack on it: flutter-pi on Panfrost, Soloist with PipeWire, the service, battery level from `/sys/class/power_supply`, suspend. Pick the RG353VS if it can be had in the EU, else the RG35XX H as a test bed.
4. **Finish the parts research for route A** (stopped on 2026-12-15). Wanted, with exact sizes, EU prices and stock:
   - single-cell LiPo packs of 3000–6000 mAh that fit a 60 × 80 mm and a 75 × 95 mm footprint at 10 mm or less;
   - power boards with USB-C, 5 V boost, I2C gauge, power cut after shutdown and wake by button (PiSugar 3 and 3 Plus, and alternatives);
   - 2.0"–2.8" screens for the Pi (SPI, DPI, HDMI) with module thickness;
   - thin 28–40 mm speakers and I2S amps;
   - edge-operated thumbwheel encoders, low tact switches;
   - ready add-on boards for a quick prototype (Waveshare GamePi20, PiSugar WhisPlay HAT, Pimoroni Pirate Audio);
   - Zero 2 W and Pi 3 A+ stock.
   
   Result: a layer-by-layer thickness sum for both sizes, answering whether 5000 mAh fits the 1.25× body.
5. **Choose the route** from steps 1 to 4, using: does Spotify run, does the UI run, hours per charge, thickness, price per unit, can the parts be bought next year.
6. **Build prototype 1** on the chosen route in a printed shell, with the controls above. Software to add: battery level in the status bar, low-battery warning, auto power-off, buttons and wheel from the new inputs.
7. **Only if others should get one:** a carrier board (route C), a parts list and guide like today's, and the rules below.

### Decisions for Robert

1. Is about 10 h per charge the right target?
2. Is a game-style donor device acceptable as a test bed, and perhaps as the inside of the final device?
3. A budget for steps 2 and 3 (about €100–150)?
4. Only for the own family, or to give or sell to others? That decides step 7.
5. How much soldering and board design is welcome?

## If units go to other families

Pointers from a first reading, not legal advice, and not checked against the legal texts. As far as found: publishing build instructions and building for yourself is not placing a product on the market, while handing over finished units, paid or free, makes you the manufacturer.

- Radio Equipment Directive 2014/53/EU: applies to anything with Wi-Fi or Bluetooth; CE marking covers safety, EMC and radio. A certified Pi inside does not cover the finished device by itself ([Commission](https://single-market-economy.ec.europa.eu/sectors/electrical-and-electronic-engineering-industries-eei/radio-equipment-directive-red_en)).
- Toy Safety Directive 2009/48/EC if it is meant for play by children under 14 ([Commission](https://single-market-economy.ec.europa.eu/sectors/toys/toy-safety_en)).
- Battery Regulation (EU) 2023/1542: covers built-in batteries; user-removable from 18 February 2027 according to a search snippet ([Commission](https://environment.ec.europa.eu/topics/waste-and-recycling/batteries_en)).
- Lithium cells: buy cells with a protection circuit and a UN 38.3 test summary.

## How sure this is

- Sizes and runtimes of the two Helma bodies are estimates from typical part sizes. No real parts were laid out.
- The GPi Case 2W's size (about 135 × 81 × 32 mm) is from memory.
- The AP30's layout was taken from its description; the shop blocked loading the photos.
- The donor-handheld and own-board findings come from one research pass on 2026-12-15. Linked pages were opened unless marked as snippets. Nothing was tested on hardware.
- Earlier research (2026-12-08) ruled out ESP32 and other microcontrollers (no Spotify), Android phones (no Soloist build) and the non-Pi boards then on sale (out of stock or weak display support).
