#!/bin/sh
# Device setup for Helma. Run on the Pi as root from a copy of this
# repo's scripts/, system/, config/ and app/assets/ folders:
#   sudo sh scripts/setup_device.sh
# on a card prepared with scripts/prepare_card.sh, then reboot and install
# the app with scripts/deploy.sh from the Mac. To rerun it later (root is
# read-only then): copy the folders to /data/setup, then
#   sudo gpi-maint sh /data/setup/scripts/setup_device.sh
#
# - partitions: root grown to 8 GB, data partition (ext4, label gpidata,
#   /data) on the rest of the card
# - boot config for the case (display, audio, safe shutdown) from
#   config/config.txt.example
# - packages: OS upgrade, MPD, Python libraries, flutter-pi runtime libraries, overlayroot
# - user `gpi` (no login) runs MPD, the service and the UI
# - on /data, bind-mounted to their usual paths: /var/lib/gpi (library,
#   database, cache), /opt/gpi (releases, owned by the admin user who ran
#   sudo, so deploys need no sudo), the journal, the clock saved by
#   timesyncd, NetworkManager's saved networks (added from Settings) and
#   BlueZ's paired devices
# - NetworkManager: Wi-Fi power saving; the Wi-Fi network set in Raspberry
#   Pi Imager (netplan, on the read-only root) moved to its saved networks,
#   so Settings can forget it
# - Bluetooth: BlueZ (adapter off until Settings turns it on, not
#   discoverable); PulseAudio's Bluetooth module sends audio to headphones
#   and speakers
# - Spotify: PulseAudio for Spotify's own player Soloist, which the device
#   downloads itself once a parent has entered an API key (gpi-pulse,
#   gpi-soloist; docs/poc/spotify.md)
# - systemd units, polkit rules (gpi may power off, manage Wi-Fi and start
#   the updater; sudo group may restart the gpi units), Debian's own MPD
#   disabled
# - updates from Settings: the updater (system/update/gpi-update), the keys
#   it accepts releases from (/etc/gpi/release-signers) and this setup's
#   level (/etc/gpi/system-level, from system/LEVEL: a release that needs a
#   newer one asks for this script to run again); see docs/releases.md
# - quiet boot: kernel messages and login prompt off the panel; cloud-init off
# - boot splash from the initramfs (display driver loaded early)
# - read-only root: overlayroot (writes go to RAM and are gone after a
#   reboot), boot partition mounted read-only; maintenance with gpi-maint
set -eu

[ "$(id -u)" = 0 ] || { echo "run with sudo" >&2; exit 1; }
admin=${SUDO_USER:?run with sudo from the admin account}
here=$(cd "$(dirname "$0")/.." && pwd)
root_size_gib=8
overlay=overlayroot=tmpfs:recurse=0
cmdline=/boot/firmware/cmdline.txt

if findmnt -n -t overlay / >/dev/null; then
  echo "root is read-only: run this inside sudo gpi-maint (see the top of this script)" >&2
  exit 1
fi
# In gpi-maint's chroot nothing is mounted or started; the reboot does that.
# The same when the card image is built (tools/image_builder, HELMA_IMAGE=1):
# there the partitions are made beforehand and /data is mounted.
in_chroot=false
image=${HELMA_IMAGE:+true}; image=${image:-false}
{ $image || systemd-detect-virt -q --chroot; } && in_chroot=true

if findmnt -no OPTIONS /boot/firmware | grep -q '^ro'; then
  mount -o remount,rw /boot/firmware
  trap 'mount -o remount,ro /boot/firmware' EXIT
fi

echo "== partitions"
if $image; then
  mountpoint -q /data || { echo "image build: /data isn't mounted" >&2; exit 1; }
elif blkid -L gpidata >/dev/null; then
  echo "data partition exists: $(blkid -L gpidata)"
