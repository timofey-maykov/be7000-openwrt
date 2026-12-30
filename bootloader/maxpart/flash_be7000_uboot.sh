#!/bin/sh
# 小米 BE7000:两步刷自编 U-Boot(用于换 108.5 MiB 分区表)
#
# 第一步只读备份,不改 NVRAM,也不写任何 mtd:
#     sh /tmp/flash_be7000_uboot.sh backup
# 把 /tmp/be7000-backup 拷到电脑,校验以后再刷:
#     sh /tmp/flash_be7000_uboot.sh flash /tmp/be7000-backup <备份清单 md5>
#
# 分区表不在这里写:maxpart 把 bdata 挪进了原厂设置分区所在的位置，
# 原厂系统正挂着那个分区，只能在 U-Boot 里搬 bdata,再在网页里刷表。

UBOOT=/tmp/openwrt-ipq9574_xiaomi_be7000-u-boot.mbn
UBOOT_MD5=6300d5899ffbb515805758fedf4c71ca
# 生成 be7000-mibib-maxpart.bin 用的原厂 MIBIB
STOCK_MIBIB_MD5=56734ba03085ef48a2bad9beddbc1f73
BK=/tmp/be7000-backup
# 写完 U-Boot 以后 /tmp 里的备份会随重启消失,先把原厂 APPSBL 和 APPSBLENV 留一份到持久目录
RECOV=/root/be7000-recovery
# 出厂 MIBIB 里这些分区的大小(十六进制字节)。
# 0:MIBIB 8 块,APPSBLENV 4 块,APPSBL 和 APPSBL_1 各 8 块,
# ART 8 块,bdata 4 块,overlay 224 块,每块 0x20000。
PARTS="0:MIBIB=00100000 0:APPSBLENV=00080000 0:APPSBL=00100000 0:APPSBL_1=00100000 0:ART=00100000 bdata=00080000 overlay=01c00000"
# 上面每个分区的擦除块大小
EXPECT_ERASE=00020000
# 转换只搬 bdata 的前 0x20000 字节,后面 0x60000 字节必须是空的
BDATA_KEEP=131072
BDATA_TAIL=393216
# 重新读设备分区用的临时文件
FRESH=/tmp/be7000-fresh-read
# 进原厂系统后要核对的四个变量,以及刷机写进去的值
ENV_KEYS="boot_wait uart_en ipaddr serverip"
NEW_ENV="boot_wait=on uart_en=1 ipaddr=192.168.1.1 serverip=192.168.1.10"

die() {
	echo "错误: $*"
	exit 1
}

# 打印给操作员复制粘贴的路径要加引号:备份目录可能带空格
qpath() {
	printf "'%s'" "$(printf '%s' "$1" | sed "s/'/'\\\\''/g")"
}

usage() {
	echo "用法: sh $0 backup"
	echo "      sh $0 flash <备份目录> <备份清单 md5>"
	exit 1
}

# 分区名 -> "mtd号 十六进制大小 擦除块大小";一个都没有或不止一个都算错
part() {
	awk -v name="\"$1\"" '
		tolower($4) == tolower(name) {
			sub(/^mtd/, "", $1)
			sub(/:$/, "", $1)
			printf "%s %s %s\n", $1, tolower($2), tolower($3)
			n++
		}
		END { if (n != 1) exit 1 }
	' /proc/mtd
}

part_size() { echo "$1" | cut -d' ' -f2; }
part_erase() { echo "$1" | cut -d' ' -f3; }

