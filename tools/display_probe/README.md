# Display probe

Small Flutter app for checking the panel and input under flutter-pi; not the player UI. A white border on all four edges, corner labels and red/green/blue bars show clipping, orientation and colour-order problems. Left/right moves the selection, A/Enter toggles a fake "playing" state, and the last key pressed is shown. No audio, GPIO or network access.

The case's gamepad only reaches the app through [`scripts/pad_to_keys.py`](../../scripts/pad_to_keys.py); see Part 8 of the [stage 1 guide](../../docs/poc/stage1-guide.md).

```sh
flutter pub get
flutter test                 # checks the 640×480 layout and keys, writes build/probe-640x480.png
export PUB_CACHE=~/.cache/gpi-flutterpi-pub-cache
$PUB_CACHE/bin/flutterpi_tool build --arch=arm64 --debug
```

Needs `flutterpi_tool` at commit `248d799` with Flutter 3.47.6 (release 0.12.0 doesn't compile). Release builds need a Linux builder; the Mac's release `gen_snapshot` is x86_64.
