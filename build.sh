#!/usr/bin/env bash
# Vantix build script, by Udhayakumar
# Builds a bootable, installable live ISO: Ubuntu 24.04 base + XFCE styled like Windows.
# Run on Ubuntu 24.04 (or a VM with it) as root:   sudo ./build.sh
# Output: out/vantix-<version>-amd64.iso  (boots on BIOS and UEFI, including Secure Boot)
set -euo pipefail

OS_NAME="Vantix"
OS_ID="vantix"
OS_VERSION="1.0"
OS_AUTHOR="Udhayakumar"
UBUNTU_SUITE="noble"
MIRROR="http://archive.ubuntu.com/ubuntu"

HERE="$(cd "$(dirname "$0")" && pwd)"
WORK="${WORK:-$HERE/work}"
CHROOT="$WORK/chroot"
ISO_DIR="$WORK/iso"
OUT="$HERE/out"
ISO="$OUT/${OS_ID}-${OS_VERSION}-amd64.iso"

log() { printf '\n\033[1;36m==> %s\033[0m\n' "$*"; }

[ "$(id -u)" -eq 0 ] || { echo "Run as root: sudo $0"; exit 1; }

log "Installing build tools on this machine"
export DEBIAN_FRONTEND=noninteractive
apt-get update -qq
apt-get install -y -qq debootstrap xorriso squashfs-tools grub-pc-bin \
  grub-efi-amd64-bin grub-common mtools dosfstools curl >/dev/null

mkdir -p "$WORK" "$OUT"

# ---------------------------------------------------------------- base system
if [ ! -x "$CHROOT/bin/bash" ]; then
  log "Bootstrapping Ubuntu $UBUNTU_SUITE base"
  debootstrap --variant=minbase --arch=amd64 "$UBUNTU_SUITE" "$CHROOT" "$MIRROR"
fi

mount_chroot() {
  for d in dev dev/pts proc sys run; do
    mountpoint -q "$CHROOT/$d" || mount --bind "/$d" "$CHROOT/$d"
  done
}
umount_chroot() {
  for d in run sys proc dev/pts dev; do
    mountpoint -q "$CHROOT/$d" && umount -l "$CHROOT/$d" || true
  done
}
trap umount_chroot EXIT
in_chroot() { chroot "$CHROOT" /usr/bin/env -i HOME=/root PATH=/usr/sbin:/usr/bin:/sbin:/bin \
  DEBIAN_FRONTEND=noninteractive LANG=C.UTF-8 "$@"; }

mount_chroot

cat > "$CHROOT/etc/apt/sources.list" <<EOF
deb $MIRROR $UBUNTU_SUITE main restricted universe multiverse
deb $MIRROR $UBUNTU_SUITE-updates main restricted universe multiverse
deb http://security.ubuntu.com/ubuntu $UBUNTU_SUITE-security main restricted universe multiverse
EOF
cp /etc/resolv.conf "$CHROOT/etc/resolv.conf" 2>/dev/null || true
# Stop services from starting inside the build chroot
printf '#!/bin/sh\nexit 101\n' > "$CHROOT/usr/sbin/policy-rc.d"; chmod +x "$CHROOT/usr/sbin/policy-rc.d"
# Never pull in snaps (keeps it light; Firefox comes from Mozilla's repository instead)
mkdir -p "$CHROOT/etc/apt/preferences.d"
printf 'Package: snapd\nPin: release a=*\nPin-Priority: -10\n' > "$CHROOT/etc/apt/preferences.d/no-snap"
# 32-bit support, needed by Wine for most Windows programs
in_chroot dpkg --add-architecture i386

# ---------------------------------------------------------------- packages
log "Installing packages (this is the slow part)"
in_chroot apt-get update -qq
in_chroot apt-get install -y -qq --no-install-recommends ca-certificates

# Firefox from Mozilla's official repository (a normal .deb, not the Ubuntu snap).
# SKIP_FIREFOX=1 uses GNOME Web instead, for building where Mozilla's server is unreachable.
if [ "${SKIP_FIREFOX:-0}" = 1 ]; then
  BROWSER_PKG="epiphany-browser"
else
  install -d -m 0755 "$CHROOT/etc/apt/keyrings"
  curl -fsSL https://packages.mozilla.org/apt/repo-signing-key.gpg \
    -o "$CHROOT/etc/apt/keyrings/packages.mozilla.org.asc"
  echo "deb [signed-by=/etc/apt/keyrings/packages.mozilla.org.asc] https://packages.mozilla.org/apt mozilla main" \
    > "$CHROOT/etc/apt/sources.list.d/mozilla.list"
  printf 'Package: *\nPin: origin packages.mozilla.org\nPin-Priority: 1000\n' \
    > "$CHROOT/etc/apt/preferences.d/mozilla"
  in_chroot apt-get update -qq
  BROWSER_PKG="firefox"
fi

PKGS=$(grep -vE '^\s*(#|$)' "$HERE/packages.list" | tr '\n' ' ')
in_chroot apt-get install -y -qq --no-install-recommends $PKGS $BROWSER_PKG
in_chroot apt-get -y -qq full-upgrade

# ---------------------------------------------------------------- customize
log "Applying $OS_NAME look and branding"
cp -a "$HERE/overlay/." "$CHROOT/"
cp "$HERE/customize.sh" "$CHROOT/tmp/customize.sh"
in_chroot env OS_NAME="$OS_NAME" OS_ID="$OS_ID" OS_VERSION="$OS_VERSION" OS_AUTHOR="$OS_AUTHOR" \
  bash /tmp/customize.sh
rm -f "$CHROOT/tmp/customize.sh"

