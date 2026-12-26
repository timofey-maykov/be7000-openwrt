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
| `flash_be7000_uboot.sh` | Two steps. `backup` writes only dumps of MIBIB, environment, both U-Boot copies, ART, the full `bdata` partition and the factory `overlay` with a manifest, and changes nothing else. `flash` checks that manifest, then sets the recovery environment and writes only `0:APPSBL` |
| `convert-maxpart.txt` | U-Boot commands that copy `bdata` from `0x06140000` to `0x07dc0000` |
| `restore-stock.txt` | U-Boot commands that copy `bdata` back before the factory MIBIB and U-Boot are restored, with the environment restore order |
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

The maxpart row is exact. All seven partitions must appear once, with the factory sizes and `00020000` erase blocks: `rootfs` `06c80000`, `bdata` `00080000`, `crash` `00080000`, `kf` `00040000`, `0:appsblenv` `00080000`, `0:art` `00100000`, `0:training` `00080000`. A different size, a different erase block, a duplicate, a missing partition or a near-miss `rootfs` size is refused before any detach or format. Between the RC06 single-slot table at `rootfs` `06c00000` and the QWRT 111 MiB table at `06f00000` only maxpart exists, so any `rootfs` size in that range that does not match the exact maxpart profile is refused, including a table with both `bdata` and `kf` missing. The intentionally accepted name variants are case-insensitive matching for `0:appsblenv`, `0:art`, `0:training` and `kf`, and `bdata` written either as `bdata` or as `0:bdata`; `rootfs` and `crash` must be lower case.

A stock Beam WRT image on the factory table does not need this U-Boot. A maxpart router cannot use the factory Xiaomi boot path: the stock table, the old `bdata` address and the dual-slot installer do not match this layout.

## Convert a factory router

This procedure rewrites the bootloader and the partition table. A single-slot layout has no automatic rollback. Save MIBIB, both U-Boot copies, the environment, ART, the full `bdata` partition and the factory `overlay` to a computer first. Never write `0:SBL*`, `0:QSEE*`, `0:CDT*` or `0:ART`.

This repository and the current 1.6.8 release do not contain a verified first-install image for the replacement U-Boot recovery page. Do not start this procedure until that image has been named and checked. `sysupgrade.bin` updates a Beam WRT system that is already running. The stock `factory.ubi` is only for the dual 40 MiB slots and the Xiaomi U-Boot.

The conversion is forward-only after the erase of `0x7dc0000`. There is no validated way to abort back to the stock firmware from that point: writing the saved overlay dump back needs a working stock boot, the replacement U-Boot cannot boot the stock table, and restoring `0:APPSBLENV` from its console is not validated. If the copy cannot be completed or verified, repeating it can still finish the move to maxpart, but it cannot recover the factory settings. Do not run the erase unless you hold the verified recovery image for this layout and the factory dumps.

Root SSH on the factory firmware is required. The stock address is `192.168.31.1`. [First install notes for stock SSH](../../docs/instruction/1-install-en.txt)

1. Confirm the factory table with `cat /proc/mtd`: `rootfs` and `rootfs_1` are both `02800000`.
2. Copy the script and the U-Boot image to `/tmp` on the router. Run this from the repository root, or `cd bootloader/maxpart` first and drop the directory prefix.

```sh
scp -O bootloader/maxpart/flash_be7000_uboot.sh bootloader/maxpart/openwrt-ipq9574_xiaomi_be7000-u-boot.mbn root@192.168.31.1:/tmp/
ssh root@192.168.31.1 'md5sum /tmp/flash_be7000_uboot.sh /tmp/openwrt-ipq9574_xiaomi_be7000-u-boot.mbn'
```

The U-Boot MD5 must be `6300d5899ffbb515805758fedf4c71ca`.

3. Run the first step on the router. It reads only, and it changes no NVRAM and no MTD partition.

