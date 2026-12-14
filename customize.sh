#!/usr/bin/env bash
# Runs inside the chroot. Applies Vantix branding, theme, defaults and installer tweaks.
set -euo pipefail
: "${OS_NAME:=Vantix}" "${OS_ID:=vantix}" "${OS_VERSION:=1.0}" "${OS_AUTHOR:=Udhayakumar}"
SHARE=/usr/share/vantix

# ---- Locale
sed -i 's/^# *en_US.UTF-8/en_US.UTF-8/' /etc/locale.gen 2>/dev/null || true
grep -q '^en_US.UTF-8' /etc/locale.gen 2>/dev/null || echo 'en_US.UTF-8 UTF-8' >> /etc/locale.gen
locale-gen >/dev/null
echo 'LANG=en_US.UTF-8' > /etc/default/locale

# ---- OS identity (diverted so Ubuntu updates don't overwrite it)
dpkg-divert --quiet --local --no-rename --add /usr/lib/os-release
cat > /usr/lib/os-release <<EOF
PRETTY_NAME="$OS_NAME $OS_VERSION"
NAME="$OS_NAME"
VERSION_ID="$OS_VERSION"
VERSION="$OS_VERSION"
VERSION_CODENAME=noble
ID=$OS_ID
ID_LIKE="ubuntu debian"
UBUNTU_CODENAME=noble
HOME_URL="https://github.com/udhaydevlab/vantix-os"
LOGO=vantix-logo
VANTIX_AUTHOR="$OS_AUTHOR"
EOF
ln -sf ../usr/lib/os-release /etc/os-release
echo "$OS_ID" > /etc/hostname
cat > /etc/lsb-release <<EOF
DISTRIB_ID=$OS_NAME
DISTRIB_RELEASE=$OS_VERSION
DISTRIB_CODENAME=noble
DISTRIB_DESCRIPTION="$OS_NAME $OS_VERSION"
EOF
# Terminal login message: drop Ubuntu's help links
chmod -x /etc/update-motd.d/10-help-text /etc/update-motd.d/50-motd-news 2>/dev/null || true
cat > /etc/issue <<EOF
$OS_NAME $OS_VERSION by $OS_AUTHOR \\n \\l

EOF

# ---- Logo as an icon everywhere
mkdir -p /usr/share/icons/hicolor/scalable/apps
cp $SHARE/logo.svg /usr/share/icons/hicolor/scalable/apps/vantix-logo.svg
for s in 32 48 64 128 256; do
  d=/usr/share/icons/hicolor/${s}x${s}/apps; mkdir -p "$d"
  rsvg-convert -w $s -h $s $SHARE/logo.svg -o "$d/vantix-logo.png"
done
rsvg-convert -w 256 -h 256 $SHARE/logo.svg -o $SHARE/logo.png
gtk-update-icon-cache -q -f /usr/share/icons/hicolor 2>/dev/null || true

# ---- Wallpaper: replace XFCE's default backdrop with ours
f=/usr/share/backgrounds/xfce/xfce-shapes.svg
dpkg-divert --quiet --local --rename --add "$f"
cp $SHARE/wallpaper.svg "$f"

