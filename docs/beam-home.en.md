# Beam Home on your phone

[Русский](beam-home.md) · [English](beam-home.en.md) · [中文](beam-home.zh.md)

With 1.6.9 Slim you can set up the router from your phone, import Xiaomi Wi-Fi settings and check for updates. Arrakis is the only bundled LuCI theme.

Updated Linux to 7.3.10, ath12k to r10 and PPE to r5. Device names assigned by MAC appear in LuCI, Beam Home and exclusion lists.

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

## Upgrading from 1.6.8

Back up your settings and package list. Restore the Beam WRT Wi-Fi profile on both bands if you changed it. Keep the extroot drive connected. In LuCI open System → Backup / Flash Firmware, select sysupgrade.bin and keep settings. After reboot check /overlay, both Wi-Fi bands and internet access. Replace third-party kernel modules from 1.6.8 with compatible builds. LuCI does not automatically roll back the firmware.

Do not use factory.ubi on single-slot QWRT. [QWRT](qwrt-install.md) · [1.6.9 Slim](release-notes/v1.6.9.md)
