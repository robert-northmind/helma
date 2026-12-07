# Assembly

About 15 minutes at a table. The case's paper manual shows every step as a drawing; the numbers in brackets below are the manual's steps. Don't force anything.

Skip the software steps in the manual (the "safe shutdown script" and the "GPi Case patch"). They are written for RetroPie; Helma's installation does both.

## Before you start

- Check the Pi: 40 **empty holes** along the long edge. Soldered pins mean it's a Zero 2 WH and won't fit.
- Set the case's power switch to **OFF**.

## Steps

1. Slide the cartridge off the top of the case (manual step 1). The Pi lives inside this cartridge.
2. Open the cartridge's two shells. Take out the small circuit board **[A]** and the microSD extension **[B]** (manual step 2).
3. Fit the small black adapter **[C]** onto the Pi's camera connector, next to the micro-USB ports: lift the connector's latch, slide the adapter in, press the latch down (manual step 3).
4. Lay the Pi into the first shell. Its holes sit on the four corner posts, and the side with the 40 holes faces the spring pins (manual step 4).
5. Put the circuit board **[A]** on top and plug its flat cable into the adapter **[C]** (manual steps 5 and 6). The cable must sit fully in, with the latch closed.
6. Push the microSD extension **[B]** into the Pi's card slot and seat its other end in the slot at the side of the shell (manual step 7). From now on the card goes into this side slot.
7. Close the second shell over it (manual step 8) and fit the four screws. Snug is enough (manual step 9).
8. Slide the cartridge back into the case (manual step 10).

Check: the shells close flat with no cable pinched, and the microSD extension shows in the side slot.

## The safe shutdown switch

The case has a small slide switch marked **SAFE SHUTDOWN**, off when new. Leave it **off** until Helma is installed, then switch it **on** (the [installation](install.md) says when). With it on, the power switch asks Helma to save its place and shut down before the power goes, which takes a few seconds.

If you switch it on too early, the case turns itself off shortly after starting, because nothing on the card holds the power yet.

## Charging

Plug the USB-to-DC cable into the case and a 5 V USB charger. The LED is red while charging and green on battery. Helma can be used while it charges.

Next: [install Helma](install.md).
