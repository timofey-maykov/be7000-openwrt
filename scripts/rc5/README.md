# Beam WRT Slim for Xiaomi BE7000

The current builder targets 1.6.12. For a historical image use the matching
release checkout and its pins.

## Slim 1.6.12 and PPE r7

The default offline build compiles PPE separately from a copy of the pinned
kernel sources. This keeps the store recipe for 1.6.11 and the kernel ABI
unchanged. Only the target package `kmod-qcom-ppe` moves to `7.3.10-r7`.
The image carries the same APK for offline migration from the stock r6
record on extroot.

To reuse the signed [r12 input set](#slim-1611-rc2) for a local test, set
`LAB` as below. Use an existing Docker volume with the prepared
`src/linux-7.3.10` tree matching `kernel-pins.sha256`.

```sh
export BEAM_RC2_INPUT=/absolute/path/to/rc2-r12/input
BEAM_PPE_LAB_VOLUME=prepared-kernel-volume bash scripts/rc5/rc1-build "$out"
```

This mode mounts the kernel read-only and generates a disposable key.
Keep the resulting image and index in the lab. A signed RC from the r12
fixture requires a separately signed `ppe-r7/kmod-qcom-ppe-7.3.10-r7.apk`
and matching `ppe-r7/packages.adb` beside the original `feed` directory.
The builder verifies both with the release image keys and checks the final
driver hash. Preserve the original fixture and its checksum lists.

The driver tests run against the patched C with simulated registers.
Before rollout, check a direct PPPoE link on tagged VID 848 and an untagged
link. Verify both LCP and full-size MTU 1492 traffic. Confirm that accelerated
TCP sessions close in conntrack, then redial and reload the firewall while
monitoring PPE entries. QEMU cannot validate IPQ9574 packet handling.

### Older scripts on persistent overlays

After mounting the overlay, preinit runs the compatibility check from
`/rom` before starting services. The manifest matches the path and SHA-256
of known old copies. A bind mount exposes the new file for this boot.
The underlying copy stays available to the previous firmware. Local edits,
links, deleted files and existing mounts are left alone.

Record only extracted, verified ROMs. Never collect hashes from a running
router or an external overlay. The current list covers 1.6.8 through
1.6.11, the previous 1.6.12 image and the split helper from commit `02b66df8`.
To include the next release, run this in `scripts/rc5/storage` and review
the new entries before using them.

```sh
python3 rom-scripts.py --record /path/to/verified/root > previous.sha256
LC_ALL=C sort -u -k2,2 -k1,1 rom-scripts.sha256 previous.sha256 > combined.sha256
diff -u rom-scripts.sha256 combined.sha256
```

After review, replace `rom-scripts.sha256` with `combined.sha256`.
The builder drops matches for the current image. The migration guest
copies the old 5 GHz helper and the compatibility service onto a real
overlay and checks both before starting services.

For the isolated regression use `test-extroot-scripts.sh` as `/guest`
with the migration `check` harness on fresh disks. Use the candidate for
both root images. Under `/fixtures`, place the 1.6.11 copies of `beam-169`,
`be7000-extroot`, `be7000-extroot-repair`, `beam-profile`, `beam-bdf`,
`beam-bdf24` and `beam-home-ui` by basename. Add the older
`overlay-files/usr/sbin/be7000-5g-split` from `02b66df8`. Run the guest
phases `old again persist` on both plain and external storage. The same
test must fail with the previous 1.6.12 image.

### Support packages and full feed checks for 1.6.12

Keep the original RC2 kernel fixture pinned. Its package snapshot predates
NetShift 0.9.17 and Vantage r3. For a full build put the current signed
snapshot at `$BEAM_RC2_INPUT/support/{feed,feed.sha256}`. The builder takes
wpad r4 from that tree and checks its offline copy, PPE r7, all 17 configured
indices, APK signatures and index contents against the final rootfs. A
kernel-only fixture still works for offline development. The release check
for a signed RC2 requires the verified feed checksum from the full build.

For a disposable lab run, start from a checkout of the current Pages feed
with PPE r6 for this ABI. Use the lab rootfs with both lab public keys,
PPE r7 and the new signed wpad already installed. Put only the new signed
APKs in the updates directory under the same relative repository paths as
the feed. These are roamd r5 in beam-1.6.0/base, wpad r4 in main-d958caf/base,
Zapret Manager r14 in main-d958caf/beamextras, and both zapret2 and
luci-app-zapret2 1.0.5.2-r3 in main-d958caf/zapret2. Use the
aarch64_cortex-a73 directory for each repository. LuCI compares the full
version including the revision. Upgrade the two packages together.

Direct builds of roamd and zapret-manager-beam must include their package
inventories under /lib/apk/packages so sysupgrade -k can discover them.
Check a clean install and an upgrade from the r2 pair on both storage
layouts. Run the staging commands in the isolated Linux builder with APK 3.

```sh
QA_INDEX_KEY="$disposable_key" bash scripts/rc5/stage-feed "$live_feed" "$root" \
    "$root/usr/share/beam-169/ppe.apk" "$new_snapshot" "$updates"
python3 scripts/rc5/check-support-feed.py "$unpacked_root" "$new_snapshot"
```

The snapshot covers the active package repositories only. Never mirror it
over the full Pages tree. No QA key, QA index or QA image belongs in a
public build. Repeat the checks with release-signed inputs before rollout.

## 1.6.9 Slim

The build is offline. No private key is included. The default mode creates a disposable key for testing.
Run on ARM64 macOS with Docker, QEMU aarch64/HVF, bash and Python 3.

    export LAB=/absolute/path/to/rc169b
    export INCREMENTS=/absolute/path/to/patch-archives
    bash scripts/rc5/run-local.sh "$LAB/new-build"
    bash scripts/rc5/verify-candidate.sh "$LAB/new-build" lab
    bash scripts/rc5/test-all.sh "$LAB/new-build"
    bash scripts/rc5/test-home.sh "$LAB/new-build"

Use a new destination. The first command invokes scripts/linux738/build.sh in an empty Docker volume without network access. The second runs mock slot confirmation, asset comparison and boots a separate virt kernel against the freshly extracted filesystem. The VM log directory is printed on startup. Do not run with Python optimizations, verify.py uses assertions.

## Required local inputs

- Docker image local/beam168-check:1 and read-only Go toolchain volume beam-rc2-go
- INCREMENTS with inc9.xz and inc10.xz, plus linux-7.3.10.tar.xz for VM tests, checked against the SHA256 files here
- LAB/../pr33-b8eacc79 containing tools, inputs, pages and security/feed. The 1.6.4 image and kernel source archive are checked by scripts/linux738/maintenance.sha256
- LAB/compat as specified in scripts/linux738/compat168.sha256 and LAB/../shared-deps-168/feed
- For migration tests LAB/../optional168/vm, LAB/rescue and the 1.6.8 fixtures listed in vm/mkoverlay and vm/mkplus, including the catalog and old package versions. The full migration case requires the signed kmod-ath12k-7.3.8.7.2-r9.apk in LAB/compat alongside beam-fixes-1.6.8-r30.apk

## Maxpart layout

This path does not support the ubootmax / maxpart 108.5 MiB layout. The layout helper and `bigoverlay` it installs are current and include the maxpart profile, and the userspace stage applies `scripts/linux738/qwrt111.patch` and the current overlay, so the three-volume upgrade guard (`lib/upgrade/platform.sh`, `usr/sbin/be7000-update`, `usr/libexec/be7000-backup-space`) is present in these builds. The ubootmax path still needs the replacement U-Boot and its own conversion from `bootloader/maxpart/`. Do not install a build from here on a maxpart router. Use the published sysupgrade images and the maxpart documentation instead.

## GitHub Actions

The manual workflow in `.github/workflows/slim169.yml` runs on main for the repository owner. Provision a dedicated ephemeral macOS ARM64 runner with the tools and read-only fixtures above. Set repository variable BEAM_LAB_LABEL to its unique label. Set BEAM_LAB and BEAM_KERNEL_INPUTS to absolute input paths. Protect the firmware-lab environment and restrict runner access to trusted workflows. Use a runner without signing volumes. No release, feed upload or registry push is performed. Only the checksum is added to the step summary.

## Offline signing

On the authorized signing host set RC_SIGNER_VOLUME to the existing isolated key volume for the build command only. The signer runs offline as UID 1000 with a read-only key volume. It verifies temporary signatures, signs each package separately and checks all packages before generating the index. The final filesystem uses its existing release public key. Run verify-candidate.sh with release instead of lab, then run both test scripts as above.

Keep the result private. Only the release and feed subdirectories are candidate outputs. The provisional directory is used to check rejection of the temporary signature. Never distribute the working volume, provisional packages, guest filesystem or logs. A lab volume contains a temporary private key.

The build uses pinned inputs and a prepared toolchain. It does not rebuild every upstream APK. QEMU checks the root filesystem and migration logic on a separate virtual kernel. It cannot confirm the Xiaomi bootloader or Qualcomm radios.

## Slim 1.6.11 RC1

The manual `.github/workflows/slim1611.yml` job runs on the protected ARM64 lab runner on main. It has read-only access, uses a disposable feed key and does not publish. Prepare the same offline LAB fixtures as for 1.6.9, the XFRM SDK volume recorded in `../maofan169/x1611/sdkvol` relative to LAB, and a directory BEAM_RC_FIXTURES matching `rc1-inputs.sha256`. The Image fixture is the separate ARM64 virt kernel. Keep all inputs outside Git.

```sh
export BEAM_RC_FIXTURES=/absolute/path/to/fixtures
export LAB=/absolute/path/to/lab
export RC_SIGNER_VOLUME=''
out=$(mktemp -d)/build
bash scripts/rc5/rc1-build "$out"
bash scripts/rc5/rc1-check "$out"
```

For an authorized private RC, pass the existing signing volume only to rc1-build. The isolated signer verifies 192 provisional APKs and reindexes them. The build compares package metadata across both phases and verifies the new index and signatures using the image keyring. No private key belongs in the build context. The firmware file has a SHA256 checksum. Signing the APKs does not sign the sysupgrade archive.

After testing the signed build, run the following from the source tree. Review the image digest and the four kernel pins before updating the registry. Do not pin a disposable build.

```sh
python3 -B scripts/beam-store/pin_release.py "$out/beam-1.6.11-slim-rc1.bin"
python3 -B scripts/beam-store/pin_release.py "$out/beam-1.6.11-slim-rc1.bin" --write
```

Only the signed target feed, final image, release metadata and checksums belong in a candidate directory. Keep provisional packages and test machines out. The runner does not need the stock bootloader dump, device backups or network access to a router.

## Slim 1.6.11 RC2

Use the offline r12 input directory. The RC1 archive still supplies the pinned
FIT. Its ABI and kernel build inputs are unchanged. Use a separate directory
for the new signed target feed and manifest. Keep the original RC1 directory
and `rc2-inputs.sha256` intact. The new set must match
`rc2-r12-inputs.sha256` and contain exactly one native kmod-ath12k package
(`7.3.10.7.2-r12`). The trial package and its init script are excluded.

To prepare the offline inputs, verify RC1 against `rc2-inputs.sha256` and
`feed.sha256` first. In a copy, replace the target ath12k APK with the
verified signed native build, rebuild and sign the target packages.adb, and
use the matching modules.py manifest. Refresh the target sha256sums.txt
and the sorted feed.sha256 list. Reuse the verified signed index for
subsequent builds. Image assembly needs no signer and checks the installed
driver version before packing the root filesystem.

```sh
BEAM_RC2_INPUT=/absolute/path/to/rc2-r12/input bash scripts/rc5/rc1-build "$out"
python3 -B scripts/beam-store/pin_release.py "$out/beam-1.6.11-slim-rc2.bin"
bash scripts/rc5/rc1-check "$out"
```

The final line of rc1-check still names the original RC1 suite. Verify the image digest in the output directory. Rebuild the kernel and sign fresh packages instead if kernel inputs change. Do not change the RC1 pins to accept a different build.

### BE7000 Wi-Fi defaults in 1.6.11

The Slim builder places the board data previously offered by the Xiaomi
trial under `/lib/firmware/updates`. The kernel prefers these files to the
package originals. The builder verifies both full containers and the separate
split/MLO board file. A new firmware package or kernel search order needs
review before changing the pins. Per-device calibration and the drivers stay
unchanged.

The LuCI trial now selects the previous Beam WRT data for one band. The
existing confirmation timeout returns an unconfirmed trial to the new
default. This timer does not cover first boot of the default profile.
The 2.4 GHz trial requires a reboot. Split and MLO keep using board 0x1008.
A saved Xiaomi choice from a previous image already matches the new default.

`rc1-check` runs `vm/bdf-test` against the unpacked image with simulated
radios. On hardware check a cold boot, both APs, a confirmed and an expired
trial, roaming and the throughput of the second mesh node separately.
