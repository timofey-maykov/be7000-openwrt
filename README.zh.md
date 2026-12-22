<p align="center"><img src="docs/img/beam-wrt-logo.svg" width="60" height="60" alt=""></p>
<h1 align="center">Beam WRT</h1>
<p align="center"><strong>适用于小米 BE7000 RC06 的 OpenWrt 固件</strong><br>
Linux 7.3.8 &nbsp; · &nbsp; Wi-Fi 7 &nbsp; · &nbsp; IPQ9554</p>
<p align="center">
  <a href="https://github.com/timofey-maykov/be7000-openwrt/releases/tag/v1.6.8"><strong>下载 1.6.8 Universal</strong></a> ·
  <a href="docs/release-notes/v1.6.8.md#中文">更新内容</a> ·
  <a href="#该下载哪个文件">安装</a> ·
  <a href="#文档">文档</a>
</p>

<p align="center"><a href="README.md">Русский</a> · <a href="README.en.md">English</a> · <strong>中文</strong></p>

**系统 → Beam WRT。** LuCI 将设备信息、账户绑定和安装统计集中在同一页面。概览页可直接打开[项目网站](https://beamwrt.cc/)。

**1.6.8** · [远程管理路由器 · SSH / LuCI](docs/remote-management.zh.md)

**1.6.8** · [服务 → Beam WRT 软件包商店](docs/store.zh.md)

<details><summary>在 LuCI 中搜索和构建软件包</summary>

[![Beam WRT 软件包商店](docs/img/store/catalog.png)](docs/store.zh.md)

</details>

> 如果你正在使用 1.6.2 或 1.6.3，请升级到 1.6.8。这两个版本因 PPE 内存泄漏已下架。关闭 BQL 也无法避免该问题。

**以太网 BQL 默认开启。** 它限制发送队列中的字节数，有助于降低网络繁忙时的延迟。在 LuCI 的 **网络 → 硬件加速 → 以太网队列 (BQL)** 中可以查看当前状态和下次启动时的设置，重启前可撤销更改。无需更改硬件 NAT 或 LAN 桥接设置。

<p align="center">
  <a name="支持项目"></a><a href="docs/support.md"><strong>💙 支持项目</strong></a><br>
  <a href="https://web.tribute.tg/d/WDb"><img src="docs/img/support/tribute-rub.svg" height="28" alt="通过 Tribute 捐赠卢布"></a>
  <a href="https://web.tribute.tg/d/WhK"><img src="docs/img/support/tribute.svg" height="28" alt="通过 Tribute 用银行卡捐赠欧元"></a>
  <a href="docs/support.md#crypto"><img src="docs/img/support/crypto.svg" height="28" alt="加密货币 · USDT, ETH, SOL, BTC"></a>
</p>

<table>
<tr>
<td width="50%" valign="top">
<a href="docs/themes.zh.md#nimbus"><picture>
  <source media="(prefers-reduced-motion: reduce)" srcset="docs/img/themes/nimbus-dark.webp">
  <img src="docs/img/themes/nimbus.gif" width="576" alt="内置主题，支持菜单搜索和 OLED 模式。">
</picture></a>
<br><strong><a href="docs/themes.zh.md#nimbus">Nimbus</a></strong> · 内置主题，支持菜单搜索和 OLED 模式。
</td>
<td width="50%" valign="top">
<a href="docs/themes.zh.md#arrakis"><picture>
  <source media="(prefers-reduced-motion: reduce)" srcset="docs/img/arrakis/overview.jpg">
  <img src="docs/img/themes/arrakis.gif" width="576" alt="全新安装或重置后的默认主题，包含四种全景背景和沙暴效果。">
</picture></a>
<br><strong><a href="docs/themes.zh.md#arrakis">Arrakis</a></strong> · 全新安装或重置后的默认主题，包含四种全景背景和沙暴效果。
</td>
</tr>
</table>

<p align="center"><a href="docs/themes.zh.md">对比主题并查看安装方法</a></p>

## 该下载哪个文件

请先将配置备份到电脑，再根据路由器当前运行的固件选择操作。

| 当前固件 | 操作 |
| --- | --- |
| **Beam WRT** | 受支持的布局都可使用 LuCI 在线更新或 [sysupgrade.bin](https://github.com/timofey-maykov/be7000-openwrt/releases/download/v1.6.8/openwrt-qualcommbe-ipq95xx-xiaomi_be7000-squashfs-sysupgrade.bin)<br>[升级](docs/instruction/2-update-zh.txt) |
| **小米原厂固件** | 解压 [be7000-openwrt-v1.6.8.zip](https://github.com/timofey-maykov/be7000-openwrt/releases/download/v1.6.8/be7000-openwrt-v1.6.8.zip)，打开 `instruction-zh.txt`<br>[首次安装](docs/instruction/1-install-zh.txt) |
| **QWRT 或其他固件** | 先确认引导程序与分区大小，请勿运行原厂安装脚本<br>[检查分区](docs/qwrt-install.md) |

同一个 sysupgrade.bin 可升级原厂双槽、QWRT 80 + 28 MiB、#10 中的 111 MiB Beam WRT 1.6.5 测试版，以及 ubootmax 的 108.5 MiB maxpart 分区。111 MiB 必须确认 BUILD=qwrt111-local-test，ubi0 仅有三个卷，依次为 kernel、rootfs、rootfs_data。maxpart 需要一个大小为 `06c80000` 的 `rootfs`、同样的三个卷，以及 `bootloader/maxpart/` 中的替换 U-Boot。已发布的 1.6.8 镜像不会执行 maxpart 的三卷检查，使用该镜像时请手工完成这项检查。固件镜像不包含 U-Boot。单槽无法自动回退。factory.ubi 仅用于原厂分区。 [检查分区](docs/qwrt-install.md) · [maxpart](docs/maxpart-install.zh.md) · [maxpart U-Boot](bootloader/maxpart/README.zh.md)

<details>
<summary>为什么有两个 sysupgrade 文件，如何校验</summary>

手动升级请使用下方文件。1.6.0 更新器使用以 `-universal-sysupgrade.bin` 结尾的副本。1.6.8 中两个文件内容完全相同，使用其中一个即可。

`openwrt-qualcommbe-ipq95xx-xiaomi_be7000-squashfs-sysupgrade.bin`

请将 SHA-256 与以下文件中的值进行核对 [sha256sums.txt](https://github.com/timofey-maykov/be7000-openwrt/releases/download/v1.6.8/sha256sums.txt)。校验失败时请勿使用 `-F` 强制升级。

</details>

## 主要功能

| 用途 | 功能 |
| --- | --- |
| Wi-Fi | 2.4 和 5 GHz，5 GHz 支持 Wi-Fi 7、单射频、双射频和 MLO |
| 网络 | PPPoE、WireGuard、AmneziaWG 和 PPE 硬件 NAT 加速，硬件加速默认关闭 |
| 存储 | USB extroot 保存配置和软件包，可将 Docker 安装到磁盘 |
| 诊断 | 启动日志与[崩溃报告](docs/crash-reports.md)，默认不上传 |

运行 `apk update` 后可安装 Zapret、Zapret 2、Zapret Manager、Steer、Hybrid Failover 和 USB 打印机软件包。Linux 7.3.8 有单独签名的软件源，包含 185 个内核模块软件包，包括 AmneziaWG、WireGuard、ath11k、ath12k 和 PPE。[模块索引](https://timofey-maykov.github.io/be7000-openwrt/feed/targets/qualcommbe/ipq95xx/633d07812d0a02b6c9911f82074f5e29/packages/packages.adb)

## 文档

- **配置** · [功能](docs/features.zh.md) · [配置示例](docs/cookbook.zh.md) · [压缩包说明](docs/instruction/4-features-zh.txt) · [LuCI 主题](docs/themes.zh.md)
- **安装与恢复** · [回退和排障](docs/instruction/3-rollback-and-problems-zh.txt) · [QWRT](docs/qwrt-install.md) · [maxpart](docs/maxpart-install.zh.md) · [maxpart U-Boot](bootloader/maxpart/README.zh.md) · [引导程序](docs/bootloader.zh.md) · [MTD 备份](docs/mtd-backup.md) · [槽位和 extroot](docs/storage.zh.md)
- **测试与诊断** · [性能测试](docs/benchmarks.zh.md) · [启动日志](docs/debugging.zh.md) · [崩溃日志](docs/crash-reports.md) · [反馈问题](https://github.com/timofey-maykov/be7000-openwrt/issues)
- **开发** · [补丁](docs/patches.zh.md) · [构建](docs/building.zh.md) · [更新记录](CHANGELOG.md) · [全部版本](https://github.com/timofey-maykov/be7000-openwrt/releases)

<details>
<summary>测试过的内容</summary>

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

OpenWrt main r20260929-d958caf，Linux 7.3.8，Wi-Fi backports 7.2，aarch64_cortex-a73 架构，使用 APK 软件包。发布页附带软件包清单及内核和模块源码压缩包。

镜像里值得一提的有带 PPE 加速的 qcom-ppe 模块、firewall4 和 nftables、PPPoE、dnsmasq-full、WireGuard 和 AmneziaWG、用于限速的 tc 和 ifb、ath11k (2.4 GHz) 和 ath12k (5 GHz) 驱动及其固件、完整版 wpad、带 https 以及俄文和中文的 LuCI、USB 存储支持、iperf3。移植的配置里原本没有 kmod-ath11k-ahb 软件包，是我加上的。没有它，内置的 2.4 GHz 射频就没有驱动。

普通 OpenWrt 里没有的服务放在 overlay-files 里。

- `be7000-bootconfirm` · 启动结束时向引导程序确认当前槽位，并清零尝试计数
- `bigoverlay` · 首次启动时把 /overlay 搬到原厂设置分区，见 [storage.zh.md](docs/storage.zh.md)
- `be7000-wifi-defaults` · 全新安装时打开两个射频，网络名为 OpenWrt-BE7000
- `be7000-feeds` · 让内核模块软件源的路径和 ROM 里内核的哈希保持一致
- `be7000-romsync` · 镜像更换后重置 overlay 里的 apk 数据库副本，并重新安装用户自己装的软件包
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
