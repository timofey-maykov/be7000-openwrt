# Installing fixes on 1.6.9 Slim

The installer is included. You can check for fixes in LuCI without a website account.

1. Open **System → Beam WRT → Fixes** and select **Check now**.
2. Read the description and check whether a reboot is required. Select a package or **Install all**, review the list and confirm.
3. Wait for the result. After a reboot check both Wi-Fi bands and check for updates again.

In [Beam Home](beam-home.en.md) open **More → Updates**. The website uses the last report from your linked router. After upgrading, check the firmware version on your profile.

## Why the list differs from 1.6.8

Slim includes fixes from the previous release. Some add-on updates only appear if the add-on is installed. Modules for Linux 7.3.8 cannot be used on 7.3.10 even on the same router model. Do not install them from the old feed.

If a check fails, inspect connectivity, the router clock and the system log. Record the error and package version. If rollback fails, save the log before rebooting.