# 只承认原厂双槽表,并按出厂 MIBIB 核对后面要用到的每个分区的大小和擦除块
check_table() {
	local p name info
	[ "$(awk 'tolower($4) == "\"rootfs_1\"" { n++ } END { print n + 0 }' /proc/mtd)" = 1 ] ||
		die "没有 rootfs_1,这不是原厂分区表"
	for p in rootfs rootfs_1; do
		info=$(part "$p") || die "找不到分区 $p"
		[ "$(part_size "$info")" = 02800000 ] || die "分区 $p 不是 40 MiB,这不是原厂分区表"
		[ "$(part_erase "$info")" = "$EXPECT_ERASE" ] ||
			die "分区 $p 的擦除块是 $(part_erase "$info"),出厂 MIBIB 里是 $EXPECT_ERASE"
	done
	for p in $PARTS; do
		name=${p%%=*}
		info=$(part "$name") || die "找不到分区 $name"
		[ "$(part_size "$info")" = "${p#*=}" ] ||
			die "分区 $name 的大小是 $(part_size "$info"),出厂 MIBIB 里是 ${p#*=}"
		[ "$(part_erase "$info")" = "$EXPECT_ERASE" ] ||
			die "分区 $name 的擦除块是 $(part_erase "$info"),出厂 MIBIB 里是 $EXPECT_ERASE"
	done
}

file_name() { # mtd号 分区名 -> 备份文件名
	echo "mtd$1_$(echo "$2" | tr -d ':').bin"
}

do_backup() {
	local p name info n size file got want tmp
	[ "$#" = 0 ] || usage
	[ ! -e "$BK" ] || die "备份目录 $BK 已存在。先把它拷到电脑,确认后再决定是否删除。不要用新读出的分区覆盖原厂备份。"
	check_table
	[ -f "$UBOOT" ] || die "找不到 $UBOOT"
	[ "$(md5sum "$UBOOT" | cut -d' ' -f1)" = "$UBOOT_MD5" ] || die "U-Boot 文件校验和不对,请重新上传"
	tmp=$BK.partial
	rm -rf "$tmp"
	mkdir -p "$tmp" || die "建不了 $tmp"
	: > "$tmp/manifest.txt"
	: > "$tmp/CHECKSUMS.md5"
	for p in $PARTS; do
		name=${p%%=*}
		info=$(part "$name") || die "找不到分区 $name"
		n=${info%% *}
		size=$(part_size "$info")
		want=$((0x$size))
		file=$(file_name "$n" "$name")
		dd if="/dev/mtd$n" of="$tmp/$file" bs=131072 2>/dev/null || die "读 mtd$n($name)失败"
		got=$(wc -c < "$tmp/$file" | tr -d ' ')
		[ "$got" = "$want" ] || die "mtd$n($name)只读到 $got 字节,应为 $want,备份不完整。"
		printf '%s %s %s %s\n' "$name" "$file" "$size" "$(md5sum "$tmp/$file" | cut -d' ' -f1)" >> "$tmp/manifest.txt"
		printf '%s  %s\n' "$(md5sum "$tmp/$file" | cut -d' ' -f1)" "$file" >> "$tmp/CHECKSUMS.md5"
	done
	mv "$tmp" "$BK" || die "改不了备份目录名"
	cat "$BK/manifest.txt"

	m=$(awk '$1 == "0:MIBIB" { print $4 }' "$BK/manifest.txt")
	if [ "$m" != "$STOCK_MIBIB_MD5" ]; then
		echo "注意: 这台的原厂 MIBIB($m)和生成 maxpart 用的($STOCK_MIBIB_MD5)不同。"
		echo "先别继续,把 $BK/$(awk '$1 == "0:MIBIB" { print $2 }' "$BK/manifest.txt") 拿回电脑核对。"
		exit 1
	fi
	grep -q 'CountryCode=' "$BK/$(awk '$1 == "bdata" { print $2 }' "$BK/manifest.txt")" ||
		die "bdata 里没找到 CountryCode,内容不像 bdata"
	echo
	echo "备份完成,这一步没有改 NVRAM,也没有写任何 mtd。"
	echo "必须先把备份拷回电脑并核对,这是刷机的前提:"
	echo "    scp -O -r root@<路由器IP>:$BK ."
	echo "    (cd be7000-backup && md5sum -c CHECKSUMS.md5)"
	echo "    (cd be7000-backup && awk '{print \$2, \$4}' manifest.txt | sort > manifest.digests && awk '{print \$2, \$1}' CHECKSUMS.md5 | sort > checksums.digests && cmp manifest.digests checksums.digests)"
	echo "然后在电脑上算备份清单的 md5:"
	echo "    md5sum be7000-backup/manifest.txt"
	echo "把电脑上打印的那个值填进第二条命令。路由器不打印这个值:它证明的是电脑上有核对过的备份。"
	echo "    sh /tmp/flash_be7000_uboot.sh flash $BK <电脑上打印的 md5>"
	exit 0
}

ORIG_BOOT_WAIT=
ORIG_UART_EN=
ORIG_IPADDR=
ORIG_SERVERIP=

save_orig() {
	case "$1" in
	boot_wait) ORIG_BOOT_WAIT=$2 ;;
	uart_en) ORIG_UART_EN=$2 ;;
	ipaddr) ORIG_IPADDR=$2 ;;
	serverip) ORIG_SERVERIP=$2 ;;
	esac
}

