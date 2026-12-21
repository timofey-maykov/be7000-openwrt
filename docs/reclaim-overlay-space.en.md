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

`reclaim-overlay-space.sh` is in the image at `/usr/sbin`, so it runs as root without a copy. It clears the leftover in two steps, so the backup is never a file the erase step could lose for you. The backup is 29360128 bytes, so it needs a mount with that much free: rootfs_data on an in-place upgraded router can be as small as 10 MiB, which is not enough for `/root`.

```sh
reclaim-overlay-space.sh check
reclaim-overlay-space.sh backup /mnt/usb/o.bin
# copy the backup off the router, then:
reclaim-overlay-space.sh erase --backup /path/on/a/real/filesystem/o.bin
```

On an older firmware without it, copy the script over and run `sh /tmp/reclaim-overlay-space.sh` with the same arguments.

`check` is read-only: it reports whether a UBI device is attached to the partition, the volumes on it, whether anything is mounted from the raw device or from those volumes, and whether the partition reads back blank. A short or failed read is never reported as blank. `backup` exports the whole partition with dd, refuses the result unless it is exactly 29360128 bytes, and verifies it with sha256sum against a fresh full read. `erase` only runs with the verified backup in hand.

The tool refuses to run on the dual-slot layout, on any partition whose size is not 28 MiB with 128 KiB erase blocks, and on a partition that is mounted through /dev/mtdN, /dev/mtdblockN or any UBI volume on it, whether or not a UBI device is attached. It never writes anything outside the overlay partition: ART, MIBIB, APPSBL, APPSBLENV, bdata and the firmware slots are not opened.

The erase step requires the backup because there is no undo. The file must exist, be exactly 29360128 bytes and hash identically to a fresh full read of the partition. It must also be on storage that survives a power cut: the tool resolves the path, refuses anything under /tmp, and asks the mount table which filesystem holds the file, refusing tmpfs, ramfs and devtmpfs wherever they are mounted and refusing when the filesystem cannot be identified. A verified copy on a filesystem that dies with the power is not a backup, and `sync` cannot make it one.

## The bigoverlay precondition

`erase` also refuses while bigoverlay is enabled. If `bigoverlay.main.enabled` is 1, or an fstab.bigoverlay entry targets the partition, the boot path recreates a cfg volume on the blank partition and moves /overlay there. Erasing the partition alone does not decide where /overlay mounts after the reboot, so the tool tells you to disable bigoverlay and reboot first:

```sh
uci set bigoverlay.main.enabled=0; uci commit bigoverlay
```

With bigoverlay off and the partition blank, no boot path adopts anything from it, and /overlay stays on rootfs_data.

## Returning to stock after reclaiming

This tool cannot protect a return to stock. With the partition blank and /overlay on rootfs_data, `rollback-to-stock.sh` exits before writing any boot flag, because it only handles the factory two-slot layout. Returning to stock here means [bootloader recovery with a compatible image](qwrt-install.md), which erases the partition. Copy the verified backup off the router before you start: recovery cannot read it back from the router. How stock initializes the settings partition afterwards depends on the recovery image and the layout, so there is no fixed result to promise. Restoring the factory two-slot layout is described under [partition restoration](mtd-backup.md#возврат-с-однослотовой-qwrt-на-заводские-два-слота). The settings you exported are still in the backup file if you need to inspect them.

## The size of rootfs_data

The image creates the rootfs_data volume with the autoresize flag, so on a fresh flash it grows to about 50 MiB, roughly 415 of the 640 erase blocks on the 80 MiB partition. An in-place sysupgrade keeps the existing volume instead: our v1.5.8, updated in place from an earlier layout, still carries the old ~10 MiB volume. A fresh flash, or recreating rootfs_data, is what gets the full size.

With the partition reclaimed there is no path that adopts the leftover, and /overlay stays on rootfs_data across boots and upgrades. The 28 MiB partition stays unused by this firmware; giving it to rootfs_data would need a different partition table or kernel-level concatenation, which this helper deliberately does not attempt.