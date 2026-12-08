# Releases and updates

Helma updates itself from Settings → Parent mode → Software update. New versions are GitHub releases of this repository, built and signed on the Mac. A device installs a release only if it is signed with a key it trusts, and goes back to the version before if the new one doesn't start.

`scripts/deploy.sh` (over SSH, no signature) stays the way to put work in progress on your own device.

## Making a release

On the Mac, on `main`, with everything committed and pushed:

```sh
scripts/make_release.sh                    # build, sign, publish
scripts/make_release.sh --prerelease       # only for devices that take prereleases (testing)
scripts/make_release.sh --no-publish       # build and sign only; files in build/release/
```

It builds the UI bundle and the service's libraries (as for `deploy.sh`), packs them with `service/` and `system/` into one tarball, and writes `manifest.json`: version, build number, the tarball's SHA-256 and size, and the system level the release needs. It signs the manifest and publishes the three files as the release `v<version>-<build>`. `--notes-file` sets the release text, whose first lines show on Helma.

The version is `<version in app/pubspec.yaml>+<number of commits>`, e.g. `0.2.0+123`. Devices order releases by the number of commits and never install a lower or equal one, so release from `main`.

## The card image

Each release also carries `helma-<version>.img.xz`, the image a new card is written from ([installing](guide/install.md)). The **Card image** workflow ([`image.yml`](../.github/workflows/image.yml)) makes it when a release is published: it downloads the release's signed files, checks the signature the way a device does, runs `scripts/build_image.sh` and attaches the image and its `.sha256`. It takes about a quarter of an hour, so a fresh release is without its image for that long. No key is involved: the workflow can't make or change a release, only wrap one.

To make it again for a release, run the workflow by hand with the release's tag (Actions → Card image → Run workflow). The same build runs on the Mac with `scripts/build_image.sh`.

## The signing key

Signed commits say who wrote the code. They say nothing about the built package a device downloads, so the package has its own signature. Anyone who can sign a release can run code on every Helma that trusts the key: the key never goes into the repository or to GitHub.

The key is an ed25519 SSH key with a passphrase, at `~/.config/helma-release/release_key` (another path: `HELMA_RELEASE_KEY`). Make it once:

```sh
mkdir -p ~/.config/helma-release && chmod 700 ~/.config/helma-release
ssh-keygen -t ed25519 -C helma-release -f ~/.config/helma-release/release_key   # choose a passphrase
scripts/make_release.sh --signer    # the line for system/update/release-signers
```

Add the printed line to [`system/update/release-signers`](../system/update/release-signers), commit it, and run `scripts/setup_device.sh` on the device again (below). The line holds only the public key.

`make_release.sh` asks for the passphrase when it signs. After `ssh-add ~/.config/helma-release/release_key` the agent signs instead.

- **Backup**: keep the private key file (`release_key`) and its passphrase in a password manager. Without them no release can be signed for the devices that trust this key.
- **A new Mac**: put `release_key` and `release_key.pub` back in `~/.config/helma-release/` from the backup (`chmod 600 release_key`). Nothing else is needed.
- **A new or second key**: `release-signers` can hold several lines, and a release signed with any of them is accepted. Add the new key's line, and remove a lost or leaked key's line. A device learns about the change only when `setup_device.sh` runs on it again, because the list is on its read-only system. So add a backup key before it is needed. If the only key is lost, devices keep working but take no more updates until they are set up again with a new one.

## What the device does

The device service (user `gpi`) asks GitHub for the newest releases when the Software update screen opens, reads their manifests and offers the one with the highest build that is signed and newer than what runs. On Install it downloads the tarball to `/var/lib/gpi/update/inbox` and starts `gpi-update.service`. It never looks or downloads in the background.

The updater ([`system/update/gpi-update`](../system/update/gpi-update)) runs as root from the read-only system, so neither the service nor a release can change it. It copies the files to a folder only root writes and installs the release only when:

- the manifest's signature is by a key in `/etc/gpi/release-signers` (`ssh-keygen -Y verify`, namespace `helma-release`),
- the tarball has the manifest's size and SHA-256,
- the build is higher than the installed one, so an old signed release can't be put back, and
- the system level the release needs is not above the device's (`/etc/gpi/system-level`).

It then unpacks to `/opt/gpi/releases/`, shares unchanged files with the release before, switches `/opt/gpi/current` in one step and restarts the player. The new release counts as healthy when the service answers with the new version, the UI is connected, and both are still up 20 s later without a restart. If that doesn't happen within two minutes, `current` goes back to the release before and the player restarts again. If the power goes out after the switch, `gpi-update-confirm.service` does the same check at the next boot. The running release and the one before are kept.

While it works the updater writes `/opt/gpi/update/status.json`: `state`, the `version` being installed, the `step` (`copy`, `unpack`, `link`, `restart`, `check`, `rollback`) and `progress`, 0 to 1 over the whole install, weighted by how long each step takes on a Pi Zero 2 W (about 20 s to copy and check, 80 s to unpack and link, 45 s to restart and prove healthy). The service passes it to the UI, which shows it until the install ends and a parent has pressed A on the result. An updater installed before this (it is on the root filesystem, so only a setup replaces it) writes no `step` or `progress`; the UI then shows the install without a bar.

Nothing is installed while the battery is low or the data partition is short of space.

### What an update can't change

A release replaces the UI, the service and the files the units read from `/opt/gpi/current/system` (MPD's and PulseAudio's config, the Soloist download). Everything `scripts/setup_device.sh` installs is on the read-only system and needs that script run again: systemd units, polkit rules, apt packages, the updater and the release keys.

[`system/LEVEL`](../system/LEVEL) counts those changes. Raise it by one in the commit that changes something a new release relies on. A device with a lower level shows "Helma has to be set up from a computer again" instead of installing. To set it up again, copy `scripts/`, `system/`, `config/` and `app/assets/` to `/data/setup` on the device, then:

```sh
sudo gpi-maint sh /data/setup/scripts/setup_device.sh && sudo reboot
```

## Settings on the device

All optional, in `/var/lib/gpi/update.env` ([`config/update.env.example`](../config/update.env.example)):

- `GPI_UPDATE_TOKEN`: while the repository is private, a GitHub token that can only read it (fine-grained, this repository, Contents: read-only). A public repository needs none. The token is sent to GitHub's API only.
- `GPI_UPDATE_PRERELEASE=1`: also take prereleases, to try a release on one device first.
- `GPI_UPDATE_REPO`: another repository than the one in [`system/update/repo`](../system/update/repo).

## Forks

A fork puts its own repository in `system/update/repo` and its own key in `system/update/release-signers`. Its devices then take only its releases, and devices set up from this repository never take a fork's: they don't trust its key.

## Testing a release on a device

Set `GPI_UPDATE_PRERELEASE=1` on the device and publish with `--prerelease`. Install it from the screen and check Settings → Device info for the version. A deliberately broken release (the service exits at start) should end with "didn't start properly" and the old version running. A release whose files were changed after signing, or signed with another key, is refused before anything is unpacked. Delete test releases on GitHub afterwards.