orig_value() {
	case "$1" in
	boot_wait) printf '%s\n' "$ORIG_BOOT_WAIT" ;;
	uart_en) printf '%s\n' "$ORIG_UART_EN" ;;
	ipaddr) printf '%s\n' "$ORIG_IPADDR" ;;
	serverip) printf '%s\n' "$ORIG_SERVERIP" ;;
	esac
}

# 改 NVRAM 失败时的恢复提示
env_fail() {
	echo "错误: $1"
	echo "U-Boot 还没有写入,/dev/mtd$UBOOT_MTD 没有被改动。"
	echo "原来的值: boot_wait=$ORIG_BOOT_WAIT uart_en=$ORIG_UART_EN ipaddr=$ORIG_IPADDR serverip=$ORIG_SERVERIP"
	if restore_env; then
		echo "已经把这四项写回原来的值,并读回核对通过,可以重新刷。"
	else
		echo "nvram 回滚失败或读回和原来的值不一致。不要重启,先把原厂环境分区写回去:"
		echo "    mtd write $(qpath "$(recov_path "$ENV_FILE")") /dev/mtd$ENV_MTD"
	fi
	exit 1
}

restore_env() {
	local k old got p
	[ "$ENV_WRITABLE" = 1 ] || return 1
	for k in $ENV_KEYS; do
		old=$(orig_value "$k")
		if [ -n "$old" ]; then
			nvram set "$k=$old" || return 1
		else
			nvram unset "$k" || return 1
		fi
	done
	nvram commit || return 1
	# 只认读回的值:commit 返回 0 也可能没写进去,或者写进去的是别的值。
	# 读失败(返回非 0)和读到的空值不是一回事,空值只有在原来就是空的时候才算对上。
	for p in $ENV_KEYS; do
		old=$(orig_value "$p")
		got=$(nvram get "$p" 2>/dev/null) || return 1
		if [ -n "$old" ]; then
			[ "$got" = "$old" ] || return 1
		else
			[ -z "$got" ] || return 1
		fi
	done
	return 0
}

# 备份文件在持久目录里的位置:/tmp 是内存盘,重启就没了
recov_path() {
	printf '%s/%s\n' "$RECOV" "$(basename "$1")"
}

# 把一个设备分区整个读出来;读失败和读不满都返回非 0
read_part() { # 分区名 临时文件
	local info n want got
	info=$(part "$1") || return 1
	n=${info%% *}
	want=$((0x$(part_size "$info")))
	dd if="/dev/mtd$n" of="$2" bs=131072 2>/dev/null || return 2
	got=$(wc -c < "$2" | tr -d ' ')
	[ "$got" = "$want" ] || return 3
}

# 写 U-Boot 失败时的恢复提示
write_fail() {
	echo "错误: $1。不要重启。"
	echo "写回原厂 U-Boot: mtd write $(qpath "$(recov_path "$UBOOT_FILE")") /dev/mtd$UBOOT_MTD"
	echo "写回原厂环境: mtd write $(qpath "$(recov_path "$ENV_FILE")") /dev/mtd$ENV_MTD"
	echo "这两个文件在 $RECOV,/tmp 里的备份重启就没了。电脑上也要有一份校验过的副本。"
	echo "nvram 里已经有新值(boot_wait=on uart_en=1 ipaddr=192.168.1.1 serverip=192.168.1.10)。"
	echo "只写回 APPSBL 会留下新的环境,进原厂系统前先把 APPSBLENV 也写回去。"
	exit 1
}

