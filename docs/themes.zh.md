[Beam WRT](../README.zh.md)　 · 　[Русский](themes.md) · [English](themes.en.md) · **中文**

# LuCI 主题

**1.6.9 Slim** · [在手机上使用 Beam Home](beam-home.zh.md)

1.6.9 Slim 支持用手机设置路由器、导入小米 Wi-Fi 配置及检查更新。固件只内置 Arrakis 主题。

Beam WRT 1.6.8 内置 Arrakis 和 Nimbus。全新安装或恢复出厂设置后默认使用 Arrakis，保留配置升级时继续使用已选主题。

Beam WRT 1.6.1 已内置 Nimbus，也可从软件源安装 Arrakis 并同时保留两款主题。LuCI 的主题选择对整台路由器生效，Nimbus 配色和 Arrakis 特效则由各浏览器单独保存。切换时无需刷机或重启。

[Nimbus](#nimbus)　 · 　[Arrakis](#arrakis)　 · 　[切换主题](#切换主题)　 · 　[恢复原来的主题](#恢复原来的主题)

## Nimbus

打开 **状态 → 概览**。家庭网络卡片显示 WAN 连接、Wi-Fi 客户端数量和备用网络状态。点击 **全部概览信息** 跳到 LuCI 原有面板。

![Nimbus](img/themes/nimbus-dark.webp)

在菜单底部可选择 **自动**、**浅色**、**深色** 或 **OLED**。自动模式跟随系统，OLED 模式下登录页也使用纯黑背景。按 **Ctrl+K** 或 Mac 上的 **⌘K** 搜索页面。

| 浅色 | OLED |
| --- | --- |
| ![浅色](img/themes/nimbus-light.webp) | ![OLED](img/themes/nimbus-oled.webp) |

| 页面搜索 | 登录 |
| --- | --- |
| ![页面搜索](img/themes/nimbus-search.webp) | ![登录](../luci-theme-nimbus/screenshots/login-dark.png) |

[Nimbus 源码与构建说明](../luci-theme-nimbus)

## Arrakis

以《沙丘》为灵感的粉丝主题。概览页显示流量与 Wi-Fi 连接。选择频段可筛选客户端，点击完整概览按钮可查看 LuCI 原有面板。

![Arrakis](img/arrakis/overview.jpg)

使用 **01–04** 切换全景背景，按风形按钮启动沙暴。暂停动画时流量图仍会更新。声音默认关闭，点击扬声器即可开启风声。背景需要浏览器支持 AVIF。

| 双月 | 旅人 |
| --- | --- |
| ![双月](img/arrakis/moons.jpg) | ![旅人](img/arrakis/traveller.jpg) |

| 登录 | Wi-Fi |
| --- | --- |
| ![登录](img/arrakis/login.jpg) | ![Wi-Fi](img/arrakis/wireless.jpg) |

[Arrakis 设置与本地 APK 升级说明（俄文）](arrakis.md)

## 手机界面

| Nimbus | Arrakis |
| --- | --- |
| ![Nimbus](../luci-theme-nimbus/screenshots/mobile-dark.png) | ![Arrakis](img/arrakis/mobile.jpg) |

截图与动画使用演示数据。菜单内容取决于已安装的软件包。

## 切换主题

1. 如需使用 Arrakis 且列表中还没有该主题，请在 **系统 → 软件包** 中安装 `luci-theme-arrakis`。
2. 刷新页面，打开 **系统 → 系统 → 语言和界面**。
3. 选择 **Nimbus** 或 **Arrakis**，点击 **保存并应用**。

在 Beam WRT 1.6.0 或 1.6.1 上通过 SSH 安装或更新 Arrakis 时，在路由器执行以下命令。从本地 APK 切换到软件源版本也可使用此命令。

```sh
apk update && apk add --upgrade luci-theme-arrakis
```

安装 Arrakis 后当前主题保持不变。如果切换后仍显示旧样式，请按 **Ctrl+F5** 或 Mac 上的 **⌘⇧R** 强制刷新。

## 恢复原来的主题

在同一选项卡选择原主题并应用。可以保留两款主题。如需释放空间，请先切换到其他主题，再从 **系统 → 软件包** 卸载 Arrakis。

如果无法打开 LuCI，可在 Beam WRT 1.6.1 上通过 SSH 恢复内置 Bootstrap 主题。先运行 `uci changes luci`。如有输出请先检查，下方命令会保存所有待提交的 LuCI 改动。

```sh
uci set luci.main.mediaurlbase=/luci-static/bootstrap && uci commit luci
```
