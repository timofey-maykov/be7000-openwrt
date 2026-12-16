# Beam WRT Package Store

[Русский](store.md) · [English](store.en.md) · [中文](store.zh.md)

Open **Services → Магазин пакетов Beam WRT** in 1.6.8 or follow the store link under Add-ons. Internet access is required. You can turn off your PC once a request is accepted.

**Package store.** The primary endpoint is now api.beamwrt.cc. The store retries on a backup endpoint if the connection fails and uses the corresponding package index for installation. No manual URL changes are needed.

**Website builder.** [Build a sysupgrade](https://beamwrt.cc/#build) with your packages. Supported recipes can build missing dependencies and kernel modules require an exact ABI match. The LuCI store can open a JSON package list for the same device and version or save a local network, memory and storage snapshot.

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

Open **План установки**, review dependencies and space, then select **Установить**. Reopen the plan if it changes. Free space here is from the test system.

![Installation plan for tree](img/store/plan.png)

Check the failed stage or read `cat /tmp/beam-store/last.log` before rebooting if an installation log exists. The service receives search terms and filters, package name, feed profile, architecture and the kernel version and ABI for modules. Screenshots show a local LuCI 1.6.6 instance using Arrakis and simulated build states.
