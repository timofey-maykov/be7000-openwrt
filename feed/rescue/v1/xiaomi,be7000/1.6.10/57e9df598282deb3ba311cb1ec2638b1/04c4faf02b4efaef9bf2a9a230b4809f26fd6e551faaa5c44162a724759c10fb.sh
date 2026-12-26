#!/bin/sh
# Invoked only after approval through the signed 1.6.10 repair index.
set -eu
umask 077
export PATH=/usr/sbin:/usr/bin:/sbin:/bin
bundle_fail() {
    echo "bundle: $1" >&2
    if [ -n "${BEAM_JOB:-}" ] && [ "$(cat "$dir/job-id" 2>/dev/null || :)" = "$BEAM_JOB" ]; then
        printf '%s %s\n' "$BEAM_JOB" "$1" >"$dir/failure"
    fi
    exit 1
}
bundle_radio_guard() {
    [ ! -d /tmp/be7000-5g-split.running ] || bundle_fail busy
    for radio in /tmp/beam-bdf /tmp/beam-bdf24; do
        if [ -e "$radio/state" ]; then
            case "$(cat "$radio/state")" in
                beam|reverted|saved|xiaomi) ;;
                *) bundle_fail busy ;;
            esac
        fi
    done
}
bundle_fetch() {
    : "${release:?}"
    free=$(df -Pk /tmp | awk 'END{print $4}') || exit 1
    [ "$free" -gt "$((4096 + $2 / 1024))" ] || bundle_fail space
    curl -q -fsS --proto '=https' --connect-timeout 5 --max-time 35 --retry 1 --retry-delay 1 --retry-max-time 10 --max-filesize "$2" \
        -o "$1" "https://timofey-maykov.github.io/be7000-openwrt/feed/fixes/$release/$1" || bundle_fail network
    apk --keys-dir "$PWD/keys" --no-network verify "$1" >/dev/null || bundle_fail signature
}
bundle_version() {
    awk -v name="$1" '/^P:/{p=substr($0,3)} /^V:/ && p==name {print substr($0,3);found=1;exit} END{if(!found)print "-"}' /lib/apk/db/installed
}
bundle_meta() {
    apk --keys-dir "$PWD/keys" adbdump "$1" >meta || exit 1
    [ "$(sed -n '/^info:$/,/^[^ ]/s/^  name: //p' meta)" = "$2" ] || exit 1
    [ "$(sed -n '/^info:$/,/^[^ ]/s/^  version: //p' meta)" = "$3" ] || exit 1
}
bundle_load() {
    : "${abi:?}"
    mkdir keys data || exit 1
    cp /etc/apk/keys/beam-1.6.0-local.pem keys/ || exit 1
    file="$1-$2.apk"
    bundle_fetch "$file" 65536 || exit 1
    bundle_meta "$file" "$1" "$2" || exit 1
    apk --keys-dir "$PWD/keys" extract --destination data "$file" >/dev/null || exit 1
    [ -f data/plan ] && [ ! -L data/plan ] && [ "$(wc -c <data/plan)" -le 8192 ] || exit 1
    [ "$(head -1 data/plan)" = "beam-plan-v1 xiaomi,be7000 $release $abi $1 $2 $3" ] || exit 1
    [ "$(tail -c 1 data/plan | wc -l)" -eq 1 ] || exit 1
    tail -n +2 data/plan >plan || exit 1
    awk 'NF!=5 || $1!~/^[a-z0-9][a-z0-9+._-]*$/ || length($1)>80 || seen[$1]++ ||
         $1~/^(kernel|base-files|busybox|libc|apk|apk-mbedtls|procd|beam-fixes|beam-remote|luci-app-beam-remote)$/ ||
         ($2!="-" && $2!~/^[0-9][a-zA-Z0-9._+~-]*$/) || $3!~/^[0-9][a-zA-Z0-9._+~-]*$/ ||
         length($2)>80 || length($3)>80 || length($4)!=64 || $4~/[^a-f0-9]/ ||
         ($2=="-" ? $5!="-" : (length($5)!=64 || $5~/[^a-f0-9]/)) {bad=1}
         END{exit(bad || NR<1 || NR>12)}' plan || exit 1
    while read -r pkg old new digest back; do
        case "$pkg" in kmod-*) [ "$3" = 1 ] || exit 1;; esac
        if [ "$old" != - ]; then [ "$(apk version -t "$old" "$new")" = '<' ] || exit 1; fi
        installed_version=$(bundle_version "$pkg") || exit 1
        if [ "$installed_version" != "$old" ] || broken_packages | grep -Fxq "$pkg"; then
            touch skip
        fi
    done <plan
}
bundle_check() (
    set -eu
    : "${dir:?}"
    work=$(mktemp -d "$dir/manifest.XXXXXX") || exit 1
    trap 'rm -rf "$work"' EXIT
    cd "$work" || exit 1
    bundle_load "$@" || exit 1
    if [ -f skip ]; then echo skip; else
        awk '{printf "%s%s %s -> %s", NR==1?"":", ",$1,$2,$3}' plan
    fi
)
bundle_apk() {
    apk --no-network --repositories-file /dev/null "$@"
}
bundle_payload() {
    file="$3.apk"
    bundle_fetch "$file" 16777216 || exit 1
    echo "$3  $file" | sha256sum -c - || bundle_fail signature
    bundle_meta "$file" "$1" "$2" || exit 1
    size=$(awk '/^  installed-size: /{print $2;exit}' meta)
    case "$size" in ''|*[!0-9]*) exit 1;; esac
    required=$((required + size / 1024 + 64))
}
bundle_versions() {
    while read -r pkg old new digest back; do
        [ "$1" = new ] || new=$old
        [ "$(bundle_version "$pkg")" = "$new" ] || return 1
    done <plan
}
bundle_undo_plan() {
    # A failed hook is reflected in the exit status even during simulation.
    rc=0
    bundle_apk "$@" >undo 2>errors || rc=$?
    [ ! -s errors ] && [ "$rc" -le 1 ] || return 1
    if [ "$rc" -eq 1 ]; then grep -Eq '^[1-9][0-9]* errors?; ' undo || return 1; fi
    awk 'NR==FNR {want[$1]=$2;next}
         /^\(/ {
             if (!want[$3]) bad=1
             else if (want[$3]=="-") {if($2!="Purging") bad=1}
             else if (($2!="Downgrading" && $2!="Reinstalling") ||
                      ($NF!=want[$3] ")" && $NF!="(" want[$3] ")")) bad=1
             next
         }
         /^(OK: |[0-9]+ errors?; )/ {next}
         {bad=1} END{exit bad}' plan undo
}
bundle_restore() {
    set --
    while read -r pkg old new digest back; do
        if [ "$old" != - ]; then set -- "$@" "./$back.apk"; fi
    done <plan
    if [ "$#" -gt 0 ]; then
        bundle_undo_plan add --simulate "$@" || return 1
        awk '/^\(/ && $2!="Downgrading" && $2!="Reinstalling" {exit 1}' undo || return 1
        bundle_apk add "$@" || return 1
    fi
    set --
    while read -r pkg old new digest back; do
        if [ "$old" = - ] && [ "$(bundle_version "$pkg")" != - ]; then set -- "$@" "$pkg"; fi
    done <plan
    if [ "$#" -gt 0 ]; then
        bundle_undo_plan del --simulate "$@" || return 1
        awk 'NR==FNR{if($2=="-") allowed[$1]=1;next} /^\(/ && ($2!="Purging" || !allowed[$3]) {exit 1}' plan undo || return 1
        bundle_apk del "$@" || return 1
    fi
    bundle_versions old || return 1
    cp -p world /etc/apk/world.beam-next && mv /etc/apk/world.beam-next /etc/apk/world || return 1
    tar -C / -xzf config.tgz || return 1
    [ -z "$(broken_packages)" ]
}
stop() { echo "STOP $*" >&2; exit 1; }
digest() { sha256sum "$1" | cut -d' ' -f1; }
safe() {
    [ -f "$1" ] && [ ! -L "$1" ] && [ "$(readlink -f "$1")" = "$1" ] &&
    awk -v p="$1" '$5==p {bad=1} END{exit (!NR || bad)}' /proc/self/mountinfo ||
        stop "unsafe or mounted $1"
}
preflight() {
    [ -s "$db" ] && [ -s /etc/apk/world ] || stop database
    awk '/^P:/{n++} /^P:beam-maintenance-1610$/ || /^f:.*[fsx]/ {bad=1}
        END{exit (!n || bad)}' "$db" || stop 'installed or broken package'
    awk '/^beam-maintenance-1610([@=<>~]|$)/{exit 1}' /etc/apk/world || stop world
    for f in /usr/share/"$pkg" /etc/init.d/"$pkg" /etc/rc.d/S12"$pkg"; do
        [ ! -e "$f" ] && [ ! -L "$f" ] || stop "package residue $f"
    done
    [ ! -d /tmp/be7000-5g-split.running ] &&
    [ "$(cat /tmp/beam-fixes/job 2>/dev/null || :)" != busy ] || stop busy
    pending=''
    while read -r path rom known legacy1 legacy2; do
        safe "$path"
        [ "$(digest "/rom$path")" = "$rom" ] || stop "ROM $path"
        sum=$(digest "$path")
        case "$sum" in
            "$rom") echo "original $path";;
            "$legacy1"|"$legacy2") echo "compatible legacy copy $path";;
            "$known") echo "known maintenance copy $path"; pending="$pending $path";;
            *) stop "custom $path $sum";;
        esac
    done <<FILES
