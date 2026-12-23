#!/bin/sh
# Run on the ath-backports tree after applying ath12k-roam.patch.
set -eu
here=$(cd "$(dirname "$0")" && pwd)
ath=${1:?ath-backports tree required}/drivers/net/wireless/ath/ath12k
dir=$(mktemp -d)
trap 'rm -r "$dir"' EXIT
grep -Eq '\.flush_sta[[:space:]]*= ath12k_mac_op_flush_sta,' "$ath/wifi7/hw.c"
sed -n '/^struct ath12k_sta_queue {/,/^EXPORT_SYMBOL(ath12k_mac_op_flush_sta);/p' "$ath/mac.c" > "$dir/sta.c"
cp "$here/test-ath12k-roam.c" "$dir/"
"${CC:-cc}" -std=gnu11 -Wall -Werror ${CFLAGS:-} "$dir/test-ath12k-roam.c" -o "$dir/test"
"$dir/test"
