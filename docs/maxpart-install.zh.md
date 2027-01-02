# 小米 BE7000 的 ubootmax / maxpart 分区

108.5 MiB 的 maxpart 分区需要 [`bootloader/maxpart/`](../bootloader/maxpart/README.zh.md) 中的替换 U-Boot。Beam WRT 镜像不包含这个 U-Boot，也不会写入引导程序或替换 MIBIB。

原厂双槽安装继续使用小米 U-Boot。只有路由器已经是 maxpart 分区时，才按本页升级。把原厂路由器转换成 maxpart 的文件和步骤在 [`bootloader/maxpart/`](../bootloader/maxpart/README.zh.md)。

## 如何确认分区

在路由器上执行 `cat /proc/mtd`。MTD 编号可以不同，第二列的大小必须一致。

| 分区 | 大小 |
| --- | --- |
| 一个 `rootfs` | `06c80000`（108.5 MiB） |
| `0:APPSBLENV` | `00080000` |
| `0:ART` | `00100000` |
| `0:TRAINING` | `00080000` |
| `bdata` | `00080000` |
| `crash` | `00080000` |
| `kf` | `00040000` |

表里每个分区都必须只出现一次，擦除块大小为 `00020000`。表中不能有 `rootfs_1`、独立的 `overlay` 或 `crash_syslog`。这些是受支持 maxpart MIBIB 里的大小，不支持其他变体。

固件随后会把这种布局识别为 `single`。大小与上表只差一项的表，或者带 `kf`、带搬移过的 `bdata` 但 `rootfs` 大小不同的表，都会在任何写入之前被拒绝，不会被当成普通单槽布局。那类布局的 UBI 卷检查不一样。

配置保存在这个唯一 `rootfs` 里的 UBI 卷 `rootfs_data`。不需要单独的 MTD `overlay` 分区。`bigoverlay` 在这种布局上不会迁移 `/overlay`。

请确认正在运行的是替换 U-Boot。`0:APPSBL` 的前 530724 字节必须与 `openwrt-ipq9574_xiaomi_be7000-u-boot.mbn` 一致，MD5 为 `6300d5899ffbb515805758fedf4c71ca`。内核命令行必须包含 `ubi.mtd=rootfs`。`ubi.mtd=overlay` 是允许的，它由 device tree 追加，升级程序会忽略它。任何其他 `ubi.mtd` 值（包括 `ubi.mtd=rootfs_1`）都应停止。

## 升级已安装的 Beam WRT

使用与其他受支持布局相同的 `sysupgrade.bin`。写入前检查：

```sh
cat /proc/mtd
cat /proc/cmdline
ubinfo -a
for f in mtd_num eraseblock_size ro_mode volumes_count; do echo "$f $(cat /sys/class/ubi/ubi0/$f)"; done
for d in /sys/class/ubi/ubi0_[0-9]*; do echo "$(basename "$d") $(cat $d/name) $(cat $d/type) corrupted=$(cat $d/corrupted) upd_marker=$(cat $d/upd_marker)"; done
```

内核命令行必须包含 `ubi.mtd=rootfs`；`ubi.mtd=overlay` 是允许的。`ubi.mtd=rootfs` 和 `ubi.mtd=rootfs_1` 同时出现就是冲突，请停止。任何其他 `ubi.mtd` 值都应停止。`ubi0` 必须是 `rootfs` 对应的 MTD 设备，逻辑擦除块大小为 `126976`、`ro_mode` 为 `0`，并且正好有三个正常的动态卷，号码必须符合要求：`kernel` 在 `ubi0_0`，`rootfs` 在 `ubi0_1`，`rootfs_data` 在 `ubi0_2`，每个卷的 `corrupted` 和 `upd_marker` 都为 `0`。检查失败时请停止，不要使用 `-F`。