# ---------------------------------------------------------------- cleanup
log "Cleaning up"
in_chroot apt-get clean
rm -rf "$CHROOT"/var/lib/apt/lists/* "$CHROOT"/tmp/* "$CHROOT"/var/tmp/* \
       "$CHROOT/usr/sbin/policy-rc.d" "$CHROOT/etc/resolv.conf"
: > "$CHROOT/etc/machine-id"
umount_chroot

# ---------------------------------------------------------------- ISO
log "Building squashfs"
rm -rf "$ISO_DIR"; mkdir -p "$ISO_DIR/live" "$ISO_DIR/boot/grub/i386-pc" "$ISO_DIR/EFI/boot" "$ISO_DIR/.disk"
cp "$(ls -1 "$CHROOT"/boot/vmlinuz-* | sort -V | tail -1)"    "$ISO_DIR/live/vmlinuz"
cp "$(ls -1 "$CHROOT"/boot/initrd.img-* | sort -V | tail -1)" "$ISO_DIR/live/initrd.img"
mksquashfs "$CHROOT" "$ISO_DIR/live/filesystem.squashfs" -comp xz -Xbcj x86 -b 1M -noappend -quiet
echo "$OS_NAME $OS_VERSION amd64 by $OS_AUTHOR" > "$ISO_DIR/.disk/info"

log "Building boot loaders (BIOS + UEFI with Secure Boot)"
BOOTARGS="boot=live components username=$OS_ID user-fullname=$OS_NAME hostname=$OS_ID locales=en_US.UTF-8 quiet splash"
cat > "$ISO_DIR/boot/grub/grub.cfg" <<EOF
set timeout=5
set default=0
if [ "\${grub_platform}" = "pc" ]; then insmod all_video; fi
set gfxpayload=keep
set menu_color_normal=light-cyan/black
set menu_color_highlight=black/light-cyan
set color_normal=light-gray/black

# Already installed? Then start the installed system by default (like Windows Setup's
# "press any key to boot from CD"), so a forgotten ISO doesn't boot the live session again.
if [ "\${grub_platform}" = "pc" ]; then insmod part_gpt; insmod part_msdos; insmod ext2; insmod btrfs; fi
if search --no-floppy --file --set=installed /etc/${OS_ID}-installed; then
  set timeout=8
  menuentry "Start $OS_NAME (installed on this computer)" {
    set root=\$installed
    configfile /boot/grub/grub.cfg
  }
elif search --no-floppy --file --set=installed /@/etc/${OS_ID}-installed; then
  # btrfs installs keep the system in the "@" subvolume
  set timeout=8
  menuentry "Start $OS_NAME (installed on this computer)" {
    set root=\$installed
    configfile /@/boot/grub/grub.cfg
  }
fi

menuentry "Try or install $OS_NAME $OS_VERSION" {
  linux /live/vmlinuz $BOOTARGS
  initrd /live/initrd.img
}
menuentry "$OS_NAME (safe graphics)" {
  linux /live/vmlinuz $BOOTARGS nomodeset
  initrd /live/initrd.img
}
if [ "\${grub_platform}" = "pc" ]; then
menuentry "Boot from first hard disk" {
  set root=(hd0)
  chainloader +1
}
fi
if [ "\${grub_platform}" = "efi" ]; then
menuentry "UEFI firmware settings" {
  fwsetup
}
fi
EOF

# BIOS: GRUB El Torito image + modules
cp /usr/lib/grub/i386-pc/*.mod /usr/lib/grub/i386-pc/*.lst "$ISO_DIR/boot/grub/i386-pc/"
grub-mkimage -O i386-pc-eltorito -p /boot/grub -o "$ISO_DIR/boot/grub/i386-pc/eltorito.img" \
  biosdisk iso9660 part_msdos part_gpt normal search search_fs_file configfile linux echo test \
  all_video gfxterm chain ext2

# UEFI: Microsoft-signed shim -> Canonical-signed GRUB -> Canonical-signed kernel (Secure Boot safe)
cp "$CHROOT/usr/lib/shim/shimx64.efi.signed.latest" "$ISO_DIR/EFI/boot/bootx64.efi"
cp "$CHROOT/usr/lib/shim/mmx64.efi"                 "$ISO_DIR/EFI/boot/mmx64.efi"
cp "$CHROOT/usr/lib/grub/x86_64-efi-signed/gcdx64.efi.signed" "$ISO_DIR/EFI/boot/grubx64.efi"
EFI_IMG="$WORK/efiboot.img"
rm -f "$EFI_IMG"; mkfs.vfat -C -n VANTIX_EFI "$EFI_IMG" 10240 >/dev/null
mmd -i "$EFI_IMG" ::/EFI ::/EFI/boot
mcopy -i "$EFI_IMG" "$ISO_DIR"/EFI/boot/*.efi ::/EFI/boot/

log "Building ISO"
rm -f "$ISO"
xorriso -as mkisofs -r -J -joliet-long -V "VANTIX" -o "$ISO" \
  --grub2-mbr /usr/lib/grub/i386-pc/boot_hybrid.img \
  -partition_offset 16 --mbr-force-bootable \
  -append_partition 2 28732ac11ff8d211ba4b00a0c93ec93b "$EFI_IMG" \
  -appended_part_as_gpt -iso_mbr_part_type a2a0d0ebe5b9334487c068b6b72699c7 \
  -c /boot.catalog \
  -b /boot/grub/i386-pc/eltorito.img -no-emul-boot -boot-load-size 4 -boot-info-table --grub2-boot-info \
  -eltorito-alt-boot -e '--interval:appended_partition_2:::' -no-emul-boot \
  "$ISO_DIR" 2>&1 | grep -vE '^xorriso : (UPDATE|NOTE)' || true
[ -s "$ISO" ] || { echo "ISO was not created"; exit 1; }
log "Done: $ISO ($(du -h "$ISO" | cut -f1))"
