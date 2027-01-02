# Space for settings and packages

[Русская версия](storage.md) · [中文](storage.zh.md)

## USB extroot · 1.6.13 Slim

To move settings and packages to a new USB drive, open System → Storage in LuCI. Back up important files to your computer first. The selected partition will be formatted. Assigning an empty partition to /overlay in Mount Points does not copy settings. After reboot, the router may look as though it has been reset.

If the USB drive already holds settings you need, do not start a new migration. Back up your configuration and check which device currently provides /overlay. Updating does not merge settings from USB and internal storage.

Fixed USB migration for settings and packages. Beam WRT now recognizes two names for the same partition. If the selected ext4 partition shares its UUID with another partition, migration stops before formatting.

If the new UUID is slow to appear, the router retries the read without formatting again. It checks the UUID once more before switching. If the check fails, the internal boot configuration stays unchanged.

After a successful transfer, the router disables the old /overlay entry and keeps other mount points. We also fixed immediate reconnection and an ext4 check that could fail if the system clock started at zero.

If LuCI shows only LAN after a reboot and both WAN and Wi-Fi are missing, the router may be in recovery mode. Your settings may still be on the drive. Connect by Ethernet to a LAN port. Avoid resetting the router or formatting the drive until you know what happened.

If packages on USB are missing, open System → Storage. Check the previous drive’s label and UUID. If offered, select Reconnect without formatting. Reboot once the check succeeds. Your current administrator password stays in effect.

At boot the system checks the USB drive and its slot association. After a power loss it can replay the ext4 journal on a verified drive and check it again. If the drive is unavailable, keep its contents and check Storage for the reason. Do not format it.

Before writing, the router verifies the UUID and that the directory belongs to the active slot. If only ext4 counter errors remain, it can correct them and run the check again.

Open System → Storage to see the reason. Back up important data before confirming repair. The router checks again, runs `e2fsck -fp` only when needed and verifies the result. Keep power and USB connected. After a successful check, reboot manually. The next boot checks the disk again. If manual repair is needed, make a copy and check the disk on a computer.

`/tmp/be7000-extroot-check.log` · `/tmp/be7000-journal.log` · `/tmp/be7000-counters.log` · `/tmp/be7000-extroot-repair.log`

On a BE7000 with 1.6.12 Slim, USB extroot mounted read-write on first boot and after a reboot. The router used 11 system files from the firmware instead of known older copies on USB. The original copies remained on the drive.

On a physical BE7000 running 1.6.11 Slim, USB extroot mounted on first boot and after reboot. On the second boot the router replayed the ext4 journal and completed the check without errors.

**1.6.13 Slim** · [Beam Home on your phone](beam-home.en.md)

Upgrade directly from 1.6.8, 1.6.9, 1.6.10 or 1.6.11. Save settings and the package list to your computer. Back up important USB data separately and leave extroot connected. In LuCI open **System → Backup / Flash Firmware**, select the file ending in `-squashfs-sysupgrade.bin`, verify SHA-256 and keep settings enabled. Stop if verification fails.

After boot check the backing device for `/overlay`, both Wi-Fi bands, internet access and the package list. Restoring packages from the feed needs internet access. Versions 1.6.9 and 1.6.10 have the same Linux version but a different ABI. Do not copy their kernel modules manually.

We fixed factory reset with USB extroot. A reset removes settings and installed packages. Files outside the system directories on the USB drive are preserved. Back up important data before resetting.

## 1.6.8 · USB

**Extroot and USB.** Boot waits longer for connected USB storage and preserves the configured UUID if the drive is late. Known older stock store files on extroot no longer shadow the new image. The startup script checks hashes and preserves files on disk and custom endpoints.

If the USB port detects a device but the disk is missing, boot waits up to 25 seconds. Check the active mount after startup.

```sh
awk '$2=="/overlay" || $2=="/rom/overlay"' /proc/mounts
```

## 1.6.7 · USB

- **Extroot.** Retry theme, filesystem module and Hybrid Failover DNS recovery after interrupted upgrades.

## 1.6.5 · extroot

Upgrading from 1.6.4 keeps the same kernel module set. Leave the USB extroot drive connected and check `df -h /overlay` after boot. If the drive is missing, do not format it again.

On the factory layout, an already migrated `cfg` volume mounts early after the router checks its migration marker and network configuration. USB extroot takes priority. Single-slot QWRT skips this step. The extroot list shows logical partitions but hides their extended container.

## 1.6.4 · extroot

On 1.6.4, USB extroot settings are restored before mounting `/overlay` after an upgrade. If the drive is unavailable on the first boot, the backup stays on internal storage. Check the source of `/overlay` with `mount` before recovery. The internal flash layout described below is for the factory layout. [RC06 layouts](qwrt-install.md)

For a slow USB drive, check the wait time with `uci -q get 'fstab.@global[0].delay_root'`. On first boot after an upgrade, 1.6.4 reads the saved `fstab` and honors waits longer than 15 seconds. Missing, invalid or shorter values use 15 seconds.

Upgrading to 1.6.4 changes the kernel module set. The router reinstalls additional packages when the internet connection comes up. If the list looks incomplete right after boot, check `df -h /overlay` and `logread -e be7000-romsync`. All 277 packages were restored on the test router.

## 1.6.3 · extroot

The updater now replaces a stale copy on USB. Compatible local LuCI themes stay registered in APK when the kernel ABI changes. Linux 7.3.8 and the signed module feed are unchanged from 1.6.2.

Inside the slot about 8 MB is left for rootfs_data, and that is not much. Starting with 1.2, on first boot the system moves /overlay to a separate 28 MB flash partition where the factory firmware keeps its settings. Free space becomes 19.4 MB instead of 7.4.

Since 1.2.6 the partition is not formatted. Stock keeps its settings in a UBI volume cfg that spans the whole partition, and OpenWrt keeps its upper and work directories inside that same volume, next to the stock directories. On boot stock deletes foreign volumes, but it does not touch foreign directories in its own volume, so after a rollback it comes up with its settings and with the same root over SSH, and after going back to OpenWrt its settings are in place as well. Only a stock factory reset wipes the whole partition. The idea came from FOV5.

In versions 1.2 through 1.2.5 the partition was formatted, and after a rollback stock came up in factory state. When updating from those versions, the volume is renamed to cfg on first boot, there are no stock settings in it, and in that case rollback-to-stock.sh asks stock to repopulate /data/etc from its ROM.

In LuCI, open System → Storage. If the USB drive already contains your settings, choose the option to attach it without formatting. Preparing a new partition erases the data on it.

These commands only list available disks and show the extroot status.

```
be7000-extroot list
be7000-extroot status
```

It refuses to work with a mounted disk or with the internal flash, only formats after --yes, carries over the current overlay and writes fstab by UUID. Separately, it filters out partitions whose whole disk is mounted. After the partition table changes, the kernel keeps showing old nodes like /dev/sda1 even though the filesystem occupies the whole disk, and formatting such a node would wipe live data.

Since 1.5.8, the wizard creates a missing fstab before formatting and verifies committed settings. If reset has not finished, System, Storage shows the reason and offers cancellation with a backup.

If USB extroot was already prepared but the router booted on internal storage, restore mounting without formatting with

```sh
be7000-extroot-repair --reboot
```

The command detects one ext4 drive labelled be7000_overlay and reads its UUID, keeps current settings, backs up previous configurations and restores fstab. With several matching drives it stops, use --device to choose one.

For older firmware, the same repair-extroot.sh is attached to release 1.5.8 and included in its ZIP. Run sh repair-extroot.sh --reboot. An incomplete reset job must be cancelled first.
