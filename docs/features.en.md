# What Beam WRT can do

[Русский](features.md) · [中文](features.zh.md)

**1.6.12 Slim** · [Beam Home on your phone](beam-home.en.md)

The firmware reports OpenWrt 25.12.6 to applications. Check /etc/be7000-release for the Beam WRT version. The image includes Linux 7.3.10, ath12k r12 and PPE r7.

If a USB drive still holds an old system script, such as the one for 5 GHz Wi-Fi, the router checks it against known versions. On a match it runs the copy in the new firmware. Locally edited scripts stay in place.

At boot, the router checks the selected theme. If an update left Maofan or another theme without its required files or with invalid templates, LuCI falls back to Nimbus.

If packages on USB are missing, open System → Storage. Check the previous drive’s label and UUID. If offered, select Reconnect without formatting. Reboot once the check succeeds. Your current administrator password stays in effect.

Update Zapret Manager to r14 and upgrade both zapret2 and luci-app-zapret2 to 1.0.5.2-r3 together. LuCI warns if the service and interface versions differ.

All 21 Flowseal profiles use domains for QUIC (UDP 443) and IP addresses or subnets for games and voice traffic. Exclusions take priority. After moving from r13 or editing the lists, select the profile again and choose Import and apply.

Nimbus is the default LuCI theme in 1.6.12 Slim. To use Arrakis, install luci-theme-arrakis from the store and select it under System → System → Language and Style.

We removed Beam Guard. The store now installs packages immediately. Back up your settings first because package installation no longer has automatic rollback.

Use the regular apk command. It looks for A73 packages first, then checks A53 and Generic if a package is missing. Kernel modules still require an exact ABI match.

We fixed factory reset with USB extroot. A reset removes settings and installed packages. Files outside the system directories on the USB drive are preserved. Back up important data before resetting.

Beam WRT uses Xiaomi board data on both bands and retains per-device calibration. You can try the previous Beam WRT data for each band. The 2.4 GHz trial requires a reboot. If you do not confirm the trial in time, the previous selection is restored.

[LuCI themes, screenshots and setup](themes.en.md)

Beam WRT is OpenWrt for the Xiaomi BE7000 RC06.

## How Beam WRT differs from other firmware

**Kernel and Wi-Fi.** Beam WRT 1.6.12 uses Linux 7.3.10 and Wi-Fi backports 7.2. The factory firmware uses Linux 5.4.164.

[Build and verification](../scripts/rc5/README.md)

**Packages.** AmneziaWG is included. Install add-ons such as Hybrid Failover from the package store. Availability depends on the release and ABI. [Store](store.en.md)

**Upgrades.** LuCI can preserve settings. Compatible packages are restored after boot. If the feed is offline or packages are quarantined, review the pending queue.

**Slots and rollback.** The factory layout has a spare slot and bootloader rollback for a failed trial boot. You can switch back to stock if it is still in the other slot. Single-slot QWRT uses bootloader recovery. [Install and upgrade guide](qwrt-install.md)

**Logs after a crash.** Run `be7000-last-crash` after reboot to read the saved log. Crash reporting is opt-in, with a separate option for full logs. [Crash reports](crash-reports.md)

**Docs in Russian, English and Chinese.** Installing, updating, going back, recipes for common tasks and measurements with a method you can repeat yourself.

## Wi-Fi offload

**Hardware offload of routed flows now includes the Wi-Fi access points.** A routed flow to or from a wireless client goes through the PPE as well. This is the candidate169 profile, the unreleased 1.6.9-rc1 branch image; the released profiles, including 1.6.11 Slim, build their pinned trees without it. On a new install it is on by default, and an existing choice, whether off, software or hardware, is kept across upgrades. Flows the PPE does not take stay in software offload on the CPU. It can be switched under Network, Hardware offload, or with `/usr/libexec/be7000-ppe nat on`, and LAN port bridging in the PPE is a separate setting, off by default, that applies after a reboot; once bridge offload is on, a Linux bridge forward rule no longer sits in the path for a station the hardware FDB holds, keep that in mind if you filter with bridge rules. [Details](patches.en.md)

<a id="store"></a>

## Package store

**[Services → Beam WRT Package Store](store.en.md)**

Search by name or description and check availability. If the feed lacks a package, select **Build** for a supported recipe. GitHub Actions builds dependencies too. Your PC can be off. Kernel modules require an exact ABI match. Review the plan and free space before confirming installation.

**My builds** shows queue position and progress. Estimates appear once enough builds have finished. Notifications appear in the open store or when you return in the same browser. Search terms, package names and firmware compatibility details go to the build service.

