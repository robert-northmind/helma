# GPi player UI

Flutter UI for the player, run on the device with flutter-pi. Screens: splash → home (Stories, Music, Settings) → a shelf (a cover flow) → a cover's page → now playing. A cover's page shows where it would continue; only A there changes what plays. Layout is fixed at the panel's 640×480 and scaled to the window. Nothing plays until a cover is chosen.

## Library

There are two shelves: Stories (audiobooks, radio plays; kind `audiobook`) and Music (songs, albums, mixes; kind `album`). An item can belong to a series: "Conni" or "Peppa Pig" for stories, an artist or a collection for music.

- The top of a shelf mixes its series, each as one cover, with the items that have no series. The most recently played comes first (a series counts as its latest episode, and whatever is loaded in the player is the most recent of all), then the never played by title.
- A series shows as a pile of covers with its name and "4 episodes" (stories) or "4 albums" (music). A opens it: its episodes in title order, numbers counted as numbers ("Folge 2" before "Folge 10"). It opens on the episode played last, else the first.
- The top of a shelf remembers its selected cover while the app runs. A series remembers it until B leaves the series.
- A series' cover is its own if the parent set one, else its first episode's.
- An empty shelf says "No stories yet" or "No music yet" and points to Settings → Manage library.

The ordering and grouping live in `lib/features/library/domain/shelf.dart`. `ServiceBackend` reads `/api/library` and `/api/series` together: at start, when the service reports a change, and when the loaded item changes.

Settings → Manage library is for a parent: it shows how to open the upload site the device service runs on the home network (`service/gpi_service/upload.py`). A phone scans the QR code, which opens the site signed in; a computer opens the address shown and types the 4-digit code. Y replaces the link and the code, so the old ones stop working. Without Wi-Fi the screen asks for it and shows the QR code once Wi-Fi is back.

The UI talks to the device service through `PlayerBackend` (`lib/core/backend/player_backend.dart`). `ServiceBackend` talks to the service over loopback HTTP/WebSocket and reconnects on its own; `FakeBackend` keeps an in-memory library (two story series, single stories, music with one artist) for running on the Mac without it.

## Structure

```
lib/
  main.dart, app.dart        ProviderScope, MaterialApp at 640×480
  core/                      shared by features
    backend/                 PlayerBackend, models, fake + service backends, providers
    input/                   PadAction, PadListener (keyboard + service buttons)
    router/                  GoRouter paths and transitions, X → now playing, Home → a shelf
    theme/, widgets/         palette, theme, Cover
  features/<name>/
    domain/                  providers and logic without widgets
    presentation/            <name>_screen.dart, <name>_view_model.dart, widgets/
```

Navigation is declarative with GoRouter: the path is the back stack (`/home/stories/series/<name>/item/<id>`, `/home/music/item/<id>`, `/home/settings/manage-library`), B pops to the parent, X pushes `/now-playing` over the current screen. Home goes to the shelf of the item loaded in the player (`/home/stories` or `/home/music`), and to `/home/stories` when nothing is loaded. Screens slide in from the right in 200 ms; now playing slides up from the bottom as a modal.

Riverpod is used for both state and dependency injection; tests swap the backend with `playerBackendProvider.overrideWithValue(...)`. Each screen has a view model (`Notifier`) with an immutable `UiState` and an `Actions` interface; screens map pad actions to those actions and handle navigation.

## Controls

Screens react to semantic actions (`lib/core/input/`): from the keyboard on the Mac, from the service's `button` messages on the Pi.

While the service reports the screen asleep (`PlayerBackend.screenOn`), the app shows black over its screens, which keep their state, with tickers and the progress tick stopped. The service swallows the waking press, so screens never see it.

| Key | Pad | Action |
|---|---|---|
| Arrows | D-pad | Move; on a shelf, hold left/right to keep stepping; in now playing, tap left/right to skip tracks, hold to seek |
| Enter | A | Open (a series, a cover's page); on a cover's page, play it; on now playing, play/pause |
| Escape | B | Back (playback keeps going) |
| X | X | Now playing, from any screen |
| Y | Y | On Manage library, a new link and code |
| Home | Flag | The shelf of what is loaded in the player, else Stories |
| Space | Start / star | Play/pause |

## Run on the Mac

The macOS runner isn't committed; create it once:

```sh
flutter create --empty --platforms=macos --project-name gpi_player .   # keeps existing files
# Optional: open at 640×480 by adding to MainFlutterWindow.awakeFromNib in macos/Runner/MainFlutterWindow.swift:
#   self.setContentSize(NSSize(width: 640, height: 480))
flutter run -d macos
```

## Splash picture

`assets/splash.png` is shown by the splash screen and, on the device, drawn from the initramfs during boot (see `system/initramfs/`). After changing `SplashArt`, regenerate it with `GPI_WRITE_SPLASH=1 flutter test test/tools/render_splash_test.dart` and re-run `scripts/setup_device.sh` on the Pi (inside `sudo gpi-maint`, see the script's header).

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

Release: `scripts/build_release.sh app` from the repo root (extra flags are passed to the build, e.g. `--dart-define=GPI_FRAME_LOG=true` to log frame times). Copy `build/flutter-pi/aarch64-generic/` to the Pi and run `./flutter-pi [--release] <bundle dir>`. On Linux the app uses the device service (`service/`) by default, including for gamepad input; `--dart-define=GPI_BACKEND=fake|service` overrides that.
