#!/bin/sh
# Builds Helma's card image; runs as root in a Linux arm64 container
# started by scripts/build_image.sh, which says what is mounted where:
#   /repo     this repository (read-only)
#   /release  a signed release: manifest.json, manifest.json.sig, the tarball
#   /cache    the Raspberry Pi OS image, downloaded once
#   /out      where helma-<version>.img.xz goes
#
# It takes the stock Raspberry Pi OS Lite image, gives it Helma's three
# partitions (boot, root, a small data partition that grows on the device),
# runs scripts/setup_device.sh inside it as on a real device, installs the
# release the way the updater does (signature, size and SHA-256 checked),
# and adds what only an image needs (system/image/).
set -eu
OS_URL=https://downloads.raspberrypi.com/raspios_lite_arm64/images/raspios_lite_arm64-2026-12-05/2026-12-05-raspios-trixie-arm64-lite.img.xz
OS_SHA256=$(cut -d' ' -f1 /repo/tools/image_builder/os.sha256)
ROOT_MIB=5120   # the stock image's root is 2.4 GiB; Helma's packages add about 1 GiB
DATA_MIB=1024   # the release and room to start; helma-firstboot grows it
ADMIN=helma

export DEBIAN_FRONTEND=noninteractive
apt-get update -qq
apt-get install -y -qq --no-install-recommends ca-certificates curl xz-utils fdisk e2fsprogs dosfstools zerofree openssh-client python3 mount util-linux >/dev/null

os=/cache/$(basename "$OS_URL")
if [ ! -f "$os" ]; then
  curl -fsSL -o "$os.part" "$OS_URL"
  mv "$os.part" "$os"
fi
echo "$OS_SHA256  $os" | sha256sum -c -

echo "== the release"
python3 - <<'PY'
import hashlib, json, pathlib, subprocess, sys
r = pathlib.Path("/release")
ok = subprocess.run(["ssh-keygen", "-Y", "verify", "-f", "/repo/system/update/release-signers", "-I", "helma-release",
                     "-n", "helma-release", "-s", str(r / "manifest.json.sig")], stdin=open(r / "manifest.json", "rb"))
if ok.returncode:
    sys.exit("the release isn't signed by a key in system/update/release-signers")
m = json.loads((r / "manifest.json").read_text())
tarball = r / m["artifact"]["name"]
h = hashlib.sha256()
with open(tarball, "rb") as f:
    for chunk in iter(lambda: f.read(1 << 20), b""):
        h.update(chunk)
if tarball.stat().st_size != m["artifact"]["size"] or h.hexdigest() != m["artifact"]["sha256"]:
    sys.exit("the tarball isn't the one the manifest names")
level = int(pathlib.Path("/repo/system/LEVEL").read_text())
if m["system"] > level:
    sys.exit(f"the release needs system level {m['system']}, this checkout sets up {level}")
print(f"release {m['version']} ({m['commit']}), signed, {tarball.stat().st_size} bytes")
PY
field() { python3 -c "import json,sys; m=json.load(open('/release/manifest.json')); print(eval('m'+sys.argv[1]))" "$1"; }
version=$(field "['version']"); build=$(field "['build']"); commit=$(field "['commit']")
tarball=/release/$(field "['artifact']['name']")

echo "== partitions"
img=/tmp/helma.img
xz -dc "$os" > "$img"
# "…img1 : start=       16384, size=     1048576, type=c"
part() { sfdisk -d "$img" | sed -n "s/.*img$1 : start= *\\([0-9]*\\), size= *\\([0-9]*\\).*/\\$2/p"; }
boot_start=$(part 1 1); boot_size=$(part 1 2); root_start=$(part 2 1)
root_size=$((ROOT_MIB * 2048)); data_start=$((root_start + root_size)); data_size=$((DATA_MIB * 2048))
truncate -s $(((data_start + data_size) * 512)) "$img"
echo "$root_start,$root_size" | sfdisk -q --force -N 2 "$img"
echo "$data_start,$data_size,L" | sfdisk -q --force --append "$img"
sfdisk -d "$img"
loop() { losetup -f --show -o $(($1 * 512)) --sizelimit $(($2 * 512)) "$img"; }
boot_dev=$(loop "$boot_start" "$boot_size"); root_dev=$(loop "$root_start" "$root_size"); data_dev=$(loop "$data_start" "$data_size")
e2fsck -fy "$root_dev" >/dev/null || [ $? -le 1 ]
resize2fs "$root_dev" >/dev/null
mkfs.ext4 -q -F -L gpidata -m 1 "$data_dev"

r=/mnt/helma
mkdir -p $r && mount "$root_dev" $r && mount "$boot_dev" $r/boot/firmware && mkdir -p $r/data && mount "$data_dev" $r/data
for d in dev dev/pts proc sys; do mount --bind /$d $r/$d; done
mv $r/etc/resolv.conf $r/etc/resolv.conf.image 2>/dev/null || true
cp /etc/resolv.conf $r/etc/resolv.conf
printf '#!/bin/sh\nexit 101\n' > $r/usr/sbin/policy-rc.d && chmod 755 $r/usr/sbin/policy-rc.d   # apt starts nothing

