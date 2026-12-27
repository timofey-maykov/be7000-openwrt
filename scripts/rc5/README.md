# Beam WRT Slim for Xiaomi BE7000

For 1.6.11 use the [native ath12k r12 procedure](#slim-1611-rc2). The build directory names identify the input sets. The first sections document older releases.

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
