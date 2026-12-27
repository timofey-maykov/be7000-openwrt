# Check module sources in RAM recovery

Run from an empty directory. Supply the trusted lab firmware and the directory of matching ARM64 7.3.10 virt modules with its Image file. An offline Linux tools image named local/beam168-check:1 and qemu-system-aarch64 must be installed.

```sh
bash "$REPO/scripts/guard/tests/safe-modules/run" "$IMAGE" "$VIRTMODS"
```

The disk preparer extracts the firmware, injects only the test init and the guard test harness storage functions, and adds matching virt modules in paths absent from the firmware. Virtual disks are disposable copies with QEMU snapshot mode. No NIC, host devices, external modules or production paths are used.

The controls intentionally load a lab xfrm_algo from the old upperdir in separate guests and run modprobe xfrm_user. Each test starts again with no modules preloaded. A rollback with a missing backup must enter the stock recovery hook. The real ramoverlay pivot must produce a temporary root, with the old volume still present as a negative control. Inert marker files and symlinks in the old upperdir must not affect loader lookup or service startup entries. The test compares init scripts, module lists, module files and symlinks against ROM. Normal modprobe must fail to resolve xfrm_user because its valid dependency exists only on the old disk. The native kmodloader must then process a dedicated ROM autoload directory and activate sit and both dependencies from the virtual kernel build.

These tests cover normal lookup after the fallback. They do not test a physical NAND controller, actual USB attachment, Wi-Fi firmware, or an administrator deliberately specifying an absolute path to a module.