echo "== setup, as on a device"
chroot $r useradd --create-home --shell /bin/bash --groups sudo "$ADMIN"
chroot $r passwd -l "$ADMIN" >/dev/null
echo "$ADMIN ALL=(ALL) NOPASSWD: ALL" > $r/etc/sudoers.d/010_helma && chmod 440 $r/etc/sudoers.d/010_helma
install -d -o 0 -g 0 $r/data/setup
(cd /repo && tar -cf - scripts system config app/assets) | tar -xf - -C $r/data/setup --no-same-owner
chroot $r env HELMA_IMAGE=1 SUDO_USER="$ADMIN" sh /data/setup/scripts/setup_device.sh
chown -R "$(chroot $r id -u "$ADMIN"):$(chroot $r id -g "$ADMIN")" $r/data/setup

echo "== what only the image needs"
install -m 755 /repo/system/image/helma-firstboot $r/usr/local/sbin/helma-firstboot
install -m 644 /repo/system/image/helma-firstboot.service /repo/system/image/helma-ssh.service $r/etc/systemd/system/
chroot $r systemctl enable helma-firstboot.service helma-ssh.service
# No account is made at the first start, and nothing asks for one.
chroot $r systemctl disable userconfig.service sshswitch.service ssh.service 2>/dev/null || true
# The root never grows (it's read-only and behind an overlay), so the stock
# unit for that only fails. The banner file tells whoever logs in that no user
# was set up yet, which isn't true here.
chroot $r systemctl mask userconfig.service systemd-growfs-root.service >/dev/null
rm -f $r/etc/ssh/sshd_config.d/rename_user.conf
echo helma > $r/etc/hostname
sed -i 's/^127\.0\.1\.1.*/127.0.1.1\thelma/' $r/etc/hosts
grep -q '^127\.0\.1\.1' $r/etc/hosts || printf '127.0.1.1\thelma\n' >> $r/etc/hosts
# One id for the first start of every card; helma-firstboot gives each
# device its own. Without one, systemd would treat every start on the
# read-only root as the first.
rm -f $r/etc/machine-id && echo 4e8f1a6c2b7d4c0f9a3e5d1b7c2f8a60 > $r/etc/machine-id
# The first start must not spread the root over the card.
sed -i -e 's/ resize\b//' -e 's/^resize //' $r/boot/firmware/cmdline.txt
rm -f $r/boot/firmware/user-data $r/boot/firmware/network-config $r/boot/firmware/meta-data

echo "== install the release"
owner=$(stat -c %u:%g $r/data/opt-gpi/releases)
name=$version-$commit-$(date -u +%Y%m%d%H%M%S)
dest=$r/data/opt-gpi/releases/$name
mkdir -p "$dest"
tar -xzf "$tarball" -C "$dest" --no-same-owner
printf 'GPI_RELEASE=%s\nGPI_COMMIT=%s\nGPI_BUILD=%s\n' "$version" "$commit" "$build" > "$dest/release.env"
ln -sfn "releases/$name" $r/data/opt-gpi/current
chown -R -h "$owner" $r/data/opt-gpi

echo "== tidy"
chroot $r apt-get clean
rm -rf $r/var/lib/apt/lists/* $r/var/log/*.log $r/var/log/apt/* $r/root/.bash_history $r/etc/ssh/ssh_host_* $r/usr/sbin/policy-rc.d
rm -f $r/etc/resolv.conf && { [ ! -e $r/etc/resolv.conf.image ] && [ ! -L $r/etc/resolv.conf.image ] || mv $r/etc/resolv.conf.image $r/etc/resolv.conf; }
# Nothing of whoever built it: no telemetry or update settings, no networks.
for f in $r/data/gpi/otel.env $r/data/gpi/update.env; do [ ! -e "$f" ] || { echo "$f is in the image" >&2; exit 1; }; done
[ -z "$(ls -A $r/data/nm-connections 2>/dev/null)" ] || { echo "saved networks are in the image" >&2; exit 1; }
echo "cmdline: $(cat $r/boot/firmware/cmdline.txt)"
df -h $r $r/data | tail -2
sync
for d in sys proc dev/pts dev; do umount $r/$d; done
umount $r/data $r/boot/firmware $r
zerofree "$root_dev"; zerofree "$data_dev"
losetup -d "$boot_dev" "$root_dev" "$data_dev"

out=/out/helma-$(printf '%s' "$version" | tr '+' '-').img
echo "== $out.xz"
xz -T0 -6 -c "$img" > "$out.xz.part" && mv "$out.xz.part" "$out.xz"
(cd /out && sha256sum "$(basename "$out.xz")" > "$(basename "$out.xz").sha256")
ls -la /out
