# Parts

Everything Helma needs. No soldering, and no tools beyond the screwdriver that comes with the case.

| Part | What to look for |
|---|---|
| **Retroflag GPi Case 2W** | The "2W" model, for the Raspberry Pi Zero family. It brings the 3″ 640×480 screen, the buttons, the speaker, the headphone jack, a volume wheel, a 2800 mAh battery and a charging cable. The older "GPi Case" (without 2W) and the "GPi Case 2" (for the Compute Module 4) are different products. |
| **Raspberry Pi Zero 2 W, without a header** | The board must have 40 empty holes along its edge. The case touches them with spring pins, so a "Zero 2 WH" (with soldered pins) doesn't fit. An older Pi Zero or Zero W fits the case but is far too slow for Helma. |
| **microSD card, 16 GB or more** | 8 GB go to the system; the rest holds your stories and music. A high-endurance card (sold for dashcams) lasts longer. Helma is developed on a 64 GB one. |
| **5 V USB-A charger** | For the case's charging cable. A phone charger works. |

For the installation you also need:

- a computer with a microSD reader (or the SD adapter that comes with most cards),
- Wi-Fi on **2.4 GHz**: the Pi Zero 2 W has no 5 GHz. A router that uses one name for both bands normally works.

## What is in the case's box

The case with the screen and the battery fitted and the cartridge in its slot, a small circuit board and a rubber card cover (both inside the cartridge), a short flat cable, four screws, a screwdriver, a charging cable (USB-A to a round plug) and a paper manual.

Not in the box: the Pi, the microSD card and a charger.

## Where to buy

Both main parts are hard to find at the time of writing (December 2026), so look before you plan a weekend around it.

**GPi Case 2W.** Retroflag seems to have stopped making it: most shops list it as unavailable. Places that still had some, or where used ones turn up:

- [Retroflag's page for the case](https://retroflag.com/gpi_case_2w.html)
- [Geizhals](https://geizhals.eu/?fs=retroflag+gpi+case+2w) (price comparison, Europe)
- [The Pi Hut](https://thepihut.com/search?q=gpi+case+2w) (UK)
- eBay and local second-hand sites, about 50 to 80 € used. Ask whether the cartridge's board, flat cable and screws are included: the case is no use without them.

**Raspberry Pi Zero 2 W.** About 17 to 20 € new, and often out of stock. Any of [Raspberry Pi's official resellers](https://www.raspberrypi.com/products/raspberry-pi-zero-2-w/) will do; [rpilocator](https://rpilocator.com/?cat=PIZERO2) shows which shops have it now. Shops that carry it:

- Germany: [Berrybase](https://www.berrybase.de/raspberry-pi-zero-2-w), [Reichelt](https://www.reichelt.de/), [Welectron](https://www.welectron.com/)
- Sweden: [Electrokit](https://www.electrokit.com/)
- UK: [The Pi Hut](https://thepihut.com/products/raspberry-pi-zero-2), [Pimoroni](https://shop.pimoroni.com/products/raspberry-pi-zero-2-w)
- US: [Adafruit](https://www.adafruit.com/product/5291), [PiShop](https://www.pishop.us/), [SparkFun](https://www.sparkfun.com/)

Pick the plain "Zero 2 W", not the "WH" and not a kit with a soldered header.

## Good to know before buying

- **The battery level is invisible to software.** The case tells the Pi nothing about its battery, so Helma can't show a percentage. The light on the case is red while it charges.
- **Headphones:** the case has a 3.5 mm jack and Helma pairs Bluetooth headphones and speakers. Each has its own volume limit in Parent mode.
- **Spotify is optional** and needs a Spotify Premium account plus a personal "Soloist API key" from Spotify's developer dashboard. Without it Helma plays the audio files you put on it.

Next: [put it together](assembly.md).
