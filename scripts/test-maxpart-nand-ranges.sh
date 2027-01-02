#!/bin/sh
# Negative self-test for scripts/check-maxpart-nand-ranges.py.
#
# Each case breaks the restore command list in a way the checker must catch:
# a removed cmp.b line, a removed nand write, a cmp.b that compares the wrong
# buffer, and a cmp.b that exists only as a comment. The real kit files stay
# untouched: the checker is pointed at a copy in a temp directory.
set -eu
repo=$(CDPATH='' cd -- "$(dirname "$0")/.." && pwd)
checker="$repo/scripts/check-maxpart-nand-ranges.py"
kit="$repo/bootloader/maxpart"
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT

fail() {
	echo "FAIL $1" >&2
	[ ! -f "$T/out" ] || cat "$T/out" >&2
	exit 1
}

# The checker resolves its kit directory from its own location, so the copy
# keeps the scripts/ and bootloader/maxpart/ layout.
mkdir -p "$T/scripts" "$T/bootloader/maxpart"
cp "$checker" "$T/scripts/"
cp "$kit/restore-stock.txt" "$kit/convert-maxpart.txt" "$T/bootloader/maxpart/"

run_checker() {
	rc=0
	python3 -B "$T/scripts/check-maxpart-nand-ranges.py" >"$T/out" 2>&1 || rc=$?
	echo "$rc"
}

[ "$(run_checker)" = 0 ] || fail 'the unmodified copy must pass'

restore="$T/bootloader/maxpart/restore-stock.txt"
reset() { cp "$kit/restore-stock.txt" "$restore"; }

reset
grep -v '^cmp\.b ' "$restore" >"$T/new" && mv "$T/new" "$restore"
[ "$(run_checker)" != 0 ] || fail 'a removed cmp.b line must fail'
grep -q 'no cmp.b command' "$T/out" || fail 'a removed cmp.b line prints no reason'

reset
grep -v '^nand write 0x44000000 0x6140000' "$restore" >"$T/new" && mv "$T/new" "$restore"
[ "$(run_checker)" != 0 ] || fail 'a removed nand write must fail'
grep -q 'no nand write after the erase' "$T/out" || fail 'a removed nand write prints no reason'

reset
sed 's/^cmp\.b 0x44000000 0x45000000/cmp.b 0x44000000 0x44000000/' "$restore" >"$T/new" && mv "$T/new" "$restore"
[ "$(run_checker)" != 0 ] || fail 'a cmp.b that compares one buffer must fail'
grep -q 'cmp.b does not compare' "$T/out" || fail 'a self-compare prints no reason'

reset
sed 's/^cmp\.b /# cmp.b /' "$restore" >"$T/new" && mv "$T/new" "$restore"
[ "$(run_checker)" != 0 ] || fail 'a commented-out cmp.b must fail'

reset
sed 's/^nand read 0x45000000 0x6140000 0x20000/nand read 0x45000000 0x6240000 0x20000/' "$restore" >"$T/new" && mv "$T/new" "$restore"
[ "$(run_checker)" != 0 ] || fail 'a read-back at the wrong address must fail'
grep -q 'read-back does not start at the erased range' "$T/out" || fail 'a wrong read-back prints no reason'

# A read-back into the same buffer the source read filled, or into one that
# only partly overlaps it, makes cmp.b compare a buffer with itself. The cmp.b
# line is rewritten too so only the overlap check can catch these.
reset
sed -e 's/^nand read 0x45000000 0x6140000 0x20000$/nand read 0x44000000 0x6140000 0x20000/' \
	-e 's/^cmp\.b 0x44000000 0x45000000 0x20000$/cmp.b 0x44000000 0x44000000 0x20000/' "$restore" >"$T/new" &&
	mv "$T/new" "$restore"
[ "$(run_checker)" != 0 ] || fail 'a read-back into the source buffer must fail'
grep -q 'overlap' "$T/out" || fail 'an identical read-back buffer prints no reason'

reset
sed -e 's/^nand read 0x45000000 0x6140000 0x20000$/nand read 0x44010000 0x6140000 0x20000/' \
	-e 's/^cmp\.b 0x44000000 0x45000000 0x20000$/cmp.b 0x44000000 0x44010000 0x20000/' "$restore" >"$T/new" &&
	mv "$T/new" "$restore"
[ "$(run_checker)" != 0 ] || fail 'a partly overlapping read-back buffer must fail'
grep -q 'overlap' "$T/out" || fail 'a partly overlapping read-back prints no reason'

