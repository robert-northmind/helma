# Parts

Everything Helma needs. No soldering, and no tools beyond the screwdriver that comes with the case.

| Part | What to look for |
|---|---|
| **Retroflag GPi Case 2W** | The "2W" model, for the Raspberry Pi Zero family. It brings the 3″ 640×480 screen, the buttons, the speaker, the headphone jack, a volume wheel, a 2800 mAh battery and a USB-to-DC charging cable. The older "GPi Case" (without 2W) and the "GPi Case 2" (for the Compute Module 4) are different products. |
| **Raspberry Pi Zero 2 W, without a header** | The board must have 40 empty holes along its edge. The case touches them with spring pins, so a "Zero 2 WH" (with soldered pins) doesn't fit. An older Pi Zero or Zero W fits the case but is far too slow for Helma. |
| **microSD card, 16 GB or more** | 8 GB go to the system; the rest holds your stories and music. A high-endurance card (sold for dashcams) lasts longer. Helma is developed on a 64 GB one. |
| **5 V USB-A charger** | For the case's USB-to-DC cable. A phone charger works. |

For the installation you also need:

- a computer with a microSD reader (or the SD adapter that comes with most cards),
- Wi-Fi on **2.4 GHz**: the Pi Zero 2 W has no 5 GHz. A router that uses one name for both bands normally works.

## Good to know before buying

- **The battery level is invisible to software.** The case tells the Pi nothing about its battery, so Helma can't show a percentage. The case's LED is green on battery and red while charging.
- **Headphones:** the case has a 3.5 mm jack and Helma pairs Bluetooth headphones and speakers. Each has its own volume limit in Parent mode.
- **Spotify is optional** and needs a Spotify Premium account plus a personal "Soloist API key" from Spotify's developer dashboard. Without it Helma plays the audio files you put on it.

Next: [put it together](assembly.md).
