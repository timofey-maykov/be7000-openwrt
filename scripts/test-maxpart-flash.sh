#!/bin/sh
# Host test for bootloader/maxpart/flash_be7000_uboot.sh.
#
# The script refuses a non-factory table, validates every partition size against the
# factory MIBIB, dumps all seven partitions with a manifest, refuses a missing or short
# dump, keeps an existing backup, and writes nothing to NVRAM or MTD during backup.
# Flash needs a verified manifest, sets the four NVRAM keys with a readback after every
# assignment and after commit, and stops before the APPSBL write on any failure.
set -eu
repo=$(CDPATH='' cd -- "$(dirname "$0")/.." && pwd)
src="$repo/bootloader/maxpart/flash_be7000_uboot.sh"
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
cd "$work"

# Partition table and sizes from the factory MIBIB, with 128 KiB erase blocks.
cat >mtd.table <<'MTD'
dev:    size   erasesize  name
mtd16: 00100000 00020000 "0:MIBIB"
mtd17: 00080000 00020000 "0:APPSBLENV"
mtd18: 00100000 00020000 "0:APPSBL"
mtd19: 00100000 00020000 "0:APPSBL_1"
mtd20: 00100000 00020000 "0:ART"
mtd25: 00080000 00020000 "bdata"
mtd26: 02800000 00020000 "rootfs"
mtd27: 02800000 00020000 "rootfs_1"
mtd28: 01c00000 00020000 "overlay"
MTD

# Build the copy under test: redirect absolute paths, and repin the expected hashes to
# the fixtures instead of the real 530724-byte U-Boot and factory MIBIB.
make_script() {
	sed -e 's|/proc/|./proc/|g' -e 's|/dev/mtd|./dev/mtd|g' -e 's|/tmp/|./tmp/|g' \
		-e 's|/root/|./root/|g' "$src" >flash
	uboot_md5=$(md5 tmp/openwrt-ipq9574_xiaomi_be7000-u-boot.mbn)
	mibib_md5=$(md5 dev/mtd16)
	sed -e "s|^UBOOT_MD5=.*|UBOOT_MD5=$uboot_md5|" \
		-e "s|^STOCK_MIBIB_MD5=.*|STOCK_MIBIB_MD5=$mibib_md5|" flash >flash.new
	mv flash.new flash
}

fail() {
	echo "FAIL $1" >&2
	[ ! -f out ] || cat out >&2
	[ ! -f nvram.log ] || sed 's/^/nvram: /' nvram.log >&2
	[ ! -f mtd.log ] || sed 's/^/mtd: /' mtd.log >&2
	exit 1
}

md5() { md5sum "$1" | cut -d' ' -f1; }

# A dump of exactly the partition size, with a text marker at the start.
mk_dump() { # path size-in-128k-blocks marker
	dd if=/dev/zero of="$1" bs=131072 count="$2" 2>/dev/null
	printf '%s\n' "$3" | dd of="$1" conv=notrunc 2>/dev/null
}

# bdata with an all-0xff tail: conversion copies only the first 0x20000 bytes.
# LC_ALL=C is required: in a UTF-8 locale GNU awk writes 0xff as two bytes,
# which makes the fixture twice the partition size.
mk_bdata() { # marker
	LC_ALL=C awk 'BEGIN { for (i = 0; i < 524288; i++) printf "%c", 255 }' >dev/mtd25
	printf '%s\n' "$1" | dd of=dev/mtd25 conv=notrunc 2>/dev/null
}

