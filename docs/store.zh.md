# Beam WRT 软件包商店

[Русский](store.md) · [English](store.en.md) · [中文](store.zh.md)

打开**服务 → Beam WRT 软件包商店**。搜索和下载需要联网，请核对显示的固件与内核版本。 俄文界面中该项名为 **Магазин пакетов Beam WRT**。

**软件包商店。** 主地址改为 api.beamwrt.cc。连接失败时自动尝试备用地址，安装时使用对应的软件包索引，无需手动修改地址。

**在线构建。** 在[网站](https://beamwrt.cc/#build)选择软件包生成 sysupgrade。支持的配方自动构建缺失的依赖，内核模块须匹配 ABI。LuCI 商店可导入同型号、同版本的 JSON 软件包列表，或在本地保存网络、内存和分区快照。

## 1.6.11 兼容性

优先使用 A73 软件包。A53 和 Generic 仅支持已验证的构建。兼容源提供 `dos2unix`、`xxd`、`pigz`、`jq-full` 及其依赖 `oniguruma5`。请保留固件自带的软件源。

内核为 Linux 7.3.10，无线驱动基于 backports 7.2，使用 ath12k r12 和 PPE r6。内核已启用 XFRM，IPsec 模块通过匹配新 ABI 的软件源单独安装。 `7.3.10~d1612314de91e93cef8bb13dae47aa1b-r1`

首次配置 IPsec 时，在商店搜索 `strongswan-default`。经验证的组合包括 43 个用户空间软件包和 10 个内核模块。已有 IPsec 配置时请先备份并检查安装计划，发生冲突会停止安装。

Beam Guard 会在安装前检查受支持的软件包和修复包。操作进入队列后，请重启路由器，在**系统 → Beam Guard**中查看结果。可以恢复到上一次快照，包括当时的设置，当前管理员密码会保留。 [Beam Guard](beam-guard.zh.md)

### NetShift 已更新，但 LuCI 界面还是旧版

早期的一些 LuCI 软件包用日期作为版本号。APK 认为 `0.23112026-r1` 高于 `0.9.17-r1`，因此可能跳过界面更新。

如果已安装 NetShift、LuCI 界面和俄语翻译包，请先将 NetShift 设置备份到电脑。通过局域网连接路由器，在 SSH 中预览更新计划。

```sh
apk update && apk add --simulate netshift=0.9.17-r1 luci-app-netshift=0.9.17-r1 luci-i18n-netshift-ru=26.354.41462~ff76a7b
```

请确认计划只涉及命令中列出的 NetShift 软件包，不删除任何软件包，并将旧界面更新至 `0.9.17-r1`，再执行下一条命令。此时 LuCI 显示 `Downgrading` 是因为版本编号方式发生了变化。

```sh
apk add netshift=0.9.17-r1 luci-app-netshift=0.9.17-r1 luci-i18n-netshift-ru=26.354.41462~ff76a7b &&
apk add netshift luci-app-netshift luci-i18n-netshift-ru
```

第一条命令安装指定版本，第二条命令解除版本锁定，以便后续更新。

更新期间通过 NetShift 建立的连接可能中断。完成后刷新 LuCI，检查 NetShift 是否已启动。

## 搜索软件包

输入名称（如 `adguardhome`）或描述关键词。可以按软件源筛选，或使用内核模块、LuCI 和主题快捷按钮。精确匹配时自动查询状态，其他结果请点击 **Проверить**。

![搜索 AdGuard Home](img/store/catalog.png)

已有软件包可直接点击 **План установки**。点击 **Собрать** 后，GitHub Actions 会同时构建支持的依赖，重复请求共享构建结果。目录中的部分软件包暂不支持构建。内核模块必须匹配内核版本和 ABI，请勿强制安装。

## 查看进度

**Мои сборки** 显示排队位置、准备、编译、签名和发布。累积足够的记录后显示预计时间，不含排队时间。

<p align="center">
  <img src="img/store/phone.png" width="300" alt="构建进度">
  <img src="img/store/ready.png" width="300" alt="完成通知">
</p>

通知会在商店打开时或下次使用保留网站数据的同一浏览器访问时出现。关闭浏览器后没有推送。**Убрать из списка** 只删除本机记录，不会取消服务器任务。

## 安装

点击 **План установки** 查看依赖和可用空间。计划如有变化，请重新打开。选择**可回滚安装**，待商店确认软件包进入队列后重启路由器，在**系统 → Beam Guard** 中查看结果。

![tree 安装计划](img/store/plan.png)

失败时请查看出错阶段。如有安装日志，重启前运行 `cat /tmp/beam-store/last.log`。服务会收到搜索词、筛选条件、包名、软件源配置、架构以及模块对应的内核版本和 ABI。

截图来自 LuCI 1.6.11 Slim 的 Arrakis 主题。目录、构建进度、通知和可用空间均为示例数据。