```sh
ssh root@192.168.31.1 'chmod +x /tmp/flash_be7000_uboot.sh && /tmp/flash_be7000_uboot.sh backup'
```

The script refuses a table that is not the factory dual-slot one, checks every partition size and erase block it dumps against the factory MIBIB, refuses to overwrite an existing `/tmp/be7000-backup`, checks the U-Boot and factory MIBIB hashes, and refuses a dump whose length is not the partition size. `0:APPSBL_1` is part of the backup. It does not print the manifest hash: the second step needs the hash of the backup on the computer, so the operator takes it from the verified copy. The `overlay` dump is a raw read of the live partition while the factory system is running, with no unmount and no snapshot. The length and MD5 checks prove the bytes were captured completely, not that the filesystem inside them is consistent.

4. Copy `/tmp/be7000-backup` to the computer and verify it there. Saving this copy on the computer is a manual prerequisite: the router cannot tell whether the copy exists. Do not start the second step while that copy does not exist on the computer.

```sh
scp -O -r root@192.168.31.1:/tmp/be7000-backup .
(cd be7000-backup && md5sum -c CHECKSUMS.md5)
(cd be7000-backup && awk '{print $2, $4}' manifest.txt | sort > manifest.digests && awk '{print $2, $1}' CHECKSUMS.md5 | sort > checksums.digests && cmp manifest.digests checksums.digests && echo "every manifest dump matches its CHECKSUMS.md5 digest")
```

On a host without `md5sum`, check the same list with `md5`:

```sh
(cd be7000-backup && while read -r want file; do [ "$(md5 -q "$file")" = "$want" ] || { echo "$file FAILED"; exit 1; }; done < CHECKSUMS.md5 && echo "all files OK")
```

Before the second step, check the tail of the `bdata` dump on the computer, and take the manifest hash from the same verified copy. These commands copy only the first `0x20000` bytes, so any other byte after that offset would be dropped. The count must be 0; if it is not, stop. On a failed tail read the snippet prints no hash: do not flash. The hash for `<manifest md5>` in step 5 is printed only after a successful tail read. The manifest names the `bdata` file:

```sh
bdata=$(awk '$1 == "bdata" { print $2 }' be7000-backup/manifest.txt)
if tail -c +131073 "be7000-backup/$bdata" > bdata-tail.bin; then
	LC_ALL=C tr -d '\377' < bdata-tail.bin | wc -c
	if command -v md5sum >/dev/null 2>&1; then
		md5sum be7000-backup/manifest.txt
	else
		md5 -q be7000-backup/manifest.txt
	fi
else
	echo "bdata tail read failed: do not flash"
fi
```

The snippet picks `md5sum`, or `md5 -q` on a host without it. Both are inside the successful-read branch, so a failed read prints no hash either way.

5. Run the second step on the router, with the manifest hash the computer printed in step 4. This is the point of no return for a validated install: the second step changes four NVRAM values and writes `0:APPSBL`. Decision to continue belongs here, not after the bad-block check in step 7. That check can only run in the replacement U-Boot console, because the factory Linux system cannot report the NAND factory bad blocks, so it happens after this step and a stop there leaves the router already in the replacement U-Boot. Have the verified recovery image and the factory dumps in hand before running this step.

```sh
ssh root@192.168.31.1 '/tmp/flash_be7000_uboot.sh flash /tmp/be7000-backup <manifest md5>'
```

