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

## Before running it

Probe the running system instead of assuming the layout:

```sh
grep overlay /proc/mtd
cat /etc/config/fstab
ls /sys/class/ubi
```

Setup refuses to touch two situations. A partition that still carries the stock settings volume cfg is rejected, because erasing stock data is the reclaim script's job: run [reclaim-overlay-space](reclaim-overlay-space.en.md) first. A partition holding anything else that is not a mountable UBI image is rejected the same way. Check the fstab too: if an entry already mounts the overlay partition somewhere, reconcile it before giving the space a second owner.

## Running the installer

Both files must sit in the same directory, the installer calls the init script next to itself. From the repo root:

```sh
scp scripts/be7000-spacedata scripts/setup-mnt-data.sh root@192.168.31.1:/tmp/
ssh root@192.168.31.1
sh /tmp/setup-mnt-data.sh check
sh /tmp/setup-mnt-data.sh apply
```

`check` reports the partition and what apply would do, and exits nonzero when nothing is installed yet. `apply` requires root, takes a lock in /tmp so two runs cannot interleave, formats and mounts the volume, installs the init script, enables it as `S14be7000-spacedata`, creates the /root/data symlink, and appends the keep list to `/etc/sysupgrade.conf`:

```text
/etc/init.d/be7000-spacedata
/mnt/data
/root/data
```

That file is the only persistence mechanism: sysupgrade preserves the listed paths, and the volume's contents live in the overlay partition's flash, which no firmware reinstall formats.

An interrupted apply rolls back on exit: the init script, the rc.d link, the symlink, and the sysupgrade entries go away. What already sits in flash stays.

## After a reboot

Nothing needs attention. The boot chain attaches and mounts the volume when needed, and `grep /mnt/data /proc/mounts` should show `/dev/ubi2_0`. The service also answers two questions on demand:

```sh
service be7000-spacedata check
service be7000-spacedata start
```

`check` prints the partition, the volumes found on it, and the mount state, exiting nonzero with a reason whenever something is missing. `start` mounts the volume if it is not mounted yet, and stays a no-op otherwise.

## Undoing it

```sh
sh /tmp/setup-mnt-data.sh rollback
```

Rollback removes the init script, the boot link, /root/data, and the sysupgrade entries, and unmounts /mnt/data. The volume itself and its contents stay in flash, so the space can be reclaimed later by hand or reused by running apply again.
