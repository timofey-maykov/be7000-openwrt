# Beam Home on your phone

[Русский](beam-home.md) · [English](beam-home.en.md) · [中文](beam-home.zh.md)

Nimbus is the default LuCI theme in 1.6.12 Slim. To use Arrakis, install luci-theme-arrakis from the store and select it under System → System → Language and Style.

We removed Beam Guard. The store now installs packages immediately. Back up your settings first because package installation no longer has automatic rollback.

Screenshots show a demo router. Device names and update versions are examples.

## First start

Connect to the router and open its local address. Set the administrator password for LuCI and Beam Home. If Xiaomi settings are available, review the network names and connection details before importing. For a fresh setup select your ISP connection type and set a separate Wi-Fi password.

If you configured the router manually, apply the changes and select “Already set up in LuCI” in the Beam Home wizard. On first login, set an administrator password and replace the factory Wi-Fi password.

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

To update from 1.6.8 through 1.6.11 in LuCI, back up your settings and package list to a computer. Keep USB extroot connected. Select the sysupgrade.bin for your layout, check its SHA-256 and keep settings enabled. Stop if validation fails.

Do not use factory.ubi on single-slot QWRT. [QWRT](qwrt-install.md) · [1.6.12 Slim](release-notes/v1.6.12.md)
