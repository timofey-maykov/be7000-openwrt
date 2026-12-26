# maxpart 分区所需的替换 U-Boot

[Русский](README.md) · [English](README.en.md)

Beam WRT 镜像包含内核和根文件系统。镜像里没有 U-Boot，也不会写入引导程序或 MIBIB。

原厂双槽安装继续使用小米 U-Boot。108.5 MiB 的 maxpart 分区需要本目录中的替换 U-Boot。这个引导程序从 `ubi.mtd=rootfs` 启动，并提供用来写入新分区表的恢复页面。

如果路由器已经只有一个大小为 `06c80000` 的 `rootfs`，并且已经在运行这个 U-Boot，就不必再转换，直接用 `sysupgrade.bin` 升级。[检查并升级 maxpart](../../docs/maxpart-install.zh.md)

## 文件

| 文件 | 用途 |
| --- | --- |
| `openwrt-ipq9574_xiaomi_be7000-u-boot.mbn` | 替换用的 U-Boot 2016.01。大小 530724 字节。MD5 `6300d5899ffbb515805758fedf4c71ca`。SHA-256 `789632a86d8a2b9ecf299ed75dc939cca2be7eab66c4f5d9233a26662d9b48c4` |
| `be7000-mibib-maxpart.bin` | maxpart MIBIB。一个 `rootfs`，大小 `0x06c80000`，`bdata` 位于 `0x07dc0000`。MD5 `aacc8230fe98386d9b2b9a9f7cb0a615`。SHA-256 `063fe4435f20f609230685d8388756a0900a00d02edce92049414c12366c50a5` |
| `flash_be7000_uboot.sh` | 分两步。`backup` 只导出 MIBIB、环境、两份 U-Boot、ART、完整的 `bdata` 分区和原厂 `overlay` 并生成清单，不改其他任何内容。`flash` 核对这份清单，然后设置恢复环境，并且只写入 `0:APPSBL` |
| `convert-maxpart.txt` | 把 `bdata` 从 `0x06140000` 复制到 `0x07dc0000` 的 U-Boot 命令 |
| `restore-stock.txt` | 在恢复原厂 MIBIB 和 U-Boot 之前，把 `bdata` 复制回去的 U-Boot 命令，并给出环境恢复顺序 |
| `SHA256SUMS` | 三个二进制文件和脚本的校验和 |

复制到路由器之前，先在电脑上检查这些文件：

```sh
sh scripts/check-maxpart-kit.sh
```

刷写脚本要求原厂 MIBIB 的 MD5 为 `56734ba03085ef48a2bad9beddbc1f73`。如果当前 MIBIB 不同，请停止并核对备份。

这些文件来自 BE7000 的 ubootmax 转换套件。套件里的 SSH 解锁工具和旧固件镜像没有放进本仓库。这里保存的是已经编译好的 U-Boot，对应源码不在本仓库中。

## 什么时候需要替换 U-Boot

| 当前分区 | U-Boot |
| --- | --- |
| 原厂 `rootfs` 和 `rootfs_1`，大小都是 `02800000` | 普通安装 Beam WRT 时继续使用小米 U-Boot |
| QWRT 单槽 | 使用已经匹配该分区表的引导程序 |
| 一个大小为 `06c80000` 的 `rootfs`，保留 `bdata`，没有 `rootfs_1` 和 `overlay` | 必须使用本目录中的替换 U-Boot |

maxpart 这一行是精确的。七个分区都必须各出现一次，大小和 `00020000` 擦除块都与原厂一致：`rootfs` `06c80000`、`bdata` `00080000`、`crash` `00080000`、`kf` `00040000`、`0:appsblenv` `00080000`、`0:art` `00100000`、`0:training` `00080000`。大小不同、擦除块不同、重复、缺少分区，或者 `rootfs` 大小接近但不相等，都会在任何卸载或格式化之前被拒绝。在 `rootfs` 为 `06c00000` 的 RC06 单槽分区表和 `06f00000` 的 QWRT 111 MiB 分区表之间只存在 maxpart，所以这个区间里任何与精确 maxpart 配置不符的 `rootfs` 大小都会被拒绝，包括同时缺少 `bdata` 和 `kf` 的分区表。有意接受的名字变体是：`0:appsblenv`、`0:art`、`0:training` 和 `kf` 不区分大小写；`bdata` 可以写成 `bdata` 或 `0:bdata`；`rootfs` 和 `crash` 必须小写。

