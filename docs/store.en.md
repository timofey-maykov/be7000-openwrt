# Beam WRT Package Store

[Русский](store.md) · [English](store.en.md) · [中文](store.zh.md)

Open **Services → Beam WRT Package Store**. Search and downloads require internet access. Check the displayed firmware and kernel versions.

**Package store.** The primary endpoint is now api.beamwrt.cc. The store retries on a backup endpoint if the connection fails and uses the corresponding package index for installation. No manual URL changes are needed.

**Website builder.** [Build a sysupgrade](https://beamwrt.cc/#build) with your packages. Supported recipes can build missing dependencies and kernel modules require an exact ABI match. The LuCI store can open a JSON package list for the same device and version or save a local network, memory and storage snapshot.

## Compatibility in 1.6.11

A73 has priority. Only verified builds are available for A53 and Generic. The compatibility feed includes `dos2unix`, `xxd`, `pigz`, `jq-full` and its dependency `oniguruma5`. Keep the supplied feeds.

Linux 7.3.10, Wi-Fi backports 7.2, ath12k r12 and PPE r6. The kernel includes XFRM. IPsec modules are available separately for the new ABI. `7.3.10~d1612314de91e93cef8bb13dae47aa1b-r1`

For a first IPsec installation, search for `strongswan-default`. The verified set contains 43 userspace packages and 10 kernel modules. Back up any existing IPsec settings and review the plan. A conflict stops installation.

Beam Guard checks supported packages and fixes before installation. If an operation is queued, reboot and check **System → Beam Guard**. You can restore one previous state, including the settings saved in that snapshot. The current administrator password is retained. [Beam Guard](beam-guard.en.md)

## Search

Enter a name such as `adguardhome` or words from the description. Filter by feed or use the kernel module, LuCI and theme shortcuts. Exact matches are checked automatically. Select **Проверить** for other results.

![AdGuard Home search](img/store/catalog.png)

Choose **План установки** for an available package or **Собрать** to request a build with supported dependencies on GitHub Actions. Duplicate requests share a build. Some catalog entries cannot be built for this router. Kernel modules require the exact kernel version and ABI. Never force a mismatched module.

## Track a request

**Мои сборки** shows queue position, preparation, compilation, signing and publication. Estimates need build history and exclude queue time.

<p align="center">
  <img src="img/store/phone.png" width="300" alt="Build progress">
  <img src="img/store/ready.png" width="300" alt="Ready to install">
</p>

Notifications appear in the open store or when you return in the same browser with site data intact. There is no background push when the browser is closed. **Убрать из списка** removes only the local entry.

## Install

Open **План установки** (installation plan) and review dependencies and free space. Reopen the plan if it changes. Select **Install with rollback**. Once the store confirms the package is queued, reboot and check **System → Beam Guard**.

![Installation plan for tree](img/store/plan.png)

Check the failed stage or read `cat /tmp/beam-store/last.log` before rebooting if an installation log exists. The service receives search terms and filters, package name, feed profile, architecture and the kernel version and ABI for modules.

Screenshots show Arrakis on LuCI 1.6.11 Slim with sample catalog entries, build progress, notifications and free space.
