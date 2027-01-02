[Beam WRT](../README.en.md)　 · 　[Русский](themes.md) · **English** · [中文](themes.zh.md)

# LuCI themes

**1.6.12 Slim** · [Beam Home on your phone](beam-home.en.md)

Nimbus is the default LuCI theme in 1.6.12 Slim. To use Arrakis, install luci-theme-arrakis from the store and select it under System → System → Language and Style.

Choose the start page independently of the theme. Under **System → System → Language and Style**, set **Start page** to **Overview** or **Beam Home** and click **Save & Apply**. To select **Vantage**, install it in Add-ons first.

Arrakis wraps menu items onto the next line. On a phone, tap **All pages** to see the full list.

Both themes were bundled in 1.6.8. If Nimbus is missing after upgrading to Slim, install it from the feed for your release.

The selected theme applies to the whole router. Nimbus colors and Arrakis effects are stored in the browser.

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

Screenshots show a virtual router running 1.6.11 Slim with sample network data. Installed packages determine the available menu items.

## Switch themes

1. To switch from Nimbus to Arrakis, install `luci-theme-arrakis` from the store.
2. Refresh the page and open **System → System → Language and Style**.
3. Select **Nimbus** or **Arrakis** and click **Save & Apply**.

### Legacy versions 1.6.0 and 1.6.1

To install or upgrade Arrakis over SSH on Beam WRT 1.6.0 or 1.6.1, run this on the router. This also switches a local APK installation to the feed package.

```sh
apk update && apk add --upgrade luci-theme-arrakis
```

Installing Arrakis keeps your current theme active. If the old styles remain after switching, reload without cache using **Ctrl+F5** or **⌘⇧R** on a Mac.

## Restore the previous theme

Switch back to the built-in Nimbus theme before removing an optional theme.

If LuCI stops opening in 1.6.12 Slim, restore Nimbus over SSH after checking for pending LuCI changes with `uci changes luci`.

```sh
test -f /www/luci-static/nimbus/cascade.css && uci set luci.main.mediaurlbase=/luci-static/nimbus && uci commit luci
```
