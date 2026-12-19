#!/bin/sh
# Disposable Alpine container with GNU patch. Mount this directory at /src, the signed input
# repository at /in, its public keys at /keys and an empty output directory at /out.
set -eu
key=${SIGN_KEY:?}
mkdir /w
cd /in
sha256sum -c - <<'HASH'
85d30e85fd419e75dd7b9880683cbf3abb9edd4c386fcf3638f0c0ab15dc829e  beam-fixes-1.6.8-r4.apk
24c86e1876e80f4cb19d6b331e2bfe6da4e403a5a1319c327ee2dfff37d92288  be7000-addons-fix-1.6.8-r9.apk
HASH
cd /w
mkdir manager addon
apk --keys-dir /keys extract /in/beam-fixes-1.6.8-r4.apk --destination manager
apk --keys-dir /keys extract /in/be7000-addons-fix-1.6.8-r9.apk --destination addon
view=addon/www/luci-static/resources/view
mv "$view/beam-profile-r7.js" "$view/beam-profile-r10.js"
(cd manager; patch -p1 </src/manager.patch)
(cd addon; patch -p1 </src/addon.patch)
(cd manager; patch -p1 </src/manager-recovery.patch)
(cd addon; patch -p1 </src/addon-recovery.patch)
mv "$view/beam-profile-r10.js" "$view/beam-profile-r11.js"
chmod 755 addon/usr/libexec/beam-fixes-transition
mkdir /tmp/hooks
cd /tmp/hooks
for mode in pre-upgrade pre-install;do
cat >"$mode" <<'EOF'
#!/bin/sh
set -eu
grep -qx VERSION=1.6.8 /etc/be7000-release
grep -qx KERNEL=633d07812d0a02b6c9911f82074f5e29 /etc/be7000-release
[ "$(cat /tmp/sysinfo/board_name)" = xiaomi,be7000 ]
cd /
EOF
if [ "$mode" = pre-install ];then
 echo "sha256sum -c - <<'HASH'" >>"$mode"
 (cd /w/manager/usr/share/beam-fixes/old && sha256sum $(cat ../list)) >>"$mode"
 echo HASH >>"$mode"
else
cat >>"$mode" <<'EOF'
src=/usr/share/beam-fixes
while read -r f; do
 [ ! -L "/$f" ] && cmp -s "$src/new/$f" "/$f" || exit 1
done <"$src/list"
EOF
fi
done
for action in post-install post-upgrade pre-deinstall;do
 { echo '#!/bin/sh'; echo 'set -eu'; echo "action=$action"; cat <<'HOOK'
src=/usr/share/beam-fixes
to=new
if [ "$action" = pre-deinstall ];then
 [ "$(cat /tmp/beam-fixes/job 2>/dev/null || :)" != busy ]
 to=old
 for f in $(cat "$src/list");do cmp -s "$src/new/$f" "/$f";done
 if [ -d /var/run/ubus ];then /etc/init.d/beam-fixes stop; /etc/init.d/beam-fixes disable;fi
fi
for f in $(cat "$src/list");do
 tmp=$(mktemp "/$f.XXXXXX")
 cp "$src/$to/$f" "$tmp"
 if [ "$f" = usr/sbin/beam-profile ]; then chmod 755 "$tmp"; else chmod 644 "$tmp"; fi
 mv "$tmp" "/$f"
done
if [ -d /var/run/ubus ];then
 if [ "$to" = new ]; then
  /etc/init.d/beam-fixes enable
  if [ "$action" = post-install ];then /etc/init.d/beam-fixes start;else /etc/init.d/beam-fixes restart;fi
 fi
 if [ -s /etc/beam-profile-key ];then /etc/init.d/beam-profile restart;fi
 /etc/init.d/rpcd reload
fi
HOOK
 } >"$action"
done

cp -R /w/manager /tmp/manager; chown -R 0:0 /tmp/manager
apk mkpkg --sign-key "$key" -F /tmp/manager -o /out/beam-fixes-1.6.8-r6.apk -I name:beam-fixes -I version:1.6.8-r6 -I arch:aarch64_cortex-a73 -I 'description:Beam WRT 1.6.8 fix manager with signed self updates from LuCI' -s pre-install:pre-install -s post-install:post-install -s pre-upgrade:pre-upgrade -s post-upgrade:post-upgrade -s pre-deinstall:pre-deinstall
cd /w
for mode in pre-install post-install pre-deinstall; do sed "s/^mode=pre-install$/mode=$mode/" /src/addon-hook >"$mode"; done
cp -R addon /tmp/addon;chown -R 0:0 /tmp/addon
apk mkpkg --sign-key "$key" -F /tmp/addon -o /out/be7000-addons-fix-1.6.8-r11.apk -I name:be7000-addons-fix -I version:1.6.8-r11 -I arch:aarch64_cortex-a73 -I 'description:Beam WRT 1.6.8 only - LuCI add-on buttons and Vantage dashboard installer and opt-in Beam Recovery and automatic LuCI refresh and Plex and Jellyfin templates and Arrakis and fix manager upgrade from LuCI' -I url:https://beamwrt.cc/ -s pre-install:pre-install -s post-install:post-install -s pre-upgrade:pre-install -s post-upgrade:post-install -s pre-deinstall:pre-deinstall
mkdir /tmp/empty
apk mkpkg --sign-key "$key" -F /tmp/empty -o /out/beam-repair-r9-1.6.8-r1.apk -I name:beam-repair-r9 -I version:1.6.8-r1 -I arch:aarch64_cortex-a73 -I 'description:Optional repair for failed be7000-addons-fix r9 on Xiaomi BE7000 Beam WRT 1.6.8 only. Refresh LuCI after installation.' -I 'depends:be7000-addons-fix>=1.6.8-r10' -I url:https://beamwrt.cc/
