# Helma UI

Flutter UI for the player, run on the device with flutter-pi. Screens: splash → home (Stories, Music, Learn, Settings, two to a row) → a shelf (a cover flow) → a story's page, or an album's song list → now playing. A story's page shows where it would continue; only A there changes what plays. An album's song list opens on the song in the player (else where the album would continue); up/down (held: keeps going) picks one, A plays it from its start and opens its page, and the album plays on from there. Layout is fixed at the panel's 640×480 and scaled to the window. Nothing plays until a cover is chosen.

## Learn

Learn opens the learning games, for a child of about 5–6: numbers, the clock and letters. They speak German, Swedish or English, and they look the same in every look of the player: their own paper-and-ink style (`lib/features/learn/presentation/learn_look.dart`) over the whole screen, without the status bar. Opening Learn pauses playback.

Everything is spoken; a child doesn't need to read. Left/right (on the Learn screen also up/down) move, A picks, Y says the question again, B goes back. The Learn screen and every question start with nothing selected; the first press of an arrow goes to the first card, and says its name where cards have one.

The games start in the player's language (Settings → Language). The Learn screen shows the language's flag and name at the bottom; Y goes to the next one, and the games say hello in it; the player's own language stays, so a child can try some English on a German player. The choice holds until the app restarts or the player's language changes.

The games' names, here in German:

| Game | What the child does |
|---|---|
| Wie viele? | Counts up to ten things and picks the number. |
| Zahlenweg | A rolls a die that shows 1 or 2; right steps a marker along squares 1–10, each named as it lands. |
| Was kommt danach? | Picks the number that comes after. |
| Wo sind mehr? | Picks the larger of two groups of dots. |
| Welche Uhr? | Picks the clock that shows the time said: first with the hour hand alone, then whole hours, then half hours. |
| Uhr stellen | Turns the hands to the time said and presses A. |
| Buchstaben | Hears a sound and a word that starts with it, and picks the letter. A new letter is shown and named first. |
| Womit fängt es an? | Sees a letter, hears its sound and picks the picture whose word starts with it. Each picture is named as the cursor reaches it, and a round doesn't show the same picture twice. |

How the games teach, and why, is in `reports/Kids learning section evidence.md`:

- **A wrong choice is explained, not marked.** The game says what was picked, shows and says what is right and why (counts the things aloud, turns the clock, names the hands), takes the wrong card away and asks again.
- **Each game moves along a ladder of items** (`ladderOf` in `domain/games.dart`), a few at a time. An item is known once it was right twice running, or right the first time it was ever asked, so a child who already counts to five isn't walked through it. Known items come back after a day, then after three (`domain/progress.dart`). Only the first answer to a question counts.
- **A round is five or six questions; a visit ends itself after three rounds**: the games say goodbye and any button goes home. Nothing is timed, scored or locked, and stories and music never depend on the games.
- **Parents**: Parent mode → Learn shows, for each game, how many items are known and in practice in the language the games speak now, and things to try together away from the device.

Each language is written on its own, not translated (`scripts/learn_words.py`):

- **Letters**: its own letters in its own order, each with words that start with the letter's plain sound. German teaches 20 letters. Swedish teaches 23, with Å, Ä and Ö and without C, Q, W, X, Z and Y; K and G only where they are hard ("katt", not "kyckling"), and nothing that starts sj-, stj-, skj-, lj-, hj- or dj-. English (American) teaches 24, without Q and X, with short vowels only ("apple", "egg", "insect"), hard C and G only, and no digraphs or silent letters ("ship", "chair", "knee"); C and K make the same sound and are never offered side by side.
- **Clock**: a half hour is kept as the hour it leads to (`ShowClock(3, half: true)` is 2:30), which is how German ("halb drei") and Swedish ("halv tre") say it. English says "half past two" and explains that the small hand is halfway between the two and the three.
- **What the child knows** of letters is kept for each language (`letterItem` in `domain/games.dart`); numbers and the clock are learned once, whichever language asked.

What the child knows is kept by the device service (`/api/learn/progress`), as is the speaking (`/api/learn/say` with the games' language, through the case's speaker); on the Mac the fake backend keeps progress in its settings file and the clips play through `afplay`.

The games' spoken clips and pictures are files in the repository:

