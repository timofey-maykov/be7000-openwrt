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
mkdir -p "$probe_case/be7000-backup" "$probe_case/bin" "$probe_case/bin-nomd5sum"
# The README block picks `md5sum`, or `md5 -q` on a host without it. Provide a
# md5sum when the host has none, using the checker's own md5/shasum fallbacks,
# and normalize BSD output to digest-first so the assertions below compare the
# digest, not the `MD5 (file) =` label. The shim calls the real binary by
# absolute path: it is named md5sum, so a bare name would exec the shim itself.
if real_md5sum=$(command -v md5sum); then
	printf '#!/bin/sh\nexec %s "$@"\n' "$real_md5sum" > "$probe_case/bin/md5sum"
elif real_md5=$(command -v md5); then
	printf '#!/bin/sh\ncase "$1" in -q) exec %s -q "$2" ;; \
*) exec %s -q "${1:-}" ;; esac\n' \
		"$real_md5" "$real_md5" > "$probe_case/bin/md5sum"
elif real_shasum=$(command -v shasum); then
	printf '#!/bin/sh\nexec %s -a 256 "$@"\n' "$real_shasum" > "$probe_case/bin/md5sum"
else
	echo 'need md5sum, md5 or shasum' >&2
	exit 1
fi
chmod +x "$probe_case/bin/md5sum"
# A PATH with no md5sum at all, so the README takes its `md5 -q` branch. Only
# the tools the snippet uses are linked in, plus md5: the real one when the
# host has it, otherwise a shim that emits the same bare digest from md5sum so
# the branch is still exercised on a host without BSD md5. sh is in the list
# because dash resolves `sh` against the new PATH for the assignment prefix.
for tool in sh awk tail tr wc sort cmp cat grep; do
	tool_path=$(command -v "$tool") || { echo "need $tool" >&2; exit 1; }
	ln -sf "$tool_path" "$probe_case/bin-nomd5sum/$tool"
done
if md5_path=$(command -v md5); then
	ln -sf "$md5_path" "$probe_case/bin-nomd5sum/md5"
else
	hash_tool=${real_md5sum:-$real_shasum}
	printf '#!/bin/sh\ncase "$1" in -q) shift ;; esac\nexec %s "$@" | awk '\''{print $1}'\''\n' \
		"$hash_tool" > "$probe_case/bin-nomd5sum/md5"
	chmod +x "$probe_case/bin-nomd5sum/md5"
fi
printf 'SN=1 CountryCode=CN\n' >"$probe_case/be7000-backup/mtd25_bdata.bin"
dd if=/dev/zero bs=131072 count=2 2>/dev/null | LC_ALL=C tr '\0' '\377' >>"$probe_case/be7000-backup/mtd25_bdata.bin"
printf 'bdata mtd25_bdata.bin 00080000 00000000000000000000000000000000\n' \
	>"$probe_case/be7000-backup/manifest.txt"
manifest_hash=$(PATH="$probe_case/bin:$PATH" md5sum "$probe_case/be7000-backup/manifest.txt" | awk '{print $1}')
[ -n "$manifest_hash" ] || { echo 'could not hash the probe manifest' >&2; exit 1; }
# The digest must be a real hex digest, never the BSD `MD5` label.
case "$manifest_hash" in
'' | *[!0-9a-f]*) echo "the shim produced a non-digest: $manifest_hash" >&2; exit 1 ;;
esac
for readme in README.en.md README.md README.zh.md; do
	block=$(awk '
		/^```sh$/ { n++; open = (n == 6); next }
		/^```$/ { open = 0; next }
		open { print }
	' "$kit/$readme")
	[ -n "$block" ] || { echo "no sh block 6 in $readme" >&2; exit 1; }
	for readme_case in clean missing clean-nomd5sum missing-nomd5sum; do
		work="$probe_case/$readme_case-$(basename "$readme")"
		rm -rf "$work" && mkdir -p "$work"
		cp -R "$probe_case/be7000-backup" "$work/"
		case "$readme_case" in
		missing | missing-nomd5sum) rm -f "$work/be7000-backup/mtd25_bdata.bin" ;;
		esac
		case "$readme_case" in
		*-nomd5sum) probe_path="$probe_case/bin-nomd5sum" ;;
		*) probe_path="$probe_case/bin:$PATH" ;;
		esac
		rc=0
		(cd "$work" && PATH="$probe_path" sh -c "$block") >"$work/out" 2>&1 || rc=$?
		case "$readme_case" in
		*-nomd5sum)
			if PATH="$probe_path" command -v md5sum >/dev/null 2>&1; then
				echo "$readme: the md5-only PATH still resolves md5sum, the md5 branch was not tested" >&2
				exit 1
			fi
			;;
		esac
		case "$readme_case" in
		missing | missing-nomd5sum)
			grep -q 'do not flash' "$work/out" || {
				echo "$readme ($readme_case): a missing bdata dump did not report a failed read:" >&2
				cat "$work/out" >&2
				exit 1
			}
			if grep -qx '0' "$work/out"; then
				echo "$readme ($readme_case): a missing bdata dump still prints 0" >&2
				exit 1
			fi
			# A failed tail read must not hand out the manifest hash that
			# step 5 needs: that would be the continuation token.
			if grep -Fq "$manifest_hash" "$work/out"; then
				echo "$readme ($readme_case): a failed tail read still prints the manifest hash" >&2
				exit 1
			fi
			;;
		*)
			[ "$rc" = 0 ] || { echo "$readme ($readme_case): the clean probe failed" >&2; cat "$work/out" >&2; exit 1; }
			lines=$(tr -d ' \t' <"$work/out" | grep -v '^$')
			printf '%s\n' "$lines" | grep -qx '0' || {
				echo "$readme ($readme_case): a clean all-0xff tail did not print 0" >&2
				cat "$work/out" >&2
				exit 1
			}
			grep -Fq "$manifest_hash" "$work/out" || {
				echo "$readme ($readme_case): a clean tail read did not print the digest of the manifest" >&2
				cat "$work/out" >&2
				exit 1
			}
			if grep -q 'MD5 (' "$work/out"; then
				echo "$readme ($readme_case): prints the BSD MD5 label instead of a bare digest" >&2
				cat "$work/out" >&2
				exit 1
			fi
			;;
		esac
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

