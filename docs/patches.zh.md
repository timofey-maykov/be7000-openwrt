# 补丁

[Русский](patches.md) · [English](patches.en.md)

**1.6.12 Slim** · [在手机上使用 Beam Home](beam-home.zh.md)

内核为 Linux 7.3.10，无线驱动基于 backports 7.2，使用 ath12k r12 和 PPE r7。内核已启用 XFRM，IPsec 模块通过匹配内核 ABI 的软件源单独安装。 Beam WRT 在两个频段均使用小米板级数据，保留每台设备的校准值。可以按频段试用旧版 Beam WRT 数据，2.4 GHz 需要重启。未在限时内确认时会恢复试用前的设置。

r12 保留了切换频段时的队列处理修复。单台路由器的测量结果不能代表经过第二个 Mesh 节点时的吞吐量。 [ath12k r12](benchmarks.zh.md#ath12k-r12)

## 1.6.8 源码归档

小米 BE7000 RC06 的 Beam WRT 1.6.8 使用 Linux 7.3.8 和 Wi-Fi backports 7.2。[版本说明](release-notes/v1.6.8.md#中文)

[仓库](../patches)保存移植和 OpenWrt 源码树补丁。要核对 1.6.8 的实际代码，请下载 [beam-wrt-v1.6.8-linux7.3.8-source.tar.zst](https://github.com/timofey-maykov/be7000-openwrt/releases/download/v1.6.8/beam-wrt-v1.6.8-linux7.3.8-source.tar.zst)。其中的 `linux-7.3.8/` 和 `ath-backports/` 已经打好补丁，无需再次应用 `replay/` 中的补丁。[构建说明](building.zh.md)

## Wi-Fi 硬件加速

本节的 PPE 改动（0925 到 0934 以及 fw4 设备解析）属于 `candidate169` 构建配置，即本 PR 未发布的 1.6.9-rc1 分支镜像；已发布的配置，包括 1.6.11 Slim，按固定的源码树复现，不含加速系列。路由流量的硬件加速现在覆盖 Wi-Fi 接入点。[0925](../patches/linux738/0925-net-qcom-ppe-wifi-vp-slots.patch) 把 PPE 用于无线设备的虚拟端口从 8 个增加到 64 个，并把隧道池移到它之上：起始编号从 72 改为 128，184 个标识符缩减为 128 个，每个隧道仍然占一个。作为流量端点的无线设备占用一个 VP 槽位，而分频 5 GHz 加上 MLO 的完整配置最多可出现 48 个可加速的 netdev，因为两个驱动都限制每个射频 16+1 个 vdev。

[firewall4 补丁](../scripts/linux738/fw4-wifi-offload.patch) 把上游的设备解析移植到固件的 fw4（firewall4 2025.03.17~b6e51575-r2）。flowtable 设备列表现在还包含区域网络的无线接口名称、hostapd 为 4 地址站点端口使用的名称前缀、来自 vlan_file 的站点 VLAN 名称、区域网络的 L3 设备，以及尚未出现的网桥端口名称：设备出现时钩子自动绑定。与前缀重合的名称会被去掉，内核不接受这样的列表。

此前经过接入点的任何流量都不会被加速。fw4 只从区域的物理设备生成设备列表，而射频启动慢时 netifd 在规则写完之后才创建无线接口，hostapd 又要等 DFS 信道检查完成后才创建 BSS，接入点因此不在列表里，nft_dev_path_info 拒绝经过它的每个流量。[fw4 测试](../scripts/linux738/test-fw4-offload.sh) 用固件自己的 fw4.uc 跑十个场景，[VP 槽位测试](../scripts/linux738/test-ppe-vp-slots.py) 检查内核表边界。

全新安装时路由流量的硬件加速默认开启：打包的 candidate169 镜像，即 `openwrt-qualcommbe-ipq95xx-xiaomi_be7000-squashfs-sysupgrade-candidate169.bin`（Linux 7.3.10），自带写入两个选项的 [/etc/config/firewall](../overlay-files/etc/config/firewall)。升级时 sysupgrade 会把保存的用户配置恢复到镜像之上，已有的选择（关闭、软件或硬件）因此保留。PPE 未接管的流量仍走处理器上的软件加速。可在 "网络, 硬件加速" 里更改，或运行 `/usr/libexec/be7000-ppe nat on`。LAN 口在 PPE 里的网桥是单独的设置，默认关闭，重启后生效；下面的无线网桥路径只存在于带 0931 到 0934 的构建中。早期的 7.3.8 测试构建 `BUILD=linux7.3.8-59390254d397` 早于该系列：它有 firewall 配置和路由加速，没有无线网桥路径。

三个 PPE 驱动修正解决了该硬件上出现过的故障。[0926](../patches/linux738/0926-net-qcom-ppe-flush-flows-on-block-release.patch) 在接管的最后一个 callback 释放时清除该 flowtable 块的流。替换规则集时会先注销 flowtable hook，内核的删除命令因此找不到 callback，所有硬件表项一直保留，几次 fw4 重载后表就被填满。[0927](../patches/linux738/0927-net-qcom-ppe-edma-close-tx-queue-stop-wake-races.patch) 关闭 EDMA 发送队列的停止与唤醒竞态：满环重检现在用 `mb()` 与完成路径排序，完成路径不再检查 carrier，open 与 close 作用于所有队列。此前队列可能永久停住，而驱动没有发送超时。[0928](../patches/linux738/0928-net-qcom-ppe-keep-uplink-vlan-tag.patch) 在路由型 VLAN 上行口上把已分类的 C-tag 保留到 CPU 方向，使 VLAN 上的 PPPoE 能走完 LCP，并给出口帧上限留出标签空间：原上限正好是 MTU 加帧头，会丢弃满尺寸帧。[测试](../scripts/linux738/test-ppe-perf.py) 检查打过补丁的内核源码。

桥接 Wi-Fi 现在也能卸载，由四个补丁完成。[0931](../patches/linux738/0931-net-qcom-ppe-bridge-offload-to-wifi-vp.patch) 为被卸载网桥的每个软件端口分配一个 PPE 虚拟端口，并让站点 FDB 表项指向它而不是 CPU 端口，于是由硬件把帧送到客户端。[0932](../patches/linux738/0932-net-qcom-ppe-publish-bridge-before-notifiers.patch) 在注册通知器之前发布网桥状态，使加入网桥的端口不会丢失事件。[0933](../patches/linux738/0933-net-qcom-ppe-join-ports-already-in-bridge.patch) 在探测时遍历一次 PPE 端口，把已在网桥中的端口接入：netifd 在通知器注册前就把 lan1 和 lan2 加入 br-lan，这些事件因此丢失。没有 0933 时端口留在 VSI 之外，每个帧都走无效 VSI 的上送路径，L2 表始终为空。[0934](../patches/linux738/0934-net-qcom-ppe-set-network-header-on-delivered-frames.patch) 在交付帧上设置网络头部：发送分类器经它读取 DSCP 来选择硬件队列，缺少它时单条流摊到四个队列，速率损失三分之二。

它能卸载，测得的 CPU 差异真实但不大，配对测试的两个构建之间约 1.5 个忙点（四核路由器），因此不能把这点节省单独归给卸载。45 秒的桥接下载中，L2 表做了 1 039 452 次查询，虚拟端口交付 1 039 042 次，相差 0.04%，硬件也学到了站点 MAC。相同速率的对比尚未完成：开启卸载的两个阶段为 9.70 和 8.93 毫秒每 MB，速率 279 和 298 Mbit/s，唯一的对照样本为 7.15，速率 460 Mbit/s。速率差异只能解释其中一小部分：按这台机器上每个阶段的逐秒数据计算，每 MB 代价与速率几乎无关，十四个阶段合并 r = −0.10，所以速率最多覆盖五分之一的差距。下载吞吐已定论：网络头部修复之前单条流被摊到四个硬件队列，配对测试中关闭卸载快 1.2 到 2 倍；补上 0934 后下载两组均值一致，862.0 对 865.8 Mbit/s，CPU 忙占比约低 1.5 个点；那组配对比较跑在不同构建上，镜像是 1.6.9 和 1.6.10，所以它定的是这两个构建之间的下载方向，不是同一镜像的 A/B。在速率重叠区间内卸载并不更便宜，但样本太少不足以断言有损失。之后在同一镜像上的对比测得开启网桥卸载时上传更低，90.1 Mbit/s 对 408 Mbit/s，但两个上传中位数都是在未经验证的中继路径上测的，因此都不是路由器测量值，差异的原因也未定，见 [测试页](benchmarks.zh.md)。这个对比对上传没有定论，受控复测也还没做。可以确定的是方向：卸载省掉的软件网桥判断只占接收 softirq 的一小部分，而 ath12k 发送和 EDMA 环在两种情况下都留在路径上。所以 0931 作为 L2 基础提交：下载吞吐持平已定、CPU 收益有记录但小，而不是性能改动。[记录](../scripts/linux738/OFFLOAD-NOTES.md) 写下了这个结果和其他尝试：page_mode=1 差 22 到 38%，AQL 调度器损失 28 Mbit/s 速率且不省 CPU，EDMA 缓解包计数设为 64 无变化，edma_rx_napi_budget 与缓解定时器参数根本不到达硬件。

四个 ath12k 补丁取自 Qualcomm 提交到上游的修改，提升 Wi-Fi 速率并降低延迟。[RX 定时器](../scripts/linux738/ath12k-rx-timer.patch) 把接收环的服务间隔从 500 微秒改为 200 微秒，较大的值在流量稀疏时会推迟处理。[RXDMA 环](../scripts/linux738/ath12k-rxdma-ring.patch) 把接收缓冲环从 4096 个元素翻倍到 8192 个，约占 9 到 10 MiB 内存，仍在该射频 hal 声明的上限内。[拥塞控制](../scripts/linux738/ath12k-cong-ctrl.patch) 把固件的 MSDU 上限设为 TX 描述符数量，从而抬高客户端很多时的丢弃阈值。[BA 缓冲](../scripts/linux738/ath12k-ba-1024.patch) 在启用 HE 时都会配置块确认缓冲，在 EHT 链路上提高到 1024 个 MPDU，否则为 256。四个补丁均由 Qualcomm 在该射频上测试。[测试](../scripts/linux738/test-ath12k-perf.sh) 检查打过补丁的源码树。

这些只作用于 `ath-backports`。两套构建都会编译该源码树，并把 `ath12k.ko` 和 `ath12k_wifi7.ko` 打进重新签名的 `kmod-ath12k`，因此这四个补丁同样进入已安装的模块。Slim 构建把它签进自己的模块 feed；legacy 7.3.8 的 rc 构建则用临时构建密钥直接在镜像根目录生成 `kmod-ath12k-7.3.8.7.2-r9`，不改动已发布的 feed。

## 1.6.8 · RC06

**SSH 和软件包构建。** 内置已签名的 Dropbear 2026.95-r2，修复通过 SSH 重启服务的问题。构建 collectd 温度模块时，仅在启用 iptables 插件时引入相关库。构建日志显示最早的错误。

**Extroot 和 USB。** 启动时延长已连接 USB 存储的等待时间，设备未就绪时保留原分区 UUID。启动脚本通过校验值识别 extroot 上的旧版商店文件，优先使用固件中的新版，保留磁盘文件及自定义地址。

[collectd](../patches/feeds/packages/0004-collectd-conditional-iptables.patch) · [USB](../overlay-files/lib/preinit/79_be7000_extroot_seed) · [beam-store-sync](../overlay-files/etc/init.d/beam-store-sync) · [Dropbear](dropbear.md)

## 1.6.7 · RC06

[0924](../patches/linux738/0924-esmt-qpic-readid.patch) · [DTB / ABI](../scripts/linux738/verify-rc06.py)

- **ESMT 启动。** 修复 F50D1G41LB 识别，内核只匹配 QPIC 返回的四个字节，其中包括厂商 ID。ECC4 和分区布局保持不变。
- **CPU 供电。** 恢复四个核心与 S1 的连接，使用 schedutil。将输出命名为 `mp5496-s1`，避免 Linux 将其识别为自身的输入。电压表不变。
- **迁移到 USB。** 支持从实际挂载点 `/rom/overlay` 复制配置。切换前检查副本，失败时保留原 fstab，最多重启重试两次。

[Wi-Fi 5 GHz](../scripts/linux738/beam-wifi5g.patch) · [QWRT 111 MiB](../scripts/linux738/qwrt111.patch) · [MTD / UBI](../overlay-files/lib/functions/be7000-layout.sh)

- **5 GHz** 修复模式切换时的设置保留、各 MLO 链路的信道及功率显示和启动失败后的恢复。
- **附加组件** 后台更新索引，修复 Hybrid Failover 和 roamd 的安装状态检测及 LuCI 面板恢复。
- **Extroot** 升级中断后重试恢复主题、文件系统模块及 Hybrid Failover 的 DNS 配置。

## 1.6.5 · BQL

**以太网 BQL 默认开启。** 它限制发送队列中的字节数，有助于降低网络繁忙时的延迟。在 LuCI 的 **网络 → 硬件加速 → 以太网队列 (BQL)** 中可以查看当前状态和下次启动时的设置，重启前可撤销更改。无需更改硬件 NAT 或 LAN 桥接设置。

[PPE 脚本](../overlay-files/usr/libexec/be7000-ppe) 在加载 PPE r7 驱动前设置 `tx_bql`。构建时会运行 [BQL 测试](../scripts/linux738/test-bql.sh)。[OpenVPN 补丁](../patches/feeds/packages/0003-openvpn-netifd-dco.patch) 用于软件源中的可选软件包。

## 1.6.4 · PPE

[PPE 驱动](../scripts/linux738/edma-bql.patch) 现在会在 `skb_segment_list()` 返回原始数据包时释放额外引用。[回归测试](../scripts/linux738/test-ppe-vp-gso.py) 覆盖 BQL 的两种状态和软件回退。

## 1.6.3 · extroot

修复 USB 上旧版更新程序覆盖固件内置版本的问题。内核 ABI 变化时，APK 会保留兼容的本地 LuCI 主题。 沿用 1.6.2 的 Linux 7.3.8 内核和已签名的模块软件源。

## 1.6.2 · Ethernet 和 Wi-Fi

- [0922](../patches/linux738/0922-net-qcom-ppe-sample-tx-errors.patch) 避免端口计数器在两次读取之间变化导致 TX 错误数异常。
- [0923](../patches/linux738/0923-net-qcom-ppe-stable-tx-queue.patch) EDMA 使用套接字队列缓存和流哈希。此前切换 CPU 核心时同一 TCP 流可能经不同的环发送而乱序。
- [BQL](../scripts/linux738/edma-bql.patch) 按以太网 TX 环统计字节，默认关闭。测试时加载 `qcom-ppe` 模块并设置 `tx_bql=1`。
- [AQL](../scripts/linux738/ath12k-aql.patch) 5 GHz 的 ath12k 按客户端统计预计占用的空口时间，在发送完成或丢包后扣除。

## 启动时检查 QCA8084 时钟

在 1.6.1 中，补丁 [0921](../patches/0921-clk-qcom-qca8k-keep-mdio-out-of-enable-lock.patch) 修复了启动时的 `scheduling while atomic` 错误。内核检查未使用的时钟时，QCA8084 驱动原先会在持有自旋锁时通过 MDIO 读取寄存器。现在驱动通过 `.is_prepared` 检查五个端口的收发时钟，此时可以等待 MDIO 事务完成。

同一台 BE7000 启动 1.6.0 时出现两次警告，试启动 1.6.1 时没有出现，切回原槽位后又出现两次。目前尚未证实此问题与随机重启有关。

## 1.6.1 源码包中的其他补丁

`replay/` 根目录包含 `patches/` 根目录中全部 16 个补丁的副本。下表列出源码包中的其余补丁。看门狗系列与部分内核补丁编号相同，请按完整路径查找。

| 包内路径 | 作用 |
|---|---|
| `replay/0919-net-qcom-ppe-track-tx-dma-mappings.patch` | EDMA 在环中保存每个 TX 分片的 DMA 地址和长度，供 NAPI 完成处理和发送失败时解除映射。 |
| `replay/0920-net-qcom-ppe-avoid-edma-macro-shadowing.patch` | 修正 RX 和 TX 描述符宏中局部变量遮蔽参数的问题。 |
| `profiles/be7000-pcie2-port.patch` | 将 QCN9274 放到正确的 PCIe 节点下，让 ath12k 读取 `board_id = 0x02` 和 5 GHz 预留内存。 |
| `replay/316.patch` | ath12k 在提交 REO 命令前分配回调所需的内存，在同一把锁下提交命令并注册回调。 |
| `replay/317.patch` | REO 刷新失败时，ath12k 保留 RX 队列的 DMA 映射，直到拆除数据通路。 |
| `replay/318.patch` | ath12k 释放队列前先刷新 REO 队列的各个扩展段。 |
| `replay/319-wifi-ath12k-fix-truncated-tx-buffer-dma-address.patch` | ath12k 在 TX 描述符中保留缓冲区 DMA 地址的高位。 |
| `replay/403-wifi-ath12k-match-tx-completions-to-station-lifetime.patch` | 即使 peer ID 被重用，ath12k 也能将 EAPOL 发送结果对应到原来的客户端连接。 |
| `replay/404-wifi-ath12k-fix-eapol-descriptor-and-snap-rx.patch` | ath12k 将带 SNAP 头的 EAPOL 接收帧交给控制端口。发送地址修复见 319。 |
| `replay/awg-patches/001-wireguard-noise-reject-response-after-intermediate-initiation.patch` | AmneziaWG 发起新握手后拒绝旧握手的响应。 |
| `replay/awg-patches/002-wireguard-send-append-trailer-after-expanding-head.patch` | AmneziaWG 先扩展包头空间，再添加包尾数据。 |
| `replay/watchdog/0908-watchdog-qcom-add-early-boot-opt-in.patch` | 可通过 DTS 启用早期看门狗。 |
| `replay/watchdog/0909-dt-bindings-watchdog-qcom-trial-bark-dump.patch` | 在设备树绑定中定义复位前保存日志的时间间隔。 |
| `replay/watchdog/0910-watchdog-qcom-dump-on-trial-bark.patch` | 试启动时收到看门狗预超时信号就保存诊断信息。 |
| `replay/watchdog/0911-watchdog-qcom-enforce-trial-deadline.patch` | 限制试启动移交控制权前的等待时间。 |
| `replay/watchdog/0912-watchdog-qcom-active-trial-cutoff.patch` | 通过独立计时器落实试启动时限。 |
| `replay/watchdog/0913-watchdog-qcom-expired-stop-and-late-timer.patch` | 处理超时后的停止请求和迟到的定时器回调。 |
| `replay/watchdog/0914-watchdog-qcom-cancel-trial-timers-on-detach.patch` | 驱动解绑时取消试启动定时器。 |

### 分区布局、extroot 和崩溃日志

同一个 `sysupgrade.bin` 适用于原厂双槽和 QWRT 单槽布局。试启动自动回退需要两个槽位。Factory UBI 仅用于原厂布局首次安装。[安装与升级](qwrt-install.md)

源码包中的 `replay/watchdog/watchdog-normal.py` 让 QWRT 可以将看门狗切换到正常模式。

升级后，[extroot 预初始化脚本](../overlay-files/lib/preinit/79_be7000_extroot_seed) 在 `mount_root` 之前从备份恢复挂载设置。若外置存储不可用，备份仍保留在内部存储中。

DTS 为 crashstash 预留内存。热重启后可执行 `be7000-last-crash` 读取已保存的日志。断电可能导致日志丢失。完整日志上传需要在 LuCI 单独启用。[崩溃报告](crash-reports.md)

## 为什么需要最早的几个补丁

移植版的镜像在我的板子上起不来。指示灯快速闪白光，没有网络，也没有 Wi-Fi，断电重启七次以后引导程序就切回原厂固件。在移植版的讨论帖里，遇到这个问题的不止我一个，大家一般把它归到主板版本不同上。板子上的 UART 是 1.8 V 的，我手上没有对应的转接器，所以只能从固件自己写进闪存的日志里找原因。具体怎么做的见 [debugging.zh.md](debugging.zh.md)。

最后查出来，启动失败是三个互相牵连的 bug 造成的。

1. **QCA8084 PHY 驱动**在配置完成后马上等 100 ms 的 BaseR 链路，等不到就返回错误。可是这条链路依赖 SoC 发出的信号，而 SoC 要等端口打开以后才开始发。如果引导程序已经把 SerDes 配好了，检查就能通过。我的板子上没有配好，日志里有 `BaseR link failed!` 和 `PPE port 1 failed to connect phylink`。补丁 0901 把这个错误改成了警告。
2. **qcom-ppe** 遇到这个错误后会把自己拆掉，并对一个已经关掉的 NAPI 再调用一次 `napi_disable()`。这样的调用永远不会返回。`insmod` 卡住，而模块是由 `S10boot` 加载的，所以后面的东西全都起不来。没有网络，没有 SSH，也没有 Wi-Fi。对应补丁 0900。
3. **还是这一段代码，在清理端口的地方**，去掉卡死以后，索引 `i` 会变成负数，代码去读数组开头之前的内存，结果就是 oops。对应补丁 0902。

后两个补丁修的是驱动里真实存在的 bug，和具体板子无关，值得提交到上游。第一个只是绕过问题，正确的做法是在挂接 PHY 之前先把 SoC 这边的 SerDes 配好。

## 仓库中的内核补丁

旧列表中有 0904。OpenWrt 基础源码已修正 EDMA 接收缓冲区的 DMA 方向，因此 [6cf0665](https://github.com/timofey-maykov/be7000-openwrt/commit/6cf0665176b45fe308ec21bdcc20174fd1469d7b) 删除了重复补丁。

| 补丁 `patches/` | 作用 |
|---|---|
| [0900](../patches/0900-net-qcom-ppe-fix-napi-disable-hang.patch) | qcom-ppe，拆除收发环时不再第二次关闭 NAPI，否则 insmod 会持有 RTNL 永远卡住 |
| [0901](../patches/0901-net-phy-qca8084-baser-wait-non-fatal.patch) | QCA8084，挂接 PHY 时没有 BaseR 不再算错误，只给出警告 |
| [0902](../patches/0902-net-qcom-ppe-fix-port-unwind.patch) | qcom-ppe，回滚端口设置时索引不会变成负数 |
| [0903](../patches/0903-net-phy-qca8084-redo-xpcs-setup-after-baser-lock.patch) | QCA8084，如果挂接时 BaseR 没有锁定，在第一次 link up 时重新配置 XPCS |
| [0905](../patches/0905-net-qcom-ppe-edma-rx-no-stale-next-skb.patch) | qcom-ppe，EDMA 接收每一轮都取下一个缓冲区。以前丢掉一帧以后，循环会拿到一个已经释放的缓冲区 |
| [0906](../patches/0906-net-qcom-ppe-write-whole-table-rows.patch) | qcom-ppe，多字宽的 PPE 表按整行写入，只写一个字的话硬件会丢掉这次写入 |
| [0907](../patches/0907-net-qcom-ppe-bridge-offload-opt-in.patch) | qcom-ppe，PPE 里的端口桥接由模块参数 bridge_offload 打开，默认关闭 |
| [0908](../patches/0908-spi-qpic-snand-vendor-ecc-strength.patch) | spi-qpic-snand：ECC 强度根据闪存型号从与原厂固件相同的表中选取（GigaDevice GD5F1GQ5REYIG 为 8 位，ESMT F50D1G41LB 为 4 位，另有 15 个型号），而不是取自 DTS。此前在配备 ESMT 闪存的较新主板上固件根本无法启动 |
| [0909](../patches/0909-spi-qpic-snand-no-stale-ecc-context.patch) | SPI NAND 在首次访问页之前设置 ECC 上下文，在解绑时清除引用。 |
| [0910](../patches/0910-net-phy-qca8084-eee-default-off.patch) | QCA8084：默认不再通告 EEE。对于某些链路对端（Eltex 和 Huawei 运营商光猫在 1 Gbit/s 下），EEE 会导致接收端 CRC 错误激增、UDP 丢包和链路抖动，而 SoC 的 MAC 本来就不支持 LPI。如需重新启用，可使用 ethtool --set-eee |
| [0912](../patches/0912-net-qcom-ppe-program-flow-pmtu.patch) | PPE 按流设置 IP MTU，PPPoE 流量使用接口实际 MTU。 |
| [0913](../patches/0913-net-qcom-ppe-count-vp-uplink-path.patch) | 统计 Wi-Fi 上行到达虚拟端口和 EDMA 的包数。 |
| [0914](../patches/0914-net-qcom-ppe-inject-from-nft-flowtable.patch) | 将符合条件的 Wi-Fi 数据包从 nft flowtable 送入 EDMA。 |
| [0915](../patches/0915-net-qcom-ppe-report-vp-hardware-ingress.patch) | 显示虚拟端口硬件接收计数和读取结果 `counter_read`。 |
| [0916](../patches/0916-net-qcom-ppe-deliver-foreign-fdb-events.patch) | 客户端从有线切换到 Wi-Fi 时，将网桥 FDB 事件传给 PPE。 |
| [0921](../patches/0921-clk-qcom-qca8k-keep-mdio-out-of-enable-lock.patch) | 将 QCA8084 的 MDIO 时钟检查移至 `.is_prepared`。 |

## OpenWrt 源码树的改动

kravasuper 移植基于 [OpenWrt 基础提交](../patches/port/BASE) `d958caf`。CI 中的 `target/linux/qualcommbe/patches-6.18` 路径用于旧内核。

| `patches/port/` | 作用 |
|---|---|
| [0001](../patches/port/0001-qualcommbe-add-Xiaomi-BE7000-support.patch), [0002](../patches/port/0002-qualcommbe-update-Xiaomi-BE7000-support.patch), [0003](../patches/port/0003-qualcommbe-update-Xiaomi-BE7000-support.patch) | 为 qualcommbe 添加小米 BE7000 支持并更新移植代码。 |
| [0004](../patches/port/0004-mac80211-drop-ath11k-951-and-ath12k-307-both-are-in-.patch) | 移除 mac80211 中重复的 ath11k 951 和 ath12k 307 补丁。 |
| [0005](../patches/port/0005-mac80211-ath11k-950-no-max_tx_ring-in-backports-7.2.patch) | 调整 ath11k 950 以适配没有 `max_tx_ring` 的 backports 7.2。 |

| 补丁 `patches/tree/` | 作用 |
|---|---|
| [001](../patches/tree/001-dts-be7000.patch) | BE7000 DTS，像原厂固件一样切换 5 GHz 射频通路（TLMM6 和 TLMM7），不切的话 5 GHz 接收很弱。另外加了 mtdoops 和设置卷用的内核参数 |
| [002](../patches/tree/002-image-be7000.patch) | 设备配置，kmod-ath11k-ahb，没有它内置的 2.4 GHz 射频就没有驱动 |
| [003](../patches/tree/003-sysupgrade-slot.patch) | 早期 sysupgrade 写入当前槽位的改动。[两种布局的升级说明](qwrt-install.md) |
| [004](../patches/tree/004-kernel-config-mtdoops.patch) | 内核配置里打开 mtdoops |
| [005](../patches/tree/005-dts-be7000-no-l2-rpm-vote.patch) | BE7000 DTS，内核不再通过 RPM 给 l2 稳压器投票，和原厂固件一样。有了这个请求，部分板子上 QCA8084 过来的 UNIPHY0 通道收不到数据，也就是以太网完全不通。USB 改用固定的 1.8 V 供电 |
| [006](../patches/tree/006-dts-be7000-mlo-global-mem.patch) | BE7000 DTS，为 5 GHz dual-MAC 固件的 MLO 全局内存预留 12 MB，和原厂固件的 mlo_global_mem 一样 |
| [007](../patches/tree/007-dts-be7000-rf-select-pinctrl.patch) | 用 pinctrl 控制 5 GHz 射频路径，支持运行时切换模式。 |
| [008](../patches/tree/008-iwinfo-freqlist-per-radio.patch) | iwinfo 分别列出每个射频的可用频率。 |
| [009](../patches/tree/009-image-keep-openwrt-prefix.patch) | 保留镜像文件名的 `openwrt` 前缀。 |
| [010](../patches/tree/010-kernel-config-cma.patch) | 为 DTS 预留内存池启用 CMA。 |
| [011](../patches/tree/011-dts-be7000-tz-reservations.patch) | 预留 TrustZone 和引导程序的内存。 |
| [012](../patches/tree/012-dts-be7000-reserve-crashstash.patch) | 为 crashstash 预留 512 KiB。 |
| [013](../patches/tree/013-sysupgrade-no-provisioning-volume.patch) | 跳过 `provisioning` 卷，确保原厂引导程序能在 UBI 卷 0 找到内核。 |
| [014](../patches/tree/014-qualcommbe-ppe-offload.patch) | PPE 硬件加速，来自 OpenWrt PR 24178 的补丁系列，见下文 |
| [015](../patches/tree/015-ath11k-firmware-skip-hash.patch) | ath11k-firmware，不再检查由 git 打包出的压缩包的哈希。这个哈希取决于构建机器上的 git、tar 和 zstd，CI 运行器镜像更新后同一个提交打出了不同的哈希，构建因此在 "Hash mismatch" 处中断。源码提交本身仍然是固定的 |
| [016](../patches/tree/016-dts-be7000-cpu-voltage-floor.patch) | 将 CPU 最低供电电压设为 875 mV。 |
| [017](../patches/tree/017-base-files-openwrt-compatible-release.patch) | 为第三方脚本提供兼容 OpenWrt 的发行版信息。 |
| [020](../patches/tree/020-qcom-ppe-depend-on-nf-flow.patch) | 为 `kmod-qcom-ppe` 添加 `kmod-nf-flow` 依赖。 |

## LuCI 和软件包

以下补丁用于软件包源码。部分软件包需要另行安装。

| `patches/feeds/luci/` | 作用 |
|---|---|
| [010](../patches/feeds/luci/010-confirm-new-lan-address.patch) | 更改 LAN 地址后可在新地址重新登录并确认设置，回退等待时间为 120 秒。 |

| `patches/luci/` | 作用 |
|---|---|
| [network-js-mlo.diff](../patches/luci/network-js-mlo.diff) | LuCI 需要单个射频名称时，使用 MLO 网络列表中的第一个射频。 |
| [wireless-js-be7000.diff](../patches/luci/wireless-js-be7000.diff) | 在无线页面添加 5 GHz 模式面板。 |

| `patches/feeds/packages/` | 作用 |
|---|---|
| [0001](../patches/feeds/packages/0001-minidlna-ffmpeg-channel-layout.patch) | 让 MiniDLNA 适配指定版本 FFmpeg 的声道布局接口。 |
| [0002](../patches/feeds/packages/0002-ffmpeg-v4l2m2m-filter-dependencies.patch) | 仅在依赖满足时启用 FFmpeg V4L2 M2M 硬件滤镜。 |

| `patches/feeds/roamd/` | 作用 |
|---|---|
| [0001](../patches/feeds/roamd/0001-leave-mlo-networks-alone.patch) | 保留 MLO 网络原有设置。 |
| [0002](../patches/feeds/roamd/0002-no-self-update-check-on-beam-wrt.patch) | 在 Beam WRT 上跳过 roamd 上游自更新检查。 |
| [0003](../patches/feeds/roamd/0003-beam-wrt-nodes-install-from-their-own-feed.patch) | 允许 Beam WRT 节点从自身软件源安装 roamd。 |
| [0004](../patches/feeds/roamd/0004-beam-wrt-node-packages-from-the-controller.patch) | 允许 Beam WRT 控制器将自身软件源中的软件包传给节点。 |

| `beam-apps-feed/zapret-manager-beam/patches/` | 作用 |
|---|---|
| [001](../beam-apps-feed/zapret-manager-beam/patches/001-steer-plugin-registry.patch) | Zapret Manager 通过 Steer 注册表检查插件。 |
| [002](../beam-apps-feed/zapret-manager-beam/patches/002-steer-remove-real-packages.patch) | 卸载 Steer 时跳过未安装的软件包，读取已安装软件包列表失败时停止并报错。 |

## 硬件加速（PPE）

最初的 BE7000 移植将数据包交给 CPU 处理。源码树补丁 014 基于 OpenWrt PR 24178 的 0500–0520 系列，为 PPE 添加路由和 NAT 功能，包括 switchdev 桥接、L3 流表、netfilter flowtable、IPv6、PPPoE、WAN VLAN 和 Wi-Fi 虚拟端口。

- 0906。PPE 只有在多字宽表的一整行都写完以后才会生效。原来的补丁系列只改单个字，结果端口没有 L3 接口，PPPoE 也没有 router MAC 位。流表项装上了，但从来没有命中过，所有流量都以 L3 no-route 的原因送到 CPU。
- mac80211 [393](../patches/mac80211-subsys/393-wifi-mac80211-end-forward-path-at-ap-interface.patch)（patches/mac80211-subsys）。ath12k 没有实现 net_fill_forward_path，mac80211 于是返回错误，内核就把经过网桥到 Wi-Fi 客户端的整条路径丢掉了。流表项的输出设备一直是 br-lan，PPE 拒绝了所有回程方向。现在对于接入点，路径会一直走到 Wi-Fi 接口本身。
- 0905。驱动自己接收路径里的 bug，不开加速也存在。
- 0907。以前端口一加入网桥，PPE 桥接就启动了。现在这是一个单独的选项。

在早期的一次 WAN 下载测试中，修复前所有包都因没有路由而送到 CPU。修复后 PPE 完成了 86% 数据包的路由和地址转换，约 2% 在建立连接时交给 CPU，另有 12% 因其他原因交给 CPU。比例仅代表这次测试。

![开启加速时下载流量的包去了哪里](img/ppe-packet-path-zh.svg)

可在网络菜单的硬件加速页面启用。Wi-Fi 上行仍有部分处理由 CPU 完成，符合条件的流量通过虚拟端口进入 PPE。硬件桥接需单独启用，默认关闭。

## 部分主板上的以太网接收问题

1.3.0 之前，部分板子装完固件后以太网收不到数据。链路是通的，但 MAC 一帧都收不到，Wi-Fi 却正常。原因出在供电上。DTS 里的 l2 稳压器是从 Qualcomm 参考板照搬过来的，内核通过 RPM 对它发出的请求让 SoC 在连接 QCA8084 的 10G-QXGMII 通道上的接收器失灵了，而这条通道的所有寄存器和时钟都和原厂固件一模一样。这个问题是在 zerc00l 的板子上找到的，我们可以远程登录那台设备做测试。修复是补丁 005。排查经过见 [issue #1](https://github.com/timofey-maykov/be7000-openwrt/issues/1) 和 4PDA 上的讨论帖。

## 5 GHz 上的两个射频

在原厂固件上，QCN9274 5 GHz 模块可以作为两个独立的射频（5G-1 和 5G-2）工作。为此原厂固件会加载另一套固件，也就是 dual-MAC 固件，并配上不同的板级数据（board id 是 0x1008 而不是 0x02）。这套固件本来就在 firmware-2.bin 里，ath12k 也能加载，但它只根据 OTP 里的 board id 来选，而 BE7000 的 OTP 里没有这个值。

| 补丁 `patches/mac80211-ath12k/` | 作用 |
|---|---|
| [308](../patches/mac80211-ath12k/308-wifi-ath12k-dt-board-id-selects-dualmac.patch) | DTS 里的 board id 也可以选中 dual-MAC 固件 |
| [309](../patches/mac80211-ath12k/309-wifi-ath12k-pci-fixed-mem-keep-all-segments.patch) | 使用固定射频内存时，把固件要的每一段内存都交给它。dual-MAC 要六段，其中包括 MLO 全局内存，给少了它就不会回应 |
| [310](../patches/mac80211-ath12k/310-wifi-ath12k-board-id-parameter.patch) | ath12k 模块参数 board_id，覆盖 DTS 里的 board id，带上 0x1000 位时取消 DTS 对射频数量的限制 |

模式用 be7000-5g-split（on, off, status）切换，也可以在 网络, 无线 页面顶部的 5 GHz 模式区域切换。脚本会设置参数，在 PCI 总线上重新绑定模块，不用重启路由器，然后在 Wi-Fi 配置里加上第二个 5 GHz 射频，并复制第一个射频上的网络。选择保存在 /etc/config/be7000。启动时 S09 的 init 脚本会在 ath12k 加载之前准备好模式，模块一启动就处在这个模式下。dual-MAC 用的板级数据是原厂的（bdwlan.b1008），以 board.bin 的名字打包。

和原厂固件（set_5g_split）一样，双射频模式下脚本会翻转射频控制线。TLMM6 设为 1，TLMM7 设为 0，单射频时反过来。DTS 用 pinctrl 状态而不是 gpio-hog 来设置这两根线，否则运行中没法改（tree 007）。原厂固件对双射频有单独的校准数据，在 ART 偏移 0x33000，单射频在 0x65000。脚本会把对应的那一份放进 ath12k 读取的文件里。

双射频时，iwinfo 只给每个射频列出它自己的信道（tree 008）。以前 LuCI 会把上半段射频的信道也提供给下半段射频，结果 AP 起不来。

## 5 GHz 扫描和恢复

QCN9274 固件崩溃时，ath12k 会重启固件并重新建立数据通路。如果这时 hostapd 正在删除带有已连接客户端的 MLO 接口，或者 LuCI 正在读取信道统计，内核就会崩溃，路由器随之重启。

| 补丁 `patches/mac80211-ath12k/` | 作用 |
|---|---|
| [311](../patches/mac80211-ath12k/311-wifi-ath12k-skip-links-without-vdev-on-scan-failure.patch) | 扫描失败时，ath12k 跳过没有 vdev 的链路。 |
| [312](../patches/mac80211-ath12k/312-wifi-ath12k-keep-peer-table-valid-during-recovery.patch) | 固件恢复期间不再在读取者使用时释放 peer 地址表，表不存在时查找直接返回空，而不是读取零地址 |
| [313](../patches/mac80211-ath12k/313-wifi-ath12k-keep-crash-flush-until-rings-are-rebuilt.patch) | 只有在 CE 和 DP 环重新建立之后才清除 CRASH_FLUSH 标志，否则恢复期间发出的 WMI 命令会写进指向已释放内存的环 |
| [314](../patches/mac80211-ath12k/314-wifi-ath12k-keep-link-sta-table-valid-during-recovery.patch) | 对按地址查找的站点表做同样处理，并且恢复失败后 WMI 命令和数据会被直接拒绝，不再写进拆了一半的环 |
| [315](../patches/mac80211-ath12k/315-wifi-ath12k-skip-links-without-vdev-on-ml-station-remove.patch) | 删除 MLO 站点时跳过固件崩溃后已经没有 vdev 的链路，以前内核会在这种链路上读取零地址 |