**单槽没有自动回退。** 升级会格式化唯一的 `rootfs`，并只恢复配置归档。不在该归档中的文件会被删除，也不会自动恢复。请另行备份这些文件。MTD 备份保留的是原始副本，sysupgrade 不会从中恢复这些文件。请先把配置归档和 MTD 备份保存到电脑。`factory.ubi` 和 `install-from-stock.sh` 只适用于原厂两个 40 MiB 槽和小米 U-Boot。

**升级前先关闭桥接卸载。** 桥接卸载由 UCI 选项 `be7000.ppe.bridge_offload` 控制，PPE 的 init 脚本在启动时把它写入 `/etc/modules.conf`，因此只改这个文件会在下次启动时被覆盖。开启该选项时，若端口在驱动仍在注册 notifier 期间加入网桥，它会访问尚未发布的桥接状态并导致启动崩溃；补丁 [0925](../patches/0925-net-qcom-ppe-publish-bridge-before-notifiers.patch) 会提前发布该状态。先用 `uci -q get be7000.ppe.bridge_offload` 记录当前的值。该选项在升级后会保留，因此无论当前运行的是哪个构建，都要在升级前关闭它：先执行 `/usr/libexec/be7000-ppe bridge off` 并重启，再升级。只有当记录的值是 `1`，并且确认新镜像带有补丁 0925（例如通过它的补丁列表或发布说明）之后，才能重新打开它；确认后在新镜像启动后执行 `/usr/libexec/be7000-ppe bridge on` 并再次重启。否则请保持关闭。 用 `scripts/linux738/build.sh` 构建的镜像不包含该补丁。在单槽布局上，如果新内核在开启该选项时无法启动，没有可回退的槽。

**没有经过验证的恢复方式时请停止。** 备份不等于退路：升级中断可能让唯一的槽无法启动。原厂的双槽回退在这里不适用，本仓库也没有替换 U-Boot 恢复页面可用的恢复镜像。升级前请先准备好已经验证过的镜像和恢复步骤。如果没有，就不要开始升级。

1.6.8 到 1.6.11 没有 maxpart 三卷检查。是否格式化唯一的 rootfs 由正在运行的系统决定，新选的 sysupgrade 文件不会提前带来自己的检查。在这些版本上，maxpart 分区会被当作普通单槽处理，即使多出一个卷也会走到格式化。1.6.12 是第一个带这项检查的发布：受保护的镜像是指定 sha256 b7a0e71a7fcedae0d0326fc7c190d9a2bee0dbe1e268bc1e60b0a33e3adefde4 的已发布 1.6.12 文件 openwrt-qualcommbe-ipq95xx-xiaomi_be7000-squashfs-sysupgrade.bin；sha256 不同的任何 1.6.12 构建都必须手工完成上面的检查。在没有这项检查的构建上，请在运行中的系统上手工执行上面的检查，遇到任何多余的卷、不一致的几何参数、任何数值不符或已设置的更新标记就停下来。

## 从原厂分区转换

本仓库和任何已发布的版本都不包含经过验证、可供替换 U-Boot 恢复页面使用的首次安装镜像。在该镜像被明确指定并核对之前，不要开始转换。`sysupgrade.bin` 是给已经在运行的 Beam WRT 使用的 tar 包。原厂 `factory.ubi` 只适用于两个 40 MiB 槽和小米 U-Boot。

把原厂路由器改成 maxpart 需要更换引导程序并写入新的分区表。固件镜像不会执行这一步。所需的 U-Boot 镜像、maxpart MIBIB、刷写脚本和转换命令在 [`bootloader/maxpart/`](../bootloader/maxpart/README.zh.md)。请先备份完整的 `bdata` 分区、原厂 `overlay`、MIBIB、两份 U-Boot 和环境分区。转换时的擦除会覆盖原厂 overlay 的一部分。这次擦除之后没有经过验证的方法退回原厂固件，所以把转换当作只能向前的一步，只有在手里已有这种分区表的已验证恢复镜像和原厂转储时才动手。转换完成后核对本页的分区表。已经在运行的 Beam WRT 之后再用 sysupgrade 升级。