### Changes in 1.6.8

- **5 GHz.** Retain settings across mode changes, show channel and power per MLO link and recover from failed radio startup.
- **Add-ons.** Refresh indexes in the background, detect installed Hybrid Failover and roamd and repair missing LuCI panels.
- **Extroot.** Retry theme, filesystem module and Hybrid Failover DNS recovery after interrupted upgrades.

One sysupgrade.bin updates stock dual-slot, QWRT 80 + 28 MiB and the 111 MiB Beam WRT 1.6.5 test build from #10. For 111 MiB verify BUILD=qwrt111-local-test and exactly three ubi0 volumes in order kernel, rootfs, rootfs_data. Single-slot layouts have no automatic rollback. Factory.ubi is for the stock layout only.

## 1.6.5 · BQL

**Ethernet BQL is on by default.** It limits the bytes queued for transmission and can reduce latency under load. Open **Network → Hardware offload → Ethernet queue (BQL)** in LuCI to see the current state and change the setting for the next boot. You can undo a pending change before rebooting. Hardware NAT and LAN bridging have separate controls.

Updated Arrakis, fixed settings recovery from `cfg` and extroot partition selection. Docker now checks package and data space before installation. OpenVPN 2.7.7-r2 is available separately in the feed.

## 1.6.4 · PPE

Fixed a memory leak when forwarding Wi-Fi traffic through PPE. On 1.6.2 and 1.6.3 the router could lose connectivity or reboot under load, even with BQL disabled. Linux 7.3.8 modules including AmneziaWG were rebuilt. Use the feed configured by the new firmware.

## 1.6.3 · extroot

The updater now replaces a stale copy on USB. Compatible local LuCI themes stay registered in APK when the kernel ABI changes. Linux 7.3.8 and the signed module feed are unchanged from 1.6.2.

## What changed in 1.6.2

Fixed Ethernet TX queue selection and error counts. The 5 GHz ath12k driver uses AQL. Ethernet BQL is off by default. Arrakis and Nimbus are bundled. Arrakis opens after reset. Upgrades that keep settings preserve the selected theme. Fixed crash reporter startup for users who opted in. This build uses a separate Linux 7.3.8 module feed. [Details and installation](release-notes/v1.6.2.md)

## What changed in 1.6.1

