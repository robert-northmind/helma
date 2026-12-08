#!/bin/sh
# Build Helma's card image from a signed release: a file to write to a
# microSD card with Raspberry Pi Imager ("Use custom"), after which the
# device starts as Helma and updates itself (docs/releases.md).
#
#   scripts/build_image.sh [release folder]   default: build/release, as
#                                             scripts/make_release.sh leaves it
#
# Output: build/image/helma-<version>.img.xz and its .sha256. Needs docker;
# on Apple Silicon and arm64 Linux the container runs natively. The
# Raspberry Pi OS image it starts from is downloaded once to
# build/image/cache.
set -eu
repo=$(cd "$(dirname "$0")/.." && pwd)
release=$(cd "${1:-$repo/build/release}" && pwd)
[ -f "$release/manifest.json" ] && [ -f "$release/manifest.json.sig" ] || {
  echo "no signed release in $release (scripts/make_release.sh --no-publish makes one)" >&2; exit 1; }
out=$repo/build/image
mkdir -p "$out/cache"
# --privileged: the build mounts the image's partitions through loop devices.
docker run --rm --privileged --platform linux/arm64 \
  -v "$repo:/repo:ro" -v "$release:/release:ro" -v "$out/cache:/cache" -v "$out:/out" \
  debian:trixie-slim sh /repo/tools/image_builder/build.sh