do_flash() {
	local dir token name file size md5 got found p k v rf
	dir=${1:-}
	token=${2:-}
	[ -n "$dir" ] && [ -n "$token" ] && [ "$#" = 2 ] || usage
	[ -f "$UBOOT" ] || die "找不到 $UBOOT"
	[ "$(md5sum "$UBOOT" | cut -d' ' -f1)" = "$UBOOT_MD5" ] || die "U-Boot 文件校验和不对,请重新上传"
	check_table
	[ -d "$dir" ] || die "找不到备份目录 $dir"
	[ -f "$dir/manifest.txt" ] || die "找不到 $dir/manifest.txt"
	[ "$(md5sum < "$dir/manifest.txt" | cut -d' ' -f1)" = "$token" ] ||
		die "备份清单 md5 不对。确认电脑上有完整备份,并在电脑上对核对过的备份算 manifest.txt 的 md5 重试。"
	while read -r name file size md5; do
		[ -f "$dir/$file" ] || die "备份里少了 $file"
		got=$(wc -c < "$dir/$file" | tr -d ' ')
		[ "$got" = "$((0x$size))" ] || die "$file 的长度是 $got,清单里是 $((0x$size))"
		[ "$(md5sum < "$dir/$file" | cut -d' ' -f1)" = "$md5" ] || die "$file 的 md5 和清单不一致"
	done < "$dir/manifest.txt"
	for p in $PARTS; do
		name=${p%%=*}
		found=$(awk -v n="$name" '$1 == n { c++ } END { print c + 0 }' "$dir/manifest.txt")
		[ "$found" = 1 ] || die "备份清单里 $name 出现 $found 次,应为 1 次"
	done

	ENV_FILE=$dir/$(awk '$1 == "0:APPSBLENV" { print $2 }' "$dir/manifest.txt")
	UBOOT_FILE=$dir/$(awk '$1 == "0:APPSBL" { print $2 }' "$dir/manifest.txt")
	MIBIB_FILE=$dir/$(awk '$1 == "0:MIBIB" { print $2 }' "$dir/manifest.txt")
	bdataf=$dir/$(awk '$1 == "bdata" { print $2 }' "$dir/manifest.txt")
	ENV_MTD=$(part 0:APPSBLENV | cut -d' ' -f1)
	UBOOT_MTD=$(part 0:APPSBL | cut -d' ' -f1)
	# 改 NVRAM 之前先确认要写的设备节点真的在
	[ -e "/dev/mtd$UBOOT_MTD" ] || die "找不到 /dev/mtd$UBOOT_MTD,没有改 NVRAM"
	[ "$(md5sum < "$MIBIB_FILE" | cut -d' ' -f1)" = "$STOCK_MIBIB_MD5" ] ||
		die "备份里的 MIBIB 不是生成 maxpart 用的那个,不要在它上面继续"
	grep -q 'CountryCode=' "$bdataf" || die "备份里的 bdata 没有 CountryCode"
	[ "$(md5sum < "$bdataf" | cut -d' ' -f1)" ] || die "读不出备份里的 bdata"

	# 改 NVRAM 之前:这台设备现在的分区还和校验过的备份一样吗。
	# 清单只证明备份内部自洽,不能证明设备后来没被改过。
	# bdata 和 overlay 在原厂系统运行时是可写的,拿它们和旧备份比会无故拒绝;
	# bdata 另外有下面的尾部检查,它的 md5 也从现在的读数算。
	for p in $PARTS; do
		name=${p%%=*}
		case "$name" in bdata|overlay) continue ;; esac
		file=$dir/$(awk -v n="$name" '$1 == n { print $2 }' "$dir/manifest.txt")
		read_part "$name" "$FRESH" ||
			die "重新读 $name 失败或没读满,没有改 NVRAM,也没有写任何 mtd"
		[ "$(md5sum < "$FRESH" | cut -d' ' -f1)" = "$(md5sum < "$file" | cut -d' ' -f1)" ] ||
			die "设备上的 $name 和校验过的备份不一样,备份已经不对应这台设备。没有改 NVRAM,也没有写任何 mtd,保留原备份"
	done

	# 转换只搬 bdata 的前 0x20000 字节。后面的字节会被丢掉,所以必须是干净的 0xff。
	read_part bdata "$FRESH" ||
		die "读不出 bdata 或没读满 0x80000 字节,没有改 NVRAM,也没有写任何 mtd"
	dd if="$FRESH" bs="$BDATA_KEEP" skip=1 2>/dev/null > "$FRESH.tail" ||
		die "读不出 bdata 的尾部,没有改 NVRAM,也没有写任何 mtd"
	[ "$(wc -c < "$FRESH.tail" | tr -d ' ')" = "$BDATA_TAIL" ] ||
		die "bdata 的尾部长度不对,没有改 NVRAM,也没有写任何 mtd"
	if [ "$(LC_ALL=C tr -d '\377' < "$FRESH.tail" | wc -c | tr -d ' ')" != 0 ]; then
		die "bdata 在 0x20000 之后还有非 0xff 的字节,转换会丢掉它们。没有改 NVRAM,也没有写任何 mtd,先在电脑上查这个备份"
	fi
	# 转换搬的是现在设备上的字节,所以核对用的 md5 也必须从这份读数算,
	# 不能用旧备份的: bdata 允许在备份后变。
	BDATA_MD5=$(md5sum < "$FRESH" | cut -d' ' -f1)
	rm -f "$FRESH" "$FRESH.tail"

	# 写完 U-Boot 以后 /tmp 里的备份就没0了,先把原厂 APPSBL 和 APPSBLENV 留到持久目录。
	# 下面所有恢复命令都指向这两个副本,所以要先把它们写好、校验完。
	mkdir -p "$RECOV" || die "建不了 $RECOV,没有改 NVRAM,也没有写任何 mtd"
	for p in "$UBOOT_FILE" "$ENV_FILE"; do
		rf=$(recov_path "$p")
		cp "$p" "$rf" || die "拷不了 $rf,没有改 NVRAM,也没有写任何 mtd"
		[ "$(md5sum < "$rf" | cut -d' ' -f1)" = "$(md5sum < "$p" | cut -d' ' -f1)" ] ||
			die "$rf 的 md5 和备份里的不一致,没有改 NVRAM,也没有写任何 mtd"
	done

	ENV_WRITABLE=1
	for k in $ENV_KEYS; do
		# 读不到原来的值就停在这里,不要改 NVRAM:
		# 改完以后回滚要靠这四个值,读失败和"原来是空的"不是一回事。
		v=$(nvram get "$k" 2>/dev/null) || ENV_WRITABLE=0
		save_orig "$k" "$v"
	done
	[ "$ENV_WRITABLE" = 1 ] || die "读不到 nvram 里原来的 boot_wait uart_en ipaddr serverip,没有改 NVRAM,也没有写任何 mtd"

	for p in $NEW_ENV; do
		k=${p%%=*}
		v=${p#*=}
		nvram set "$k=$v" || env_fail "nvram set $k 失败"
		got=$(nvram get "$k" 2>/dev/null)
		[ "$got" = "$v" ] || env_fail "nvram set $k 之后读回 '$got',应为 '$v'"
	done
	nvram commit || env_fail "nvram commit 失败"
	for p in $NEW_ENV; do
		k=${p%%=*}
		v=${p#*=}
		got=$(nvram get "$k" 2>/dev/null)
		[ "$got" = "$v" ] || env_fail "commit 之后 $k 读回 '$got',应为 '$v'"
	done

	echo "写入 U-Boot 到 /dev/mtd$UBOOT_MTD ..."
	mtd write "$UBOOT" "/dev/mtd$UBOOT_MTD" || write_fail "写入失败"
	len=$(wc -c < "$UBOOT" | tr -d ' ')
	[ "$(head -c "$len" "/dev/mtd$UBOOT_MTD" | md5sum | cut -d' ' -f1)" = "$UBOOT_MD5" ] ||
		write_fail "U-Boot 读回不一致"
	echo "U-Boot 写入并校验通过"

	echo
	echo "完成。备份目录 $dir 先留在路由器上,不要再跑一次 backup。"
	echo "原厂 U-Boot 和原厂环境的副本在 $RECOV,/tmp 重启就没了。"
	echo "bdata 的 md5 是 $BDATA_MD5,最后进新系统核对要用,请记下。"
	echo "转换会改写原厂 overlay 分区。先确认 overlay 备份已经在电脑上。"
	echo "然后断电,按住 RESET 通电 3 秒以上,打开 http://192.168.1.1"
	exit 0
}

case "${1:-}" in
backup)
	shift
	do_backup "$@"
	;;
flash)
	shift
	do_flash "$@"
	;;
*)
	usage
	;;
esac
