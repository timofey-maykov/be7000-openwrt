# 在手机上使用 Beam Home

[Русский](beam-home.md) · [English](beam-home.en.md) · [中文](beam-home.zh.md)

1.6.9 Slim 支持用手机设置路由器、导入小米 Wi-Fi 配置及检查更新。固件只内置 Arrakis 主题。

Linux 升级至 7.3.10，ath12k 升级至 r10，PPE 升级至 r5。按 MAC 设置的设备名称会显示在 LuCI、Beam Home 和排除列表中。

截图来自演示路由器，设备名称与更新版本仅供参考。

## 首次设置

连接路由器并打开本地地址，设置 LuCI 和 Beam Home 的管理员密码。如果有小米配置，请先核对网络名称和上网参数再导入。全新设置时请选择运营商的连接类型，另设 Wi-Fi 密码。

![首次设置](img/home/zh-wizard.png)

## 在家和外出使用同一个图标

打开 [Beam Home](https://home.beamwrt.cc/) 并添加到主屏幕。在家优先使用本地连接。外出前请先[设置远程管理](remote-management.zh.md)。切换时可能需要验证所有者身份，路由器重启后可能需要重新登录 LuCI。

![在家和外出使用同一个图标](img/home/zh-dashboard.png)

## 检查修复包

打开更多 → 更新，选择立即检查。核对版本并确认是否需要重启。固件升级请使用 LuCI。

![检查修复包](img/home/zh-updates.png)

## 从 1.6.8 升级

请备份设置和软件包列表。如曾切换 Wi-Fi 配置，请将两个频段恢复为 Beam WRT 配置。保持 extroot 存储设备连接。在 LuCI 系统 → 备份与升级中选择 sysupgrade.bin 并勾选保留配置。重启后检查 /overlay、两个 Wi-Fi 频段和互联网连接。请更换 1.6.8 的第三方内核模块。LuCI 不会自动回滚固件。

单分区 QWRT 请勿使用 factory.ubi。 [QWRT](qwrt-install.md) · [1.6.9 Slim](release-notes/v1.6.9.md)
