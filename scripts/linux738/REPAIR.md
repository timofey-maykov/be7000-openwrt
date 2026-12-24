# Signed package repairs

Beam WRT 1.6.8 with beam-fixes r30 and the 1.6.9 image share the same
LuCI repair flow. Use this for a known damaged installation, including a
missing tracked system file or a failed package hook. Use [bundles](BUNDLES.md)
for normal updates and changes to dependencies.

## Prepare a catalog

Use apk-tools v3 and usign in a trusted build environment. KEYS must contain
the public APK key beam-1.6.0-local.pem and the rescue key release.pub from the
target firmware. Keep the matching private key outside the repository.
Review package hooks before signing. They run with system privileges.

Create a complete TSV with no header. Each row contains the original signed
APK path, the replacement signed APK path, a reboot flag (0 or 1) and the
Russian, English and Chinese plan descriptions. Use the same file twice for
a reinstall. Supply the exact original package for rollback on upgrades.
Do not reuse package version numbers with different content.

```sh
printf '%s\t%s\t0\t%s\t%s\t%s\n' ./old.apk ./fixed.apk \
  'Восстановить файлы' 'Restore files' '恢复文件' > rules.tsv
KEYS=/secure/public RESCUE_KEY=/secure/release.key LEGACY=./current-v1 \
  sh scripts/linux738/pack-repair.sh 1.6.8 rules.tsv ./new-stage
```

Use a fresh staging directory for each release. Set LEGACY to the verified
v1 directory with its index, signature and scripts to keep existing manager,
MLO, refresh and manual plans. Omit it only when none are needed. The v2
index expires in 30 days or earlier if the imported catalog expires first.
Renew before expiry with a strictly increasing timestamp. Maximum 128 rows
including legacy plans, 64 KiB total index size, 16 MiB per APK.

Stage content-addressed files first, then publish index-v2 and index-v2.sig
together under feed/rescue/v1/xiaomi,be7000/RELEASE/ABI/. Keep index and
index.sig for older clients. Verify public downloads and signatures. Once
a router has accepted v2 for a release it rejects v1 fallback. Withdraw a
rule by signing a newer complete index without it. Never delete the v2
index to revert. Generate separate indexes for 1.6.8, 1.6.9-rc1 and 1.6.9.

## Limits and checks

The device chooses one matching installed package per confirmation. It
prefers APK failure flags over file changes. Local edits can also appear
in the system audit. Confirmation expires after five minutes. No unattended
install or restart occurs. Kernel modules require the matching ABI and
explicit reboot acknowledgement. Core components and dedicated recovery
paths are excluded by the validator in rescue-packages.patch.

The installer simulates a single package change offline. Extra installs,
removals and incompatible versions stop the transaction. It checks the
result against the APK database and file audit. If an upgrade fails it
attempts to reinstall the signed original and restore the saved world and
/etc/config files. This cannot undo arbitrary hook effects, restore data
outside that backup or recover from a power loss. A reinstall can repeat
a faulty hook. Publish a corrected version for that case.

Run test-repair.cjs with Node, playwright-core, Chrome and the path to the
assembled www/luci-static/resources/view/beam-rescue.js. In isolated guest
images test scan, cancel, apply, stale consent, invalid signatures, wrong
ABI, unavailable files, pinned versions, dependency conflicts, failed hooks,
rollback, and a second scan after success. Never run fixture tests on a live
router or use production private keys in tests.

## Dashboard on the released 1.6.9 Slim image

Build the recovery catalog separately from the optional detector bundle.
Use a fresh staging tree and the public keys for the matching signing keys.
For an isolated test use disposable keys and a disposable guest.

    abi=57e9df598282deb3ba311cb1ec2638b1
    export KEYS RESCUE_KEY SIGN_KEY FIRMWARE_ROOT
    sh pack-repair.sh 1.6.9 /dev/null "$stage/rescue/v1/xiaomi,be7000/1.6.9/$abi"
    sh pack-dashboard.sh "$stage" "$signed_r1_apk" "$signed_r3_apk"

Use /dev/null only for an initial catalog without APK entries. On renewal
supply the complete TSV and retain all applicable legacy recipes. The
Dashboard check occupies the single manual slot in the 1.6.9 catalog.
A second manual row fails the build. The optional detector is tied to the
signed recipe digest. Rebuild and bump both package and bundle revisions
when changing the recipe. Stage all three signed descriptors and the payload before replacing the
Dashboard entries in fixes.json. Add bundle-dashboard for absent packages and
bundle-dashboard-upgrade for installed r1 and bundle-dashboard-r3 for installed r3,
using the exact revisions in dashboard.row (currently 1.0-r5). Preserve the old payloads for rollback. Compare the generated catalog with dashboard.row. Never publish test signatures.

