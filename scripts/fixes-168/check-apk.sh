#!/bin/sh
set -eu
# Test only in a disposable rootfs. Never replace curl on real hardware.
[ -f /.dockerenv ] || { [ -f /vmtest ] && grep -q "qemu\|dummy-virt" /proc/device-tree/compatible; } || exit 1
mkdir -p /tmp/sysinfo /tmp/bin /tmp/lock
echo xiaomi,be7000 >/tmp/sysinfo/board_name
ap(){ apk --no-network --repositories-file /dev/null "$@"; }
cd /
[ -e /etc/config/network ] || echo "config interface test" >/etc/config/network
cp /etc/config/luci /tmp/oldluci
sha256sum /etc/config/luci /etc/config/network >/tmp/stock
cat >/tmp/bin/curl <<'CURL'
#!/bin/sh
set -eu
while [ $# -gt 0 ]; do
 case "$1" in -o) shift; out=$1;; https:*) src=${1##*/};; esac; shift
done
case "$src" in socat*) cp /stage/"$src" "$out";; fixes-v1.txt) cp /stage/fixes-v1.txt "$out";; *) cp "/stage/next/$src" "$out";; esac
CURL
chmod +x /tmp/bin/curl
export PATH=/tmp/bin:$PATH
waitjob(){
 for i in $(seq 1 90);do
  case "$(cat /tmp/beam-fixes/job)" in
   ok) return 0;;
   busy) sleep 1;;
   *) cat /tmp/beam-fixes/install.log;return 1;;
  esac
 done
 return 1
}
if [ -e /vmtest ];then
 cp /tmp/bin/curl /usr/bin/curl
 /etc/init.d/rpcd restart;sleep 2
fi
mkdir -p /tmp/etc
mv /etc/apk/repositories.d /tmp/repo
mkdir /etc/apk/repositories.d
echo /stage/next/packages.adb >/etc/apk/repositories.d/test.list
apk update
flags(){ awk '/^P:/{p=$0} /^f:.*[a-z]/{print p,$0}' /lib/apk/db/installed; }
case "$1" in
partial)
echo /stage/old/packages.adb >/etc/apk/repositories.d/test.list
apk update
apk add beam-fixes luci-app-vantage luci-i18n-vantage-ru
f=/usr/libexec/be7000-addons
cp "$f" /tmp/orig
echo '# test' >> "$f"
apk add be7000-addons-fix && exit 1
cp /tmp/orig "$f"
flags
apk add be7000-mlo-fix && exit 1
beam-fixes check
beam-fixes component-install && exit 1
if [ -e /vmtest ];then
 /etc/init.d/rpcd restart;sleep 2
 ubus call be7000-addons status '{"id":"vantage"}'
fi
echo /stage/next/packages.adb >/etc/apk/repositories.d/test.list
apk update
apk add --simulate --upgrade be7000-addons-fix || :
pm(){ /usr/libexec/package-manager-call "$@" >/tmp/result;cat /tmp/result;test "$(jsonfilter -i /tmp/result -e '@.code')" = 0; }
pm update
pm install beam-repair-168
[ -z "$(flags)" ]
if [ -e /vmtest ];then
 sleep 3
 ubus call beam-profile installFix '{"name":"beam-fixes","version":"1.6.8-r7"}' |grep true
else beam-fixes start beam-fixes 1.6.8-r7;fi
waitjob
if [ -e /vmtest ];then sleep 3; ubus call beam-profile installFix '{"name":"be7000-mlo-fix","version":"1.6.8-r3"}' |grep true;waitjob;else beam-fixes install be7000-mlo-fix 1.6.8-r3;fi
;;
fresh)
apk add beam-fixes be7000-addons-fix
sleep 3
ubus call be7000-addons status '{"id":"vantage"}'|grep '"installed": ""'
ubus call beam-profile installFix '{"name":"be7000-mlo-fix","version":"1.6.8-r3"}' |grep true
waitjob
[ -z "$(flags)" ]
beam-fixes check
grep -q 'be7000-addons-fix@1.6.8-r12' /tmp/beam-fixes/applied
cmp /usr/sbin/be7000-5g-split /usr/share/be7000-mlo-fix/split.new
cmp /www/luci-static/resources/be7000-wifi5g/panel.js /usr/share/be7000-mlo-fix/panel.new
if [ -e /vmtest ];then
 sleep 3
 ubus call be7000-addons install '{"id":"vantage"}' |grep true
 for i in $(seq 1 60);do grep -q '=== done' /tmp/be7000-addons.log && break;sleep 1;done
 cat /tmp/be7000-addons.log
 grep -q '=== done' /tmp/be7000-addons.log
 sleep 2
 ubus call beam-profile status |grep '"fixBroken": ""'
 ubus call beam-profile installFix '{"name":"remote-component","version":"1.0-r1"}' |grep true
 waitjob
else
 beam-fixes component-install
fi
/usr/libexec/be7000-addons status vantage |grep '"panel":true'
test "$(beam-remote status|jsonfilter -e '@.status')" = disabled
test "$(beam-remote status|jsonfilter -e '@.active_sessions')" = 0
for f in enabled allow_ssh allow_luci;do test "$(uci get beam-remote.settings.$f)" = 0;done
test "$(uci get beam-remote.settings.require_confirm)" = 1
[ -z "$(flags)" ]
apk fix --simulate
sed "/option ru /d" /etc/config/luci >/tmp/without-lang;cmp /tmp/without-lang /tmp/oldluci;grep network /tmp/stock |sha256sum -c -
echo SUCCESS
;;
*) exit 2;;
esac
[ -z "$(flags)" ]
beam-fixes check
grep -q 'be7000-addons-fix@1.6.8-r12' /tmp/beam-fixes/applied
cmp /usr/sbin/be7000-5g-split /usr/share/be7000-mlo-fix/split.new
cmp /www/luci-static/resources/be7000-wifi5g/panel.js /usr/share/be7000-mlo-fix/panel.new
if [ -e /vmtest ];then
 sleep 3
 if [ "$1" = partial ];then
 ubus call be7000-addons status '{"id":"vantage"}' |tee /tmp/vt
 grep -q '"panel": true' /tmp/vt
 fi
 ubus call be7000-addons install '{"id":"vantage"}' |grep true
 for i in $(seq 1 60);do grep -q '=== done' /tmp/be7000-addons.log && break;sleep 1;done
 cat /tmp/be7000-addons.log
 grep -q '=== done' /tmp/be7000-addons.log
 sleep 2
 ubus call beam-profile status |grep '"fixBroken": ""'
 ubus call beam-profile installFix '{"name":"remote-component","version":"1.0-r1"}' |grep true
 waitjob
else
 beam-fixes component-install
fi
/usr/libexec/be7000-addons status vantage |grep '"panel":true'
test "$(beam-remote status|jsonfilter -e '@.status')" = disabled
test "$(beam-remote status|jsonfilter -e '@.active_sessions')" = 0
for f in enabled allow_ssh allow_luci;do test "$(uci get beam-remote.settings.$f)" = 0;done
test "$(uci get beam-remote.settings.require_confirm)" = 1
[ -z "$(flags)" ]
apk fix --simulate
sed "/option ru /d" /etc/config/luci >/tmp/without-lang;cmp /tmp/without-lang /tmp/oldluci;grep network /tmp/stock |sha256sum -c -
echo SUCCESS
