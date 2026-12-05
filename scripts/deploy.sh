#!/bin/sh
# Install the current UI bundle and service on the device as a new release
# and restart the player. Run on the Mac from the repo root after
# scripts/build_release.sh app:
#   scripts/deploy.sh <ssh target>    (an ssh host alias or user@host)
#
# The version is <pubspec version>+<build>, e.g. 0.1.0+42: the name from
# app/pubspec.yaml (bumped by hand) and the number of commits up to HEAD,
# with -dirty for uncommitted changes in app, service or system.
#
# Layout on the device: /opt/gpi/releases/<version>-<commit>-<deploy time>/
# {ui,service,system}, release.env (GPI_RELEASE=<version>, GPI_COMMIT,
# GPI_BUILD=<build>; read by the units for telemetry and Device info, and
# by the updater, which only installs a higher build), /opt/gpi/current ->
# that release (switched atomically). Keeps the newest three releases.
# Needs scripts/setup_device.sh to have run once. The device's own updater
# installs published releases the same way (docs/releases.md).
set -eu
target=${1:?usage: $0 <ssh target>}
shift
repo=$(cd "$(dirname "$0")/.." && pwd)
bundle=$repo/app/build/flutter-pi/aarch64-generic
[ -x "$bundle/flutter-pi" ] || { echo "no bundle; run scripts/build_release.sh app" >&2; exit 1; }
vendor=$repo/service/vendor
[ -d "$vendor/opentelemetry" ] || { echo "no service/vendor; run scripts/vendor_service.sh" >&2; exit 1; }

name=$(sed -n 's/^version: *\([^+ ]*\).*/\1/p' "$repo/app/pubspec.yaml")
[ -n "$name" ] || { echo "no version in app/pubspec.yaml" >&2; exit 1; }
build=$(git -C "$repo" rev-list --count HEAD)
version=$name+$build
git -C "$repo" diff --quiet HEAD -- app service system || version=$version-dirty
commit=$(git -C "$repo" rev-parse --short HEAD)
# The deploy time keeps the folder new when one version is deployed again.
release=$version-$commit-$(date -u +%Y%m%d%H%M%S)
dest=/opt/gpi/releases/$release
echo "release $version ($commit)"

ssh "$@" "$target" "mkdir -p $dest"
# --link-dest: unchanged files are hard links to the current release.
link=$(ssh "$@" "$target" 'test -d /opt/gpi/current/ui && echo --link-dest=/opt/gpi/current/ui' || true)
rsync -a --delete $link -e "ssh $*" "$bundle/" "$target:$dest/ui/"
rsync -a --delete --exclude __pycache__ -e "ssh $*" "$repo/service/gpi_service" "$target:$dest/service/"
# Telemetry libraries (OpenTelemetry), loaded only when it's on.
rsync -a --delete $(echo "$link" | sed 's|/ui$|/service/vendor|') -e "ssh $*" "$vendor/" "$target:$dest/service/vendor/"
rsync -a --delete -e "ssh $*" "$repo/system/" "$target:$dest/system/"

ssh "$@" "$target" sh -s "$release" "$version" "$commit" "$build" <<'EOF'
set -eu
cd /opt/gpi
printf 'GPI_RELEASE=%s\nGPI_COMMIT=%s\nGPI_BUILD=%s\n' "$2" "$3" "$4" > "releases/$1/release.env"
sync   # the release is on disk before current points at it
ln -sfn "releases/$1" current.new && mv -T current.new current
sync
systemctl reset-failed gpi-mpd.service gpi-service.service gpi-ui.service gpi-powerlog.service
systemctl restart gpi-mpd.service gpi-service.service gpi-ui.service gpi-powerlog.service
# Spotify's units (their config is in system/): not on a device set up
# before they existed, and gpi-soloist only runs once it has an API key.
systemctl restart gpi-pulse.service gpi-soloist.service 2>/dev/null || true
ls -1t releases | tail -n +4 | sed 's|^|releases/|' | xargs -r rm -rf
echo "now: $(readlink current)"
EOF
