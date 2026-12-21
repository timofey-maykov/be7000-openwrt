#!/bin/sh
set -eu
umask 077
home=/usr/share/beam-rescue
cd /
(cd "$home/clean" && sha256sum -c ../installed.sha256)
backup=$(mktemp -d /etc/beam-manager-backup.XXXXXX)
files='usr/sbin/beam-fixes usr/share/beam-fixes/mlo-compat'
for p in $files;do
 [ ! -L "$p" ] || exit 1
 [ ! -e "$p" ] || { [ -f "$p" ] && cp -p "$p" "$backup/${p##*/}"; }
done
replaced=''
restore(){
 rc=$?
 trap - EXIT HUP INT TERM
 for p in $replaced;do
   old=$backup/${p##*/}
   if [ -f "$old" ];then cp -p "$old" "$p.tmp.$$" && mv -f "$p.tmp.$$" "$p" || echo "Restore failed: $backup";else rm -f "$p";fi
 done
 rm -f usr/sbin/beam-fixes.tmp.$$ usr/share/beam-fixes/mlo-compat.tmp.$$
 exit "$rc"
}
trap restore EXIT
trap 'exit 1' HUP INT TERM
for p in $files;do
 cp -p "$home/clean/$p" "$p.tmp.$$"
 replaced="$p $replaced"
 mv -f "$p.tmp.$$" "$p"
done
sha256sum -c "$home/installed.sha256"
beam-fixes broken >/dev/null
replaced=''