# A gate that the operator only reads after the erase is useless.
reset
sed -e 's/^# STOP RANGE target 0x06140000 0x061bffff$/# moved target gate/' \
	-e 's/^# STOP RANGE source 0x07dc0000 0x07e3ffff$/# moved source gate/' "$restore" >"$T/new"
mv "$T/new" "$restore"
printf '\n# STOP RANGE target 0x06140000 0x061bffff\n# STOP RANGE source 0x07dc0000 0x07e3ffff\n' >>"$restore"
[ "$(run_checker)" != 0 ] || fail 'stop ranges declared after the erase must fail'
grep -q 'declared after the first read or erase' "$T/out" || fail 'a late stop range prints no reason'

# A gate that covers only the 0x20000 head instead of the whole bdata partition
# must not pass just because every command happens to stay inside it.
reset
sed 's/^# STOP RANGE source 0x07dc0000 0x07e3ffff$/# STOP RANGE source 0x07dc0000 0x07ddffff/' "$restore" >"$T/new" &&
	mv "$T/new" "$restore"
[ "$(run_checker)" != 0 ] || fail 'a truncated source stop range must fail'
grep -q 'unexpected stop ranges' "$T/out" || fail 'a truncated source stop range prints no reason'

# An extra stop range that the geometry does not justify must fail too.
reset
printf '\n# STOP RANGE extra 0x10000000 0x10000001\n' >>"$restore"
[ "$(run_checker)" != 0 ] || fail 'an extra stop range must fail'
grep -q 'unexpected stop ranges' "$T/out" || fail 'an extra stop range prints no reason'

reset
# An extra write outside every declared stop range must fail even when the
# copy, write and compare sequence around it stays correct.
printf '\nnand write 0x44000000 0x0 0x20000\n' >>"$restore"
[ "$(run_checker)" != 0 ] || fail 'an out-of-range extra nand write must fail'
grep -q 'stop ranges do not cover' "$T/out" || fail 'an out-of-range extra nand write prints no reason'

reset
[ "$(run_checker)" = 0 ] || fail 'the restored copy must pass again'

# The conversion gates: a dropped source-read stop or a validated-looking abort
# must fail the checker.
convert="$T/bootloader/maxpart/convert-maxpart.txt"
resetc() { cp "$kit/convert-maxpart.txt" "$convert"; }
resetc
grep -v '^# Stop before `nand erase` if `nand read' "$convert" >"$T/new" && mv "$T/new" "$convert"
[ "$(run_checker)" != 0 ] || fail 'a removed source-read stop must fail'
grep -q 'no stop on a failed source bdata read' "$T/out" || fail 'a removed source-read stop prints no reason'
resetc
sed 's/^#   undo is not validated either\./#   undo is validated./' "$convert" >"$T/new"
mv "$T/new" "$convert"
[ "$(run_checker)" != 0 ] || fail 'a validated-looking pre-erase abort must fail'
grep -q 'presented as validated' "$T/out" || fail 'a validated-looking abort prints no reason'
# Moving the source-read stop below the erase must fail even though the text
# is still in the file.
resetc
awk '
	/^# Stop before `nand erase` if `nand read/ { hold = hold $0 "\n"; next }
	/^# prints an error, or if `md.b` does not show/ { hold = hold $0 "\n"; next }
	/^# CountryCode=\. The source copy is unverified/ { hold = hold $0 "\n"; next }
	{ print }
	/^cmp\.b / { printf "%s", hold }
' "$convert" >"$T/new"
mv "$T/new" "$convert"
[ "$(run_checker)" != 0 ] || fail 'a source-read stop moved below the erase must fail'
grep -q 'appears after the first nand erase' "$T/out" || fail 'a moved source-read stop prints no reason'
resetc
# The recovery-image prerequisite must keep saying that no image ships, or an
# operator without one has nothing to stop them.
sed 's/^# repository does not currently ship that recovery image, so with no$/# repository may ship a recovery image, so with no/' "$convert" >"$T/new" &&
	mv "$T/new" "$convert"
[ "$(run_checker)" != 0 ] || fail 'a recovery note that does not say none ships must fail'
grep -q 'recovery image prerequisite does not say none ships' "$T/out" ||
	fail 'a missing no-image note prints no reason'
resetc
printf '\nnand write 0x44000000 0x0 0x20000\n' >>"$convert"
[ "$(run_checker)" != 0 ] || fail 'an out-of-range extra nand write in the convert list must fail'
grep -q 'stop ranges do not cover' "$T/out" || fail 'an out-of-range convert write prints no reason'
resetc
[ "$(run_checker)" = 0 ] || fail 'the restored convert copy must pass again'

echo "check-maxpart-nand-ranges.py negative cases passed"