# ---- Theme: Arc recolored to Vantix cyan, light ("Vantix") and dark ("Vantix-Dark")
ACCENT="#1ec8d8"; ACCENT_RGB="30, 200, 216"
make_theme() {   # make_theme <source theme> <new name> <main css>
  local src=/usr/share/themes/$1 dst=/usr/share/themes/$2 css=$3 g r rel
  rm -rf "$dst"; cp -a "$src" "$dst"
  g="$dst/gtk-3.0/gtk.gresource"
  for r in $(gresource list "$g"); do
    rel=${r#/org/gnome/arc-theme/}
    mkdir -p "$dst/gtk-3.0/$(dirname "$rel")"
    gresource extract "$g" "$r" > "$dst/gtk-3.0/$rel"
  done
  rm -f "$g" "$dst/gtk-3.0/gtk-dark.css"
  sed -i "s/#5294e2/$ACCENT/Ig; s/82, 148, 226/$ACCENT_RGB/g" "$dst"/gtk-3.0/*.css
  echo "@import url(\"$css\");" > "$dst/gtk-3.0/gtk.css"
  [ "$css" = gtk-main.css ] && echo '@import url("gtk-main-dark.css");' > "$dst/gtk-3.0/gtk-dark.css"
  sed -i "s/^Name=.*/Name=$2/; s/^GtkTheme=.*/GtkTheme=$2/; s/^MetacityTheme=.*/MetacityTheme=$2/; s/^IconTheme=.*/IconTheme=Papirus/" "$dst/index.theme"
  # GTK 2 apps: recolor the accent in the rc files too
  [ -d "$dst/gtk-2.0" ] && sed -i "s/#5294e2/$ACCENT/Ig" "$dst"/gtk-2.0/gtkrc 2>/dev/null || true
}
make_theme Arc      Vantix      gtk-main.css
make_theme Arc-Dark Vantix-Dark gtk-main-dark.css
# Libadwaita apps (Software Center) follow the system dark preference
mkdir -p /etc/dconf/db/local.d /etc/dconf/profile
printf 'user-db:user\nsystem-db:local\n' > /etc/dconf/profile/user
printf "[org/gnome/desktop/interface]\ncolor-scheme='prefer-dark'\ngtk-theme='Vantix-Dark'\nicon-theme='Papirus-Dark'\naccent-color='teal'\n" \
  > /etc/dconf/db/local.d/00-vantix
dconf update 2>/dev/null || true

# Folder icons in Vantix cyan (Papirus ships every color; repoint blue -> cyan)
for d in /usr/share/icons/Papirus/*/places; do
  [ -d "$d" ] && [ ! -L "$d" ] || continue
  find "$d" -maxdepth 1 -type l | while read -r link; do
    tgt=$(readlink "$link")
    case "$tgt" in *-blue*) new=${tgt/-blue/-cyan}; [ -e "$d/$new" ] && ln -sf "$new" "$link" ;; esac
  done
done
gtk-update-icon-cache -q -f /usr/share/icons/Papirus 2>/dev/null || true
gtk-update-icon-cache -q -f /usr/share/icons/Papirus-Dark 2>/dev/null || true

# ---- Pinned taskbar apps (Files, Browser, Terminal) + dark/light switch
P=/etc/skel/.config/xfce4/panel
mkdir -p $P/launcher-9 $P/launcher-10 $P/launcher-11 $P/launcher-14
if [ -f /usr/share/applications/firefox.desktop ]; then
  BROWSER_DESKTOP=firefox.desktop; BROWSER_HELPER=firefox
else
  BROWSER_DESKTOP=org.gnome.Epiphany.desktop; BROWSER_HELPER=epiphany
  sed -i 's/"firefox.desktop"/"org.gnome.Epiphany.desktop"/' /etc/skel/.config/xfce4/xfconf/xfce-perchannel-xml/xfce4-panel.xml
fi
cp /usr/share/applications/thunar.desktop               $P/launcher-9/thunar.desktop
cp /usr/share/applications/$BROWSER_DESKTOP             $P/launcher-10/browser.desktop
cp /usr/share/applications/xfce4-terminal.desktop       $P/launcher-11/terminal.desktop
cp /usr/share/applications/vantix-theme-toggle.desktop    $P/launcher-14/theme-toggle.desktop
# Windows-style pinned apps: click focuses the open window instead of opening another
/usr/libexec/vantix/smart-launchers $P

# ---- Default apps
mkdir -p /etc/xdg/xfce4
cat > /etc/xdg/xfce4/helpers.rc <<EOF
WebBrowser=$BROWSER_HELPER
FileManager=thunar
TerminalEmulator=xfce4-terminal
EOF
xdg-mime default $BROWSER_DESKTOP x-scheme-handler/http x-scheme-handler/https text/html 2>/dev/null || true
xdg-mime default atril.desktop application/pdf 2>/dev/null || true
cat > /usr/share/applications/mimeapps.list <<EOF
[Default Applications]
x-scheme-handler/http=$BROWSER_DESKTOP
x-scheme-handler/https=$BROWSER_DESKTOP
text/html=$BROWSER_DESKTOP
application/pdf=atril.desktop
application/x-ms-dos-executable=wine.desktop
application/x-msi=wine.desktop
application/x-msdownload=wine.desktop
application/vnd.microsoft.portable-executable=wine.desktop
EOF

update-desktop-database -q /usr/share/applications 2>/dev/null || true

# ---- Services: Bluetooth, printing, zram (compressed memory)
systemctl enable bluetooth cups zramswap 2>/dev/null || true

# ---- Ghost session (RAM-only account wiped at logout) + Carry-anywhere (new-computer check)
# The Ghost account is created on the first boot of an INSTALLED system, never in the ISO:
# any account with UID 1000+ in the ISO makes live-config skip creating the live user,
# so the live session would stop at a login screen.
systemctl enable vantix-ghost-setup.service vantix-machine-check.service

# ---- Flatpak / Flathub repository (for Software Center)
if command -v flatpak >/dev/null; then
  flatpak remote-add --if-not-exists flathub https://dl.flathub.org/repo/flathub.flatpakrepo 2>/dev/null || true
fi

# ---- Night Light schedule text
sed -i "s/^; .*/; $OS_NAME default Night Light schedule (no location service needed)/" /etc/skel/.config/redshift.conf

# ---- Login screen
mkdir -p /etc/lightdm/lightdm.conf.d
cat > /etc/lightdm/lightdm-gtk-greeter.conf <<EOF
[greeter]
background=$SHARE/wallpaper.svg
theme-name=Vantix-Dark
icon-theme-name=Papirus-Dark
font-name=Noto Sans 11
default-user-image=$SHARE/logo.svg
indicators=~host;~spacer;~clock;~spacer;~session;~a11y;~power
clock-format=%H:%M   %a %d %b
EOF
cat > /etc/lightdm/lightdm.conf.d/50-vantix.conf <<EOF
[Seat:*]
greeter-session=lightdm-gtk-greeter
user-session=xfce
EOF

# ---- Boot animation (Plymouth)
T=/usr/share/plymouth/themes/vantix
rsvg-convert -w 160 -h 160 $SHARE/boot-logo.svg   -o $T/logo.png
rsvg-convert -w 20  -h 10  $SHARE/boot-cursor.svg -o $T/cursor.png
update-alternatives --install /usr/share/plymouth/themes/default.plymouth default.plymouth $T/vantix.plymouth 200 >/dev/null
update-alternatives --set default.plymouth $T/vantix.plymouth >/dev/null

# ---- Installer (Calamares) branding + Ubuntu fixes
if [ -d /etc/calamares ]; then
  B=/etc/calamares/branding/$OS_ID
  mkdir -p "$B"
  cp $SHARE/logo.png "$B/logo.png"
  cat > "$B/show.qml" <<EOF
import QtQuick 2.0
import calamares.slideshow 1.0
Presentation {
  id: presentation
  Timer { interval: 8000; running: presentation.activatedInCalamares; repeat: true; onTriggered: presentation.goToNextSlide() }
  Slide {
    Rectangle { anchors.fill: parent; color: "#0b1219" }
    Image { source: "logo.png"; width: 128; height: 128; anchors.horizontalCenter: parent.horizontalCenter; y: parent.height * 0.2 }
    Text { text: "Installing $OS_NAME"; color: "white"; font.pixelSize: 26; anchors.horizontalCenter: parent.horizontalCenter; y: parent.height * 0.58 }
    Text { text: "Lightweight Linux. Familiar desktop. By $OS_AUTHOR."; color: "#1ec8d8"; font.pixelSize: 16; anchors.horizontalCenter: parent.horizontalCenter; y: parent.height * 0.58 + 42 }
  }
}
EOF
  cat > "$B/branding.desc" <<EOF
---
componentName:  $OS_ID
welcomeStyleCalamares: false
welcomeExpandingLogo: true
windowExpanding: normal
windowSize: 900px,620px
windowPlacement: center
sidebar: widget
navigation: widget
strings:
    productName:         "$OS_NAME"
    shortProductName:    "$OS_NAME"
    version:             "$OS_VERSION"
    shortVersion:        "$OS_VERSION"
    versionedName:       "$OS_NAME $OS_VERSION"
    shortVersionedName:  "$OS_NAME $OS_VERSION"
    bootloaderEntryName: "$OS_NAME"
    productUrl:          "https://github.com/udhaydevlab/vantix-os"
    supportUrl:          "https://github.com/udhaydevlab/vantix-os/issues"
    knownIssuesUrl:      ""
    releaseNotesUrl:     ""
images:
    productLogo:         "logo.png"
    productIcon:         "logo.png"
    productWelcome:      "logo.png"
slideshow:               "show.qml"
slideshowAPI:            2
style:
   SidebarBackground:        "#0d0f14"
   SidebarText:              "#ffffff"
   SidebarTextCurrent:       "#1ec8d8"
   SidebarBackgroundCurrent: "#1a2028"
EOF
  sed -i "s/^branding:.*/branding: $OS_ID/" /etc/calamares/settings.conf
  # Ubuntu's Secure Boot-signed GRUB looks for its files in EFI/ubuntu (Linux Mint does the same)
  C=/etc/calamares/modules/bootloader.conf
  grep -q '^efiBootloaderId' $C || echo 'efiBootloaderId: "ubuntu"' >> $C
fi

# ---- Installer helper scripts: the Debian ones point at Debian servers, use Ubuntu's
cat > /usr/sbin/sources-media <<'XEOF'
#!/bin/sh
# Vantix: there is no package pool on the live medium, nothing to mount
exit 0
XEOF
cat > /usr/sbin/sources-final <<'XEOF'
#!/bin/sh
CHROOT=$(mount | grep proc | grep calamares | awk '{print $3}' | sed -e "s#/proc##g")
cat > $CHROOT/etc/apt/sources.list <<YEOF
deb http://archive.ubuntu.com/ubuntu noble main restricted universe multiverse
deb http://archive.ubuntu.com/ubuntu noble-updates main restricted universe multiverse
deb http://security.ubuntu.com/ubuntu noble-security main restricted universe multiverse
YEOF
# Secure Boot: Calamares copies the signed GRUB to EFI/BOOT/BOOTX64.EFI without shim, which
# firmware rejects. Put shim there instead (like Ubuntu); on first boot shim's fallback
# GRUB reads EFI/BOOT/grub.cfg, so it also boots from an external drive on any PC.
ESP=$CHROOT/boot/efi/EFI
if [ -f "$ESP/ubuntu/shimx64.efi" ]; then
  mkdir -p "$ESP/BOOT"
  cp "$ESP/ubuntu/shimx64.efi" "$ESP/BOOT/BOOTX64.EFI"
  cp "$ESP/ubuntu/grubx64.efi" "$ESP/BOOT/grubx64.efi"
  [ -f "$ESP/ubuntu/mmx64.efi" ] && cp "$ESP/ubuntu/mmx64.efi" "$ESP/BOOT/mmx64.efi"
  # No fbx64.efi here: on some laptops (HP) the fallback reboots straight into Windows,
  # which breaks external/portable installs. GRUB finds its config next to itself instead.
  rm -f "$ESP/BOOT/fbx64.efi"
  [ -f "$ESP/ubuntu/grub.cfg" ] && cp "$ESP/ubuntu/grub.cfg" "$ESP/BOOT/grub.cfg"
  sync
fi
# Installed system: never show the live "Try / Install" welcome, and leave a marker
# so the ISO's boot menu can offer "Start @OS_NAME@ (installed)" first.
rm -f $CHROOT/etc/xdg/autostart/@OS_ID@-welcome.desktop
echo "Installed from the @OS_NAME@ ISO on $(date -u +%Y-%m-%d)" > $CHROOT/etc/@OS_ID@-installed
exit 0
XEOF
sed -i "s/@OS_ID@/$OS_ID/g; s/@OS_NAME@/$OS_NAME/g" /usr/sbin/sources-final
cat > /usr/sbin/bootloader-config <<XEOF
#!/bin/bash
# $OS_NAME: GRUB (BIOS) and signed GRUB + shim (UEFI / Secure Boot) are already in the image.
# With internet, switch to the matching grub package so the bootloader gets updates.
CHROOT=\$(mount | grep proc | grep calamares | awk '{print \$3}' | sed -e "s#/proc##g")
if [ "\$(mount | grep \$CHROOT" " | cut -c -16)" = "/dev/mapper/luks" ]; then
    echo "UMASK=0077" > \$CHROOT/etc/initramfs-tools/conf.d/initramfs-permissions
fi
if [ -d /sys/firmware/efi/efivars ]; then
  if timeout 120 chroot \$CHROOT apt-get update >/dev/null 2>&1; then
    DEBIAN_FRONTEND=noninteractive timeout 300 chroot \$CHROOT apt-get -y install grub-efi-amd64 || true
  else
    echo "No internet: using bundled GRUB tools"
  fi
fi
[ -f \$CHROOT/etc/default/grub ] || cat > \$CHROOT/etc/default/grub <<YEOF
GRUB_DEFAULT=0
GRUB_TIMEOUT=3
GRUB_DISTRIBUTOR="$OS_NAME"
GRUB_CMDLINE_LINUX_DEFAULT="quiet splash"
GRUB_CMDLINE_LINUX=""
YEOF
grep -q '^GRUB_DISABLE_OS_PROBER' \$CHROOT/etc/default/grub || echo 'GRUB_DISABLE_OS_PROBER=false' >> \$CHROOT/etc/default/grub
sed -i 's/^GRUB_DISTRIBUTOR=.*/GRUB_DISTRIBUTOR="$OS_NAME"/' \$CHROOT/etc/default/grub
exit 0
XEOF
chmod +x /usr/sbin/sources-media /usr/sbin/sources-final /usr/sbin/bootloader-config
# Passwords: no dictionary file is shipped (keeps it light), so turn the dictionary check off,
# and let people untick "require strong passwords" like on Windows
U=/etc/calamares/modules/users.conf
grep -q dictcheck "$U" || sed -i 's/^\(\s*\)- minclass=0/&\n\1- dictcheck=0/' "$U"
grep -q '^allowWeakPasswords' "$U" || printf 'allowWeakPasswords: true\nallowWeakPasswordsDefault: false\n' >> "$U"

# ---- "Install Vantix" launcher. The Debian installer package adds an "Install Debian"
# icon to the live desktop at login; rebrand both the menu entry and that icon.
# (The package is removed during installation, so installed systems don't get them.)
L=/usr/share/applications/calamares-install-debian.desktop
dpkg-divert --quiet --local --no-rename --add "$L"
cat > "$L" <<XEOF
[Desktop Entry]
Type=Application
Version=1.0
Name=Install $OS_NAME
GenericName=System Installer
Comment=Install $OS_NAME on this computer
Exec=calamares-install-debian
Icon=vantix-logo
Terminal=false
Categories=System;
Keywords=install;installer;calamares;
XEOF
S=/usr/bin/add-calamares-desktop-icon
dpkg-divert --quiet --local --no-rename --add "$S"
cat > "$S" <<XEOF
#!/bin/sh
# $OS_NAME: put a trusted "Install $OS_NAME" icon on the live desktop
DESKTOP=\$(xdg-user-dir DESKTOP 2>/dev/null || echo "\$HOME/Desktop")
[ -n "\$DESKTOP" ] || DESKTOP="\$HOME/Desktop"
mkdir -p "\$DESKTOP"
F="\$DESKTOP/install-$OS_ID.desktop"
cp /usr/share/applications/calamares-install-debian.desktop "\$F"
chmod +x "\$F"
gio set --type=string "\$F" metadata::trusted true 2>/dev/null
gio set --type=string "\$F" metadata::xfce-exe-checksum "\$(sha256sum "\$F" | cut -f1 -d' ')" 2>/dev/null
exit 0
XEOF
chmod +x "$S"
rm -f /usr/share/applications/install-debian.desktop

# ---- Sign the live user in automatically (live session only, via a live-config hook)
mkdir -p /lib/live/config
cat > /lib/live/config/2000-vantix-autologin <<XEOF
#!/bin/sh
U=$OS_ID
for p in \$(cat /proc/cmdline); do
  case "\$p" in username=*|live-config.username=*) U="\${p#*username=}" ;; esac
done
mkdir -p /etc/lightdm/lightdm.conf.d
printf '[Seat:*]\nautologin-user=%s\nautologin-user-timeout=0\nautologin-session=xfce\n' "\$U" \\
  > /etc/lightdm/lightdm.conf.d/90-live-autologin.conf
XEOF
chmod +x /lib/live/config/2000-vantix-autologin

# ---- Initramfs with live-boot and the boot animation
update-initramfs -u -k all >/dev/null 2>&1 || update-initramfs -c -k all
