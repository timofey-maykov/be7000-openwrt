# Installing fixes on 1.6.11 Slim

> 1.6.12 Slim · We removed Beam Guard. The store now installs packages immediately. Back up your settings first because package installation no longer has automatic rollback. [1.6.12](release-notes/v1.6.12.md#english)

The installer is included. You can check for fixes in LuCI without a website account.

1. Open **System → Beam WRT → Fixes** and select **Check now**.
2. Read the description, review the contents and confirm your selection. Install signed bundles individually.
3. If a fix is queued, reboot and check **System → Beam Guard**. Verify both Wi-Fi bands and check for updates again.

In [Beam Home](beam-home.en.md) open **More → Updates**. The website uses the last report from your linked router. After upgrading, check the firmware version on your profile.

## Beam Guard

[How to install a package, check the result and restore your settings](beam-guard.en.md)

Beam Guard checks supported packages and fixes before installation. If an operation is queued, reboot and check **System → Beam Guard**. You can restore one previous state, including the settings saved in that snapshot. The current administrator password is retained.

The next queued operation replaces the restore point. Removal, direct APK commands, emergency repairs and sysupgrade are outside this protection.

If verification fails, save the log. Keep signature checks enabled. Rolling back can discard changes made since the snapshot.

The screenshot shows a confirmed boot. To undo the installation, select the option to restore the previous snapshot and reboot.

![Beam Guard · 1.6.11 Slim](img/arrakis/guard.jpg)

## Maintenance r4 recovery on 1.6.10 only

1. Keep r4 installed. In Fixes select **Repair → Check**. Confirm a direct r4 → r7 plan. Stop if r5 is offered.
2. If `pinned` is due to the automatic checksum constraint left by broken r4, upload [beam-r4-repair](https://timofey-maykov.github.io/be7000-openwrt/feed/trials/1.6.10/repair-r4/beam-r4-repair-1.6.10-r1.apk) through **System → Software → Upload Package**. For a manual pin or unknown cause, save the log and contact support.
3. Broken r4 can cause exit code 1. Continue only if you see "Beam r4 repair ready" with no other errors. Before rebooting, repeat **Repair → Check**, verify r4 → r7 and select **Apply**.
4. After successful recovery, return to Fixes and install `beam-layout-guard` r1. Sign back into LuCI and remove only the temporary package if you installed it.

If a check fails, inspect connectivity, the router clock and the system log. Record the error and package version. If rollback fails, save the log before rebooting.
