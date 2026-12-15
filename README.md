# Helma

A music and audiobook player a small child runs alone, built from a Retroflag GPi Case 2W and a Raspberry Pi Zero 2 W. Big covers, real buttons, no ads, no account.

![Helma in its three looks: Pocket, Cassette and Picture book](docs/images/helma.png)

[The website](https://robert-northmind.github.io/helma/) shows it in motion.

## What it does

**For kids**

- Two shelves of covers, Stories and Music. A opens, B goes back, nothing plays until a cover is chosen.
- Every story continues where it stopped, also after switching off.
- Eight spoken learning games for numbers, the clock and letters, in English, German and Swedish.
- Three looks to choose from: Pocket, Picture book and Cassette.

**For parents**, behind a PIN

- A timer that ends with a sound or a lock.
- Volume limits for the speaker, headphones and Bluetooth.
- Adding audio files from a phone or computer in the browser, by scanning a QR code on the device.
- Bluetooth headphones and speakers, Wi-Fi set up from a phone.
- Optional: albums, playlists and audiobooks from Spotify (needs Premium and your own API key).
- Signed updates installed from the device, which switch back by themselves if a new version doesn't start.

It works without Wi-Fi, and sends nothing anywhere unless you set that up.

## Build one

1. [Buy the parts](docs/guide/parts.md): the case, a Pi Zero 2 W without a header, a microSD card and a USB charger.
2. [Put it together](docs/guide/assembly.md): about 15 minutes, no soldering.
3. [Install Helma](docs/guide/install.md): write the card image with Raspberry Pi Imager, put the card in and switch on.
4. [First steps](docs/guide/first-steps.md): the buttons, Parent mode, and filling the shelves.

## For developers

Helma is a Flutter interface run with flutter-pi and a Python device service (MPD, evdev, NetworkManager, BlueZ, the updater), on Raspberry Pi OS Lite 64-bit with a read-only root.

| Where | What |
|---|---|
| [`app/`](app/README.md) | The interface. Runs on a Mac with a fake backend, so most work needs no device |
| [`service/`](service/README.md) | The device service: player, library, upload page, Wi-Fi, Bluetooth, timer, Spotify, telemetry |
| [`system/`](system/), [`scripts/`](scripts/), [`config/`](config/) | What the device setup installs, and the scripts to set up, build, deploy and release |
| [`docs/releases.md`](docs/releases.md) | How releases are built and signed, and how the device checks them |
| [`docs/hardware/plan.md`](docs/hardware/plan.md) | The plan for Helma's own hardware, now that the case is no longer made: target, routes and next steps |
| [`docs/poc/`](docs/poc/) | Working notes from building it: what was measured on the hardware and why things are the way they are |
| [`site/`](site/), [`video/`](video/README.md) | The website, and the film with its soundtrack, both made in code |

Telemetry (OpenTelemetry and Grafana Faro) is off until `/var/lib/gpi/otel.env` exists on a device: see [`config/otel.env.example`](config/otel.env.example).

## License

The code is under the [MIT License](LICENSE). Some assets keep their own licences:

- fonts in `app/assets/fonts/` and `site/fonts/`: SIL Open Font License (the `OFL-*.txt` files next to them);
- the Learn pictures and flags: [OpenMoji](https://openmoji.org), CC BY-SA 4.0 ([app/assets/learn/README.md](app/assets/learn/README.md));
- the Pocket look's icons: Pixel Icon Library, CC BY 4.0 ([app/assets/icons/CREDITS.md](app/assets/icons/CREDITS.md)).

Helma is a hobby project, not affiliated with or endorsed by Retroflag, Raspberry Pi Ltd or Spotify; their names and trademarks belong to them.
