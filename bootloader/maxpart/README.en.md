# Replacement U-Boot for the maxpart layout

[Русский](README.md) · [中文](README.zh.md)

Beam WRT images contain the kernel and root filesystem. They do not contain U-Boot, and they do not write the bootloader or the MIBIB.

The factory dual-slot install keeps the Xiaomi U-Boot. The 108.5 MiB maxpart layout needs the replacement U-Boot in this directory. That bootloader is the one that boots `ubi.mtd=rootfs` and serves the recovery page used to write the new partition table.

If the router already shows one `rootfs` of `06c80000` and already runs this U-Boot, skip the conversion and update with `sysupgrade.bin`. [Check and upgrade maxpart](../../docs/maxpart-install.en.md)

## Files

| File | Role |
| --- | --- |
| `openwrt-ipq9574_xiaomi_be7000-u-boot.mbn` | Replacement U-Boot 2016.01. Size 530724 bytes. MD5 `6300d5899ffbb515805758fedf4c71ca`. SHA-256 `789632a86d8a2b9ecf299ed75dc939cca2be7eab66c4f5d9233a26662d9b48c4` |
| `be7000-mibib-maxpart.bin` | Maxpart MIBIB. One `rootfs` of `0x06c80000`, `bdata` at `0x07dc0000`. MD5 `aacc8230fe98386d9b2b9a9f7cb0a615`. SHA-256 `063fe4435f20f609230685d8388756a0900a00d02edce92049414c12366c50a5` |
| `flash_be7000_uboot.sh` | Writes only `0:APPSBL` on a factory table, after backing up MIBIB, environment, U-Boot, ART, the full `bdata` partition and the factory `overlay`. It also sets the recovery address in the boot environment |
| `convert-maxpart.txt` | U-Boot commands that copy `bdata` from `0x06140000` to `0x07dc0000` |
| `restore-stock.txt` | U-Boot commands that copy `bdata` back before the factory MIBIB and U-Boot are restored |
| `SHA256SUMS` | Checksums for the three binary and script files |

Check the files on the computer before copying them to the router:

```sh
sh scripts/check-maxpart-kit.sh
```

The factory MIBIB expected by the flash script has MD5 `56734ba03085ef48a2bad9beddbc1f73`. If the live MIBIB differs, stop and compare the backup.

These files come from the BE7000 ubootmax conversion kit. The SSH unlock tools and the kit’s older firmware images are not included. This U-Boot binary is shipped as built; the corresponding source is not in this repository.

## When the replacement U-Boot is required

| Current layout | U-Boot |
| --- | --- |
| Factory `rootfs` and `rootfs_1` of `02800000` | Keep the Xiaomi U-Boot for a normal Beam WRT install |
| QWRT single slot | Use the bootloader that already matches that table |
| One `rootfs` of `06c80000`, `bdata` present, no `rootfs_1` and no `overlay` | The replacement U-Boot in this directory is required |

A stock Beam WRT image on the factory table does not need this U-Boot. A maxpart router cannot use the factory Xiaomi boot path: the stock table, the old `bdata` address and the dual-slot installer do not match this layout.

## Convert a factory router

This procedure rewrites the bootloader and the partition table. A single-slot layout has no automatic rollback. Save MIBIB, both U-Boot copies, the environment, ART, the full `bdata` partition and the factory `overlay` to a computer first. Never write `0:SBL*`, `0:QSEE*`, `0:CDT*` or `0:ART`.

This repository and the current 1.6.8 release do not contain a verified first-install image for the replacement U-Boot recovery page. Do not start this procedure until that image has been named and checked. `sysupgrade.bin` updates a Beam WRT system that is already running. The stock `factory.ubi` is only for the dual 40 MiB slots and the Xiaomi U-Boot.

Root SSH on the factory firmware is required. The stock address is `192.168.31.1`. [First install notes for stock SSH](../../docs/instruction/1-install-en.txt)

1. Confirm the factory table with `cat /proc/mtd`: `rootfs` and `rootfs_1` are both `02800000`.
2. Copy the script and the U-Boot image to `/tmp` on the router.

```sh
scp -O flash_be7000_uboot.sh openwrt-ipq9574_xiaomi_be7000-u-boot.mbn root@192.168.31.1:/tmp/
ssh root@192.168.31.1 'md5sum /tmp/flash_be7000_uboot.sh /tmp/openwrt-ipq9574_xiaomi_be7000-u-boot.mbn'
```

The U-Boot MD5 must be `6300d5899ffbb515805758fedf4c71ca`.

3. Run the flash script on the router.

```sh
ssh root@192.168.31.1 'chmod +x /tmp/flash_be7000_uboot.sh && /tmp/flash_be7000_uboot.sh'
```

The script refuses a non-factory table, refuses to overwrite an existing `/tmp/be7000-backup`, checks the U-Boot and factory MIBIB hashes, writes only `0:APPSBL`, and verifies the read-back. It also commits boot wait, UART and the recovery address before that write. If the write or read-back fails, do not reboot. Restore the saved APPSBL and the saved APPSBLENV. Restoring only APPSBL leaves the new boot environment in place.

4. Copy `/tmp/be7000-backup` to the computer. Keep the printed `bdata` MD5. Confirm that the overlay dump is in that copy. Do not rerun the script while that backup directory still exists on the router.
5. Power the router off, hold RESET, power it on, and keep RESET held for more than 3 seconds. Open `http://192.168.1.1`. The flash script sets that recovery address.
6. In the U-Boot console, run the commands in `convert-maxpart.txt`. Stop if `nand bad` lists any block in `0x06140000`–`0x0615ffff` or `0x07dc0000`–`0x07e3ffff`. The erase of `0x7dc0000` overwrites part of the factory overlay. If the procedure stops after that erase and before the new MIBIB is uploaded, the stock table is still active, but those overlay blocks are already gone. Retrying the `bdata` copy does not restore them. Write the saved overlay dump back before using the stock firmware again.
7. On the U-Boot partition-table page, upload `be7000-mibib-maxpart.bin`. Hold RESET so the board returns to the recovery page.
8. Confirm one `rootfs` of `0x6c80000` and `bdata` at `0x7dc0000`.
9. Write the verified recovery image named for this layout from the replacement U-Boot recovery page. Do not use the factory `factory.ubi` or `install-from-stock.sh`. Those files are for the dual 40 MiB slots and the Xiaomi U-Boot. This repository does not currently ship that recovery image.
10. After Beam WRT is running on maxpart, later updates use the same `sysupgrade.bin` as the other supported layouts. Before writing, confirm `ubi.mtd=rootfs` and the three UBI volumes `kernel`, `rootfs`, `rootfs_data`. The published 1.6.8 image does not enforce the maxpart three-volume check, so perform that check by hand when using it.

## Restore the factory layout

Use `restore-stock.txt` and the backups taken before the conversion. Save the current settings first. Moving `bdata` back erases `0x06140000`, which is inside the current maxpart `rootfs`. After that erase, do not boot the old maxpart firmware. Restore the factory MIBIB, the factory U-Boot and the factory environment, then restore factory firmware with the Xiaomi repair tool. A factory install of Beam WRT can follow only after the dual 40 MiB table and the Xiaomi U-Boot are back.
