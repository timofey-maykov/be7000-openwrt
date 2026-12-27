# Beam Guard guest failure tests

Run from an empty directory with a local, trusted `1.6.11` Guard sysupgrade, the corresponding compiled clone helper, the signed pigz 2.8-r1 package and an ARM64 Linux virt kernel. The offline tool image `local/beam168-check:1` must already be installed.

```sh
python3 "$REPO/scripts/guard/tests/crash/run.py" "$IMAGE" "$CLONE" "$PIGZ" "$VIRT_KERNEL"
```

The runner uses the existing test harness and injects two fragments into the disposable guest init script. The source image and helper are mounted read-only during preparation. No physical block devices are accepted. QEMU uses `-machine virt -nodefaults -nic none -no-reboot`, a read-only root and disposable file-backed ext4 images. The existing fake storage functions substitute for UBI discovery, USB selection and the baseline LAN probe. The two partition layouts use the existing synthetic MTD descriptions.

Each case has five VM starts with one persistent pair of virtual disks.

1. Record the APK DB and world checksums, queue the signed package.
2. Check the new generation and pigz, require the first test attempt, then inject a fault.
3. Repeat on the same transaction and require the second test attempt.
4. Verify return to the base generation, empty previous slot in the Guard journal and boot-failed as the reason.
5. Cold boot once more and repeat every recovery check.

The panic branch replaces PID 1 of the QEMU guest with the false applet. The host requires the Linux panic message in the serial log and observes the QEMU process exit. The hang branch blocks guest init in sleep. Only after the expected fault marker and an explicit timeout does the host stop that specific QEMU child. In both cases the runner launches a fresh VM to simulate a hardware reset. These tests measure the rollback decision after a reset. They do not verify a physical watchdog, real flash, USB controllers, Wi-Fi or WAN.

Recovery requires the original file and its hard link and symlink, matching APK checksums, absence of pigz, quarantine of the failed revision, the LuCI login form and Beam Home script on loopback, successful RPC login, and the matching RPC and on-disk state. Logs may include missing nl80211 and service discovery messages from the stripped guest. Only local availability is checked. `cases.csv` records a scenario after both post-recovery boots pass.
