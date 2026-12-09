<p align="center">
  <img src="overlay/usr/share/vantix/logo.svg" width="120" alt="Vantix logo">
</p>

<h1 align="center">Vantix</h1>

<p align="center">
  <b>Lightweight Linux. Familiar desktop.</b><br>
  A custom Linux distribution by <b>Udhayakumar</b>: the speed and freedom of Linux with the ease of Windows.
</p>

<p align="center">
  <a href="https://github.com/udhaydevlab/vantix-os/releases/latest"><b>⬇ Download the latest ISO</b></a> &nbsp;·&nbsp; <a href="https://vantix.udhaylabs.dev"><b>🌐 vantix.udhaylabs.dev</b></a>
</p>

<p align="center">
  <img src="docs/desktop.png" width="720" alt="Vantix desktop">
</p>

## Features

**Feels like Windows**
- Bottom taskbar with Start menu and search, pinned apps, system tray and clock
- Windows shortcuts: `Win` Start menu, `Win+E` files, `Win+R` run, `Win+D` desktop, `Win+L` lock, `Win+V` clipboard history, `Win+Shift+S` snip, `Win+←/→` snap windows, `Win+I` settings, `Ctrl+Shift+Esc` task manager, `Alt+Tab`
- Runs many Windows programs (`.exe`) with Wine: just double-click them
- Fonts that match Microsoft Office documents (Calibri, Cambria, Arial, Times New Roman)

**Light and fast**
- XFCE desktop on Ubuntu 24.04 LTS (security updates until 2029)
- zram compressed memory for smooth running on 2–4 GB RAM
- Runs well in VirtualBox, with screen auto-resize and a shared clipboard

**Everything you need**
- Firefox, Software Center (Flathub app store), PDF viewer, media player, calculator, text editor, image viewer, disk tool
- Printer support, Bluetooth, Night Light, power/battery settings
- "Additional Drivers" tool for NVIDIA graphics cards

**Looks the part**
- Dark theme with Vantix cyan accents, plus a one-click dark/light switch on the taskbar
- Vantix boot animation, login screen and installer
- Welcome window: **Try Vantix** or **Install Vantix**
- "About Vantix" with version and computer specs

**Installs anywhere**
- Graphical installer: pick your language, disk and create your account
- Boots on BIOS and UEFI, **including Secure Boot**

## Screenshots

| Start menu | Installer |
|---|---|
| <img src="docs/start-menu.png" width="400"> | <img src="docs/installer.png" width="400"> |

## Install

1. [Download the ISO](https://github.com/udhaydevlab/vantix-os/releases/latest).
2. **VirtualBox:** New → choose the ISO → tick **Skip Unattended Installation** → Type *Linux*, *Ubuntu (64-bit)*, 4 GB RAM, 20 GB disk.
   **Real PC:** write the ISO to a USB stick with [balenaEtcher](https://etcher.balena.io) and boot from it.
3. Choose **Install Vantix** in the welcome window and follow the steps.

Live session login (if ever asked): user `vantix`, password `live`. Recommended: 2 GB RAM (4 GB with Wine), 20 GB disk.

## Build it yourself

On Ubuntu 24.04 (a VM is fine), with about 15 GB free:

```bash
sudo ./build.sh
```

The ISO appears in `out/`. Every push to `main` also builds a new ISO automatically with GitHub Actions and publishes it under [Releases](https://github.com/udhaydevlab/vantix-os/releases).

## Customize

| What | Where |
|---|---|
| Name, version, author | top of `build.sh` |
| Apps | `packages.list` |
| Logo / wallpaper | `overlay/usr/share/vantix/` |
| Taskbar, theme, shortcuts | `overlay/etc/skel/.config/xfce4/xfconf/xfce-perchannel-xml/` |
| Accent color, branding, installer | `customize.sh` |
| Boot animation | `overlay/usr/share/plymouth/themes/vantix/` |

## License

Vantix is built from free and open-source software (mostly GPL). The build scripts in this repository are free to use and modify. Vantix is not affiliated with Microsoft, Canonical or Ubuntu.
