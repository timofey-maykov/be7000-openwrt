<p align="center"><img src="docs/img/beam-wrt-logo.svg" width="60" height="60" alt=""></p>
<h1 align="center">Beam WRT</h1>

<p align="center">
  <a name="支持项目"></a><a href="docs/support.md"><strong>💙 支持项目</strong></a><br>
  <a href="https://web.tribute.tg/d/WDb"><img src="docs/img/support/tribute-rub.svg" height="28" alt="通过 Tribute 捐赠卢布"></a>
  <a href="https://web.tribute.tg/d/WhK"><img src="docs/img/support/tribute.svg" height="28" alt="通过 Tribute 用银行卡捐赠欧元"></a>
  <a href="docs/support.md#crypto"><img src="docs/img/support/crypto.svg" height="28" alt="加密货币 · USDT, ETH, SOL, BTC"></a>
</p>

<p align="center"><strong>适用于小米 BE7000 RC06 的 OpenWrt 固件</strong><br>
Linux 7.3.10 &nbsp; · &nbsp; Wi-Fi 7 &nbsp; · &nbsp; IPQ9554</p>

<p align="center">
  <a href="https://beamwrt.cc/"><strong>Beam WRT 官网</strong></a> ·
  <a href="https://github.com/timofey-maykov/be7000-openwrt/releases/tag/v1.6.12"><strong>下载固件</strong></a> ·
  <a href="#beam-installer">Beam&nbsp;Installer</a> ·
  <a href="docs/release-notes/v1.6.12.md#中文">更新内容</a> ·
  <a href="docs/themes.zh.md">LuCI 主题</a> ·
  <a href="#该下载哪个文件">安装</a> ·
  <a href="#文档">文档</a>
</p>

<p align="center"><a href="README.md">Русский</a> · <a href="README.en.md">English</a> · <strong>中文</strong></p>

## 1.6.12 Slim

本次重新构建的 1.6.12 完善了 LuCI 的中文和英文翻译，涵盖两个频段的 Wi-Fi 配置方案、单固件槽位提示、菜单和 Docker 名称输入提示。连接存储设备失败时会显示简要说明，展开即可查看诊断详情。

首次设置时，如果无线模块和当地可用信道支持，5 GHz 频段会默认使用 160 MHz 频宽。升级会保留原有设置，包括手动选择的 80 MHz。

如果 USB 存储设备中还留有旧版系统脚本（例如 5 GHz Wi-Fi 配置脚本），路由器会核对其内容。确认与已知旧版本一致后，路由器会运行新固件中的脚本。用户自行修改的脚本会保留。

已移除 Beam Guard。商店会立即安装软件包，安装后不再自动回滚，请提前备份设置。

直接使用 apk 即可。优先查找 A73 软件包，未找到时依次查找 A53 和 Generic。内核模块仍须与内核 ABI 完全匹配。

修复了使用 USB extroot 时恢复出厂设置的问题。重置会清除设置和安装的软件包，保留 USB 存储设备系统目录以外的文件。重置前请备份重要数据。

应用程序识别到的系统为 OpenWrt 25.12.6。Beam WRT 版本见 /etc/be7000-release。镜像包含 Linux 7.3.10、ath12k r12 和 PPE r7。

在未启用 extroot 的 1.6.11 上，如果安装了 Zapret Manager r11，请先升级到 r14，否则管理器可能不会列入恢复清单。如果升级后找不到管理器，请在商店重新安装 zapret-manager-beam。

如果 1.6.10 使用 QWRT 80 + 28 MiB 分区且有 KF 分区，请先在 LuCI 的“修复”页面将 beam-layout-guard 升级到 r2。镜像校验失败时切勿强制刷写。

[Beam Home](docs/beam-home.zh.md) · [远程管理路由器 · SSH / LuCI](docs/remote-management.zh.md)

[服务 → Beam WRT 软件包商店](docs/store.zh.md) · [修复](docs/fixes.zh.md)

<details><summary>在 LuCI 中搜索和构建软件包</summary>

[![Beam WRT 软件包商店](docs/img/store/catalog.png)](docs/store.zh.md)

