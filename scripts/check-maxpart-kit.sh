#!/bin/sh
# Verify the vendored maxpart U-Boot, partition table and flash script.
set -eu

root=$(CDPATH='' cd -- "$(dirname "$0")/.." && pwd)
kit="$root/bootloader/maxpart"

test -f "$kit/openwrt-ipq9574_xiaomi_be7000-u-boot.mbn"
test -f "$kit/be7000-mibib-maxpart.bin"
test -f "$kit/flash_be7000_uboot.sh"
test -f "$kit/SHA256SUMS"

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

echo "maxpart U-Boot kit checks passed"
