# Assembly

About 15 minutes at a table. No soldering, and the only tool is the small screwdriver from the case's box. Nothing needs force: if a part doesn't go in, it is the wrong way round.

The Pi goes into the grey **cartridge** at the back of the case, not into the case itself. The letters **[A]** to **[D]** are the ones the case's paper manual uses for its parts.

Skip the software steps in that manual (the "safe shutdown script" and the "GPi Case patch"). They are written for RetroPie; Helma's installation does both.

## What you have

![The parts: the cartridge's two shells, board A, rubber cover B, flat cable C, four screws D, a screwdriver, and the Pi](../images/assembly/parts.svg)

| | Part | Where it is when new |
|---|---|---|
| | The cartridge, two grey half shells | In the back of the case |
| **[A]** | The case's circuit board, black, with a wide tab on one side | Inside the cartridge |
| **[B]** | A small rubber cover marked "Micro SD" | Inside the cartridge, sometimes already in its side wall |
| **[C]** | A short flat cable with a small plug at one end | In the box |
| **[D]** | Four small screws | In the box |
| | Screwdriver | In the box |
| | Raspberry Pi Zero 2 W | You bring it |

## Before you start

![A Pi with 40 empty holes fits; one with soldered pins does not](../images/assembly/check-pi.svg)

- Check the Pi: 40 **empty holes** along one long edge. Soldered pins mean it's a Zero 2 WH, and that doesn't fit.
- **No microSD card in the Pi** while you put it together. It goes in at the end.
- Work on a table, over a plate or a tray: the screws are tiny.

## Steps

### 1. Switch off and pull the cartridge out

![Step 1](../images/assembly/step-1-cartridge-out.svg)

Slide the power switch on the top edge of the case to **OFF**. Turn the case over. The cartridge is the block with the "GPi CASE" label at the top of the back. Slide it out through the top edge of the case, the way a game cartridge comes out. It can sit tight the first time.

### 2. Open the cartridge

![Step 2](../images/assembly/step-2-open.svg)

The two half shells are only pressed together when new. Lay the cartridge label down: the half now on top, with a screw hole in each corner, is **shell 2**, the cover. Lift it off. What stays on the table is **shell 1**, a tray with four posts.

Lift the black board **[A]** out and put it aside. Do the same with the rubber cover **[B]**; if it already sits in the opening in the tray's side wall, leave it there.

### 3. Plug the flat cable into the Pi

![Step 3](../images/assembly/step-3-cable.svg)

Hold the Pi with the chips up and the 40 holes toward you. On the far edge are two small ports that look the same. Push the plug of the cable **[C]** into the one **nearer the middle** of the board, printed "USB". It goes in from the edge, level with the board, not down onto it. The one at the corner, printed "PWR IN", stays empty.

The plug has a wide and a narrow side and goes in one way round only: if it resists, turn it over. It sits flush when it is in. Don't twist the cable afterwards.

### 4. Lay the Pi into shell 1

![Step 4](../images/assembly/step-4-pi-in-shell.svg)

Chips up, the 40 holes toward the narrow end of the shell. The four holes in the Pi's corners drop onto the four posts, and the Pi's card slot ends up at the opening in the shell's side wall. Let the cable lie loose on top.

### 5. Lay the board [A] on top

![Step 5](../images/assembly/step-5-board.svg)

Hold the cable up out of the way. Lay **[A]** onto the same four posts, with the small white socket facing up and its wide tab in the narrow end of the shell. On the underside of [A] are two rows of gold spring pins, and the gold dots you see on top are their backs. The pins now rest on the Pi's 40 holes. That is the whole connection, nothing is pressed in.

Fold the cable down over the edge of [A], so it lies on top of the board and reaches the white socket.

### 6. Lock the cable into the socket

![Step 6](../images/assembly/step-6-latch.svg)

The socket on [A] is white with a dark bar on the side the cable comes from. The picture shows it close up, turned so the cable comes from the left. With a fingernail, pull the bar about a millimetre toward the cable: it stays attached. Slide the end of the cable into the socket as far as it goes, then push the bar back in. Tug the cable lightly. It must hold.

### 7. Close the cartridge

![Step 7](../images/assembly/step-7-close.svg)

1. If the rubber cover **[B]** isn't in the side wall yet: press it into the opening the card slot sits behind, lettering outward. Its thin tail ends in a small knob that hooks into the wall just beside the opening, on the side away from the narrow end, so the cover can swing aside later without getting lost. The tail must not lie across the rim where shell 2 comes down.
2. Lay shell 2 on top. It must close flat all round. If it doesn't, the cable or [A] is not seated: open it and look, don't press.
3. Only now put in the four screws **[D]**. Snug is enough.

### 8. Set the switch and slide the cartridge back

![Step 8](../images/assembly/step-8-into-case.svg)

With the cartridge out, you see a small slide switch marked **SAFE SHUTDOWN** in the empty bay on the back of the case. It is off when new. Slide it to **ON**. With it on, the power switch asks Helma to save its place and shut down before the power goes, which takes a few seconds.

Then slide the cartridge into the case: narrow end first, label facing you, until it sits flush.

> Installing [from source](install-from-source.md) rather than from the card image? Leave the switch **off** for now. That guide says when to switch it on.

## Check

- The cartridge closed flat, and no cable shows at its edges.
- All four screws are in.
- The cartridge sits flush in the case.
- The power switch is off.

## Where the card goes

![The card goes into the side of the cartridge](../images/assembly/card.svg)

The card isn't written yet: the [installation](install.md) does that. When it is, it goes into the opening under the rubber cover **[B]** in the side of the cartridge: the left side seen from the back of the case. That side stays reachable when the cartridge sits in the case, so the card goes in and out without taking anything apart. Switch the case off first. The card's gold contacts face the back of the case, the side with the "GPi CASE" label.

## Charging

Plug the round end of the charging cable from the box into the round socket on the left side of the case, seen from the front (the side opposite the card), and the other end into any 5 V USB charger, such as a phone charger. The light on the case is red while it charges. Helma can be used while it charges. A new case's battery can be empty, so charge it before the first start.

## If something is wrong later

| What you see | Look at |
|---|---|
| The screen stays dark, the light is on | Board [A] isn't lying flat on the posts, so its pins miss the Pi (step 5). Or the card isn't written yet |
| Picture, but no button does anything and no sound | The cable [C]: is it in the "USB" port, and locked in the socket (step 6)? |
| The case switches itself off shortly after starting | The battery is flat: connect the charger. Or SAFE SHUTDOWN is on, but the card isn't a Helma card yet |
| The power stays on after switching off | SAFE SHUTDOWN is off (step 8) |

Next: [install Helma](install.md).
