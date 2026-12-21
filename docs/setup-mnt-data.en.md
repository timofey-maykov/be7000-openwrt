# Persistent data on the overlay partition

The single-slot layout leaves the 28 MiB "overlay" partition unused. Stock keeps its settings in a UBI volume named cfg spanning that partition, and once those leftovers are gone the space sits idle. This feature turns it into a data disk: a UBI volume named data, mounted at /mnt/data on every boot, reachable from /root/data, and kept out of the firmware's way so a sysupgrade reinstalls the system without touching the data.

Two pieces do the work. `/etc/init.d/be7000-spacedata` runs at S14 and mounts the volume each boot, staying silent when there is nothing to do. `scripts/setup-mnt-data.sh` runs once by hand, formats the partition, and installs the init script.

## What setup writes to the flash

The installer drives the standard UBI chain on the overlay partition, in this order:

```sh
ubiformat /dev/mtdN -y -q
ubiattach -m N -d 2
ubimkvol /dev/ubi2 -m -N data
```

The partition then appears as ubi2 with a single dynamic volume, `/dev/ubi2_0`, formatted as UBI and mounted ubifs at /mnt/data. The erase happens only when the partition is blank; a partition that already carries the data volume is adopted as found.

A blank check reads the whole partition and counts 0xFF bytes: a short or failed read means the state is unknown, and unknown is never treated as blank.

## Before running it

Probe the running system instead of assuming the layout:

```sh
grep overlay /proc/mtd
cat /etc/config/fstab
ls /sys/class/ubi
uci get bigoverlay.main.enabled
```

Setup refuses to run in several situations, each with its reason printed:

- a dual-slot partition table, or any trace of the concatenated slot storage (`be7000_concat` in /proc/mtd): that layout also assigns overlay flash to slot storage
- bigoverlay enabled (`bigoverlay.main.enabled=1`): its boot path would take the partition back on the next reboot and clobber the data volume. Turn it off first (`uci set bigoverlay.main.enabled='0'; uci commit bigoverlay`) and reboot before running apply
- an `fstab.bigoverlay` entry that is not disabled: fstools mounts an fstab entry unless its `enabled` option is `0`, so the entry `40_bigoverlay` writes counts even without that option and whatever `bigoverlay.main` says. With the kernel attaching the partition itself, that entry would mount it as /overlay instead of /mnt/data. Remove it (`uci delete fstab.bigoverlay; uci commit fstab`) or set `enabled=0`
- a partition that still carries the stock settings volume cfg: erasing stock data is the reclaim script's job, run [reclaim-overlay-space](reclaim-overlay-space.en.md) first
- a partition holding anything else that is not a mountable UBI image: the same way, reclaim it first
- a partition already mounted raw (/dev/mtdN, /dev/mtdblockN): it is in use
- /mnt/data already mounted from another filesystem: setup never mounts over an existing mount it does not own

## Running the installer

Both tools are in the image: `/usr/sbin/be7000-spacedata` and `/usr/sbin/setup-mnt-data.sh`. The installer reads the init script from its own directory, so the two stay together:

```sh
ssh root@192.168.31.1
setup-mnt-data.sh check
setup-mnt-data.sh apply
```

On an older firmware without them, copy the pair, then run them over SSH:

```sh
scp scripts/be7000-spacedata scripts/setup-mnt-data.sh root@192.168.31.1:/tmp/
ssh root@192.168.31.1 'sh /tmp/setup-mnt-data.sh check'
ssh root@192.168.31.1 'sh /tmp/setup-mnt-data.sh apply'
```

`check` reports the partition and what apply would do, and exits nonzero when nothing is installed yet. `apply` requires root, takes a lock in /tmp so two runs cannot interleave, formats and mounts the volume, installs the init script, enables it as `S14be7000-spacedata`, creates the /root/data symlink, and appends two keep lines to `/etc/sysupgrade.conf`:

```text
/etc/init.d/be7000-spacedata
/root/data
```

Those two lines are the only persistence mechanism. The volume's contents live in the overlay partition's flash, which no firmware reinstall formats, so the data directory itself needs no backup in sysupgrade.conf. In fact keeping `/mnt/data` there would be wrong: sysupgrade would archive the volume's files and restore them underneath the mount, wasting space on rootfs_data. An apply on a system where an older install left a `/mnt/data` keep line removes it.

An interrupted apply rolls back on exit, and only what this run created: an apply that fails on a system with a working install leaves that install alone. The init script is written to a staging file and compared against the source before it replaces the installed copy, so a failed or interrupted write leaves the working script in place.

## After a reboot

Nothing needs attention. The boot chain attaches and mounts the volume when needed, and `grep /mnt/data /proc/mounts` should show `/dev/ubi2_0`. The service also answers two questions on demand:

```sh
service be7000-spacedata check
service be7000-spacedata start
```

`check` prints the partition, the volumes found on it, the usable sizes of the data volume and of rootfs_data, the free erase blocks on `ubi0`, and the mount state, exiting nonzero with a reason whenever something is missing. `start` mounts the volume if it is not mounted yet, stays a no-op when it is mounted, and leaves a foreign mount at /mnt/data alone.

## Undoing it

```sh
setup-mnt-data.sh rollback
```

Copy anything you need from `/mnt/data` before rolling back. Once the mount is gone the directory shows whatever the underlying rootfs has at that path, which is not the volume's contents.

On an older firmware, run the copy from /tmp and keep both files together, since rollback reads the init script from its own directory:

```sh
ssh root@192.168.31.1 'sh /tmp/setup-mnt-data.sh rollback'
```

Rollback removes the init script, the boot link, /root/data, and the sysupgrade entries, and unmounts /mnt/data. It refuses when /mnt/data is busy (the install stays in place, fix the busy mount and rerun) and refuses to touch a foreign mount it did not create. The volume itself and its contents stay in flash, so the space can be reclaimed later by hand or reused by running apply again.

## Going back to stock

Removing the /mnt/data service and returning to stock are two different moves. `rollback` only takes the service off the router and leaves the volume in flash. Returning to stock on single-slot QWRT means [bootloader recovery with a compatible image](qwrt-install.md), and that path does not read the flash layout this tool knows: back up `/mnt/data` to a computer first. On a stock boot the data volume is foreign and its contents are not carried over. The slot switch cannot protect that recovery path: `scripts/rollback-to-stock.sh` refuses to run on these single-slot layouts at all, since it can only verify two 40 MiB stock slots. Restoring the factory two-slot layout is described under [partition restoration](mtd-backup.md#возврат-с-однослотовой-qwrt-на-заводские-два-слота).

## If you need more overlay space instead

`/overlay` in this layout already lives on rootfs_data, so moving it to this partition gains nothing. If /overlay runs out of space, the honest options are the data disk above (28 MiB on its own partition), the external-disk extroot (`be7000-extroot`), or a follow-up that grows rootfs_data itself.

```sh
service be7000-spacedata check   # reports both usable sizes and the free erase blocks before you decide
```