# Fresh fixtures: U-Boot, seven device dumps, NVRAM state.
reset_case() {
	rm -rf proc dev tmp root committed nvram.log mtd.log out nvram.state
	mkdir -p proc dev tmp
	cp mtd.table proc/mtd
	printf 'u-boot image fixture 000001\n' >tmp/openwrt-ipq9574_xiaomi_be7000-u-boot.mbn
	mk_dump dev/mtd16 8 'mibib fixture'
	mk_dump dev/mtd17 4 'env fixture boot_wait=off uart_en=0'
	mk_dump dev/mtd18 8 'uboot slot0'
	mk_dump dev/mtd19 8 'uboot slot1'
	mk_dump dev/mtd20 8 'art fixture'
	mk_bdata 'SN=1 CountryCode=CN'
	mk_dump dev/mtd26 320 'rootfs slot0'
	mk_dump dev/mtd27 320 'rootfs slot1'
	mk_dump dev/mtd28 224 'overlay factory settings'
	printf 'boot_wait=off\nuart_en=0\nipaddr=192.168.31.1\nserverip=0.0.0.0\n' >nvram.state
	cp nvram.state nvram.orig
	: >mtd.log
	: >nvram.log
	make_script
}

cat >nvram <<'STUB'
#!/bin/sh
echo "$*" >>nvram.log
case "$1" in
get)
	[ ! -f fail_get_$2 ] || exit 1
	# A read that fails only after commit: the rollback read of a key whose
	# original value was empty. Empty output must not pass as a verified value.
	if [ -f fail_restore_get_$2 ] && [ -f committed ]; then exit 1; fi
	[ ! -f lie_get_$2 ] || { echo "wrong-$2"; exit 0; }
	if [ -f committed ] && [ -f postcommit_lie_$2 ]; then
		echo "stale-$2"
		exit 0
	fi
	if [ -f lie_restore ] && [ -f lie_committed ]; then
		echo "stale-$2"
		exit 0
	fi
	awk -F= -v k="$2" '$1 == k { sub(/^[^=]*=/, ""); print; found = 1 } END { if (!found) exit 1 }' nvram.state
	;;
set)
	kv=$2
	k=${kv%%=*}
	v=${kv#*=}
	[ ! -f fail_set_$k ] || exit 1
	[ ! -f lie_set_$k ] || exit 0
	grep -v "^$k=" nvram.state >nvram.tmp || true
	printf '%s=%s\n' "$k" "$v" >>nvram.tmp
	mv nvram.tmp nvram.state
	;;
unset)
	[ ! -f fail_unset_$2 ] || exit 1
	grep -v "^$2=" nvram.state >nvram.tmp || true
	mv nvram.tmp nvram.state
	;;
commit)
	[ ! -f fail_commit ] || exit 1
	: >committed
	[ ! -f lie_restore ] || : >lie_committed
	;;
*)
	exit 1
	;;
esac
STUB
cat >mtd <<'STUB'
#!/bin/sh
echo "$*" >>mtd.log
[ ! -f fail_mtd_write ] || exit 1
if [ "$1" = write ]; then
	cp "$2" "$3" || exit 1