原厂分区上的 Beam WRT 不需要这个 U-Boot。maxpart 路由器不能走小米原厂启动路径：原厂分区表、旧的 `bdata` 地址和双槽安装程序都不匹配这种布局。

## 从原厂路由器转换

这个过程会改写引导程序和分区表。单槽没有自动回退。请先把 MIBIB、两份 U-Boot、环境分区、ART、完整的 `bdata` 分区和原厂 `overlay` 保存到电脑。不要写入 `0:SBL*`、`0:QSEE*`、`0:CDT*` 或 `0:ART`。

本仓库和当前 1.6.8 发布都不包含经过验证、可供替换 U-Boot 恢复页面使用的首次安装镜像。在该镜像被明确指定并核对之前，不要开始这个过程。`sysupgrade.bin` 用于升级已经在运行的 Beam WRT。原厂 `factory.ubi` 只适用于两个 40 MiB 槽和小米 U-Boot。

擦除 `0x7dc0000` 之后，转换只能向前进行。从这个时刻起没有经过验证的方法退回原厂固件：写回保存的 overlay 转储需要原厂系统能正常启动，替换 U-Boot 无法启动原厂分区表，而从它的控制台恢复 `0:APPSBLENV` 也没有经过验证。如果复制没有完成或没有通过核对，重试可以把转换推进到 maxpart，但不能恢复原厂设置。如果你手里没有这种分区表的已验证恢复镜像和原厂转储，就不要执行擦除。

原厂固件需要 root SSH。原厂地址是 `192.168.31.1`。[原厂 SSH 说明](../../docs/instruction/1-install-zh.txt)

1. 用 `cat /proc/mtd` 确认原厂分区：`rootfs` 和 `rootfs_1` 都是 `02800000`。
2. 把脚本和 U-Boot 镜像复制到路由器的 `/tmp`。在仓库根目录执行，或者先 `cd bootloader/maxpart` 再去掉目录前缀。

```sh
scp -O bootloader/maxpart/flash_be7000_uboot.sh bootloader/maxpart/openwrt-ipq9574_xiaomi_be7000-u-boot.mbn root@192.168.31.1:/tmp/
ssh root@192.168.31.1 'md5sum /tmp/flash_be7000_uboot.sh /tmp/openwrt-ipq9574_xiaomi_be7000-u-boot.mbn'
```

U-Boot 的 MD5 必须是 `6300d5899ffbb515805758fedf4c71ca`。

3. 在路由器上运行第一步。这一步只读取，不改 NVRAM，也不写任何 MTD 分区。

```sh
ssh root@192.168.31.1 'chmod +x /tmp/flash_be7000_uboot.sh && /tmp/flash_be7000_uboot.sh backup'
```

脚本会拒绝非原厂双槽分区表，按原厂 MIBIB 核对每个要导出的分区大小和擦除块，拒绝覆盖已经存在的 `/tmp/be7000-backup`，核对 U-Boot 和原厂 MIBIB 的哈希，并在导出长度不等于分区大小时拒绝继续。`0:APPSBL_1` 包含在备份里。它不打印清单哈希：第二步需要的是电脑上那份备份的哈希，由操作员从已校验的副本里取。`overlay` 转储是在原厂系统运行时对活动分区的直接读取，没有卸载也没有快照。长度和 MD5 只能说明字节被完整读出，不能说明其中的文件系统是一致的。

4. 把 `/tmp/be7000-backup` 复制到电脑并在电脑上校验。保留这份电脑上的副本是手工前提：路由器无法判断副本是否存在。电脑上没有这份副本时不要开始第二步。

