# GPi player UI

Flutter UI for the player, run on the device with flutter-pi. Screens: splash → home (Music, Settings) → library of covers → now playing. Layout is fixed at the panel's 640×480 and scaled to the window. Nothing plays until a cover is chosen.

The UI talks to the device service through `PlayerBackend` (`lib/backend/backend.dart`). `FakeBackend` keeps an in-memory library and resume positions for running on the Mac.

## Controls

Screens react to semantic actions (`lib/ui/input.dart`), mapped from keys:

| Key | Pad | Action |
|---|---|---|
| Arrows | D-pad | Move; left/right skip tracks in now playing |
| Enter | A | Open, play, play/pause |
| Escape | B | Back (playback keeps going) |
| Home | Flag | Library |
| Space | Start / star | Play/pause |

## Run on the Mac

The macOS runner isn't committed; create it once:

```sh
flutter create --empty --platforms=macos --project-name gpi_player .   # keeps existing files
# Optional: open at 640×480 by adding to MainFlutterWindow.awakeFromNib in macos/Runner/MainFlutterWindow.swift:
#   self.setContentSize(NSSize(width: 640, height: 480))
flutter run -d macos
```

## Test

```sh
flutter test   # walks splash → now playing with keys; writes build/screens/*.png
```

## Build for the Pi

Debug, from the Mac (`flutterpi_tool` at commit `248d799`):

```sh
export PUB_CACHE=~/.cache/gpi-flutterpi-pub-cache
$PUB_CACHE/bin/flutterpi_tool build --arch=arm64 --debug
```

Release: `scripts/build_release.sh app` from the repo root. Copy `build/flutter-pi/aarch64-generic/` to the Pi and run `./flutter-pi [--release] <bundle dir>` with `scripts/pad_to_keys.py` running.
