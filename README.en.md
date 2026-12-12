<img src="docs/img/beam-wrt-logo.svg" alt="" width="72" height="72" align="left">

# Beam WRT

Firmware for the Xiaomi BE7000 based on OpenWrt.
<br clear="left">

[Русская версия](README.md) · [中文](README.zh.md) · <a href="#support-the-project"><img alt="Support the project" src="https://img.shields.io/badge/Support%20the%20project-Boosty%20%C2%B7%20crypto-F15F2C?style=flat-square"></a>

Beam WRT is OpenWrt for the Xiaomi BE7000 RC06, with Linux 7.3.8. It boots directly from flash without kexec. The same upgrade image supports the factory dual-slot and single-slot QWRT layouts. Bootloader rollback is available on the factory layout.

[Beam WRT features](docs/features.en.md)

Since 1.4.0 it is based on OpenWrt main (commit d958caf, September 29, 2026) with the kravasuper port on top, as the patch series in patches/port. Up to 1.4.0 the build sat on the kravasuper branch xiaomi_be7000, commit 790d036a. On top of it I added fixes to the Ethernet driver, without which the system on my board never got as far as the network ([patches.en.md](docs/patches.en.md)), and a set of services that make life with two slots and the factory bootloader predictable.

The current version is **[1.6.1 Universal](https://github.com/timofey-maykov/be7000-openwrt/releases/tag/v1.6.1)**. The release has the images, an installation archive and `sha256sums.txt`.

## Contents

- [What has been tested](#what-has-been-tested)
- [Known issues](#known-issues)
- [Installation, updating, rollback](#installation-updating-rollback)
- [What is in the image](#what-is-in-the-image)
- [Documentation](#documentation)
- [LuCI themes](#luci-themes)
- [License](#license)
- [Thanks](#thanks)
- [Support the project](#support-the-project)

## What has been tested

I tested the 1.6.1 kernel in the spare slot on a factory-layout BE7000. Both Wi-Fi bands, PPPoE and Hybrid Failover worked. The extroot settings and packages were preserved and the router returned to the working slot automatically. Single-slot QWRT was checked locally. The measurements below are from earlier builds.

My own board is an RC06, IPQ9554 rev 1.1, stock firmware 1.1.38, 1 GB of RAM.

- The system boots in 25 seconds and gets to LuCI and SSH.
- The gigabit port gives about 940 Mbit/s in both directions with iperf3, no CRC errors and no loss.
- The 2.5 Gbit/s ports. For one owner a 2500 Mbit/s link worked, 72 GB went through the port in one direction and 30 in the other without errors. On my own board I only tested 100 and 1000.
- Wi-Fi 2.4 and 5 GHz work as Wi-Fi 6, calibration from the ART partition is picked up, the TLMM6 and TLMM7 fix for 5 GHz is applied.
- Wi-Fi 7 (EHT80) in access point mode works, tested with a laptop. macOS shows PHY Mode 802.11be, channel 36 at 80 MHz, iperf3 945 Mbit/s. Automatic channel selection on 5 GHz also works.
- With country RU the QCN9274 radio firmware itself forbids 802.11be (NO-EHT shows up in `iw reg get`), and the access point runs as Wi-Fi 6. This is a decision of the radio firmware, not the driver. Since 1.4.0 the 5 GHz mode block warns about it, and a button next to it sets US for 5 GHz only.
- The MLO network starts in a few seconds, the lower radio on channel 36 at 160 MHz, the upper one on 149 at 80 MHz, network startup and a Wi-Fi 7 laptop connection on one link have been tested, simultaneous use of two links by one client has not been verified.
- PPPoE on a live line, sysupgrade keeping settings and the list of enabled services, WireGuard and AmneziaWG (the module and the awg utility are built for this kernel).

## Known issues

- **Ethernet on some boards before 1.3.0.** The ports brought up a link, but the router did not receive a single frame. The cause was the kernel's RPM request for the l2 regulator, fixed in 1.3.0, details in [patches.en.md](docs/patches.en.md#ethernet-reception-on-some-boards). If the cable still does not work on your board, write in [issue #1](https://github.com/timofey-maykov/be7000-openwrt/issues/1) or in the 4PDA thread, you can get in over Wi-Fi (network OpenWrt-BE7000, password be7000openwrt).
- In the two-radio and MLO modes each radio gets half of the antennas, so one device is slower than in one-radio mode. The mode is chosen on Network, Wireless or with be7000-5g-split mode, details in [patches.en.md](docs/patches.en.md#two-radios-on-5-ghz).
- There is about 20 MB of space for /overlay. For anything large it is better to move it to USB with the be7000-extroot command.
- The kernel uses the mainline qcom-ppe rather than the vendor NSS. Hardware NAT offload on the PPE came in 1.4.0, it is tested and works, and it is off by default.
- The port lags behind OpenWrt main, updating the base may require reworking the patches.

## Installation, updating, rollback

Everything is described step by step in [docs/instruction](docs/instruction), the release archive contains the same files.

- [installing from stock](docs/instruction/1-install-en.txt)
- [updating](docs/instruction/2-update-en.txt), including from the System, Build update page
- [rollback to stock and what to do if something went wrong](docs/instruction/3-rollback-and-problems-en.txt)
- [firmware features](docs/instruction/4-features-en.txt), packages, 5 GHz modes and MLO, stock settings import, slots, offload, USB storage, Docker

To update an existing Beam WRT installation on either supported layout, use `openwrt-qualcommbe-ipq95xx-xiaomi_be7000-squashfs-sysupgrade.bin`. For a first install from Xiaomi stock firmware, get `be7000-openwrt-v1.6.1.zip`, which contains the factory UBI and installer. For a first install on single-slot QWRT, follow the [QWRT guide](docs/qwrt-install.md). Back up your settings before updating. Version 1.6.1 fixes extroot activation on the first boot after an update.

Do not touch the bootloader (0:APPSBL and 0:APPSBL_1) under any circumstances, it is the only place where the board can be killed for good.

## What is in the image

OpenWrt main r20260929-d958caf, Linux 7.3.8, Wi-Fi backports 7.2, aarch64_cortex-a73 and APK packages. The release includes the installed package manifest and the kernel and module source archive.

Notable items in the image are the qcom-ppe module with PPE acceleration, firewall4 and nftables, PPPoE, dnsmasq-full, WireGuard and AmneziaWG, tc and ifb for shaping, the ath11k (2.4 GHz) and ath12k (5 GHz) drivers with firmware, full wpad, LuCI with https, Russian and Chinese, USB storage support, iperf3. The kmod-ath11k-ahb package was not in the port's profile, I added it. Without it the built-in 2.4 GHz radio is left without a driver.

Services that are not in regular OpenWrt live in overlay-files.

| Service | What it does |
|--------|-----------|
| be7000-bootconfirm | at the end of boot confirms the slot to the bootloader and resets the attempt counters |
| bigoverlay | on first boot moves /overlay to the stock settings partition, see [storage.en.md](docs/storage.en.md) |
| be7000-wifi-defaults | on a clean install enables both radios with the OpenWrt-BE7000 network |
| be7000-feeds | brings the kernel modules feed path in line with the hash of the kernel in ROM |
| be7000-romsync | after an image change resets the copy of the apk database in overlay and reinstalls the user's packages |
| be7000-bootlog | writes a boot log to flash (crash_syslog), see [debugging.en.md](docs/debugging.en.md) |
| 79_be7000_stale_modules | in preinit moves aside kernel modules from the previous image so they do not shadow the modules from ROM |
| be7000-stock-import | on the first boot after an install from stock takes Wi-Fi, the internet connection and the router address from there |
| be7000-5g-split | the 5 GHz modes, one radio, two radios and MLO, prepares the mode before the driver loads |
| be7000-extroot | moves /overlay to a USB disk and keeps it there across updates |
| be7000-ppe | copies the PPE bridge offload choice into the module options before the module loads |
| be7000-slots | shows what the slots hold and switches the boot, the System, Slots page |
| be7000-docker | installs Docker on a disk and sets up the firewall and DNS for the containers, commands setup, firewall, diag |
| be7000-update | checks for and installs new versions, tells you once a day about a new release |
| be7000-leds | state triggers for the LEDs, State (Beam WRT) on the LED Configuration page, and the amber Wi-Fi 2.4 GHz LED |

After `apk update`, you can install Zapret, Zapret 2, Zapret Manager, Steer, Hybrid Failover and USB printer packages. The signed Linux 7.3.8 ABI feed contains 185 kernel module packages, including AmneziaWG, WireGuard, ath11k, ath12k and PPE. [Module index](https://timofey-maykov.github.io/be7000-openwrt/feed/targets/qualcommbe/ipq95xx/825a9d3c0166c5993030446b09619906/packages/packages.adb)

## Documentation

- [features.en.md](docs/features.en.md), what the firmware can do and how it differs from others
- [cookbook.en.md](docs/cookbook.en.md), recipes, modem, phone over USB, Docker, 5 GHz modes and MLO, settings from stock, slots, updating
- [benchmarks.en.md](docs/benchmarks.en.md), measurements and how to repeat them
- [patches.en.md](docs/patches.en.md), what was added to the port and why, patches in progress
- [bootloader.en.md](docs/bootloader.en.md), flash slots, how the bootloader picks a slot, when it brings up the network
- [storage.en.md](docs/storage.en.md), space for settings and packages, the volume shared with stock, moving to USB
- [building.en.md](docs/building.en.md), how the firmware is built in CI and how to build it yourself
- [debugging.en.md](docs/debugging.en.md), how to find the cause without UART, the boot log in flash
- [Crash reports](https://github.com/timofey-maykov/be7000-openwrt/blob/v1.6.1/docs/crash-reports.md), how to opt in to summaries or full logs and retrieve a log after reboot. Uploads are off by default.
- [CHANGELOG.en.md](CHANGELOG.en.md), what changed from version to version

## LuCI themes

I made my own theme for LuCI, Nimbus. It has the menu on the left, quick search across pages, light and dark schemes, and it looks fine on a phone. Sources, screenshots and installation instructions are in the [luci-theme-nimbus](luci-theme-nimbus) folder, a ready package is in the releases. The theme is not tied to the BE7000 and installs on any OpenWrt with LuCI 23.05 and newer. The theme interface is in Russian, English and Chinese.

Version 1.6.0 refreshes the Overview. Home Network cards sit alongside the standard LuCI sections and actions. OLED mode is also applied to the login page.

![Nimbus](luci-theme-nimbus/screenshots/overview-dark.png)

[Arrakis](docs/arrakis.md) is an optional Dune fan theme with four backgrounds, a traffic graph, Wi-Fi clients and page search. You can pause the effects. Sound is off by default. Run `apk update && apk add --upgrade luci-theme-arrakis` and select Arrakis under **System → System → Language and Style**. Nimbus can stay installed.

![Arrakis](docs/img/arrakis/overview.jpg)

## License

The patches in patches are distributed under GPL-2.0-only, like the Linux kernel. The scripts and text can be used however you like. The images are built from OpenWrt sources, the kravasuper port, these patches and packages from awg-feed. Versions and config are listed in config.buildinfo and feeds-pins.txt.

## Thanks

The full list with links is on the System, Credits page in LuCI, and the same list is in the SSH login greeting. Special thanks to zerc00l for remote access to the router. The cause of the dead Ethernet was found on that board, and on his new board with an ESMT flash UART showed the bug that sometimes kept such routers from booting. And to kravasuper for the port everything stands on. Thanks to everyone who helped in the GitHub issues, BurmecianKnight, KaMaToZzz, zh8416, xiaoqi2020 and tera2null.

## Support the project

The build is made in spare time. That means debugging on other people's boards, dozens of test images and CI. If it was useful to you, you can support the work. Thank you!

<a href="https://boosty.to/itnitro"><img alt="Boosty" src="https://img.shields.io/badge/Boosty-itnitro-F15F2C?style=for-the-badge&logo=boosty&logoColor=white"></a>

| Method | Details |
|------|-----------|
| <img alt="USDT TON" src="https://img.shields.io/badge/USDT-TON-26A17B?style=for-the-badge&logo=tether&logoColor=white"> | `UQBZhwBuZCgQOtrgRGMu4PKiiOcf9dTKxRpapZt1oDn0m3yH` |
| <img alt="USDT ETH ERC-20" src="https://img.shields.io/badge/USDT%20%2F%20ETH-ERC--20-627EEA?style=for-the-badge&logo=ethereum&logoColor=white"> | `0xeb05803030afB64C903C7BfB79d18957efD6bcCd` |
| <img alt="SOL" src="https://img.shields.io/badge/SOL-Solana-9945FF?style=for-the-badge&logo=solana&logoColor=white"> | `GcKxgUeSfKnsPL9iEaYKJArosfYKMtE4W5wVDdHrRVTu` |
| <img alt="BTC" src="https://img.shields.io/badge/BTC-Bitcoin-F7931A?style=for-the-badge&logo=bitcoin&logoColor=white"> | `bc1qcyd3kaa3y2cv2yn90rsa628y3ptz56zs05z2jq` |
| <img alt="WeChat" src="https://img.shields.io/badge/WeChat-itnitro-07C160?style=for-the-badge&logo=wechat&logoColor=white"> | `itnitro` |

<img src="docs/img/wechat-itnitro-qr.jpg" alt="WeChat itnitro" width="200">
