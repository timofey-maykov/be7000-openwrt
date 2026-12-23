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

reset
[ "$(run_checker)" = 0 ] || fail 'the restored copy must pass again'

echo "check-maxpart-nand-ranges.py negative cases passed"
