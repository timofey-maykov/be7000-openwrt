# Beam Home on your phone

[Русский](beam-home.md) · [English](beam-home.en.md) · [中文](beam-home.zh.md)

With 1.6.11 Slim you can set up the router from your phone, import Xiaomi Wi-Fi settings and check for updates. Arrakis is the only bundled LuCI theme.

Open **More → Beam Guard** to review installation status and history. [Restoring a snapshot](beam-guard.en.md)

Screenshots show a demo router. Device names and update versions are examples.

## First start

Connect to the router and open its local address. Set the administrator password for LuCI and Beam Home. If Xiaomi settings are available, review the network names and connection details before importing. For a fresh setup select your ISP connection type and set a separate Wi-Fi password.

![First start](img/home/en-wizard.png)

## One icon at home and away

Open [Beam Home](https://home.beamwrt.cc/) and add it to your home screen. At home the app prefers a local connection. Before leaving, [configure remote access](remote-management.en.md). Switching may require owner confirmation. A router reboot may require a new LuCI login.

![One icon at home and away](img/home/en-dashboard.png)

## Where to find fixes

Open More → Updates and select Check now. Review versions and reboot requirements. Use LuCI for firmware upgrades.

![Where to find fixes](img/home/en-updates.png)

## Firmware upgrade in LuCI

Upgrade directly from 1.6.8, 1.6.9 or 1.6.10. Save settings and the package list to your computer. Back up important USB data separately and leave extroot connected. In LuCI open **System → Backup / Flash Firmware**, select the file ending in `-squashfs-sysupgrade.bin`, verify SHA-256 and keep settings enabled. Stop if verification fails.

After boot check the backing device for `/overlay`, both Wi-Fi bands, internet access and the package list. Restoring packages from the feed needs internet access. Versions 1.6.9 and 1.6.10 have the same Linux version but a different ABI. Do not copy their kernel modules manually.

Beam Guard cannot undo a firmware upgrade through LuCI.

Do not use factory.ubi on single-slot QWRT. [QWRT](qwrt-install.md) · [1.6.11 Slim](release-notes/v1.6.11.md)
