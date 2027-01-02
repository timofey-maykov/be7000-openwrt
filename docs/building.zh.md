# 构建

[Русский](building.md) · [English](building.en.md)

**1.6.12 Slim** · [在手机上使用 Beam Home](beam-home.zh.md)

[构建与验证](../scripts/rc5/README.md) · Linux 7.3.10 · O2 + LZMA · 196 APK

`7.3.10~d1612314de91e93cef8bb13dae47aa1b-r1`

构建 1.6.12 需要已签名的 PPE r7 和 wpad r4 软件包。请核对 extroot 上已知旧版脚本的清单。输入文件和软件源校验步骤见[构建指南](../scripts/rc5/README.md)。

## 构建 1.6.11

构建 1.6.11 时请使用 r12 输入集，按 [`rc2-r12-inputs.sha256`](../scripts/rc5/rc2-r12-inputs.sha256) 校验。固件仅内置原生 ath12k r12，索引与模块的 ABI 必须一致。保留内部 RC 路径以便复现。以下章节对应旧版。

在虚拟路由器上分别从 1.6.8、1.6.9 和 1.6.10 直接升级，启用和未启用 extroot 的六种组合均通过首次启动和重启检查。共 135 个阶段，包含六次中断 USB 迁移后的恢复，以及未安装修复包的 1.6.8 升级。

## Beam WRT 1.6.8 · GitHub Actions · Linux 7.3.8

**SSH 和软件包构建。** 内置已签名的 Dropbear 2026.95-r2，修复通过 SSH 重启服务的问题。构建 collectd 温度模块时，仅在启用 iptables 插件时引入相关库。构建日志显示最早的错误。

1.6.8 由 GitHub Actions 应用补丁 0924 并重新构建内核，校验 185 个签名模块及内核 ABI。公开软件源及 sysupgrade 镜像通过验证后才发布版本。

## Beam WRT 1.6.7 · GitHub Actions · Linux 7.3.8

保留 1.6.4 的 PPE 内存泄漏修复。重新构建内核后 ABI 不变，继续使用原有签名模块，包括 AmneziaWG。 [0924](../patches/linux738/0924-esmt-qpic-readid.patch) · [DTB / ABI](../scripts/linux738/verify-rc06.py)

## Beam WRT 1.6.6 · GitHub Actions · Linux 7.3.8

[1.6.6 构建脚本](../scripts/linux738/maintenance.sh) 校验 1.6.4 的镜像和源码哈希，保留内核并验证原有模块的软件包签名。脚本更新 Arrakis 签名包，加入 BQL 开关和 extroot、Docker 修复，再解包检查新镜像。

1.6.6 加入软件包商店，更新附加组件，应用无线及 QWRT 补丁。构建时测试 5 GHz 模式切换和 111 MiB 分区的 UBI 卷检查。[分区测试](../scripts/linux738/test-qwrt111.sh)

## Beam WRT 1.6.4 · GitHub Actions · Linux 7.3.8

完整构建以 1.6.1 为基础，保留了 1.6.3 的 extroot 修复。模块集标识包含内核配置和修复后 `edma_tx.c` 的 SHA-256。构建时检查缓冲区释放，并比对镜像内的 PPE 模块与编译结果。