$store 3754165eb7e029fa088f0e070b663970ca4fcb462703204a65bdae97ab27a456 7a942103450ff03a1a62b1388250ee5908f82cd897b5dc69def66262bc660339 c7a8671358b0095defd5f1436585f31f32d40489c948dd4e2465123ad6d80da3 8377ba0af67c3329556290d46eaae12822696930a778018899b7abd6159fe03a
$view 6828a971e7c6a2252258e467d6ac0e5c4f00d9bb2552e9f5a817f28dae6d62f5 f7ff857be964b03858e57393adc34bc2085959729e6a6f96e371b4e676c9e117 f7ffac2ee5abefd3ab5d3ad7484829cbd659cbe13a370f263d8d69af60538ae4 abd3b66ad04c918023cf3b2c3c64bcbf4f773055cfdacb6585ed6322b136d2e1
FILES
}
replace() (
    temp=$(mktemp "$1.XXXXXX") || exit 1
    trap 'rm -f "$temp"' EXIT
    cp -p "$2" "$temp" && cmp -s "$temp" "$2" && safe "$1" &&
        cmp -s "$1" "$3" && mv -f "$temp" "$1"
)
store_undo() {
    local file
    for file in $changed; do
        replace "$file" "$backup/${file##*/}" "/rom$file" || echo "Check $file and $backup" >&2
    done
}
store_prepare() {
    local pkg db store view path rom known legacy1 legacy2 sum pending band expected file
    [ "$(id -u)" = 0 ] || stop root
    [ "$(cat /tmp/sysinfo/board_name)" = xiaomi,be7000 ] &&
    [ "$(uname -r)" = 7.3.10 ] &&
    cmp -s /etc/be7000-release /rom/etc/be7000-release &&
    grep -qx 'VERSION=1\.6\.10' /rom/etc/be7000-release &&
    grep -qx 'KERNEL=57e9df598282deb3ba311cb1ec2638b1' /rom/etc/be7000-release || stop firmware
    pkg=beam-maintenance-1610
    db=/lib/apk/db/installed
    store=/usr/libexec/beam-store
    view=/www/luci-static/resources/view/beam-store.js
    preflight
    for band in beam-bdf beam-bdf24; do
        if [ -f "/tmp/$band/state" ]; then
            case "$(cat "/tmp/$band/state")" in
                xiaomi|saved) echo "$band active";;
                beam|reverted) :;;
                *) stop "profile busy $band";;
            esac
        fi
    done
    [ -n "$pending" ] || { echo 'No orphan store files'; return 0; }
    [ "$1" = restore ] || { echo 'Eligible for restore'; return 0; }
    [ "$(readlink -f /root)" = /root ] || stop backup
    backup=$(mktemp -d /root/beam-store-backup.XXXXXX)
    echo "Backup $backup"
    for file in $pending; do
        cp -p "$file" "$backup/${file##*/}"
        cmp -s "$file" "$backup/${file##*/}" || stop backup
    done
    # Revalidate after copying. Only the same known set may be replaced.
    expected=$pending
    preflight
    [ "$pending" = "$expected" ] || stop changed
    for file in $pending; do
        replace "$file" "/rom$file" "$backup/${file##*/}" || stop "replace $file"
        changed="$file $changed"
        cmp -s "$file" "/rom$file" || stop "verify $file"
    done
}

