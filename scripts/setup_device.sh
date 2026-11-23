#!/bin/sh
# One-time (re-runnable) device setup for the GPi player. Run on the Pi as root
# from a copy of this repo's scripts/, system/ and app/assets/ folders:
#   sudo sh scripts/setup_device.sh
# Then install the app with scripts/deploy.sh from the Mac.
#
# - packages: MPD, Python libraries, flutter-pi runtime libraries
# - user `gpi` (no login) runs MPD, the service and the UI
# - /opt/gpi/releases/<version> + /opt/gpi/current (owned by the admin user
#   who ran sudo, so deploys need no sudo); data in /var/lib/gpi
# - systemd units, polkit rules (gpi may power off; sudo group may restart
#   the gpi units), Debian's own MPD disabled
# - quiet boot: kernel messages and login prompt off the panel; cloud-init off
# - boot splash from the initramfs (display driver loaded early)
set -eu

[ "$(id -u)" = 0 ] || { echo "run with sudo" >&2; exit 1; }
admin=${SUDO_USER:?run with sudo from the admin account}
here=$(cd "$(dirname "$0")/.." && pwd)

echo "== packages"
DEBIAN_FRONTEND=noninteractive apt-get install -y -q --no-install-recommends \
  mpd python3-aiohttp python3-mpd python3-pil python3-evdev \
  libgbm1 libinput10 libxkbcommon0 libegl1 libgles2 libvulkan1 libgl1-mesa-dri \
  libgstreamer1.0-0 libgstreamer-plugins-base1.0-0 fonts-dejavu-core fontconfig
systemctl disable --now mpd.service mpd.socket 2>/dev/null || true
# cloud-init only applies Raspberry Pi Imager's first-boot settings (already
# done; Wi-Fi stays in NetworkManager) and delays every boot by seconds.
touch /etc/cloud/cloud-init.disabled
# Not needed on the player and slowing the boot: LVM snapshot cleanup,
# disk automount, keyboard/console setup, waiting for the network, and
# background apt/man-db jobs (updates come from us). Bluetooth stays off
# until Settings uses it (stage 4).
for unit in e2scrub_reap.service udisks2.service keyboard-setup.service \
  console-setup.service NetworkManager-wait-online.service bluetooth.service \
  apt-daily.timer apt-daily-upgrade.timer man-db.timer; do
  systemctl disable --now "$unit" 2>/dev/null || true
done

echo "== user and folders"
id gpi >/dev/null 2>&1 || useradd --system --home-dir /var/lib/gpi --shell /usr/sbin/nologin gpi
usermod -a -G audio,input,video,render gpi
usermod -a -G gpi "$admin"   # copy music into /var/lib/gpi/library
install -d -o gpi -g gpi -m 2775 /var/lib/gpi /var/lib/gpi/library /var/lib/gpi/cache
install -d -o "$admin" -g "$admin" -m 755 /opt/gpi /opt/gpi/releases

echo "== systemd and polkit"
install -m 644 "$here"/system/systemd/gpi-*.service /etc/systemd/system/
install -m 644 "$here"/system/polkit/50-gpi.rules /etc/polkit-1/rules.d/
systemctl daemon-reload
systemctl enable gpi-mpd.service gpi-service.service gpi-ui.service
systemctl disable getty@tty1.service

echo "== quiet boot"
cmdline=/boot/firmware/cmdline.txt
if ! grep -q 'logo.nologo' "$cmdline"; then
  cp "$cmdline" "$cmdline.before-gpi"
  sed -i -e 's/console=tty1/console=tty3/' \
    -e 's/$/ quiet loglevel=3 logo.nologo vt.global_cursor_default=0/' "$cmdline"
fi

echo "== boot splash (initramfs)"
# The display driver and app/assets/splash.png go into the initramfs, so the
# panel shows the splash seconds before the app starts. The first run keeps
# the original initramfs as initramfs8.before-gpi on the boot partition: to
# undo from another computer, copy it back over initramfs8.
install -d /etc/gpi
install -m 644 "$here/app/assets/splash.png" /etc/gpi/splash.png
install -m 755 "$here/system/initramfs/hooks/gpi-splash" /etc/initramfs-tools/hooks/
install -m 755 "$here/system/initramfs/scripts/init-top/gpi-splash" /etc/initramfs-tools/scripts/init-top/
[ -f /boot/firmware/initramfs8.before-gpi ] || cp /boot/firmware/initramfs8 /boot/firmware/initramfs8.before-gpi
update-initramfs -u

echo "done. Next: scripts/deploy.sh from the Mac, then reboot."