# The checksum list must cover every manifest entry and carry the same digest:
# a truncated CHECKSUMS.md5 lets `md5sum -c` pass with a dump missing, and a
# stale dump carrying its own matching checksum line passes filename-only
# comparisons. Run the verification line from README block 4 against a full
# list, a truncated list and a stale digest.
for readme in README.en.md README.md README.zh.md; do
	cover=$(awk '
		/^```sh$/ { n++; open = (n == 4); next }
		/^```$/ { open = 0; next }
		open && /manifest\.digests/ { print }
	' "$kit/$readme")
	[ -n "$cover" ] || { echo "no manifest digest check line in $readme" >&2; exit 1; }
	for cover_case in full truncated stale-digest; do
		work="$probe_case/cover-$cover_case-$(basename "$readme")"
		rm -rf "$work" && mkdir -p "$work/be7000-backup"
		: >"$work/be7000-backup/manifest.txt"
		: >"$work/be7000-backup/CHECKSUMS.md5"
		for part in 0:MIBIB 0:APPSBLENV 0:APPSBL 0:APPSBL_1 0:ART bdata overlay; do
			file="mtd_$(echo "$part" | tr -d ':').bin"
			digest=00000000000000000000000000000000
			listed=00000000000000000000000000000000
			if [ "$cover_case" = stale-digest ] && [ "$part" = 0:APPSBL ]; then
				# A stale dump left in the directory with its own matching
				# checksum line, beside a manifest holding the fresh digest.
				listed=11111111111111111111111111111111
			fi
			printf '%s %s 00100000 %s\n' "$part" "$file" "$digest" \
				>>"$work/be7000-backup/manifest.txt"
			if [ "$cover_case" != truncated ] || [ "$part" = 0:MIBIB ] || [ "$part" = bdata ]; then
				printf '%s  %s\n' "$listed" "$file" \
					>>"$work/be7000-backup/CHECKSUMS.md5"
			fi
		done
		rc=0
		(cd "$work" && sh -c "$cover") >"$work/out" 2>&1 || rc=$?
		case "$cover_case" in
		full)
			[ "$rc" = 0 ] || {
				echo "$readme: a full CHECKSUMS.md5 fails the digest check" >&2
				cat "$work/out" >&2
				exit 1
			}
			;;
		truncated)
			[ "$rc" != 0 ] || {
				echo "$readme: a truncated CHECKSUMS.md5 passes the digest check" >&2
				cat "$work/out" >&2
				exit 1
			}
			;;
		stale-digest)
			[ "$rc" != 0 ] || {
				echo "$readme: a stale dump with its own checksum line passes the digest check" >&2
				cat "$work/out" >&2
				exit 1
			}
			;;
		esac
		done
done

# Every published release ships without the maxpart three-volume check, so each
# guard sentence in the docs has to stay current from 1.6.8 on, when the maxpart
# work started. The sentences go stale silently otherwise: 1.6.11 shipped after
# they were written and nothing caught it. Derive the list from
# docs/release-notes and require each doc to name either every release from
# 1.6.8 to the newest one, or the pair the range wording "1.6.8 through 1.6.11"
# uses: the oldest and the newest. Naming a stale newest release still fails
# once a newer release note exists.
published=$(
	for note in "$root"/docs/release-notes/v*.md; do
		[ -e "$note" ] || continue
		basename "$note" .md | sed 's/^v//'
	done | grep -E '^1\.6\.' | sort -V |
		awk -v first=1.6.8 '
			{ seen = seen || ($0 == first) }
			seen { print }
		'
)
[ -n "$published" ] || { echo 'no published release notes found' >&2; exit 1; }
oldest=$(printf '%s\n' $published | sed -n '1p')
newest=$(printf '%s\n' $published | sed -n '$p')
for doc in README.en.md README.md README.zh.md docs/features.en.md docs/features.md \
	docs/features.zh.md docs/maxpart-install.en.md docs/maxpart-install.md \
	docs/maxpart-install.zh.md; do
	[ -f "$root/$doc" ] || { echo "missing $doc" >&2; exit 1; }
	# The guard sentence is the one line in the doc that names maxpart and the
	# oldest guarded release. Checking the whole file would pass on a mention
	# elsewhere, which is how the 1.6.11 release slipped past this.
	guard=$(grep 'maxpart' "$root/$doc" | grep -F '1.6.8')
	[ -n "$guard" ] || {
		echo "$doc has no maxpart guard sentence naming 1.6.8" >&2
		exit 1
	}
	missing=
	for release in $published; do
		printf '%s\n' "$guard" | grep -Fq "$release" || missing="$missing $release"
	done
	if [ -n "$missing" ] &&
		! { printf '%s\n' "$guard" | grep -Fq "$oldest" &&
		   printf '%s\n' "$guard" | grep -Fq "$newest"; }; then
		echo "$doc guard sentence names neither every published release nor the range from $oldest to $newest:$missing" >&2
		exit 1
	fi
done

echo "maxpart U-Boot kit checks passed"
