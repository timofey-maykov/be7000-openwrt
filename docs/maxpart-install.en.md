# ubootmax / maxpart layout on the Xiaomi BE7000

The 108.5 MiB maxpart layout requires the replacement U-Boot in [`bootloader/maxpart/`](../bootloader/maxpart/README.en.md). Beam WRT images do not contain that U-Boot. They do not write the bootloader and they do not replace the MIBIB.

The factory dual-slot install keeps the Xiaomi U-Boot. Use this page only after the maxpart table is already on the router. To convert a factory router, follow the files and steps in [`bootloader/maxpart/`](../bootloader/maxpart/README.en.md).

## How to recognise the layout

Run `cat /proc/mtd` on the router. MTD numbers can differ. The sizes in the second column must match.

| Partition | Size |
| --- | --- |
| one `rootfs` | `06c80000` (108.5 MiB) |
| `0:APPSBLENV` | `00080000` |
| `0:ART` | `00100000` |
| `0:TRAINING` | `00080000` |
| `bdata` | `00080000` |
| `crash` | `00080000` |
| `kf` | `00040000` |

Every partition in that table must exist exactly once, with erase size `00020000`. The table must not contain `rootfs_1`, a separate `overlay`, or `crash_syslog`. These are the sizes in the supported maxpart MIBIB; no other variant is supported.

The firmware then reports the layout as `single`. A table that looks close to this one but differs in one of those sizes, or that carries `kf` or a moved `bdata` with another `rootfs` size, is rejected before any write instead of being treated as a generic single-slot layout. Those layouts have different UBI volume checks.

Settings live in the UBI volume `rootfs_data` inside that single `rootfs`. No MTD `overlay` partition is required. `bigoverlay` does not move `/overlay` on this layout.

Confirm that the running bootloader is the replacement U-Boot. The first 530724 bytes of `0:APPSBL` must match `openwrt-ipq9574_xiaomi_be7000-u-boot.mbn` with MD5 `6300d5899ffbb515805758fedf4c71ca`. The kernel command line must contain `ubi.mtd=rootfs`. `ubi.mtd=overlay` is allowed, since the device tree appends it and the updater ignores it. Any other `ubi.mtd` value, including `ubi.mtd=rootfs_1`, is a stop.

## Upgrading an installed Beam WRT

Use the same `sysupgrade.bin` as the other supported layouts. Before writing, check:

```sh
cat /proc/mtd
cat /proc/cmdline
ubinfo -a
for f in mtd_num eraseblock_size ro_mode volumes_count; do echo "$f $(cat /sys/class/ubi/ubi0/$f)"; done
for d in /sys/class/ubi/ubi0_[0-9]*; do echo "$(basename "$d") $(cat $d/name) $(cat $d/type) corrupted=$(cat $d/corrupted) upd_marker=$(cat $d/upd_marker)"; done
```

The kernel command line must contain `ubi.mtd=rootfs`; `ubi.mtd=overlay` is allowed. `ubi.mtd=rootfs` together with `ubi.mtd=rootfs_1` is a conflict, stop. Any other `ubi.mtd` value is a stop. `ubi0` must be the MTD device of `rootfs`, with logical eraseblock size `126976`, `ro_mode` `0`, and exactly three healthy dynamic volumes with the required IDs: `kernel` on `ubi0_0`, `rootfs` on `ubi0_1`, `rootfs_data` on `ubi0_2`, each with `corrupted` `0` and `upd_marker` `0`. If the check fails, stop and do not use `-F`.

**A single slot has no automatic rollback.** The upgrade formats the single `rootfs` and restores the settings archive. Files that are not in that archive are removed and are not restored automatically. Back up those files separately. An MTD backup keeps a raw copy, but sysupgrade does not restore those files from it. Save the settings archive and the MTD backup to a computer first. `factory.ubi` and `install-from-stock.sh` are only for the factory dual 40 MiB slots and the Xiaomi U-Boot.

**Bridge offload before upgrading.** Bridge offload is the UCI option `be7000.ppe.bridge_offload`, copied into `/etc/modules.conf` at boot by the PPE init script, so editing that file alone is undone at the next boot. With the option on, a port that joins a bridge while the driver is still registering its notifiers reaches an unpublished bridge state and panics the boot; patch [0925](../patches/0925-net-qcom-ppe-publish-bridge-before-notifiers.patch) publishes that state first. Record the current value first with `uci -q get be7000.ppe.bridge_offload`. The option survives the upgrade, so disable it before upgrading no matter which build is running: run `/usr/libexec/be7000-ppe bridge off` and reboot before the upgrade. Turn bridge offload back on only if the recorded value was `1` and the new image carries patch 0925, for example from its patch series or release note; then run `/usr/libexec/be7000-ppe bridge on` and reboot again once the new image has booted. Otherwise leave it off. An image built from `scripts/linux738/build.sh` does not carry the patch. On a single slot there is no fallback if the new kernel fails to boot with the option on.

**Stop if you have no verified recovery method.** A backup is not a way back: an interrupted upgrade can leave the only slot unbootable. The Xiaomi dual-slot fallback does not apply here, and this repository does not ship a recovery image for the replacement U-Boot recovery page. Before upgrading, have a verified image and a recovery procedure that you have already checked. If you have none, do not start the upgrade.

Releases 1.6.8 through 1.6.11 do not enforce the maxpart three-volume check. The running system decides whether the single `rootfs` is formatted, and selecting a new sysupgrade file does not install its checks in advance. On those builds a maxpart table is treated as the generic single-slot layout and reaches the format even with an extra volume. 1.6.12 is the first release that carries the guard, and the guarded image is the published 1.6.12 asset openwrt-qualcommbe-ipq95xx-xiaomi_be7000-squashfs-sysupgrade.bin with sha256 b7a0e71a7fcedae0d0326fc7c190d9a2bee0dbe1e268bc1e60b0a33e3adefde4; on any 1.6.12 build whose digest differs, the manual preflight above stays mandatory. On a build without it, perform the checks above on the running system before writing, and stop on any extra volume, inconsistent geometry, any value mismatch, or any set update marker.

## Converting from the factory table

This repository and no published release contain a verified first-install image for the replacement U-Boot recovery page. Do not start the conversion until such an image has been named and checked. `sysupgrade.bin` is a tar archive for a Beam WRT system that is already running. The stock `factory.ubi` is only for the dual 40 MiB slots and the Xiaomi U-Boot.

Moving a stock router onto maxpart is a bootloader and partition-table change. The firmware image does not perform it. The required U-Boot image, maxpart MIBIB, flash script and conversion commands are in [`bootloader/maxpart/`](../bootloader/maxpart/README.en.md). Back up the full `bdata` partition, the factory `overlay`, the MIBIB, both U-Boot copies and the environment first. The conversion erase overwrites part of the factory overlay. After the erase there is no validated way back to the stock firmware, so treat the conversion as forward-only and start it only with the verified recovery image for this layout and the factory dumps in hand. After the conversion, confirm the table above. Later updates of an already running Beam WRT system use sysupgrade.
