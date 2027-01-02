# 常用做法

[1.6.12 · 在 LuCI 中搜索和构建软件包](store.zh.md)

[Русский](cookbook.md) · [English](cookbook.en.md)

这里是常见任务的现成做法。命令通过 SSH 在路由器上执行（`ssh root@192.168.1.1`）。软件包从固件的软件源安装，所以路由器需要能上网。如果哪里不成功，请把命令输出发到 4PDA 的帖子或 issues 里。

直接使用 apk 即可。优先查找 A73 软件包，未找到时依次查找 A53 和 Generic。内核模块仍须与内核 ABI 完全匹配。

已移除 Beam Guard。商店会立即安装软件包，安装后不再自动回滚，请提前备份设置。

## LTE 或 5G USB 调制解调器

现在的大多数调制解调器需要 ModemManager 以及 QMI、MBIM 和 NCM 驱动。

```
apk update
apk add modemmanager luci-proto-modemmanager kmod-usb-net-qmi-wwan kmod-usb-net-cdc-mbim kmod-usb-net-cdc-ncm kmod-usb-serial-option
```

插上调制解调器，等半分钟，确认系统能识别到它。

```
mmcli -L
```

然后在 LuCI 里打开 "网络, 接口"，点 "添加"。协议选 ModemManager，设备选调制解调器，再填上运营商的 APN。防火墙区域选 wan。走 NCM 的华为调制解调器还需要装 `kmod-usb-net-huawei-cdc-ncm`。

## 用手机通过 USB 上网

Android。新手机用 NCM 共享，老手机用 RNDIS，所以两个驱动都装上。

```
apk update
apk add kmod-usb-net-cdc-ncm kmod-usb-net-rndis
```

iPhone。需要 ipheth 驱动和 usbmuxd 服务，usbmuxd 负责和手机通信。

```
apk update
apk add kmod-usb-net-ipheth usbmuxd
/etc/init.d/usbmuxd enable
/etc/init.d/usbmuxd start
```

在 iPhone 上确认 "信任此电脑"，然后打开个人热点。

插上手机，看看出现了哪个接口。

```
dmesg | tail -20
```

一般是 `usb0`，或者一个带新编号的 `eth`。在 LuCI 里打开 "网络, 接口"，点 "添加"。协议选 DHCP 客户端，设备选这个接口，区域选 wan。

## Docker

BE7000 的内部空间连 Docker 软件包都装不下。请先在备用 USB 盘或空闲分区上设置 extroot，运行 df -h /overlay 确认。LuCI 迁移和 be7000-extroot use 都会格式化所选分区，请先备份数据。 [storage.zh.md](storage.zh.md)

先运行 apk update 和不带 --yes 的 be7000-docker setup 进行检查。安装程序会计算依赖和预留空间，优先使用独立挂载的 Linux 分区，否则使用 USB extroot 上的 /overlay/docker。除了软件包所需空间，还要为数据留出至少 1 GiB。--data-root 仅更改数据目录，软件包仍安装在 /overlay。

```
be7000-docker setup --yes
```

### 在电视上播放视频

在 LuCI 中打开服务 → Docker 堆栈 → 现成的。选择 Plex 或 Jellyfin，点击“选择目录”，输入已有目录（如 `/mnt/usb/Movies`），查看配置并保存和启动。首次下载镜像需要联网。建议先启动一个服务器。