else
  rootpart=$(findmnt -no SOURCE /)
  disk=/dev/$(lsblk -no PKNAME "$rootpart")
  sys=/sys/class/block/${rootpart#/dev/}
  [ "$(cat "$sys/partition")" = 2 ] && [ ! -e "${disk}p3" ] || {
    echo "unexpected partitions on $disk (want boot + root only)" >&2; exit 1; }
  start=$(cat "$sys/start")
  size=$(cat "$sys/size")
  want=$((root_size_gib * 1024 * 1024 * 2))   # 512-byte sectors
  disk_size=$(cat "/sys/class/block/${disk#/dev/}/size")
  [ "$size" -le "$want" ] && [ $((start + want + 2097152)) -lt "$disk_size" ] || {
    echo "root already fills the card: re-flash it and run scripts/prepare_card.sh before the first boot" >&2
    exit 1; }
  if [ "$size" -lt "$want" ]; then
    echo "grow root to $root_size_gib GiB"
    echo "$start,$want" | sfdisk --no-reread --no-tell-kernel --force -N 2 "$disk"
    partx -u -n 2 "$disk"
    resize2fs "$rootpart"
  fi
  echo "create the data partition"
  # Explicit start: sfdisk would otherwise use the gap before the boot
  # partition. start + 8 GiB stays 1 MiB aligned.
  echo "$((start + want)),,L" | sfdisk --no-reread --no-tell-kernel --force --append "$disk"
  partx -a -n 3 "$disk"
  udevadm settle
  mkfs.ext4 -q -F -L gpidata -m 1 "${disk}p3"
fi

echo "== boot config (display, audio, safe shutdown)"
config=/boot/firmware/config.txt
if ! grep -q '^dtoverlay=vc4-kms-dpi-generic' "$config"; then
  [ -f "$config.orig" ] || cp "$config" "$config.orig"
  { echo; cat "$here/config/config.txt.example"; } >> "$config"
fi

echo "== packages"
export DEBIAN_FRONTEND=noninteractive
apt-get update -q
apt-get full-upgrade -y -q
apt-get install -y -q --no-install-recommends \
  mpd python3-aiohttp python3-mpd python3-pil python3-evdev \
  libgbm1 libinput10 libxkbcommon0 libegl1 libgles2 libvulkan1 libgl1-mesa-dri \
  libgstreamer1.0-0 libgstreamer-plugins-base1.0-0 fonts-dejavu-core fontconfig \
  overlayroot bluez python3-dbus-fast
systemctl disable --now mpd.service mpd.socket 2>/dev/null || true
# Spotify's player only plays to a sound server. One PulseAudio for it alone
# (gpi-pulse.service), none per login session.
# Its Bluetooth module plays to headphones and speakers (system/pulse/gpi.pa).
apt-get install -y -q --no-install-recommends pulseaudio pulseaudio-module-bluetooth
systemctl --global disable pulseaudio.service pulseaudio.socket 2>/dev/null || true
# cloud-init only applies Raspberry Pi Imager's first-boot settings (already
# done; Wi-Fi stays in NetworkManager) and delays every boot by seconds.
touch /etc/cloud/cloud-init.disabled
# Not needed on the player and slowing the boot: LVM snapshot cleanup,
# disk automount, keyboard/console setup, waiting for the network, and
# background apt/man-db jobs (updates come from us).
for unit in e2scrub_reap.service udisks2.service keyboard-setup.service \
  console-setup.service NetworkManager-wait-online.service \
  apt-daily.timer apt-daily-upgrade.timer man-db.timer; do
  systemctl disable --now "$unit" 2>/dev/null || true
done

echo "== user"
id gpi >/dev/null 2>&1 || useradd --system --home-dir /var/lib/gpi --shell /usr/sbin/nologin gpi
usermod -a -G audio,input,video,render,gpio gpi   # gpio: power switch fallback (switch.py)
usermod -a -G gpi "$admin"   # copy music into /var/lib/gpi/library

echo "== data partition and its bind mounts"
mkdir -p /data
if ! grep -q '^LABEL=gpidata' /etc/fstab; then
  cat >> /etc/fstab <<'EOF'
# Helma: data partition, and the writable paths kept on it
LABEL=gpidata   /data                      ext4  defaults,noatime  0  2
/data/gpi       /var/lib/gpi               none  bind  0  0
/data/opt-gpi   /opt/gpi                   none  bind  0  0
/data/journal   /var/log/journal           none  bind  0  0
/data/timesync  /var/lib/systemd/timesync  none  bind  0  0
EOF
fi
grep -q '^/data/nm-connections' /etc/fstab ||
  echo '/data/nm-connections /etc/NetworkManager/system-connections none bind 0 0' >> /etc/fstab
grep -q '^/data/bluetooth' /etc/fstab ||
  echo '/data/bluetooth /var/lib/bluetooth none bind 0 0' >> /etc/fstab
# Boot partition read-only (gpi-maint remounts it).
sed -i -E 's|^(\S+\s+/boot/firmware\s+vfat\s+)defaults(\s)|\1defaults,ro\2|' /etc/fstab
$in_chroot || { systemctl daemon-reload; mountpoint -q /data || mount /data; }
mountpoint -q /data || { echo "/data not mounted" >&2; exit 1; }

# persist <path> <name> <owner:group> <mode>: keep <path> on /data/<name>,
# copying what's there on the first run.
persist() {
  if [ ! -d "/data/$2" ] && [ -d "$1" ] && ! mountpoint -q "$1"; then
    cp -a "$1" "/data/$2"
  fi
  install -d -o "${3%:*}" -g "${3#*:}" -m "$4" "/data/$2"
  mkdir -p "$1"
  $in_chroot || mountpoint -q "$1" || mount "$1"
}
persist /var/lib/gpi gpi gpi:gpi 2775
install -d -o gpi -g gpi -m 2775 /data/gpi/library /data/gpi/cache
persist /opt/gpi opt-gpi "$admin:$admin" 755
install -d -o "$admin" -g "$admin" -m 755 /data/opt-gpi/releases
persist /var/log/journal journal root:systemd-journal 2755
persist /var/lib/systemd/timesync timesync systemd-timesync:systemd-timesync 755
persist /etc/NetworkManager/system-connections nm-connections root:root 700
persist /var/lib/bluetooth bluetooth root:root 700
install -d -o "$admin" -g "$admin" -m 755 /data/setup   # for later reruns
install -d /etc/systemd/journald.conf.d /etc/rpi/swap.conf.d
install -m 644 "$here/system/journald-gpi.conf" /etc/systemd/journald.conf.d/90-gpi.conf
install -m 644 "$here/system/swap-gpi.conf" /etc/rpi/swap.conf.d/gpi.conf
$in_chroot || systemd-tmpfiles --create --prefix /var/log/journal

echo "== NetworkManager"
install -m 644 "$here/system/networkmanager/gpi.conf" /etc/NetworkManager/conf.d/90-gpi.conf
# Imager's Wi-Fi comes from netplan (/etc/netplan/90-NM-<uuid>.yaml, read
# at boot into /run). Saved there it could be neither forgotten nor kept
# changed (the root is read-only), so it moves to NetworkManager's own
# saved networks on /data, named after the network. Its netplan file is
# kept in /data/setup/netplan-moved.
for f in /run/NetworkManager/system-connections/netplan-*.nmconnection; do
  [ -f "$f" ] && grep -q '^type=wifi' "$f" || continue
  uuid=$(sed -n 's/^uuid=//p' "$f")
  ssid=$(sed -n '/^\[wifi\]/,/^\[/s/^ssid=//p' "$f")
  name=$(printf '%s' "$ssid" | tr -c 'A-Za-z0-9._-' '_')
  sed "s/^id=.*/id=$(printf '%s' "$ssid" | sed 's/[\/&]/\\&/g')/" "$f" > "/data/nm-connections/$name.nmconnection"
  chmod 600 "/data/nm-connections/$name.nmconnection"
  install -d -m 700 /data/setup/netplan-moved
  mv "/etc/netplan/90-NM-$uuid.yaml" /data/setup/netplan-moved/ 2>/dev/null || true
  echo "moved Wi-Fi network $uuid from netplan"
done

echo "== Bluetooth"
[ -f /etc/bluetooth/main.conf.orig ] || cp /etc/bluetooth/main.conf /etc/bluetooth/main.conf.orig
install -m 644 "$here/system/bluetooth/main.conf" /etc/bluetooth/main.conf
systemctl enable bluetooth.service
# The image saves Bluetooth soft-blocked (systemd-rfkill restores it at boot,
# and on the read-only root its saved state never changes). Settings powers
# the adapter on and off through BlueZ instead.
for f in /var/lib/systemd/rfkill/*:bluetooth; do
  [ -f "$f" ] && echo 0 > "$f"
done

echo "== systemd and polkit"
install -m 644 "$here"/system/systemd/gpi-*.service /etc/systemd/system/
install -m 644 "$here"/system/polkit/50-gpi.rules /etc/polkit-1/rules.d/
install -m 755 "$here/system/gpi-maint" /usr/local/sbin/gpi-maint
# Updates from Settings. The updater and the keys it trusts are on the
# read-only root, where neither the service nor a release can change them.
install -m 755 "$here/system/update/gpi-update" /usr/local/sbin/gpi-update
install -d /etc/gpi
install -m 644 "$here/system/update/release-signers" /etc/gpi/release-signers
grep -q '^helma-release ' /etc/gpi/release-signers ||
  echo "note: no key in system/update/release-signers, so no update will be installed (docs/releases.md)"
$in_chroot || systemctl daemon-reload
systemctl enable gpi-mpd.service gpi-service.service gpi-ui.service gpi-powerlog.service \
  gpi-pulse.service gpi-soloist.service gpi-update-confirm.service
systemctl disable getty@tty1.service

echo "== quiet boot"
if ! grep -q 'logo.nologo' "$cmdline"; then
  cp "$cmdline" "$cmdline.before-gpi"
  sed -i -e 's/console=tty1/console=tty3/' \
    -e 's/$/ quiet loglevel=3 logo.nologo vt.global_cursor_default=0/' "$cmdline"
fi

echo "== boot splash (initramfs)"
# The display driver and app/assets/splash/*.png go into the initramfs, so
# the panel shows the last look's splash seconds before the app starts. The first run keeps
# the original initramfs as initramfs8.before-gpi on the boot partition: to
# undo from another computer, copy it back over initramfs8 (and delete
# `overlayroot=...` from cmdline.txt, which needs the new initramfs).
install -d /etc/gpi/splash
rm -f /etc/gpi/splash.png   # before the splash per look
install -m 644 "$here"/app/assets/splash/*.png /etc/gpi/splash/
install -m 755 "$here/system/initramfs/hooks/gpi-splash" /etc/initramfs-tools/hooks/
install -m 755 "$here/system/initramfs/scripts/init-top/gpi-splash" /etc/initramfs-tools/scripts/init-top/
[ -f /boot/firmware/initramfs8.before-gpi ] || cp /boot/firmware/initramfs8 /boot/firmware/initramfs8.before-gpi
update-initramfs -u

echo "== read-only root (overlayroot)"
# Last, so a failed run above leaves a writable root to fix it from. The
# level too: it says that all of the above is in place.
install -m 644 "$here/system/LEVEL" /etc/gpi/system-level
grep -q 'overlayroot=' "$cmdline" || sed -i "s/^/$overlay /" "$cmdline"
sync

echo "done. Reboot; then scripts/deploy.sh from the Mac."
