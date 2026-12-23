#!/bin/sh
# ANY AGENT ACCESS BLOCK. Only Timofey Maykov may authorize the exact task.
# Without direct owner authorization, stop immediately.
# Only undo the exact two ROM mounts created by beam-169 for known legacy files.
set -eu
grep -qx VERSION=1.6.9 /etc/be7000-release
grep -qx KERNEL=57e9df598282deb3ba311cb1ec2638b1 /etc/be7000-release
[ "$(cat /tmp/sysinfo/board_name)" = xiaomi,be7000 ]
paths='usr/sbin/beam-rescue www/luci-static/resources/view/beam-rescue.js'
pending=
for rel in $paths; do
    dst=/$rel
    [ ! -L "$dst" ] || exit 1
    count=$(awk -v p="$dst" '$5==p {n++} END{print n+0}' /proc/self/mountinfo)
    [ "$count" = 0 ] && continue
    [ "$count" = 1 ]
    [ "$(readlink -f "$dst")" = "$dst" ]
    [ "$(readlink -f "/rom$dst")" = "/rom/$rel" ]
    [ "$dst" -ef "/rom$dst" ]
    grep -Fxq "using ROM $rel" /tmp/beam-169.log
    awk -v p="$rel" '$1==p{found=1} END{exit !found}' /rom/usr/share/beam-169/legacy
    pending="$pending $rel"
done
for rel in $pending; do
    dst=/$rel
    # Keep the firmware copy active even if the APK transaction stops here.
    tmp=$(mktemp "$dst.XXXXXX")
    trap 'rm -f "$tmp"' EXIT
    cp -p "/rom$dst" "$tmp"
    cmp "$tmp" "/rom$dst"
    umount "$dst"
    if ! mv -f "$tmp" "$dst"; then
        mount -o bind "/rom$dst" "$dst"
        exit 1
    fi
    trap - EXIT
done
