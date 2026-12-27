# Offline Slim / Beam Guard comparison

Run in an empty directory outside the repository. Use two trusted 1.6.11 sysupgrade images and the matching ARM64 virt kernel with virtio-blk, overlayfs and ext4. The Linux preparation step uses the existing local `local/beam168-check:1` tool image with pulls and networking disabled.

```sh
python3 "$REPO/scripts/guard/tests/metrics/run.py" "$SLIM" "$GUARD" "$VIRT_KERNEL" 5
```

This extracts each ROM into a read-only ext4 VM image, verifies the embedded kernel digests match, and alternates boot order across pairs. Every launch has two virtual CPUs, 512 MiB, no NICs and a fresh tmpfs upperdir. The fixture maps rootfs_data discovery to that temporary volume. Only the guest init harness, mount points and initial board identity are added. No firmware version, service or guard binary is patched.

The measurements in `metrics.json` are guest uptime in seconds, hook and minimal startup times in milliseconds, memory and allocated file space in KiB, and CPU counters in kernel ticks. The startup interval spans the normal no-transaction Guard hooks (when present), overlay setup and launch of ubusd, rpcd and uhttpd through the first LuCI password form on loopback. It excludes kernel startup, full procd boot, radios, flash latency and network services. Uptime has 10 ms granularity. Short runs are noisy. Compare medians and ranges.

After a one-second settling interval the harness samples service CPU counters over two seconds and checks for remaining Guard workers and journal writes. PSS is included when supported by the virtual kernel. After the measurements a separate 8 MiB tmpfs sample and a hard link are copied with the actual clone helper. Space on physical flash depends on the overlay contents, filesystem and compression.

An optional offline browser check needs playwright-core and Chrome. Run `node "$REPO/scripts/guard/tests/metrics/refresh.cjs"` to exercise the recovery UI with simulated RPC state changes, including stale confirmation. It does not test real authentication or hardware.

## CPU routing under load

The tools container needs arm64 GCC and static libc. The virt kernel needs CONFIG_TUN=y. After the idle interval the guest forwards IPv4 datagrams between two isolated TUN endpoints for two seconds, with a second LuCI login-page fetch during forwarding. Each 1400-byte datagram must arrive in order, with a valid IP checksum, TTL reduced from 64 to 63, and otherwise unchanged contents. No host interface or external route is used. The result measures this synthetic kernel path, including userspace copies. It excludes Wi-Fi, NAT, physical links and hardware acceleration. The resulting ARM64 test executable is saved as forward for the optional dual-slot workload. It is never packed into the firmware.

Memory growth compares two snapshots within each boot, before preinit and after the idle interval. The used estimate subtracts free memory, buffers, cache and reclaimable slab from total RAM, adding back shmem. The resident subtotal sums anonymous pages, shmem, unreclaimable slab, kernel stacks, page tables and per-CPU allocations. This subtotal excludes other allocations. Service PSS measures just ubusd, rpcd and uhttpd. Do not add these overlapping figures. The output includes min, median and max paired changes and aggregate CPU ticks per million forwarded packets. A quiet host and alternating order reduce noise but do not certify a hardware memory or throughput limit.