[1.6.4 模块索引](https://timofey-maykov.github.io/be7000-openwrt/feed/targets/qualcommbe/ipq95xx/633d07812d0a02b6c9911f82074f5e29/packages/packages.adb)包含已修复的 `kmod-qcom-ppe-7.3.8-r3`。1.6.2 和 1.6.3 已下架，旧版软件源仅供已有设备使用。新构建请使用 [1.6.4 构建脚本](../scripts/linux738/build.sh)。

## Beam WRT 1.6.3 · GitHub Actions · Linux 7.3.8

沿用 1.6.2 的 Linux 7.3.8 内核和已签名的模块软件源。 [1.6.3 构建脚本](https://github.com/timofey-maykov/be7000-openwrt/blob/v1.6.3/scripts/linux738/maintenance.sh) 校验 1.6.2 镜像和源码，保留 FIT 并验证软件包签名，更新 `be7000-romsync` 和版本信息，生成 SquashFS 并[测试主题迁移](../scripts/linux738/test-romsync.sh)。手动运行 GitHub Actions 不会发布固件。推送标签 `v1.6.3` 后，镜像站和软件源通过检查才会发布。

## Beam WRT 1.6.2 · GitHub Actions · Linux 7.3.8

1.6.2 的内核 ABI 已更改，请使用单独的[模块索引](https://timofey-maykov.github.io/be7000-openwrt/feed/targets/qualcommbe/ipq95xx/784a864fd87cd379af11608e45a6fc6b/packages/packages.adb)。请从与当前固件匹配的软件源安装模块。

在 Actions 中选择 [Beam WRT Linux 7.3.8](../.github/workflows/linux738.yml)，点击 Run workflow。手动验证使用临时密钥，不会发布固件或更新软件源。正式发布 1.6.x 版本需要从 `v1.6.2` 开始的标签、`docs/release-notes/` 中的版本说明和 1.6.1 已信任的 APK 签名密钥。

[构建脚本](../scripts/linux738/build.sh) 从固定版本的源码编译内核和模块，以 1.6.1 根文件系统为基础安装已签名的 Arrakis 软件包。内核启用高通随机数生成器驱动，设备树禁用未使用的 QCE 节点，模块按 ABI 单独存放。更新主题包时，请同步更新 Actions 中的 `templates` 提交版本，构建时会对比软件包与仓库中的文件。

[镜像测试](../scripts/linux738/test-themes.sh) 编译主题模板，验证全新安装或恢复出厂设置后默认选择 Arrakis，保留配置升级时沿用原有主题。

## 1.6.1 的构建

Beam WRT 1.6.1 在本地构建，使用 Linux 7.3.8 和 Wi-Fi backports 7.2。发布包 `beam-wrt-v1.6.1-linux7.3.8-source.tar.zst` 包含已准备好的内核与无线源码树、构建配置、DTS 和外部模块源码。`replay/` 中的脚本引用了当时构建机器上的路径。[1.6.1 源码](https://github.com/timofey-maykov/be7000-openwrt/releases/tag/v1.6.1)

`linux-7.3.8` 源码树已包含[补丁 0921](patches.zh.md)。`replay/` 目录提供补丁副本和 `assemble-1.6.1.sh`。该脚本使用 1.6.0 的根文件系统、更新后的 FIT 内核镜像和 Nimbus 软件包，以及 `v1.6.1` 标签中的覆盖文件。内核模块 ABI 与 1.6.0 相同。

检查 Wi-Fi 改动时请使用已准备好的 `ath-backports/` 源码树。`replay/external-replay.sh` 需要 `/out/backports-prepared.tar.gz` 和 `/out/instrument.py`。源码包不包含这两个文件，仅靠源码包无法从头执行这一步。

内核模块（包括 AmneziaWG）按内核 ABI 构建和发布。[7.3.8 软件包索引](https://timofey-maykov.github.io/be7000-openwrt/feed/targets/qualcommbe/ipq95xx/825a9d3c0166c5993030446b09619906/packages/packages.adb)

## 早期 Linux 6.18 版本

下面是 `.github/workflows/build.yml` 使用的 OpenWrt 构建流程。已发布的 Linux 7.3.8 固件所用源码见上面的压缩包。

- 手动运行（Actions, Build, Run workflow）会按 `config.buildinfo` 构建所有软件包，用 `APK_SIGNING_KEY` secret 里的密钥给索引签名，然后把软件源推到 gh-pages 分支。
- 推送 `v1.2.6` 这样的 tag 会做同样的事，另外还会构建固件，把安装脚本和说明打进压缩包，计算校验和，并创建 Release。Release 的说明文字取自 `docs/release-notes/<tag>.md`。
- 不经过 Actions artifacts，只用 git 和 Release。编译器的结果在两次运行之间用 ccache 缓存。
- 内核模块发布到以内核配置哈希命名的目录 `feed/targets/qualcommbe/ipq95xx/<hash>/packages/`。构建时镜像会把自己的哈希写进 `customfeeds.list`，所以内核配置变了以后，旧镜像仍然能找到匹配的模块。

如果想自己构建，顺序如下，和 `.github/workflows/build.yml` 里的一样。先取 openwrt/openwrt 源码树，检出 patches/port/BASE 里的提交，然后执行 `git am patches/port/*.patch`，这就是 kravasuper 移植版。软件源检出 feeds-pins.txt 里的提交。内核补丁从 patches 放到 target/linux/qualcommbe/patches-6.18，ath12k 补丁从 patches/mac80211-ath12k 放到 package/kernel/mac80211/patches/ath12k，mac80211 补丁从 patches/mac80211-subsys 放到 package/kernel/mac80211/patches/subsys，源码树的改动从 patches/tree 用 patch -p1 打上，说明见 [patches.zh.md](patches.zh.md)。在源码树根目录放一个 version 文件，内容是 r20260929-d958caf，没有它 apk 构建不了 base-files。overlay-files 放到 files，awg-feed 和 luci-theme-nimbus 放在旁边。配置用 config.buildinfo，然后执行 make defconfig 和 make world。最好在 Docker 里用 debian 构建，源码放在 Docker volume 里，不要放在 macOS 的磁盘上，那里的文件系统不区分大小写，会弄丢内核文件。如果改了内核配置，树外模块（mac80211、amneziawg）也要重新构建，否则它们还是给旧内核编的。

```
grep -E "^(kmod-ath11k-ahb|kmod-ath12k|kmod-qcom-ppe|wpad-mbedtls|luci-ssl) " *.manifest
```

镜像可以用 scripts/ubi_extract.py 脚本解开（卷 1 是 squashfs）。

从 `debug-*` tag 出来的调试版本会作为 pre-release 发布，不发布软件源，只构建镜像，不构建软件源用的模块包，所以大约半小时就能完成。

第二个 workflow `.github/workflows/hybrid-failover-feed.yml` 维护一个单独的 hybrid-failover 软件源。它每三个小时查看一次 openwrt-hybrid-failover 的最新 release，如果比软件源里的新，就用项目自己的打包脚本构建 aarch64_cortex-a73 的软件包。索引用同一个密钥签名，放到 `feed/hybrid-failover/aarch64_cortex-a73/`。也可以在 Actions 里手动启动。它从 main 分支运行，因为 GitHub 要求定时任务必须这样。

LuCI 的翻译放在 `i18n`，英文是 `be7000.en.po`，中文是 `be7000.zh-cn.po`，编译好的 `.lmo` 文件和其他固件文件放在一起。`scripts/i18n-check.sh` 会检查我们页面上的每个字符串在两种语言里都有翻译。

GitHub Actions 在提交 PR 和构建固件之前运行 LuCI i18n，检查 `_()` 中的俄语字符串、菜单标题、英语和中文翻译、格式占位符以及 LMO 文件与源文件的一致性。本地完整检查请运行 `scripts/i18n-check.sh /path/to/po2lmo`，不带参数时仅检查源文件。请使用 `feeds-pins.txt` 中指定的 LuCI 版本提供的 `po2lmo`。

## 验证已发布的软件源

GitHub Pages 部署成功后，[软件源检查](../.github/workflows/verify-pages-feed.yml)会将整个 `feed/` 目录与上次验证成功的版本比较。仅通过 apk 实际使用的网址下载新增或修改的文件，并与 Git 核对大小和内容。之前跳过或失败的检查所涉及的更改也会包含在内。

每天 01:37 UTC（北京时间 09:37）以及发布固件之前执行全量检查。手动运行默认检查全部文件。若上次验证记录不可用，也会执行全量检查。若只需检查变更，可在 Actions 中勾选 `incremental` 或在下方命令末尾添加 `--incremental`。

可在 **Actions → Verify published package feed → Run workflow** 手动运行，或在装有 Python 3 且已登录 GitHub CLI 的电脑上执行以下命令。

```sh
python3 scripts/verify-pages-feed.py --wait
```

脚本只对失败的文件重试三次，每次分别等待 15、45 和 120 秒。如仍有错误，请在日志中查找 `FAILED`，并对比 Git 和 Pages 构建产物中的文件。若 HTTP 200 响应正文为空，请重新部署 Pages 后再次验证。如果检查期间分支发生变化，请验证最新部署。脚本不会修改仓库。
