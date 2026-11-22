# Status

All parts in hand. Next: stage 1, the hardware spike ([guide](stage1-guide.md)).

## Stage 1 checklist

- [ ] Pi has 40 empty GPIO holes (listing says headerless; check the board)
- [ ] Flash Raspberry Pi OS Lite 64-bit with Raspberry Pi Imager (2.4 GHz Wi-Fi + SSH set in Imager)
- [ ] Boot the Pi outside the case and SSH in
- [ ] Assemble case, first boot in the case, SSH in
- [ ] Display works at correct 640×480 orientation (KMS)
- [ ] Audio works through speaker and headphones
- [ ] Known whether the Pi can turn the screen/backlight dark, and how to wake it
- [ ] All buttons and volume wheel show up via evdev
- [ ] Power switch triggers safe shutdown and power-on boots
- [ ] flutter-pi renders a test screen
- [ ] Record OS, kernel, flutter-pi and Flutter engine versions in `docs/poc/stage1-results.md`