It checks the manifest hash and every dump length and MD5 again, confirms `/dev/mtd` for `0:APPSBL` exists, checks the erase block of every required partition, reads the immutable partitions again and refuses to continue when the device no longer matches the verified backup, requires the `bdata` tail after `0x20000` to be all `0xff` so conversion will not drop data, and copies the original `0:APPSBL` and `0:APPSBLENV` dumps to `/root/be7000-recovery` and verifies them. Then it sets `boot_wait`, `uart_en`, `ipaddr` and `serverip` through `nvram`. Every assignment is checked and read back, and all four are read back again after `nvram commit`. Only when all four new values read back correctly does it write `0:APPSBL` and verify the read-back; if the write or read-back fails, do not reboot and restore the saved APPSBL and the saved APPSBLENV from `/root/be7000-recovery`, because restoring only APPSBL leaves the new boot environment in place. Those paths survive a reboot, unlike the backup under `/tmp`. A failed assignment or a mismatched readback never reaches the bootloader write: the script exits with an error after putting the four old values back and reading them back again. If that rollback readback does not match the original values, or a read of an old value fails, the script tells you to write the saved APPSBLENV dump instead and does not report the rollback as done.
6. Power the router off, hold RESET, power it on, and keep RESET held for more than 3 seconds. Open `http://192.168.1.1`. The flash script sets that recovery address.
7. In the U-Boot console, run the commands in `convert-maxpart.txt`. Stop if `nand bad` lists any block in `0x06140000`–`0x0615ffff` or `0x07dc0000`–`0x07e3ffff`. The list runs `nand bad` right after `nand device 0` and before the first read or erase, and those two ranges are the ones it reads and erases. The erase of `0x7dc0000` overwrites part of the factory overlay. If the procedure stops after that erase and before the new MIBIB is uploaded, the stock table is still active, but those overlay blocks are already gone. Retrying the `bdata` copy does not restore them, and there is no validated way back to the stock firmware from that point, so continue forward to maxpart instead. The conversion is forward-only after the erase. This repository does not currently ship that recovery image.
8. On the U-Boot partition-table page, upload `be7000-mibib-maxpart.bin`. Hold RESET so the board returns to the recovery page.
9. Confirm one `rootfs` of `0x6c80000` and `bdata` at `0x7dc0000`.
10. Write the verified recovery image named for this layout from the replacement U-Boot recovery page. Do not use the factory `factory.ubi` or `install-from-stock.sh`. Those files are for the dual 40 MiB slots and the Xiaomi U-Boot. This repository does not currently ship that recovery image.
11. After Beam WRT is running on maxpart, later updates use the same `sysupgrade.bin` as the other supported layouts. Before writing, confirm `ubi.mtd=rootfs` and the three UBI volumes `kernel`, `rootfs`, `rootfs_data`. No published release enforces that check, including 1.6.8, 1.6.9 and 1.6.10: on those builds a maxpart table is treated as the generic single-slot layout and reaches the format even with an extra volume. Perform that check by hand on any of those images and stop on any extra volume or inconsistent geometry.

## Restore the factory layout

The restore is not finished yet, so do not start it. `restore-stock.txt` carries the same stop at the top: there is no validated way to write `0:APPSBLENV` back from the replacement U-Boot console, and the erase cannot be undone. While maxpart still boots, keep the router on maxpart.

When that path exists, use `restore-stock.txt` and the backups taken before the conversion. Save the current settings first. Moving `bdata` back erases `0x06140000`–`0x061bffff`, which is inside the current maxpart `rootfs`. The command list runs `nand bad` before the first read and stops on any bad block in the whole erase range `0x06140000`–`0x061bffff` or in the source range `0x07dc0000`–`0x07e3ffff`. Do not upload the factory MIBIB or U-Boot until `cmp.b` reports the bdata copy as the same; after a power loss between the erase and the write, repeat the whole copy and the compare. After that erase, do not boot the old maxpart firmware.

The factory environment lives in `0:APPSBLENV`, and the flash script changed four values there through `nvram`. `saveenv` in U-Boot does not bring them back. The order from the `restore-stock.txt` commands is: write the saved APPSBLENV dump, upload the factory MIBIB, upload the factory U-Boot, then restore factory firmware with the Xiaomi repair tool. Write the U-Boot next after the MIBIB: the factory table with the replacement U-Boot still installed is not bootable. Checking the four values with `printenv` in the factory U-Boot console only reports them, it does not restore them.

A factory install of Beam WRT can follow only after the dual 40 MiB table and the Xiaomi U-Boot are back.
