<p align="center"><img src="docs/img/beam-wrt-logo.svg" width="60" height="60" alt=""></p>
<h1 align="center">Beam WRT</h1>

<p align="center">
  <a name="support-the-project"></a><a href="docs/support.md"><strong>💙 Support the project</strong></a><br>
  <a href="https://web.tribute.tg/d/WDb"><img src="docs/img/support/tribute-rub.svg" height="28" alt="Donate in RUB via Tribute"></a>
  <a href="https://web.tribute.tg/d/WhK"><img src="docs/img/support/tribute.svg" height="28" alt="Donate in EUR by card via Tribute"></a>
  <a href="docs/support.md#crypto"><img src="docs/img/support/crypto.svg" height="28" alt="Crypto · USDT, ETH, SOL, BTC"></a>
</p>

<p align="center"><strong>OpenWrt for the Xiaomi BE7000 RC06</strong><br>
Linux 7.3.10 &nbsp; · &nbsp; Wi-Fi 7 &nbsp; · &nbsp; IPQ9554</p>

<p align="center">
  <a href="https://beamwrt.cc/"><strong>Beam WRT website</strong></a> ·
  <a href="https://github.com/timofey-maykov/be7000-openwrt/releases/tag/v1.6.12"><strong>Download firmware</strong></a> ·
  <a href="#beam-installer">Beam&nbsp;Installer</a> ·
  <a href="docs/release-notes/v1.6.12.md#english">Release notes</a> ·
  <a href="docs/themes.en.md">LuCI themes</a> ·
  <a href="#choose-the-right-file">Install</a> ·
  <a href="#documentation">Documentation</a>
</p>

<p align="center"><a href="README.md">Русский</a> · <strong>English</strong> · <a href="README.zh.md">中文</a></p>

## 1.6.12 Slim

This 1.6.12 rebuild updates the Chinese and English LuCI translations for Wi-Fi profiles on both bands, the single-slot notice, menu entries and the Docker name field. Storage errors now show a short explanation with expandable diagnostic details.

On first setup the router selects 160 MHz for 5 GHz when the radio and available channels support it. Upgrading keeps your existing width, including 80 MHz.

If a USB drive still holds an old system script, such as the one for 5 GHz Wi-Fi, the router checks it against known versions. On a match it runs the copy in the new firmware. Locally edited scripts stay in place.

We removed Beam Guard. The store now installs packages immediately. Back up your settings first because package installation no longer has automatic rollback.

Use the regular apk command. It looks for A73 packages first, then checks A53 and Generic if a package is missing. Kernel modules still require an exact ABI match.

We fixed factory reset with USB extroot. A reset removes settings and installed packages. Files outside the system directories on the USB drive are preserved. Back up important data before resetting.

The firmware reports OpenWrt 25.12.6 to applications. Check /etc/be7000-release for the Beam WRT version. The image includes Linux 7.3.10, ath12k r12 and PPE r7.

On 1.6.11 without extroot, update Zapret Manager r11 to r14 before flashing. Otherwise the manager may be missing from the restore list. If you already upgraded and the manager is missing, reinstall zapret-manager-beam from the store.

On 1.6.10 with a QWRT 80 + 28 MiB layout and a KF partition, open Fixes in LuCI and update beam-layout-guard to r2 first. Do not force the upgrade if validation fails.

[Beam Home](docs/beam-home.en.md) · [Remote router management · SSH / LuCI](docs/remote-management.en.md)

[Services → Beam WRT Package Store](docs/store.en.md) · [Fixes](docs/fixes.en.md)

<details><summary>Find and build packages in LuCI</summary>

[![Beam WRT Package Store](docs/img/store/catalog.png)](docs/store.en.md)

</details>

> Upgrade from 1.6.2 or 1.6.3 to 1.6.12. Both older releases were withdrawn because of a PPE memory leak that also occurs with BQL off.

**Ethernet BQL is on by default.** It limits the bytes queued for transmission and can reduce latency under load. Open **Network → Hardware offload → Ethernet queue (BQL)** in LuCI to see the current state and change the setting for the next boot. You can undo a pending change before rebooting. Hardware NAT and LAN bridging have separate controls.

## LuCI themes

Nimbus is the default LuCI theme in 1.6.12 Slim. To use Arrakis, install luci-theme-arrakis from the store and select it under System → System → Language and Style.