```sh
scp -O -r root@192.168.31.1:/tmp/be7000-backup .
(cd be7000-backup && md5sum -c CHECKSUMS.md5)
(cd be7000-backup && awk '{print $2, $4}' manifest.txt | sort > manifest.digests && awk '{print $2, $1}' CHECKSUMS.md5 | sort > checksums.digests && cmp manifest.digests checksums.digests && echo "every manifest dump matches its CHECKSUMS.md5 digest")
```

如果主机上没有 `md5sum`，用 `md5` 校验同一份清单：

```sh
(cd be7000-backup && while read -r want file; do [ "$(md5 -q "$file")" = "$want" ] || { echo "$file FAILED"; exit 1; }; done < CHECKSUMS.md5 && echo "all files OK")
```

在电脑上执行第二步之前，检查 `bdata` 转储的尾部，并从同一份已校验的副本里取清单哈希。这些命令只复制前 `0x20000` 个字节，所以偏移之后任何其他字节都会被丢掉。计数必须为 0；如果不是 0 就停止。尾部读取失败时脚本不打印哈希：不要刷写。第 5 步中的 `<manifest md5>` 只在尾部读取成功后才打印。`bdata` 文件名从清单里取：

```sh
bdata=$(awk '$1 == "bdata" { print $2 }' be7000-backup/manifest.txt)
if tail -c +131073 "be7000-backup/$bdata" > bdata-tail.bin; then
	LC_ALL=C tr -d '\377' < bdata-tail.bin | wc -c
	if command -v md5sum >/dev/null 2>&1; then
		md5sum be7000-backup/manifest.txt
	else
		md5 -q be7000-backup/manifest.txt
	fi
else
	echo "bdata tail read failed: do not flash"
fi
```

脚本选用 `md5sum`，没有它的主机用 `md5 -q`。两者都在读取成功的分支里，所以读取失败时两种情况都不打印哈希。

5. 用电脑在第 4 步打印的清单哈希在路由器上运行第二步。对于经过验证的安装，这是不可回头的一步：第二步会改四个 NVRAM 值并写入 `0:APPSBL`。是否继续要在这里决定，而不是在第 7 步的坏块检查之后。那个检查只能在替换 U-Boot 控制台里做，因为原厂 Linux 系统显示不出 NAND 的原厂坏块，所以它发生在这一步之后，在那里停下就意味着路由器已经在替换 U-Boot 上。执行这一步之前必须已经手里有已验证的恢复镜像和原厂转储。

```sh
ssh root@192.168.31.1 '/tmp/flash_be7000_uboot.sh flash /tmp/be7000-backup <manifest md5>'
```

