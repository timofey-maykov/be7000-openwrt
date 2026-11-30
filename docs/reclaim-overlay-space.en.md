# Reclaiming the overlay partition

The single-slot layout gives the whole 80 MiB rootfs partition to one firmware and leaves the 28 MiB "overlay" partition unused. Stock, however, keeps its settings in a UBI volume named cfg that spans that partition, and the single-slot install does not touch it. The leftover sits there until something picks it up.

## When the leftover matters

On kernels booted with ubi.mtd=overlay the image attaches the overlay partition and bigoverlay adopts the cfg volume as /overlay. The overlay is then capped at that partition, about 19 MB of writable space next to the stock files. This is the 1.2.6 shared-volume setup described in [Storage](storage.en.md), reached through a different door.

On kernels booted without it, the partition is never attached and /overlay stays on rootfs_data. Probe the running system before assuming anything:

```sh
cat /proc/cmdline
```

Our router (v1.5.8, installed with the bundled flasher) boots with `ubi.mtd=rootfs` only, and its /overlay has been on rootfs_data since the install. Bootloaders differ, so check instead of trusting either outcome.

## What the helper does

`scripts/reclaim-overlay-space.sh` clears the leftover. Copy it to the router and run it as root:

```sh
scp -O scripts/reclaim-overlay-space.sh root@192.168.1.1:/tmp/
sh /tmp/reclaim-overlay-space.sh check
sh /tmp/reclaim-overlay-space.sh reclaim
```

`check` reports what is on the partition and whether it is in use. `reclaim` exports the whole partition to /tmp first, verifies the copy against the partition, detaches the UBI device if one is attached, erases the partition, and verifies the erase. `backup` only exports.

The tool refuses to run on the dual-slot layout, on any partition whose size is not 28 MiB with 128 KiB erase blocks, and on a partition that is mounted or serves the running system. It never writes anything outside the overlay partition: ART, MIBIB, APPSBL, APPSBLENV, bdata and the firmware slots are not opened. If the partition is already blank, reclaim exits without doing anything.

The export lives in /tmp, which is RAM. Copy it off the router if you want to keep it:

```sh
scp -O root@192.168.1.1:/tmp/reclaim-overlay-mtd27.bin .
```

## Rollback after reclaiming

Stock rebuilds its settings on the next boot: rollback-to-stock.sh sets flag_format_overlay when the settings volume is missing, and stock repopulates the partition from its ROM copy. Stock comes up factory-fresh, which is inherent to the single-slot conversion, not a side effect of reclaiming. The settings you exported are still in the backup file if you need to inspect them.

## The size of rootfs_data

The image creates the rootfs_data volume with the autoresize flag, so on a fresh flash it grows to about 50 MiB, roughly 415 of the 640 erase blocks on the 80 MiB partition. An in-place sysupgrade keeps the existing volume instead: our v1.5.8, updated in place from an earlier layout, still carries the old ~10 MiB volume. A fresh flash, or recreating rootfs_data, is what gets the full size.

With the partition reclaimed there is no path that adopts the leftover, and /overlay stays on rootfs_data across boots and upgrades. The 28 MiB partition stays unused by this firmware; giving it to rootfs_data would need a different partition table or kernel-level concatenation, which this helper deliberately does not attempt.