- `assets/learn/de/`, `sv/`, `en/`: each language's 600 to 660 clips, under the same names (a-z, 0-9 and _ only: the service plays nothing else, so a letter is small and å, ä, ö are written aa, ae, oe), kept in Git LFS (a clone needs `git lfs` to get them; without them the games are silent). They were recorded with OpenAI's text-to-speech (model `gpt-4o-mini-tts`, voice "marin", told to speak like a warm kindergarten teacher) by `OPENAI_API_KEY=… uv run scripts/make_learn_speech.py`, which records only the clips that are missing; `--lang sv` keeps to one language and `--all` records every clip again, for well under a dollar a language. A letter's sound is written the way it should be held ("Mmmmm") and said inside its sentence. The voice doesn't always say a sound as written (now and then the letter's name, another sound, the sound twice, or nothing), so `--listen` checks every clip with a letter's sound twice and records it again (up to `--tries`, default 8) until both pass: OpenAI's `whisper-1` writes it down (it hears a sound said twice, or an m for an n), and `gpt-audio-1.5` is asked what was said (it hears the letter's name or a vowel hung on, where whisper writes "L" for both). Whatever is still wrong after that is listed, to be picked by ear among a few takes. All three languages were recorded with it; German W is written "Vvvv", since "Wwwww" was said as "w, w, w". Where the spelling alone wasn't enough, a letter has a hint for the voice (`HINTS` in `scripts/learn_words.py`).
- `assets/learn/pictures/`: OpenMoji pictures (CC BY-SA 4.0), fetched by `python3 scripts/fetch_learn_pictures.py`. The languages share them: a picture has a name of its own (`moon.png`) and a word in each language that uses it.

The words, their letters and sounds are in `scripts/learn_words.py`; `python3 scripts/learn_words.py` writes `lib/features/learn/domain/words.dart` from it. `flutter test` checks for each language that every clip and picture the games ask for exists. `flutter test test/tools/learn_screens_test.dart` plays every game through in each language and writes `build/screens/learn/<language>/*.png`.

The games' typeface is Andika (SIL Open Font License, in `assets/fonts/`), drawn for children learning to read.

## Library

There are two shelves: Stories (audiobooks, radio plays; kind `audiobook`) and Music (songs, albums, mixes; kind `album`). An item can belong to a series: "Conni" or "Peppa Pig" for stories, an artist or a collection for music.

- The top of a shelf mixes its series, each as one cover, with the items that have no series. The most recently played comes first (a series counts as its latest episode, and whatever is loaded in the player is the most recent of all), then the never played by title.
- A series shows as a pile of covers with its name and "4 stories" or "4 albums" (music). A opens it: its episodes in title order, numbers counted as numbers ("Folge 2" before "Folge 10"). It opens on the episode played last, else the first.
- The top of a shelf remembers its selected cover while the app runs. A series remembers it until B leaves the series.
- A series' cover is its own if the parent set one, else its first episode's.
- An empty shelf says "No stories yet" or "No music yet" and points to Settings → Parent mode → Manage library.

- An item streamed from Spotify (`source` `spotify` in `/api/library`) sits on its shelf and in its series like any other and plays the same way. Its cover carries Spotify's mark in the bottom right corner, drawn in code (`lib/core/widgets/spotify_mark.dart`): on the shelves, in a series, on its page and in now playing. A series' pile has none. Each look draws the mark its way (`HelmaStyle.sourceMark`): Pocket in blocks, Picture book as a sticker on paper, Cassette on the case. Cassette's now playing shows a tape instead of a cover, so a Spotify item gets its cover there small, next to "Now playing". Between pressing play and the first sound (Spotify loads the item, a second or more) now playing says "Loading" and shows three dots lighting in turn where its play/pause is (`lib/core/theme/art/loading_dots.dart`). Without Wi-Fi its cover is grey and dimmed under a "no Wi-Fi" badge, and when it is started and doesn't start, a notice over the screen says why for a few seconds (`lib/core/widgets/play_notice.dart`): "Spotify needs Wi-Fi", or "Spotify can't play right now".

The ordering and grouping live in `lib/features/library/domain/shelf.dart`. `ServiceBackend` reads `/api/library` and `/api/series` together: at start, when the service reports a change, and when the loaded item changes.

