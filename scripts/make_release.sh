#!/bin/sh
# Build, sign and publish a Helma release for the device's updater
# (Settings -> Parent mode -> Software update). Run on the Mac from a clean
# checkout of the commit to release; see docs/releases.md.
#
#   scripts/make_release.sh [options]
#     --prerelease     publish as a GitHub prerelease: only a device with
#                      GPI_UPDATE_PRERELEASE=1 takes it (for testing)
#     --notes-file F   the release's text (its first lines show on Helma);
#                      without it GitHub's generated notes
#     --no-publish     stop after signing; the files stay in --out
#     --skip-build     pack the bundle and service/vendor that are there
#     --allow-dirty    also with uncommitted changes (version gets -dirty)
#     --out DIR        where the files go (default: build/release)
#     --signer         only print the release-signers line for the key
#
# The version is the same as scripts/deploy.sh's: <pubspec version>+<number
# of commits>, e.g. 0.2.0+123; the tag is v0.2.0-123. Devices order releases
# by the number of commits, so release from main.
#
# The signing key is an ed25519 SSH key outside the repo:
#   HELMA_RELEASE_KEY   default ~/.config/helma-release/release_key
# (with release_key.pub next to it). If ssh-agent holds it, the agent
# signs; otherwise ssh-keygen asks for its passphrase. Its public key must
# be in system/update/release-signers, or no device accepts the release.
#
# Needs docker (the build), uv (service/vendor), python3, ssh-keygen and gh.
set -eu
repo=$(cd "$(dirname "$0")/.." && pwd)
key=${HELMA_RELEASE_KEY:-$HOME/.config/helma-release/release_key}
namespace=helma-release
signers=$repo/system/update/release-signers
out=$repo/build/release
prerelease= notes= publish=true build=true dirty=false signer=false
while [ $# -gt 0 ]; do
  case $1 in
    --prerelease) prerelease=--prerelease ;;
    --notes-file) notes=${2:?--notes-file needs a file}; shift ;;
    --no-publish) publish=false ;;
    --skip-build) build=false ;;
    --allow-dirty) dirty=true ;;
    --out) out=${2:?--out needs a folder}; shift ;;
    --signer) signer=true ;;
    *) echo "unknown option $1 (see the top of $0)" >&2; exit 1 ;;
  esac
  shift
done

[ -f "$key" ] && [ -f "$key.pub" ] || {
  echo "no signing key at $key (and $key.pub); see docs/releases.md" >&2; exit 1; }
# Without the key's comment: it often holds a name or an email address.
line="$namespace namespaces=\"$namespace\" $(cut -d' ' -f1,2 "$key.pub")"
if $signer; then
  echo "$line"
  exit 0
fi
grep -qxF "$line" "$signers" || {
  echo "the key isn't in system/update/release-signers; add this line and set the device up again:" >&2
  echo "$line" >&2
  exit 1; }

name=$(sed -n 's/^version: *\([^+ ]*\).*/\1/p' "$repo/app/pubspec.yaml")
[ -n "$name" ] || { echo "no version in app/pubspec.yaml" >&2; exit 1; }
count=$(git -C "$repo" rev-list --count HEAD)
version=$name+$count
if [ -n "$(git -C "$repo" status --porcelain -- app service system)" ]; then
  $dirty || { echo "uncommitted changes in app, service or system; commit them (or --allow-dirty for a test)" >&2; exit 1; }
  version=$version-dirty
fi
commit=$(git -C "$repo" rev-parse --short HEAD)
tag=v$name-$count
echo "release $version ($commit)"

if $build; then
  "$repo/scripts/build_release.sh" app
  "$repo/scripts/vendor_service.sh"
fi
bundle=$repo/app/build/flutter-pi/aarch64-generic
[ -x "$bundle/flutter-pi" ] || { echo "no bundle; run without --skip-build" >&2; exit 1; }
[ -d "$repo/service/vendor/opentelemetry" ] || { echo "no service/vendor; run without --skip-build" >&2; exit 1; }

rm -rf "$out"
python3 "$repo/scripts/pack_release.py" --ui "$bundle" --service "$repo/service/gpi_service" \
  --vendor "$repo/service/vendor" --system "$repo/system" \
  --version "$version" --commit "$commit" \
  --time "$(git -C "$repo" log -1 --format=%ct)" --out "$out"

# The agent signs when it holds the key (ssh-keygen then takes the public
# key); otherwise ssh-keygen reads the key file and asks for its passphrase.
sign_with=$key
if ssh-add -L 2>/dev/null | grep -qF "$(cut -d' ' -f2 "$key.pub")"; then
  sign_with=$key.pub
fi
rm -f "$out/manifest.json.sig"
ssh-keygen -Y sign -f "$sign_with" -n "$namespace" "$out/manifest.json"
# As the device checks it.
ssh-keygen -Y verify -f "$signers" -I "$namespace" -n "$namespace" \
  -s "$out/manifest.json.sig" < "$out/manifest.json" >/dev/null || {
  echo "the signature doesn't verify against system/update/release-signers" >&2; exit 1; }
tarball=$(ls "$out"/helma-*.tar.gz)
echo "signed: $out"

$publish || exit 0
case $version in *-dirty) echo "not publishing a -dirty release" >&2; exit 1 ;; esac
if [ -n "$notes" ]; then
  set -- --notes-file "$notes"
else
  set -- --generate-notes
fi
# The tag is made on the commit that was built, which has to be pushed.
gh release create "$tag" --repo "$(cat "$repo/system/update/repo")" \
  --target "$(git -C "$repo" rev-parse HEAD)" --title "Helma $name ($count)" \
  $prerelease "$@" "$tarball" "$out/manifest.json" "$out/manifest.json.sig"
echo "published $tag"
