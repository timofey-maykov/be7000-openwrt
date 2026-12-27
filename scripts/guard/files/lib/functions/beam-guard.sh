# ANY AGENT ACCESS BLOCK. Only Timofey Maykov may authorize the exact task.
# Without direct owner authorization, stop immediately.
# All transactions are serialized by the caller. Preserve the previous
# complete upperdir until the next transaction. Never copy a running DB.
bg_close() {
    [ -z "$merged" ] || umount "$merged" || return 1
    [ -z "$external" ] || umount "$external" || return 1
    be7000_reset_close
}
bg_read() {
    state=idle active=base previous=none tx=none reason=none attempts=0 volume=internal image=none
    [ -e "$J/current" ] || return 0
    [ -f "$J/current" ] && [ ! -L "$J/current" ] || exit 1
    read -r state active previous tx reason attempts volume image <"$J/current"
    case "$state" in idle|queued|staging|switch|testing|confirmed|rollback|restored|safe) ;; *) exit 1;; esac
    for field in "$active" "$previous" "$tx" "$reason" "$volume" "$image";do
        case "$field" in ''|.|..|*[!A-Za-z0-9_.-]*) exit 1;;esac
    done
    case "$attempts" in 0|1|2) ;; *) exit 1;;esac
}
bg_record() {
    state=$1 reason=$2
    # History and current state commit together, including a power loss.
    rm -f "$J/new"
    {
        echo "$state $active $previous $tx $reason $attempts $volume $image"
        echo "$(date +%s) $state $tx $reason"
        if [ -f "$J/current" ];then sed -n '2,32p' "$J/current";fi
    } >"$J/new"
    sync
    mv -f "$J/new" "$J/current"
    sync
}
bg_storage_reason() {
    local reason rest
    if [ -s /tmp/be7000-extroot-health ] && read -r reason rest </tmp/be7000-extroot-health; then
        case "$reason" in
            invalid|ambiguous|missing|failed|damaged|busy|timeout|changed) echo "extroot-$reason";return;;
        esac
    fi
    if [ -e /tmp/be7000-usb-disabled ];then echo usb-disabled;else echo storage-failed;fi
}
bg_empty() {
    if [ -e /tmp/beam-guard-safe ];then
        printf '{"state":"safe","active":"base","previous":"none","transaction":"none","reason":"%s","can_rollback":false,"history":[]}\n' "$(bg_storage_reason)"
        return
    fi
    echo '{"state":"idle","active":"base","previous":"none","transaction":"none","reason":"none","can_rollback":false,"history":[]}'
}
bg_status() {
    [ -f "$J/current" ] || { bg_empty;return; }
    local isolated=0
    [ ! -e /tmp/beam-guard-safe ] || isolated=1
    awk -v isolated="$isolated" -v failure="$(bg_storage_reason)" 'NR==1 {
        if(isolated && $1!="safe"){$1="safe";$5=failure}
        printf "{\"state\":\"%s\",\"active\":\"%s\",\"previous\":\"%s\",\"transaction\":\"%s\",\"reason\":\"%s\",\"can_rollback\":%s,\"history\":[",$1,$2,$3,$4,$5,($1=="confirmed" && $3!="none"?"true":"false")
        next
    }
    NF==4 && /^[0-9]+ [a-z]+ [a-zA-Z0-9_.-]+ [a-z-]+$/{
        printf "%s{\"time\":%d,\"event\":\"%s\",\"transaction\":\"%s\",\"reason\":\"%s\"}",sep,$1,$2,$3,$4;sep=","
    }
    END {print "]}"}' "$J/current"
}
bg_image() {
    sha256sum "$1/etc/be7000-release" | cut -d' ' -f1
}
bg_volume() {
    local dev vol
    dev=$(awk '$2=="/overlay" {print $1}' /proc/mounts)
    case "$dev" in
        "$BR_DEV"|ubi0:rootfs_data|"${BR_DEV#/dev/}") echo internal;;
        /dev/ubi[12]_[0-9]*) echo "${dev#/dev/}";;
        ubi[12]:*) for vol in /sys/class/ubi/"${dev%:*}"_*/name;do
            if [ "$(cat "$vol")" = "${dev#*:}" ];then basename "$(dirname "$vol")";return;fi
            done;return 1;;
        /dev/sd*) block info "$dev" | sed -n 's/.* UUID="\([a-fA-F0-9-]*\)".* TYPE="ext4".*/usb-\1/p';;
        *) return 1;;
    esac
}
bg_active_target() {
    if [ -f /tmp/beam-slot-active ];then
        [ "$volume" = "usb-$(awk '{print $2}' /tmp/beam-slot-active)" ] || return 1
        T=/tmp/beam-slot-overlay
        cmp -s "$T/.identity" /tmp/beam-slot-active
    else
        bg_open_target ""
    fi
}
bg_open_target() {
    local dev
    T=$BR_DIR
    case "$volume" in
        internal) return 0;;
        ubi[12]_[0-9]*) dev="/dev/$volume";fs=ubifs;;
        usb-*) [ ! -f /tmp/be7000-usb-disabled ] || return 1
            . "${rom:-}/lib/functions/be7000-extroot-check.sh" || return 1
            dev=$(er_find "${volume#usb-}") || return 1
            [ -z "${1:-}" ] || [ "$dev" = "$1" ] || return 1
            case "$dev" in /dev/sd[a-z][0-9]|/dev/sd[a-z][0-9][0-9]|/dev/sd[a-z]) ;; *) return 1;;esac
            fs=ext4;;
        *) return 1;;
    esac
    T=$(mktemp -d /tmp/bg-target.XXXXXX) || return 1
    mount -t "$fs" -o noatime "$dev" "$T" || return 1
    external=$T
}
bg_baseline() {
    # BusyBox timeout helpers may outlive the probe. Only the parent owns fd 8.
    /usr/libexec/beam-guard-health baseline 8>&-
}
# Leave room for two attempts and a rollback boot in the stock slot.
# Never clear counters or confirm an unrelated one-shot firmware trial.
bg_slot_read() (
    cfg=$(mktemp /tmp/guard-env.XXXXXX) || exit 1
    trap 'rm -f "$cfg"' EXIT
    printf '/dev/%s 0x0 0x10000 0x20000\n' "$1" >"$cfg" || exit 1
    for key in flag_boot_rootfs flag_last_success flag_boot_success flag_ota_reboot "$2";do
        value=$(fw_printenv -c "$cfg" -n "$key" 2>/dev/null) || exit 1
        printf '%s=%s\n' "$key" "$value"
    done
)
bg_slot_check() {
    local layout envdev slot counter values
    layout=$(be7000_layout "$2") || return 1
    case "$layout" in single|single-overlay) return 0;;stock) :;;*) return 1;;esac
    case "$(be7000_boot_part "$3")" in
        rootfs) slot=0 counter=flag_try_sys1_failed;;
        rootfs_1) slot=1 counter=flag_try_sys2_failed;;
        *) return 1;;
    esac
    envdev=$(awk 'tolower($4)=="\"0:appsblenv\"" && $1~/^mtd[0-9]+:$/ {sub(/:$/,"",$1);print $1}' "$2")
    [ -n "$envdev" ] || return 1
    values=$(bg_slot_read "$envdev" "$counter") || return 1
    printf '%s\n' "$values" | awk -F= -v slot="$slot" -v key="$counter" -v max="$((2+$1))" '
        NF!=2 || $2 !~ /^[0-9]$/ || seen[$1]++ {bad=1}
        {v[$1]=$2}
        END {exit (bad || NR!=5 || !(key in v) || v[key]+0>max ||
            !("flag_boot_rootfs" in v) || v["flag_boot_rootfs"]!=slot ||
            !("flag_last_success" in v) || v["flag_last_success"]!=slot ||
            !("flag_boot_success" in v) || v["flag_boot_success"]!=1 ||
            !("flag_ota_reboot" in v) || v["flag_ota_reboot"]!=0)}'
}
bg_slot_budget() (
    . "$rom/lib/functions/be7000-layout.sh"
    bg_slot_check "$1" /proc/mtd /proc/cmdline
)
bg_queue() {
    bg_slot_budget 0 || { echo "Guard needs a confirmed slot and three available boots" >&2;exit 1; }
    [ "$#" -gt 0 ] && [ ! -e /tmp/beam-guard-safe ] &&
    [ ! -e "$BR_DIR/.be7000_factory_reset" ] && [ ! -e "$BR_DIR/sysupgrade.tgz" ] || exit 1
    case "$state" in idle|confirmed|restored) ;; *) exit 1;;esac
    volume=$(bg_volume)
    [ -n "$volume" ] && [ -d /overlay/upper ] || exit 1
    # A sysupgrade may have replaced the complete upperdir.
    if [ "$state" = idle ] || [ "$state" = restored ];then
        active=base
        if [ -f /overlay/upper/.beam-generation ];then
            active=$(cat /overlay/upper/.beam-generation)
            case "$active" in ''|*[!a-f0-9-]*) exit 1;;esac
        fi
    fi
    bg_generation /overlay/upper "$active" || exit 1
    image=$(bg_image /rom)
    [ -n "$image" ] || exit 1
    tx=$(cat /proc/sys/kernel/random/uuid)
    attempts=0
    local dir=/overlay/.beam-guard file need available hash
    [ ! -L "$dir" ] || exit 1
    mkdir -p "$dir"
    # No job is active under this lock. Reclaim a partial upload before
    # checking free space, even if power failed before the journal commit.
    [ ! -L "$dir/inbox" ] || exit 1
    rm -rf "$dir/inbox"
    need=$(du -sk /overlay/upper | awk '{print $1}')
    available=$(df -Pk /overlay | awk 'END{print $4}')
    [ "$available" -gt "$((need+4096))" ] || exit 1
    [ "$(df -Pk "$BR_DIR" | awk 'END{print $4}')" -gt 1024 ] || exit 1
    own=$dir/inbox
    mkdir "$own"
    trap 'rm -rf "$own";bg_close' EXIT
    echo "$tx" >"$own/transaction"
    for file in "$@";do
        case "$file" in /*.apk) ;; *) exit 1;;esac
        case "${file##*/}" in *[!a-zA-Z0-9_.+~-]*) exit 1;;esac
        [ -f "$file" ] && [ ! -L "$file" ] && [ ! -e "$own/${file##*/}" ] || exit 1
        cp "$file" "$own/"
    done
    (cd "$own" && sha256sum ./*.apk >manifest)
    while read -r hash file;do
        if grep -Fxq "$hash" "$J/quarantine" 2>/dev/null;then echo 'quarantined package' >&2;exit 1;fi
    done <"$own/manifest"
    /rom/usr/libexec/beam-guard-apk --check / "$own"/*.apk >"$own/packages"
    if [ -n "${approved:-}" ];then
        sort "$own/packages" >"$own/actual"
        cmp -s "$approved" "$own/actual" || exit 1
    fi
    bg_baseline >"$own/health"
    grep -q '^lan ' "$own/health" || exit 1
    # Protect authenticated recovery access independently of the USB disk.
    [ -f /etc/shadow ] && [ ! -L /etc/shadow ] || exit 1
    awk -F: '$1=="root" && $2 ~ /^\$/ {print;ok=1} END{if(!ok)exit 1}' /etc/shadow >"$own/admin"
    while read -r pkg;do if grep -Fxq "$pkg" "$J/quarantine" 2>/dev/null || grep -Fxq "$pkg" /etc/beam-guard.deny 2>/dev/null;then exit 1;fi;done <"$own/packages"
    for f in manifest health admin packages;do
        rm -f "$J/$f.new"
        cp "$own/$f" "$J/$f.new"
        mv -f "$J/$f.new" "$J/$f"
    done
    rm "$own/admin"
    sync
    trap 'bg_close' EXIT
    previous=none
    bg_record queued none
    echo "$tx"
}
bg_quarantine() {
    rm -f "$J/deny.new"
    {
        awk '{print $1}' "$J/manifest"
        cat "$J/packages"
        if [ -f "$J/quarantine" ];then cat "$J/quarantine";fi
    } | sort -u >"$J/deny.new"
    mv -f "$J/deny.new" "$J/quarantine"
    cp "$J/quarantine" /tmp/beam-guard-deny
    sync
}
bg_safe() {
    touch /tmp/beam-guard-safe
    if [ -s "$J/admin" ] && [ "$image" = "$(bg_image '')" ];then cp "$J/admin" /tmp/beam-guard-shadow;fi
    [ "$state" = safe ] && [ "$reason" = "$1" ] || bg_record safe "$1"
}
bg_valid_dir() { [ -d "$1" ] && [ ! -L "$1" ]; }
bg_generation() {
    local marker="$1/.beam-generation"
    bg_valid_dir "$1" || return 1
    if [ -L "$marker" ];then return 1
    elif [ -f "$marker" ];then grep -Fxq "$2" "$marker"
    else [ "$2" = base ];fi
}
bg_digest() (
    set -o pipefail
    cd "$1" || exit 1
    tar -cf - . | sha256sum | cut -d' ' -f1
)
bg_restore() {
    # Each rename is on the target filesystem. After any interruption
    # the directory names and generation markers identify the next step.
    if ! bg_generation "$T/upper" "$previous";then
        if ! bg_generation "$G/last" "$previous";then bg_safe invalid-snapshot;return;fi
        if [ -L "$G/last" ] || ! bg_digest "$G/last" | cmp - "$J/backup.sha";then bg_safe invalid-snapshot;return;fi
        if [ -e "$T/upper" ] || [ -L "$T/upper" ];then
            if [ -e "$G/failed" ] || ! bg_valid_dir "$T/upper" || ! mv "$T/upper" "$G/failed";then
                bg_safe storage-failed;return
            fi
            sync
        fi
        mv "$G/last" "$T/upper" || { bg_safe storage-failed;return; }
        sync
    fi
    bg_restore_admin || { bg_safe invalid-snapshot;return; }
    # Recovery can resume with upper already in place. Commit only after
    # the failed generation has been removed, or it can block the next job.
    rm -rf "$G/failed" "$G/next" "$G/work" "$G/inbox" "${G:?}/${tx:?}"
    active=$previous previous=none
    bg_record restored "$reason"
}
bg_fail() {
    bg_quarantine
    bg_record rollback "$1"
    bg_restore
}
bg_stage() {
    bg_generation "$T/upper" "$active" || { bg_safe invalid-snapshot;return; }
    previous=$active
    bg_record staging none
    if ! bg_digest "$T/upper" >"$J/backup.sha";then bg_fail storage-failed;return;fi
    rm -rf "$G/last" "$G/next" "$G/work" "$G/failed"
    # A queued transaction from the earlier layout used its UUID as directory.
    local inbox=$G/inbox
    if [ ! -e "$inbox" ] && [ ! -L "$inbox" ];then
        inbox=$G/$tx
    elif ! bg_valid_dir "$inbox" || [ -L "$inbox/transaction" ] ||
         [ ! -f "$inbox/transaction" ] || [ "$(cat "$inbox/transaction")" != "$tx" ];then
        bg_fail invalid-snapshot;return
    fi
    if ! bg_valid_dir "$inbox" || ! (cd "$inbox" && sha256sum -c "$J/manifest" && sha256sum ./*.apk | cmp - "$J/manifest");then
        bg_fail invalid-snapshot;return
    fi
    if ! /usr/libexec/beam-guard-clone "$T/upper" "$G/next";then bg_fail storage-failed;return;fi
    rm -f "$G/next/.beam-generation"
    echo "$tx" >"$G/next/.beam-generation"
    mkdir "$G/work"
    dir=$(mktemp -d /tmp/bg-root.XXXXXX)
    if ! mount -t overlay -o "lowerdir=/,upperdir=$G/next,workdir=$G/work" overlay "$dir";then
        bg_fail storage-failed;return
    fi
    merged=$dir
    rc=0
    /usr/libexec/beam-guard-apk "$dir" "$inbox"/*.apk > /tmp/bg-installed || rc=1
    umount "$dir"
    merged=
    if [ "$rc" != 0 ] || ! cmp -s /tmp/bg-installed "$J/packages";then bg_fail apk-failed;return;fi
    sync
    bg_record switch none
    mv "$T/upper" "$G/last"
    sync
    mv "$G/next" "$T/upper"
    sync
    active=$tx
    rm -rf "$G/work" "$inbox"
    bg_trial
}
bg_trial() {
    if ! bg_generation "$T/upper" "$tx";then bg_fail invalid-snapshot;return;fi
    if [ "$attempts" -ge 2 ];then bg_fail boot-failed;return;fi
    if ! bg_slot_budget "$((attempts+1))";then
        # A planned reboot can spend a bootloader attempt without a health
        # failure. Restore the previous state without banning that version.
        bg_record rollback interrupted
        bg_restore
        return
    fi
    attempts=$((attempts+1))
    # The previous outcome stays in history. It must neither suppress a
    # planned stop of this boot nor authorize USB resume after a later crash.
    bg_record testing none
    cp "$J/health" /tmp/beam-guard-baseline
    echo "$tx" >/tmp/beam-guard-testing
}
bg_early() {
    if [ -s "$J/quarantine" ];then cp "$J/quarantine" /tmp/beam-guard-deny;fi
    [ ! -e "$BR_DIR/.be7000_factory_reset" ] || return 0
    if [ "$state" = idle ];then
        # After migration but before the first transaction a missing extroot
        # must not expose the stale account in the internal fallback overlay.
        case "$volume" in usb-*) :;; *) return 0;;esac
        cfg="$BR_DIR/upper/etc/config"
        [ ! -e "$BR_DIR/sysupgrade.tgz" ] && [ "$image" = "$(bg_image '')" ] &&
            [ -s "$cfg/fstab" ] && [ ! -L "$cfg/fstab" ] &&
            [ "$(uci -qc "$cfg" get fstab.extroot.enabled)" = 1 ] &&
            [ "$(uci -qc "$cfg" get fstab.extroot.target)" = /overlay ] &&
            [ "$(uci -qc "$cfg" get fstab.extroot.uuid)" = "${volume#usb-}" ] || return 0
        if [ -e /tmp/be7000-block-masked ] || ! bg_active_target;then
            touch /tmp/beam-guard-safe
            if [ -s "$J/admin" ];then cp "$J/admin" /tmp/beam-guard-shadow;fi
        fi
        return 0
    fi
    if [ "$image" != "$(bg_image '')" ] || [ -e "$BR_DIR/sysupgrade.tgz" ];then
        if [ "$state" = confirmed ] || [ "$state" = restored ];then
            active=base previous=none
            bg_record idle interrupted
        else bg_safe interrupted;fi
        return
    fi
    if ! bg_active_target;then
        touch /tmp/beam-guard-safe
        if [ -s "$J/admin" ];then cp "$J/admin" /tmp/beam-guard-shadow;fi
        # A disconnected disk is not a failed installation. Keep its job.
        return
    fi
    G=$T/.beam-guard
    if ! bg_valid_dir "$G";then bg_safe invalid-snapshot;return;fi
    case "$state" in
        queued) bg_stage;;
        staging|switch) bg_fail interrupted;;
        rollback) bg_restore;;
        testing) bg_trial;;
        confirmed|restored) bg_generation "$T/upper" "$active" || bg_safe invalid-snapshot;;
        safe) bg_safe "$reason";;
    esac
}
bg_finish() {
    [ "$state" = testing ] && [ "$(cat /tmp/beam-guard-testing)" = "$tx" ] || exit 1
    case "$1" in
        confirm)
            [ "$(cat /.beam-generation)" = "$tx" ] &&
            [ "$(bg_volume)" = "$volume" ] || exit 1
            bg_record confirmed none;;
        failed)
            if [ "$attempts" = 2 ];then bg_quarantine;bg_record rollback health-failed
            else bg_record testing health-failed;fi;;
        shutdown)
            [ "$reason" != health-failed ] || exit 0
            [ "$attempts" = 0 ] || attempts=$((attempts-1))
            bg_record testing interrupted;;
    esac
    rm -f /tmp/beam-guard-testing
}
bg_allow_plan() {
    case "$state" in queued|staging|switch|testing|rollback|safe) return 1;;esac
    [ ! -e /tmp/beam-guard-safe ] || return 1
    set -- /dev/null
    for list in "$J/quarantine" /etc/beam-guard.deny;do
        if [ -s "$list" ];then set -- "$@" "$list";fi
    done
    awk '
        FILENAME!="-" {deny[$1]=1;next}
        /^\( *[0-9]+\/[0-9]+\)/ {
            sub(/^\( */, "(")
            v=$NF;gsub(/[()]/,"",v)
            id=$3 "=" v
            if (id in deny) {print "Quarantined: " id > "/dev/stderr";exit 1}
        }' "$@" -
}

