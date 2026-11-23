#!/bin/sh
# Install the current UI bundle and service on the device as a new release
# and restart the player. Run on the Mac from the repo root after
# scripts/build_release.sh app:
#   scripts/deploy.sh <ssh target>    (an ssh host alias or user@host)
#
# Layout on the device: /opt/gpi/releases/<version>/{ui,service,system},
# /opt/gpi/current -> releases/<version> (switched atomically). Keeps the
# newest three releases. Needs scripts/setup_device.sh to have run once.
set -eu
target=${1:?usage: $0 <ssh target>}
shift
repo=$(cd "$(dirname "$0")/.." && pwd)
bundle=$repo/app/build/flutter-pi/aarch64-generic
[ -x "$bundle/flutter-pi" ] || { echo "no bundle; run scripts/build_release.sh app" >&2; exit 1; }

version=$(date -u +%Y%m%d-%H%M%S)-$(git -C "$repo" rev-parse --short HEAD)
git -C "$repo" diff --quiet HEAD -- app service system || version=$version-dirty
dest=/opt/gpi/releases/$version
echo "release $version"

ssh "$@" "$target" "mkdir -p $dest"
# --link-dest: unchanged files are hard links to the current release.
link=$(ssh "$@" "$target" 'test -d /opt/gpi/current/ui && echo --link-dest=/opt/gpi/current/ui' || true)
rsync -a --delete $link -e "ssh $*" "$bundle/" "$target:$dest/ui/"
rsync -a --delete --exclude __pycache__ -e "ssh $*" "$repo/service/gpi_service" "$target:$dest/service/"
rsync -a --delete -e "ssh $*" "$repo/system/" "$target:$dest/system/"

ssh "$@" "$target" sh -s "$version" <<'EOF'
set -eu
cd /opt/gpi
sync   # the release is on disk before current points at it
ln -sfn "releases/$1" current.new && mv -T current.new current
sync
systemctl reset-failed gpi-mpd.service gpi-service.service gpi-ui.service gpi-powerlog.service
systemctl restart gpi-mpd.service gpi-service.service gpi-ui.service gpi-powerlog.service
ls -1t releases | tail -n +4 | sed 's|^|releases/|' | xargs -r rm -rf
echo "now: $(readlink current)"
EOF
