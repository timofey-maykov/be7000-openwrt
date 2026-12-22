<p align="center"><img src="docs/img/beam-wrt-logo.svg" width="60" height="60" alt=""></p>
<h1 align="center">Beam WRT</h1>
<p align="center"><strong>OpenWrt for the Xiaomi BE7000 RC06</strong><br>
Linux 7.3.8 &nbsp; · &nbsp; Wi-Fi 7 &nbsp; · &nbsp; IPQ9554</p>
<p align="center">
  <a href="https://github.com/timofey-maykov/be7000-openwrt/releases/tag/v1.6.8"><strong>Download 1.6.8 Universal</strong></a> ·
  <a href="docs/release-notes/v1.6.8.md#english">Release notes</a> ·
  <a href="#choose-the-right-file">Install</a> ·
  <a href="#documentation">Documentation</a>
</p>

<p align="center"><a href="README.md">Русский</a> · <strong>English</strong> · <a href="README.zh.md">中文</a></p>

**System → Beam WRT.** LuCI now groups device information, profile linking and installation statistics on one page. Overview links to the [project website](https://beamwrt.cc/).

**1.6.8** · [Remote router management · SSH / LuCI](docs/remote-management.en.md)

**1.6.8** · [Services → Beam WRT Package Store](docs/store.en.md)

<details><summary>Find and build packages in LuCI</summary>

[![Beam WRT Package Store](docs/img/store/catalog.png)](docs/store.en.md)

</details>

> Upgrade from 1.6.2 or 1.6.3 to 1.6.8. Both older releases were withdrawn because of a PPE memory leak that also occurs with BQL off.

**Ethernet BQL is on by default.** It limits the bytes queued for transmission and can reduce latency under load. Open **Network → Hardware offload → Ethernet queue (BQL)** in LuCI to see the current state and change the setting for the next boot. You can undo a pending change before rebooting. Hardware NAT and LAN bridging have separate controls.

<p align="center">
  <a name="support-the-project"></a><a href="docs/support.md"><strong>💙 Support the project</strong></a><br>
  <a href="https://web.tribute.tg/d/WDb"><img src="docs/img/support/tribute-rub.svg" height="28" alt="Donate in RUB via Tribute"></a>
  <a href="https://web.tribute.tg/d/WhK"><img src="docs/img/support/tribute.svg" height="28" alt="Donate in EUR by card via Tribute"></a>
  <a href="docs/support.md#crypto"><img src="docs/img/support/crypto.svg" height="28" alt="Crypto · USDT, ETH, SOL, BTC"></a>
</p>

<table>
<tr>
<td width="50%" valign="top">
<a href="docs/themes.en.md#nimbus"><picture>
  <source media="(prefers-reduced-motion: reduce)" srcset="docs/img/themes/nimbus-dark.webp">
  <img src="docs/img/themes/nimbus.gif" width="576" alt="Built in, with page search and OLED mode.">
</picture></a>
<br><strong><a href="docs/themes.en.md#nimbus">Nimbus</a></strong> · Built in, with page search and OLED mode.
</td>
<td width="50%" valign="top">
<a href="docs/themes.en.md#arrakis"><picture>
  <source media="(prefers-reduced-motion: reduce)" srcset="docs/img/arrakis/overview.jpg">
  <img src="docs/img/themes/arrakis.gif" width="576" alt="Default on a fresh install or reset. Four panoramas and a sandstorm.">
</picture></a>
<br><strong><a href="docs/themes.en.md#arrakis">Arrakis</a></strong> · Default on a fresh install or reset. Four panoramas and a sandstorm.
</td>
</tr>
</table>

<p align="center"><a href="docs/themes.en.md">Compare themes and see how to switch</a></p>

## Choose the right file

Back up your settings to your computer first. Choose the row that matches the firmware running on your router.

| Current firmware | What to use |
| --- | --- |
| **Beam WRT** | LuCI updater or [sysupgrade.bin](https://github.com/timofey-maykov/be7000-openwrt/releases/download/v1.6.8/openwrt-qualcommbe-ipq95xx-xiaomi_be7000-squashfs-sysupgrade.bin) on supported layouts<br>[Upgrade](docs/instruction/2-update-en.txt) |
| **Xiaomi stock** | Extract [be7000-openwrt-v1.6.8.zip](https://github.com/timofey-maykov/be7000-openwrt/releases/download/v1.6.8/be7000-openwrt-v1.6.8.zip) and open `instruction-en.txt`<br>[First install](docs/instruction/1-install-en.txt) |
| **QWRT or other** | Check the bootloader and partition sizes first. Do not use the stock installer.<br>[Check layout](docs/qwrt-install.md) |

One sysupgrade.bin updates stock dual-slot, QWRT 80 + 28 MiB, the 111 MiB Beam WRT 1.6.5 test build from #10, and the ubootmax 108.5 MiB maxpart table. For 111 MiB verify BUILD=qwrt111-local-test and exactly three ubi0 volumes in order kernel, rootfs, rootfs_data. For maxpart, confirm one `rootfs` of `06c80000`, the same three volumes, and the replacement U-Boot from `bootloader/maxpart/`. The published 1.6.8 image does not enforce the maxpart three-volume check, so perform that check by hand when using it. The firmware image does not contain U-Boot. Single-slot layouts have no automatic rollback. Factory.ubi is for the stock layout only. [Check the partition layout](docs/qwrt-install.md) · [maxpart](docs/maxpart-install.en.md) · [maxpart U-Boot](bootloader/maxpart/README.en.md)

<details>
<summary>Why there are two sysupgrade files and how to verify them</summary>

For a manual upgrade use the filename below. The 1.6.0 updater looks for the copy ending in `-universal-sysupgrade.bin`. Both files in 1.6.8 are identical. Install just one.

`openwrt-qualcommbe-ipq95xx-xiaomi_be7000-squashfs-sysupgrade.bin`

Check the SHA-256 against [sha256sums.txt](https://github.com/timofey-maykov/be7000-openwrt/releases/download/v1.6.8/sha256sums.txt). Do not force a failed check with `-F`.

</details>

## What Beam WRT does

| Task | Features |
| --- | --- |
| Wi-Fi | 2.4 and 5 GHz, Wi-Fi 7 on 5 GHz, single or dual radio, MLO |
| Internet | PPPoE, WireGuard, AmneziaWG and optional PPE hardware NAT offload, disabled by default |
| Storage | USB extroot for settings and packages, Docker installation on disk |
| Diagnostics | Boot log and [crash reports](docs/crash-reports.md). Uploads are off by default. |

After `apk update`, you can install Zapret, Zapret 2, Zapret Manager, Steer, Hybrid Failover and USB printer packages. The signed Linux 7.3.8 ABI feed contains 185 kernel module packages, including AmneziaWG, WireGuard, ath11k, ath12k and PPE. [Module index](https://timofey-maykov.github.io/be7000-openwrt/feed/targets/qualcommbe/ipq95xx/633d07812d0a02b6c9911f82074f5e29/packages/packages.adb)

## Documentation

- **Setup** · [Features](docs/features.en.md) · [How-to guides](docs/cookbook.en.md) · [ZIP reference](docs/instruction/4-features-en.txt) · [LuCI themes](docs/themes.en.md)
- **Install and recover** · [Rollback and issues](docs/instruction/3-rollback-and-problems-en.txt) · [QWRT](docs/qwrt-install.md) · [maxpart](docs/maxpart-install.en.md) · [maxpart U-Boot](bootloader/maxpart/README.en.md) · [Bootloader](docs/bootloader.en.md) · [MTD backup](docs/mtd-backup.md) · [Slots and extroot](docs/storage.en.md)
- **Testing** · [Benchmarks](docs/benchmarks.en.md) · [Boot logs](docs/debugging.en.md) · [Crash logs](docs/crash-reports.md) · [Report a problem](https://github.com/timofey-maykov/be7000-openwrt/issues)
- **Development** · [Patches](docs/patches.en.md) · [Build guide](docs/building.en.md) · [Changelog](CHANGELOG.md) · [All releases](https://github.com/timofey-maykov/be7000-openwrt/releases)

<details>
<summary>What has been tested</summary>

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

OpenWrt main r20260929-d958caf, Linux 7.3.8, Wi-Fi backports 7.2, aarch64_cortex-a73 and APK packages. The release includes the installed package manifest and the kernel and module source archive.

Notable items in the image are the qcom-ppe module with PPE acceleration, firewall4 and nftables, PPPoE, dnsmasq-full, WireGuard and AmneziaWG, tc and ifb for shaping, the ath11k (2.4 GHz) and ath12k (5 GHz) drivers with firmware, full wpad, LuCI with https, Russian and Chinese, USB storage support, iperf3. The kmod-ath11k-ahb package was not in the port's profile, I added it. Without it the built-in 2.4 GHz radio is left without a driver.

Services that are not in regular OpenWrt live in overlay-files.

- `be7000-bootconfirm` · at the end of boot confirms the slot to the bootloader and resets the attempt counters
- `bigoverlay` · on first boot moves /overlay to the stock settings partition, see [storage.en.md](docs/storage.en.md)
- `be7000-wifi-defaults` · on a clean install enables both radios with the OpenWrt-BE7000 network
- `be7000-feeds` · brings the kernel modules feed path in line with the hash of the kernel in ROM
- `be7000-romsync` · after an image change resets the copy of the apk database in overlay and reinstalls the user's packages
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
