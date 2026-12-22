# 小米 BE7000 的 ubootmax / maxpart 分区

108.5 MiB 的 maxpart 分区需要 [`bootloader/maxpart/`](../bootloader/maxpart/README.zh.md) 中的替换 U-Boot。Beam WRT 镜像不包含这个 U-Boot，也不会写入引导程序或替换 MIBIB。

原厂双槽安装继续使用小米 U-Boot。只有路由器已经是 maxpart 分区时，才按本页升级。把原厂路由器转换成 maxpart 的文件和步骤在 [`bootloader/maxpart/`](../bootloader/maxpart/README.zh.md)。

## 如何确认分区

在路由器上执行 `cat /proc/mtd`。MTD 编号可以不同，第二列的大小必须一致。

| 分区 | 大小 |
| --- | --- |
| 一个 `rootfs` | `06c80000`（108.5 MiB） |
| `bdata` | `00080000` |
| `crash` | `00080000` |
| `kf` | `00040000` |

表中不能有 `rootfs_1`、独立的 `overlay` 或 `crash_syslog`。`0:art` 仍为 `00100000`，并且仍有 `0:training`。

配置保存在这个唯一 `rootfs` 里的 UBI 卷 `rootfs_data`。不需要单独的 MTD `overlay` 分区。`bigoverlay` 在这种布局上不会迁移 `/overlay`。

请确认正在运行的是替换 U-Boot。`0:APPSBL` 的前 530724 字节必须与 `openwrt-ipq9574_xiaomi_be7000-u-boot.mbn` 一致，MD5 为 `6300d5899ffbb515805758fedf4c71ca`。内核命令行必须包含 `ubi.mtd=rootfs`。

## 升级已安装的 Beam WRT

使用与其他受支持布局相同的 `sysupgrade.bin`。写入前检查：

```sh
cat /proc/mtd
cat /proc/cmdline
ubinfo -a
```

内核命令行必须包含 `ubi.mtd=rootfs`。`ubi0` 必须正好有三个正常的动态卷，顺序为 `kernel`、`rootfs`、`rootfs_data`。检查失败时请停止，不要使用 `-F`。

**单槽没有自动回退。** 请先把配置和 MTD 备份保存到电脑。`factory.ubi` 和 `install-from-stock.sh` 只适用于原厂两个 40 MiB 槽和小米 U-Boot。

## 从原厂分区转换

把原厂路由器改成 maxpart 需要更换引导程序并写入新的分区表。固件镜像不会执行这一步。所需的 U-Boot 镜像、maxpart MIBIB、刷写脚本和转换命令在 [`bootloader/maxpart/`](../bootloader/maxpart/README.zh.md)。请先备份 `bdata`、MIBIB 和 U-Boot。转换完成后先核对本页的分区表，再从替换 U-Boot 的恢复页面写入固件。之后的升级使用 sysupgrade。