bundle_apply() (
    set -eu
    : "${dir:?}"
    umask 077
    exec 7>"$dir/bundle.lock"
    flock -n 7 || bundle_fail busy
    work=$(mktemp -d "$dir/transaction.XXXXXX") || exit 1
    cd "$work" || exit 1
    changed=''
    trap 'rc=$?
        if [ "$rc" -ne 0 ] && [ ! -f active ]; then store_undo; fi
        if [ ! -f active ]; then rm -rf "$work"; else echo "Backup retained: $work" >&2; fi' EXIT
    bundle_load "$1" "$2" "$3" || exit 1
    [ ! -e skip ] || bundle_fail changed
    [ -z "$(broken_packages)" ] || bundle_fail apk
    [ "$1" = "$expected_name" ] && [ "$2:$3" = "$revision:0" ] || exit 1
    [ "$(sha256sum data/plan | cut -d' ' -f1)" = "$expected_plan" ] || exit 1
    {
        mkdir -p -m 700 /tmp/beam-bdf /tmp/beam-bdf24 || bundle_fail busy
        for radio in /tmp/beam-bdf /tmp/beam-bdf24; do
            [ ! -L "$radio" ] && [ ! -L "$radio/lock" ] &&
                ls -nd "$radio" | grep -Eq '^drwx------ +[0-9]+ +0 ' || bundle_fail unsafe
        done
        exec 5>/tmp/beam-bdf/lock 6>/tmp/beam-bdf24/lock
        flock -n 5 && flock -n 6 || bundle_fail busy
    }
    bundle_radio_guard
    required=2048
    set --
    while read -r pkg old new digest back; do
        bundle_payload "$pkg" "$new" "$digest" || exit 1
        if [ "$old" != - ]; then bundle_payload "$pkg" "$old" "$back" || exit 1; fi
        set -- "$@" "./$digest.apk"
    done <plan
    [ "$(df -Pk / | awk 'END{print $4}')" -gt "$required" ] || bundle_fail space
    cp -p /etc/apk/world world || exit 1
    tar -C / -czf config.tgz etc/config || exit 1
    bundle_apk add --simulate "$@" >changes || bundle_fail conflict
    awk 'NR==FNR {want[$1]=$3;was[$1]=$2;n++;next}
         /^\(/ {if(!want[$3] || $NF!=want[$3] ")" && $NF!="(" want[$3] ")" ||
         $2!=(was[$3]=="-"?"Installing":"Upgrading")) bad=1;delete want[$3];n--}
         END{exit (bad || n!=0)}' plan changes || bundle_fail conflict
    bundle_versions old || exit 1
    cmp -s world /etc/apk/world || exit 1
    bundle_radio_guard
    guarded=0
    if [ "$release" = 1.6.8 ] && grep -q '^kmod-ath12k ' plan; then
        [ "$(wc -l <plan)" -eq 1 ] || exit 1
        read -r _driver previous target digest backup <plan
        [ "$previous" != - ] || exit 1
        sh /etc/init.d/beam-ath-trial arm "$previous" "$target" "$backup" || exit 1
        guarded=1
    fi
    if [ "$expected_name" = bundle-maintenance ]; then
        store_prepare restore
    fi
    touch active || exit 1
    if bundle_apk add "$@" && bundle_versions new && [ -z "$(broken_packages)" ]; then
        # Drop the local APK checksum pins. Only new primary packages enter world.
        cp -p world world.next
        awk 'NR==1 && $2=="-"{print $1}' plan >>world.next
        cp -p world.next /etc/apk/world.beam-next
        mv /etc/apk/world.beam-next /etc/apk/world
        rm active
    else
        if bundle_restore; then
            [ "$guarded" = 0 ] || sh /etc/init.d/beam-ath-trial cancel
            rm active
            echo "Rolled back" >&2
            bundle_fail repair
        fi
        bundle_fail rollback
    fi
)
dir=/tmp/beam-fixes
mkdir -p "$dir"
identity() {
    [ "$(cat /tmp/sysinfo/board_name)" = xiaomi,be7000 ]
    release=$(sed -n 's/^VERSION=v\{0,1\}//p' /etc/be7000-release)
    abi=$(sed -n 's/^KERNEL=//p' /etc/be7000-release)
    printf '%s\n' "$release" | grep -Eq '^[0-9]+\.[0-9]+\.[0-9]+(-[a-zA-Z0-9.-]+)?$'
    [ "${#abi}" = 32 ]
    case "$abi" in *[!0-9a-f]*) exit 1;; esac
}
broken_packages() {
    awk '/^P:/ {p=substr($0,3)} /^f:.*[fsx]/ && p ~ /^[a-zA-Z0-9_+.-]+$/ {print p}' /lib/apk/db/installed
}
identity
[ "$release:$abi" = 1.6.10:57e9df598282deb3ba311cb1ec2638b1 ]
[ "$(uname -r)" = 7.3.10 ]
[ ! -e /tmp/be7000-5g-split.running ]
[ "$(cat "$dir/job" 2>/dev/null || :)" != busy ]
revision=1.0-r7
target_version=1.6.10-r7
case "$(bundle_version beam-maintenance-1610)" in
    -) expected_name=bundle-maintenance; expected_plan=ad5e8ab2434d64bdef08701b429da619063967b0483ef7936907ba436609c485 ;;
    1.6.10-r1) expected_name=bundle-maintenance-r1; expected_plan=818e5706f976bbec0837ae440e94618ae5cf1a50da9fd160c37252a66d5e3d7f ;;
    1.6.10-r3) expected_name=bundle-maintenance-r3; expected_plan=4b7763cb3a7171e0e66c52be6c50129e412102ac6fffbffb12d89a9933fbb9cf ;;
    1.6.10-r4) expected_name=bundle-maintenance-r4; expected_plan=7463fb96bf7a08eea9ef823d4a15cf8e61f0bdbda137c90fc01d0599ffef40d2 ;;
    1.6.10-r5) expected_name=bundle-maintenance-r5; expected_plan=aab6c5cdeacfe8521e9ed8bd2e6dc2f0b6a6027528db5d6c756dce338f7653d2 ;;
    1.6.10-r6) expected_name=bundle-maintenance-r6; expected_plan=38e18039d2edaa16fa6285cb00b6cee7afe304881075fca55ea2b296a8bf9630 ;;
    1.6.10-r2) expected_name=bundle-maintenance-up; expected_plan=0b511fde1e2f398bef5710f8a284702fccc0c1eb16d47e6de1c85acfbe741a8b ;;
    1.6.10-r7) exec /usr/sbin/beam-fixes check ;;
    *) exit 1 ;;