脚本会再次核对清单哈希以及每个导出的长度和 MD5，确认 `0:APPSBL` 的 `/dev/mtd` 存在，核对每个必需分区的擦除块，重新读取不可变分区并在设备已经和校验过的备份不一致时拒绝继续，要求 `bdata` 在 `0x20000` 之后的尾部全是 `0xff`（否则转换会丢数据），并把原厂 `0:APPSBL` 和 `0:APPSBLENV` 转储复制到 `/root/be7000-recovery` 并校验。然后通过 `nvram` 设置 `boot_wait`、`uart_en`、`ipaddr` 和 `serverip`。每次赋值都会检查并回读，`nvram commit` 之后还会再回读全部四项。只有当四个新值都回读正确时才写入 `0:APPSBL` 并检查回读；如果写入或回读失败，不要重启，并从 `/root/be7000-recovery` 写回保存的 APPSBL 和 APPSBLENV，因为只恢复 APPSBL 会留下新的启动环境。这些路径能熬过重启，而 `/tmp` 里的备份不能。赋值失败或回读不一致时绝不会写入引导程序：脚本先把四项原来的值写回、再回读一遍，然后以错误退出。如果这次回读和原来的值不一致，或者读取原值时失败，脚本会要求写回保存的 APPSBLENV 转储，不会把回滚报告为完成。
6. 关闭路由器，按住 RESET，接通电源，并继续按住 RESET 超过 3 秒。打开 `http://192.168.1.1`。刷写脚本会把恢复地址设成这个值。
7. 在 U-Boot 控制台执行 `convert-maxpart.txt` 中的命令。如果 `nand bad` 列出 `0x06140000`–`0x0615ffff` 或 `0x07dc0000`–`0x07e3ffff` 中的任何块，请停止。这份命令在 `nand device 0` 之后、第一次读写之前执行 `nand bad`，这两个范围正是它读取和擦除的范围。擦除 `0x7dc0000` 会覆盖原厂 overlay 的一部分。如果过程在这次擦除之后、上传新 MIBIB 之前停止，原厂分区表仍然有效，但这些 overlay 块已经丢失。重新复制 `bdata` 不能恢复它们，从这个时刻起也没有经过验证的方法退回原厂固件，所以请继续把转换推进到 maxpart。擦除之后转换只能向前进行。本仓库目前不包含这个恢复镜像。
8. 在 U-Boot 的分区表页面上传 `be7000-mibib-maxpart.bin`。继续按住 RESET，让设备回到恢复页面。
9. 确认只有一个大小为 `0x6c80000` 的 `rootfs`，并且 `bdata` 位于 `0x7dc0000`。
10. 从替换 U-Boot 的恢复页面写入已经为这种分区核对过的恢复镜像。不要使用原厂的 `factory.ubi` 或 `install-from-stock.sh`。它们只适用于两个 40 MiB 槽和小米 U-Boot。本仓库目前不包含这个恢复镜像。
11. maxpart 上已经运行 Beam WRT 之后，后续升级使用与其他受支持布局相同的 `sysupgrade.bin`。写入前确认 `ubi.mtd=rootfs`，以及三个 UBI 卷 `kernel`、`rootfs`、`rootfs_data`。任何已发布的版本都不执行这项检查，包括 1.6.8、1.6.9 和 1.6.10：在这些版本上 maxpart 分区会被当作普通单槽处理，即使多出一个卷也会走到格式化。使用这些镜像时请手工完成这项检查，遇到多余的卷或不一致的几何参数就停下来。

## 恢复原厂分区

恢复流程还没有完成，所以不要开始。`restore-stock.txt` 开头有同样的停止说明：目前没有经过验证的方式能从替换 U-Boot 控制台写回 `0:APPSBLENV`，而擦除无法撤销。maxpart 还能启动时，请让路由器留在 maxpart。

等这条路存在以后，使用 `restore-stock.txt` 和转换前保存的备份。请先保存当前配置。把 `bdata` 移回时会擦除 `0x06140000`–`0x061bffff`，这个范围位于当前 maxpart 的 `rootfs` 内。命令在第一次读取之前执行 `nand bad`，并在整个擦除范围 `0x06140000`–`0x061bffff` 或读取范围 `0x07dc0000`–`0x07e3ffff` 内出现坏块时停止。在 `cmp.b` 确认 `bdata` 副本一致之前，不要上传原厂 MIBIB 和 U-Boot；如果擦除和写入之间断电，请把复制和比较整个重做一遍。这次擦除之后，不要再启动旧的 maxpart 固件。

原厂环境存放在 `0:APPSBLENV` 里，刷写脚本通过 `nvram` 改了其中四个值。U-Boot 里的 `saveenv` 不会把它们还原。`restore-stock.txt` 给出的顺序是：写回保存的 APPSBLENV 转储，上传原厂 MIBIB，上传原厂 U-Boot，然后用小米修复工具恢复原厂固件。上传 MIBIB 之后要紧接着上传 U-Boot：原厂分区表配上替换 U-Boot 是启动不起来的。在原厂 U-Boot 控制台用 `printenv` 核对这四项只能看到它们的值，不能把它们改回去。

只有在两个 40 MiB 槽和小米 U-Boot 都恢复之后，才能再按原厂方式安装 Beam WRT。
