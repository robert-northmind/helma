# Status

Stage 1 parts 1–7 done (display, audio, buttons, safe shutdown). Next: Part 8, flutter-pi ([guide](stage1-guide.md), [results](stage1-results.md)).

Open from stage 1: switch-off while charging not tested; flag (turbo) button behaviour unconfirmed; the Pi can't turn the backlight off.

## Stage 1 checklist

- [x] Pi has 40 empty GPIO holes (listing says headerless; check the board)
- [x] Flash Raspberry Pi OS Lite 64-bit with Raspberry Pi Imager (2.4 GHz Wi-Fi + SSH set in Imager)
- [x] Boot the Pi outside the case and SSH in
- [x] Assemble case, first boot in the case, SSH in
- [x] Display works at correct 640×480 orientation (KMS)
- [x] Audio works through speaker and headphones
- [x] Known whether the Pi can turn the screen/backlight dark, and how to wake it
- [x] All buttons and volume wheel show up via evdev
- [x] Power switch triggers safe shutdown and power-on boots
- [ ] flutter-pi renders a test screen
- [ ] Record OS, kernel, flutter-pi and Flutter engine versions in `docs/poc/stage1-results.md`