esac
# Old rescue clients keep stdout open on events. Replace the report atomically
# so their final status write cannot overwrite the sanitized reason.
report_result() (
    set -eu
    cd /tmp/beam-rescue
    [ -f events ] && [ ! -L events ] && [ -f private.log ] && [ ! -L private.log ] || exit 0
    out=$(mktemp ./report.XXXXXX)
    trap 'rm -f "$out"' EXIT
    cat events >"$out"
    awk '
      {sub(/^[[:space:]]*[*][[:space:]]+/, "")}
      /^maintenance: (unsafe|invalid|conflict|mount|restore|custom|checksum) / && NF==3 &&
        $3 ~ /^\/(rom\/)?(etc\/apk\/(arch|repositories[.]d\/beam-compat[.]list)|usr\/sbin\/beam-(fixes|rescue)|usr\/libexec\/beam-store|usr\/share\/beam-rescue\/(installed[.]sha256|dashboard-repair[.]sh|clean\/usr\/sbin\/beam-fixes)|etc\/init[.]d\/be7000-romsync|www\/luci-static\/resources\/view\/beam-store[.]js)$/ {
            if (++n<=4) print "maintenance", $2, $3
        }
      /^maintenance: (failed|skipped) compat$/ {print "compat", $2}
      /^maintenance: checksum \/usr\/share\/beam-maintenance-1610\// {print "maintenance payload-checksum"}
      /^Rolled back$/ {print "rollback ok"}
      /^bundle: (rollback|network|space|signature|conflict|busy|changed|apk|repair)$/ {print "bundle", $2}
      /^known maintenance copy / {if (!known++) print "store recognized"}
      /^STOP / {print "store stopped"}
    ' private.log >>"$out"
    if [ "$1" = 0 ]; then echo "verified refresh"; else echo repair; fi >>"$out"
    mv -f "$out" events
)
trap 'status=$?; report_result "$status" || :; exit "$status"' EXIT

bundle_apply "$expected_name" "$revision" 0
[ "$(bundle_version beam-maintenance-1610)" = "$target_version" ]
(cd / && sha256sum -c /usr/share/beam-rescue/installed.sha256)
[ /usr/sbin/beam-fixes -ef /usr/share/beam-maintenance-1610/beam-fixes ]
[ /usr/sbin/beam-rescue -ef /usr/share/beam-maintenance-1610/beam-rescue ]
rm -f "$dir/job" "$dir/job-id" "$dir/failure"
/usr/sbin/beam-fixes check