Fixed two `scheduling while atomic` warnings during QCA8084 startup. LuCI shows the running kernel version. Restoring extroot respects longer USB wait times. [Release notes](release-notes/v1.6.1.md) · [Package updates](cookbook.en.md#package-updates) · [Arrakis](arrakis.md)

## What changed in 1.6.0

Nimbus has Home Network cards on the Overview page, and OLED mode also works on the login page. This release fixes EDMA and Wi-Fi DMA handling and restores USB extroot on the first boot after an upgrade. Both supported layouts use the same upgrade image. [1.6.0 release notes](release-notes/v1.6.0.md)

## What changed in 1.4

The main part came in 1.4.0, and 1.4.1, 1.4.2, 1.4.3 and 1.4.4 added and fixed many smaller things, the full list is in [CHANGELOG.en.md](../CHANGELOG.en.md). The notable ones after 1.4.0 are the Add-ons page with Zapret Manager, the new-version notice, the fixed firewall for Docker, the State trigger for the LEDs and a more reliable update with a USB disk.

### A new base

The firmware moved to a fresh OpenWrt with kernel 6.18.52. The Wi-Fi drivers come from backports 7.2, the latest ath12k and mac80211. Everything that worked in 1.3.1 works here too. The update was tested on a live router with PPPoE, both Wi-Fi bands and a USB disk.

### Three 5 GHz modes

The mode is chosen at the top of Network, Wireless. The router does not reboot, the 5 GHz network is down for about half a minute.

- **One radio.** One network for the whole band up to 160 MHz. The highest speed for a single device.
- **Two radios.** Like 5G-1 and 5G-2 in the factory firmware. The lower one runs on channels 36-64, the upper one from 149, each with its own clients. Handy with many devices.
- **MLO.** One Wi-Fi 7 network on both radios, a client connection on one link has been tested, simultaneous use of two links by one client has not been verified.

With country code RU the radio turns Wi-Fi 7 off without any warning, and the access point runs as Wi-Fi 6. Now the firmware says so, and a button next to it sets US for 5 GHz only.

![5 GHz Wi-Fi speed in one-radio and MLO mode](img/bench-wifi-5g-en.svg)

The measurement details are in [benchmarks.en.md](benchmarks.en.md).

### Settings import from the factory firmware

On the first install the firmware takes the Wi-Fi names and passwords, the internet connection and the router address from the factory firmware. It works with PPPoE, DHCP and a static address. After the install the router stays at its old address, devices join Wi-Fi by themselves and the internet works without setup.

The factory firmware keeps its settings encrypted. Beam WRT opens them read-only and from a copy, so everything is in place if you go back. Status, Overview shows what was taken, with an undo button.

### Slots and going back to the factory firmware

The System, Slots page shows what each of the two slots holds, which one runs and which one boots. You can go back to the factory firmware with a button, without flashing and without a programmer. The page explains in detail how the bootloader picks a slot and how to come back to Beam WRT later.

### Hardware NAT offload

The IPQ9554 has a separate network block, the PPE. It can route and do NAT by itself, but OpenWrt has not used it so far. Version 1.4.0 adds offload on it. It is based on open work for OpenWrt, but on the BE7000 it did not work until three bugs were fixed. They are described in [patches.en.md](patches.en.md).

![Where download packets go with offload on](img/ppe-packet-path-en.svg)

The feature is tested and works, and it is off by default. It is turned on at Network, Hardware offload, which also describes what is offloaded and what it does not mix with. On a wired 2.5 Gbit/s connection a measurement by zh8416 showed that the speed does not change, because the port is at the TCP limit without offload anyway, while CPU load drops from 60 to 41 % down and from 43 to 37 % up. Details and caveats are in [benchmarks.en.md](benchmarks.en.md).

### Fixes

- Changing the 5 GHz mode can no longer reboot the router.
- The Wireless page no longer fails with an error when an MLO network is set up.
- Settings moved to a USB disk survive an update, SSDs in UAS enclosures are seen at boot.
- The Storage page no longer offers to wipe a disk in use.
- Dropdowns in the theme open again, wide tables fit the screen.
- USB tethering from an iPhone installs from the feed again.

The full list of changes is in [CHANGELOG.en.md](../CHANGELOG.en.md).

## What else the firmware has

- Moving settings and packages to a USB disk with one button on System, Storage.
- Docker with ready-made container sets (AdGuard Home, Home Assistant, Portainer and more) on Services, "Docker: stacks". The firewall for the containers is set up by itself, including the networks of compose stacks, and Docker works together with Hybrid Failover.
- LEDs: the LED Configuration page has a State (Beam WRT) trigger, any LED can show a process, an address or the result of a command. The amber network LED shows Wi-Fi 2.4 GHz traffic.
- Nimbus is the default LuCI theme in 1.6.12 Slim. To use Arrakis, install luci-theme-arrakis from the store and select it under System → System → Language and Style.
- The interface in Russian, English and Chinese.
- UPnP, off by default.
- Kernel modules for transparent proxying.

## Hardware and lab checks

We used sysupgrade to update a physical Xiaomi BE7000 with USB extroot from an earlier 1.6.12 Slim build to the release image. Both Wi-Fi bands, internet access and Hybrid Failover worked on first boot and after a reboot. All 33 configuration files and the versions of all 286 installed packages were preserved.

Virtual routers upgraded from 1.6.8, 1.6.9, 1.6.10 and 1.6.11 with and without USB extroot. All eight combinations passed the first boot and two more reboots.

We also tested upgrades from 1.6.10 with Beam WRT slot storage and on the QWRT 80 + 28 MiB layout with KF. On QWRT, LuCI accepted the image and the test rig simulated the flash write.

Xiaomi settings import was exercised with sample configurations. Run `be7000-stock-import preview` to inspect detected settings without writing them.

[Methods and measurements](benchmarks.en.md#ath12k-r12)

## Optional installation counts

In builds with **System → Beam WRT**, you can opt in to [Beam WRT statistics](https://beamwrt.cc/). Reporting is off by default and independent of crash reports. A daily message contains the device model, version and a random installation ID. Upgrading with settings preserved keeps this ID. Opting out stops reporting and removes the local ID. Opting back in generates a new ID, so the previous entry may still count for up to 30 days. Only aggregate counts are public. The database stores the ID hash, model, version and last active day.

### Link to Beam WRT

Go to System → Beam WRT → Link to profile in LuCI. Sign in in the same tab if needed. Never share the single-use link, it expires in 10 minutes. My routers shows model, firmware and last sync. The router updates at boot and daily. No remote control, statistics or crash reporting is enabled. A settings-preserving upgrade keeps the key, downloaded backups exclude it. Unlink in LuCI or on the website. After a factory reset, remove the old entry on the site.
