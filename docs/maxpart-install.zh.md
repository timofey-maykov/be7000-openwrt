# 小米 BE7000 的 ubootmax / maxpart 分区

本分支支持已经改成 108.5 MiB 单槽分区表的路由器。固件镜像本身不会写入引导程序，也不会替换 MIBIB。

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

## 升级已安装的 Beam WRT

使用与其他受支持布局相同的 `sysupgrade.bin`。写入前检查：

```sh
cat /proc/mtd
cat /proc/cmdline
ubinfo -a
```

内核命令行必须包含 `ubi.mtd=rootfs`。`ubi0` 必须正好有三个正常的动态卷，顺序为 `kernel`、`rootfs`、`rootfs_data`。检查失败时请停止，不要使用 `-F`。

**单槽没有自动回退。** 请先把配置和 MTD 备份保存到电脑。`factory.ubi` 和 `install-from-stock.sh` 只适用于原厂两个 40 MiB 槽。

## 从原厂分区转换

把原厂路由器改成 maxpart 属于引导程序和分区表操作，不是这个镜像会执行的步骤。请先备份 `bdata`、MIBIB 和 U-Boot。转换完成后先核对本页的分区表，再用 sysupgrade 安装 Beam WRT。原厂安装脚本不适用于这种布局。
