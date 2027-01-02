[Beam WRT](../README.en.md) · [Русский](beam-guard.md) · **English** · [中文](beam-guard.zh.md)

> Archived guide for 1.6.11. Beam Guard was removed in 1.6.12. [1.6.12](release-notes/v1.6.12.md#english)

# How Beam Guard helps restore a working router

**We built Beam Guard to help the router recover on its own if installing an app, driver or fix breaks a core function.** After a reboot, the home network or Wi-Fi might stop working, or the control panel might no longer open. That can make it hard to remove the problem software yourself.

**Beam WRT 1.6.11 Slim** includes Beam Guard. Choose **Install with rollback** in the store. On the next boot the router saves the previous software and settings, installs the package in a separate copy and checks essential functions. If the checks pass, the router keeps the new version. If they fail, it tries to restore the previous copy automatically.

**What happens to my settings?** Renaming a Wi-Fi network in the control panel does not create a restore point or trigger a rollback. But if you rename it after a protected installation and then undo the installation, the old name returns with the old software. You cannot restore just one setting.

**Where to check the result**

- On a computer, open the router's LuCI control panel and go to **System → Beam Guard**.
- On a phone, open **Beam Home → More → Beam Guard**. To restore a snapshot, connect to your home network and sign in as administrator.

- [Installation](#install-an-add-on)
- [Status messages](#what-the-message-means)
- [Missing Wi-Fi](#if-wi-fi-disappears)
- [Restore a snapshot](#undo-a-change-yourself)

## Install an add-on

Apps, themes and drivers come in packages.

The screenshots use `tree`, a small program that lists folders. You can follow the same steps with the package you need.

1. Save pending changes in LuCI and back up your settings to your computer. Make sure you know the administrator password. Leave USB storage connected if the router keeps settings and packages there.
2. Open **Services → Beam WRT Package Store**. Find the package and open its installation plan. The list can include other packages it needs.
3. Check the names and free space. Stop here if you still need the earlier snapshot. **There is only one restore point. As soon as the router accepts a new installation into the queue, the previous restore point becomes unavailable.**
4. Choose **Install with rollback**. Wait for the message that the package is ready for the next boot. The new software is not running yet.

![The installation plan for tree and the protected install button in LuCI](img/store/plan.png)

5. When a short internet interruption is convenient, open **System → Reboot** and reboot once. Leave power and USB connected. Do not press Reset.
6. Once connected, sign in again. Open **System → Beam Guard** and select **Refresh**. When you see **Boot confirmed**, try the add-on. You can also look for it under **System → Software**.

For [Beam WRT fixes](fixes.en.md), start in **System → Beam WRT → Fixes**. If a fix is scheduled for the next boot, continue from step 5. If the check fails, save the installation log before rebooting.

## What the message means

Read the current status at the top. **Change history** can include failures from earlier installations.

![The current boot is confirmed despite an earlier restore in the history](img/arrakis/guard.jpg)

| Message | What to do |
| --- | --- |
| Idle | No installation is in progress. If you expected an update, check the installed packages and history. |
| Installation scheduled | Reboot when ready. Do not submit the installation again. |
| Preparing snapshot, Switching snapshots or Testing startup | Wait. The connection can drop and the router may restart again. |
| Boot confirmed | The router accepted the changes. If the add-on works as expected, you are done. |
| Rollback on next reboot | A restore is scheduled. If you requested it manually, reboot from the menu. |
| Previous state restored | The router is already using the previous copy. Check connectivity and the reason in the history. |
| Safe mode | Connect a computer to a LAN port and read the reason. Do not reset the router or format the drive. |

## If Wi-Fi disappears

Give the router time. At startup it saves the working state and installs the package in a separate copy. A drive with many files can take longer to prepare.

Beam Guard checks the local network, the LuCI login page, access to Beam Home files and the Wi-Fi bands that were running before installation. It also checks local Mesh interfaces and Hybrid Failover services if you were using them.

Three checks in a row must pass. Each attempt allows about 200 seconds from the start of the checks. Preparing the copy takes extra time. The router may retry after the first failure. After two failed attempts it tries to restore the previous copy. If installation itself fails, the restore can start sooner.

**If the network stays down**, connect your computer to a LAN port. Check status and history if the panel opens. Otherwise, note what the LEDs are doing and contact support. Avoid cycling the power repeatedly.

## Undo a change yourself

Suppose your cameras start freezing even though Wi-Fi is up. Beam Guard does not measure speed, wait for a phone or a second Mesh node to connect, or test access to websites. A confirmed boot can still leave you with a reason to undo the change.

> **Save important changes to your computer first.** The router restores the entire writable part of the system, including packages, settings and files. For example, a home network rule you added after installation will be lost when you restore the snapshot. The current administrator password set through LuCI is retained.

1. Open **System → Beam Guard**. **Active** identifies the copy currently in use. **Snapshot** identifies the one you can restore. These labels refer to saved copies, not firmware versions.
2. Select **Restore snapshot**. You can still choose **Cancel** while reviewing the warning.

![The warning in LuCI before a rollback is scheduled](img/guard/guard-confirm.png)

3. Select **Schedule rollback**. Wait for **Rollback on next reboot**. If the browser disconnects, select **Refresh** first to see whether the request went through.

![The rollback is scheduled and a reboot is needed](img/guard/guard-planned.png)

4. Reboot from the menu. If you changed the Wi-Fi name or router address after installation, use the previous details to reconnect. Look for **Previous state restored**.

### On a phone

Open **Beam Home → More → Beam Guard**, select **Restore snapshot**, review the warning and select **Schedule rollback**. Reboot through LuCI and check the status again.

<p align="center"><a href="img/guard/en-guard.png"><img src="img/guard/en-guard.png" width="245" alt="Beam Home status and history"></a> <a href="img/guard/en-restore.png"><img src="img/guard/en-restore.png" width="245" alt="Review a restore in Beam Home"></a></p>

**No restore button?** Check that you signed in locally as administrator, the boot is confirmed and a snapshot exists. If you see **No snapshot**, the history cannot bring an older copy back.

## Troubleshooting

- **Installation never started.** Check whether another package is waiting for a reboot. The snapshot needs space in addition to the download. Save any error about signatures, incompatibility or unsupported scripts. Do not force installation.
- **Service check failed.** Check the most recent event. If the router has already restored the previous state, avoid retrying the same package. The router can block the failed version to prevent a repeat.
- **Storage unavailable.** If your router uses a USB drive for settings, check **System → Storage**. The router may start temporarily without those settings when the drive is missing. They may still be on the drive. See [USB storage](storage.en.md).
- **Invalid snapshot** or **Xiaomi boot flags could not be verified.** Stop rebooting and contact support.

Include the firmware version, package name, a screenshot of the current state and latest event, and whether USB storage is connected. Save any available installation log before rebooting. Leave out passwords and keys.

## What Beam Guard covers

Supported installs and updates from the store, LuCI software page and signed fixes can use Beam Guard. Look for the message that an installation is scheduled and a reboot is needed.

Firmware upgrades, package removals, ordinary settings changes in LuCI, direct `apk` commands and emergency repairs do not create their own Beam Guard restore points. Administrators can run a [separate check for web server and Hybrid Failover settings](../scripts/guard-service/README.md) manually.

The snapshot lives on the same drive. Keep a separate backup in case the drive fails. For firmware rollback see [Boot slots](bootloader.en.md).

[Store](store.en.md) · [Diagnostics](debugging.en.md) · [Technical details in Russian](../scripts/guard/README.md)

*Captured on a virtual router running 1.6.11 Slim with sample data. Desktop screenshots use the Russian interface.*
