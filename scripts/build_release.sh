#!/bin/sh
# Build a flutter-pi release bundle for the Pi Zero 2 W in the Linux builder image.
# Usage: scripts/build_release.sh <app dir> [build flags]   (e.g. app --dart-define=GPI_FRAME_LOG=true)
# Output: <app dir>/build/flutter-pi/aarch64-generic/
set -eu
app=${1:?usage: $0 <app dir> [build flags]}
shift
repo=$(cd "$(dirname "$0")/.." && pwd)
image=gpi-flutterpi-builder

docker build --platform linux/arm64 -t "$image" "$repo/tools/release_builder"
# From nothing: a build leaves the last one's files in place, so an asset
# that was removed would ship again, and one renamed only in its letters'
# case (askl_M.wav → askl_m.wav) would keep its old name on the Mac's
# file system and not be found on the device.
rm -rf "$repo/$app/build/flutter-pi"
# Fresh .dart_tool inside the container; the Mac's one has macOS paths.
docker run --rm --platform linux/arm64 \
  -v "$repo/$app:/src" \
  --tmpfs /src/.dart_tool:uid=1000,gid=1000 \
  "$image" sh -c 'flutter pub get && flutterpi_tool build --arch=arm64 --release "$@"' sh "$@"
