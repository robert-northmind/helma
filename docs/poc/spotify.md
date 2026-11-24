# Spotify

Stage 7. **Parked: Spotify doesn't play on the GPi.** Local music is the way to add content ([managing the library](../../service/README.md#managing-the-library)).

## What was tried

The idea, like the NODI kids' player but without a parent app: a parent casts from Spotify on a phone to the GPi, presses Y to save the album or playlist as a cover, and kids start saved covers themselves.

The receiver was [go-librespot](https://github.com/devgianlu/go-librespot) v0.10.7, an open-source Spotify Connect receiver, run on the device as a test (2026-11-23):

| Check | Result |
|---|---|
| GPi shows up as a speaker in Spotify on an iPhone | Yes (zeroconf) |
| Login from the phone, no typing on the device | Yes |
| Reports what playback was started from (album URI and name) | Yes: everything saving needs |
| Memory | About 25 MB while trying to play |
| **Sound** | **No: Spotify refuses the audio key for every track ("aes key code 1")** |

The refusal is on Spotify's side and affects every librespot-based receiver: since 2026 Spotify no longer gives unofficial receivers the audio key. According to a Spotify reply quoted in [go-librespot#279](https://github.com/devgianlu/go-librespot/issues/279), only accounts that played on an older certified device (eSDK v1) in the last year still work, and new accounts can't be enabled. The only workaround, reimplementing Spotify's newer DRM, is legally grey (earlier versions got DMCA takedowns).

## Other official routes

None fits the Pi Zero 2 W:

- **Spotify for Linux:** x86_64 only.
- **Web player in Chromium (Widevine):** about 300–400 MB of RAM next to about 190 MB free; the Web Playback SDK needs a developer app, and Spotify's Developer Policy says "Do not build products and services which are targeted to children".
- **Android app:** Android needs at least 1 GB of RAM; Android builds for the Pi target the Pi 4 and 5.
- **Hardware SDK:** certified partners only.

## Code

The prototype code for the cast-and-save design (service, UI, device setup) was not kept. Worth building again if go-librespot can play again with a normal account.