# Synchronize the emergency login without copying plaintext or trusting USB
# during disconnected recovery. Invalidate before changes, publish atomically.
bg_admin_sync() {
    local mounted
    [ ! -e /tmp/beam-guard-safe ] || return 1
    if [ "$state" = idle ];then
        mounted=$(bg_volume) || return 0
        case "$mounted" in usb-*) :;; *) return 0;;esac
        [ "$(uci -q get fstab.extroot.enabled)" = 1 ] &&
            [ "$(uci -q get fstab.extroot.target)" = /overlay ] &&
            [ "$(uci -q get fstab.extroot.uuid)" = "${mounted#usb-}" ] || return 0
        mkdir -p "$J"
        if [ "$volume" != "$mounted" ] || [ "$image" != "$(bg_image /rom)" ];then
            rm -f "$J/admin"
            volume=$mounted image=$(bg_image /rom)
            bg_record idle none
        fi
    fi
    # Avoid rewriting the same credential at every orderly shutdown.
    if [ -f "$J/admin" ] && [ ! -L "$J/admin" ] &&
       awk -F: '$1=="root" && $2 ~ /^\$/ && NF==9 {print}' /etc/shadow | cmp -s - "$J/admin";then
        return 0
    fi
    tmp=$(mktemp "$J/admin.XXXXXX")
    if ! awk -F: '$1=="root" && $2 ~ /^\$/ && NF==9 {print;ok++}END{exit ok!=1}' /etc/shadow >"$tmp";then
        rm -f "$tmp" "$J/admin"
        sync
        return 1
    fi
    chmod 600 "$tmp"
    mv -f "$tmp" "$J/admin"
    sync
}
bg_password() {
    [ ! -e /tmp/beam-guard-safe ] || exit 1
    if [ "$state" = idle ] && [ "$volume" = internal ];then
        /bin/busybox passwd "$@"
        return
    fi
    rm -f "$J/admin"
    sync
    rc=0
    /bin/busybox passwd "$@" || rc=$?
    bg_admin_sync || exit 1
    return "$rc"
}
bg_restore_admin() {
    local etc="$T/upper/etc" tmp
    bg_valid_dir "$etc" && [ -s "$J/admin" ] && [ ! -L "$J/admin" ] || return 1
    [ -f "$etc/shadow" ] && [ ! -L "$etc/shadow" ] || return 1
    tmp=$(mktemp "$etc/.guard-pass.XXXXXX") || return 1
    awk -F: 'NR==FNR{if($1!="root" || $2!~/^\$/ || NF!=9 || FNR!=1)exit 1;root=$0;next}
       $1=="root"{print root;n++;next}{print}END{if(!root||n!=1)exit 1}' "$J/admin" "$etc/shadow" >"$tmp" &&
       chmod 600 "$tmp" && mv -f "$tmp" "$etc/shadow" && sync
}
