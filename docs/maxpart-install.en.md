# ubootmax / maxpart layout on the Xiaomi BE7000

This branch supports a router that already uses the converted 108.5 MiB single-slot table. The firmware image does not write the bootloader and does not replace the MIBIB.

## How to recognise the layout

Run `cat /proc/mtd` on the router. MTD numbers can differ. The sizes in the second column must match.

| Partition | Size |
| --- | --- |
| one `rootfs` | `06c80000` (108.5 MiB) |
| `bdata` | `00080000` |
| `crash` | `00080000` |
| `kf` | `00040000` |

The table must not contain `rootfs_1`, a separate `overlay`, or `crash_syslog`. `0:art` stays `00100000`, and `0:training` is still present.

Settings live in the UBI volume `rootfs_data` inside that single `rootfs`. No MTD `overlay` partition is required. `bigoverlay` does not move `/overlay` on this layout.

## Upgrading an installed Beam WRT

Use the same `sysupgrade.bin` as the other supported layouts. Before writing, check:

```sh
cat /proc/mtd
cat /proc/cmdline
ubinfo -a
```

The kernel command line must contain `ubi.mtd=rootfs`. `ubi0` must have exactly three healthy dynamic volumes in the order `kernel`, `rootfs`, `rootfs_data`. If the check fails, stop and do not use `-F`.

**A single slot has no automatic rollback.** Save the settings and an MTD backup to a computer first. `factory.ubi` and `install-from-stock.sh` are only for the factory dual 40 MiB slots.

## Converting from the factory table

Moving a stock router onto maxpart is a bootloader and partition-table change, not something this image performs. Back up `bdata`, the MIBIB and U-Boot first. After the conversion, confirm the table above, then install Beam WRT with sysupgrade. The stock installer does not apply here.
