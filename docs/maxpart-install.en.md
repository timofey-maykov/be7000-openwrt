# ubootmax / maxpart layout on the Xiaomi BE7000

The 108.5 MiB maxpart layout requires the replacement U-Boot in [`bootloader/maxpart/`](../bootloader/maxpart/README.en.md). Beam WRT images do not contain that U-Boot. They do not write the bootloader and they do not replace the MIBIB.

The factory dual-slot install keeps the Xiaomi U-Boot. Use this page only after the maxpart table is already on the router. To convert a factory router, follow the files and steps in [`bootloader/maxpart/`](../bootloader/maxpart/README.en.md).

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

Confirm that the running bootloader is the replacement U-Boot. The first 530724 bytes of `0:APPSBL` must match `openwrt-ipq9574_xiaomi_be7000-u-boot.mbn` with MD5 `6300d5899ffbb515805758fedf4c71ca`. The kernel command line must contain `ubi.mtd=rootfs`.

## Upgrading an installed Beam WRT

Use the same `sysupgrade.bin` as the other supported layouts. Before writing, check:

```sh
cat /proc/mtd
cat /proc/cmdline
ubinfo -a
```

The kernel command line must contain `ubi.mtd=rootfs`. `ubi0` must have exactly three healthy dynamic volumes in the order `kernel`, `rootfs`, `rootfs_data`. If the check fails, stop and do not use `-F`.

**A single slot has no automatic rollback.** Save the settings and an MTD backup to a computer first. `factory.ubi` and `install-from-stock.sh` are only for the factory dual 40 MiB slots and the Xiaomi U-Boot.

## Converting from the factory table

Moving a stock router onto maxpart is a bootloader and partition-table change. The firmware image does not perform it. The required U-Boot image, maxpart MIBIB, flash script and conversion commands are in [`bootloader/maxpart/`](../bootloader/maxpart/README.en.md). Back up `bdata`, the MIBIB and U-Boot first. After the conversion, confirm the table above, then install firmware from the replacement U-Boot recovery page. Later updates use sysupgrade.
