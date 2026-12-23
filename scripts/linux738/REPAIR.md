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