## Spotify from a phone

When a parent picks Helma as the speaker in the Spotify app and starts something that isn't on a shelf, the player has no item but plays. Now playing opens by itself, once per album or playlist; X opens it again. It shows what Spotify says of it (`GET /api/spotify`, read again on the service's `spotify` message): its cover from Spotify's servers (the placeholder if it doesn't load), the album's or playlist's name, the track and its artist, and the progress. A plays and pauses. Left/right are sent as for an item; the service decides what they do.

An album, playlist or audiobook can be saved: Y opens two lists in turn (`lib/features/save_spotify/`), outside Parent mode.

1. **Where does it go?** Stories or Music, opening on the one the service suggests.
2. **In a series?** No series, each series on that shelf, and "New series: <artist>" when the track's artist is known and isn't a series there yet. A series named like the artist is preselected.

Up/down pick, A goes on (on the second list: saves), B goes a step back (on the first list: back to now playing). Saving takes a few seconds, in which the music stops and the screen says so; then it closes and now playing shows the new item, which plays on where it was. Something already saved counts as saved. If Spotify isn't available or stopped playing, the screen says so and B returns; any other failure can be tried again with A.

Settings has what kids may change (Theme, Language, Screen timeout), Device info, and **Parent mode**, which asks for a 4-digit parent PIN: up/down change the selected digit, left/right or A move along, A on the last digit tries it. Only the selected digit shows. The first time, it asks for a new PIN twice instead (there is no default). After three wrong PINs each try waits 30 s, then twice as long each time. Parent mode holds Timer, Manage library, Learn, Wi-Fi, Bluetooth, Max volume, Software update and Change PIN, and locks again when the screen leaves it or sleeps. A forgotten PIN is reset over SSH (see [`service/`](../service/README.md#behaviour)).

Parent mode → **Timer** is for "you can listen for 20 more minutes": **Length** (5 to 120 minutes) and **When time is up** (**Play a sound** or **Lock Helma**) switch in place with left/right and start from the last ones picked; **Start** starts it and goes to the shelves. While one runs, the status bar shows the time left next to the clock (minutes, the last minute in seconds), the Parent mode row shows "18 min left", and the screen has **Start again** and **Cancel timer**. Two minutes before the end the device plays a chime and says "Two more minutes!". At the end the sound fades out and stops, a jingle and "Time's up!" play, and **Time's up** covers every screen (`lib/features/listen_timer/`):

- *Play a sound*: any button closes it and goes back to the screen it covered; playing works again.
- *Lock Helma*: nothing plays and no button but A does anything. A asks for the parent PIN, then offers **Unlock**, **10 more minutes** or **20 more minutes** (another timer that locks). Switching Helma off and on doesn't get around it.

The device service keeps the timer and the lock (see [`service/`](../service/README.md#behaviour)); on the Mac, `--dart-define=GPI_FAKE_FAST_TIMER=true` makes the fake's timer minutes last a second.

Parent mode → Max volume has four rows, each switched in place with left/right: which of **Speaker** and **Headphones** is in use, and the loudest each and **Bluetooth** may play (10 % to 100 % in steps of 10, stopping at the ends). The case switches between its speaker and the headphone jack by itself and tells the device nothing, so a parent says which is in use. While a Bluetooth device plays, the device knows it and the Bluetooth max applies instead; a line under the rows says so. The Parent mode row shows what applies now ("Headphones · 50 %", "Bluetooth · 50 %"). It covers local files and Spotify alike and applies at once, also to what plays; the learning games and the timer's sounds follow it from the next clip on. A fresh device uses the speaker at 70 % and has headphones and Bluetooth at 50 %. The case's wheel turns down from there. The service keeps it (`GET`/`POST /api/max-volume`).

Parent mode → Wi-Fi: the first row switches Wi-Fi on or off (left/right or A). Below it, saved networks (connected, connecting, not in range, or why the last try failed) and other networks nearby. A joins a network, X forgets a saved one after asking (also the last one), Y searches again. Open networks nearby join directly. A network nearby with a password opens **Add network**: a QR code (and the address plus 4-digit code) opens the upload site's Wi-Fi page on a phone on the same Wi-Fi, where only the password is typed. The screen says how joining goes, asks for another try after a wrong password, and returns to the list once connected. When Helma is offline, Add network starts Helma's own Wi-Fi (`Helma-XXXX`, a new 8-digit password each time) and shows two QR codes in turn: the first joins the phone to it, the second (shown once a phone joined; left/right switch) opens the password page at `10.42.0.1:8080/wifi`. Y switches between that and the same-Wi-Fi way. Helma's Wi-Fi closes after 10 minutes, when the screen closes, and while it tries a password (it comes back after a wrong one). Company (802.1X) and WEP networks can't be added.

Parent mode → Bluetooth (`lib/features/bluetooth/`): the first row switches Bluetooth on or off (left/right or A); off disconnects everything and the sound goes back to the case. Below it, **My devices** (paired; the one playing first, then the most recently used) and **Nearby** (headphones and speakers a search found that aren't paired). A device's row says "Playing here", "Pairing…", "Connecting…", "Disconnecting…", "Not connected", or why the last try failed, with what to do in a line under the list when it is selected (switch it on, put it in pairing mode, or forget it and pair it again after it was paired with a phone). A on a paired device connects it, or disconnects the one playing; A on one nearby pairs and connects it, and it moves up to My devices. One device plays at a time: connecting another lets the first go, and the sound moves to the new one by itself. X forgets a paired one after asking, Y searches again. The screen searches for about 30 seconds when it opens and when Bluetooth is switched on, and stops when it closes; with nothing found it says to put the headphones or speaker in pairing mode. A device without a name shows as Headphones or Speaker. The Parent mode row shows Off, Not connected, or the name of the device playing. While a Bluetooth device plays, the status bar shows the Bluetooth rune and headphones next to Wi-Fi (Pocket draws them in blocks). The service does the pairing and connecting (`/api/bluetooth`, see [`service/`](../service/README.md)); on the Mac the fake backend has two paired devices, finds three more after two seconds, and the speaker "Party box" fails to pair the first time.

Parent mode → Software update (`lib/features/update/`) looks for a newer version when it opens, and only then or when A asks it to look again. A found version shows with its size and the first lines of its release text; A asks "Install version …?" and then downloads and installs it. B stops a download, and so does leaving the screen. Once the download is done the install has its own screen over every other one (`updating_screen.dart`, put there by the router): which version is being checked, installed, restarted into and checked to work, a wall of blocks going up (`update_art.dart`, a few frames a second), one bar for the whole install and about how many minutes are left (a whole install takes about 2.5 minutes). No button does anything until it ends. The UI restarts on the way; the new one carries on from what the service says, and while the service isn't up yet the splash shows the wall and the bar from the updater's status file. How it went stays on screen until A: the new version runs, or it didn't start and the one before runs again. With an updater from before it reported progress there is no bar, and "This takes about 3 minutes". A version that can't be installed says why (no internet, low battery, no space, not signed with a key Helma trusts, or Helma has to be set up from a computer again). How releases are made and checked: [`docs/releases.md`](../docs/releases.md).

Settings → Parent mode → Manage library is for a parent: it shows how to open the upload site the device service runs on the home network (`service/gpi_service/upload.py`). A phone scans the QR code, which opens the site signed in; a computer opens the address shown and types the 4-digit code. Y replaces the link and the code, so the old ones stop working. Without Wi-Fi the screen asks for it and shows the QR code once Wi-Fi is back.

The UI talks to the device service through `PlayerBackend` (`lib/core/backend/player_backend.dart`). `ServiceBackend` talks to the service over loopback HTTP/WebSocket and reconnects on its own; `FakeBackend` keeps an in-memory library (two story series, single stories, music with one artist; one story and one album are Spotify's) for running on the Mac without it. Its `castFromPhone()` acts as a phone starting an album that isn't saved; `--dart-define=GPI_FAKE_CAST=true` starts the Mac app that way.

## Structure

```
lib/
  main.dart, app.dart        ProviderScope, MaterialApp at 640×480
  core/                      shared by features
    backend/                 PlayerBackend, models, fake + service backends, providers
    input/                   PadAction, PadListener (keyboard + service buttons)
    router/                  GoRouter paths and transitions, X → now playing, Home → a shelf
    theme/                   Look and HelmaStyle (what every look draws), looks/, art/
    widgets/                 ThemedPage, Cover, StatusBar, ButtonHint
  features/<name>/
    domain/                  providers and logic without widgets
    presentation/            <name>_screen.dart, <name>_view_model.dart, widgets/
```

Navigation is declarative with GoRouter: the path is the back stack (`/home/stories/series/<name>/item/<id>`, `/home/music/item/<id>`, `/home/settings/manage-library`, `/home/settings/device-info`), B pops to the parent, X pushes `/now-playing` over the current screen, and Y there pushes `/save-spotify` when there is something to save. Home goes to the shelf of the item loaded in the player (`/home/stories` or `/home/music`), and to `/home/stories` when nothing is loaded. Screens slide in from the right in 200 ms; now playing slides up from the bottom as a modal.

Riverpod is used for both state and dependency injection; tests swap the backend with `playerBackendProvider.overrideWithValue(...)`. Each screen has a view model (`Notifier`) with an immutable `UiState` and an `Actions` interface; screens map pad actions to those actions and handle navigation.

## Looks

The player is called Helma and comes in three looks, picked under Settings → Theme (left/right, or A, switches at once):

- **Pocket**: an 8-bit handheld in grape and bubblegum. Pixel letters, scanlines, a bouncing cursor, progress in blocks.
- **Picture book**: cut paper on a fjord-blue sky. Covers pinned with tape; a bird hops along a path as a story plays.
- **Cassette**: an 80s tape deck. Home tiles are things from beside it (a tape for stories, a record for music, a game cartridge for the learning games, a panel of knobs for settings), covers sit in striped J-cards, and now playing turns the reels as the tape winds across.

In code, a `Look` (`lib/core/theme/look.dart`) names one and gives its `HelmaStyle` (`lib/core/theme/looks/`). Screens keep state, wording and navigation and hand the style plain data (`ShelfView`, `NowPlayingView` with a `Progress` listenable, `RowValue`); the style lays out and draws the 640×452 below the status bar. `lookProvider` loads the choice from the device service (`GET`/`POST /api/theme`, a missing or unknown one gives Pocket) while the splash shows, and saves changes one write at a time. Fonts are bundled in `assets/fonts/` (SIL Open Font License), so nothing loads from the network. Pocket's book, note and cog come from HackerNoon's Pixel Icon Library (CC BY 4.0, credited in `assets/icons/CREDITS.md`). Small animations (cursor, blinking label, reels) step a few times a second rather than every frame, and stop while the screen sleeps.

`flutter test test/tools/theme_screens_test.dart` walks the main screens in every look and language, also with very long names, empty shelves, no Wi-Fi, Spotify covers, saving an album from a phone, Software update (every state and reason) and Bluetooth (searching, connecting, a failed pairing, forgetting, off, unavailable, long names), fails on any overflow, and writes `build/screens/themes/<language>/<look>-<screen>.png`.

## Languages

The UI speaks English, Swedish or German, picked under Settings → Language (left/right, or A, switches at once). The row shows each language by its own name (English, Svenska, Deutsch) with its flag, drawn in code (`lib/core/widgets/flag.dart`) since the device has no emoji font; Pocket draws it in blocks. A fresh device starts in English.

Strings live in `lib/l10n/app_<code>.arb` (gen-l10n; `flutter gen-l10n` or any build regenerates `app_localizations*.dart`). Widgets read them with `context.l10n`. `languageProvider` loads the choice from the device service (`GET`/`POST /api/language`, a missing or unknown one gives English) while the splash shows and saves changes like the look does (`lib/core/settings/stored_choice.dart`). The upload site follows the same setting. Labels whose length depends on the language, such as the home tiles, use `FitText`: one line, in the first of the look's sizes or narrower fonts that fits every tile.

## Settings

Settings is a list for a parent: Manage library, Theme and Language (all above), Screen timeout, rows for later stages (Wi-Fi, Bluetooth, parent mode), and Device info at the bottom.

- **Screen timeout**: how long the screen stays on without a press: 30 sec, 1, 2, 5 or 10 min, or Never; left/right step through them and stop at the ends. A fresh device uses 2 min. The service keeps it (`GET`/`POST /api/screen-sleep`) and applies it at once; the app loads it while the splash shows, like the look. A value set some other way shows as the closest choice.
- **Device info**: free space on the data partition, temperature, power (whether the supply voltage dropped too low, now or since start; the case reports no battery level), Wi-Fi network ("–" when NetworkManager doesn't answer), IP address, how many stories and albums, free memory, time since start and the installed release. Read from `GET /api/device` when the screen opens, every 5 seconds while it shows and when the screen wakes. Less than 1 GB free, 75 °C or more and weak power are marked in the look's accent with a warning sign. Up/down scroll.

## Controls

Screens react to semantic actions (`lib/core/input/`): from the keyboard on the Mac, from the service's `button` messages on the Pi.

While the service reports the screen asleep (`PlayerBackend.screenOn`), the app shows black over its screens, which keep their state, with tickers and the progress tick stopped. The service swallows the waking press, so screens never see it.

| Key | Pad | Action |
|---|---|---|
| Arrows | D-pad | Move; on a shelf, hold left/right to keep stepping; in now playing, tap left/right to skip tracks, hold to seek |
| Enter | A | Open (a series, a story's page, an album's songs); on a story's page, play it; on a song, play it; on now playing, play/pause |
| Escape | B | Back (playback keeps going) |
| X | X | Now playing, from any screen |
| Y | Y | On Manage library, a new link and code; on now playing, save what a phone started from Spotify |
| Home | Flag | The shelf of what is loaded in the player, else Stories |
| Space | Start / star | The home screen (Stories, Music, Learn, Settings), from any screen |

## Run on the Mac

The macOS runner isn't committed; create it once:

```sh
flutter create --empty --platforms=macos --project-name gpi_player .   # keeps existing files
# Optional: open at 640×480 by adding to MainFlutterWindow.awakeFromNib in macos/Runner/MainFlutterWindow.swift:
#   self.setContentSize(NSSize(width: 640, height: 480))
flutter run -d macos
```

The fake backend keeps the look and language between launches in `~/Library/Application Support/gpi_player/settings.json` (inside the app's sandbox container). To use the real API from `service/tests/dev_server.py`, add `com.apple.security.network.client` to `macos/Runner/DebugProfile.entitlements` (the sandbox blocks outgoing connections otherwise) and run with `--dart-define=GPI_BACKEND=service`. The dev server has a fake Spotify: two saved Spotify items, and an album a phone has started that isn't saved, so X shows it and Y saves it (`POST /dev/cast` on the API port starts it again).

## Splash picture

`assets/splash/<look>.png`, one per look (its backdrop and Helma wordmark, from `SplashArt`), is shown by the splash screen and, on the device, drawn from the initramfs during boot (see `system/initramfs/`). Both show the last chosen look: the service keeps it in `/var/lib/gpi/look.env` (`GPI_LOOK=<look>`), which `gpi-ui.service` passes to the app as an environment variable and the initramfs reads straight from the data partition. Without it (a fresh device, or on the Mac) the splash is Pocket's. After changing `SplashArt` or adding a look, regenerate the pictures with `GPI_WRITE_SPLASH=1 flutter test test/tools/render_splash_test.dart` and re-run `scripts/setup_device.sh` on the Pi (inside `sudo gpi-maint`, see the script's header).

## Test

```sh
flutter test   # view models and screens, plus a key-driven walk through all screens that writes build/screens/*.png
```

## Build for the Pi

Debug, from the Mac (`flutterpi_tool` at commit `248d799`):

```sh
export PUB_CACHE=~/.cache/gpi-flutterpi-pub-cache
$PUB_CACHE/bin/flutterpi_tool build --arch=arm64 --debug
```

Release: `scripts/build_release.sh app` from the repo root (extra flags are passed to the build, e.g. `--dart-define=GPI_FRAME_LOG=true` to log frame times). Copy `build/flutter-pi/aarch64-generic/` to the Pi and run `./flutter-pi [--release] <bundle dir>`. On Linux the app uses the device service (`service/`) by default, including for gamepad input; `--dart-define=GPI_BACKEND=fake|service` overrides that, and `--dart-define=GPI_SERVICE_URL=http://127.0.0.1:8766` points it at a service on another port.