The stock client displays a conditional check even on a healthy router.
The detector filters that plan before confirmation. Both paths recognize
only the original MaoFan 1.3.2 menu by digest. They preserve the remaining
MaoFan files. The repair keeps a private copy of the menu and LuCI config
in /etc/beam-dashboard.XXXXXX. It installs the Vantage panel and Russian
translation if missing. The optional Vantage theme is a separate package.
Refresh LuCI after applying. Reinstalling MaoFan can recreate the conflict.

In a disposable guest verify the effective admin/dashboard route, not just
the package state. Test a clean installation, a modified menu, a changed
plan after scan, an unavailable package feed and an invalid signature.
Check that the menu survives failed installs. Repeat with the Vantage theme
selected and verify the route and theme again after a reboot.

The r3 package checks the fix manager files, APK error flags, current theme
stylesheet and Vantage menu and view. It reports the absence of optional
Vantage on Slim without offering to install it on a healthy system.
Removing r3 restores both original LuCI and shell files from /rom through
the merged filesystem. The signed removal hook includes the exact release
copies for 1.6.9 guests without /rom. Removing r1 alone can hide the stock
executable. Installing r3 on such a router restores access.

Verify both upgrade paths with the release keys in a disposable guest.
Mount OverlayFS over /usr/sbin and /www/luci-static/resources/view,
then compare both files with /rom after removal and again after reboot.
Check the active theme and Dashboard after reinstalling. Verify the three
plans are mutually exclusive and disappear after installation.


Repeat on a migrated extroot. Start with all applicable 1.6.8 fixes,
including beam-fixes r30, and preserve the APK database and upper layer.
Run beam-169 on the 1.6.9 root. Before installing, verify that APK still
lists r30 as owner of /usr/sbin/beam-rescue and that mountinfo shows
the ROM copy bound over it. A clean 1.6.9 root alone misses both cases.

The r3 pre-install and pre-upgrade hook handles only the two diagnostic
files if their mounts match the migration log, legacy table and ROM inode.
The APK replaces overlapping files owned by beam-fixes below 1.6.9.
Do not force overwrites or remove beam-fixes. Verify installation in the
Beam WRT page, remove beam-rescue-dashboard in Software and compare the
installed package list with the pre-install list. Reboot with the same
extroot, compare both diagnostic files with ROM and repeat installation.
An unrelated bind mount must remain intact.

## Repairing migrated 1.6.8 fixes on 1.6.9

The new image runs beam-lite before romsync. The legacy-fixes.sh list mode
checks the model, ABI and live files against ROM. Known superseded revisions
of be7000-addons-fix, be7000-mlo-fix, beam-fixes and luci-app-beam-bdf
leave the package database, hook archive and world during migration. The
original metadata remains in /etc/beam-rc5-before. The fallback and retry
paths must not fetch old versions for those features on this image.

On a previously upgraded installation the stock rescue client cannot
offer this plan. Use the signed r5 client for the standalone repair. A broken package database
blocks normal bundles. In a disposable guest use the signed standalone
client APK with the LuCI package manager. APK can return the number of
pre-existing errors even when the client installs. Check the installed
version and error list explicitly. Never suppress arbitrary install errors.

Scan and confirm the legacy plan. The client requires a verified catalog,
a matching embedded helper digest, unchanged metadata and idle Wi-Fi profiles.
It runs APK without scripts or network against a temporary database only.
It rejects unrelated failures or changes to other packages and preserves
the old database and world under /etc/beam-legacy.*. No package payload
is deleted. Run another scan for the independent MaoFan menu conflict.
The dashboard plan installs the panel and translation. The theme remains
a separate choice.


### Local 1.6.10 maintenance candidate

Build with `bash scripts/rc5/maintenance-1610.sh <1.6.9-sysupgrade> <output-dir>`
inside the build environment. The input digest and kernel ABI are pinned.
The result is a local sysupgrade test image only.

On a shared overlay, S12 repairs the four known legacy package records before
S13 resumes the reinstall queue. The 1.6.8 migration imports the new ROM
kernel records and queues optional drivers by name. On 1.6.9 the ABI is
unchanged, so the repair runs even when the kernel already matches.
The guard blocks an incomplete migration, a mismatched kernel or repository
and plans that replace installed packages. Missing packages stay queued for
the next boot. Leave inactive module files intact for the previous slot.
Only replace a stale module list when its package checksum and normalized
paths match ROM.

Run `sh scripts/rc5/vm/restore-plan-check` and repeat the upgrade with
the feed unavailable, then available. Verify the queue and APK metadata
before retrying, and check the same overlay again after reboot.