| [Arrakis](docs/themes.en.md#arrakis) · From the store | [Nimbus](docs/themes.en.md#nimbus) · Default |
| :---: | :---: |
| [![Arrakis · Overview](docs/img/arrakis/overview.jpg)](docs/img/arrakis/overview.jpg) | [![Nimbus · Dark mode](docs/img/themes/nimbus-dark.webp)](docs/img/themes/nimbus-dark.webp) |

Captured in LuCI 1.6.11 Slim on a virtual BE7000 with sample network data. Select a screenshot to open it full size.

<details>
<summary>Both themes on a phone</summary>

<p align="center"><a href="docs/img/arrakis/mobile.jpg"><img src="docs/img/arrakis/mobile.jpg" width="240" alt="Arrakis"></a> <a href="luci-theme-nimbus/screenshots/mobile-dark.png"><img src="luci-theme-nimbus/screenshots/mobile-dark.png" width="240" alt="Nimbus"></a></p>

</details>

### [Beam Home](docs/beam-home.en.md)

<p align="center"><a href="docs/img/home/en-dashboard.png"><img src="docs/img/home/en-dashboard.png" width="240" alt="Beam Home · Overview"></a> <a href="docs/img/home/en-updates.png"><img src="docs/img/home/en-updates.png" width="240" alt="Beam Home · Fixes"></a></p>

## Beam Installer

[Beam Installer guide in Russian](scripts/beam-install/README.md)

I made Beam Installer for people switching from the original Xiaomi firmware to Beam WRT on a BE7000 (RC06). It runs on Windows, macOS and Linux.

In theory, Beam Installer should work with any version of the stock Xiaomi firmware on a BE7000 (RC06) with its original partition layout.

I tested the installation on a BE7000 running Xiaomi firmware 1.1.41.

You can choose a release in the app or use a local image whose name ends in `squashfs-factory.ubi`.

Back up your settings and compare the image’s SHA-256 with `sha256sums.txt` before installing. The app does not compare local files with the release automatically.

If you changed the partition layout or use [QWRT](docs/qwrt-install.md), this installer is not suitable.

**Already running Beam WRT?** You can [update through LuCI](docs/instruction/2-update-en.txt) without Beam Installer.

<details>
<summary>Beam Installer downloading a 1.6.8 image · example</summary>

![Beam Installer download progress and log](scripts/beam-install/screenshots/gui-progress.png)

</details>

## Choose the right file

Select **1.6.12 Slim** in [Releases](https://github.com/timofey-maykov/be7000-openwrt/releases) and choose the file for your layout. Back up settings and USB data separately.

| Current firmware | What to use |
| --- | --- |
| **Beam WRT** | LuCI updater or `sysupgrade.bin` on supported layouts<br>[Upgrade](docs/instruction/2-update-en.txt) |
| **Xiaomi stock** | See [Beam Installer](#beam-installer) for a first install. If you downloaded the ZIP, extract it and open `instruction-en.txt`<br>[First install](docs/instruction/1-install-en.txt) |
| **QWRT or other** | Check the bootloader and partition sizes first. Do not use the stock installer.<br>[Check layout](docs/qwrt-install.md) |

One sysupgrade.bin updates stock dual-slot, QWRT 80 + 28 MiB, the 111 MiB Beam WRT 1.6.5 test build from #10, and the ubootmax 108.5 MiB maxpart table. For 111 MiB verify BUILD=qwrt111-local-test and exactly three ubi0 volumes in order kernel, rootfs, rootfs_data. For maxpart, confirm one `rootfs` of `06c80000`, the same three volumes, and the replacement U-Boot from `bootloader/maxpart/`. Releases 1.6.8 through 1.6.11 do not enforce the maxpart three-volume check: perform that check by hand on the running system when using any of them. 1.6.12 is the first release that carries it, and the guarded image is the published 1.6.12 asset openwrt-qualcommbe-ipq95xx-xiaomi_be7000-squashfs-sysupgrade.bin with sha256 b7a0e71a7fcedae0d0326fc7c190d9a2bee0dbe1e268bc1e60b0a33e3adefde4; on any 1.6.12 build whose digest differs, perform the check by hand on the running system. The firmware image does not contain U-Boot. Single-slot layouts have no automatic rollback. Factory.ubi is for the stock layout only. [Check the partition layout](docs/qwrt-install.md) · [maxpart](docs/maxpart-install.en.md) · [maxpart U-Boot](bootloader/maxpart/README.en.md)

<details>
<summary>How to verify the image</summary>

For 1.6.8, 1.6.9, 1.6.10 and 1.6.11 use the file below. Keep extroot attached. After boot check the backing device for `/overlay` and package restoration.

`openwrt-qualcommbe-ipq95xx-xiaomi_be7000-squashfs-sysupgrade.bin`

Check the SHA-256 against `sha256sums.txt`. Do not force a failed check with `-F`.

</details>

## What Beam WRT does

| Task | Features |
| --- | --- |
| Wi-Fi | 2.4 and 5 GHz, Wi-Fi 7 on 5 GHz, single or dual radio, MLO |
| Internet | PPPoE, WireGuard, AmneziaWG and optional PPE hardware NAT offload, disabled by default |
| Storage | USB extroot for settings and packages, Docker installation on disk |
| Diagnostics | Boot log and [crash reports](docs/crash-reports.md). Uploads are off by default. |

The signed target feed for Linux 7.3.10 contains 196 APK files. Check the full ABI before installing kernel modules. `7.3.10~d1612314de91e93cef8bb13dae47aa1b-r1` · [Package store](docs/store.en.md)

## Documentation

- **Setup** · [Features](docs/features.en.md) · [How-to guides](docs/cookbook.en.md) · [ZIP reference](docs/instruction/4-features-en.txt) · [LuCI themes](docs/themes.en.md)
- **Install and recover** · [Beam Installer](#beam-installer) · [Rollback and issues](docs/instruction/3-rollback-and-problems-en.txt) · [QWRT](docs/qwrt-install.md) · [maxpart](docs/maxpart-install.en.md) · [maxpart U-Boot](bootloader/maxpart/README.en.md) · [Bootloader](docs/bootloader.en.md) · [MTD backup](docs/mtd-backup.md) · [Slots and extroot](docs/storage.en.md)
- **Testing** · [Benchmarks](docs/benchmarks.en.md) · [Boot logs](docs/debugging.en.md) · [Crash logs](docs/crash-reports.md) · [Report a problem](https://github.com/timofey-maykov/be7000-openwrt/issues)
- **Development** · [Patches](docs/patches.en.md) · [Build guide](docs/building.en.md) · [Changelog](CHANGELOG.en.md) · [All releases](https://github.com/timofey-maykov/be7000-openwrt/releases)

<details>
<summary>What has been tested</summary>

We used sysupgrade to update a physical Xiaomi BE7000 with USB extroot from an earlier 1.6.12 Slim build to the release image. Both Wi-Fi bands, internet access and Hybrid Failover worked on first boot and after a reboot. All 33 configuration files and the versions of all 286 installed packages were preserved.

Virtual routers upgraded from 1.6.8, 1.6.9, 1.6.10 and 1.6.11 with and without USB extroot. All eight combinations passed the first boot and two more reboots.

We also tested upgrades from 1.6.10 with Beam WRT slot storage and on the QWRT 80 + 28 MiB layout with KF. On QWRT, LuCI accepted the image and the test rig simulated the flash write.

**Earlier releases**

I upgraded a factory-layout BE7000 from 1.6.2 to 1.6.4 with the built-in updater. The settings and all 277 extroot packages were preserved. Both Wi-Fi bands, PPPoE, Hybrid Failover and AmneziaWG worked. The leak did not recur in the [PPE upload test](docs/benchmarks.en.md#ppe). Single-slot QWRT was checked locally only. The measurements below are from earlier builds.

My own board is an RC06, IPQ9554 rev 1.1, stock firmware 1.1.38, 1 GB of RAM.

- The system boots in 25 seconds and gets to LuCI and SSH.
- The gigabit port gives about 940 Mbit/s in both directions with iperf3, no CRC errors and no loss.
- The 2.5 Gbit/s ports. For one owner a 2500 Mbit/s link worked, 72 GB went through the port in one direction and 30 in the other without errors. On my own board I only tested 100 and 1000.
- Wi-Fi 2.4 and 5 GHz work as Wi-Fi 6, calibration from the ART partition is picked up, the TLMM6 and TLMM7 fix for 5 GHz is applied.
- Wi-Fi 7 (EHT80) in access point mode works, tested with a laptop. macOS shows PHY Mode 802.11be, channel 36 at 80 MHz, iperf3 945 Mbit/s. Automatic channel selection on 5 GHz also works.
- With country RU the QCN9274 radio firmware itself forbids 802.11be (NO-EHT shows up in `iw reg get`), and the access point runs as Wi-Fi 6. This is a decision of the radio firmware, not the driver. Since 1.4.0 the 5 GHz mode block warns about it, and a button next to it sets US for 5 GHz only.
- The MLO network starts in a few seconds, the lower radio on channel 36 at 160 MHz, the upper one on 149 at 80 MHz, network startup and a Wi-Fi 7 laptop connection on one link have been tested, simultaneous use of two links by one client has not been verified.
- PPPoE on a live line, sysupgrade keeping settings and the list of enabled services, WireGuard and AmneziaWG (the module and the awg utility are built for this kernel).

</details>

<details>
<summary>Known issues</summary>

- **Ethernet on some boards before 1.3.0.** The ports brought up a link, but the router did not receive a single frame. The cause was the kernel's RPM request for the l2 regulator, fixed in 1.3.0, details in [patches.en.md](docs/patches.en.md#ethernet-reception-on-some-boards). If the cable still does not work on your board, write in [issue #1](https://github.com/timofey-maykov/be7000-openwrt/issues/1) or in the 4PDA thread, you can get in over Wi-Fi (network OpenWrt-BE7000, password be7000openwrt).
- In the two-radio and MLO modes each radio gets half of the antennas, so one device is slower than in one-radio mode. The mode is chosen on Network, Wireless or with be7000-5g-split mode, details in [patches.en.md](docs/patches.en.md#two-radios-on-5-ghz).
- There is about 20 MB of space for /overlay. For anything large it is better to move it to USB with the be7000-extroot command.
- The kernel uses the mainline qcom-ppe rather than the vendor NSS. Hardware NAT offload on the PPE came in 1.4.0, it is tested and works, and it is off by default.
- The port lags behind OpenWrt main, updating the base may require reworking the patches.

</details>

<details>
<summary>What is in the image</summary>

OpenWrt main r20260929-d958caf · Linux 7.3.10 · Wi-Fi backports 7.2 · aarch64_cortex-a73 · APK · [Build and verification](scripts/rc5/README.md)

Notable items in the image are the qcom-ppe module with PPE acceleration, firewall4 and nftables, PPPoE, dnsmasq-full, WireGuard and AmneziaWG, tc and ifb for shaping, the ath11k (2.4 GHz) and ath12k (5 GHz) drivers with firmware, full wpad, LuCI with https, Russian and Chinese, USB storage support, iperf3. The kmod-ath11k-ahb package was not in the port's profile, I added it. Without it the built-in 2.4 GHz radio is left without a driver.

Services that are not in regular OpenWrt live in overlay-files.

- `be7000-bootconfirm` · at the end of boot confirms the slot to the bootloader and resets the attempt counters
- `bigoverlay` · on first boot moves /overlay to the stock settings partition, see [storage.en.md](docs/storage.en.md)
- `be7000-wifi-defaults` · on a clean install enables both radios with the OpenWrt-BE7000 network
- `be7000-feeds` · brings the kernel modules feed path in line with the hash of the kernel in ROM
- `be7000-romsync` checks system files against the new image and restores compatible packages. Downloads from the feed require internet access.
- `be7000-bootlog` · writes a boot log to flash (crash_syslog), see [debugging.en.md](docs/debugging.en.md)
- `79_be7000_stale_modules` · in preinit moves aside kernel modules from the previous image so they do not shadow the modules from ROM
- `be7000-stock-import` · on the first boot after an install from stock takes Wi-Fi, the internet connection and the router address from there
- `be7000-5g-split` · the 5 GHz modes, one radio, two radios and MLO, prepares the mode before the driver loads
- `be7000-extroot` · moves /overlay to a USB disk and keeps it there across updates
- `be7000-ppe` · copies the PPE bridge offload choice into the module options before the module loads
- `be7000-slots` · shows what the slots hold and switches the boot, the System, Slots page
- `be7000-docker` · installs Docker on a disk and sets up the firewall and DNS for the containers, commands setup, firewall, diag
- `be7000-update` · checks for and installs new versions, tells you once a day about a new release
- `be7000-leds` · state triggers for the LEDs, State (Beam WRT) on the LED Configuration page, and the amber Wi-Fi 2.4 GHz LED

</details>

<details>
<summary>License · Thanks</summary>

The patches in patches are distributed under GPL-2.0-only, like the Linux kernel. The scripts and text can be used however you like. The images are built from OpenWrt sources, the kravasuper port, these patches and packages from awg-feed. Versions and config are listed in config.buildinfo and feeds-pins.txt.

The full list with links is on the System, Credits page in LuCI, and the same list is in the SSH login greeting. Special thanks to zerc00l for remote access to the router. The cause of the dead Ethernet was found on that board, and on his new board with an ESMT flash UART showed the bug that sometimes kept such routers from booting. And to kravasuper for the port everything stands on. Thanks to everyone who helped in the GitHub issues, BurmecianKnight, KaMaToZzz, zh8416, xiaoqi2020 and tera2null.

</details>