fi
exit 0
STUB
chmod +x nvram mtd
# A dd stub so a read failure can be injected on a chosen device: chmod 000
# does not stop a read when the suite runs as root.
# shellcheck disable=SC2238 # writing the file named dd, not redirecting to a command
cat >dd <<'STUB'
#!/bin/sh
for a in "$@"; do
	case "$a" in
	if=*)
		src=${a#if=}
		[ ! -f "fail_read_$(basename "$src")" ] || exit 1
		;;
	esac
done
[ ! -f fail_dd ] || exit 1
exec /bin/dd "$@"
STUB
chmod +x dd
PATH="$PWD:$PATH"
export PATH

run() { # expected-rc label args...
	want=$1
	label=$2
	shift 2
	rc=0
	sh flash "$@" >out 2>&1 || rc=$?
	if [ "$want" = 0 ]; then
		[ "$rc" = 0 ] || fail "$label rc=$rc"
	else
		[ "$rc" -ne 0 ] || fail "$label expected a nonzero exit"
	fi
}

no_writes() { # label
	[ ! -s mtd.log ] || fail "$1 wrote MTD: $(cat mtd.log)"
	if grep -q '^commit' nvram.log; then fail "$1 committed nvram" </dev/null; fi
}

no_nvram_set() { # label: the first nvram set must not have been reached
	no_writes "$1"
	if grep -q '^set' nvram.log; then fail "$1 still changed nvram" </dev/null; fi
}

recovery_copies_ok() { # label: the persistent recovery copies match the dumps
	for pair in mtd18_0APPSBL.bin mtd17_0APPSBLENV.bin; do
		[ -f "root/be7000-recovery/$pair" ] || fail "$1 has no recovery copy of $pair"
		[ "$(md5 "root/be7000-recovery/$pair")" = "$(md5 "tmp/be7000-backup/$pair")" ] ||
			fail "$1 recovery copy of $pair does not match the dump"
	done
}

# --- backup -------------------------------------------------------------

reset_case
run 0 backup backup
[ "$(awk 'END { print NR }' tmp/be7000-backup/manifest.txt)" = 7 ] || fail 'manifest is not seven partitions'
for name in 0:MIBIB 0:APPSBLENV 0:APPSBL 0:APPSBL_1 0:ART bdata overlay; do
	awk -v n="$name" '$1 == n { found = 1 } END { exit !found }' tmp/be7000-backup/manifest.txt ||
		fail "manifest lacks $name"
done
no_writes backup
[ "$(wc -c < tmp/be7000-backup/mtd17_0APPSBLENV.bin | tr -d ' ')" = 524288 ] || fail 'env dump has the wrong length'
[ "$(wc -c < tmp/be7000-backup/mtd28_overlay.bin | tr -d ' ')" = 29360128 ] || fail 'overlay dump has the wrong length'
(cd tmp/be7000-backup && md5sum -c CHECKSUMS.md5 >/dev/null) || fail 'CHECKSUMS.md5 does not verify'

reset_case
mkdir -p tmp/be7000-backup
run 1 'backup with an existing directory' backup
grep -q '已存在' out || fail 'backup-exists prints no refusal reason'
no_writes backup-exists

reset_case
sed -e '/0:APPSBL_1/d' proc/mtd >proc/mtd.new
mv proc/mtd.new proc/mtd
run 1 'backup without APPSBL_1' backup
grep -q '找不到分区 0:APPSBL_1' out || fail 'backup-no-appsbl-1 prints no refusal reason'
no_writes backup-no-appsbl-1

reset_case
: >dev/mtd17
run 1 'backup with an empty environment dump' backup
grep -q '只读到 0 字节' out || fail 'backup-empty-env prints no short-dump reason'
no_writes backup-empty-env

reset_case
dd if=/dev/zero of=dev/mtd28 bs=512 count=1 2>/dev/null
run 1 'backup with a short overlay dump' backup
grep -q '只读到 512 字节' out || fail 'backup-short-overlay prints no short-dump reason'
no_writes backup-short-overlay

reset_case
sed -e 's/01c00000 00020000 "overlay"/00e00000 00020000 "overlay"/' proc/mtd >proc/mtd.new
mv proc/mtd.new proc/mtd
run 1 'backup with a wrong overlay size in the table' backup
grep -q 'overlay 的大小是 00e00000' out || fail 'backup-wrong-overlay-size prints no size reason'
no_writes backup-wrong-overlay-size

reset_case
sed -e '/"rootfs_1"/d' proc/mtd >proc/mtd.new
mv proc/mtd.new proc/mtd
run 1 'backup on a single-slot table' backup
grep -q '没有 rootfs_1' out || fail 'backup-single-slot prints no refusal reason'
no_writes backup-single-slot

reset_case
sed -e 's/^mtd25: 00080000/mtd25: 00040000/' proc/mtd >proc/mtd.new
mv proc/mtd.new proc/mtd
run 1 'backup with a wrong bdata size in the table' backup
grep -q 'bdata 的大小是 00040000' out || fail 'backup-wrong-bdata-size prints no size reason'
no_writes backup-wrong-bdata-size

# The stock preflight must validate erase geometry, not only partition sizes.
for edit in 's/^mtd18: 00100000 00020000/mtd18: 00100000 00040000/' \
	's/^mtd17: 00080000 00020000/mtd17: 00080000 00040000/' \
	's/^mtd26: 02800000 00020000/mtd26: 02800000 00040000/' \
	's/^mtd27: 02800000 00020000/mtd27: 02800000 00040000/'; do
	reset_case
	sed -e "$edit" proc/mtd >proc/mtd.new
	mv proc/mtd.new proc/mtd
	run 1 "backup with a wrong erase size ($edit)" backup
	grep -q '擦除块是 00040000' out || fail "wrong erase size ($edit) prints no erase reason"
	no_writes backup-wrong-erase
	done

# --- flash --------------------------------------------------------------

make_ok() { # build a verified backup and export its manifest hash
	reset_case
	run 0 'prep backup' backup
	token=$(md5 tmp/be7000-backup/manifest.txt)
}

make_ok
run 0 flash flash tmp/be7000-backup "$token"
grep -q '^write .*openwrt-ipq9574_xiaomi_be7000-u-boot.mbn ./dev/mtd18$' mtd.log || fail 'APPSBL was not written'
[ "$(grep -c '^write' mtd.log)" = 1 ] || fail 'flash wrote more than one partition'
grep -q '^boot_wait=on$' nvram.state || fail 'boot_wait not set'
grep -q '^uart_en=1$' nvram.state || fail 'uart_en not set'
grep -q '^ipaddr=192.168.1.1$' nvram.state || fail 'ipaddr not set'
grep -q '^serverip=192.168.1.10$' nvram.state || fail 'serverip not set'
[ "$(md5 dev/mtd18)" = "$(md5 tmp/openwrt-ipq9574_xiaomi_be7000-u-boot.mbn)" ] || fail 'device does not hold the image'
# Every key is read back after the commit, not only right after its own set.
for key in boot_wait uart_en ipaddr serverip; do
	awk -v k="$key" '/^commit$/ { seen = 1 } seen && $1 == "get" && $2 == k { ok = 1 } END { exit !ok }' nvram.log ||
		fail "flash does not read $key back after commit"
done

make_ok
# The token is the md5 of the manifest. The router must not print it at all:
# the hash has to come from the verified copy on the computer.
token=$(md5 tmp/be7000-backup/manifest.txt)
if grep -Fq "$token" out; then
	fail 'backup output contains the manifest hash the router must not print' </dev/null
fi
grep -q 'md5sum be7000-backup/manifest.txt' out ||
	fail 'backup does not tell the operator to hash the manifest on the computer'
# The hint must also compare the digests, not just verify CHECKSUMS.md5 against
# itself: a stale dump with its own checksum line passes that alone.
grep -q 'manifest.digests' out && grep -q 'checksums.digests' out ||
	fail 'backup hint does not compare manifest digests with CHECKSUMS.md5'
run 1 'flash with a wrong manifest hash' flash tmp/be7000-backup 0000000000000000000000000000000
no_writes flash-wrong-token
# The router no longer prints the manifest hash, so no message may tell the
# operator to reuse a value the router printed.
grep -q '备份清单 md5 不对' out || fail 'the wrong-token case prints no reason'
if grep -q 'backup 打印' out; then fail 'the wrong-token error points at a hash the router does not print' </dev/null; fi

make_ok
rm -f tmp/be7000-backup/mtd19_0APPSBL_1.bin
run 1 'flash with a missing secondary copy' flash tmp/be7000-backup "$token"
no_writes flash-missing-appsbl-1

make_ok
dd if=/dev/zero of=tmp/be7000-backup/mtd28_overlay.bin bs=512 count=1 2>/dev/null
run 1 'flash with a short overlay dump' flash tmp/be7000-backup "$token"
no_writes flash-short-overlay

make_ok
: >tmp/be7000-backup/mtd17_0APPSBLENV.bin
run 1 'flash with an empty environment dump' flash tmp/be7000-backup "$token"
no_writes flash-empty-env

for key in boot_wait uart_en ipaddr serverip; do
	make_ok
	touch "fail_set_$key"
	run 1 "flash with a rejected nvram set $key" flash tmp/be7000-backup "$token"
	rm -f "fail_set_$key"
	[ ! -s mtd.log ] || fail "rejected nvram set $key still wrote MTD"
	grep -q "nvram set $key" out || fail "rejected nvram set $key prints no reason"
	# All four distinct original values must be back, not just the one that failed.
	[ "$(sort nvram.state)" = "$(sort nvram.orig)" ] ||
		fail "rejected nvram set $key did not restore all four original values"
done

for key in boot_wait uart_en ipaddr serverip; do
	make_ok
	touch "lie_set_$key"
	run 1 "flash with a readback mismatch after set $key" flash tmp/be7000-backup "$token"
	rm -f "lie_set_$key"
	[ ! -s mtd.log ] || fail "readback mismatch after set $key still wrote MTD"
done

make_ok
touch fail_commit
run 1 'flash with a failed commit' flash tmp/be7000-backup "$token"
rm -f fail_commit
[ ! -s mtd.log ] || fail 'failed commit still wrote MTD'
grep -q 'mtd write .*mtd17' out || fail 'failed rollback prints no environment restore step'

for key in boot_wait uart_en ipaddr serverip; do
	make_ok
	touch "postcommit_lie_$key"
	run 1 "flash with a readback mismatch after commit for $key" flash tmp/be7000-backup "$token"
	rm -f "postcommit_lie_$key"
	[ ! -s mtd.log ] || fail "commit readback mismatch for $key still wrote MTD"
done

make_ok
touch fail_mtd_write
run 1 'flash with a failed MTD write' flash tmp/be7000-backup "$token"
rm -f fail_mtd_write
grep -q 'mtd write .*mtd18' out || fail 'write failure prints no recovery step'
grep -q 'mtd write .*mtd17' out || fail 'write failure does not mention the environment dump'

# The printed recovery commands must point at a copy that survives the reboot a
# corrupted bootloader would cause: the backup under /tmp is on tmpfs.
make_ok
run 0 flash flash tmp/be7000-backup "$token"
recovery_copies_ok 'a successful flash'
grep -q 'be7000-recovery' out || fail 'the success path does not name the persistent recovery directory'

# The success message must name the directory flash actually used: the operator
# may pass a backup moved off the default location, and $BK need not exist then.
make_ok
cp -R tmp/be7000-backup tmp/moved-backup
run 0 'flash from a moved backup directory' flash tmp/moved-backup "$(md5 tmp/moved-backup/manifest.txt)"
grep -q '备份目录 tmp/moved-backup' out || fail 'the success message does not name the backup dir used'
if grep -q 'be7000-backup' out; then
	fail 'the success message still points at the default backup dir' </dev/null
fi

# The copy must exist before the very first nvram set, not only after success.
make_ok
touch fail_set_boot_wait
run 1 'flash with a rejected first nvram set' flash tmp/be7000-backup "$token"
rm -f fail_set_boot_wait
recovery_copies_ok 'a flash that stops at the first nvram set'

make_ok
touch fail_mtd_write
run 1 'flash with a failed MTD write' flash tmp/be7000-backup "$token"
rm -f fail_mtd_write
grep -q "mtd write './root/be7000-recovery/mtd18_0APPSBL.bin' ./dev/mtd18" out ||
	fail 'write failure does not point at the persistent U-Boot copy'
grep -q "mtd write './root/be7000-recovery/mtd17_0APPSBLENV.bin' ./dev/mtd17" out ||
	fail 'write failure does not point at the persistent environment copy'
if grep -q 'mtd write .*tmp/be7000-backup' out; then
	fail 'write failure points at the tmpfs backup that a reboot would drop' </dev/null
fi

# The recovery path is printed with qpath, so a space in it must stay quoted.
make_ok
sed -e 's|^RECOV=.*|RECOV="./root/be7000 recovery"|' flash >flash.new
mv flash.new flash
touch fail_mtd_write
run 1 'flash with a space in the recovery directory' flash tmp/be7000-backup "$token"
rm -f fail_mtd_write
grep -q "mtd write './root/be7000 recovery/mtd18_0APPSBL.bin' ./dev/mtd18" out ||
	fail 'write failure does not quote a recovery path with a space'
if grep -q 'mtd write ./root/be7000 recovery/' out; then
	fail 'write failure prints an unquoted recovery path with a space' </dev/null
fi

# Backup directory with a space in its own name: do_flash quotes its accesses.
make_ok
cp -R tmp/be7000-backup 'tmp/my backup'
cp nvram.state nvram.orig
touch fail_mtd_write
run 1 'flash from a backup directory with a space' flash 'tmp/my backup' "$(md5 'tmp/my backup/manifest.txt')"
rm -f fail_mtd_write
recovery_copies_ok 'a flash from a backup directory with a space'

# --- preflight gates added after the owner's 19:09Z review -------------------

# bdata tail: conversion copies only the first 0x20000 bytes, so a dump with data
# after that offset must stop before the first nvram set.
for offset in 131072 524287; do
	reset_case
	printf 'X' | dd of=dev/mtd25 bs=1 seek="$offset" conv=notrunc 2>/dev/null
	run 0 "prep backup with a tail byte at $offset" backup
	run 1 "flash with a non-0xff bdata tail byte at $offset" flash tmp/be7000-backup "$(md5 tmp/be7000-backup/manifest.txt)"
	no_nvram_set "bdata tail byte at $offset"
	grep -q 'bdata 在 0x20000 之后' out || fail "bdata tail byte at $offset prints no tail reason"
	done

# Control: the all-0xff tail passes.
make_ok
run 0 'flash with an all-0xff bdata tail' flash tmp/be7000-backup "$token"

# bdata's first 0x20000 bytes may change after the backup; conversion copies the
# live bytes, so the printed reference must be the live checksum too.
make_ok
old_bdata=$(md5 dev/mtd25)
printf 'Y' | dd of=dev/mtd25 bs=1 seek=4096 conv=notrunc 2>/dev/null
live_bdata=$(md5 dev/mtd25)
[ "$old_bdata" != "$live_bdata" ] || fail 'the bdata edit did not change the dump'
run 0 'flash after bdata changed past the backup' flash tmp/be7000-backup "$token"
grep -q "bdata 的 md5 是 $live_bdata" out ||
	fail 'the printed bdata checksum is not the live dump that conversion copies'
if grep -q "bdata 的 md5 是 $old_bdata" out; then
	fail 'the printed bdata checksum is the old backup' </dev/null
fi

# A short bdata read and a read error must also stop before any change.
make_ok
dd if=/dev/zero of=dev/mtd25 bs=131072 count=3 2>/dev/null
run 1 'flash with a short bdata read' flash tmp/be7000-backup "$token"
no_nvram_set 'short bdata read'
grep -q '读不出 bdata 或没读满' out || fail 'a short bdata read prints no size reason'

make_ok
touch fail_read_mtd25
run 1 'flash with an unreadable bdata device' flash tmp/be7000-backup "$token"
rm -f fail_read_mtd25
no_nvram_set 'unreadable bdata device'
grep -q '读不出 bdata' out || fail 'an unreadable bdata device prints no read reason'

# The table must not change between backup and flash: the erase geometry is
# checked in both phases.
for edit in 's/^mtd18: 00100000 00020000/mtd18: 00100000 00040000/' \
	's/^mtd25: 00080000 00020000/mtd25: 00080000 00040000/' \
	's/^mtd16: 00100000 00020000/mtd16: 00100000 00040000/'; do
	make_ok
	sed -e "$edit" proc/mtd >proc/mtd.new
	mv proc/mtd.new proc/mtd
	run 1 "flash with a table whose erase size changed ($edit)" flash tmp/be7000-backup "$token"
	no_nvram_set "erase size changed ($edit)"
	grep -q '擦除块是 00040000' out || fail "erase size changed ($edit) prints no erase reason"
	done

# The backup must still match the device: the manifest only proves the files are
# consistent with each other.
make_ok
printf 'Z' | dd of=dev/mtd17 bs=1 seek=16 conv=notrunc 2>/dev/null
run 1 'flash after the device environment changed' flash tmp/be7000-backup "$token"
no_nvram_set 'changed device environment'
grep -q '设备上的 0:APPSBLENV 和校验过的备份不一样' out ||
	fail 'a changed device environment prints no mismatch reason'
[ -f tmp/be7000-backup/mtd17_0APPSBLENV.bin ] || fail 'the original backup was not preserved'

make_ok
printf 'Z' | dd of=dev/mtd18 bs=1 seek=16 conv=notrunc 2>/dev/null
run 1 'flash after the device bootloader changed' flash tmp/be7000-backup "$token"
no_nvram_set 'changed device bootloader'
grep -q '设备上的 0:APPSBL 和校验过的备份不一样' out ||
	fail 'a changed device bootloader prints no mismatch reason'

make_ok
touch fail_read_mtd18
run 1 'flash with an unreadable bootloader device' flash tmp/be7000-backup "$token"
rm -f fail_read_mtd18
no_nvram_set 'unreadable bootloader device'
grep -q '重新读 0:APPSBL 失败' out || fail 'an unreadable bootloader device prints no read reason'

# The rollback itself must be verified by readback: a commit that returns 0
# without storing the old value must not be reported as a successful restore.
make_ok
touch postcommit_lie_boot_wait lie_restore
run 1 'flash with a rollback whose readback is wrong' flash tmp/be7000-backup "$token"
rm -f postcommit_lie_boot_wait lie_restore
[ ! -s mtd.log ] || fail 'a bad rollback still wrote MTD'
grep -q '回滚失败或读回' out || fail 'a bad rollback prints no restore-failed step'

# An empty original value must not be confirmed by a read that failed.
# A set that silently does not store stops the flash before the write, so the
# rollback runs; the rollback then reads uart_en back and that read fails. The
# original uart_en is empty, so the failed read returns empty output too: it
# must still not count as a verified rollback.
make_ok
awk '{ sub(/^uart_en=.*/, "uart_en="); print }' nvram.state >nvram.new
mv nvram.new nvram.state
cp nvram.state nvram.orig
touch lie_set_serverip fail_restore_get_uart_en
run 1 'flash with a failed read of an empty original value' flash tmp/be7000-backup "$token"
rm -f lie_set_serverip fail_restore_get_uart_en
[ ! -s mtd.log ] || fail 'a failed read during rollback still wrote MTD'
if grep -q '可以重新刷' out; then fail 'a failed read of an empty original value was reported as a verified rollback' </dev/null; fi
grep -q '回滚失败或读回' out || fail 'a failed read during rollback prints no restore-failed step'

# Before any NVRAM change, the APPSBL device node must exist.
make_ok
rm -f dev/mtd18
run 1 'flash with a missing APPSBL device node' flash tmp/be7000-backup "$token"
[ ! -s mtd.log ] || fail 'a missing device node still wrote MTD'
if grep -q '^set' nvram.log; then fail 'a missing device node still changed nvram' </dev/null; fi
grep -q '找不到 ./dev/mtd18' out || fail 'a missing device node prints no reason'

# A failed read of the original values must stop before the first nvram set,
# for every key separately: the rollback needs all four.
for key in boot_wait uart_en ipaddr serverip; do
	make_ok
	touch "fail_get_$key"
	run 1 "flash with a failed original read of $key" flash tmp/be7000-backup "$token"
	rm -f "fail_get_$key"
	[ ! -s mtd.log ] || fail "failed original read of $key still wrote MTD"
	if grep -q '^set' nvram.log; then fail "failed original read of $key still changed nvram" </dev/null; fi
	grep -q '没有改 NVRAM' out || fail "failed original read of $key prints no refusal reason"
done

make_ok
run 1 'flash with no arguments'
# The stray-argument refusal must come from the argument check, not from the
# existing-backup-directory error. Run it with no backup directory present and
# require the usage text.
reset_case
run 1 'backup with a stray argument' backup extra
grep -q '用法: sh' out || fail 'a stray backup argument prints no usage text'
if grep -q '已存在' out; then
	fail 'a stray backup argument hit the existing-directory check instead of the argument check' </dev/null
fi
no_writes backup-stray-argument

echo "flash_be7000_uboot.sh checks passed"