在局域网中打开 [Plex](https://docs.linuxserver.io/images/docker-plex/) 的 `http://IP:32400/web` 或 [Jellyfin](https://docs.linuxserver.io/images/docker-jellyfin/) 的 `http://IP:8096`。将 IP 替换为路由器地址，完成设置后将 `/library` 添加到媒体库。两者均使用主机网络，请勿向 WAN 开放端口。

如果媒体库为空，请检查磁盘是否已挂载，UID/GID 1000 是否可以读取文件并进入目录。媒体目录以只读方式挂载。删除堆栈后，设置和元数据仍保存在 `/overlay/beam-media/plex` 或 `/overlay/beam-media/jellyfin`。请注意 extroot 剩余空间，尽量直接播放，避免路由器转码。

仅需 DLNA 播放时，可直接安装 `minidlna` 和 `luci-app-minidlna`，无需 Docker。在服务 → miniDLNA 中选择局域网接口，将 `/mnt` 改为具体的视频目录，启用服务并应用设置。索引完成后在电视上选择此服务器。

### 容器无法上网

如果 qBittorrent 什么也下载不了，其他容器连不上网，或者容器的网页界面无法从局域网打开，原因在防火墙。Docker 会为自己的容器建立单独的 docker 区域，而路由器的防火墙默认不会在区域之间转发任何流量。需要两条转发规则，从 docker 到 wan 让容器访问互联网，从 lan 到 docker 让局域网访问已发布的端口。此外还必须在该区域中写明 docker0 网桥。否则防火墙不会把容器的数据包交给这个区域，即使两条转发规则都在，也会被丢弃。用户网络和堆栈使用的网桥会自动加入该区域。

用 be7000-docker setup 安装时会自动设置好。如果 Docker 是之前装的，请运行下面的命令，或者在 "服务, Docker 堆栈" 页面点击 "允许" 按钮。

```
be7000-docker firewall
```

手动设置的方法如下，在任何版本上都可以使用。docker 区域必须已经存在，也就是说 Docker 至少启动过一次。

```
uci set firewall.docker_wan=forwarding
uci set firewall.docker_wan.src='docker'
uci set firewall.docker_wan.dest='wan'
uci set firewall.docker_lan=forwarding
uci set firewall.docker_lan.src='lan'
uci set firewall.docker_lan.dest='docker'
uci add_list firewall.docker.device='docker0'
uci commit firewall
/etc/init.d/firewall restart
```

如果转发规则已经有了，但 `uci show firewall` 里看不到 docker 区域，请停止 Docker，然后用标准命令创建它。

```
/etc/init.d/dockerd stop
/etc/init.d/dockerd uciadd
/etc/init.d/dockerd start
```

如果容器仍然没有网络，`be7000-docker diag` 会输出防火墙区域和规则、网络接口以及 dockerd 的状态。把输出附在问题报告里会很方便。

最新版本的 Hybrid Failover 会像对待网络中的其他设备一样处理容器，并自动识别 Docker 网桥。如果是旧版本，`be7000-docker firewall` 会为容器设置公共 DNS 服务器，否则容器会从路由器拿到 Hybrid Failover 的内部地址而无法连接。没有 Hybrid Failover 时不会改动 DNS。

## 5 GHz 模式

模式在 "网络, 无线" 页面顶部的 "5 GHz 模式" 区域选择。切换模式时路由器不会重启，5 GHz Wi-Fi 会断开大约半分钟。

- 单射频。整个频段一个网络，所有信道都能用，最高 160 MHz。单台设备速度最快。
- 双射频，和原厂固件的 5G-1、5G-2 一样。低频段用 36-64 信道，高频段从 149 开始。低频段在设置里可以开到 160 MHz，高频段最高 80 MHz。设备多的时候很方便。
- MLO。两个射频组成一个 Wi-Fi 7 网络，已验证客户端通过一条链路连接，尚未验证同一客户端同时使用两条链路。

在双射频和 MLO 模式下，每个射频只分到一半天线。所以单台设备比单射频模式下慢。具体数字见 [benchmarks.zh.md](benchmarks.zh.md)。

请选择路由器实际所在的国家或地区。两个 5 GHz 射频共用此设置。默认情况下优先使用该无线模块提供的区域信息。如果驱动限制所选信道使用 Wi-Fi 7，请尝试 Wi-Fi 6。

信道 36 使用 160 MHz 时还会占用信道 52-64。DFS 检测可能需要一分钟或更长时间，请等待检测完成。如果接入点未启动，请检查区域设置和系统日志。在允许的情况下，可选择 80 MHz 以加快启动。

在命令行里这样切换模式。

```
be7000-5g-split mode           # 当前模式
be7000-5g-split mode split     # 双射频
be7000-5g-split mode mlo       # MLO
be7000-5g-split mode single    # 单射频
```

## 从原厂固件导入设置

如果路由器是从原厂固件刷过来的，而且原厂里已经设置好了 Wi-Fi 和上网，Beam WRT 第一次启动时会从那里取出 Wi-Fi 名称和密码、上网方式（PPPoE、DHCP 或静态地址）以及路由器地址。"状态, 概览" 会显示导入了什么，还有一个撤销按钮。

想看看原厂固件里有什么，又不改动任何东西，运行这个命令。

```
be7000-stock-import preview
```

手动导入设置和撤销用这两个命令。

```
be7000-stock-import apply
be7000-stock-import undo
```

原厂固件把设置存在一个加密容器里。脚本只读打开它，而且是从副本读取，所以路由器回到原厂固件时设置原封不动。

## 槽位和回到原厂固件

原厂闪存分区有两个槽位。"系统, 槽位" 显示每个槽位里装了什么，当前运行的是哪个，默认启动的是哪个，也可以切换到另一个。启动起来的固件会把自己的槽位设为默认，所以切换是长期生效的。切换之前页面会告诉你以后怎么从原厂固件回来。引导程序的更多说明见 [bootloader.zh.md](bootloader.zh.md)。

## 硬件加速

加速在 "网络, 硬件加速" 里开启。PPE 网络引擎可以接管 NAT 和路由，也可以接管 LAN 口的网桥。路由 NAT 的硬件加速在已发布的构建里也有，用法相同；以下属于 candidate169 构建配置，即未发布的 1.6.9-rc1 分支镜像，指新增的无线加速系列（0925 到 0934）：无线客户端的路由流量也能走 PPE。已发布的配置（包括 1.6.11 Slim）按固定的源码树构建，不含这个系列。全新安装该分支镜像时 NAT 加速默认开启，升级时保留已有选择（包括关闭）。LAN 口网桥是单独的设置，默认关闭，重启后生效。开启网桥卸载后，被卸载网桥的转发决定由 PPE 在硬件里完成，对硬件 FDB 已记录的站点，软件网桥的 forward 规则不再位于路径上，若靠网桥规则过滤流量请留意。页面上说明了哪些流量会被加速，以及它和哪些功能不能一起用，比如 SQM。

在命令行里这样开启。

```
/usr/libexec/be7000-ppe status
/usr/libexec/be7000-ppe nat on        # 立即生效
/usr/libexec/be7000-ppe bridge on     # 重启后生效
```

这条命令统计当前已加速卸载的连接数，两种都算：硬件加速的连接显示 `[HW_OFFLOAD]`，仅软件 flowtable 卸载的显示 `[OFFLOAD]`，后者不经 PPE。只看 PPE 硬件流用 `grep -c HW_OFFLOAD`。

```
grep -c OFFLOAD /proc/net/nf_conntrack
```

### 如何在自己的路由器上验证

下文的独立子网要求只适用于被测流量仅在二层穿过路由器的情形。与 LAN 同子网的接入点仍然可以通过路由器正常的 lan-wan 转发访问互联网，这类路由流量照常使用 flowtable。只有当流量本身走桥接时，经 fw4 的路由型流量卸载才要求无线客户端在自己的子网里：接入点以桥接方式并入 LAN 子网时，流量到不了 flowtable 所挂靠的防火墙转发链，所以经它转发的路由流不会进入该表。桥接流量另由 PPE 卸载：有 0931 到 0934 之后站点表项指向 Wi-Fi 虚拟端口。下载方向的对比在不同构建上进行，未发现速度损失。上传方向还没有受控的 A/B：较早的一次同镜像对比测得开启网桥卸载时 90.1 Mbit/s、关闭时 408 Mbit/s，但那是在未经验证的中继路径上测的，因此这两个数字都不是路由器测量值并且已经失效，上传方向的代价并未确定，细节见 [测试页](benchmarks.zh.md)。若要经 fw4 卸载，请给接入点一个有自己的地址和防火墙区域的网桥，例如 192.168.77.1/24，并设置转发到 lan 区域，在 lan 区域上对上游路由器启用伪装（masquerade）。

运行一条路由流量，例如用 `iperf3` 从互联网下载到无线客户端，并对比三种设置：关闭、软件和硬件。单独的 ping 说明不了问题，ping 只是一条小流量。

"网络, 硬件加速" 里的开关会把软件和硬件加速一起打开。只开软件加速要在命令行里设置，重启 firewall 后生效。

```
uci set firewall.@defaults[0].flow_offloading=1
uci set firewall.@defaults[0].flow_offloading_hw=0
uci commit firewall
/etc/init.d/firewall reload
```

流量进行时，确认接入点在 flowtable 里。这一步和下面的 offload 标记只适用于软件模式和硬件模式：关闭 flow offloading 时解析器不返回任何设备，也就没有 flowtable 可看。

```
nft list flowtable inet fw4 ft
```

查看这条流量自身的连接是否带有加速标记。

```
grep OFFLOAD /proc/net/nf_conntrack
```

硬件模式下被加速的连接显示 `[HW_OFFLOAD]`，仅软件模式显示 `[OFFLOAD]`。标记在连接存续期间一直在，所以它不能说明 PPE 是否在承载这条流。在流量进行时读两次 PPE 的流表，对比流量那一行的 `packets` 和 `bytes`，就是 `sw:` 里地址和端口与该连接一致的那一行。带 `sw:` 的行在 `flow_rows` 里，不在 `flows` 里：`flows` 打印同样的地址但没有前缀。

```
cat /sys/kernel/debug/ppe/flow_rows
```

如果没有那一行，或它的计数器不变，说明 PPE 没有接管这条流。重启射频后和客户端经 MLO 重连后各重复一次同样的检查。路由器自身 VPN 的流量不会被加速，请关闭 VPN 后再测。如果使用策略路由或按 mark 选队列，确认这些连接仍按预期走。

`/sys/kernel/debug/ppe/reason_counters` 里的计数器按原因统计 PPE 交给 CPU 或丢弃的包。它们是全局的，不是按流的，所以路由器上的其他流量也会让它们变化；还有几行未标注的计数统计的是转发的帧而不是丢包。丢包时把它们当作线索，而不是某个流没被碰过的证据。

## 更新

路由器每天会自己向 GitHub 查询是否有新版本。有新版本时，"状态, 概览" 页面会出现提示块，Nimbus 主题的顶部栏会出现一个按钮。可以在 "系统, 固件更新" 页面关闭这项检查，新版本也在这里一键安装。设置会保留。在命令行里这样做。

```
be7000-update check     # 有没有新版本
be7000-update apply     # 下载、校验并安装
```

你装过的软件包会在更新后、路由器联网时为新内核重新安装。如果你是从 1.x 更新到 1.4，请先读 docs/instruction/2-update-zh.txt 开头关于这次更新的部分。这个文件在发布压缩包里也有。

## 更新软件包

先刷新索引并查看可更新的软件包。最后一条命令只显示计划。

```sh
apk update
apk list --upgradable
apk upgrade --simulate
```

从本地 APK 安装的软件包可能仍绑定到该文件。如果 Arrakis 出现在可更新列表中，但更新计划里没有它，请按包名从软件源更新。

```sh
apk add --simulate --upgrade luci-theme-arrakis
apk add --upgrade luci-theme-arrakis
```

先核对第一条命令的输出，确认只涉及需要更新的软件包，再执行第二条。Nimbus 的包名为 `luci-theme-nimbus`，NFC 页面的包名为 `luci-app-be7000-nfc`。仅指定已安装的包，否则 `apk add` 会安装新包。更新后再次运行 `apk list --upgradable`，并强制刷新 LuCI 页面。

## Zapret Manager 与 Steer

Beam WRT 1.5.7–1.6.6 可通过 `zapret-manager-beam` 软件包的 `9.90.3.97-r6` 版本修复 Steer 卸载问题。运行 `apk update && apk add --upgrade zapret-manager-beam` 即可更新软件包，无需刷机。
