# 在手机上使用 Beam Home

[Русский](beam-home.md) · [English](beam-home.en.md) · [中文](beam-home.zh.md)

1.6.12 Slim 默认使用 Nimbus。如需 Arrakis，请在商店安装 luci-theme-arrakis，然后在“系统 → 系统 → 语言和界面”中选择该主题。

已移除 Beam Guard。商店会立即安装软件包，安装后不再自动回滚，请提前备份设置。

截图来自演示路由器，设备名称与更新版本仅供参考。

## 首次设置

连接路由器并打开本地地址，设置 LuCI 和 Beam Home 的管理员密码。如果有小米配置，请先核对网络名称和上网参数再导入。全新设置时请选择运营商的连接类型，另设 Wi-Fi 密码。

如果已经手动配置好路由器，请先应用更改，再在 Beam Home 向导中选择“已在 LuCI 中完成设置”。首次登录时请设置管理员密码并修改出厂 Wi-Fi 密码。

![首次设置](img/home/zh-wizard.png)

## 在家和外出使用同一个图标

打开 [Beam Home](https://home.beamwrt.cc/) 并添加到主屏幕。在家优先使用本地连接。外出前请先[设置远程管理](remote-management.zh.md)。切换时可能需要验证所有者身份，路由器重启后可能需要重新登录 LuCI。

![在家和外出使用同一个图标](img/home/zh-dashboard.png)

## 检查修复包

打开更多 → 更新，选择立即检查。核对版本并确认是否需要重启。固件升级请使用 LuCI。

![检查修复包](img/home/zh-updates.png)

## 通过 LuCI 升级固件

可从 1.6.8、1.6.9 或 1.6.10 直接升级。将配置和软件包列表保存到电脑，另行备份 USB 设备上的重要数据，保持 extroot 连接。在 LuCI 的**系统 → 备份与升级**中选择以 `-squashfs-sysupgrade.bin` 结尾的文件，核对 SHA-256 并勾选保留配置。若校验失败请停止操作。

启动后请检查 `/overlay` 的挂载来源、两个 Wi-Fi 频段、互联网连接和软件包列表。从软件源恢复软件包需要联网。1.6.9 和 1.6.10 的 Linux 版本号相同，但 ABI 不同，请勿手动复制旧内核模块。

从 1.6.8 至 1.6.11 升级时，请先将设置和软件包列表备份到电脑，保持 USB extroot 连接。在 LuCI 中选择适合当前分区的 sysupgrade.bin，核对 SHA-256，勾选保留设置。若校验失败，请停止升级。

单分区 QWRT 请勿使用 factory.ubi。 [QWRT](qwrt-install.md) · [1.6.12 Slim](release-notes/v1.6.12.md)
