[Beam WRT](../README.zh.md)　 · 　[Русский](themes.md) · [English](themes.en.md) · **中文**

# LuCI 主题

**1.6.13 Slim** · [在手机上使用 Beam Home](beam-home.zh.md)

1.6.13 Slim 默认使用 Nimbus。如需 Arrakis，请在商店安装 luci-theme-arrakis，然后在“系统 → 系统 → 语言和界面”中选择该主题。

起始页和主题可以分别设置。在**系统 → 系统 → 语言和界面**中找到**起始页**，选择**概览**或 **Beam Home**，然后点击**保存并应用**。如需选择 **Vantage**，请先在附加组件中安装它。

Arrakis 横向菜单中的项目会自动换行。使用手机时，点击**全部页面**可展开完整列表。

1.6.8 内置两个主题。升级到 Slim 后如果找不到 Nimbus，请从当前版本的软件源安装。

主题选择对整个路由器生效。Nimbus 配色和 Arrakis 特效保存在浏览器中。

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

截图来自运行 1.6.11 Slim 的虚拟路由器，网络数据为示例。菜单内容取决于已安装的软件包。

## 切换主题

1. 如需从 Nimbus 切换到 Arrakis，请先在商店安装 `luci-theme-arrakis`。
2. 刷新页面，打开 **系统 → 系统 → 语言和界面**。
3. 选择 **Nimbus** 或 **Arrakis**，点击 **保存并应用**。

### 旧版 1.6.0 与 1.6.1

在 Beam WRT 1.6.0 或 1.6.1 上通过 SSH 安装或更新 Arrakis 时，在路由器执行以下命令。从本地 APK 切换到软件源版本也可使用此命令。

```sh
apk update && apk add --upgrade luci-theme-arrakis
```

安装 Arrakis 后当前主题保持不变。如果切换后仍显示旧样式，请按 **Ctrl+F5** 或 Mac 上的 **⌘⇧R** 强制刷新。

## 恢复原来的主题

卸载其他主题前，请先切换到内置的 Nimbus 主题。

如 1.6.13 Slim 的 LuCI 无法打开，请通过 SSH 用 `uci changes luci` 检查未提交的设置，再恢复 Nimbus。

```sh
test -f /www/luci-static/nimbus/cascade.css && uci set luci.main.mediaurlbase=/luci-static/nimbus && uci commit luci
```
