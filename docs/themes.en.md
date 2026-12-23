[Beam WRT](../README.en.md)　 · 　[Русский](themes.md) · **English** · [中文](themes.zh.md)

# LuCI themes

**1.6.9 Slim** · [Beam Home on your phone](beam-home.en.md)

With 1.6.9 Slim you can set up the router from your phone, import Xiaomi Wi-Fi settings and check for updates. Arrakis is the only bundled LuCI theme.

Beam WRT 1.6.8 includes Arrakis and Nimbus. A fresh install or reset selects Arrakis. An upgrade that keeps settings preserves the selected theme.

Beam WRT 1.6.1 includes Nimbus. Install Arrakis alongside it from the package feed. The active LuCI theme is a router setting. Each browser remembers its own Nimbus color mode and Arrakis effects. No firmware flash or reboot is needed.

[Nimbus](#nimbus)　 · 　[Arrakis](#arrakis)　 · 　[Switch themes](#switch-themes)　 · 　[Restore the previous theme](#restore-the-previous-theme)

## Nimbus

Open **Status → Overview**. Home network shows the WAN connection, Wi-Fi client count and internet failover status. Select **All overview details** to jump to the standard LuCI panels.

![Nimbus](img/themes/nimbus-dark.webp)

At the bottom of the menu choose **Auto**, **Light**, **Dark** or **OLED**. Auto follows your system preference. OLED also gives the login page a black background. Press **Ctrl+K** or **⌘K** on a Mac to search for a page.

| Light | OLED |
| --- | --- |
| ![Light](img/themes/nimbus-light.webp) | ![OLED](img/themes/nimbus-oled.webp) |

| Page search | Sign in |
| --- | --- |
| ![Page search](img/themes/nimbus-search.webp) | ![Sign in](../luci-theme-nimbus/screenshots/login-dark.png) |

[Nimbus source and package build instructions](../luci-theme-nimbus)

## Arrakis

A Dune-inspired fan theme. The overview shows traffic and Wi-Fi connections. Select a band to filter the client list. Use the full overview button to display the standard LuCI panels.

![Arrakis](img/arrakis/overview.jpg)

Use **01–04** to change the panorama. Start a sandstorm with the wind button. Pausing the animation leaves traffic updates running. The speaker turns on wind sounds, which are off by default. Backgrounds require a browser with AVIF support.

| Two moons | Traveller |
| --- | --- |
| ![Two moons](img/arrakis/moons.jpg) | ![Traveller](img/arrakis/traveller.jpg) |

| Sign in | Wi-Fi |
| --- | --- |
| ![Sign in](img/arrakis/login.jpg) | ![Wi-Fi](img/arrakis/wireless.jpg) |

[Arrakis controls and local APK upgrades (Russian)](arrakis.md)

## On a phone

| Nimbus | Arrakis |
| --- | --- |
| ![Nimbus](../luci-theme-nimbus/screenshots/mobile-dark.png) | ![Arrakis](img/arrakis/mobile.jpg) |

The screenshots and animations use demo data. Menu entries depend on the packages installed.

## Switch themes

1. If you want Arrakis and it is missing from the theme list, install `luci-theme-arrakis` under **System → Software**.
2. Refresh the page and open **System → System → Language and Style**.
3. Select **Nimbus** or **Arrakis** and click **Save & Apply**.

To install or upgrade Arrakis over SSH on Beam WRT 1.6.0 or 1.6.1, run this on the router. This also switches a local APK installation to the feed package.

```sh
apk update && apk add --upgrade luci-theme-arrakis
```

Installing Arrakis keeps your current theme active. If the old styles remain after switching, reload without cache using **Ctrl+F5** or **⌘⇧R** on a Mac.

## Restore the previous theme

Select the previous theme in the same tab and apply. You can keep both themes installed. To reclaim space, switch away from Arrakis before removing it under **System → Software**.

If LuCI does not load, restore the bundled Bootstrap theme over SSH on Beam WRT 1.6.1. Run `uci changes luci` first. Review any output before continuing because the command saves all pending LuCI changes.

```sh
uci set luci.main.mediaurlbase=/luci-static/bootstrap && uci commit luci
```
