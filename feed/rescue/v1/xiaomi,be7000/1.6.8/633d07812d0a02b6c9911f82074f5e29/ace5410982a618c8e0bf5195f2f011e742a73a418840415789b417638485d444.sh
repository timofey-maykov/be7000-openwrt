#!/bin/sh
set -eu
# Never retry an upgrade implicitly. A stale catalog must agree with the signed index.
beam-fixes check
dir=/tmp/beam-fixes
want=$(jsonfilter -i "$dir/status" -e '@[@.pkg="beam-fixes"].version' || :)
if [ -n "$want" ];then
 tmp=$(mktemp -d)
 trap 'rm -rf "$tmp"' EXIT
 curl -q -fsS --proto '=https' --connect-timeout 5 --max-time 20 --max-filesize 4194304 \
  -o "$tmp/packages.adb" https://timofey-maykov.github.io/be7000-openwrt/feed/beam-1.6.0/aarch64_cortex-a73/base/packages.adb
 apk --no-network verify "$tmp/packages.adb"
 echo "$tmp/packages.adb" >"$tmp/repositories"
 apk --no-network --repositories-file "$tmp/repositories" add --simulate --upgrade beam-fixes >"$tmp/plan"
 awk -v want="$want" '/^\(1\/1\) Upgrading beam-fixes / && $NF==want")"{ok=1} END{exit !ok}' "$tmp/plan"
fi
# Retain the previous install log. No claim that the failed update was installed.
[ "$(cat "$dir/job" 2>/dev/null || :)" != failed ] || mv "$dir/job" "$dir/previous-failure"