</details>

> 如果你正在使用 1.6.2 或 1.6.3，请升级到 1.6.12。这两个版本因 PPE 内存泄漏已下架。关闭 BQL 也无法避免该问题。

**以太网 BQL 默认开启。** 它限制发送队列中的字节数，有助于降低网络繁忙时的延迟。在 LuCI 的 **网络 → 硬件加速 → 以太网队列 (BQL)** 中可以查看当前状态和下次启动时的设置，重启前可撤销更改。无需更改硬件 NAT 或 LAN 桥接设置。

## LuCI 主题

1.6.12 Slim 默认使用 Nimbus。如需 Arrakis，请在商店安装 luci-theme-arrakis，然后在“系统 → 系统 → 语言和界面”中选择该主题。

| [Arrakis](docs/themes.zh.md#arrakis) · 从商店安装 | [Nimbus](docs/themes.zh.md#nimbus) · 默认主题 |
| :---: | :---: |
| [![Arrakis · 概览](docs/img/arrakis/overview.jpg)](docs/img/arrakis/overview.jpg) | [![Nimbus · 深色模式](docs/img/themes/nimbus-dark.webp)](docs/img/themes/nimbus-dark.webp) |

截图来自虚拟 BE7000 上的 LuCI 1.6.11 Slim，网络数据为示例。点击截图可查看原图。

<details>
<summary>两款主题的手机界面</summary>

<p align="center"><a href="docs/img/arrakis/mobile.jpg"><img src="docs/img/arrakis/mobile.jpg" width="240" alt="Arrakis"></a> <a href="luci-theme-nimbus/screenshots/mobile-dark.png"><img src="luci-theme-nimbus/screenshots/mobile-dark.png" width="240" alt="Nimbus"></a></p>

</details>

### [Beam Home](docs/beam-home.zh.md)

<p align="center"><a href="docs/img/home/zh-dashboard.png"><img src="docs/img/home/zh-dashboard.png" width="240" alt="Beam Home · 概览"></a> <a href="docs/img/home/zh-updates.png"><img src="docs/img/home/zh-updates.png" width="240" alt="Beam Home · 修复"></a></p>

## Beam Installer

[Beam Installer 使用指南（俄语）](scripts/beam-install/README.md)

我为仍在使用小米原厂固件、想换成 Beam WRT 的 BE7000 (RC06) 用户做了这个安装程序。它支持 Windows、macOS 和 Linux。

理论上，只要小米 BE7000 (RC06) 保留原厂分区布局，Beam Installer 就支持从任意版本的小米原厂固件安装 Beam WRT。

我在运行小米原厂固件 1.1.41 的 BE7000 上实际验证了安装过程。

可以在程序里直接选择发布版本，也可以选用电脑上已有的镜像，文件名应以 `squashfs-factory.ubi` 结尾。

安装前请备份设置，并将镜像的 SHA-256 与 `sha256sums.txt` 核对。程序不会自动将本地文件与发布版本进行比对。

如果改过分区或正在使用 [QWRT](docs/qwrt-install.md)，请勿使用此安装程序。

**已经安装了 Beam WRT？** 直接[通过 LuCI 更新](docs/instruction/2-update-zh.txt)即可，无需使用 Beam Installer。

<details>
<summary>Beam Installer 界面示例，下载 1.6.8 镜像</summary>

![Beam Installer 下载进度和日志](scripts/beam-install/screenshots/gui-progress.png)

</details>

## 该下载哪个文件

在[发布页](https://github.com/timofey-maykov/be7000-openwrt/releases)选择 **1.6.12 Slim**，按分区布局选择文件。请分别备份配置和 USB 数据。

| 当前固件 | 操作 |
| --- | --- |
| **Beam WRT** | 受支持的布局都可使用 LuCI 在线更新或 `sysupgrade.bin`<br>[升级](docs/instruction/2-update-zh.txt) |
| **小米原厂固件** | 初次安装可了解 [Beam Installer](#beam-installer)。如果已下载 ZIP，请解压并打开 `instruction-zh.txt`<br>[首次安装](docs/instruction/1-install-zh.txt) |
| **QWRT 或其他固件** | 先确认引导程序与分区大小，请勿运行原厂安装脚本<br>[检查分区](docs/qwrt-install.md) |

同一个 sysupgrade.bin 可升级原厂双槽、QWRT 80 + 28 MiB、#10 中的 111 MiB Beam WRT 1.6.5 测试版，以及 ubootmax 的 108.5 MiB maxpart 分区。111 MiB 必须确认 BUILD=qwrt111-local-test，ubi0 仅有三个卷，依次为 kernel、rootfs、rootfs_data。maxpart 需要一个大小为 `06c80000` 的 `rootfs`、同样的三个卷，以及`bootloader/maxpart/` 中的替换 U-Boot。1.6.8 到 1.6.11 不执行 maxpart 的三卷检查：使用其中任何一个镜像时，请在运行中的系统上手工完成这项检查。1.6.12 是第一个带这项检查的发布：受保护的镜像是指定 sha256 b7a0e71a7fcedae0d0326fc7c190d9a2bee0dbe1e268bc1e60b0a33e3adefde4 的已发布 1.6.12 文件 openwrt-qualcommbe-ipq95xx-xiaomi_be7000-squashfs-sysupgrade.bin；sha256 不同的任何 1.6.12 构建都必须手工完成这项检查。固件镜像不包含 U-Boot。单槽无法自动回退。factory.ubi 仅用于原厂分区。 [检查分区](docs/qwrt-install.md) · [maxpart](docs/maxpart-install.zh.md) · [maxpart U-Boot](bootloader/maxpart/README.zh.md)

<details>
<summary>如何验证固件</summary>

从 1.6.8、1.6.9、1.6.10 或 1.6.11 升级时请使用以下文件。保持 extroot 连接，启动后检查 `/overlay` 的挂载来源和软件包恢复情况。

`openwrt-qualcommbe-ipq95xx-xiaomi_be7000-squashfs-sysupgrade.bin`

请将 SHA-256 与以下文件中的值进行核对 `sha256sums.txt`。校验失败时请勿使用 `-F` 强制升级。

</details>

## 主要功能

| 用途 | 功能 |
| --- | --- |
| Wi-Fi | 2.4 和 5 GHz，5 GHz 支持 Wi-Fi 7、单射频、双射频和 MLO |
| 网络 | PPPoE、WireGuard、AmneziaWG 和 PPE 硬件 NAT 加速，硬件加速默认关闭 |
| 存储 | USB extroot 保存配置和软件包，可将 Docker 安装到磁盘 |
| 诊断 | 启动日志与[崩溃报告](docs/crash-reports.md)，默认不上传 |

Linux 7.3.10 的目标软件源包含 196 个已签名的 APK 文件。安装内核模块前请核对完整 ABI。 `7.3.10~d1612314de91e93cef8bb13dae47aa1b-r1` · [软件包商店](docs/store.zh.md)

## 文档

- **配置** · [功能](docs/features.zh.md) · [配置示例](docs/cookbook.zh.md) · [压缩包说明](docs/instruction/4-features-zh.txt) · [LuCI 主题](docs/themes.zh.md)
- **安装与恢复** · [Beam Installer](#beam-installer) · [回退和排障](docs/instruction/3-rollback-and-problems-zh.txt) · [QWRT](docs/qwrt-install.md) · [maxpart](docs/maxpart-install.zh.md) · [maxpart U-Boot](bootloader/maxpart/README.zh.md) · [引导程序](docs/bootloader.zh.md) · [MTD 备份](docs/mtd-backup.md) · [槽位和 extroot](docs/storage.zh.md)
- **测试与诊断** · [性能测试](docs/benchmarks.zh.md) · [启动日志](docs/debugging.zh.md) · [崩溃日志](docs/crash-reports.md) · [反馈问题](https://github.com/timofey-maykov/be7000-openwrt/issues)
- **开发** · [补丁](docs/patches.zh.md) · [构建](docs/building.zh.md) · [更新记录](CHANGELOG.zh.md) · [全部版本](https://github.com/timofey-maykov/be7000-openwrt/releases)

<details>
<summary>测试过的内容</summary>

在启用了 USB extroot 的小米 BE7000 实机上，我们通过 sysupgrade 从 1.6.12 Slim 的早期构建升级至正式版。首次启动及再次重启后，双频 Wi-Fi、互联网和 Hybrid Failover 均正常工作。33 个配置文件和全部 286 个已安装软件包的版本保持不变。

虚拟路由器分别从 1.6.8、1.6.9、1.6.10 和 1.6.11 升级，启用和未启用 USB extroot 的八种组合均通过首次启动和两次重启测试。

还验证了从 1.6.10 升级的两种布局，包括 Beam WRT 合并槽位及带 KF 分区的 QWRT 80 + 28 MiB。QWRT 通过 LuCI 上传并校验镜像，测试环境模拟了写入闪存的过程。

**早期版本的结果**

已在原厂分区的 BE7000 上通过内置更新程序从 1.6.2 升级到 1.6.4，设置和 extroot 上的 277 个软件包全部保留。两个 Wi-Fi 频段、PPPoE、Hybrid Failover 和 AmneziaWG 均正常工作。[PPE 上传测试](docs/benchmarks.zh.md#ppe)未复现内存泄漏。QWRT 单槽布局仅做了本地验证，下方数据来自早期版本。

我自己的板子是 RC06，IPQ9554 rev 1.1，原厂固件 1.1.38，1 GB 内存。

- 系统 25 秒启动完成，LuCI 和 SSH 都能进。
- 千兆口用 iperf3 测，双向都在 940 Mbit/s 左右，没有 CRC 错误，也不丢包。
- 2.5 Gbit/s 口。有一位用户跑通了 2500 Mbit/s 的连接，一个方向过了 72 GB，另一个方向 30 GB，没有错误。我自己的板子只测过 100 和 1000。
- 2.4 和 5 GHz Wi-Fi 以 Wi-Fi 6 模式工作，能读到 ART 分区里的校准数据，5 GHz 的 TLMM6 和 TLMM7 修正已经生效。
- 接入点模式下的 Wi-Fi 7 (EHT80) 能用，用笔记本测过。macOS 显示 PHY Mode 802.11be，36 信道 80 MHz，iperf3 945 Mbit/s。5 GHz 自动选信道也正常。
- 国家代码设成 RU 时，QCN9274 的射频固件自己会禁用 802.11be (`iw reg get` 里能看到 NO-EHT)，接入点就按 Wi-Fi 6 工作。这是射频固件的决定，不是驱动的问题。从 1.4.0 开始，5 GHz 模式块里会提示这一点，旁边有个按钮，只给 5 GHz 设成 US。
- MLO 网络几秒钟就能启动，低频段射频在 36 信道使用 160 MHz，高频段射频在 149 信道使用 80 MHz，已验证网络启动和 Wi-Fi 7 笔记本通过一条链路连接，尚未验证同一客户端同时使用两条链路。
- 真实线路上的 PPPoE、保留设置和已启用服务列表的 sysupgrade、WireGuard 和 AmneziaWG (模块和 awg 工具都是按这个内核编译的)。

</details>

<details>
<summary>已知问题</summary>

- **1.3.0 之前部分板子上的以太网问题。** 网口有连接，但路由器一帧都收不到。原因是内核通过 RPM 请求了 l2 稳压器，1.3.0 已经修好，详情见 [patches.zh.md](docs/patches.zh.md)。如果你的板子上网线还是不通，请到 [issue #1](https://github.com/timofey-maykov/be7000-openwrt/issues/1) 或 4PDA 帖子里反馈。可以先通过 Wi-Fi 连进去 (网络 OpenWrt-BE7000，密码 be7000openwrt)。
- 在双射频和 MLO 模式下，每个射频只分到一半天线，所以单台设备的速度比单射频模式慢。模式在 网络, 无线 页面上选，或者用 be7000-5g-split mode 命令切换，详情见 [patches.zh.md](docs/patches.zh.md)。
- /overlay 只有大约 20 MB 空间。要装大东西，最好用 be7000-extroot 命令把它搬到 USB 上。
- 内核用的是主线的 qcom-ppe，不是厂商的 NSS。PPE 上的硬件 NAT 加速在 1.4.0 里加上了，已经测试过并能正常工作，默认关闭。
- 这个移植落后于 OpenWrt main，更新基础版本时可能需要重做补丁。

</details>

<details>
<summary>镜像里有什么</summary>

OpenWrt main r20260929-d958caf · Linux 7.3.10 · Wi-Fi backports 7.2 · aarch64_cortex-a73 · APK · [构建与验证](scripts/rc5/README.md)

镜像里值得一提的有带 PPE 加速的 qcom-ppe 模块、firewall4 和 nftables、PPPoE、dnsmasq-full、WireGuard 和 AmneziaWG、用于限速的 tc 和 ifb、ath11k (2.4 GHz) 和 ath12k (5 GHz) 驱动及其固件、完整版 wpad、带 https 以及俄文和中文的 LuCI、USB 存储支持、iperf3。移植的配置里原本没有 kmod-ath11k-ahb 软件包，是我加上的。没有它，内置的 2.4 GHz 射频就没有驱动。

普通 OpenWrt 里没有的服务放在 overlay-files 里。

- `be7000-bootconfirm` · 启动结束时向引导程序确认当前槽位，并清零尝试计数
- `bigoverlay` · 首次启动时把 /overlay 搬到原厂设置分区，见 [storage.zh.md](docs/storage.zh.md)
- `be7000-wifi-defaults` · 全新安装时打开两个射频，网络名为 OpenWrt-BE7000
- `be7000-feeds` · 让内核模块软件源的路径和 ROM 里内核的哈希保持一致
- `be7000-romsync` 在升级后比对系统文件并恢复兼容的软件包。从软件源下载需要联网。
- `be7000-bootlog` · 把启动日志写到闪存里 (crash_syslog)，见 [debugging.zh.md](docs/debugging.zh.md)
- `79_be7000_stale_modules` · 在 preinit 阶段把上一个镜像留下的内核模块挪开，免得它们盖住 ROM 里的模块
- `be7000-stock-import` · 从原厂固件安装后的第一次启动时，从原厂固件里取出 Wi-Fi、上网连接和路由器地址
- `be7000-5g-split` · 5 GHz 的几种模式 (单射频、双射频和 MLO)，在驱动加载前准备好模式
- `be7000-extroot` · 把 /overlay 搬到 USB 磁盘上，更新后也留在那里
- `be7000-ppe` · 在模块加载前，把 PPE 网桥加速的选择写进模块参数
- `be7000-slots` · 显示各个槽位里装的是什么，切换启动槽位，对应 系统, 槽位 页面
- `be7000-docker` · 把 Docker 安装到磁盘，并为容器设置防火墙和 DNS，命令有 setup、firewall、diag
- `be7000-update` · 检查并安装新版本，每天提示一次是否有新版本发布
- `be7000-leds` · 指示灯的状态触发器，LED 配置页面中的 状态（Beam WRT），以及琥珀色 2.4 GHz Wi-Fi 指示灯

</details>

<details>
<summary>许可证 · 致谢</summary>

patches 里的补丁和 Linux 内核一样，按 GPL-2.0-only 发布。脚本和文字随便用。镜像由 OpenWrt 源码、kravasuper 的移植、这些补丁以及 awg-feed 里的软件包编译而成。版本和配置列在 config.buildinfo 和 feeds-pins.txt 里。

带链接的完整名单在 LuCI 的 系统, 致谢 页面上，SSH 登录欢迎信息里也是同一份名单。特别感谢 zerc00l 提供路由器的远程访问，以太网不通的原因就是在那块板子上找到的，后来在他那块使用 ESMT 闪存的新板子上，通过 UART 找到了让这类路由器有时无法启动的错误。也感谢 kravasuper，所有东西都建立在他的移植上。感谢所有在 GitHub issues 中提供帮助的人：BurmecianKnight、KaMaToZzz、zh8416、xiaoqi2020 和 tera2null。

</details>
