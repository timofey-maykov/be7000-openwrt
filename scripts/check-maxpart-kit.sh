#!/bin/sh
# Verify the vendored maxpart U-Boot, partition table and flash script.
set -eu

root=$(CDPATH='' cd -- "$(dirname "$0")/.." && pwd)
kit="$root/bootloader/maxpart"

# The kit directory listing is fixed: an unlisted extra file, or a missing
# README or command list, changes what an operator copies to the router.
expected=$(printf '%s\n' \
	SHA256SUMS \
	be7000-mibib-maxpart.bin \
	convert-maxpart.txt \
	flash_be7000_uboot.sh \
	openwrt-ipq9574_xiaomi_be7000-u-boot.mbn \
	README.en.md \
	README.md \
	README.zh.md \
	restore-stock.txt | sort)
actual=$(cd "$kit" && find . -mindepth 1 -maxdepth 1 | sed 's|^\./||' | sort)
if [ "$expected" != "$actual" ]; then
	echo "kit directory listing changed:" >&2
	printf 'expected:\n%s\nactual:\n%s\n' "$expected" "$actual" >&2
	exit 1
fi

test -f "$kit/openwrt-ipq9574_xiaomi_be7000-u-boot.mbn"
test -f "$kit/be7000-mibib-maxpart.bin"
test -f "$kit/flash_be7000_uboot.sh"
test -f "$kit/SHA256SUMS"
test -f "$kit/README.en.md"
test -f "$kit/README.md"
test -f "$kit/README.zh.md"
test -f "$kit/convert-maxpart.txt"
test -f "$kit/restore-stock.txt"

if command -v sha256sum >/dev/null 2>&1; then
	(cd "$kit" && sha256sum -c SHA256SUMS)
elif command -v shasum >/dev/null 2>&1; then
	(cd "$kit" && shasum -a 256 -c SHA256SUMS)
else
	echo "need sha256sum or shasum" >&2
	exit 1
fi

file_md5() {
	if command -v md5sum >/dev/null 2>&1; then
		md5sum "$1" | awk '{print $1}'
	else
		md5 -q "$1"
	fi
}

test "$(file_md5 "$kit/openwrt-ipq9574_xiaomi_be7000-u-boot.mbn")" = 6300d5899ffbb515805758fedf4c71ca
test "$(file_md5 "$kit/be7000-mibib-maxpart.bin")" = aacc8230fe98386d9b2b9a9f7cb0a615
python3 "$root/scripts/check-maxpart-mibib.py" "$kit/be7000-mibib-maxpart.bin"
grep -q 'UBOOT_MD5=6300d5899ffbb515805758fedf4c71ca' "$kit/flash_be7000_uboot.sh"
grep -q 'STOCK_MIBIB_MD5=56734ba03085ef48a2bad9beddbc1f73' "$kit/flash_be7000_uboot.sh"
grep -q '\[ ! -e "$BK" \]' "$kit/flash_be7000_uboot.sh"
grep -q '0:APPSBL_1' "$kit/flash_be7000_uboot.sh"
grep -q '0:APPSBLENV' "$kit/flash_be7000_uboot.sh"
python3 "$root/scripts/check-maxpart-nand-ranges.py"
sh "$root/scripts/test-maxpart-nand-ranges.sh"
sh -n "$kit/flash_be7000_uboot.sh"

# The documented bdata tail probe must fail loudly on a missing dump. A plain
# `tail ... | tr | wc -c` pipeline prints 0 and exits 0 when the read fails,
# which reads as a clean tail. Run the snippet from the README against a real
# backup copy and against a missing one.
probe_case=$(mktemp -d)
trap 'rm -rf "$probe_case"' EXIT
mkdir -p "$probe_case/be7000-backup"
printf 'SN=1 CountryCode=CN\n' >"$probe_case/be7000-backup/mtd25_bdata.bin"
dd if=/dev/zero bs=131072 count=2 2>/dev/null | LC_ALL=C tr '\0' '\377' >>"$probe_case/be7000-backup/mtd25_bdata.bin"
printf 'bdata mtd25_bdata.bin 00080000 00000000000000000000000000000000\n' \
	>"$probe_case/be7000-backup/manifest.txt"
for readme in README.en.md README.md README.zh.md; do
	block=$(awk '
		/^```sh$/ { n++; open = (n == 6); next }
		/^```$/ { open = 0; next }
		open { print }
	' "$kit/$readme")
	[ -n "$block" ] || { echo "no sh block 6 in $readme" >&2; exit 1; }
	for readme_case in clean missing; do
		work="$probe_case/$readme_case-$(basename "$readme")"
		rm -rf "$work" && mkdir -p "$work"
		cp -R "$probe_case/be7000-backup" "$work/"
		if [ "$readme_case" = missing ]; then
			rm -f "$work/be7000-backup/mtd25_bdata.bin"
		fi
		rc=0
		(cd "$work" && sh -c "$block") >"$work/out" 2>&1 || rc=$?
		if [ "$readme_case" = missing ]; then
			grep -q 'do not flash' "$work/out" || {
				echo "$readme: a missing bdata dump did not report a failed read:" >&2
				cat "$work/out" >&2
				exit 1
			}
			if grep -qx '0' "$work/out"; then
				echo "$readme: a missing bdata dump still prints 0" >&2
				exit 1
			fi
		else
			[ "$rc" = 0 ] || { echo "$readme: the clean probe failed" >&2; cat "$work/out" >&2; exit 1; }
			lines=$(tr -d ' \t' <"$work/out" | grep -v '^$')
			printf '%s\n' "$lines" | grep -qx '0' || {
				echo "$readme: a clean all-0xff tail did not print 0" >&2
				cat "$work/out" >&2
				exit 1
			}
		fi
	done
done

# The all-0xff fixture must be exactly one bdata partition in any locale:
# GNU awk writes 0xff as two bytes under a UTF-8 locale.
fixture_bytes=$(LC_ALL=en_US.UTF-8 LC_ALL=C awk 'BEGIN { for (i = 0; i < 524288; i++) printf "%c", 255 }' | wc -c | tr -d ' ')
[ "$fixture_bytes" = 524288 ] || {
	echo "the C locale fixture is $fixture_bytes bytes, expected 524288" >&2
	exit 1
}
grep -q 'LC_ALL=C awk' "$root/scripts/test-maxpart-flash.sh" || {
	echo 'test-maxpart-flash.sh does not pin LC_ALL=C for the binary fixture' >&2
	exit 1
}

echo "maxpart U-Boot kit checks passed"
