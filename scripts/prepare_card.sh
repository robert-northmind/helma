#!/bin/sh
# Run on the Mac right after flashing Raspberry Pi OS Lite with Raspberry Pi
# Imager, before the card's first boot:
#   scripts/prepare_card.sh [boot volume, default /Volumes/bootfs]
#
# Removes `resize` from cmdline.txt, so the first boot doesn't grow the root
# partition over the whole card. scripts/setup_device.sh then makes root 8 GB
# and puts the data partition behind it.
set -eu
boot=${1:-/Volumes/bootfs}
f=$boot/cmdline.txt
[ -f "$f" ] || { echo "no $f: is the freshly flashed card mounted?" >&2; exit 1; }

if tr ' ' '\n' < "$f" | grep -qx resize; then
  new=$(tr -s ' \n' '\n\n' < "$f" | grep -vx resize | paste -sd ' ' -)
  printf '%s\n' "$new" > "$f"
  echo "removed 'resize' from $f"
else
  echo "no 'resize' in $f (already prepared, or not a fresh image?)"
fi
cat "$f"
sync
echo "Eject the card, boot the Pi, then run scripts/setup_device.sh on it."
