# Building

[Русская версия](building.md) · [中文](building.zh.md)

**1.6.13 Slim** · [Beam Home on your phone](beam-home.en.md)

[Build and verification](../scripts/rc5/README.md) · Linux 7.3.10 · O2 + LZMA · 196 APK

`7.3.10~d1612314de91e93cef8bb13dae47aa1b-r1`

For 1.6.13 use signed PPE r7 and wpad r4 packages and verify the list of known scripts on extroot. See the [builder guide](../scripts/rc5/README.md) for inputs and feed checks.

## Building 1.6.11

For 1.6.11 use the r12 input set and verify it against [`rc2-r12-inputs.sha256`](../scripts/rc5/rc2-r12-inputs.sha256). The image contains a single native ath12k r12. Use one ABI for the index and modules. Internal RC paths are retained for reproducibility. The sections below cover older releases.

Virtual routers passed direct upgrades from 1.6.8, 1.6.9 and 1.6.10 with and without extroot. All six cases passed first boot and reboot. The 135 stages included six interrupted USB migrations and a separate upgrade from 1.6.8 without fixes.

## Beam WRT 1.6.8 · GitHub Actions · Linux 7.3.8

**SSH and package builds.** The image includes signed Dropbear 2026.95-r2 with the SSH restart fix. Building the collectd temperature module only pulls iptables libraries when the iptables plugin is enabled. Build logs now include the first errors.

For 1.6.8 GitHub Actions rebuilds the kernel with patch 0924 and verifies the signed feed of 185 modules against the kernel ABI. Publication follows verification of the public feed and sysupgrade mirror.

## Beam WRT 1.6.7 · GitHub Actions · Linux 7.3.8

The PPE memory leak fix from 1.6.4 is included. The rebuilt kernel keeps the same ABI and signed modules, including AmneziaWG. [0924](../patches/linux738/0924-esmt-qpic-readid.patch) · [DTB / ABI](../scripts/linux738/verify-rc06.py)

## Beam WRT 1.6.6 · GitHub Actions · Linux 7.3.8

The [1.6.6 build](../scripts/linux738/maintenance.sh) checks the 1.6.4 image and source hashes and reuses the kernel and verified signed modules. It updates Arrakis from its signed package, stages BQL controls and the extroot and Docker fixes, then tests the extracted filesystem.

The 1.6.6 build stages the store and add-ons, applies Wi-Fi and QWRT patches, then tests 5 GHz mode changes and rejects unexpected UBI volumes on the 111 MiB layout. [Layout tests](../scripts/linux738/test-qwrt111.sh)

## Beam WRT 1.6.4 · GitHub Actions · Linux 7.3.8

The full build uses the 1.6.1 base and retains the extroot fixes from 1.6.3. The module set ID includes the kernel configuration and the SHA-256 of the patched `edma_tx.c`. The build tests buffer release and compares the PPE module in the image with the compiled driver.

