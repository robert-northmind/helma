# Spotify

Stage 7. **In progress: Spotify plays on Helma through Spotify's own headless client, Soloist.** Installed on the device since 2026-11-26: casting from an iPhone, saving from Helma and starting saved albums and playlists work there. The open-source receivers don't play any more (see [What was tried first](#what-was-tried-first)).

## Goal

A list of saved albums, playlists and audiobooks on Helma that a kid scrolls and starts, streamed over Wi-Fi. No phone needed to play, only to add items.

## Spotify Soloist

[Soloist](https://developer.spotify.com/documentation/soloist) is Spotify's official headless Spotify Connect client, released 2026-08-13.

| | |
|---|---|
| Build | Linux aarch64, "primarily tested on Raspberry Pi 3 Model A+ running the Debian Trixie-based Raspberry Pi OS": the same 512 MB class and OS as Helma |
| Login | Pair once from the Spotify app on a phone on the same network; the session is restored at start from its data directory |
| Needs | A Soloist API key from the Spotify developer dashboard, made by a Premium account. The key is personal: never in the repo |
| Start playback without a phone | Yes: the local WebSocket API's `play` takes a `uri` (track, album, playlist or episode) |
| Other commands | pause, seek, next, previous, volume, shuffle, repeat, queue |
| Events | Context URI, track title and creators, duration, position, cover URLs in four sizes |
| Content | Music, podcasts and audiobooks |
| Audio output | PulseAudio or PipeWire only |

## Results on the device

Measured on 2026-11-25 with Soloist 1.4.0.15, run by hand from the data partition with a PulseAudio unpacked next to it. The installed units behave the same.

| Check | Result |
|---|---|
| Runs on the Pi Zero 2 W | Yes; needs only glibc, plus libpulse and libavcodec, which the image has |
| Login from an iPhone | Yes: Helma shows up in the Spotify app's speaker list |
| Start an album by URI with no phone | Yes, playing within about a second |
| After a Soloist restart | Session restored by itself; plays again with no phone |
| End of an album | Goes back to its first track, paused. No autoplay of other music |
| Sound through the case's speaker | Yes, at volume 70 (the local player's cap) |
| Memory | Soloist about 54 MB (three processes), PulseAudio about 9 MB; about 185 MB still available while it played |
| Sharing the sound card with MPD | PulseAudio opens the card only while Spotify plays and closes it 2 s after; MPD keeps opening it itself |
| Audiobooks | `play` takes the link (a "show" URI) and starts where the account stopped listening, not at the first chapter. The queue lists the chapters as placeholders until Soloist has looked them up (within about 2 s), and names only those next to the current one |
| Switching items while paused | Soloist first shows the new context with an empty item (`uri` is `""`), and its track about 0.3 s later. A seek before that is refused ("seek_to_restricted") |
| Continue at a saved track and time | No command for it. Start muted, skip track by track, seek, unmute: about 1 s for track 4 of an album. When Soloist still has the album loaded, a plain resume |
| Without Wi-Fi (off for 70 s) | The track that plays goes on to its end. Soloist reports nothing and accepts `play`, which then does nothing |
| Reading an album's tracks | Only by playing it: the queue lists the tracks (at most about 80, by Spotify's description) |

Soloist's volume follows PulseAudio's scale, which is steep: 40 is −24 dB and 6 is about −73 dB, which can't be heard.

## How it is built

- **Sound:** `gpi-pulse.service` runs one PulseAudio for Soloist alone ([system/pulse/gpi.pa](../../system/pulse/gpi.pa)). MPD is unchanged.
- **Soloist:** `gpi-soloist.service`. The device downloads the build itself to the data partition ([system/soloist/fetch](../../system/soloist/fetch)), replaces it every 30 days (a build stops working after 90), and starts it only once an API key is stored. Soloist restores its Spotify session only once, at start, and stays logged out if the internet wasn't there yet (it logs a misleading "login failed: make sure the API key is valid"): the unit waits for Wi-Fi at boot (at most 60 s), and the service restarts Soloist when it stays logged out with the internet there (`gpi.spotify.soloist.restarts`), less often each time. Its WebSocket API listens on loopback.
- **Service:** [soloist.py](../../service/gpi_service/soloist.py) talks to it, [spotify.py](../../service/gpi_service/spotify.py) plays Spotify items with the same rules as local ones (never autoplay, resume points, volume cap), and [players.py](../../service/gpi_service/players.py) makes sure only one of MPD and Soloist plays.
- **Items:** a saved album, playlist or audiobook is a library folder whose `item.json` names the Spotify URI and lists the tracks ([library.py](../../service/gpi_service/library.py)). It sits on the shelves and in series like a local item, with a Spotify mark on its cover.
- **Without Wi-Fi:** Spotify covers turn grey under a "no Wi-Fi" badge, and starting one shows "Spotify needs Wi-Fi" without trying. If Spotify doesn't load an item within 10 s Helma says "Spotify can't play right now".
- **Adding** ([spotify_shelf.py](../../service/gpi_service/spotify_shelf.py)): cast from the Spotify app to Helma and save what plays (from Helma's now-playing screen or the Manage library page), or paste a Spotify link on the Manage library page.
- **Setup by a parent**, on the Manage library page: paste the API key, then pick Helma in the Spotify app once ([soloist_setup.py](../../service/gpi_service/soloist_setup.py)).

### Still open

- **Playing without sound:** now and then Soloist says it plays, mostly with the position moving on, but sends PulseAudio nothing: its stream is empty, paused or gone (while it really plays, about 1.8 s of sound wait in it). First seen on 2026-12-23, when an audiobook was started while an album played. The cause isn't known. Pausing doesn't help; restarting Soloist does. After 15 s without sound (40 s while it says it is loading) the service restarts Soloist and plays on from where there last was sound; something a phone started that isn't a saved item only stops. It logs "spotify: no sound for ..." with the last commands, and counts `gpi.spotify.silences` and `gpi.spotify.recoveries` ([spotify_stall.py](../../service/gpi_service/spotify_stall.py)).
- **One track without sound, restarting didn't help:** reported 2026-12-24, around 13:11 German time (CET), not looked into yet. A Conni album ("Conni … Pferd …", exact title to be checked), track 50: the position moved and Helma said it was playing, but no sound came. A restart didn't help (whether of Helma or only of the playback wasn't noted). Going back to track 49 did play sound. So it may be tied to this track, unlike the case above. To check:
  - The journal around 13:11, soon, as it is capped at 50 MB: `journalctl -u gpi-service -u gpi-soloist -u gpi-pulse --since "2026-12-24 12:55" --until "2026-12-24 13:30"` (times in the device's time zone). Is there a "spotify: no sound for ...", "restarting Soloist" and "after ... s: ..."? None would mean that the check saw sound waiting in the stream, or that the release with it (0.3.3) wasn't installed.
  - Whether track 50 is silent again, both when started directly and when reached from track 49, and whether it plays in the Spotify app on a phone.
  - While it is silent: `pactl list sink-inputs` on Soloist's PulseAudio. Is the stream empty, muted or at a low volume? The check only looks for an empty, paused or missing stream.
- **Freezes:** now and then Spotify says it plays while the position stands still, with albums and audiobooks, mostly after a skip or when a phone moves the playback to Helma. The cause isn't known; PulseAudio often logs "Failed to push data into queue" then. The service logs each freeze ("spotify: frozen at ...", with the last command, Wi-Fi and PulseAudio's state) and counts it in `gpi.spotify.stalls` ([spotify_stall.py](../../service/gpi_service/spotify_stall.py)).
- **An audiobook's last entry** can be a short clip with the book's own title, which the Spotify app doesn't list as a chapter. Helma lists it, as Spotify plays it.
- **Bluetooth headphones:** Spotify follows the sound to a connected Bluetooth device: the service makes the device's sink PulseAudio's default and moves Spotify's stream there (`service/gpi_service/audio.py`).
- **More than about 80 tracks:** later tracks play, but Helma doesn't know their names or number.
- **Seeking:** Spotify refused the seek when continuing 10 s into a one-minute intro track ("seek_to_restricted"); it started from the track's beginning instead. Spotify also refuses while a track is still loading, which the service waits for; whether that was the cause here is unconfirmed.
- **Pairing:** how long a stored session lasts is not documented.

### Limits that don't depend on the device

- **One stream per account:** playing on the paired account elsewhere stops Helma. A Family plan member account for Helma avoids that.
- **Spotify's [Developer Policy](https://developer.spotify.com/policy):** "Do not build products and services which are targeted to children", and playback has to show cover art and metadata. Soloist binaries must not be redistributed: the device downloads its own.

## What was tried first

The idea, like the NODI kids' player but without a parent app: a parent casts from Spotify on a phone to Helma, presses Y to save the album or playlist as a cover, and kids start saved covers themselves.

The receiver was [go-librespot](https://github.com/devgianlu/go-librespot) v0.10.7, an open-source Spotify Connect receiver, run on the device as a test (2026-11-23):

| Check | Result |
|---|---|
| Helma shows up as a speaker in Spotify on an iPhone | Yes (zeroconf) |
| Login from the phone, no typing on the device | Yes |
| Reports what playback was started from (album URI and name) | Yes: everything saving needs |
| Memory | About 25 MB while trying to play |
| **Sound** | **No: Spotify refuses the audio key for every track ("aes key code 1")** |

The refusal is on Spotify's side and affects every librespot-based receiver: since 2026 Spotify no longer gives unofficial receivers the audio key. According to a Spotify reply quoted in [go-librespot#279](https://github.com/devgianlu/go-librespot/issues/279), only accounts that played on an older certified device (eSDK v1) in the last year still work, and new accounts can't be enabled. The issue was closed as not planned on 2026-11-18; the maintainers point to Soloist. The only workaround, reimplementing Spotify's newer DRM, is legally grey (earlier versions got DMCA takedowns).

The prototype code for the cast-and-save design (service, UI, device setup) was not kept.

## Other routes that don't fit

- **Spotify for Linux:** x86_64 only.
- **Web player in Chromium (Widevine):** about 300–400 MB of RAM next to about 190 MB free.
- **Android app:** Android needs at least 1 GB of RAM; Android builds for the Pi target the Pi 4 and 5.
- **Hardware SDK:** certified partners only.

## Apple Music

No route fits. Apple has no Linux client and no headless receiver that a device can start playback on.

- **AirPlay receiver (shairport-sync):** plays, but only what a phone starts, so a kid can't pick.
- **MusicKit JS in Chromium:** the same memory problem as Spotify's web player.
- **[vibez](https://github.com/simonepelosi/vibez):** plays without a browser by loading Google's Widevine library itself (about 15 MB by its author's numbers). It is a terminal app without an API, publishes no arm64 build, needs an Apple Developer token, and uses the Widevine library outside a browser.
