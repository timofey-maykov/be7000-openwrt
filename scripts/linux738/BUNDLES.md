# Signed package transactions

Use the manager built into 1.6.9 or the one-time 1.6.8 r30 backport.
A bundle descriptor is a signed data APK. The manager extracts it into a private directory and never installs it.
The primary package and dependencies remain regular signed APKs. Only trusted maintainers may sign packages.
Review every lifecycle hook as root code. Never put commands, executable URLs or credentials in the catalog.

## Building a descriptor

Supply a signing key outside the checkout and a directory containing only the release public key named beam-1.6.0-local.pem.
The example upgrades an existing app and adds one missing dependency. Replace the APK paths with reviewed files.

    FIRMWARE_ROOT=/build/root \
    SIGN_KEY=/keys/signing.key KEYS=/keys/public sh scripts/linux738/pack-bundle.sh \
      1.6.8 bundle-network 2.1-r4 1 ./feed \
      ./app-old.apk ./app-new.apk - ./dependency.apk

From a build directory the packer automatically reads root/etc/be7000-release and firmware.manifest when present.
Explicit FIRMWARE_ROOT or FIRMWARE_MANIFEST paths disable this directory lookup.
Use the unpacked target root, including etc/be7000-release and lib/apk/db/installed.
If the installed database is absent, also set FIRMWARE_MANIFEST. An ABI alone cannot identify the kernel revision.
The packer checks VERSION against RELEASE and KERNEL against the installed kernel record.
Alternatively, set FIRMWARE_MANIFEST to the target build's firmware.manifest (kernel-VERSION~ABI-rN).
A module-only build can infer the kernel from signed APK dependencies without either file.
Each kmod, including every rollback APK, must pin the exact same kernel version, ABI and revision.
All supplied sources must agree. For userspace-only bundles without a kernel pin, supply the root or manifest.
Only the root identifies the release itself. Always supply it when checking the release label matters.
The packer accepts future releases and prereleases. The target must still support the bundle manager.
Run sh scripts/linux738/test-pack-bundle.sh with apk-tools v3 and OpenSSL to test with temporary signing keys.

Pass old/new APK pairs in order, primary first. A dash requires absence and authorizes a fresh installation.
Use a fresh primary only for explicit opt-in fixes. For existing optional apps supply the previous APK.
All input versions must match the actual device, including dependency versions.
Use distinct IDs for alternative upgrade paths. The release, board, kernel ABI, ID, revision, reboot bit and payload hashes are signed.
The ID suffix allows 1–24 lowercase letters, digits or hyphens and must start with a letter or digit.
Up to eight bundles per release, twelve packages per transaction, 16 MiB per APK. Kernel modules require reboot and matching kernel dependency.
Core package manager, init, base system, installer and remote access components stay on their dedicated paths.

## Publication order

1. Stage files under feed/fixes/RELEASE/. Validate signed payloads, descriptor and rollback on a disposable root. Keep prior versions available.
2. Add a fixes.json entry with model, release, abi, pkg (bundle-network), version (2.1-r4), installedOnly true,
   reboot matching the signed bit, sha256 of the descriptor, and localized title, summary and text arrays (ru/en/zh).
   The installedOnly flag means a positive eligibility report is required even for a fresh installation.
3. Publish the catalog last. Never overwrite a published revision. Pause or remove a faulty target, then issue a new revision.
4. Test an eligible device, an unrelated device, stale confirmation and a successful post-install sync.
   Bundles have independent confirmation in LuCI. The legacy batch only handles standard fixes.

## Recovery boundaries

Before writing, the manager verifies payloads, previous packages, installed versions, free space, APK simulation and radio state.
It backs up /etc/config and /etc/apk/world in private RAM. A failed transaction attempts a local downgrade and removal of new packages.
It refuses unplanned package changes. If rollback fails, inspect the retained transaction in /tmp/beam-fixes before reboot.
An APK hook that edits other paths, creates config files or changes service state must provide its own reversible migration.
Power loss, unbootable firmware, flash layout and bootloader changes require separate recovery procedures.

### Beam WRT 1.6.8 r30 Wi-Fi trial

Install the BE7000 r8 to r9 ath12k bundle separately in LuCI. The driver loads on reboot.
The manager records enabled hostapd bands and verifies the previous signed APK in
/etc/beam-ath-trial before switching packages. If there are no active APs there is
no band to monitor. If an AP exists but no band can be identified, installation stops.

The service checks for previously active bands until system uptime reaches 200 seconds.
A missing band triggers an offline downgrade and one restart. An interrupted trial
triggers recovery on the next boot before normal module loading. Recovery checks the
board, release, ABI and installed driver version.

Check /etc/beam-ath-result after the trial. Confirmed means the APs started. It does
not measure client roaming, internet connectivity or throughput. Restored means the
previous package was put back. On failure the service retains the backup without
requesting a restart. This requires a bootable system, the same writable overlay
and a working procd shutdown handler. Firmware slots are unchanged.

### Reproducing the 1.6.8 driver checks

Start with the ath-backports source from the 1.6.4 Linux 7.3.8 archive and the
BE7000 1.6.8 build configuration. From the repository root, set BP to that
source directory. Apply the r8 changes first, then the station flush patch.

    for patch in ppdu regulatory roam; do
        patch --batch -F0 -d "$BP" -p1 < "scripts/linux738/ath12k-$patch.patch" || exit 1
    done
    sh scripts/linux738/test-ath12k-roam.sh "$BP"

The test compiles the flush logic from the patched driver with simulated
queues. It covers 64 outstanding packets, frames owned by a different station,
incomplete accounting, late completions, group traffic and MLO fallback.
Measure real handoff latency separately on hardware.

Build against the matching 7.3.8 kernel and Module.symvers. Verify the module
ABI and undefined symbols. Replace only ath12k.ko and ath12k_wifi7.ko in the
r8 package payload. Retain the kernel dependency, metadata and lifecycle hooks,
bump the package revision to r9 and sign it. Use pack-bundle.sh with release
1.6.8, ID bundle-ath12k, version 1.0-r9, reboot bit 1 and the signed r8 and r9
packages in that order. Keep the ordinary 1.6.8 feed target at r8 so that
devices without r30 do not install r9 outside the guarded transaction.