The [1.6.4 module index](https://timofey-maykov.github.io/be7000-openwrt/feed/targets/qualcommbe/ipq95xx/633d07812d0a02b6c9911f82074f5e29/packages/packages.adb) includes the fixed `kmod-qcom-ppe-7.3.8-r3`. Releases 1.6.2 and 1.6.3 were withdrawn. Their feed remains available for existing installations. Use the [1.6.4 build script](../scripts/linux738/build.sh) for new builds.

## Beam WRT 1.6.3 · GitHub Actions · Linux 7.3.8

Linux 7.3.8 and the signed module feed are unchanged from 1.6.2. The [1.6.3 build](https://github.com/timofey-maykov/be7000-openwrt/blob/v1.6.3/scripts/linux738/maintenance.sh) verifies the 1.6.2 image and sources, keeps the FIT and verifies package signatures. It updates `be7000-romsync` and version files, builds SquashFS and [tests theme migration](../scripts/linux738/test-romsync.sh). Manual GitHub Actions runs publish nothing. Tag `v1.6.3` triggers publication after the mirror and feed checks.

## Beam WRT 1.6.2 · GitHub Actions · Linux 7.3.8

The kernel ABI changed in 1.6.2. This version uses its own [module index](https://timofey-maykov.github.io/be7000-openwrt/feed/targets/qualcommbe/ipq95xx/784a864fd87cd379af11608e45a6fc6b/packages/packages.adb). Use the feed for the running firmware when installing modules.

In Actions select [Beam WRT Linux 7.3.8](../.github/workflows/linux738.yml) and Run workflow. Manual checks use a temporary key and publish nothing. A 1.6.x release requires a tag starting at `v1.6.2`, notes in `docs/release-notes/` and an APK signing key trusted by 1.6.1.

The [build script](../scripts/linux738/build.sh) compiles the kernel and modules from pinned sources, starts with the 1.6.1 root filesystem and installs the signed Arrakis package. It enables the Qualcomm random number generator driver, disables the unused QCE node in the DTS and uses a separate ABI directory for modules. Update the `templates` revision in Actions when changing the theme package. The build compares its files with the repository.

[Image tests](../scripts/linux738/test-themes.sh) compile the templates and check that a fresh installation or reset selects Arrakis while an upgrade with settings preserved keeps the selected theme.

## Release 1.6.1

Beam WRT 1.6.1 was built locally with Linux 7.3.8 and Wi-Fi backports 7.2. The release archive `beam-wrt-v1.6.1-linux7.3.8-source.tar.zst` contains the prepared kernel and Wi-Fi trees, configurations, DTS and external module sources. The recipes in `replay/` refer to paths on the original build machine. [1.6.1 sources](https://github.com/timofey-maykov/be7000-openwrt/releases/tag/v1.6.1)

The `linux-7.3.8` tree already includes [patch 0921](patches.en.md). The `replay/` directory contains a copy of the patch and `assemble-1.6.1.sh`. This recipe uses the 1.6.0 root filesystem, the updated kernel FIT, the updated Nimbus package and overlays from `v1.6.1`. The kernel module ABI is unchanged from 1.6.0.

Use the prepared `ath-backports/` tree to inspect the Wi-Fi changes. The script `replay/external-replay.sh` expects `/out/backports-prepared.tar.gz` and `/out/instrument.py`. Neither file is included, so the archive alone cannot replay that preparation step from scratch.

Kernel modules, including AmneziaWG, are built and published for the exact kernel ABI. [7.3.8 package index](https://timofey-maykov.github.io/be7000-openwrt/feed/targets/qualcommbe/ipq95xx/825a9d3c0166c5993030446b09619906/packages/packages.adb)

## Earlier Linux 6.18 builds

The steps below describe the OpenWrt tree build in `.github/workflows/build.yml`. Use the release source archive for the published Linux 7.3.8 build.

- A manual run (Actions, Build, Run workflow) builds all packages from `config.buildinfo`, signs the indexes with the key from the `APK_SIGNING_KEY` secret and pushes the feed to the gh-pages branch.
- Pushing a tag like `v1.2.6` does the same and additionally builds the firmware, puts the installer with the instructions into the archive, computes checksums and creates a Release. The release text is taken from `docs/release-notes/<tag>.md`.
- Nothing goes through Actions artifacts, only git and Release. The compiler is cached with ccache between runs.
- Kernel modules are published to a directory named after the kernel config hash, `feed/targets/qualcommbe/ipq95xx/<hash>/packages/`. During the build the image writes its hash into `customfeeds.list`, so old images keep finding matching modules when the kernel config changes.

If you want to build it yourself, the order is as follows, and it is the same as in `.github/workflows/build.yml`. The openwrt/openwrt tree at the commit from patches/port/BASE, then `git am patches/port/*.patch`, which is the kravasuper port. Feeds at the commits from feeds-pins.txt. Kernel patches from patches into target/linux/qualcommbe/patches-6.18, ath12k patches from patches/mac80211-ath12k into package/kernel/mac80211/patches/ath12k, mac80211 patches from patches/mac80211-subsys into package/kernel/mac80211/patches/subsys, tree changes from patches/tree with patch -p1, described in [patches.en.md](patches.en.md). A version file in the tree root containing r20260929-d958caf, without it apk will not build base-files. overlay-files into files, awg-feed and luci-theme-nimbus next to it. The config from config.buildinfo, then make defconfig and make world. It is better to build in Docker on debian and keep the sources in a Docker volume rather than on the macOS disk, where the case-insensitive filesystem loses kernel files. If you changed the kernel config, rebuild the out-of-tree modules too (mac80211, amneziawg), otherwise they stay built for the old kernel.

```
grep -E "^(kmod-ath11k-ahb|kmod-ath12k|kmod-qcom-ppe|wpad-mbedtls|luci-ssl) " *.manifest
```

Images can be unpacked with the scripts/ubi_extract.py script (volume 1 is squashfs).

Debug builds from a `debug-*` tag come out as a pre-release, do not publish the feed and build only the image, without the module packages for the feed, so they take about half an hour.

A second workflow, `.github/workflows/hybrid-failover-feed.yml`, keeps a separate hybrid-failover feed. Every three hours it looks at the latest openwrt-hybrid-failover release, and if it is newer than what the feed holds, it builds the packages for aarch64_cortex-a73 with the project's own packaging script. The index is signed with the same key and goes to `feed/hybrid-failover/aarch64_cortex-a73/`. It can also be started by hand from Actions. It runs from the main branch, GitHub requires that for scheduled runs.

LuCI translations live in `i18n`, English `be7000.en.po` and Chinese `be7000.zh-cn.po`, the built `.lmo` files sit with the other firmware files. `scripts/i18n-check.sh` checks that every string of our pages has a translation in both languages.

GitHub Actions runs LuCI i18n on pull requests and before firmware builds. It checks Russian literals in `_()` and menu titles, English and Chinese translations, format placeholders and compiled LMO files. Run `scripts/i18n-check.sh /path/to/po2lmo` for a full local check. Without an argument it checks only the sources. Use `po2lmo` from the LuCI revision in `feeds-pins.txt`.

## Checking the published feed

After a successful Pages deployment, the [feed check](../.github/workflows/verify-pages-feed.yml) compares the entire `feed/` tree with the last verified revision. It downloads only new or changed files from the URLs used by apk and checks their size and contents against Git. This includes changes from skipped or failed runs.

Full verification runs daily at 01:37 UTC, before firmware publication and by default on manual runs. If the previous checkpoint is unavailable, all files are checked. Select `incremental` in Actions or append `--incremental` to the command below to check changes only.

Run **Actions → Verify published package feed → Run workflow** or use Python 3 and an authenticated GitHub CLI on your computer.

```sh
python3 scripts/verify-pages-feed.py --wait
```

The script retries failed downloads after 15, 45 and 120 seconds. If a failure persists, look for `FAILED` in the log and compare the file in Git with the Pages artifact. If HTTP 200 returns an empty body, redeploy Pages and verify the feed again. If the branch changed during the check, verify the latest deployment. The script has no write operations on the repository.
