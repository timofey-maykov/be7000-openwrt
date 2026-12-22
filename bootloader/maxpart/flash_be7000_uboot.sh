#!/bin/sh
# 小米 BE7000:在原厂固件的 SSH 里只刷自编 U-Boot(用于换 108.5 MiB 分区表)
#
# 用法:把本脚本和 openwrt-ipq9574_xiaomi_be7000-u-boot.mbn 上传到 /tmp,
#     sh /tmp/flash_be7000_uboot.sh
#
# 分区表不在这里写:maxpart 把 bdata 挪进了原厂设置分区所在的位置，
# 原厂系统正挂着那个分区，只能在 U-Boot 里搬 bdata,再在网页里刷表。

. /lib/functions.sh

UBOOT=/tmp/openwrt-ipq9574_xiaomi_be7000-u-boot.mbn
UBOOT_MD5=6300d5899ffbb515805758fedf4c71ca
# 生成 be7000-mibib-maxpart.bin 用的原厂 MIBIB
STOCK_MIBIB_MD5=56734ba03085ef48a2bad9beddbc1f73
BK=/tmp/be7000-backup

die() {
	echo "错误: $*"
	exit 1
}

idx() {
	local i
	i=$(find_mtd_index "$1")
	[ -n "$i" ] || die "找不到分区 $1"
	echo "$i"
}

[ -f "$UBOOT" ] || die "找不到 $UBOOT"
[ "$(md5sum "$UBOOT" | cut -d' ' -f1)" = "$UBOOT_MD5" ] || die "U-Boot 文件校验和不对，请重新上传"

mibib=$(idx 0:MIBIB)
envp=$(idx 0:APPSBLENV)
uboot=$(idx 0:APPSBL)
art=$(idx 0:ART)
bdata=$(idx bdata)
grep -q '"rootfs_1"' /proc/mtd || die "没有 rootfs_1,这不是原厂分区表"
grep '"0:APPSBL"' /proc/mtd | grep -q " 00100000 " || die "0:APPSBL 不是 1 MiB"

echo "备份关键分区到 $BK ..."
mkdir -p "$BK"
for p in "$mibib:0MIBIB" "$envp:0APPSBLENV" "$uboot:0APPSBL" "$art:0ART" "$bdata:bdata"; do
	n=${p%%:*}; name=${p#*:}
	dd if="/dev/mtd$n" of="$BK/mtd${n}_$name.bin" bs=131072 2>/dev/null || die "读 mtd$n 失败"
done
(cd "$BK" && md5sum *.bin)

m=$(md5sum < "$BK/mtd${mibib}_0MIBIB.bin" | cut -d' ' -f1)
if [ "$m" != "$STOCK_MIBIB_MD5" ]; then
	echo "注意: 这台的原厂 MIBIB($m)和生成 maxpart 用的($STOCK_MIBIB_MD5)不同。"
	echo "先别继续，把 $BK/mtd${mibib}_0MIBIB.bin 拿回电脑核对。"
	exit 1
fi
grep -q 'CountryCode=' "$BK/mtd${bdata}_bdata.bin" || \
	die "bdata 里没找到 CountryCode,内容不像 bdata"
BDATA_MD5=$(md5sum < "$BK/mtd${bdata}_bdata.bin" | cut -d' ' -f1)

nvram set boot_wait=on
nvram set uart_en=1
nvram set ipaddr=192.168.1.1
nvram set serverip=192.168.1.10
nvram commit || die "nvram commit 失败"

echo "写入 U-Boot 到 /dev/mtd$uboot ..."
mtd write "$UBOOT" "/dev/mtd$uboot" || die "写入失败。不要重启，先 mtd write $BK/mtd${uboot}_0APPSBL.bin /dev/mtd$uboot"
len=$(wc -c < "$UBOOT")
[ "$(head -c "$len" "/dev/mtd$uboot" | md5sum | cut -d' ' -f1)" = "$UBOOT_MD5" ] || {
	echo "错误: U-Boot 读回不一致。不要重启!"
	echo "写回原厂: mtd write $BK/mtd${uboot}_0APPSBL.bin /dev/mtd$uboot"
	exit 1
}
echo "U-Boot 写入并校验通过"

echo
echo "完成。现在先把备份拷回电脑:"
echo "    scp -O -r root@<路由器IP>:$BK ."
echo "bdata 的 md5 是 $BDATA_MD5,最后进新系统核对要用，请记下。"
echo "然后断电，按住 RESET 通电 3 秒以上，打开 http://192.168.1.1"
exit 0
