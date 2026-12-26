# 1.6.9 Slim for Xiaomi BE7000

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

This path does not support the ubootmax / maxpart 108.5 MiB layout. It inherits the pinned 1.6.9 layout helper and `bigoverlay`, which have no maxpart profile and no three-volume check, and the ubootmax path needs the replacement U-Boot from `bootloader/maxpart/` and its own conversion. Do not install a build from here on a maxpart router. Use the documented flow in [`bootloader/maxpart/`](../../bootloader/maxpart/README.en.md) and the published sysupgrade images instead.

## GitHub Actions

The manual workflow in `.github/workflows/slim169.yml` runs on main for the repository owner. Provision a dedicated ephemeral macOS ARM64 runner with the tools and read-only fixtures above. Set repository variable BEAM_LAB_LABEL to its unique label. Set BEAM_LAB and BEAM_KERNEL_INPUTS to absolute input paths. Protect the firmware-lab environment and restrict runner access to trusted workflows. Use a runner without signing volumes. No release, feed upload or registry push is performed. Only the checksum is added to the step summary.

## Offline signing

On the authorized signing host set RC_SIGNER_VOLUME to the existing isolated key volume for the build command only. The signer runs offline as UID 1000 with a read-only key volume. It verifies temporary signatures, signs each package separately and checks all packages before generating the index. The final filesystem uses its existing release public key. Run verify-candidate.sh with release instead of lab, then run both test scripts as above.

Keep the result private. Only the release and feed subdirectories are candidate outputs. The provisional directory is used to check rejection of the temporary signature. Never distribute the working volume, provisional packages, guest filesystem or logs. A lab volume contains a temporary private key.

The build uses pinned inputs and a prepared toolchain. It does not rebuild every upstream APK. QEMU checks the root filesystem and migration logic on a separate virtual kernel. It cannot confirm the Xiaomi bootloader or Qualcomm radios.
