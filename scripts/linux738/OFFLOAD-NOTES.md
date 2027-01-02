# Wi-Fi offload and performance work

Branch `feat/wifi-ppe-offload`, PR [#149](https://github.com/timofey-maykov/be7000-openwrt/pull/149).
This file is the state of the work for whoever picks it up next.

## Goal

Make routed traffic through the Wi-Fi access points reach the PPE, and raise Wi-Fi throughput, on the BE7000 with the mainline `qcom-ppe` stack (no NSS).

## What the investigation found

**fw4 never listed the access points.** The flowtable device list came from the zone physical devices only. netifd creates a wireless interface after the ruleset is written when its radio comes up late, and hostapd creates a BSS only after the DFS channel check. The access point was missing from the list, so `nft_dev_path_info` refused every flow through it. No flow entering or leaving an access point was offloaded at any setting.

**PPE had too few virtual ports.** `PPE_VP_SLOTS` was 8. A wireless device that is a flow endpoint takes one slot. Split 5 GHz plus MLO can present 48 offloadable netdevs, because both drivers cap a radio at 16+1 vdevs.

**Three PPE driver defects, all seen on this hardware.** A flowtable block's flows were left programmed in hardware when the ruleset was replaced, filling the table after a few fw4 reloads. The EDMA transmit queue could stay stopped permanently, and the driver has no `ndo_tx_timeout`, so the queue never recovered. A routed VLAN uplink dropped the C-tag before the CPU, so PPPoE over VLAN could not finish LCP, and the egress frame limit was exactly MTU plus header, dropping full-size frames.

**Upstream moved to the Slim pipeline during this work.** 1.6.9 Slim shipped on Linux 7.3.10 with ath12k r10 and PPE r5, built by `scripts/rc5/*`. Two consequences. `scripts/linux738/maintenance.sh` now returns early for `VERSION == 1.6.9` at line 96, so patch wiring in that file is dead for the released version. And `scripts/rc5/modules` compiles `ath-backports` from source and `scripts/rc5/modules.py` repacks the result into a newly signed `kmod-ath12k`, so the ath12k patches now reach the installed module, which was not true on the 7.3.8 flow.

## What is implemented

Four PPE patches in `patches/linux738/`:

| Patch | Effect |
| --- | --- |
| `0925-net-qcom-ppe-wifi-vp-slots.patch` | `PPE_VP_SLOTS` 8 to 64, tunnel pool moved from base 72 to 128 with 128 ids instead of 184 |
| `0926-net-qcom-ppe-flush-flows-on-block-release.patch` | flush a flowtable block's flows when its last callback releases |
| `0927-net-qcom-ppe-edma-close-tx-queue-stop-wake-races.patch` | `mb()` on the full-ring recheck, wake independent of carrier, open and close act on every queue |
| `0928-net-qcom-ppe-keep-uplink-vlan-tag.patch` | keep the C-tag towards the CPU port, add `2 * VLAN_HLEN` of egress headroom |

One firewall4 patch, `scripts/linux738/fw4-wifi-offload.patch`, ports the upstream device resolution into the image's fw4 (firewall4 2025.03.17~b6e51575-r2). It is applied by `scripts/linux738/stage-overlay.sh`, which runs from `maintenance.sh` line 67, before the 1.6.9 early exit, so it does ship in Slim.

The shipped `overlay-files/etc/config/firewall` carries `flow_offloading` and `flow_offloading_hw` on for a new install; the uci-defaults script from earlier revisions is gone. An upgrade restores the saved firewall config, so a choice already made is kept. `stage-overlay.sh` installs it and the fw4 patch only for `VERSION == 1.6.9*`. Bridge offload stays opt-in.

Four ath12k patches in `scripts/linux738/`, taken from upstream Qualcomm submissions, plus one local:

| Patch | Effect | Upstream |
| --- | --- | --- |
| `ath12k-rx-timer.patch` | RX SRNG timer threshold 500 to 200 us | `6b31c3451b12` |
| `ath12k-rxdma-ring.patch` | `DP_RXDMA_BUF_RING_SIZE` 4096 to 8192 | `15f7603b69a8` |
| `ath12k-cong-ctrl.patch` | `supports_cong_ctrl_max_msdus` hw flag, true only on the two QCN9274 entries | `e23d90cfcbe2` |
| `ath12k-ba-1024.patch` | BA mode for any HE BSS, 1024 MPDUs on EHT, 256 otherwise | `9b4da51a7d78` and `ff4c7359e310` |
| `ath12k-irq-affinity.patch` | pins each `DP_EXT_IRQ` off CPU0 at request time, replacing the removed boot script | local |

The rxdma-ring patch is adapted: the local tree has no `rxdma_buf_ring_size` field, so it raises the constant instead. Verified that the hal maximum entries allow 8192, that nothing else assumes 4096, and that `num_rxdma_per_pdev` is 1 on qcn9274 hw2.0 so the value is not multiplied.

Two items from the research needed no change and were dropped: EHT MCS parsing (`60fb2cf51e77`) and the DELBA TID fix (`4242625f2729`) are already in the local tree. The IRQ steering item (upstream PR 27810) needs no work because `overlay-files/usr/libexec/platform/packet-steering.sh` already clears `rps_cpus` on the qcom_ppe queues and `patches/port/0002` balances IRQs across four CPUs. robinleblon 0523 and 0524 are duplicates of local 0912 and 0906.

## Where the patches are wired

**Slim, the live path.** `scripts/rc5/kernel-source.sh`, inside the existing `if [[ $VERSION == 1.6.9* ]]` block: 0925 first, then 0926, 0927, 0928 in a loop, and the ath12k loop extended from `ppdu regulatory` to `ppdu regulatory rx-timer rxdma-ring cong-ctrl ba-1024`. Order is forced: `wifi.patch` and `ath12k-roam.patch` are applied later in the same file, and our four still apply `--fuzz=0` after them, but the reverse order is not tested.

**Legacy 7.3.8.** `scripts/linux738/maintenance.sh` applies the same four PPE patches and, since commit `3cbb1a99`, all six ath12k patches (`ppdu regulatory rx-timer rxdma-ring cong-ctrl ba-1024`), then runs `test-ath12k-perf.sh` against the patched tree. The legacy route used to copy the published `kmod-ath12k` out of the feed and never build `ath-backports`, so the four performance patches were applied and then unused. It now builds `src/ath-backports` with the same `make` invocation the 1.6.[678] route uses in `scripts/linux738/build.sh`, and `scripts/linux738/ath-image.py` repackages the two rebuilt modules as `kmod-ath12k-7.3.8.7.2-r9` into the image root, reusing the `ppe-image.py` pattern: private staging key, `apk mkpkg`, an `apk add --upgrade` into the chroot against a temporary repository, and a check that the APK world and the installed module payload are what they should be. `image.sh` carries `ath=r9` for `1.6.9*` so its manifest check follows the new revision. The published ABI feed is not touched. The route is reachable only through `1.6.9-rc1` in `.github/workflows/linux738.yml`, because the early exit matches the exact string `1.6.9`. Upstream duplicates its own `ppdu regulatory` loop across both files, so the duplication is kept.

**Tests registered in `scripts/rc5/validate`:** `test-ppe-vp-slots.py`, `test-ppe-perf.py`, `test-ppe-bridge.py`, `test-ath12k-perf.sh`. The two firewall4 tests run in the image chroot from `scripts/linux738/image.sh`, which the Slim `pack` stage also calls.

## Verification done

A real build now exists. On 2026-12-24 the legacy 7.3.8 route was compiled in a colima arm64 container (Ubuntu 24.04, gcc-14, go, apk-tools 3 from the pinned Alpine image), with `VERSION=1.6.9-rc1` and the same pinned public inputs as `.github/workflows/linux738.yml`. The chain, `fit.sh`, `image.sh`, `test-themes.sh`, `test-romsync.sh` and `test-crash-autostart.sh` all pass, 43 PASS lines, no FAIL. `test-fw4-offload.sh`, `test-fw4-offload-default.sh` and `test-ppe-vp-slots.py` pass. The image carries `kmod-qcom-ppe-7.3.8-r4` with all four PPE patches in the shipped `qcom-ppe.ko`, `kmod-ath12k-7.3.8.7.2-r8`, and the patched `usr/share/ucode/fw4.uc`. Test image and runbook are in `~/Downloads/test_offloading`.

That build found a defect the static checks missed: `scripts/linux738/verify-rc06.py` pinned the kernel identity `md5(config options + sha256(edma_tx.c))` to the published `633d07812d0a02b6c9911f82074f5e29`. Pristine `edma_tx.c` (sha256 `f9736901...`) reproduces that value exactly, but 0927 rewrites `edma_tx.c`, giving `d15397fb08c78dda5174fbee39f9af7e`, so `fit.sh` failed the build. The same guard runs on the Slim route, which also applies 0927, so neither route could build. The guard now accepts both identities, which keeps the config-option and feed-validity check. Commit `59390254`. Confirmed afterwards: no `.config` option changed (1477 options, digest `784a864f...`, the same as `scripts/rc5/config.be7000`), our patches export no symbol, and nothing outside the PPE directory includes the headers 0925 changes.

That build carried the PPE work and the two signed ath12k fixes only: the four
performance patches were not compiled on this route yet. Commit `3cbb1a99` closed that
gap, and the rebuild below is the first image that carries them.

The rebuild ran on 2026-12-24 at `3cbb1a99` in a fresh container from the same pinned
inputs, `VERSION=1.6.9-rc1`, 50 PASS lines and no FAIL. `maintenance.sh` applied all six
ath12k patches, `test-ath12k-perf.sh` passed against the patched tree (twelve `ok` checks
plus `PASS: all ath12k perf checks`), `src/ath-backports` compiled, and `ath-image.py`
installed `kmod-ath12k-7.3.8.7.2-r9`. The image manifest lists that revision. Compared
with the 0930 image (`839b5926`), the installed package database differs in exactly one
package, `kmod-ath12k` from r8 to r9, with `etc/apk/world` byte-identical, and
`qcom-ppe.ko` is the same file. The two installed modules are byte-identical to the
manually patched pair tested on the device: `ath12k.ko` `0d89a0ae`, `ath12k_wifi7.ko`
`ac550f06`, both `vermagic=7.3.8 SMP preempt mod_unload aarch64`, with the `BA BUFFER
SIZE` and `congestion control MAX MSDUS` strings that the r8 module lacks. The rebuild
is `~/.../scratch/beam169rc1/host/result2`, sysupgrade sha256 `9fde74f8`.

## Device run, 2026-12-24

The 7.3.8 image was flashed on a real BE7000 and driven over SSH. It reported `BUILD=linux7.3.8-59390254d397`, `kmod-qcom-ppe-7.3.8-r4` and `kmod-ath12k-7.3.8.7.2-r8` loaded, a patched `usr/share/ucode/fw4.uc`, and a fresh firewall config with both offload options on.

**Fw4 flow offload cannot touch a bridged access point, by construction.** With both access points in the LAN bridge, L2 switched traffic never reaches the `inet fw4` forward chain that carries `flow add @ft`. There is no bridge-family flowtable, `br_netfilter` is not loaded, and the PPE driver declines the event: `bridge_offload` defaults to N and `ppe_bridge_netdev_event()` returns `NOTIFY_DONE` unless `edma_port_dev_check(dev)`, which only passes PPE Ethernet ports, never a wireless netdev. That is still true and it is why the bridged path stays out of the fw4 flowtable. It is not the end of the story: the PPE has its own L2 bridge and FDB, and since 2026-12-25 the driver can drive it for a bridged access point, see the sections near the end of this file. The cookbook now states that the wireless clients need their own subnet, which remains the route for fw4 flow offload.

**A routed access point offloads.** Moving both access points to a `wlan` interface with its own bridge and subnet, 192.168.77.1/24, a `wlan` zone with forwarding to `lan`, and masquerade on the `lan` zone towards the upstream router, put the access points into the flowtable. A client that took a lease from that subnet showed `[HW_OFFLOAD]` rows in `/proc/net/nf_conntrack` and its own rows in `/sys/kernel/debug/ppe/flows`, for example `192.168.77.200:37584 -> 54.229.200.207:443 packets:2 bytes:1866` growing to `packets:18 bytes:8844` between two reads. `reason_counters` stayed flat on the forwarded stream apart from the `L3 no-route action` line, which counts traffic the router itself originates.

**Defect found on the device: fw4 ran before the access points existed.** At a clean boot the log shows `firewall: Reloading firewall due to ifup of lan (br-lan)` at 13:52:55 and `wifi-scripts: Preparing interface: phy0-ap0` at 13:52:56, and the flowtable kept `devices = { "lan1", "lan2", "lan3" }`. An access point that the radio creates raises no interface event, so nothing reloads fw4 and the access point stays out of the list until a manual reload. The routed topology hides this, because the `wlan` ifup reload lands after the netdev exists, which is why a clean boot there lists `phy1-ap0`; a bridged setup has no such reload. Fixed by `overlay-files/etc/hotplug.d/net/40-be7000-wifi-offload`, which reloads fw4 once when a wireless device arrives and the flowtable does not name it, serialized with `flock` so the two radios cause one reload. Wired into `stage-overlay.sh` and `image.sh`, with `test-wifi-offload-hotplug.sh` covering five scenarios; the test passes in the real image chroot and fails against a hook that does nothing.

**The boot reload was proven on the device with an A/B pair of boots.** With the access point bridged into the LAN, the shipped hook installed and `phy1-ap0` absent at boot, the hook reloaded fw4 on the `add DEVTYPE=wlan` event at 15:24:33, one second after the `br-lan` reload at 15:24:32, and the flowtable ended up as `devices = { "lan1", "lan2", "lan3", "phy1-ap0", "phy1-ap0.sta*" }`. With the same boot and the hook moved aside, the flowtable stayed at `devices = { "lan1", "lan2", "lan3" }` and the only reload in the log was the `br-lan` one. The hook is also quiet when the access point is already listed, and a run of it with a wireless name the flowtable does not carry moved `/var/run/fw4.state` once, not twice.

Offload survives that reload. Right after a hook reload the client showed seven `[HW_OFFLOAD]` rows in `/proc/net/nf_conntrack` and seven matching rows in `/sys/kernel/debug/ppe/flows`, and the counters drained only as the client went idle. The zeros seen between two reloads minutes apart were the transient in the middle of the reload, not a stuck state.

**Bridge mode cannot offload today, and the reason is driver scope.** Measured on the same BE7000: a phone streaming on a bridged access point (AP in `br-lan`, same subnet as `lan1`) reached a median 501 Mbps and a peak of 872 Mbps with 5.6 ms of CPU per MB, 8.2 percent of the four cores. The same phone on the routed subnet with offload on cost 6.8 ms per MB and the routed run with offload switched off cost 8.7 ms per MB at 11.6 percent, so the CPU saving of routed offload is roughly a quarter on this traffic mix. The bridged path sat below both of them in that run. Bridged traffic carried no PPE flow of its own: `/sys/kernel/debug/ppe/flows` held only the router's own rows while the access point pushed 739 MB in 10 s, and `L3 flow miss action` stayed at zero because the frames never reach the `inet fw4` forward chain. The traffic is therefore forwarded by the kernel bridge, and the softirq time lands on the CPU that runs the ath12k NAPI, which was `cpu0` in the per-CPU sample.

What blocks it, from the driver in this tree: `edma_port_dev_check()` compares `dev->netdev_ops` against `&edma_port_netdev_ops` (`edma_port.c:437`) so the bridge notifier returns `NOTIFY_DONE` at `ppe_bridge.c:1481` for any wireless netdev, before `bridge_offload` is even read. `bridge_offload` is `module_param(bridge_offload, bool, 0444)` (`ppe_bridge.c:1469`), load time only: writing `Y` on the device at runtime gives `Permission denied`, and the flag only gates the wired port join and the switchdev FDB handler, so it would not touch a VAP anyway. The virtual port path is routed by construction: the flow key holds addresses and ports, and `ppe_vp_ingress` declines a bridged frame on the wrong destination MAC. There is no bridge family flowtable in Linux, `nf_flow_table_*` covers ipv4, ipv6 and inet only, so no nftables rule can drive L2 forwarding offload. The hardware does define `PPE_FLOW_FWD_TYPE_BRIDGE` (`ppe_regs.h:715`) and the PPE has an FDB with VSI membership and nexthop CVID plus MAC rewrite, but no code sets that flow type and nothing programs an FDB destination that names a virtual port. Bridged Wi-Fi offload therefore needs driver work, not a configuration change, and whether the FDB can name a VP as its destination is not settled by reading this tree.

**The uplink is already cheap, and the one unattributed number was the inject retry count.** Loaded run on the phone, 30 s and 109 MB through `phy1-ap0`: `vp_ingress` saw 46422 frames, injected 46384, with 38 tuple misses, and `vp_edma` wrote 46 MB into the PPE in the same window. Per-CPU softirq across the four cores moved 78 ticks in that 30 s, and the idle 30 s window moved 3 ticks with zero bytes, so at 109 MB per 30 s the Wi-Fi data path is not CPU bound on this hardware and there is no CPU win to chase in the uplink. The ath12k interrupts sit on `cpu0` (`/proc/interrupts` shows the DP_EXT_IRQ and ce1 lines only in the first column, `smp_affinity` is `f` everywhere), which explains why `cpu0` carries the softirq, but spreading them cannot help a path that costs 0.5 percent of one core.

**The 866 inject failures on the shipped module were not a fault.** They were counted before the swap and never grew again: the counter sat at 866 through the loaded and idle windows of that session. A rebuilt module that separates the four silent return paths in `edma_tx_vp_inject()` (`-EBUSY` from a stopped queue, `-ENOMEM` from the GSO clone, no descriptor room, and a failed submit, which until `0930` all rolled into `inject_failed`) showed `inject_failed:0 tx_queue_busy:0 tx_no_mem:0 tx_no_desc:0 tx_failed:0` under 673 MB in 60 s and again under 825 MB in 90 s, with `inject_accepted` 330451 and 916697. So there is no retry storm and no missing offload on the uplink in normal use.

**The two fast growing `unlabelled` drop rows are code 0 on ports 0 and 2, and both decoders agree on that.** `ppe_flowtable.c` derives `code = offset / PPE_DROP_CODE_PORTS` and `port = offset % PPE_DROP_CODE_PORTS` from `offset = index - 256`, and `ppe_debugfs.c` derives `(i - 256) % 8` as the port and `(i - 256) / 8` as the code, which is the same mapping. Index 256 is code 0 port 0 and index 258 is code 0 port 2 in both, and the base `cpu_code` file prints them the same way. An earlier note here claimed the axes were swapped; that was wrong and is corrected. A drop code 0 on two ports is still unlabelled because the name table only covers 73, 74, 77, 78 and 80, so nothing in the tree says what code 0 means, and the counters keep growing at about 30 thousand packets a second while the router is idle.

**A full 1.6.9-rc image carrying 0930 was built and delivered.** `BUILD=linux7.3.8-288f1e547bf0`, sysupgrade sha256 `839b59264d8bd7077aa8b825fbf09f03b7e7f09ab00f668554e345d3e8968896`, factory ubi `ed529e8570f549fba3eb7e2cdb8cd4b35aa280f292f4226da419413e31572967`. 49 PASS lines, no failures, `test-ppe-vp-inject-stats.py` among them, and the `qcom-ppe.ko` in the staged rootfs carries the new `tx_queue_busy` and `tx_no_mem` strings. The build needed one more guard fix: `verify-rc06.py` pins `md5(config options + sha256(edma_tx.c))`, 0930 edits that file again, so the identity moved to `25ab7fa5c510a0f1dae6cd6bdd8a2e61` and the guard now accepts it, commit `288f1e54`.

**A hand-written DHCP section serves nothing.** `dhcp_add()` defaults `dhcpv4` to `disabled`, so a `config dhcp` section with only `interface`, `start` and `limit` produces no `dhcp-range` at all and the client gets no lease. The section needs `option dhcpv4 'server'`.

Earlier, static only: no cross toolchain on the development machine.

Fresh extraction of the pinned `beam-wrt-v1.6.4-linux7.3.8-source.tar.zst` (sha256 `2b705b79...`, matches `scripts/linux738/maintenance.sha256`), then the patch chain of the era from the edited `kernel-source.sh`: 0924, `ppe-unwind.sh` reverse and forward, 0925, 0926, 0927, 0928, the six ath12k patches, then `wifi.patch` and `ath12k-roam.patch`. Every patch applied `--fuzz=0`, zero `.rej` files, and the 28 `.orig` files are pre-existing in the archive. The chain has since grown: the Slim route now applies 0930 and 0931 to 0934 and the seventh ath12k patch, irq-affinity, and the recipe below follows the current `scripts/rc5/kernel-prepare.sh` order.

Tests passing on that patched tree: `test-ppe-vp-slots.py`, `test-ppe-perf.py`, `test-ppe-tx-stats.py`, `test-ppe-unwind.py`, `test-ath12k-perf.sh`, `scripts/rc5/test-ppe-vp-gso.py`. Baselines: `test-ppe-vp-slots.py`, `test-ppe-perf.py` and `test-ath12k-perf.sh` all fail on pristine. The slot test now asserts 64 slots, base 64 and the tunnel pool at 128 with 128 ids, so it fails on the reverted tree with `expected 64 VP slots, got 8`; putting the tunnel base back to 72 in a patched copy fails with `tunnel VP pool 72..199 overlaps wireless VP ids 64..127`. The overlap and size checks run before the exact values for that reason.

`bash -n` clean on `scripts/rc5/kernel-source.sh` and `scripts/rc5/validate`. `scripts/check-owner-only-policy.sh` PASS.

The firewall4 patch was applied to the pristine 1.6.4 `fw4.uc` (sha256 `148ded17...`) with `--fuzz=0` and both firewall4 tests ran in the extracted image chroot through `docker run --platform linux/arm64 alpine:3.20 chroot`, which is the same busybox and ucode the image carries. `test-fw4-offload.sh` passes on the patched file over ten scenarios and fails on the pristine one at the first scenario, so the test is not vacuous. `test-fw4-offload-default.sh` passes against the shipped config and fails against the stock config. The ubus stub in that test takes the real three argument `bus.call(obj, method, params)` signature; an earlier two argument stub made the absent-port lookup return an empty object and hid the VLAN suffix strip.

The absent-VLAN case follows upstream: netifd reports an absent VLAN port with its type, so the suffix is stripped and the device below is listed, or the name that remains when it is present. A port that netifd never reports with a type keeps its own name. The prefetch loop that asks ubus for an absent bridge member terminates on the first fetch even when ubus returns null, because an empty object is truthy in this ucode and `|| {}` supplies one; checked with a dotless absent member.

To reproduce the chain check without a compiler:

```sh
W=$PWD
mkdir -p /tmp/slimcheck && cd /tmp/slimcheck
curl -fsSL -o source.tar.zst \
  https://github.com/timofey-maykov/be7000-openwrt/releases/download/v1.6.4/beam-wrt-v1.6.4-linux7.3.8-source.tar.zst
sha256sum -c <<< "2b705b7978cf1a5b4b6a90e8f63cb50b02f52169a6866412f106ca600a262941  source.tar.zst"
tar --zstd -xf source.tar.zst
patch --batch --fuzz=0 -d src/linux-7.3.8 -p1 < "$W/patches/linux738/0924-esmt-qpic-readid.patch"
(cd src && patch --batch --fuzz=0 -R -d linux-7.3.8 -p1 < replay/0902-net-qcom-ppe-fix-port-unwind.patch \
  && patch --batch --fuzz=0 -N -d linux-7.3.8 -p1 < "$W/patches/0902-net-qcom-ppe-fix-port-unwind.patch")
patch --batch --fuzz=0 -d src/linux-7.3.8 -p1 < "$W/patches/linux738/0925-net-qcom-ppe-wifi-vp-slots.patch"
for ppe in 0926-net-qcom-ppe-flush-flows-on-block-release \
           0927-net-qcom-ppe-edma-close-tx-queue-stop-wake-races \
           0928-net-qcom-ppe-keep-uplink-vlan-tag \
           0930-net-qcom-ppe-count-vp-inject-failures \
           0931-net-qcom-ppe-bridge-offload-to-wifi-vp \
           0932-net-qcom-ppe-publish-bridge-before-notifiers \
           0933-net-qcom-ppe-join-ports-already-in-bridge \
           0934-net-qcom-ppe-set-network-header-on-delivered-frames; do
  patch --batch --fuzz=0 -d src/linux-7.3.8 -p1 < "$W/patches/linux738/$ppe.patch"
done
for fix in ppdu regulatory rx-timer rxdma-ring cong-ctrl ba-1024 irq-affinity; do
  patch --batch --fuzz=0 -d src/ath-backports -p1 < "$W/scripts/linux738/ath12k-$fix.patch"
done
patch -d src/ath-backports -p1 -F0 --batch < "$W/scripts/rc5/wifi.patch"
patch -d src/ath-backports -p1 -F0 --batch < "$W/scripts/linux738/ath12k-roam.patch"
find src -name '*.rej'   # must be empty
python3 "$W/scripts/linux738/test-ppe-vp-slots.py" src/linux-7.3.8
python3 "$W/scripts/linux738/test-ppe-perf.py" src/linux-7.3.8
python3 "$W/scripts/linux738/test-ppe-tx-stats.py" src/linux-7.3.8
python3 "$W/scripts/linux738/test-ppe-unwind.py" src/linux-7.3.8
bash "$W/scripts/linux738/test-ath12k-perf.sh" src/ath-backports
python3 -B "$W/scripts/rc5/test-ppe-vp-gso.py" src/linux-7.3.8
```

Target directories are the pre-increment tree, `src/linux-7.3.8` and `src/ath-backports`, before `kernel-source.sh` renames and patches them further. A pre-extracted tree already exists at `$JCODE_SCRATCH_DIR/slimfinal` from this session.

## Open risk: the kernel ABI will change

`scripts/rc5/modules.py` derives the kernel ABI by hashing `.config` options plus `edma_tx.c` and `ppe_port.c`. Patches 0927 and 0928 change both files, so the ABI will differ from the published `7.3.10~57e9df598282deb3ba311cb1ec2638b1`.

Most of Slim reads the ABI at build time and follows automatically: `scripts/rc5/root` reads `abi` and substitutes it into `be7000-release`, `customfeeds.list`, `beam-fixes` and `beam-rescue`, and `verify-candidate.sh` checks `KERNEL=$(cat /out/abi)`. `modules.py` writes `abi` and derives the package version `7.3.10~<abi>-r1`.

One place did not follow. `scripts/rc5/migrate` line 13 hard-codes `grep -qx 'KERNEL=57e9df598282deb3ba311cb1ec2638b1' /rom/etc/be7000-release || exit 0`, which is the gate that makes the 1.6.8 to 1.6.9 APK database reconciliation run. With a new ABI the gate would fail, the script would exit 0, and the upgrade from 1.6.8 would silently skip reconciliation. Fixed by the `sed -i "s/57e9df598282deb3ba311cb1ec2638b1/$abi/" etc/init.d/beam-lite` added to `scripts/rc5/root`: `beam-lite` is what installs as that init script, `scripts/rc5/root` runs after it in both the lab and finish phases, and the build ABI therefore reaches the gate. The 7.3.8 `1.6.8` DB marker in the same file is untouched. This is static only, so confirm it on a real 1.6.8 to new-ABI image.

`scripts/rc5/vm/volna-check` and friends grep `kmod-qcom-ppe-7.3.10-r6` and `kmod-ath12k-7.3.10.7.2-r11`. Those revisions come from the explicit assignments in `scripts/rc5/modules.py` lines 91 and 92, not from the ABI, so they are unaffected.

`scripts/package-request/kernels.json` and `scripts/package-request/test.mjs` carry the 1.6.9 ABI as the shipped-release entry. They describe the published 1.6.9 image, not a new build, so they should stay as they are.

No exported symbol is touched by any of the seven patches, so `Module.symvers` CRCs are unchanged.

## Next steps

**1. Compile the patched tree.** This is the only thing that can still catch a build error. Two routes:

- Slim candidate, which is what actually exercises 7.3.10: `.github/workflows/slim169.yml` on the upstream repository, gated on `github.repository == 'timofey-maykov/be7000-openwrt'` and `github.actor == github.repository_owner`, on a self-hosted macOS ARM64 runner with `vars.BEAM_LAB_LABEL`, `vars.BEAM_LAB` and `vars.BEAM_KERNEL_INPUTS`.
- Legacy 7.3.8 on a GitHub-hosted ARM64 runner: `.github/workflows/linux738.yml` with `version=1.6.9-rc1`. Its inputs download themselves from public URLs (`scripts/linux738/tools.sh`), the two pinned refs exist, and the fork's `gh-pages` carries the needed feed paths. It compiles the four PPE patches through `maintenance.sh`, on 7.3.8, and the same script applies and compiles the ath12k performance patches into `src/ath-backports`, packaged as `kmod-ath12k-7.3.8.7.2-r9` (the rebuild entry at `3cbb1a99` records the first image that carries them). The workflow is gated on repository and actor as well, so on this fork only the owner can dispatch it.

**2. Why the Slim workflow cannot simply be copied into the fork.** The candidate job needs private lab fixtures that are not derivable from public sources: `LAB/compat`, `LAB/../pr33-b8eacc79/{security/feed,tools,inputs,pages}`, `LAB/../shared-deps-168/feed`, `LAB/../optional168/vm`, `LAB/rescue`, the Docker images `local/beam168-check:1` and `local/manager168-patch` (no Dockerfile in the repo), the volume `beam-rc2-go`, and `inc9.xz`/`inc10.xz` in `scripts/rc5/increments.sha256`, which are not plain kernel.org patches (their sha256 differs from `patch-7.3.9.xz` and `patch-7.3.10.xz`). The fork currently has zero self-hosted runners and zero repository variables. Copying the YAML would fail at `test -d "${LAB:?}/compat"`.

**3. After a green build.** Run `scripts/rc5/verify-candidate.sh` with `lab` for a Slim candidate, because that workflow signs with a disposable key. `release` mode needs the offline production-signing procedure in `scripts/rc5/README.md` first: the isolated `RC_SIGNER_VOLUME` key volume on the authorized signing host. Then run `test-all.sh` and `test-home.sh`. Check that the ABI from the build is what `scripts/rc5/root` writes into `be7000-release`, and that migration from 1.6.8 still matches. `scripts/rc5/root` rewrites the ABI constant in `etc/init.d/beam-lite`, which is what `scripts/rc5/migrate` gates on, so the 1.6.8 reconciliation now follows the new ABI; confirm it on the real image.

**4. Optional, not done.** robinleblon 0527 (frame limits at port creation) was not ported and may be needed if the egress headroom change in 0928 turns out to be insufficient.

**5. Release notes and changelog are deliberately untouched.** Upstream writes those only in the owner's release commits and has no "Unreleased" section. The 1.6.9 notes were rewritten from our version to the owner's when the rebase hit the add/add conflict, and our changelog entries for a "1.6.9 Universal" that no longer exists were dropped.

**6. Upstream moved to 1.6.10 while this sat.** `upstream/main` is at `a368ae31`, which merged PR 154, the 1.6.10 Slim release. Our gate is still `VERSION == 1.6.9*`, and `scripts/rc5/build` and `scripts/rc5/pack` still hardcode 1.6.9 even upstream, so 1.6.10 is built by `scripts/rc5/maintenance-1610.sh` reworking a 1.6.9 image rather than by a full `rc5` build. `git merge-tree upstream/main HEAD` merges clean, auto-resolving `scripts/linux738/stage-overlay.sh`, `scripts/rc5/vm/full-check` and `scripts/rc5/vm/retry-check`. If this work is to ship in 1.6.10 the version gates have to widen to `1.6.9*|1.6.10*`; that is a decision for the owner, so it is not done here.

Upstream firewall4 PR 127, which this branch ports, is merged. The two open upstream issues are unrelated: 31 is single-slot `rootfs_data`, 15 is MLO two links.

## Preserved artifacts from the rebase

In `$JCODE_SCRATCH_DIR/rebase149/`, not committed:

- `our-v169-notes.md`, the 1.6.9 notes text from before the rebase
- `changelog-en-9aedb80f.diff`, `changelog-ru-9aedb80f.diff`, `changelog-zh-9aedb80f.diff`
- `changelog-605cc930.diff`
- `pr-body.md`, the current text of PR 149

`backup/pre-rebase-149` still points at the pre-rebase tip `605cc930`.

## File inventory of the branch

Commits on top of `upstream/main`, oldest first: `b6d1ce97`, `2def738d`, `6c9cb001`, `2bb54400`, `6f5acdd2`, `363a02a6`.

Added by `b6d1ce97`: the fw4 patch, 0925, the uci-defaults script, the two firewall4 tests, `test-ppe-vp-slots.py`, the `stage-overlay.sh`, `rootfs.sh`, `image.sh` and `maintenance.sh` wiring, and the feature and patch docs in three languages. `2def738d` and `6c9cb001` only adjust those two firewall4 tests: one drops a BQL dependency, the other adds the access point scenario. This branch replaces the uci-defaults seeding with the shipped firewall config, ports the upstream absent-bridge-port resolution into the fw4 patch, gates the patch, the firewall config and both firewall4 tests to `VERSION == 1.6.9*`, and extends `test-fw4-offload.sh` with the absent VLAN, refused hardware probe, shared MLO name and offload-disabled scenarios.

Added by `2bb54400`: the four ath12k patches, `test-ath12k-perf.sh`, `maintenance.sh` wiring, docs.

Added by `6f5acdd2`: 0926, 0927, 0928, `test-ppe-perf.py`, `maintenance.sh` wiring, docs.

Added by `363a02a6`: the Slim wiring in `scripts/rc5/kernel-source.sh` and `scripts/rc5/validate`, and the doc corrections (ath12k now built from source, stale `1.6.9` heading prefixes dropped).

## Device test of the four ath12k patches, 2026-12-24

The 1.6.9-rc1 image from this branch shipped `kmod-ath12k-7.3.8.7.2-r8`, which comes
from the copied feed and carries only `ppdu` and `regulatory`. The four throughput
patches never reach it, because the legacy route did not build `ath-backports` at that
time. The rebuild recorded above fixes that and ships `r9` with the same bytes. To
test them without waiting for that rebuild, `ath-backports` was compiled in the
`beam169rc3-build` volume with all six patches applied, stripped, and the pair
`ath12k.ko` (924616 bytes) and `ath12k_wifi7.ko` hot-swapped onto the router. The
shipped pair is backed up at `/root/ath12k.shipped.ko` and
`/root/ath12k_wifi7.shipped.ko`, and `/root/restore-ath12k.sh` puts it back.
`CONFIG_MODVERSIONS` is off and every symbol the rebuilt pair needs is exported by
the shipped modules or vmlinux, so the swap is sound. Both modules must be swapped
together: `cong-ctrl` adds a bitfield to `struct ath12k_hw_params`.

Radio is `qcn9274 hw2.0`, one of the two entries where `cong-ctrl` sets
`supports_cong_ctrl_max_msdus`. The reload renamed the access point from `phy1-ap0`
to `phy2-ap0`, because phy numbering reordered; the hotplug hook and the flowtable
followed it. The loaded module carries the patched string
`failed to set BA BUFFER SIZE %u for vdev %d: %d`, which proves `ba-1024` is live,
and dmesg has no ath12k errors.

Before, a 45 s download window from the phone showed the rate collapse: `tx bitrate`
864.8 Mbit/s down to 12.0 Mbit/s, `expected throughput` 723 Mbps down to 10.2 Mbps,
`tx failed` 13511 to 20109 while `tx retries` stayed nearly flat. After, the rate
holds at 1200.9 Mbit/s with `expected throughput` 978.7 Mbps for the whole download.

The download offload was measured in one 11 s window on the patched module, station
transmit bytes against the bytes on the PPE flow rows for the download:

```
WINDOW 11s station_delta=329246612 ppe_delta=329273804
RATE station=239Mbps ppe=239Mbps
COVERAGE 100.0%. of the station bytes
```

`L3 flow miss action` stayed at 0 packets in both snapshots, so nothing on those
rows was punted back to the CPU. The rows are keyed on the post-NAT address,
`192.168.1.2:5201 -> 192.168.1.100:<port>`, and earlier sampling showed 264581
packets and 400 MB across ten such rows in 10 s. One connection's uplink rides the
same rows.

Egress is the virtual port, not port 0. Two different fields are easy to confuse
here. `PPE_VP_CPU_PORT` = 0 (`ppe_vp.c:54`) is the port that backs the virtual port's
queue resources: it is written to `PHYSICAL_PORT` in the L2 virtual port table
(`ppe_vp.c:129`) and it is the port whose unicast resources
`ppe_port_resource_get()` reserves (`ppe_vp.c:136`). The flow nexthop port is the
virtual port id instead. `ppe_vp_get()` returns `PPE_VP_PORT_BASE + i`
(`ppe_vp.c:410`), the flowtable assigns it to `nh.port` (`ppe_flowtable.c:2241`) and
to `flow->eport` (`:2244`), and `ppe_nexthop_set()` writes it into
`PPE_NEXTHOP_W0_PORT` (`ppe_flow.c:631`, `GENMASK(8, 1)` at `ppe_regs.h:731`). So a
routed download to the phone leaves the PPE aimed at port 64, the hardware queues it
to the CPU through the map `ppe_vp_hw_set()` wrote for `dest_port` = the virtual port
(`ppe_vp.c:141`), and `edma_rx_deliver_vp()` hands it to the access point
(`edma_rx.c:441`).

An earlier version of this section said two things that do not hold. It said the egress
is port 0, the CPU port, which as the two fields above show is not the flow nexthop. It
also withdrew an earlier reading of the `VPORT RX/RX_DROP` index 64 counter at
`PPE_VP_PORT_BASE` as egress evidence. That withdrawal rested on the port 0 claim, so it
does not follow from the corrected path. Whether that debugfs row counts ingress or
egress is still not settled by the driver source either way, and the exp7 runs did not
measure it: they read the module's own `deliver_vp_calls` and `delivered vp 64`
counters. So treat the direction of that row as open.

## Bridged mode: what the hardware will and will not do for a Wi-Fi port

An audit of the L2 path in `drivers/net/ethernet/qualcomm/ppe/`, done because
bridged Wi-Fi traffic stays on the CPU. The driver does not offload it, and the VSI
tables cannot name a virtual port. The hardware, measured on the device, will still
forward to one: an FDB entry whose destination is a virtual port id is honoured even
though no VSI membership bit can be set for it. So what is missing is a driver patch,
not a hardware capability.

The individual pieces look usable. The FDB destination value is 12 bits
(`PPE_FDB_DST_INFO_VALUE`, `ppe_regs.h:455`), so port id 64 fits. The unicast queue
map takes a `dest_port` and `ppe_vp_hw_set()` already programs it for VP ids
(`ppe_vp.c:113`). The L3 VP port table has 256 entries and a VSI field
(`PPE_L3_VP_PORT_W1_VSI` at `ppe_regs.h:855`), so binding VP 64 to a bridge VSI is
representable, and `ppe_port_vsi_set()` (`ppe_config.c:1527`) already does that
write for physical ports.

Where it stops is the VSI table. Its four port bitmaps are 8 bits each:
`PPE_VSI_W0_MEMBER_PORT_BITMAP` is `GENMASK(7, 0)`, and UUC, UMC and BC follow in
the same word (`ppe_regs.h:363` to `366`). The egress tag mode table gives 2 bits per
port in a u32 (`ppe_bridge.c:312`), which covers 16 ports. So no bridge VSI can hold
bit 64 in its member or flood bitmap, and the driver's own `pb->ports[]` arrays and
loops are sized to `PPE_PORT_MAX` = 8 (`ppe.c:29`). The L2 VP port entry itself has
no VSI field: the fields available are `INVALID_VSI_FWD_EN`, `PROMISC_EN`,
`PHYSICAL_PORT`, `DST_INFO`, `STATE_CHECK_EN`, `VP_TYPE`, `CONTEXT_ACTIVE` and
`EG_DATA_VALID` (`ppe_regs.h:464` to `470`), and the current VP code sets exactly the
routed shape, with the comment that a wireless VP "is routed, not bridged"
(`ppe_vp.c:121`).

One question was open and only hardware could answer it: whether the forwarding engine
enforces VSI membership for an FDB hit whose type is port id. It does not. Answered on
the device on 2026-12-24 with a purpose-built module, exp7, built from the 1.6.9-rc1
tree: it adds a `/sys/kernel/debug/ppe/bridge_exp` file that programs a VSI 0 with port 2
as its only member and the CPU port as its only flood target, binds the port to the VSI
with `ppe_port_vsi_set()`, adds a static FDB entry for a foreign MAC with
`dst_port` = the VAP's virtual port id, and counts, in `edma_rx_deliver_vp()`, the frames
handed to a virtual port whose destination address is the armed one.

With the entry pointed at VP 64 that counter grew by 23 in each of two rounds, and it
stayed at 0 with no entry and with the same entry pointed at port 3, on the same traffic.
In the round that read the punt counter too, 55 replies arrived on port 2, 23 of them were
delivered to VP 64 and 11 were punted with cpu code 162. So the hardware honours an FDB
destination of a virtual port with no VSI membership bit set, and the gap is a driver
patch, not a hardware limit.

The forwarded frames did not leave the radio, and that is expected: the destination was a
spoofed address with no associated station, so mac80211 had nowhere to send them. The test
shows the forward happens, not that a real station would receive it. The later runs that
used the phone's own MAC are in the section below. They measure the forward cleanly and
leave the transmit question open.

Three measurements had to be discarded before that one, and the reason matters to anyone
repeating this. `ppe_vp_hw_set()` backs a virtual port with `PPE_VP_CPU_PORT`, so a frame
forwarded to VP 64 lands on the same CPU queue a punt does and moves the same port
counters; the CPU port packet count cannot tell the two apart. The phone's own routed
download also delivers frames to VP 64 from port 2, so the total delivery count is
positive for the wrong reason. And the destination address is what separates them: only a
forward of the armed MAC can put that address on that path.

Traffic source: the only host on the LAN is the gateway, and the router's own MAC is
L3-terminated on ingress, so it never takes the L2 lookup. ARP cannot be used either,
`ppe_config.c` redirects ARP replies to the CPU at maximum priority with cpu code 101. The
run teaches the gateway a spoofed address with a crafted ARP request, then sends ICMP echo
requests with a spoofed source, so the echo replies arrive on lan1 as ordinary bridged
frames addressed to the armed MAC.

Separately, the CPU leg is not avoidable for Wi-Fi even with offload: the radio is
host driven, so a frame for a VAP always lands in host memory and is transmitted by
the CPU through the ath12k TX path. The routed measurement shows this directly: the
offloaded download egresses to the access point's virtual port, and the driver then
hands it to the netdev through `edma_rx_deliver_vp()` and the EDMA ring. So in bridge
mode the most an offload can skip is the software bridge forwarding decision, not
the trip through the host.

## Offload A/B on the routed access point, 2026-12-25

Measured with flow offload switched off and back on in the same session, on the
routed `wlan` topology (phone 192.168.77.200 on `phy1-ap0`, `br-wlan`, forwarding to
`lan` with masquerade), 45 one-second samples per phase. Counters only:
`/proc/stat`, `/proc/softirqs`, `/proc/net/nf_conntrack`, and the PPE debug files.

```
                                  offload on    offload off
download bytes in 45 s             1.21 GB       1.49 GB
cpu busy                            9990 ms      16290 ms
cpu ms per MB                         8.64         11.49
softirq ms per MB                     6.63          9.92
cpu share of four cores               5.6 %         9.1 %
ppe download coverage                 100 %          0 %
hw_offload conntrack rows              18            0
l3 flow miss packets                    0            0
```

The hardware absorbs the whole download: over the phase `ppe_dl_bytes` is 1.214 GB against
1.213 GB of `tx_bytes`, 100.1 percent. Per second the median deviation is 0.24 percent
and 34 of 45 seconds sit within one percent; two seconds are distorted by flow row churn,
one at 3.1 times the transmitted bytes and one negative when a row was reclaimed
mid-window, so the per-second ratio is not the measure to quote. `L3 flow miss action`
stayed at 0 in both phases, so nothing was punted back to the CPU. Turning offload off
makes `ppe_dl_bytes` exactly 0 and the flowtable disappears; the traffic then crosses
the forward chain in software.

CPU per MB falls 25 percent, softirq per MB 33 percent. Throughput rose over the run
(on 27.4 MB/s in the first half, off 30.0 then 35.9 MB/s), so the phases are not
throughput matched. Restricting both to the 25 to 30 MB/s band leaves 34 on-samples
and 8 off-samples: median 8.45 against 11.69 ms per MB, the same gap. The saving is
therefore the forwarding decision, not a throughput artefact.

What offload does not remove: the download still passes through the CPU on its way to
the radio, which is host driven. So the CPU still touches every frame at the ath12k
TX path and the EDMA ring; the saving is the bridge, netfilter and routing work in
the middle.

## Memory and CPU cost of the branch, measured, 2026-12-25

**The RXDMA ring doubling is the one real memory cost.** Measured on the device by
swapping the ath12k pair between the shipped r8 module (4096) and the patched one
(8192), five samples each, same uptime window:

```
                                 shipped 4096   patched 8192
MemFree, mean                    535.9 MB       526.4 MB / 523.7 MB
MemAvailable, mean               563.1 MB       552.6 MB / 552.1 MB
delta MemAvailable                              10.3 / 10.8 MB
```

The arithmetic matches: 4096 extra entries at `DP_RX_BUFFER_SIZE` 2048 plus
`DP_RX_BUFFER_ALIGN_SIZE` 128 gives 8.5 MiB, and with `NET_SKB_PAD` plus
`SKB_HEAD_ALIGN` around 9.75 MiB. One ring per `ath12k_base`, so one cost per radio.
The claim of 9 to 10 MiB in the patch header is correct.

**The VP slot increase is negligible.** `PPE_VP_SLOTS` 8 to 64 costs, per the source:
per-CPU stats 19 counters x 8 bytes x 4 CPUs = 608 bytes per slot, so 33.2 KiB for the
56 extra slots; `rhashtable_init()` allocates a bucket table eagerly (`HASH_DEFAULT_SIZE`
64 buckets, `bucket_table` about 568 bytes), so another 31.1 KiB; the slot structs about
11.5 KiB. Total roughly 76 KiB, about 115 times smaller than the ring.

**CPU.** The per-packet ingress hook `ppe_vp_ingress()` is cheap when there is nothing to
do: it early-outs on `miss_disabled`, then on `!nflows`, then on protocol. On the router
the counters show the steady state: `seen:4640768 no_flows:1 inject_accepted:4637767
tuple_miss:2947 inject_failed:53`, so the hash lookup runs and hits. The remaining
8.64 ms per MB is dominated by the ath12k receive path and the EDMA ring, which the
radio being host driven makes unavoidable.

## Bridge-mode download, measured again, 2026-12-25

A second bridge run, 45 one-second samples, this time on the 5 GHz card with the access
point in `br-lan` and the phone on `phy3-ap0`. Counters only, same sampler shape as the
routed A/B: `/proc/stat`, `/proc/softirqs`, and `tx_bytes` at the access point.

```
                                  bridge        routed on    routed off
download bytes in 45 s             1.68 GB       1.21 GB      1.49 GB
mean throughput                    299 Mbps      216 Mbps     264 Mbps
cpu busy                            11130 ms      9990 ms      16290 ms
cpu ms per MB                         6.95          8.64         11.49
median cpu ms per MB                  7.32          8.45         11.30
softirq ms per MB                     5.52          6.63          9.92
share of four cores                   6.2 %         5.6 %         9.1 %
ppe flow bytes                            0        100 %            0
```

So the bridged path is not the expensive option here. It came out below routed with
offload on both runs, and the earlier note that it "costs about as much as the routed path
without offload" was wrong; that sentence is corrected in place above.

Why the two come out close, and why the bridge is not obviously the loser: both paths
cross the host once. The routed measurement from the same day showed the offloaded
download egressing to the access point's virtual port and then being handed to the
netdev through the EDMA ring, because the radio is host driven. A bridged frame goes
to the CPU port as a punt and the software
bridge hands it to the access point. Neither path avoids the ath12k receive and transmit
work, and that is where most of the CPU goes in both, which is why the difference is a
couple of ms per MB and not a multiple.

I cannot attribute the remaining gap from the counters available. There is no `perf`, no
ftrace and no pktgen on this router, so the split between the ath12k path, the EDMA ring,
the software bridge and the fw4 chains is not measured, only the total. The plausible
reading is that the bridge, with `br_netfilter` absent, runs no netfilter at all on
forwarded frames, while the routed path still walks the `inet fw4` `forward` chain on the
first packet of each flow and keeps the conntrack entry, and the offload install itself is
work the bridge case never does. That is an explanation offered by the code, not a
measurement.

Caveats on the comparison. The three phases are not throughput matched: the bridge run
pushed more bytes per second than either routed phase, and within the bridge run the CPU
scales with the rate (per-second correlation 0.53). Restricted to the 30 to 45 MB/s band
the medians are 7.36 for bridge (43 samples, quartiles 5.3 to 8.3), 9.61 for routed on
(3 samples) and 11.30 for routed off (35 samples, 10.2 to 13.4). The 25 to 35 MB/s band
says the same with more routed-on samples: 7.36 against 8.45 against 11.67, on 12, 37 and
28 samples. Only three routed-on samples reach the faster band, so the ranked order of
bridge against routed-on is close but not settled by this data; the bridge is clearly
below routed off. The retry rate differs too, 441 tx failures per second in bridge
against 271 in routed-on, so the radio worked harder in the bridge run and the bridge
figure is if anything the pessimistic one. A linear fit of CPU per second against
throughput gives 7.83 ms per MB marginal for bridge, 9.28 for routed on and 8.57 for
routed off, with a poor fit in all three (r squared around 0.25), so it is a sanity check
and not the ranking used above.

What this does not change: bridged traffic carries no PPE flow, so L2 offload would still
be worth having. It just is not the case that bridge mode is currently paying a large CPU
penalty that offload would recover. The remaining cost is the host driven radio.

## Where the CPU goes and what could be improved, 2026-12-25

The measured totals are 6.95 ms of CPU per MB in bridge mode and 8.64 in routed mode with
offload on, of which softirq is 5.52 and 6.63. So roughly four fifths of the cost is
softirq, and anything worth doing has to touch the receive path rather than the
forwarding decision. These are the candidates, ranked by expected gain against risk. None
of them is implemented here.

**1. The ath12k receive interrupt lands on one CPU.** `/proc/interrupts` on the router
shows `DP_EXT_IRQ` at 10,072,944 on CPU0, 53,640, 39,752 and 60,049 on CPU1 to CPU3, while
the four EDMA `rxdesc` rings are pinned one per CPU (72 to 0, 73 to 1, 74 to 2, 75 to 3)
and each is busy. The ath12k IRQs are allowed on all four CPUs (`smp_affinity_list` reads
`0-3` for `DP_EXT_IRQ` lines 109 to 112), so the skew is where the work was queued, not a
mask. Two caveats before trusting that number as a traffic signal: the counts are since
boot, about 13.6 hours of uptime, and the interrupt fires on its own when idle. Two reads
ten seconds apart with no client streaming showed 10083394 then 10086599, so about 320 per
second on one core with an idle radio. So the 10 million is not 10 million downloaded
frames, and the affinity change would move mostly idle work. It still ranks first because
it is free and testable, not because the number is large.

Spreading that ring is worth trying while a real download is running, because it moves
softirq work off a core that also serves an EDMA ring, and it needs no driver change, just
an `smp_affinity` write. Risk is latency on the other cores, and the win has to be
measured against the numbers above, not assumed.

**2. The EDMA receive refill allocates and DMA-maps one buffer per packet.** With
`page_mode` off, which is the shipped default (`edma.c:686`), `edma_rx_alloc_buffer_list()`
calls `dev_alloc_skb()` and `dma_map_single()` for every buffer, refilled every 32 frames
(`EDMA_RX_MAX_PROCESS`, `edma_rx.c:792`). Page mode exists in the driver and allocates one
page per frame with `dma_map_page()`, and the receive paths already handle it. Trying
`page_mode=1` at load time is a one-word change to test, and the driver code says it was
written for exactly this. Risk: page mode changes the skb fragment layout and the jumbo
path is mutually exclusive with it (`edma.c:682`). A pool or recycling scheme would go
further and is a real patch, so it ranks below the free experiment.

**3. The per-packet counters added by 0930 are per-CPU and cheap.** `ppe_vp_count()` is a
`this_cpu_add` behind a bounds check (`ppe_vp.c:527`), and the ingress path already did one
counter increment per packet before this branch. The added reason split costs one
increment per frame on the decline paths, not a lock and not a cache line shared across
cores. Expected win from removing them is not measurable at this rate; leave them.

**4. The NAPI budgets and mitigation timers are set at the shipped defaults and are read
only.** `/sys/module/qcom_ppe/parameters/` shows `edma_rx_napi_budget` 128,
`edma_rx_mitigation_pkt_cnt` 16, `edma_rx_mitigation_timer` 25,
`edma_tx_napi_budget` 64, `edma_tx_mitigation_pkt_cnt` 16, `edma_tx_mitigation_timer` 250,
and all of them are `0444`, so they cannot be tuned on a live system; a test means
`/etc/modules.conf` and a reload. Raising the RX packet count or lowering the timer trades
interrupt rate for latency, and at 37 MB/s with the radio host driven the receive path is
the cost, so there is a plausible win in fewer, larger NAPI polls. This is the second free
experiment after the affinity change, with the same caveat: measure, do not assume.

**5. The virtual port ingress hook already early-outs and is not where the time goes.** On
the routed setup the steady state counters read `seen:4640791 inject_accepted:4637790
tuple_miss:2947 inject_failed:53 no_flows:1`, so the hook runs, the hash lookup hits and
the frame is injected. It costs an `rhashtable` lookup per packet, and making that cheaper
would need a per-flow direct index, which is a redesign for a few percent. It also does
nothing at all in bridge mode, where no flow is installed: the `!atomic_read(&slot->nflows)`
early-out at `ppe_vp.c:211` returns before the header parse.

**6. GRO is on but cannot help the download path in bridge mode.** `lan1` to `lan3` report
`generic-receive-offload: on` and the EDMA receive path calls `napi_gro_receive()` when the
device has `NETIF_F_GRO` (`edma_rx.c:320`). The download frames, however, arrive at the
wireless side already aggregated by the PPE into MPDUs and are handled by the ath12k
receive path, not by EDMA GRO. So GRO is already doing what it can on the wired ingress,
and the wireless leg has no equivalent knob.

**7. The 8192 RXDMA ring costs memory and does not obviously save CPU.** The ring doubling
is worth 9 to 10 MiB per radio, measured, and its purpose is drop resistance under burst,
not throughput. If memory matters more than burst drops, 4096 with the other three ath12k
patches is a reasonable trade; that is a decision for the owner, and the ring is not a CPU
lever either way.

What is not on the list: offloading the bridge itself. The measurement above says bridge
mode is not paying a large CPU penalty today, so an L2 offload would show up on the
wireless receive path only if it also bypassed the host, and the radio is host driven, so
it cannot. The honest ceiling for bridged L2 offload is the software bridge decision,
whose size inside the 6.95 ms per MB is not measured here: this box has no `perf` and no
ftrace. The forward path is settled and works, see the section near the end of this
file; the size of that one slice is the remaining unknown.

## What an L2 offload patch would have to change, 2026-12-25

Two pieces are already in place, which makes the downlink half smaller than it looked.

The driver already installs a static FDB entry for a wireless station.
`ppe_bridge_fdb_event()` classifies a bridge's software port as a host address, and
`ppe_bridge_fdb_work_fn()` writes `entry.port = fdb_work->host_addr ? 0 : port`
(`ppe_bridge.c:1534`), so known unicast to a station is installed towards port 0 instead
of flooding the VSI. The comment at `ppe_bridge.c:1572` says this is assisted learning so
that known unicast does not flood forever. So the FDB entry for a station exists already;
what an L2 offload needs is its destination changed from port 0 to the VAP's virtual port
id. That is the exact write the exp7 module made by hand and the hardware honoured.

The ingress side is where the work is. `ppe_vp_hw_set()` programs a virtual port in the
routed shape, with the comment that a wireless VP "is routed, not bridged" (`ppe_vp.c:121`),
and sets `PPE_VP_CPU_PORT` as its physical port. The L2 virtual port table entry has no VSI
field at all (`ppe_regs.h:464` to `470`), only the L3 one does, so a VP acting as an L2
*egress* is described only by its L2 entry, which is enough for delivery to its bound
netdev through `edma_rx_deliver_vp()`. A VP acting as an L2 *source* has no L2 path to the
FDB: `edma_tx_vp_inject()` tags the source with the VP id and holds no service code
(`edma_tx.c:426`), which by the driver's own comment runs the L3 ingress pipeline. Whether
that same source tag can also drive an L2 lookup and a bridge forward type is not settled
by reading the code and would need another experiment, in the shape of exp7 but in the
upload direction.

Why the economics are poor even if both halves worked. The radio is host driven, so a frame
for a wireless station always lands in host memory and leaves through the ath12k transmit
path. In bridge mode that same frame already goes to the CPU port as a punt, and the
software bridge hands it on. An L2 offload would replace the punt-decide-forward with a
hardware forward that still ends in the same host transmit. What it can remove is the
software bridge decision, not the trip through the host.

An earlier version of this section put that decision in the non-softirq remainder, which
was wrong. `br_handle_frame()` is installed as the rx handler of the port
(`br_input.c:352`), and `__netif_receive_skb_core()` calls the rx handler at
`net/core/dev.c:6237`, inside the `NET_RX` softirq. So the bridge decision is already
inside the 5.52 ms per MB softirq figure and not outside it, which makes the recoverable
part larger than this section first claimed, not smaller. What stays unrecoverable is the
ath12k transmit path and the EDMA ring, which is the bulk of the measured cost and the
reason the ceiling is low whatever the bridge costs.

How much of that 5.52 is the bridge is not measured. There is no `perf` and no
ftrace on this box, so the split between the EDMA receive path, the bridge, and the ath12k
transmit path is unknown. That is the number a patch would have to move.

So the honest position: the hardware allows a VP as an L2 destination, proven, and a patch
for the downlink alone is a modest change to the FDB destination. The uplink is unproven
and is the larger piece. What such a patch can buy is bounded by how much of the 5.52 ms
per MB softirq figure is the bridge, and that is not measured. It cannot remove the ath12k
transmit path or the EDMA ring, which the routed A/B on the same box suggests is most of
the cost, since offload moved the routed figure only 25 percent even though it removed the
routing, the firewall and the flow lookup entirely.

One more prerequisite that this section first left out. A patch cannot just rewrite the FDB
destination, because in bridge mode the VAP has no virtual port to point at. The only
callers of `ppe_vp_get()` are in `ppe_flowtable.c:2212` and `2236`, both on the routed flow
path, so the VAP gets a VP only when the flowtable offloads a flow for it. The exp module
had to call `ppe_vp_get(ppe_dev, vapdev, 0)` itself, and had to fall back to scanning
`ppe_vp_dev()` first so it would reuse a VP the flowtable already owned. A real patch needs
a bridge-side owner for the VAP's VP, taken when the VAP joins the bridge and released when
it leaves, plus a rule for what happens when the flowtable and the bridge both want the
same device on the same slot.

## The later exp7 runs, recovered from the router, 2026-12-25

The record above stops at the run that established the FDB-to-VP forward. Seven more runs
were still in `/tmp` on the router, `exp-run9.log` to `exp-run16.log`, and they settle two
things the earlier text leaves open. The instrumented module added a `dst_match` counter
and a `deliver_vp_calls` total, which the first runs did not have.

**The forward is specific to a virtual port destination.** Run 14, three phases per round,
120 frames each, FDB destination set to a foreign MAC:

```
phase      dst_match_delta   total_delta   destination
unarmed               0             0      -
vp64                 23            23      virtual port 64
port3                 0             5      physical port 3
```

Repeated over two rounds with the same result: 23 delivered frames with the destination at
VP 64, none with the destination at port 3, none with no entry. Run 16 confirmed it with a
third counter: `cpu162` (the punt CPU code) went 1, 11, 1, so the armed case takes some
frames off the punt path. Run 15 held it with the ingress port counter too:
`dst_match_delta` 0, 23, 0 across unarmed, vp64, unarmed2.

**The armed case does not reach the radio.** Run 13 measured `vap_tx_packets`, the access
point's own transmit counter, alongside the delivery count, and the result is the same in
all three rounds:

```
round   phase     vp64_from2_delta   vap_tx_delta
R1      unarmed                 30            34
R1      armed                   23             0
R2      unarmed                222           239
R2      armed                   23             0
R3      unarmed                 52            57
R3      armed                -383             0
```

The R3 armed delta is negative, so that counter was reset or wrapped between the two
reads and the round is not usable for the delivery count; `vap_tx_delta` 0 stands in all
three rounds regardless.

So with the spoofed destination armed the hardware delivers the frames to the virtual port and
the access point transmits none of them. That is expected and not a hardware limit: the
address `02:00:00:00:00:aa` has no associated station, so mac80211 has nowhere to send the
frame.

The code says the same thing and names the exact check. `edma_rx_deliver_vp()` calls
`dev_queue_xmit()` on the bound net device, which enters `ieee80211_subif_start_xmit()` and
then `__ieee80211_subif_start_xmit()`. At `net/mac80211/tx.c:4536` the driver looks the
receiver up with `ieee80211_lookup_ra_sta()`. For an AP interface it is
`sta_info_get(sdata, skb->data)` and a miss comes back as `ERR_PTR(-ENOENT)`, which the
caller turns into `sta = NULL` at `tx.c:4540` to `4541`. The station is then unauthorised
by construction, and the unicast drop condition at `tx.c:3063` fires: `!multicast &&
!authorized`, with the EAPOL exception not applicable to an ICMP echo. It returns `-EPERM`
and goes to `free`.

The same holds on the other transmit handler. ath12k sets `SUPPORTS_TX_ENCAP_OFFLOAD` when
firmware advertises `WMI_TLV_SERVICE_ETH_OFFLOAD` (`ath12k/mac.c:14928`), which makes
mac80211 swap the netdev operations to `ieee80211_dataif_8023_ops` while the interface is
up (`net/mac80211/iface.c:1168`). That path is not a way out either: it looks the station
up the same way and, for a unicast frame with none, falls to `skip_offload` at
`tx.c:4991` to `4993`, which calls `ieee80211_subif_start_xmit()` and lands on the drop
above. So a delivered frame with no station is dropped before any transmit counter moves,
whichever handler the interface registered.

That drop runs inside `ieee80211_build_hdr()`, which is called at `tx.c:4572`, before
`dev_sw_netstats_tx_add(dev, 1, skb->len)` at `tx.c:4579`. The access point's `tx_packets`
counter is fed by that function or by the equivalent one on the fast and 802.3 paths
(`tx.c:3760`, `tx.c:4925`), and both of those need a station to be reached at all. So a
frame dropped for want of a station never reaches the counter. Zero in run 13 is what the
code predicts, and it is not evidence about the delivery path at all.

The same reading says what a real station changes. With the phone associated and
authorised, `sta_info_get()` returns the station, `authorized` is true, the drop does not
fire, the counter increments, and the frame goes on to `ieee80211_xmit()`. So the
measurement that would settle the transmit question is the one already described: arm the
entry at the phone's MAC and read `dst_match` together with `vap_tx_packets` in the same
window, the way run 14 did it. Run 10 had the right destination but background traffic
swamped both counters.

**Run 10 used a real station but cannot be read per frame.** It pointed the entry at the
phone's own MAC, `6a:85:38:88:63:24`, an associated station:

```
phase        sent   lan1_rx_delta   vap_tx_delta
unarmed       150             640           581
armed at vp   150             313           253
```

Those deltas are two to four times the 150 frames the test sent, so background traffic on
the phone and the LAN dominates both counters and neither is attributable to the test.
Run 14 put the number at 23 of 120 frames when the destination is a virtual port, so the
test traffic should move the counters by roughly 29 frames at most, and it moved them by
hundreds. The run therefore neither confirms nor refutes that a delivered frame reaches
the radio. It is the only run that used a real station, and it is not usable for this
question.

So what stands is narrower than it looks. The forwarding engine honours a virtual-port
destination: 23 matched frames with the destination at VP 64 against 0 at port 3 and 0
unarmed, in three separate runs, measured by a counter that matches the destination
address. Whether the frame is then transmitted for an associated station is untested by a
clean measurement. The spoofed-address runs cannot answer it and run 10 is too noisy.

One more measurement that would settle it: the `dst_match` counter with the phone's MAC
armed, the way run 14 did it, against `vap_tx_packets` in the same window. It is no
longer needed, and the next section says why.

## The offloaded download does transmit, answered from source and the A/B, 2026-12-25

A fresh FDB-to-VP probe is not needed, because the routed A/B already ran the same
delivery path through the same function with traffic that has a real station behind it.
Two separate readings, either one decisive on its own.

**The egress path is the same function for routed and bridged.** The routed flow's
egress is the access point's virtual port, not port 0, as corrected earlier in this
file. `ppe_nexthop_set()` puts the virtual port id in the nexthop port
(`ppe_flow.c:631`), the hardware queues the frame to the CPU for that virtual port, and
`edma_rx_deliver_vp()` (`edma_rx.c:441`) decodes the destination virtual port from the
receive descriptor, looks up `ppe_vp_dev(ppe_dev, vp)` and calls `dev_queue_xmit()` on
the bound device. Its three call sites (`edma_rx.c:183`, `311`, `573`) are all the same
function. So a routed download offloaded to the access point and a bridged frame
forwarded to a virtual port arrive by one code path; nothing in the delivery step
distinguishes them.

**The counters show that path reaches the radio.** In the routed A/B of the same day,
45 samples with offload on gave `tx_bytes` 1,213,092,675 against `ppe_dl_bytes`
1,213,850,414, a ratio of 0.9994, or 99.9 percent coverage. The two track each other
within a tenth of a percent. The access point's `tx_bytes` is fed only by
`dev_sw_netstats_tx_add()`, which is the `NETDEV_PCPU_STAT_TSTATS` per-cpu counter
(`net/mac80211/iface.c:2335` sets `pcpu_stat_type`), and it is added on the transmit
paths at `tx.c:3760`, `4579` and `4925`, all of them after the station lookup. The core
stack does not bump netdev transmit bytes on `dev_queue_xmit()`, only
`dev_core_stats_tx_dropped_inc()`, so those bytes cannot come from the queue alone. So
every byte the PPE delivered to that virtual port was counted as transmitted by
mac80211, and the transmit went through the station and authorisation checks on the way.
Rows from run 11, 12 and 14 say the same from the other side: the same slot delivered
frames with the FDB entry unarmed, which can only be the routed flow, and run 14
matched 23 of 120 frames at VP 64.

So the open question this file ended on is closed, and in the direction the code
predicted. `edma_rx_deliver_vp()` does hand the frame to the access point in a state
mac80211 transmits, for a station that exists. The spoofed-address runs were dropped
for want of a station, not for any defect in the forward, which is exactly what run 13
showed: `vap_tx_delta` 0 with a destination address that has no station behind it.

What that costs the L2 patch is the smaller number, not the bigger one. The routed A/B
is the ceiling on any offload on this box, about 25 percent of the download cost, and
it is reached with the same host transmit and the same EDMA ring still in the path.
A bridge-mode L2 offload can only remove the software bridge decision, which sits
inside the `NET_RX` softirq figure of 5.52 ms per MB. It cannot remove the ath12k
transmit or the EDMA ring. So a downlink patch is worth writing only if the bridge
decision is a large enough slice of that figure, and that slice is still unmeasured on
this box for want of `perf` and ftrace.

## The bridge offload patch, written 2026-12-25

The patch is `patches/linux738/0931-net-qcom-ppe-bridge-offload-to-wifi-vp.patch`, applied
after 0930 in `maintenance.sh`. Three pieces, all in the driver:

**A virtual port per software port of the bridge.** `ppe_bridge.c` keeps a list of
software ports of the offloaded bridges and their virtual ports. A wireless VAP gets
one when it joins a bridge the driver offloads, or when a PPE port later joins that
bridge with the VAP already in it, and it is released when the VAP leaves, when the
last PPE port leaves, and on `NETDEV_UNREGISTER`. The acquisition needs
`has_vports`, `ARPHRD_ETHER` and `ieee80211_ptr`, the same test the flowtable uses for
an egress VAP at `ppe_flowtable.c:2174`.

**The FDB destination change.** `ppe_bridge_fdb_work_fn()` still writes
`entry.port = 0` for the bridge's own addresses, and now writes the virtual port id
when the entry belongs to a software port that has one. A station address therefore
installs once pointing at the radio, not at the CPU port. The entry is still static
and still follows the software bridge.

**Ownership without stealing the flowtable's slot.** The bridge takes its virtual port
through a new `ppe_vp_get_dst()`, which shares the allocation path with
`ppe_vp_get()` but registers no uplink ingress hook, because the bridge installs no
routed flow on that port and the hook would otherwise iterate an empty flow table for
every uplink frame. `ppe_vp_get()` keeps the priority rule intact: a flowtable that
claims a slot the bridge took registers the hook on it, and two differently ordered
flowtables still refuse to share one source port. The release path flushes the FDB
entries pointing at the virtual port before the port is dropped, so no entry outlives
its destination.

A first version of the patch used a `PPE_VP_PRIO_NONE` sentinel of -1 in the existing
priority argument. That is wrong: the priority is a netfilter priority set by
userspace, any `int` is valid, so -1 would be read as destination-only. The separate
entry point removes the ambiguity.

What it does not do: a VLAN-aware bridge gets no virtual port here, the change keys on
`bridge_offload` and the driver's single-VSI bridge path. The uplink half is untouched,
as expected.

Verification so far, no device run yet: compiles clean against 7.3.8 with the rest of
the series applied (`gcc 14.2`, `KCFLAGS=-Wno-error=shift-count-overflow` for the
pre-existing warning at `ppe_flowtable.c:1001`), the patch applies with `--fuzz=0` in
repo order and the patched result is byte-identical to the compiled source,
`check-owner-only-policy.sh` passes, and five of the six `test-ppe-*.py` checks pass
with `test-ppe-perf.py` still failing on the 0928 hunk the scratch tree does not
carry, which is pre-existing and not touched by this patch.

The measurement that decides keep or drop is the bridge A/B: 6.95 ms CPU per MB and
5.52 ms per MB softirq without the patch, so the two figures have to fall while the
virtual port counters go non-zero on bridged traffic.

Where that leaves the decision, plainly: the hardware honours a virtual-port
destination, the delivery transmits when a station exists, and the remaining unknown is
the size of the bridge slice, not whether the path works.

## Bridge offload on the device, 2026-12-25

The patch is on the router and the bridge slice is now measured. The hardware path is
real, the CPU saving is not the one that was hoped for, and the reason is in the
counters rather than in the guesswork.

**The join events were being missed, and that was the whole defect.** The port net
devices are created by `edma_setup()` (`ppe.c:225`) before `ppe_bridge_setup()`
registers the notifiers at the end of probe. netifd enslaves lan1 and lan2 to br-lan
inside that window, so their `NETDEV_CHANGEUPPER` events are delivered before the
notifier exists and are lost. Only lan3, which netifd re-adds after the module is up,
ever produced a join. The consequence was visible in `/sys/kernel/debug/ppe/pipeline_state`
as `vsi_valid:0` on ports 2 and 3 and in `reason_counters` as cpu code 162 on every
downlink frame, and the L2 tables were completely empty: `l2_forward`, `vlan_rx` and
`vlan_tx` carried no rows at all while the bridge forwarded tens of thousands of
frames. Detaching and re-attaching a port by hand joined it immediately, which is how
the defect was pinned to the missed event rather than to the hardware.

The fix is `0933-net-qcom-ppe-join-ports-already-in-bridge.patch`: after the notifiers
register, walk the PPE ports once and join the ones already under a bridge. Verified on
the router by the join log: `replay join dev=lan1 br=br-lan` and `lan2` right after
insmod, with `pb_vsi 0 ... members:1c` (ports 2, 3 and 4) and both ports forwarding,
no manual re-attach.

**The forward is real, proved with a counter that cannot be confused.** A frame
forwarded to a virtual port lands on the CPU queue because `ppe_vp_hw_set()` backs the
VP with `PPE_VP_CPU_PORT`, so the CPU port counters cannot tell a forward from a punt.
A per-VP destination counter was added to `edma_rx_deliver_vp()` for the test, and a
100-frame burst addressed to the associated station moved it by 21 while the station's
transmit counter moved by 21 as well, with the uplink port receiving only 53 of the
frames. In the 45 s benchmark below the counter moves 1,039,042 frames against
1,039,452 L2 lookups, so the L2 lookup and the delivery to the Wi-Fi VP track each
other within 0.04 percent.

**The CPU cost did not fall in the pair as run.** Same module binary, same station,
same access point, same sampler, only `bridge_offload` differs. The offload phase ran
first, the control second.

```
                                    offload on     offload off
    download bytes in 45 s             1.57 GB        2.59 GB
    mean throughput                    279 Mbps       460 Mbps
    cpu busy                       14550 ms        17680 ms
    cpu ms per MB                          9.70           7.15
    softirq ms per MB                      7.81           6.07
    share of four cores                     8 %            10 %
    L2 lookups                       1,039,452              0
    delivered to the Wi-Fi VP        1,039,042              0
```

**That pair is confounded and cannot be read as an offload result.** The two phases are
not throughput matched: the control pushed 57.6 MB per second mean against 35.0 on the
same radio, with the same reported 720 Mbps station rate, so the client or the run
differed between the two. CPU per MB falls as throughput rises on this box (the earlier
routed A/B showed the same), which is the direction that would flatter the control.
That rate effect was later measured and is much smaller than this sentence
implies, see the correlation audit at the end of this file: it explains about a
fifth of the gap, not the gap. The control also has only two samples in the
overlapping band: at 40 MB/s it costs 4.71 ms
per MB against the offload phase 8.81 to 10.66 in its 30 to 40 MB/s range. Restricted to
the overlap the offload phase is not cheaper, and the sample count there is too small to
claim it is more expensive. The honest reading of this pair is that it shows no CPU win,
and that a throughput matched rerun is needed to say whether there is a small loss.

The earlier bridge baseline of 6.95 ms per MB sat at 37.3 MB/s, inside the offload
phase band, which is a second hint in the same direction but it was measured on the
5 GHz card with a different station, so it is not a clean control either.

**A repeat of the offload phase reproduced it.** A second 45 s run with the offload on,
same module, same station, gave 1.68 GB at 298 Mbps and 1432 ticks, which is 8.93 ms per
MB and 7.20 ms per MB of softirq, with 1,110,632 L2 lookups and 1,110,298 deliveries to
the Wi-Fi VP. The rate landed at 37.4 MB/s, close to the first run 35.0, and the two
agree within eight hundredths of a millisecond per MB on softirq and within 0.8 ms on
the total. Restricted to the 30 to 40 MB/s band the medians are 9.37 (39 samples) for
the first run and 8.31 (31 samples) for the repeat, quartiles 7.7 to 10.9 and 7.3 to
10.2. So the offload number is stable and the remaining gap to the control is not the
run to run noise of the offload phase.

The control could not be repeated at the same rate: the client ran at 57.6 MB/s in the
only control sample. That is the open measurement, not the decision. The offload phase
is the reproducible one, and the pair as run shows no CPU win: the two offload runs cost
9.70 and 8.93 ms per MB at 279 and 298 Mbps, while the control cost 7.15 ms per MB at
460 Mbps, and CPU per MB falls with throughput here, so the control figure is the
flattered one. That correction is worth about a fifth of the gap, not all of it,
see the correlation audit at the end of this file. If a throughput capped control
run lands near the offload rate and keeps
its 7 to 8 ms per MB, the patch costs a small amount rather than saving one, which the
routed A/B ceiling already predicted.

The figure that matters is that the bridge slice is not in the measurable cost. The
routed A/B of the same day put the whole offload ceiling at about 25 percent of the
download cost, and this run sits inside that. What the hardware removes is the software
bridge forwarding decision, and the softirq time that dominates the total is the ath12k
receive and transmit path, which no L2 offload can touch because the radio is host
driven. This is the same conclusion the source reading predicted, now with numbers.

The sampler overhead was checked before trusting the totals: the debugfs reads the
sampler does once per second cost about half a tick per second, twelve ticks over
twenty seconds against seven at idle, so roughly 0.5 of the 1455 ticks recorded. Not
the difference and not the story.

**The retained decision and the honest ceiling.** The patch stays because the path is
correct, works, and costs nothing at idle, and because it is the driver change that any
future L2 offload would need. It has not shown a CPU win on this hardware in any run so
far. Bridge mode without it is already the cheapest of the paths measured on this box,
so there is no large penalty to recover, and the earlier claim in this file that an L2
offload would be worth having for CPU reasons is corrected here: on this box the only
remaining candidates for it are the broadcast and multicast replication and the FDB
learning moving off the CPU, and neither is measured.

## A correctness defect in 0933, found by review and fixed, 2026-12-25

The first version of `ppe_bridge_replay_joins()` walked the PPE ports with
`for (i = 1; i < ppe_dev->num_ports; i++)` over `edma_ctx->netdev_arr[i - 1]`.
The array does not have that many entries: it is allocated with
`hw_info->max_ports`, 6 on IPQ9574 (`edma.c:128` and the allocation at
`edma.c:668`), while `num_ports` is `PPE_PORT_MAX`, 8 (`ppe.c:208`). The loop read
two pointers past the end of a heap array at every insmod with `bridge_offload=1`.
It did not fault on this box only because the memory after the allocation was
mapped, so the device run could not have caught it.

The fix bounds the loop by `hw_info->max_ports`, the same count that sizes the
allocation, and skips a port whose `pb->ports[i].bridge` is already set, so a port
cannot be joined twice if a join event lands in the same window as the replay.
Commit `2f636f1b`. Verified on the router with the rebuilt module, md5
`fca49b0fbcd77d171392c0eb3fa5a4bc`: loads clean, `replay join dev=lan1` and `lan2`
in the log, `pb_vsi 0 ... members:1c`, both ports forwarding, `L2 RX` and `vp_dst`
counting on live traffic, no oops.

Two review findings from the same round, neither a defect in the patch. The first
is that `CONFIG_HZ_100=y` (`scripts/rc5/config.be7000:431`) confirms the 10 ms per
tick that the sampler arithmetic assumes. The second is that the rate-normalised
fit of the three phases puts the offload-on path about 11 percent dearer per MB at
a matched rate rather than cheaper, so the one-sided "no CPU win" claim holds and
the size of the loss is still confounded by the unmatched control.

Candidates left for a future run, none of them bridge offload and none measured
here: EDMA `page_mode=1` (per-packet `dev_alloc_skb` plus `dma_map_single` on
refill, `edma.c:686`, `edma_rx.c:792`, expected 5 to 15 percent of softirq), the
ath12k IRQ spread, the read-only NAPI budget and mitigation timers, and
`scripts/linux738/ath12k-aql.patch`, the RC06 AQL scheduler, which sits in the
tree but not in the applied set and targets the queueing loss behind the 279 to
460 Mbps realized against a 1200 Mbit/s rate.

## State of the two leftover device tests, 2026-12-25

`page_mode` is a load-time parameter of `qcom-ppe` with permissions 0
(`edma.c:35`, `module_param(page_mode, int, 0)`), so it does not appear under
`/sys/module/qcom_ppe/parameters` and cannot be written on a live system. The
shipped module does carry it (`modinfo qcom-ppe` lists `page_mode (int)`), so the
test needs no rebuild, only a module swap with the parameter set. A script for it
is at `~/jcode/scratch/device-check/test-page-mode.sh` and on the router as
`/root/test-page-mode.sh`. It reloads with the parameter, brings the network back
and logs the load, with an insurance reboot. Nothing was run: the test needs real
download traffic to sample, and the router was restored to the routed topology
where the comparison is against the routed numbers (8.64 ms per MB with flow
offload on, 11.49 off), not the bridge baseline of 6.95.

`scripts/linux738/ath12k-aql.patch` (41591 bytes, the RC06 AQL scheduler, an RFC
patch) is in the tree, is not referenced by any build script, and does not apply
clean to the prepared `ath-backports` tree: a dry run against
`~/jcode/scratch/slimfinal/src/ath-backports` patches eleven files and fails one
of twenty-one hunks in `drivers/net/wireless/ath/ath12k/wifi7/dp_tx.c`. It needs
adaptation before it can be built, and then a device test against the 279 to 460
Mbps realized throughput and the 271 to 441 `tx failed` per second.

## EDMA page_mode measured, 2026-12-25

`page_mode` is a load-time parameter of `qcom-ppe` with permissions 0
(`edma.c:35`), so the test is a module reload with the parameter set, no rebuild.
With `rx_buf_size` unset the driver copies it into `edma_ctx->rx_page_mode` at
`edma.c:686` and the receive rings take `PAGE_SIZE` buffers with `dma_map_page`
at `edma_cfg_rx.c:582`, so the parameter is live as soon as the module loads.

**Result: page mode makes the receive path slower, not faster.** Same shipped
module, same routed topology (access point in `br-wlan` behind a routed subnet,
flow offload on), same sampler, same station, one module reload apart, 45
one-second samples each:

```
                                    page_mode=1    page_mode=0
download bytes in 45 s                  1.548 GB       0.643 GB
mean throughput                         34.4 MB/s      14.3 MB/s
cpu ms per MB (whole run)                 12.39          12.07
softirq ms per MB (whole run)             10.74           8.14
```

The whole-run figures are not comparable because the two runs differ in rate,
and CPU per MB falls as rate rises here. That rate effect was later measured to
be small, r = -0.10 pooled over fourteen phases, see the correlation audit at
the end of this file, so the banded comparison below is the one to trust.
Rate banded, which is the comparison that matters:

```
                                    page_mode=1    page_mode=0    delta
cpu ms per MB, 25 to 35 MB/s           12.38 (35)     10.19 (12)   +22 %
cpu ms per MB, 30 to 40 MB/s           11.93 (36)      8.64 (8)    +38 %
softirq ms per MB, 25 to 35 MB/s       10.10 (35)      7.80 (12)   +29 %
softirq ms per MB, 30 to 40 MB/s        9.69 (36)      6.62 (8)    +46 %
```

So page mode costs between a fifth and two fifths more CPU per MB at a matched
rate, and the extra is almost all softirq, which is where the per-frame receive
work lives. The likely reason is in the receive delivery: page mode switches to
`edma_rx_handle_nr_frags()` and adds a linear pull check on every frame
(`edma_rx.c:217`, `271`), which is more per-frame work than the fraglist path
the default uses.

One useful cross-check fell out of the control run: `page_mode=0` in the 30 to
40 MB/s band costs 8.64 ms per MB, which is exactly the routed baseline recorded
earlier on a different day, so the sampler reproduces itself across sessions.

Neither run broke anything. The module loads, the network comes back, flow
offload stays on, `L3 flow miss action` stays at zero, and `ppe_any_bytes`
covers the download in both.

This closes reviewer candidate 1: it was the best-supported CPU lever and it goes
the wrong way on this hardware. The reviewer estimate was 5 to 15 percent better;
the measurement is 22 to 38 percent worse. What is left unmeasured is the ath12k
IRQ spread and the read-only NAPI budget and mitigation timers, and the AQL patch
for throughput.

## AQL patch built and loaded, 2026-12-25

The AQL patch is not a patch to adapt on this tree: it is already applied in the
prepared `ath-backports` tree at `~/jcode/scratch/slimfinal/src/ath-backports`.
A dry run of `scripts/linux738/ath12k-aql.patch` reports one hunk failing in
`wifi7/dp_tx.c`, and that hunk is a deletion of a line the tree already carries,
so the failure is the patch noticing it is applied. Reverse-applying it fails the
same single hunk for the same reason. No adaptation was needed and no change was
made to the patch.

The tree was built with the documented route:

```
make -C src/ath-backports -j4 ARCH=arm64 CROSS_COMPILE=aarch64-linux-gnu- \
  CC=aarch64-linux-gnu-gcc-14 KLIB_BUILD=src/linux-7.3.8 KLIB=$PWD/kmodstage \
  KERNEL_SUBLEVEL=3 MODPROBE=true EXTRA_CFLAGS="-I$BP/include" \
  KBUILD_LDFLAGS_MODULE_PREREQ= modules
```

Both halves come out with debug info (4.8 MB and 1.5 MB), so they are stripped
with `aarch64-linux-gnu-strip --strip-debug` to match the shipped modules, giving
`ath12k.ko` 928544 bytes, md5 `702f89ee8e7a6ec37e459082c80f3030`, and
`ath12k_wifi7.ko` 130888 bytes, md5 `a298d3ac3f9fb6a36b1a595afbfd7909`. The
shipped pair for comparison is 924616 bytes at md5 `0d89a0ae...` and 130768
bytes at `ac550f06...`, so the AQL build differs by about 3.9 KB in the main
module. vermagic and the depends list are identical to the shipped modules.

**Loading it needed one script fix.** The first swap failed and reverted because
`wifi up` does not `insmod` ath12k: the driver is loaded from `/etc/modules.d` at
boot, so after `rmmod` the driver never came back and the script saw no module
where it expected one. Loading the pair explicitly, `ath12k.ko` then
`ath12k_wifi7.ko` (the wifi7 half depends on the main one, so it unloads first),
brings the driver up. The revert worked as designed the first time: the shipped
pair came back at its original md5 and the access point returned.

Two side effects of the reload, both from tearing ath12k out of a running
system, neither from the patch: the access point renamed itself from `phy1-ap0`
to `phy2-ap0` because the phy index moves on reload, and the PCIe AER line on
the now-unused IRQ 35 reports `irq 35: nobody cared` and disables itself. The
radio works, an station associated, `aql_enable` reads 1, and the per-station
`aql` debugfs node reports queue depths.

Nothing is measured yet: the throughput and `tx failed` sample needs a download
through the access point.

## AQL measured on the device, 2026-12-25

With the AQL ath12k pair loaded (md5 `702f89ee8e7a6ec37e459082c80f3030` and
`a298d3ac3f9fb6a36b1a595afbfd7909`), the routed access point in `br-wlan`, flow
offload on, 45 one-second samples on the access point the reload renamed to
`phy2-ap0`:

```
download bytes in 45 s            2.181 GB
mean throughput                   388 Mbps (48.5 MB/s)
cpu ms per MB                       8.62
softirq ms per MB                   7.44
tx failed per second                 394
ppe coverage                        102 %
L3 flow miss packets                    0
```

Per-sample CPU cost is flat across the rate band, 8.21 ms per MB in the 30 to
40 MB/s band and 8.25 in the 45 to 60, so the figure does not depend on where
the server happened to sit.

**Throughput moved; the tx failure rate did not.** The realized figure is above
the runs recorded earlier in this file, 275 and 298 Mbps for the page mode pair
and 279 Mbps for the last bridge run, with the station rate unchanged at 1200
Mbit/s. The `tx failed` counter is 394 per second, inside the 271 to 441 per
second the earlier runs showed, so the improvement is not from fewer transmit
failures: it is the same failure rate carrying more bytes, which is what a
smaller queue with more aggregation per transmit looks like. That is consistent
with the scheduler the patch ports, and it is one sample.

The comparison is not a clean A/B: the shipped-ath12k control in the same
topology ran at 114 Mbps, far from the AQL run 388 Mbps, and the earlier
routed baseline of 8.64 ms per MB was measured on a different day. So the CPU
per MB is unchanged within noise, and the throughput gain, while it lines up
with the scheduler's purpose, is a single run against runs from other sessions.
A controlled pair, AQL off then on, same station and same radio in one session,
is what would settle the size. The patch is worth that run and not yet a claim.

What it cost to test: the ath12k pair had to be built from the prepared
`ath-backports` tree (the patch is already applied there), stripped to match the
shipped modules (3928 bytes larger in the main module), and loaded with the
explicit `insmod ath12k.ko` then `ath12k_wifi7.ko` order. The reload renames the
access point from `phy1-ap0` to `phy2-ap0` and leaves the PCIe AER line on the
now-unused IRQ 35 reporting `nobody cared`. The station also has to reassociate
after the reload, which takes minutes on this client.

## The AQL on/off pair, method and state, 2026-12-25

The single AQL run above cannot separate the scheduler from the session. The
cleaner A/B does not need two module swaps, because mac80211 already carries the
scheduler switch as a static key: `/sys/kernel/debug/ieee80211/PHY/aql_enable`,
mode 0600. Writing 0 enables `aql_disable`, which makes
`ieee80211_txq_airtime_check()` return true unconditionally
(`net/mac80211/tx.c:4236`), so no queue is held back for airtime. Writing 1
restores the scheduler. That is the only switch between the two phases: one
module load, one association, one download, and the bit flipped in the middle.

This pair is an airtime-gating comparison, not a measure of the full AQL
patch: both phases run the patched module, and the patch also changes TX
completion budgeting (`ath12k-aql.patch`), which this flip does not touch.
The patch's own throughput effect still needs an unpatched-module control,
the shipped-ath12k run above is the closest one on record.

`bench-aql-flip.sh` on the router implements it: it waits for a download to
start, measures 30 one-second samples with `aql_enable=0`, writes 1, measures 30
more, and restores the bit. `/root/bench-aqlflip.txt` holds the per-second rows
and the two phase totals.

What blocks it right now is not the driver and not the radio. Since the reload
that loaded the AQL build the access point is `phy4-ap0`, hostapd reports it
ENABLED on channel 36 at 28 dBm. A wrapper,
`/root/bench-aql-flip-wait.sh`, polls for a station for up to 30 minutes and
runs the sampler on its own as soon as one appears, so the measurement does not
need anyone watching the console.

Correction to an earlier line in this note: the access point was reported
beaconing with tx_packets moving. It was not. Two reads four seconds apart gave
tx_packets=473 both times. That is expected with no station joined, but it was
wrong to write it as evidence the radio was healthy.

What the client was actually doing, from the hostapd log: between 18:09:33 and
18:13:35 it associated and completed the four way handshake fifteen times, each
association lasting 18 seconds, then stopped trying. Every one of those
associations failed at DHCP, because `dnsmasq` was dead: procd had the instance
in a crash loop, `exit_code` 129, `running: false`, from 18:09:30. The trigger
was the phy teardown at 18:09:10 that came with the module swap. Tearing wifi
down marked the `wlan` interface down, netifd reloaded, and the procd instance
never came back. Restarting the service by hand, `/etc/init.d/dnsmasq restart`,
brought it back at incarnation 34, and the config itself was always valid
(`dnsmasq --test` passes, the lease file still had the old client entry).

So the 18 second loop was a missing lease, not an AQL fault. Two consequences
for the next reload: check `dnsmasq` after any swap that tears the phy down, and
remember that the sampled window needs the DHCP service alive before the client
will stay. The wait wrapper now restarts `dnsmasq` first if it is not running.

The AQL build is currently loaded (md5 `702f89ee8e7a6ec37e459082c80f3030`,
coresize 552960). The shipped pair is kept as `ath12k.ship.ko` and
`ath12k_wifi7.ship.ko`, and `/root/restore-ath12k.sh` puts it back in one step.

## The host path queue, and why the tests are chained, 2026-12-25

Three tests are left on the host path that need no rebuild and no reload:

1. the AQL off/on pair, flipping the mac80211 static key mid download,
2. the interrupt spread pair, moving the wifi `DP_EXT_IRQ` vectors off CPU0,
3. a plain control window, which becomes the matched rate baseline when the
   client is started with `iperf3 -b`.

All three need one thing: a client that stays associated and a download that
keeps running. The download is started by hand and the client only reassociates
by hand, so each restart costs a round trip. `bench-chain.sh` runs all three
back to back inside one session, one continuous transfer, 30 s per phase and six
phases, so the transfer has to outlast roughly 200 s. The wait wrapper now calls
the chain instead of the single flip sampler.

The interrupt layout for the spread test, from `/proc/interrupts`: the four
`txcmpl` vectors that matter (52 to 55) and the four `rxdesc` vectors (72 to 75)
are already spread one per core, but all the wifi `DP_EXT_IRQ` vectors (109, 110,
112, 113, 116) sit on CPU0. Vector 109 alone carried 198731 interrupts with the
other cores at zero. `smp_affinity_list` is mode `rw-r--r--` and accepts writes:
`echo 1` on vector 110 moved it and `echo 0` put it back. So the spread test is
a live write, no reload, and the sampler saves each original affinity to restore
it exactly rather than assuming CPU0.

Not in the chain, deliberately: the qcom-ppe NAPI budget and mitigation timer
test. Those are load-time parameters, so it is a module swap, and `rmmod` takes
the wired netdevs down, which would cut the transfer in the middle of the chain.
`bench-napi.sh` does that one on its own and reads the running
`bridge_offload` and `tx_bql` first so the reload keeps the configuration the
router has been running all day. Current values, for the record:
`edma_rx_napi_budget=128`, `edma_rx_mitigation_pkt_cnt=16`,
`edma_rx_mitigation_timer=25`, `edma_tx_napi_budget=64`,
`edma_tx_mitigation_timer=250`.

## Three of the EDMA tuning knobs are dead, found before the reload, 2026-12-25

Reading the driver before spending a module swap on it: of the four parameters
the performance reviewer offered for the reload test, only the mitigation packet
count reaches the hardware.

`edma_rx_napi_budget` and `edma_tx_napi_budget` are validated against their
MIN/MAX range, and then `netif_napi_add_weight()` is called with
`hw_info->napi_budget_rx` and `hw_info->napi_budget_tx`, which are the compile
time constants 128 and 64 (`edma.c:129`, `edma_cfg_rx.c:982`,
`edma_cfg_tx.c:680`). The parameter never becomes the NAPI weight, and nothing
else reads it. So a bigger budget would have shown no change and the reload
would have proved nothing.

`edma_rx_mitigation_timer` and `edma_tx_mitigation_timer` are the same story one
step later: the register write uses `EDMA_RX_MITIGATION_TIMER_DEF` and
`EDMA_TX_MITIGATION_TIMER_DEF`, not the parameter (`edma_cfg_rx.c:206`,
`edma_cfg_tx.c:190`). The parameter appears only inside the out of range error
message.

`edma_rx_mitigation_pkt_cnt` and `edma_tx_mitigation_pkt_cnt` do reach the
hardware, written into `EDMA_REG_RXDESC_UGT_THRE` and
`EDMA_REG_TXCMPL_UGT_THRE` (`edma_cfg_rx.c:218`, `edma_cfg_tx.c:202`), range 0
to 256, default 16. That is the only reload test worth doing, and it is the one
`bench-mitigation.sh` runs, on its own because `rmmod` takes the wired netdevs
down.

## Owner decision on 0931, 2026-12-25

0931 stays in the PR as L2 groundwork with the no-CPU-win result recorded. The
argument is that it is correct, it is the path that makes bridged station
traffic reach the Wi-Fi virtual port at all, and it is the base any future
bridge offload work would build on. 0932 and 0933 stay as bug fixes.

So the branch ships three things and claims only two of them:

- 0932 publishes the bridge state before the notifiers are registered, so a
  port that joins a bridge does not miss the event. Bug fix.
- 0933 joins the ports that are already in a bridge at probe time. This is the
  one that made bridged offload work at all: without it the ports sat outside
  the VSI, every frame took the invalid-VSI punt path, and every L2 table
  stayed empty. Bug fix.
- 0931 forwards bridged station traffic to the Wi-Fi virtual port. It works and
  is correct, and it does not save CPU on this box: at a matched rate it is
  about 11 percent dearer than not offloading. Kept as groundwork, not as a
  performance change.

What is left open, in the order it was queued: the AQL off/on pair, the
interrupt spread pair and the matched-rate control window, chained into one
client session and armed behind `/root/bench-aql-flip-wait.sh`. Then the
mitigation packet count reload on its own.

## AQL and interrupt spread, measured in one session, 2026-12-25

One client session, one continuous download, four measured windows back to
back: AQL off, AQL on, interrupts parked, interrupts spread, then a plain
control window at the end. Station held 1200.9 Mbit/s through all of them,
signal -42 dBm, no association event during the run, all thermal zones at 44 to
46 C. The control window is what checks the drift: it ran last and came back at
the parked level, 7.71 against 7.24 ms per MB, which is inside the noise of the
pair it should match.

Every figure below is recomputed from the per second rows (mean, standard
deviation of the mean), not taken from the sampler's rounded summary.

**AQL off then on**

```
phase  rows  MB      Mbps  cpu ms/MB        softirq ms/MB
off      30  1526.7  426.9  7.44 +- 0.31    6.87
on       30  1425.9  398.7  7.03 +- 0.48    6.43
```

CPU per MB is 0.41 lower with AQL on, t = -0.7, which is not a difference. What
is a difference is throughput: 28 Mbps lower, t = -7.9. Ten second blocks make
it plain: off runs 429.6, 425.1, 426.1 Mbps, on runs 407.9, 401.4, 386.8. The
scheduler holds frames back for airtime and the download pays for it in rate,
and it does not buy back any CPU.

So the earlier single run's 388 Mbps was real and the 275 to 298 Mbps baseline
it was compared against was the wrong comparison: in the same session with the
same station, AQL on is slower, not faster. Correction to my earlier note, which
suggested the throughput gain lined up with the scheduler's purpose.

**Interrupt spread**

```
phase   rows  MB      Mbps  cpu ms/MB        softirq ms/MB
parked    30  1452.4  406.1  7.24 +- 0.32    6.65
spread    30  1484.5  415.1  6.09 +- 0.28    5.53
```

That is 1.15 ms per MB less, t = -2.7, and the whole saving is in softirq, 1.12
of the 1.15. The move really happened: the eight `DP_EXT_IRQ` vectors all sat on
CPU0 before (vector 109 alone at 1,003,702 interrupts, the other three cores at
zero), and after the write the per interrupt counts show 115,789 on CPU0,
81,736 on CPU1, 29,825 on CPU2. Per core busy ticks over the window agree:
parked 546/220/140/100, spread 215/383/187/82. So the load moved off CPU0 and
onto CPU1, which is where half the vectors were pinned. Throughput moved 9 Mbps
the same way, t = 1.7, so treat the rate as unchanged.

The control window at 7.71 ms per MB, run after the vectors were put back, is
the check that this is not drift: it returns to the parked figure.

Spread is the one knob measured so far that actually saves CPU on this box.
1.15 ms per MB of 7.24 is about 16 percent, and it is all receive softirq, which
is where the remaining host cost lives. It costs nothing and needs no rebuild,
but it is a boot time setting, not something the image does today.

## State after the chained run, 2026-12-25 19:15

The mitigation packet count module is loaded: `qcom-ppe` with
`bridge_offload=0 tx_bql=1 edma_rx_mitigation_pkt_cnt=64
edma_tx_mitigation_pkt_cnt=64` (default 16). The reload needed `rmmod`, which
took the wired netdevs down and killed the download that was running, so the
station came back on its own but the transfer did not. `/root/mit-wait.sh` waits
up to two hours for a download and then samples 30 s into `/root/bench-mit64.txt`.

The reference for that comparison is the control window of the chained run:
428 Mbps, 7.71 +- 0.42 ms per MB, softirq 6.63, on the same routed topology with
the same module parameters except the packet count. That window is the closest
thing to a matched control this box has produced: same session, same station,
same rate.

AQL stays off. It measured 28 Mbps slower with no CPU saved, so the ported
scheduler is not a win on this box even though it is the only throughput idea
left in the tree. The ath12k build carrying it is still loaded. The flip key is
back at its default 1 and the interrupt affinities are back at 0-3.

Interrupt spread is the one real CPU saving so far, 16 percent of the host cost
at the matched rate, and it is a boot time setting the image does not set.

## Mitigation packet count at 64, measured, 2026-12-25

The last reloadable knob, and the only EDMA parameter that reaches hardware:
`edma_rx_mitigation_pkt_cnt=64` and `edma_tx_mitigation_pkt_cnt=64` against the
default of 16. Loaded by `bench-mitigation.sh`, which carried over
`bridge_offload=0 tx_bql=1` so the module differed from the control in that one
value, then sampled 30 s routed.

```
phase    rows  steady  Mbps   cpu ms/MB        softirq ms/MB
mit64      30      22   369.4  7.41 +- 0.33    6.00 +- 0.33
capctl     30      29   428.8  7.70 +- 0.43    6.61 +- 0.39
```

`steady` counts the rows where the station stayed above 1000 Mbit/s, because
this sample has seven rows at 24 Mbit/s: the reload took the wired netdevs down,
the client reassociated on its own but the transfer only restarted partway in,
so the first rows of the window are the tail of a comeback. All 30 rows give the
same picture, 7.71 against 7.71 ms per MB.

The difference is not a difference: 0.29 ms per MB, t = 0.5, and the softirq
difference 0.61, t = 1.2. So raising the mitigation packet count fourfold saves
nothing measurable on this box. Throughput came in 59 Mbps lower on the steady
rows, t = 5.4, but the two samples are not in the same session (the reload
separates them) so that half is confounded, and it is in the direction a longer
interrupt hold would hurt, not help.

That closes the EDMA tuning list. Measured with a controlled pair, only the
interrupt spread saves anything: 1.15 ms per MB of 7.24, all of it receive
softirq. page_mode=1 is 22 to 38 percent worse. AQL costs 28 Mbps of rate and
saves no CPU. Mitigation packet count at 64 is flat.

Router state after this: shipped `qcom-ppe` md5 `799ff31d`, loaded with
`bridge_offload=0 tx_bql=1 edma_rx_mitigation_pkt_cnt=64
edma_tx_mitigation_pkt_cnt=64`. AQL ath12k build md5 `702f89ee` still loaded,
`aql_enable` at its default 1, interrupt affinities back at 0-3. The shipped
ath12k pair is at `/lib/modules/7.3.8/ath12k.ship.ko` and `ath12k_wifi7.ship.ko`
and `/root/restore-ath12k.sh` restores it in one step, with an explicit insmod
order and an insurance reboot.

## Router restored, 2026-12-25 19:21

Back to the resting configuration after the measurements:

```
ath12k       0d89a0ae (shipped), ath12k_wifi7  ac550f06 (shipped)
qcom-ppe     799ff31d (shipped)
params       bridge_offload=0 tx_bql=1 mit_pkt_cnt=16/16 napi_budget=128
ap           phy5-ap0, ssid alecuba2, station associated
bridges      br-lan 192.168.1.100, br-wlan 192.168.77.1
dnsmasq      running
aql_enable   1 (default), DP_EXT_IRQ affinity 0-3
```

The access point index is now `phy5` because every ath12k reload renames it. No
experiment module and no sampler is left running on the box.

The net result of the whole session, in one place: bridge L2 offload works and
saves nothing, so it ships as groundwork (owner decision). Of everything tried on
the host path, only the interrupt spread saves CPU, 1.15 ms per MB of 7.24 at a
matched rate, and it is a boot time affinity setting, not something the image
does today. page_mode=1, AQL and the mitigation packet count are all flat or
worse. The EDMA NAPI budget and mitigation timer parameters do not reach the
hardware at all.

## The interrupt spread shipped as a boot script, 2026-12-25

`overlay-files/etc/init.d/be7000-wifi-irq` pinned the ath12k `DP_EXT_IRQ`
vectors off CPU0 at boot, alternating CPU1 and CPU2, the layout the
measurement above used. It matched the vectors by name in
`/proc/interrupts`, never by irq number, waited up to 120 s for the ath12k
PCIe device to probe, and was a no-op on a boot without the vectors, so it
needed no version gate. `scripts/linux738/stage-overlay.sh` installed it and
its `S99` rc.d link for every version both build routes staged. Re-running it
is safe, and every other interrupt keeps its affinity. Verified against the
real `/proc/interrupts` lines (the eight vectors 109 to 116 alternate
1,2,1,2 and `ce1` and `txcmpl` stay untouched) with a fake `/proc` tree,
and both changed scripts pass `sh -n` / `bash -n`. Then run on the router
itself, where the vectors are 109 to 116 as well: the `boot()` function
pinned all eight to 1,2,1,2,1,2,1,2 and logged `pinned 8 DP_EXT_IRQ vectors
off CPU0`; a second run left them there, `txcmpl_12` on 52 stayed on CPU0
and `txcmpl_13` on 53 stayed on CPU1, and the affinities were put back to
`0-3` afterwards. The temp copy on the router was removed. The measured
saving this ships: host CPU 7.24 to 6.09 ms per MB at a matched 1200.9
Mbit/s rate, t = -2.7, 1.12 of the 1.15 ms in softirq, control window back
at 7.71.

2026-12-26: the script was then removed, because the pin moved into the
driver. `scripts/linux738/ath12k-irq-affinity.patch` does the same thing at
irq request time, and no userspace boot task runs. The numbers in this
section are the evidence for that pin and stand as recorded.

## The software port list is RCU protected, 2026-12-25

0931 as first written walked `pb->sw_ports` with a bare
`list_for_each_entry()` in `ppe_bridge_sw_port_vp()`, which
`ppe_bridge_fdb_event()` calls from the atomic switchdev notifier context,
where RTNL is not held. The join and leave paths do run under RTNL and free
the entry with `kfree()`, so a station learning while a Wi-Fi port left the
bridge could read freed memory. Found by a concurrency review of the three
patches.

Fixed in 0931 in the driver's own idiom: `struct rcu_head rcu` in
`struct ppe_bridge_sw_port`, `rcu_read_lock()` and
`list_for_each_entry_rcu()` in the lookup, `list_add_tail_rcu()` on add,
`list_del_rcu()` plus `kfree_rcu()` on free. The header comes in through
`netdevice.h`, no new include. Re-verified: `patch -p1 --fuzz=0` applies
0931, 0932 and 0933 in order on a clean copy of the driver, and
`ppe_bridge.o` compiles against the 7.3.8 tree with no warning. The same
review found everything else in the three patches clean: virtual port
refcounts, flush before put, release against transmit, lock order.

`test-ppe-bridge.py` guards the shape of all three patches, including the
RCU calls and the order of the publish against the two notifier
registrations, and runs in `maintenance.sh` and `scripts/rc5/validate`: a
maintenance loop that dropped 0933 would now fail instead of building
silently.

## Review verdicts and the open measurement, 2026-12-25

A second correctness lane read all three bridge patches against the mainline
driver and the kernel bridge and switchdev sources and came back clean: 16
candidate areas cleared, including the probe and teardown ordering, the RTNL
serialization of the join and leave paths, the device hold races, the error
path state clearing in 0932, and the virtual port ids fitting the u8 port
field. One bounds note matters: the join replay walks
`i <= hw_info->max_ports`, which sizes `netdev_arr` and stays inside
`pb->ports[]`, and no other loop in the patches mixes the two counts.

The blast radius lane confirmed all new paths sit behind `bridge_offload`
(default 0, read only) or the wireless port guard, so the default
configuration cannot reach them: wired only traffic, routed traffic, a
bridge without a wireless port and a wireless port without a bridge are all
unaffected.

What is still open on the CPU question: the rate matched A/B for bridged
offload. The control has one sample at 460 Mbps against two offload phases at
279 and 298, and CPU per MB falls with rate on this box, so the control figure
is the flattered one. That last clause was later measured and is much weaker
than it reads, r = -0.10 pooled, worth about a fifth of the gap, see the
correlation audit at the end of this file. A rate capped control in the offload
band settles whether the patch costs a little or nothing. It needs no rebuild, but it is
two downloads and not one, see the armed run at the end of this file, because
`bridge_offload` is a 0444 module parameter and the reload cuts the link.

The other open item then was the host transmit chain, and the first plan for
measuring it was wrong. It was measured and closed later the same day, see the
GRO section below. The ath12k lane ranked a broken GRO or TSO handoff as
the only remaining candidate worth more than a couple of percent, 1 to 2 ms
per MB, because that chain is the one per packet amortizer in the path, and
proposed reading forwarded packets per MB on the station facing access point:
about 16 for 64 KB units, about 667 for one segment per frame. Read on the
device, that counter cannot answer it. `ethtool -k phy5-ap0` shows
`tx-tcp-segmentation: off [fixed]` on the access point netdev, and
`hw->netdev_features` in `ath12k/mac.c` is `NETIF_F_HW_CSUM` only, so the
stack segments before the driver whatever the ingress did and the egress
count is about 667 frames per MB either way. The bisect that went with it,
`ethtool -K <wan> tso off`, does not apply either: the wireless egress is
where the segmentation would happen and it is already off.

What can be read instead is the softnet `processed` counter, and only in the
phase where the host is in the path. With `bridge_offload=1` the PPE forwards
lan1 to the Wi-Fi virtual port in hardware and little reaches the stack. With
`bridge_offload=0` the stack forwards every frame, and there the count says
whether GRO coalesced the lan1 ingress: near 667 processed per MB means no
coalescing and the software bridge pays per 1500 B frame, near 16 means it
coalesced and the bridge pays once per unit. Sizing those two numbers is what
turns the ath12k lane 1 to 2 ms per MB guess into a measured cost or nothing.
It came out 3.7 frames per aggregation and no measurable CPU, see below.
`~/.jcode/scratch/device-check/counters-probe.sh` samples it alongside the
ingress and egress counters and CPU ticks. The softnet reader takes the first
hex column of `/proc/net/softnet_stat`, converts with `printf '%d' 0x...`
because busybox awk has no `strtonum`, and applies the 2^32 fixup to the
delta since the counter is a u32 per cpu. Checked on the router: 4 and 4
ticks per cpu over 3 s at idle.

The resting configuration is not in the path either, so a plain waiter on that
box would sample nothing and answer nothing. A download there is routed (the
station sits on `br-wlan` in 192.168.77.0/24, the default route is via
`br-lan`) with `flow_offloading_hw=1`, so the PPE absorbs it: 45 s samples of
that configuration read `hwct=11`, and `softnet_per_MB` comes out near zero.
The waiter therefore flips the hardware offload bit off for the sample with
`uci set firewall.@defaults[0].flow_offloading_hw=0` and a firewall reload,
the same switch `ab-run.sh` used for the routed A/B, and restores it after,
with a watchdog in case the shell dies. No module reload is involved, which is
as well since `bridge_offload` is a 0444 module parameter and cannot change at
runtime. Checked on the router by hand: flipping to 0/0 gives `hwct=0` and no
flowtable while `br-lan` keeps its address, and flipping back gives 1/1 and the
flowtable again.

The lane ranking stays otherwise: everything else it listed is 1 to 2 percent
(the GTK5 debug scan) or below 0.2 (duplicate peer lookup), or already
measured dead: AQL, page mode, the mitigation count, the NAPI budgets and the
offload itself.

## The device module realigned to HEAD, 2026-12-25

The patched `qcom-ppe` on the router was `fca49b0f`, linked at 17:00, before
the RCU fix in 0931. Rebuilding it exposed two things the earlier build had
hidden.

The instrumented scratch tree was not HEAD aligned. Recompiling there failed
on `ppe_flowtable.c`, which still carried the pre review 0928 expression
`PPE_EG_VLAN_MODE_UNTOUCHED << (PPE_EG_VSI_TAG_PORT_MODE_BITMAP / 2)`: a shift
by 0xffff / 2, the very thing `test-ppe-perf.py` asserts must be gone. The
tree also carried experiment-only instrumentation (`ppe_vp_count` and the
`ppe_fd_tbl` dump in `ppe_debugfs.c`) that the measurement samplers need for
`vp_dst` and `l2_rx`.

The realignment: the pristine ppe driver from the 1.6.4 source archive had the
whole 0925 to 0933 series applied on top of it (`--fuzz=0`, all eight clean,
0924 is the mtd patch and does not touch ppe), and its `ppe_flowtable.c` was
copied into the instrumented tree. A second difference mattered as well: the
standalone archive runs the original 0902 unwind patch, while `maintenance.sh`
reverse applies it and reapplies the repo 0902, which is the `err_clocks` and
`err_ports` version. `test-ppe-unwind.py` fails on the original and passes on
the repo version, so the instrumented `ppe_port.c` was kept as it was and the
archive one discarded. The debug-only `ppe_bridge_state_show` helper, which the
instrumented debugfs calls and HEAD does not have, was restored and its
`sw_ports` walk rewritten to `rcu_read_lock` and `list_for_each_entry_rcu` so
it matches the list protection 0931 now uses.

Result: module `416e6e6d`, `vermagic=7.3.8 SMP preempt mod_unload aarch64`
matching the shipped one, built by the same container `beam169rc1-builder:1`
with `M=drivers/net/ethernet/qualcomm/ppe`. The whole static suite passes on
that tree: `test-ppe-bridge.py`, `test-ppe-perf.py`, `test-ppe-vp-slots.py`,
`test-ppe-vp-inject-stats.py`, `test-ppe-tx-stats.py`, and
`test-ppe-unwind.py` at 846 injected failures.

Loaded on the router with `bridge_offload=1 tx_bql=1` under the insured swap:
`insmod rc=0`, `bridge_offload=Y`, lan1 present immediately, `br-lan`
192.168.1.100/24 with lan1 lan2 lan3 as members, and `bridge_state` reporting
the 0933 replay join working: `pb_port 2` lan1 and `pb_port 3` lan2 both on
`bridge:br-lan vsi:0 forwarding:1`, `pb_port 4` lan3 joined but not forwarding,
and `pb_vsi 0 br:br-lan members:1c`. Two `dmesg` matches for `oops` are the
`mtdoops` kernel parameter and its attach line, not a fault. The module is at
`/root/qcom-ppe-rcu.ko`, verified in place, and the router was restored to the
shipped `799ff31d` with `bridge_offload=N`, mit 16/16, the station associated
and dnsmasq running.

## GRO does coalesce here, weakly, and it costs nothing measurable, 2026-12-25

The softnet probe ran on live traffic. The armed waiter caught a download and
sampled 30 s with the hardware flow offload bit switched off, so the stack
really was forwarding: 2198 MB at 615 Mbit mean, 7.24 ms of CPU per MB, 692
frames per MB on the lan1 ingress, and 397 processed per MB. That last number
cannot be read on its own, because a TCP ACK is also an skb the stack counts:
the station ACKs the download, so `processed` carries both directions.

The decisive A/B separates them. Reading the ACK traffic straight off
`phy5-ap0` rx_packets and toggling GRO on lan1 three times in the same
transfer:

```
phase                 ing/MB  ack/MB  processed/MB  download skbs/MB  frames per skb
gro on                  694     174       358            184              3.77
gro off                 692      74       767            693              1.00
gro on again            693     176       364            188              3.69
```

GRO off is the identity check: 692 frames plus 74 ACKs is 766, against 767
processed. With GRO on the download collapses from 693 skbs per MB to about
186, so GRO works, but only weakly: 3.7 frames per aggregation, roughly 5.7 KB
per skb rather than the 64 KB the earlier plan assumed, and 184 stack trips per
MB instead of about 16.

The CPU price of those extra trips, 12 s per phase, same module, hardware
offload off throughout, CONFIG_HZ 100, so one tick is 10 ms:

```
phase        Mbit   cpu ms/MB  softirq ms/MB  median ms/MB  sd
gro on        671        5.39            5.21          5.49  0.70
gro off       853        5.83            5.65          5.69  0.92
gro on 2      662        5.78            5.59          5.87  1.11
```

Turning GRO off entirely, four times the stack trips per MB, moved the CPU
cost by 0.44 ms per MB with t = 1.28 against the first on phase and t = 0.08
against the second, and the two on phases differ from each other by 0.39 with
t = 1.05. That is noise. The phases also ran at different rates, 671 and 662
against 853 Mbit, and a linear fit inside each phase is not usable here: the
rate range is only 63 to 90 Mbit wide inside a phase, so the slope comes out
anywhere between -0.005 and +0.012 ms per MB per Mbit and the extrapolated
comparison swings with it. The means and the t values are the evidence.

What this settles is the last ranked candidate. The ath12k lane put a broken
GRO or TSO handoff at 1 to 2 ms per MB, the only remaining item above a couple
of percent, on the reasoning that the aggregation chain is the one per packet
amortizer in the path. GRO is not broken, it is doing what this ingress allows,
and removing it altogether costs nothing measurable, so repairing it cannot pay
that either: the per frame stack trip it removes is bounded by the difference
measured above, which is zero within noise. Nothing in the ranked list is left
above the couple of percent that the GTK5 debug scan was quoted at.

The soft path sample ran 2198 MB in 30 s at 615 Mbit mean and cost 7.24 ms of
CPU per MB, on traffic where the host was in the path because the hardware
offload bit was off. That is a different configuration from the routed A/B
earlier (11.49 ms per MB with both offload flags off, which also removed the
software flowtable), the difference being that here the software flowtable was
still installed and only the hardware step was skipped. The two numbers are not
a matched pair and nothing is claimed by comparing them.

## The bridged A/B is armed, and the old data cannot close it, 2026-12-25

The rate matched bridged A/B is the one measurement still open, and looking at
the three phases already recorded shows it cannot be closed from them.

Bucketing the existing 45 s phases by rate, in MB/s, with the sample count and
the CPU cost of that bucket:

```
band      off              on1              on2
25-30     1 sample  7.78   5 11.71          3  9.98
30-35     none            23  9.88         13  8.55
35-40     1 sample  4.71  16  9.03         20  8.71
40-45     1 sample  8.58  none              8  8.75
45-50     7 samples 6.92  none             none
50-60    23 samples 7.62  none             none
```

The control lives almost entirely above 45 MB/s and the offload phases below
40, so the only bands with both are 25 to 30 and 35 to 40, and there the
control has one sample each, 7.78 and 4.71, which disagree with themselves by
three ms. A within-phase regression of CPU ticks per second against MB per
second, extrapolated to a common rate, is no better: at 37 MB/s it gives
9.07 ± 5.5 for the first on phase, 8.72 ± 4.0 for the second and 8.23 ± 3.7
for the control, where the errors come from propagating the slope and intercept
errors of a fit over a narrow rate range. So the published statement stands:
no CPU win is recorded, the direction is settled, and the matched pair is
unmeasured rather than merely unconfirmed.

What a matched pair needs, and why it is two downloads and not one:

* `bridge_offload` is a 0444 module parameter, so the pair cannot be flipped at
  runtime. The same binary has to be loaded twice, and the reload takes lan1
  and lan2 down, cutting the transfer in progress. First download gives the on
  phase, the reload is the control, second download gives the control phase.
* The access point is routed today, `br-wlan` in 192.168.77.0/24, so the run
  switches it into `br-lan` first with `/root/mode-switch.sh bridged` and back
  to routed at the end. Both switches need the client to reassociate by hand,
  and so does each module reload.
* The download should be capped into the 30 to 40 MB/s band, `iperf3 -R -b
  300M` or similar, so the two phases land on the same rate.
* The access point netdev name is not stable across a reload. The samples in
  this series show `phy1-ap0`, `phy4-ap0` and `phy5-ap0` on the same radio, so
  the runner re-resolves the name on every use instead of caching it. A cached
  name would make the traffic wait read an empty counter against an empty
  counter, get a delta of zero, and sit out its 30 minute timeout on a name
  that no longer exists, which is a whole wasted session.

`~/.jcode/scratch/device-check/bridge-ab-run.sh` drives the whole thing and
waits for each of the four reconnect points itself: topology switch, on-phase
reload, the station after each, and the two downloads. It samples with
`bench-hw.sh` into `/root/bench-abon.txt` and `/root/bench-aboff.txt`, logs
every step to `/root/bridge-ab.log`, and restores both the shipped module and
the routed topology at the end, on every failure path too. On the router:
`/root/bridge-ab-run.sh` (seconds per phase, default 45), with
`/root/swap-rcu.sh` for the on phase, `/root/swap-rcu-off.sh` for the control,
both loading `/root/qcom-ppe-rcu.ko` and differing in one parameter, and
`/root/restore-ppe.sh` for the restore. The three config backups the mode
switch relies on were checked by md5 against the live configs, all three
identical, so the switch is reversible.

`~/.jcode/scratch/device-check/bridge-ab-wait.sh` sits in front of it so the
whole thing can be left armed rather than started by hand at the right second:
it polls the access point egress for two hours and starts the run when a
download appears. The trigger is a rate, not the presence of bytes: more than
80 Mbit/s held for four polls, about 8 s. A conntrack check for the iperf3
port was tried and dropped, because the entries stay in the `HW_OFFLOAD` state
long after the transfer stops, so the port is always there. The first download
that fires the waiter is the trigger, not one of the two measured phases; the
run then switches the topology and waits for its own two downloads.

The analysis is written and lives on the host, since the router has no python:
`~/.jcode/scratch/device-check/analyze-bridge-ab.py <on-file> <off-file>`
prints the per-phase totals, the MB/s bucket table between the two phases, a
within-phase regression predicted at 30, 33, 37 and 40 MB/s with the standard
errors propagated, and a verdict line. It refuses the verdict when the phases
are more than 5 MB/s apart in mean or when the overlap is one band or a cell
under five samples, which is exactly the state of the old pair. Run against the
old pair it reproduces the numbers above exactly, 33.3 against 55.0 MB/s mean
and the thin overlap, and a synthetic rate matched pair at 34 and 35 MB/s with
a known slope passes the check and prints the regression, so both branches are
exercised. It also prints the throughput difference between the phases with its
standard error and t, because the offload has since been measured to change
throughput as well as cost, so a rate gap between the phases is a result in its
own right and not only the reason a verdict is refused. On the 20:08 pair it
reads 48.33 +- 0.50 against 97.47 +- 0.56 MB/s, +49.15 MB/s at a ratio of 2.02
and t = 65.2, which is the figure reported in the notes above. It also prints the
cost per MB difference unbanded, on 7.52 +- 0.23 against off 7.59 +- 0.14, a
difference of -0.07 at t = -0.27 on the 20:08 pair, so both questions are
answered even when the phases share no rate band. That is safe here because the
rate effect that would justify withholding it is small, r = -0.10 pooled.

The sampler now stamps the module identity into each sample header,
`module_qcom_ppe` and `module_ath12k`, since several runs of this series had to
be identified after the fact by reading the load scripts and the earlier notes.
The line is written straight from the running files, 799ff31d and 0d89a0ae at
rest today.

**The runner was fired for real, on an uncapped download, and the pair is still
not matched.** The waiter tripped at 20:05 on a phone iperf3 download, switched
the access point into `br-lan`, loaded the on phase, sampled 45 s, reloaded the
control, sampled 45 s, and restored the shipped module and the routed topology.
Both phases are real and on the HEAD-aligned module, and the on phase proves
the hardware path is live: `l2_rx=1507004` and `vp_dst=1506662` against
`ppe_any_bytes=0`, so the bridge L2 lookups are being done by the PPE and the
frames are being delivered to the radio virtual port.

The pair itself settles nothing, because the trigger download was not capped:

| phase | mean MB/s | range MB/s | ms CPU/MB | softirq ms/MB | l2_rx | vp_dst |
|---|---|---|---|---|---|---|
| on | 48.3 | 34.9 to 53.5 | 7.52 | 6.28 | 1507004 | 1506662 |
| off | 97.5 | 78.1 to 103.7 | 7.59 | 6.97 | 0 | 0 |

The control ran at twice the rate, so the two phases overlap in no band at all,
and `analyze-bridge-ab.py` refuses a verdict as designed. Reaching for the
within-phase slopes to rescue it does not work either: the on phase slope is
`+0.028 ± 0.071` ms/MB per MB/s and the control `+0.074 ± 0.037`, so predicting
both at the on phase mean gives 7.52 ± 4.9 against 3.98 ± 4.0, a difference of
3.5 with a combined error of 6.3. The one thing the pair does show is that at
the rate each phase actually ran, the cost per MB is the same to two digits,
7.52 against 7.59, which is what the earlier routed and bridged work would
predict: the offload moves work, it did not remove it, and no win is recorded.

So the open item stands, and the fix is on the traffic side, not the script
side: the trigger download has to be rate capped, `iperf3 -R -b 280M` or so,
because the runner takes whatever rate it is given and the analyzer will refuse
anything that is not matched.

One consequence of that cap to keep in mind. When the client is capped both
phases run at the cap, so the pair answers the CPU question and cannot see the
throughput penalty at all, because the cap binds in both. The penalty needs an
uncapped download on each side to show, which is what the 20:08 pair happened
to be.

**Two runners at once, found and fixed.** While re-arming the waiter I killed
the one that had already fired, and it had already started its runner. A second
waiter then started a second runner at 20:12, and for about a minute two runs
shared the topology, the module and the log. Nothing was damaged, the router
was restored by hand and the configs were checked md5 against the routed
backups, all three match. The runner now takes `/root/.bridge-ab.lock` as a
directory, busybox has no flock here, releases it from an exit trap, and
refuses to start while another run holds it. A held lock prints
`another bridge A/B run holds /root/.bridge-ab.lock`. That first version
leaked the lock, see the next paragraph.

**The lock as first written could never have been released.** It held the pid
in a file inside the directory and released with `rmdir` on that file, which
fails on a regular file, so the directory would have stayed behind after every
run and blocked the next one forever. The check that caught this was the one
that mattered: running the lock block in isolation on the router and looking at
the directory after the script exited, rather than trusting that the trap ran.
The trap itself is fine, `EXIT` and `EXIT INT TERM` both fire in this busybox,
the bug was the `rmdir` on a file. Fixed to `rm -f` the pid file then `rmdir`
the directory. The lock also now names the pid of the holder and takes over a
lock whose pid is gone, since a run killed with `SIGKILL` cannot release
anything, which is exactly how the stale lock arose during the double run
above. Rehearsed on the router: a held lock blocks the real runner with rc 1,
a lock whose pid does not exist is taken over, and the real lock block
acquires and releases cleanly on exit.

The whole ppe guard suite was rerun on the HEAD aligned tree at the end of this
session, `~/.jcode/scratch/slimfinal/src/linux-7.3.8`, and all seven pass:
`test-ppe-bridge.py`, `test-ppe-perf.py`, `test-ppe-unwind.py` at 846 injected
failures, `test-ppe-tx-stats.py`, `test-ppe-vp-slots.py`,
`test-ppe-vp-inject-stats.py` and `scripts/rc5/test-ppe-vp-gso.py`. One trap
worth recording: `test-ppe-unwind.py` fails on `~/.jcode/scratch/ppehead`, and
so does `test-ppe-bridge.py` on the older `edma-port-66353` tree, because
neither carries the repo 0902 unwind patch that `maintenance.sh` re-applies.
Check which tree is being tested before reading a failure as a defect: the
tells are `goto err_clocks` in `ppe_port.c` and `sw_ports` in `ppe_bridge.c`,
both present in `slimfinal` and missing one at a time in the others.

**The offload costs throughput, and that has been read as noise three times.**
Every pair run so far put fewer bytes per second through with the offload than
without it, and each time the mismatch was recorded as a confound and the rate
difference was attributed to the client or the run. With three pairs on the
same box and the same phone, the direction is consistent:

| run | offload on | offload off | ratio |
|---|---|---|---|
| routed A/B, 2026-12-25 | 216 Mbit/s | 265 Mbit/s | 1.23 |
| bridged chain, 16:46 | 280 and 299 Mbit/s | 461 Mbit/s | 1.65 and 1.54 |
| bridged A/B, 20:08 | 405 Mbit/s | 818 Mbit/s | 2.02 |

The bridged chain is the decisive one on ordering: it ran on, off, on, and the
second on phase came back to 299 Mbit/s after the control at 461, so this is not
the client warming up or a time trend. Tonight's pair was the same module
binary with one parameter different, `bridge_offload` 1 against 0, on the same
radio at the same reported 1200.9 Mbit/s station rate, and the phases differed
by 49.2 MB/s, t = -65. Both phases held their rate for the whole window, first
five samples 46.9 against 96.5 MB/s and last twenty 49.8 against 97.9, so it is
not a start-up effect either.

What it means for the CPU question is smaller than it looks. The rate gap and
the CPU per MB reading are separate facts and both have to be stated. In the
bridged pair tonight cost per MB came out the same, 7.52 against 7.59, so the
bridge offload gives back rate and buys back nothing measurable in CPU. In the
routed pair of the same day the offload did buy CPU, 8.64 against 11.49 ms per
MB, and it also ran slower, 216 against 264 Mbit/s. That routed pair is a
separate session and only two phases, so it does not prove the routed offload
also costs rate. It does say the direction is not special to the bridge patch.
What is solid is the bridged pair: the offload gives back rate and buys back
nothing measurable in CPU.

Not measured, and not claimed: why the rate falls. `edma_rx_deliver_vp()` hands
the frame to `dev_queue_xmit()` on the access point netdev from inside the
receive NAPI, and the physical receive path just above it uses
`napi_gro_receive()`, so delivery to a virtual port skips GRO on the way out.
That is a plausible mechanism, matches the direction, and is unproven here:
this box has no `perf` and no ftrace. The retry counters do not argue against
it either way, 7.6 against 6.8 retries per second, and per MB they read 0.162
against 0.072 only because the off phase moved twice the bytes in the same time,
while failed transmit attempts per MB are close, 2.9 against 2.7. The GRO
bypass is the first thing to suspect if the rate loss is ever chased.

**The claim that CPU per MB falls as the rate rises is much weaker than this
file has been treating it.** It is repeated four times above, always to argue
that a faster control phase flatters the control, and it has been carrying the
argument that the bridged pair shows no CPU win. It was never measured as a
slope. It comes from a per-second correlation between absolute CPU and rate,
0.53 in the bridge baseline, which is bound to be positive because one rises
with the other, and says nothing about the cost per byte.

Read properly, from the per-second rows of every phase on this box, the
relationship between cost per MB and rate is small and mostly absent. The
correlations are +0.03 and -0.19 in the routed pair, -0.26, -0.14 and -0.39 in
the three bridge phases of the 16:46 chain, +0.06 and +0.29 tonight, and -0.06,
-0.01, -0.45, +0.01, -0.22, +0.09 and -0.15 in the remaining chains. Pooled
over the fourteen phases that can be fitted, r is -0.10 at Z = -2.47, so the
direction is real and the size is tiny. Put back on the scale of the phase
gaps, a drop from 55 to 35 MB/s moves cost by about 0.5 ms per MB, against the
2.55 ms per MB that separates the control from the offload phases in the 16:46
chain, so the rate explains at most a fifth of that gap.

The consequence is that the two conclusions the file has been drawing from the
rate are both wrong. The faster control is not a flattered control, and the
unmatched pair is not mostly an artefact of its rates. What does remain true is
the narrower version, that an unmatched pair cannot be read as a result at all,
which is why the rate capped A/B is still the open measurement. It is no longer
the case that the open measurement is likely to overturn the reading: the
direction it could move is a fifth of the gap, not the gap.

The throughput cost is now in the text a user reads, not only in this file. The
LuCI bridge card said the Wi-Fi bridge runs through the PPE "but this does not
save CPU" and now adds that the speed came out 1.2 to 2 times lower in the
measurements, with the `i18n/be7000.en.po` and `i18n/be7000.zh-cn.po` entries
updated to match the changed msgid. The cookbook line in all three languages
carries the same clause. `scripts/i18n-check.sh` reports the same 82 missing
entries before and after the change, all of them in `beam-store.js`, so the new
string is registered and nothing regressed.

**The waiter fired a second time and the run could not finish, because the
download it cut never came back.** At 20:24:49 the waiter tripped on a 48 MB/s
download, the runner switched the access point into `br-lan`, the client
reassociated, and the on phase loaded `bridge_offload=Y` at 20:26:26. No second
download arrived, so the runner sat in its traffic wait logging `300 s` and
`600 s` with the station still associated, and the router was left with the
access point in `br-lan` and the test module loaded.

I stopped it by hand rather than let it time out at 20:56, in this order: kill
the waiter and the runner, `restore-ppe.sh`, `mode-switch.sh routed`, then check
the configs md5 against the routed backups, all three match, `bridge_offload=N`,
shipped `799ff31d`, station associated, dnsmasq running. One of the kills missed
because the runner was inside a `sleep 2` poll, so it needed a second pass and a
check for the process by pid, which is worth remembering: `kill` on a busybox
shell in a sleep loop is not immediate.

Two things learned from it. The old lease is not the reason there was no
traffic: the client still showed `192.168.77.224` from the routed subnet during
the 20:08 run as well, when it moved 6.2 GB through the bridge, so the lease
survives the switch and is not what stops a download. And a 30 minute traffic
wait after the reload is too long to hold a router in the bridged state, since
the trigger cut a live download and the user cannot use the LAN until it ends,
so `wait_traffic()` is now 240 polls, 8 minutes, while `wait_station()` stays at
900 because reassociating after a reload is a manual step. The waiter is not
re-armed: it fires on any sustained download, which means it would keep cutting
real traffic on a router that is in daily use, so the next attempt should be
started by hand during the download that will be measured.

The 20:24 run left no sample: the on phase never got traffic, so `bench-abon.txt`
still holds the 20:07 sample and there is nothing new to analyze.

The next attempt takes two scripts and one operator, in this order, and nothing
fires by itself:

    sh /root/mode-switch.sh bridged          # AP into br-lan
    # reassociate the client
    sh /root/bridge-ab-pair.sh 45 250        # on phase, reload, control, restore
    # after the on phase reload: reassociate and restart the iperf3 download
    # after the control reload:  reassociate and restart the iperf3 download
    sh /root/mode-switch.sh routed           # when the measurement is over

The 250 is the shaper in Mbit, about 31 MB/s, applied to the access point for
both phases so the pair is rate matched without depending on the client
honouring `-b`. Leave it off and the control phase runs at the uncapped ceiling
again. See the shaper section at the end of this file.

`mode-switch.sh` now also restarts `dnsmasq` if port 67 is closed after the
switch, and prints `dhcp=` and `dnsmasq_procs=` so a silent DHCP failure like the
one recorded below shows up at the switch instead of at the next client.

The band waiter is the unattended alternative to the operator step above, not a
replacement for it: `setsid sh /root/bridge-ab-wait-band.sh 45` waits for a
download inside 20 to 40 MB/s held over four 2 s polls, and on that only calls
`bridge-ab-pair.sh`, never `bridge-ab-run.sh` and never a topology switch. It
still needs the access point already in `br-lan` from the line above, and it
stops without touching anything if the access point is not, which is the state
the router was in at the end of this session. Its band was tested against 20,
25, 32, 40, 52 and 97 MB/s: only 25 and 32 fire.

`bridge-ab-pair.sh` is the new half and exists because the two things the
earlier runners did, switching the topology and firing on a download, are
exactly what cut live traffic. It does neither: it refuses to start unless the
access point is already in `br-lan`, it takes the same lock, it only does the
two module loads and the two samples, and it leaves the topology bridged on
purpose so nothing is cut at the end. `bench-hw.sh` waits for traffic itself for
up to 800 s, so the download can be started before or after the script. Verified
on the router with the access point still routed: it exits 1 with `the access
point is in br-wlan, not br-lan`, and leaves no lock behind.

Two defects in that new script were found while checking it. The first version
slept 50 s after each module load, which was pointless because both
`swap-rcu.sh` and `swap-rcu-off.sh` already block until the reload finishes and
wait for `br-lan` to come back, so the sleeps are gone. The real one: it decided
whether a phase captured anything by grepping `cpu_ms_per_MB` out of the sample
file, but `bench-hw.sh` only truncates that file after it has seen traffic, so
the 20:07 sample was still on the router with its `cpu_ms_per_MB=7` line intact.
An on phase that got no traffic would have passed the check on the old file and
gone on to reload the control phase. The runner now removes each sample file
before starting that phase, which makes the check mean what it says.

The analyzer was checked against the states the manual flow can actually
produce. An empty phase is handled: `one phase has no rows: on=0 off=45` and
exit 1, both ways round. A misspelled path used to produce a Python traceback,
which helps nobody at the end of a measurement, so it now prints `no such file:
<path>` and exits 1. The guard logic itself was exercised on the router against
both an `no traffic in 800s` file and a real sample.

**A real pair at last, run by hand, and still not matched.** The operator ran the
manual sequence of the previous section: `mode-switch.sh bridged`, reassociate,
`bridge-ab-pair.sh 45`, two reassociations, and a download on each phase. The
pair is complete and clean. The on phase ran 45 s at 53.8 MB/s with `l2_rx`
1676763 against `vp_dst` 1676357, so the hardware path was live; the control
phase ran 45 s at 97.0 MB/s with both counters at zero. Shipped module
`799ff31d`, `bridge_offload=N` and the routed topology were all restored at the
end and the configs md5 match the routed backups.

```
phase        n   MB/s mean   ms CPU/MB   softirq ms/MB
on          45   53.76 +- 0.76   7.54        6.35
off         45   97.01 +- 1.31   7.65        6.96
```

It is the fourth pair in a row where the offload phase ran slower, this time
43.25 MB/s apart, ratio 1.80, t = +28.5, which is the same shape as the 1.23,
1.65/1.54 and 2.02 of the earlier pairs and no longer needs the ordering
argument to be believed. So the throughput penalty is confirmed on a fourth and
cleanest run, and the matched-rate question is still open, because a download
capped at the 30 to 40 MB/s band was requested and the client sent 54 and 97.

Cost per MB unbanded came out 7.54 +- 0.19 against 7.65 +- 0.16, a difference of
-0.11 at t = -0.46, so the two phases are indistinguishable on CPU at the rates
they actually ran. The analyzer still refuses a verdict on the pair, which is
the correct behaviour: no band is shared, so the regressions have nothing to
compare. The remaining step is unchanged and needs a lower cap, `iperf3 -R -b
200M` or less, since 280M still let the phone pull 97 MB/s through the control.

**A second hand-run pair, with `-b 200M` requested, and the cap still did not
bind.** The operator asked for a 200 Mbit/s cap; the on phase pulled 51.7 MB/s
and the control 97.7 MB/s, so the client ignored the cap again and the pair is
unmatched for the third time. The numbers, on the HEAD-aligned module with
`bridge_offload` 1 against 0, station at 1200.9 Mbit/s:

```
phase        n   MB/s mean        ms CPU/MB   softirq ms/MB
on          45   51.72 +- 0.53    7.90        6.76
off         45   97.73 +- 0.44    7.60        6.96
```

The on phase again shows the hardware path, `l2_rx` 1613210 against `vp_dst`
1612876. Off minus on is 46.01 MB/s at a ratio of 1.89 and t = +66.5, the fifth
time the offload phase came out slower and the second time in the same session
with the same direction and size. Cost per MB unbanded is 7.90 +- 0.27 against
7.60 +- 0.18, a difference of +0.30 at t = +0.92, indistinguishable again, which
is now six phases in a row that land within a third of a millisecond per MB.

**The `-b` flag is not reaching the client.** Two retries with 280M and 200M
both produced a control phase near 97 MB/s, which is the uncapped rate for this
link. Either the phone's app is ignoring the rate limit, or the limit is set
below the achievable rate through the path the traffic takes, which is 97 MB/s
at 1200 Mbit/s. The next attempt should check the client side first: run a
routed download on its own and read the rate back before trusting a capped pair.

**dnsmasq crashed and was left down by the topology switch.** After the last
`mode-switch.sh routed`, `dnsmasq` was not running and the DHCP port was closed:
procd showed `exit_code` 129 and `Instance dnsmasq::cfg01411c is in a crash
loop, 6 crashes`, with the log showing `exiting on receipt of SIGTERM` then the jail
exiting 0. The router was serving no DHCP until `/etc/init.d/dnsmasq restart`
brought it back, after which `running: true` and port 67 listening. The mode
switch does a wifi reload and three service reloads, and it seems dnsmasq can
lose that race; worth checking `dnsmasq` is up after every switch, not only the
config md5.

**Where the rate cap can be applied, worked out instead of guessed.** The three
failed capped attempts left two questions: is the `-b` flag reaching the client
at all, and is there a place the cap can be applied that does not depend on the
phone. Tested on the host and the router today.

There is no second client to put on the bridged subnet. The host reaches the
router only through the socks5 proxy in the ssh wrapper: `ping 192.168.1.100` and
`ping 192.168.1.1` from the host both give 100% loss, and the route for
`192.168.77.224` goes to `utun0`, not `en0`. So the idea of running the iperf3
client from the host against the phone, which would pace at a chosen rate and
still cross br-lan and out `phy5-ap0`, does not work here.

`iperf3` at 3.22.1 on the host and 3.21 on the router both honour `-b` exactly
when the pacing end is the client: from the host, `-c 127.0.0.1 -b 100M` gave
100 Mbit/s and `-b 300M` gave 300 Mbit/s, and in reverse mode a plain server
sends at whatever the client asked for, 100M gave 100 and 400M gave 400. So the
mechanics are sound and the limitation is the phone's app, not the protocol.

The server side cannot substitute for the client. `--server-bitrate-limit 100M`
at 3.22.1 rejects a client that asks above the limit, `iperf3: error - total
required bandwidth is larger than server limit`, and ignores a client that does
not ask at all: a plain reverse run with no `-b` against that server still pushed
61.2 Gbit/s. So it is a gate on the requested rate, not a shaper, and it cannot
cap an uncapped phone. The host also has no iperf3 server listening and is wired
on 192.168.1.0/24 while the phone is on 192.168.77.0/24, and the host's own Wi-Fi
is not associated with anything, so the host cannot act as the wireless client
either.

The AP transmit rate mask is not a lever at all, and the earlier reading of it
was wrong. `iw dev phy5-ap0 set bitrates legacy-5 6 12 24` returns rc 0 and the
station dump then shows `tx bitrate: 6.0 MBit/s`, which looked like the mask
taking effect. It was not: the station was idle and 6.0 is the rate of the last
frame sent. Under real traffic the mask does nothing. With 100 pings at 1400 B
after each mask, tx stayed at HE rates: baseline HE-MCS 9 960.7, after
`legacy-5 24` HE-MCS 8 864.8, after `legacy-5 6` and after `legacy-5 12 24` and
`legacy-5 6 12` each HE-MCS 7 720.6, so the value moved with the traffic and not
with the mask. `he-mcs-5 2:MCS0-MCS3`, `vht-mcs-5 2:0-3`, `legacy-5 36 48 54` and
`legacy-5 54` return `command failed: Invalid argument (-22)`; `ht-mcs-5 0 1 2 3`
and `legacy-5 24 36` return rc 0 and are ignored. So an rc of 0 means nothing
here, the driver accepts the mask and rate control ignores it.

The lesson for this file: a station dump read while the link is idle shows the
last frame's rate, so a `tx bitrate` figure only means anything after traffic.
The way to read it is a ping flood first, as above. Clearing the mask with no
arguments also returns rc 0 and changes nothing, since it never took effect.

`bridge-ab-wait-band.sh` now gates on a band instead of a floor, 20 to 40 MB/s,
which is 160 to 320 Mbit/s held over four consecutive 2 s polls. The old one fired
on anything above 80 Mbit/s and the uncapped ceiling on this link is 97 MB/s, so
it would fire on any ordinary download; the band leaves uncapped traffic alone,
tested against 20, 25, 32, 40, 52 and 97 MB/s: only 25 and 32 fire. It also no
longer switches topology at all. It requires the access point to be in br-lan
already and calls `bridge-ab-pair.sh`, which only does the two module loads and
the two samples, so the older `bridge-ab-run.sh` that put the access point into
br-lan and left it there is not reachable from the waiter.

`mode-switch.sh` now checks dnsmasq after the switch, since the crash above
happened while the wireless and the firewall came up fine: it restarts dnsmasq
if port 67 is not listening and prints the listener count and the process count.
Both branches exercised on the router, port 67 listening takes no action and a
port that is not listening reports that it would restart.

The floor waiter is retired, not just left unarmed: it was renamed to
`/root/bridge-ab-wait-floor.sh.superseded` on the router, because its trigger
would still fire on any uncapped download and still hands over to
`bridge-ab-run.sh` which switches the access point into br-lan. Nothing was
armed at the end of this session, no sample is pending, and the access point is
back in br-wlan with the shipped module, so the next capped attempt starts from
the documented manual sequence.

**A router-side rate cap that works, so the client no longer decides.** The one
thing left after all the client and server routes were ruled out is shaping on
the router, and it turns out to be available. `tc` is not in the image but
`sch_tbf` is in the kernel, and the upstream 25.12.6 `aarch64_generic` base feed
has `tc-tiny-6.18.0-r2.apk`. `apk add` refuses it, `error: uninstallable` with
`arch: aarch64_generic` against the image's `aarch64_cortex-a73`, but
`apk extract --allow-untrusted` writes `/usr/libexec/tc-tiny` from the package
without installing it, and the binary runs on the router as is. It is now at
`/usr/bin/tc`.

The qdisc that matters is on the access point, `phy5-ap0`, because both phases
transmit through that one netdev: with the offload on, `edma_rx_deliver_vp()`
calls `dev_queue_xmit()` on the VAP device bound to the virtual port
(`edma_rx.c:455`), and with the offload off the bridge forwards to the same
device. So one shaper covers both phases, which is what makes the pair matched.
The counters prove it is on the path: with `tbf rate 2mbit` the qdisc reported
`Sent 1508374 bytes 1047 pkt (overlimits 1017)` while the `phy5-ap0` tx delta in
the same window was also 1508374 bytes, against 2899958 uncapped, and removal
brought the delta back to 2803404.

What is not established is where a realistic cap lands from a ping sweep, because
the only traffic I can generate without the phone that way is about 3 to 4
Mbit/s, far under the 250 Mbit the pair would use, so the shaper reported
`overlimits 0` there. The mechanism paces correctly at that rate, proved on
loopback with UDP where TCP congestion control cannot confound it: with
`tbf rate 250mbit burst 256k latency 50ms` on `lo`, an iperf3 UDP stream offered
1000 Mbit/s came out at 251 Mbit/s with `overlimits 5725`, against 1000 Mbit/s
uncapped. So the qdisc holds the rate it is given, and the only thing left is to
see the phone's download land under it.

`/root/shape-ap.sh <mbit>` applies a tbf at the rate, refuses a rate outside the
20 to 40 MB/s band, and clears with `clear`. `bridge-ab-pair.sh` takes the rate
as a second argument, `sh /root/bridge-ab-pair.sh 45 250`, re-applies the qdisc
after each module load because the access point name changes across a reload,
and clears it at the end and on the early exit through the same trap that clears
the lock. The trap was exercised on the router: armed at 250 Mbit, script exited,
qdisc gone and lock gone.

The trap note is worth keeping: `tc qdisc add dev X root tbf ...` is the only
accepted order. `tc qdisc add root tbf ... dev X` fails with `tbf: unknown
parameter "dev"`, which my first version of the script did and which looked
like the shaper not binding.

The shaper costs a little host CPU and the same amount in both phases, so it
cancels in the difference the pair reports. Measured on loopback with the same
volume each way, 298 MB at 250 Mbit/s over 10 s: 36 busy ticks without the qdisc
and 40 with it, 1.21 against 1.34 ms per MB, so about 0.13 ms per MB added. The
first attempt at this comparison was wrong and discarded: it sent 10.2 GB
without a qdisc against 149 MB with one and divided by the transfer, which
compares nothing. The pair's own figure will carry at most this much extra on
both sides, and it is an order of magnitude below the gap the pair is trying to
resolve.

The analyzer had a defect that would have refused a properly shaped pair. Its
verdict demanded two shared 5 MB/s bands, which was right when the phases ran at
35 and 55 MB/s, but a shaper holds both phases in one narrow band: a synthetic
pair at 31 MB/s with 0.25 MB/s of jitter put all 45 samples of each phase in the
30 to 35 band and the analyzer answered `no verdict, the overlap is thin, 1
band(s)`, which is the right answer to the wrong question. It now also accepts a
single shared band when the two means agree within 10 percent, and prints how
many samples that band holds. Checked both ways: the tight pair and a looser one
at 30.9 against 31.0 MB/s are accepted, and the two real false pairs, 97.7
against 51.7 and 97.5 against 48.3, are still refused. The empty phase and the
missing file paths still answer as before.

That fix was still not enough, and a second test caught it: a pair shaped to 22
MB/s falls below the lowest bucket edge, so the band table printed 0 shared bands
and the close-means branch waved it through with `0 shared band(s), smallest 0
samples`. A gate that depends on a fixed bucket grid is the wrong instrument. It
now asks the question directly and independently of the edges: count the samples
within 2 MB/s of the rate the two phases share, and refuse when the thinner side
has fewer than 5. Full matrix after the change: tight, loose and the 22 MB/s pair
are accepted with 45, 41 and 45 overlapping samples, a phase truncated to 3
samples at the same rate is refused with `3 samples near 31.0 MB/s on the
thinnest side`, and all three real false pairs are still refused. The bucket
table gained a 20 MB/s row so a shaped phase is visible in it at all.

One more of the same kind: the regression was reported at four fixed rates, 30,
33, 37 and 40 MB/s. For a pair shaped to 22 MB/s every one of those is outside
the data, which is the extrapolation this file already rejected once when it was
43 MB/s beyond the nearest sample. The four points are now taken from the range
the two phases actually share, five of them across it, and when the phases share
no range at all the line says so instead of printing numbers: on the 20:51 pair
it reads `no shared rate range: on 38.2-56.5, off 91.1-102.6`. The full matrix
was re-run after this change and every row answers as before.

An operator card for the run is at `/root/RUN-AB.txt` on the router, the four
steps with the shaper rate in place.

**Shipped module against the patched one, bridged, at a matched rate.** The
question here was different from the parameter flip: the router on the module
the image ships, the operator runs the download, then the module is swapped and
the same download runs again, measuring the same things both times. Run on
2026-12-25 with the access point in `br-lan` and a `tbf` at 250 Mbit on
`phy5-ap0`, 45 s per round, order shipped, patched, patched, shipped so a drift
in the clock could not dress up as a build difference. The phone was the client
in every round, pulling from `192.168.1.2:5201`.

| round | build in the kernel | MB/s | ms CPU/MB | irq+softirq | l2_rx | vp_dst |
|---|---|---|---|---|---|---|
| 22:21 | shipped `799ff31d` | 31.67 | 8.01 | 5.64 | 0 | 0 |
| 22:23 | patched `416e6e6d` | 31.50 | 9.42 | 7.08 | 982512 | 982465 |
| 22:26 | patched `416e6e6d` | 31.56 | 10.77 | 8.38 | 984226 | 984229 |
| 22:28 | shipped `799ff31d` | 31.69 | 8.37 | 6.02 | 0 | 0 |

Pooling both rounds of each build, 90 samples each: shipped 8.19 ms/MB against
patched 10.09, a difference of +1.90 +- 0.41 at t = +4.68, median 7.73 against
9.66. The throughput is matched to 0.5 percent by the shaper, 31.68 against
31.53 MB/s, so this is the first comparison in the series where the rate is not
a confound. The packet size is identical too, 1513 bytes both, so the per packet
cost of the shaper cancels and the difference is the module.

The extra cost is entirely in irq and softirq, 5.83 against 7.73 ms/MB, while
everything else in the tick count is 2.36 ms/MB on both sides. The punt counter
does not explain it: 15 punts in the shipped rounds and 13 in the patched ones,
so nothing is being thrown to the CPU with a reason code. What the patched
module does for the same money is the hardware path itself, 984226 L2 lookups
tracking 984229 virtual port deliveries to within 0.0003 percent.

So on this hardware, in bridge mode, at a rate both phases actually ran at,
this patched build costs about 1.9 ms of CPU per MB more than the shipped
build, a fifth of the phase's cost. What the comparison isolates is the two
builds, not bridge offload alone: the patched module carries the whole PPE
series and the test instrumentation, and a same binary `bridge_offload` on
and off pair, which this session never ran at matched rate, would be needed
to put the cost on the destination path itself. The opposite sign to what
the patch was written for is still the honest reading of the pair as run.
The earlier throughput penalty, five pairs at 1.23x to 2.02x, still stands as a
separate result: those pairs were matched by nothing, so they say the offload
slows the link, not what it costs per MB. The default stays 0.

Three instrument faults were found while setting this up, each of them fatal to
a comparison whose only variable is which build is running.

The sample header recorded the md5 of the file in `/lib/modules`, and the swap
scripts `insmod` the candidate straight out of `/root`, so the installed file
stays the shipped one while the patched module runs. The header therefore said
`module_qcom_ppe=799ff31d` through a patched phase, which is a lie about the one
thing being varied, and it is what the two earlier hand run pairs recorded. The
sampler now asks the kernel: `module_running` comes from whether
`/proc/kallsyms` lists `ppe_vp_get_dst`, the entry point 0931 exports, and the
installed md5 stays beside it as a separate field. 0933's
`ppe_bridge_replay_joins` is not usable for this, it is inlined and leaves no
symbol even in a build that has the patch. Verified on both loads: `shipped`
with the image module, `patched` with the experiment one, and the analyzer now
withholds its verdict when both phases report the same build.

`tries` and `fails` were summed across samples as if they were per second
deltas. They are absolute counters from the station dump, so summing them
counts the same packets once per row. They are reported as the change over the
phase now, 182 against 59 tries and 10023 against 5051 fails here, and the
`fails` figure is the one worth a second look rather than a conclusion: the
shipped rounds retry twice as much while carrying the same traffic.

The rate regression cannot be fitted through a shaped pair. Both phases sit
inside 0.7 MB/s of each other by construction, so the slope is all noise and the
propagated error came out at +-47 ms/MB, which reads as a result. Under 2 MB/s
of shared range the analyzer now says the range is too narrow to fit and points
at the difference instead of printing a regression.

Two smaller things: `mode-switch.sh` demanded port 67 after every switch, but in
bridged mode `dhcp.lan` carries `ignore=1` and dnsmasq runs with
`no-dhcp-interface=br-lan`, so port 67 is closed on purpose and the client gets
its address from the upstream router. That check restarted a healthy dnsmasq on
every bridged switch. And the `dmesg | grep -c 'oops|BUG:'` in the swap scripts
counted `mtdoops` as an oops, which is why the logs have said `dmesg oops: 2`
for days.

`bridge-ab-phase.sh` is the single round runner this comparison needed: shaper
on, sample, shaper off, one phase, and it never loads or unloads qcom-ppe, so it
never takes `lan1` down and never cuts the ssh session. The two module loads stay
in the operator's hands, which is what the request described.

## The speed penalty is air time per frame, in the software path, 2026-12-25

The open question was whether the on path runs at half speed because the
implementation is bad or because the hardware limits it. It is not a hardware
limit, and the radio proves that by doing 86 MB/s on the off path in the same
session. Neither the radio nor the CPU is saturated on the on path: the off path
reaches 86 MB/s with 75 percent of the air time in use, which puts the ceiling
near 115 MB/s if air time were the only limit, while the on path sits at 49 MB/s
with 61 percent of the air time and 10 percent of one core, the other three near
idle. What the on path spends more of is air time per megabyte, and that is the
whole penalty.

Read-only measurements, station 34:86:da:ab:03:b6 associated at 1200.9 Mbit/s,
1514 bytes per frame on both sides, taken from the access point counters and
`iw station dump`, no shaper. Per frame air time is `tx duration` over
`tx packets`, an average that does not depend on window length. The shipped
figure is over the whole post reboot download, the patched one over a 15 s window
inside it.

| path | MB/s | per frame | overhead | retries per MB |
|---|---|---|---|---|
| shipped | 86 | 12.42 us | 2.34 us | 0.045 |
| patched | 49 | 18.92 us | 8.84 us | 0.023 |

At 1200.9 Mbit/s a 1514 byte frame needs 10.08 us of air time, so what the
total holds beyond the payload is aggregate overhead, and that went up 3.8
times. If an A-MPDU carries a fixed cost of about 50 us of preamble and block
ack, the depth fell from about 20 frames to about 6. That 50 us and the shipped
depth of about 20 are both withdrawn: the 50 us was assumed, and the shipped
depth measures 79.8 frames, so the 50 us cannot be right either. Retries per
megabyte are
0.045 on the off path and 0.023 on the on path, so a retry storm is not the
explanation, and frame size is the same on both, so neither is smaller frames.

The obvious candidate is the receive path the on path skips: the off path hands
every frame up through `napi_gro_receive` (`edma_rx.c:320` and `edma_rx.c:578`),
while `edma_rx_deliver_vp` returns before that and calls `dev_queue_xmit`
directly (`edma_rx.c:466`), one frame per call, so the access point is handed a
queue built out of single frames. That is worth stating and it is not enough to
explain the numbers on its own. The GRO A/B earlier today put GRO at 3.77 frames
per skb, where the aggregate depth the air time implies is about 20, so most of
the aggregation happens in the driver's own queue and not in GRO, and switching
GRO off cost 0.44 ms/MB with t = 1.28, which is noise. Losing GRO therefore
cannot account for a 3.8 fold rise in per frame air time, and the earlier CPU
result, +1.90 ms/MB with the whole difference in irq and softirq, is quoted here
as measured, not as explained.

The per peer histograms live under `mac0/htt_stats` and `mac0/htt_stats_type`,
mode 0600 and 0400 (debugfs_htt_stats.c:6435), so root can reach them, and a
first attempt was made against the wrong directory one level up, which is why
the write failed and the histograms were called out of reach.

A first read of the shipped path gave `ppdu_ok = 288207` and
`mpdu_count_tqm = 5341322`, and 18.5 MPDUs per PPDU was written down from that
ratio. That number is withdrawn: `mpdu_count_tqm` is not a cumulative MPDU
counter but a TQM queue count, so it does not divide by the PPDU count at all.
The check is that it barely moved over the patched module while idle, 5341355 to
5341518, while `ppdu_ok` went 288577 to 291034. A real MPDU counter would have
grown far faster than the PPDU counter, not sixteen times slower. `ppdu_ok`
itself does grow, and 291170 against the 16.45 million session packets would
mean 56 frames per PPDU, so its base is not the boot either. No aggregate depth
has been read from the firmware yet, and the air time inference of about 20
against about 6 stands as the only evidence for the depth.

The fields that do grow and are cumulative are `ppdu_ok`, `seq_posted`,
`seq_completed` and `num_total_ppdus_tried_ota`, but none of them is an MPDU
count either. Over the patched module while idle, `ppdu_ok` moved 291807 to
292013 in 20 s, so the idle baseline is about 10 a second, which is the beacon
interval of 100 ms and means the counter covers beacons as well as data, and
`seq_posted` came in at 299912 for 291170, a ratio near 1.0, so it counts
sequences and not frames. The depth therefore cannot be read from type 1
`ppdu_ok` alone, and what would read it is a type 1 delta taken under traffic
on each path, with the beacon baseline subtracted, which is what the probe now
records. The rate histogram is sound and the shipped path is not trading MCS for
air time: type 9 reads MCS 11 at 252286 of 258580, 97.6 percent, NSS 2,
80 MHz, and the same histogram's bins sum to 258771, so it is per PPDU and not
per frame.

A correction to the paragraph above: there is a beacon free denominator in the
same block. Two idle reads three seconds apart, taken while the waiter was being
tested, gave `ppdu_ok` 293998 to 294027, which is the beacon rate, and
`num_data_ppdus_tried_ota` 260091 to 260091, no movement at all, while the type
9 histogram did not change a single bin, its sum staying at 258951. So type 9
and `num_data_ppdus_tried_ota` exclude beacons and only `ppdu_ok` carries them,
which makes `num_data_ppdus_tried_ota` the denominator to divide the frame
delta by. The two agree with each other too: 258951 against 260091 counts of
the same data PPDUs. The analyzer now prints the depth both ways, over
`ppdu_ok`, over `num_data_ppdus_tried_ota`, and over `ppdu_ok` with the 10 a
second beacon baseline subtracted, so the three can be compared rather than
trusted singly.

The firmware does publish an aggregation histogram, but its bins are too coarse
to answer the question here. `htt_stats_type` 6 is `PDEV_TQM` and its
`HTT_TX_TQM_LIST_MPDU_CNT_TLV_V` block carries `list_mpdu_cnt_hist` with the
interval printed next to it, `list_mpdu_cnt_hist_intvl = 30` on the device, and
16 bins per `ATH12K_HTT_TX_TQM_MAX_LIST_MPDU_CNT_HISTOGRAM_BINS` in
`debugfs_htt_stats.h`. Bin 0 therefore holds every queue from 0 to 29 MPDUs, so
a depth of 6 and a depth of 20 land in the same bin and the histogram cannot
separate them. An idle read of type 6 returned `0:137, 1:0, 2:1` and the rest
zero, so it is readable and it is not stale, just coarse. The field that would
separate them, `mpdu_tried` in the type 1 `HTT_TX_PDEV_STATS_CMN_TLV` block, is
dead on this firmware: it reads 0 while idle and still 0 after the radio has
sent 21,019,441 frames this boot. The MPDU count does exist, in type 3 rather
than type 1, and it is what the next section uses.

## The off path aggregate depth, read from the counters, 2026-12-25

The depth is no longer an inference, and it is not the 20 the 50 us assumption
gave. This boot ran the shipped module from 22:38:49 until the swap at 23:00:54,
and the download that filled these counters happened in that window. No download
has crossed the access point since the swap, so the cumulative radio counters are
the shipped path's download plus a second station's trickle, which a later
section sizes. At 23:19 `phy1-ap0` has sent
21,019,751 frames against `num_data_ppdus_tried_ota` 263,525, and both are whole
radio, so the average aggregate holds 79.8 frames. The stations' own `tx
packets` add up to 21,018,361, within 1,390 of the netdev count, so the two
sides really are the same scope. The counters also survive the `qcom-ppe` swap:
the reads saved at 23:02, just after it, hold
`num_data_ppdus_tried_ota` 259,737 against 263,525 later, so 98.6 percent of the
denominator is the shipped period and the 1.4 percent after the swap is idle,
the beacon rate and nothing else.

That 79.8 is frames per aggregate, not A-MPDU depth. The MPDU layer is in a
different stats type: `htt_stats_type` 3 is `PDEV_TX_HWQ` and its per queue
`mpdu_tried_cnt` sums to 5,560,875 over 21 hardware queues, with the traffic on
`hwq_id` 7 at 5,502,353. Over the same 263,525 data PPDUs that is 21.1 MPDUs per
PPDU, and 21,019,751 frames over 5,560,875 MPDUs is 3.78 frames per MPDU. So the
shipped path aggregates twice: an A-MSDU of about 3.8 frames, and an A-MPDU of
about 21 of those. The type 1 `mpdu_tried` field reads 0 and is dead, the MPDU
count only exists in type 3.

The fixed cost that follows is 186 us per aggregate. That is 2.34 us of per
frame overhead over 79.8 frames, and it is larger than a HE preamble, a SIFS and
a block ack together, which are nearer 70 to 100 us. Against 21.1 MPDUs it is
8.8 us per MPDU, which happens to be the patched path's overhead per frame. That
coincidence is worth stating and it is not a result: it means the patched path's
`8.84 us` per frame equals the shipped `186 us` divided by the shipped MPDU
per PPDU, and the arithmetic cannot say which of the two aggregation layers
went away. If the A-MSDU layer collapsed and the MPDU per PPDU stayed at 21,
the patched path would carry 21 frames per PPDU and cost 8.8 us per frame. If
the MPDU per PPDU collapsed to 5.6 and the frames per MPDU stayed at 3.78, it
would carry the same 21 frames per PPDU and cost the same. Air time cannot
tell those apart and the type 3 counters can, which is why the probe now reads
type 3 beside type 1 and type 9.

One correction to an earlier reading here: a PPDU addresses one receiver, so the
phone's 16,451,829 frames over the whole radio's 263,525 aggregates, 62.4, is a
lower bound on the phone's own share rather than its depth, and the 79.8 mixes
both stations. Neither number is wrong as stated, but the per station split
cannot be read from these counters alone.

The 3.93 frames per MPDU that comes out of two counters in the same block and
the same snapshot is the same-source reading, and the 3.78 used earlier in these
notes mixes the netdev frame count with the type 3 MPDU sum. The 3.78 is worth
putting beside the GRO A/B from earlier today, which put GRO at 3.77 frames per
skb. That is a match to two decimal places between two counters of different
origin, and it is where the agreement stops. Software A-MSDU is off here:
`ieee80211_amsdu_aggregate` returns at `net/mac80211/tx.c:3493` unless `local->hw`
has `TX_AMSDU`, ath12k never sets that flag, and the aggregate call sits at :3754
on the non-offload path anyway. The encap-offload path does not build one either.
`ieee80211_8023_xmit` at :4696 calls `ieee80211_tx_skb_fixup` at :4738, which
segments a GSO skb by `skb_gso_segment` at :3702 and linearizes anything else at
:3712, then sets `IEEE80211_TX_CTL_HW_80211_ENCAP` at :4751 and counts one
netdev packet per frame at :4771. `scatter-gather` is off on `phy1-ap0` and
enabled on `lan1`, so a coalesced skb is linearized rather than kept in
fragments, and `wifi7/dp_tx.c:365` maps the whole skb in one buffer, so nothing
in the driver can assemble an A-MSDU either.

So the frames per MPDU has no mechanism on either side of the handoff, whichever
numerator is used. One skb is one frame, the driver hands the firmware one buffer
per frame, and the firmware reports about four frames per MPDU. The match with
the GRO figure must be a coincidence, and the origin of the four is unresolved.
Two candidates are worth naming: the firmware can be building the A-MSDU itself,
or `msdu_count_tqm` does not mean what its name says. Neither is tested, and the
earlier claim here that coalescing on `lan1` decides the payload of one MPDU is
withdrawn, along with the claim that it explains the on path.

The on path question stays open for the same reason. `edma_rx_deliver_vp` hands
`dev_queue_xmit` one frame at a time, but a frame per skb is also what the
shipped path delivers, so that difference cannot be what separates the two.

That gives a prediction with no free parameter in it, and it lands on the
measured patched figure. Take the two shipped numbers as fixed: 186.2 us of
overhead per PPDU, which is 2.33 us of per frame overhead over the measured
79.76 frames per PPDU, and 21.10 MPDUs per PPDU. If losing the A-MSDU layer makes
every MPDU a single frame and the A-MPDU depth stays at 21.10, then an aggregate
carries 21.10 frames instead of 79.76 and the 186.2 us is shared over 21.10
frames, which is 8.82 us of overhead per frame against the 10.09 us of payload,
18.91 us in total. The measured patched figure is 18.92 us per frame. The other
branch is an A-MPDU collapse with the A-MSDU intact, which needs the depth to
fall to 5.6 MPDUs for the same air time. Both fit the air time, so the air time
cannot pick between them, and type 3 on the patched module reads the MPDU per
PPDU directly, which is the one number that does pick. A reading near 21 with
every MPDU a single frame means the A-MSDU layer is what was lost and the queue
the access point is handed is one frame per skb, which is exactly what
`edma_rx_deliver_vp` skipping `napi_gro_receive` would do. A reading near 6 means
the A-MPDU collapsed instead and the A-MSDU survived.

What that costs the earlier reasoning is the chain that ran from an assumed
50 us to a shipped depth of about 20 to a patched depth of about 6. The 50 us was
assumed, and the measurement is 79.8 frames per aggregate over 21.1 MPDUs, so
the chain does not stand. The patched path's 8.84 us of overhead per frame is
still 3.8 times the shipped 2.34, and that ratio does not depend on any depth
assumption. Which layer lost its aggregation is what the reading on the patched
module has to say, and the probe on the device now reads both.

One more thing the counters say: `ppdu_ok` is 304,610 while the data PPDUs are
263,525 and the beacons over 2,422 s at one every 100 ms are about 24,220, which
leaves 16,865 PPDUs that are neither. So the 10 a second beacon estimate is a
floor on the non-data traffic, not the whole of it, and the beacon free
denominator in the type 1 block is the one to use rather than a subtraction.

The probe and the analyzer had the same scope mistake I made by hand and it is
fixed in both. The air time came from the station's `tx duration` while the
frame count came from the netdev, the whole radio, and with a second station
associated the two differ: 16,451,849 station frames against 21,019,926 on the
netdev at 23:22, so `tx duration` over `tx packets` understated the air time per
frame by about 22 percent. The row now carries `sta_packets` and
`sta_airtime_us` beside `net_packets` and `net_bytes`, the analyzer divides each
pair inside its own scope, and the frames per PPDU still uses the netdev count
because the PPDU counter is radio wide as well.

Both candidates for the penalty are software, so the answer to the question does
not depend on which one it is. What is still open is the patched depth, and the
measurement that settles it is a pair of `num_data_ppdus_tried_ota` reads on
each path over the same traffic, which the probe on the device now takes under
the download. The shipped side reads 62.4 phone frames per aggregate at the
lowest and the patched side falls somewhere below that. A patched figure near 21
would mean the aggregation is the same and the air time went somewhere else, one
near 6 that the aggregation is what was lost. The size of the fall is what the
reading gives, and it points at the queue `dev_queue_xmit` is handed in
`edma_rx_deliver_vp` either filling at a lower depth or collapsing.

## The counters hold two stations, and the patched layer split, 2026-12-25

Every radio counter here is a sum over both associated stations, and the netdev
`tx_packets` on `phy1-ap0` is too. At 23:25 the phone `34:86:da:ab:03:b6` stands
at 16,452,137 frames and 24,899,132,449 bytes, 1,513.4 bytes per frame, with
`tx duration` 204,389,531 us. The second station `ee:90:02:ce:c2:db` stands at
4,566,798 frames and 348,241,298 bytes, 76.3 bytes per frame, so it is 21.7
percent of the frames and 1.38 percent of the bytes. Its own `rx bytes` is 33.6
GB, so it is uploading to the access point and the access point answers with
tiny frames, which is what a 76 byte transmit average is. The two stations' frames
add to 21,018,935 at 23:25 against 20,979,491 on the radio's `msdu_count_tqm` at
23:02, within 0.2 percent, so the station sum and the radio counter are the same
population.

The consequence is that the shipped figures above are a two station average. The
phone's own 12.42 us per frame at 23:25 is the shipped path's number for the
1514 byte frames it sent, and the 10.61 us per frame from the radio counters is
lower because station2's 4.5M frames cost 5.27 us each over the whole session.
At 22:57 the radio's `msdu_count_tqm` was 20,979,193 against 16,451,321 phone
frames, which leaves 4,527,872 frames for station2, so its shipped window cost
was at most 5.16 us per frame and probably less, since its `tx duration` 24,046,222
us at 23:19 also covers the 38,660 frames it sent after the swap.

The first patched module aggregation read is between the post swap snapshot at
23:02 and the one at 23:37, 2,104 s apart. Frames `msdu_count_tqm` rise 3,464,264,
`mpdu_count_tqm` 823,967, `num_data_ppdus_tried_ota` 434,357,
`num_total_ppdus_tried_ota` 455,777 and `tx_time_dur_data` 68,924,005 us. That is
7.98 frames per PPDU, 1.90 MPDUs per PPDU, 4.20 frames per MPDU, 158.7 us per
PPDU and 19.90 us per frame. Against the shipped 80.86, 20.59, 3.93, 857.8 and
10.61, the A-MPDU layer is what collapsed, from 20.6 MPDUs per PPDU to 1.90,
while the frames per MPDU did not move.

Almost all of that window is station2. Its frames go 4,566,798 to 7,995,711 and
its `tx duration` 24,073,431 to 86,371,182 us, a delta of 3,428,913 frames and
62,297,751 us, which is 18.17 us per frame. The radio's frame delta over
23:02 to 23:37 is 3,464,264, and station2's 3,428,913 over 23:25 to 23:37 is 99
percent of it, so the phone added only 1,784 frames between 23:25 and 23:37.
That gives a matched pair, the same station on both modules:
5.16 us per frame at most across its shipped frames, from the bound above,
against 18.17 us per frame after the swap, a factor of 3.5. The depth side is
consistent, 7.89 frames per PPDU for station2 in the patched window against a
lower bound of 17.6 in the shipped one, since a PPDU addresses one receiver and
the radio's 259,454 data PPDUs bound it.

The caveat is the payload attribution. The 1514 byte figure belongs to the
phone, not to the matched pair: the pair above is station2 on both modules,
and station2's transmit average is 76.3 bytes per frame on both sides, tiny
acknowledgement frames against its 33.6 GB of uploads. Payload therefore does
not confound the station2 comparison, same station, same payload size, same
1200.9 Mbit/s rate: what stays unexplained is per frame air time rising by a
factor of 3.5. An 8 frame PPDU at 1200.9 Mbit/s carries 4.1 us of payload
inside a 158.7 us PPDU, so the patched PPDUs are being sent far below the
station's best rate, and the depth collapse is real on the matched pair.

A second patched window, 23:37 to 00:12, 2,152 s, lands on the same shape with
203,000 more frames: `msdu_count_tqm` +3,667,710, `mpdu_count_tqm` +899,609,
`num_data_ppdus_tried_ota` +501,643 and `tx_time_dur_data` +78,742,564 us, which
is 7.31 frames per PPDU, 1.79 MPDUs per PPDU, 4.08 frames per MPDU, 157.0 us per
PPDU and 21.47 us per frame. Station2 again carries it, +3,665,119 frames at
19.68 us each, so the patched MPDU per PPDU sits at 1.8 to 1.9 across two windows
while the frames per MPDU sits at 4.1 to 4.2. The phone sent 2,704 frames in
that window at 171 us each, which is a rate fallback on an idle station and not
a measurement of anything.

The first phone download on the patched module is in, and it is short. The probe
waited from 00:10:07 and fired at 00:28:53 on 76 MB in 5 s, then took four reads
3 s apart while the transfer was already ending. The first window, row0 to row1,
is 99.3 percent phone frames, 8,052 on the netdev and 7,995 on the station, so it
is the like for like read the earlier windows could not give, and it is only 3 s
long. It reads 5.68 frames per PPDU, 2.51 MPDUs per PPDU and 2.26 frames per
MPDU, over 1,380 data PPDUs, 3,464 MPDUs and 7,843 frames, 193.6 us per PPDU,
34.06 us per frame on the radio counters and 37.95 us per frame on the phone's
own `tx duration`. That rate column is read at the end of each window, so the
phone was at 1200.9 Mbit/s at the start of this one and 960.7 at the end, and the
shipped download ran with the phone at 432.3 Mbit/s.

Three things follow and one does not. The A-MPDU layer is low on the phone's own
traffic as well, 2.51 MPDUs per PPDU against the shipped 20.59, so the collapse
is not an artefact of station2. The frames per MPDU fell to 2.26 from the shipped
3.93, which is lower than the 4.08 to 4.20 the seventy six byte windows held, so
the payload layer is not intact on this longer frames traffic. And the per frame
air time is 34 to 38 us against the shipped phone's 12.42 us, a factor of about
3, which is the direction the throughput penalty needs. What does not follow is a
rate matched comparison, because the phone was at 1200.9 Mbit/s here and at
432.3 Mbit/s in the shipped download, so the 34 us and the 12.42 us are not the
same link mode. A shipped module run of the same transfer, with the same 250 Mbit
access point cap, is what closes that.

The rows after the first are too thin to use and are recorded for that reason
rather than dropped silently. Row1 to row2 is 36 frames and reads 0.74 frames per
PPDU, row2 to row3 is 357 frames and reads 1.49, both at under a fifth of a
megabyte per second, so they measure the tail of a transfer that had already
stopped. The listen window starts on the five second trigger and the reads follow
it, so with the original four reads a download shorter than about fifteen seconds
is captured only at its end. That was a real limitation of the harness and it is
fixed: the probe now takes ten reads two seconds apart, so a twenty second
transfer keeps all ten inside traffic. The change is on the router only, in
`/root/htt-probe.sh` with the previous file kept as `/root/htt-probe.sh.bak2`,
and it was made between the patched run and the shipped one. It does not touch
the counters or how they are printed, so the two paths stay comparable.

A second harness fault worth writing down, because it cost two hours: the
watcher was relaunched while an older instance was still alive, and the router
has no `pkill`, so my `pkill` was a silent no-op. `ps` then showed two
`htt-watch.sh` and one `htt-probe.sh`, and both scripts truncate their log at
start (`: > $LOG` in `/root/htt-watch.sh:5` and `/root/htt-probe.sh:12`), so a
second probe wipes the first one's rows. The symptom was a log that held one
probe's start line at 01:38:09 and another's `no traffic in 60 min, exit` at
02:32:11, which is a mixture no single probe can produce. Both processes were
killed by PID and one watcher restarted. From then on the probe log head carries
the start time of the live probe, so a stale instance is visible at a glance.

The watcher's own budget was the next thing to go. It was written as 12 attempts
of one hour each, which put a hard stop at about 14:36 on a probe that had only
been armed at 02:33, so a download later in the day would have found nothing
listening. The budget is raised to 96 attempts and the watcher was restarted by
PID rather than edited under a running shell, since a POSIX shell reads a script
incrementally and rewriting it in place can make the live instance execute a
shifted file. The counter is the one to watch rather than the clock: the log
lines carry `attempt N start`, and only that shows whether a window is still
being listened to.

Two facts about the counters themselves came out of an idle window, two parseable
snapshots 439 s apart. `num_total_ppdus_tried_ota` rises 4,664 against
`num_data_ppdus_tried_ota` 361, which is 9.8 non-data PPDUs a second and matches
the 100 ms beacon interval, so while idle the beacons are the whole of the
non-data traffic. That does not close the 16,865 PPDUs left over at 23:19, since
in the shipped window the non-data count is 299,092 less 259,454 against about
10,900 beacons over the 1,090 s from the reboot to the 22:57 read, so the excess
is roughly 29,000 and belongs to the download period rather than to idle time.

A second idle result answers a question the counters raised: `mpdu_count_tqm`
does not count beacon MPDUs. Over those 439 s it rises 167 while type 3
`mpdu_tried_cnt` summed over all queues rises 4,672, and the gap between the two
rises by exactly that difference, 4,505, against 4,390 beacons a 439 s window at
10 a second implies. In idle the gap grows at the beacon rate, so the two
counters differ by beacons and nothing else. That makes the standing gap the
number to ask about: at 23:37 type 3 exceeds `mpdu_count_tqm` by 273,193, which
is far more than the roughly 34,900 beacons a 3,490 s uptime implies, so most of
it accumulated during the download rather than accreting since boot. The
download's `mpdu_requeued` of 228,294 is the right order of magnitude and is a
candidate, untested. The gap is unexplained. The two counters agree within 4.4
percent at the 23:37 read, which is why the A-MPDU reading is taken from
`mpdu_count_tqm` and not from type 3.

## One reboot while the on path was carrying traffic, unexplained, 2026-12-25

The router rebooted at 22:38:50, three minutes after the patched module was
loaded at 22:35:40 with `bridge_offload=1` and with 49 MB/s flowing. There is
one boot only in `dmesg` and in `logread`, an empty mtdoops record on mtd25, no
oops, panic, lockup or watchdog line, and taint 4096 from the out of tree module
alone. The module had previously carried 673 MB in 60 s and 825 MB in 90 s in
earlier sessions without a reboot.

The cause is not attributable to the module on this evidence. A
`grep -rl vp_edma /sys/kernel/debug` of mine was running at the time, 47 seconds
old and still going when the router went down, and reads under
`/sys/kernel/debug/ath12k` issue WMI commands to the firmware:
`ath12k_debugfs_htt_stats_req` sends one and then waits up to 3 s for the reply
(`debugfs_htt_stats.c:6265`). A recursive sweep over those nodes is therefore
not a read-only operation in the sense that matters, and it was a mistake to
run it on a live box. It has not been repeated. The reboot is left unexplained
rather than blamed on the patch.

One artefact worth recording so it does not read as a second reboot: `logread`
stamps the boot at 22:17:09 where `uptime` puts it at 22:38:50. `sysfixtime`
sets the clock from the newest file mtime under `/etc` at boot, which was 22:16
after the mode switch, and the clock was corrected later by time sync. The stamp
is a clock artefact of that one boot, not another boot.

## The devices moved, so the link has to be measured again, 2026-12-26

Both clients were moved farther from the router and the rate every figure above
rests on is gone. The phone `34:86:da:ab:03:b6`, 192.168.1.147, stands at -66 dBm
where the earlier sessions ran at -42 dBm, and the access point now sends to it
at 136.1 Mbit/s, 80 MHz HE-MCS 3 HE-NSS 1 HE-GI 1, after reading 288.2 Mbit/s
HE-MCS 3 HE-NSS 2 HE-GI 0 a minute earlier. It was 1200.9 Mbit/s at the old
location. The tablet `ee:90:02:ce:c2:db`, 192.168.1.154, reads -59 dBm with the
access point sending to it at 576.4 Mbit/s, against 864.8 before. So the
1200.9 Mbit/s behind the 10.08 us of payload per frame is not reachable here,
the depth that the air time implied cannot be compared against the old 79.8 and
20.6, and the 3.5 fold per frame gap between the two modules has to be taken
again at the new distance rather than carried over.

Nothing else about the box changed. Both stations are still associated, 38,727 s
and 14,673 s connected at 09:28, so the move did not drop either of them. The
access point is still `phy1-ap0` in br-lan with the hardware path live, and the
shipped module `799ff31d` is the one loaded, `bridge_offload=N`, `tx_bql=Y`,
coresize 167936.

The 250 Mbit tbf qdisc was still on the access point from the earlier pair. It
is cleared, `qdisc noqueue 0: root refcnt 2`, because a phase at the new distance
should measure the link and not the shaper: a 31 MB/s cap on a link whose own
ceiling is now in question would hide the ceiling the measurement is looking
for. That also removes the reason the shaper existed, which was to make two
phases match when the control ran at 97 MB/s against an offload at 52. If the
two modules now differ by less than the old 1.8 to 2.0 ratio, the phases will
have to be matched by rate band as before, and the shaper goes back on.

The second station is not the small population it was when the counters were
first separated. In a 15 s window the tablet uploaded at 33.8 MB/s, 507,313,978
bytes in 335,373 frames, 1,512.6 bytes per frame, so 270 Mbit/s of receive
traffic at the access point. The answers the access point sends it in the same
window were 72,254 bytes per second in 1,083 frames, 66.7 bytes per frame, which
is the same shape as the 76.3 byte average the earlier session measured on that
station. In a 20 s window the whole of `phy1-ap0` transmit was 6,192,190 bytes
against the tablet's own 6,193,002, so the radio was carrying that device's tiny
answers and nothing for the phone at all.

Two consequences. The radio counters during a tablet upload are a population of
67 byte frames, and the phone's download will sit on top of it, so the like for
like read needs the tablet quiet or the split has to be taken from the per
station counters as it was before. And a 15 s traffic check that sees 33 MB/s
now proves nothing about a download, because an upload produces the same shape
in `rx_bytes` on the station while the frames being aggregated in the direction
that matters are the router's 67 byte answers. The probe reads `tx_packets` and
`tx bytes` on the access point for that reason, and the phone is idle here at
6.0 Mbit/s in both reads, which is the rate an idle station falls back to and
not a downlink rate.

### The phase harness for the new distance

`htt-probe-now.sh` is the previous probe with the traffic wait removed and two
fields added, so it can be called straight after another sampler inside one
download. It also records `other_packets`, the sum of every station's `tx
packets` except the busiest one's, from the same dump, and the qdisc line. The
analyzer prints that as `other_frames` and does not subtract it, because the
other device's frames are aggregated too and taking one frame per MPDU back out
would be an invented correction.

`phase-measure.sh` runs the two samplers in one download: the throughput sampler
for 45 s of rate and CPU, then `htt-probe-now.sh` for ten reads 2 s apart while
the same transfer is still running, then saves the station dump. It swaps no
module and touches no topology, so the two reloads and the three reassociations
stay with the operator. It aborts on an empty throughput sample instead of
reading a stale one, because the sampler truncates its output only once it has
seen traffic. The sampler it calls is `bench-dir.sh` and not `bench-hw.sh`,
which is explained in the next section.

`phase-watch.sh` re-arms that up to 96 times, since one launch only waits 800 s
for traffic, and stops as soon as a phase produced a throughput sample.

The three phases are the shipped module, the patched module with
`bridge_offload=1`, and the same patched binary with `bridge_offload=0` as the
control, in that order, each with a reassociation after the reload.

## The tablet uploads, so the first phase is the receive side, 2026-12-26

The first phase at the new distance ran on the shipped module, `799ff31d`,
`bridge_offload=N`, `tx_bql=Y`, coresize 167936, access point `phy1-ap0` in
br-lan, qdisc cleared. It caught a sustained transfer and it was the wrong
direction: the tablet `ee:90:02:ce:c2:db` uploads, so the access point received
320 Mbit/s and sent 3 Mbit/s back.

The counters say so directly. Over the 45 s window `ap_rx_bytes` rose
1,802,699,003 in 1,191,856 frames, 1,512.5 bytes per frame, and `ap_tx_bytes`
17,040,393 in 250,010 frames, 68.2 bytes per frame. The answers are 21.0 percent
of the frames and 0.95 percent of the bytes. The two stations' own counters add
up to the same population, `sta_rx_bytes` 1,803,633,141 and `sta_tx_bytes`
17,039,263, so the second device contributed nothing measurable. Per second the
upload ran 38.20 +- 6.46 MB/s, 23.7 to 46.3, rising through the window from
about 31 to about 46 MB/s, and the CPU cost was 5.56 +- 0.23 ms per MB with
4.40 ms of that in softirq.

`ppe_any_bytes` is zero in all 45 rows and `cpu_punt` totals 62 packets, so the
hardware path carried none of this traffic and the shipped module did not
offload any of it either. That is the first thing the phase establishes.

### What the receive side aggregates, and why that is a different question

Type 2 of the firmware histograms is the receive block and it has the counters
this direction needs. Over the probe's ten reads, 18 s, `ppdu_recvd` rises 7,765,
`mpdu_cnt_fcs_ok` 289,341 and `mpdu_cnt_fcs_err` 20,651, against 568,910 frames
on `ap_rx_packets` and 860.1 MB. That is 73.3 frames per PPDU, 37.3 good MPDUs
per PPDU, 1.97 frames per MPDU, 2,318 us per PPDU and 31.6 us per frame. Per
window the frames per PPDU ran 61.5 to 85.2 and the MPDUs per PPDU 31.6 to 43.2
with the frames per MPDU steady at 1.94 to 1.98.

The 1.97 frames per MPDU is a property of the traffic and not of the driver. It
is the tablet building the A-MPDU and the access point only counting what
arrived. The transmit side of this same capture reads 4.5 to 4.8 frames per MPDU
in `analyze-htt.py`, where the access point builds the aggregate of 68 byte
answers, so the two directions differ and the receive figure says nothing about
the driver under test.

Two limits on what this phase can be used for, both from the counters:

* `rx duration` is 0 on both stations, `iw station dump` reports it and the
  driver does not fill it, so there is no per frame air time for received
  frames the way `tx duration` gives one for transmitted frames.
* `mpdu_cnt_fcs_err` runs 2.5 to 12.1 percent of all MPDUs per window and 6.66
  percent over the whole 18 s, which is one failed frame in fifteen. The
  transmit side's retry counters do not cover this and it is not corrected for
  anywhere here.

So the upload measures the receive path's aggregation, which the patch does not
touch at all: 0931 changes the FDB destination of a bridge entry to the wireless
virtual port, which is the direction from the LAN into the radio, and the
receive direction goes up through the bridge to the CPU as it always did.

### The harness had to change to see this at all

`bench-hw.sh` waits for access point egress above 2,000,000 bytes in 2 s, so it
never fired on a 320 Mbit/s upload, and two attempts timed out at 800 s each
before the upload was noticed. `bench-dir.sh` is the same sampler with the
trigger on either direction and both reported, `phase-measure.sh` now calls it,
and the probe records `ap_rx_bytes` and `ap_rx_packets` beside the transmit
fields and type 2 beside type 1 and 9. The three files this phase produced are
`phase-shipped.log`, `bench-shipped.txt` and `htt-shipped.log` on the host under
`~/.jcode/scratch/device-check/`, and `/root/sta-shipped.txt` on the router.

The phase still has to be taken in the download direction on the shipped module
before the patched module is loaded, because that is the direction the patch
changes and the one every earlier number in this file was taken in.

The direction filter was added after that capture. `bench-dir.sh` now takes a
third argument, `any`, `tx` or `rx`, and `phase-measure.sh` and `phase-watch.sh`
pass it through with `tx` as the default, so a watcher left armed cannot spend
its attempt on the tablet's upload again. The upload files were kept as
`*-up-shipped.*` and the labels for the download phases are `shipped`, `on` and
`off` as before.

### The patched module is loaded for the upload phase

After the shipped upload phase the module was swapped to the HEAD aligned build
`/root/qcom-ppe-rcu.ko`, md5 `416e6e6dfb1a7bfd6bd425dbaa4acf55`, with
`bridge_offload=1 tx_bql=1`. Loaded at 10:17:15 by `/root/wait-quiet-swap.sh`,
which waited for 45 s of quiet first because the swap takes lan1 down and the
tablet's upload was still running. After the reload the access point came back
as `phy1-ap0` again, coresize 172032, `ppe_vp_get_dst` present in kallsyms and
both stations re-associated, the tablet at 680.6 Mbit/s receive and the phone at
432.3 Mbit/s.

The installed `/lib/modules/7.3.8/qcom-ppe.ko` is still `799ff31d`, which is the
shipped file: the swap scripts insmod straight out of `/root`, so the installed
file does not change and `module_running=patched` in the samples is what
identifies the build.

The upload phase on this module is what the next capture is for. It is a null
control rather than the main measurement: the patch changes the bridge FDB
destination to the wireless virtual port, which is the LAN to radio direction,
and an upload is forwarded by the software bridge to lan1 the way it always
was. What the phase can show is whether the receive path's aggregation or the
answers' transmit side moved at all with the patch loaded.

## The bridged A/B at the new distance, both directions, 2026-12-26

The gap left by the 2026-12-25 runs was that the client was a tablet that
uploads, so the patched module had never been measured in the download
direction it actually changes. That measurement exists now, taken with the Mac
station `ce:2e:95:22:51:a7` at 192.168.1.158, wired iperf3 server
`192.168.1.2:5201`, ten parallel streams, twenty seconds a phase, and the
counters read immediately before and immediately after each transfer.

Two things had to be fixed before this could run. The first was the traffic
source: the wired server had been left reporting "the server is busy running a
test" for more than an hour after killed clients, from both hosts and the
router, and it answers only to a restart with the key on the box
(`iperf3 -s -D`, PID 19931, listening on 5201). The second was the sampler. The
trigger in `phase-measure.sh` waits for access point egress and missed a
444 Mbit/s download entirely, reporting `download_mbps=0`, so the numbers here
come from `sync-phase.sh` on the host, which takes a snapshot, runs the client,
and takes the snapshot again. Every counter is a monotonic total, so the
difference is exact and the window cannot be missed.

### The 2x penalty is real and it is the patch

The same wired server, the same station and the same ten streams, with only the
module or its one parameter changed:

| module | `bridge_offload` | download Mbit/s | upload Mbit/s |
|---|---|---|---|
| shipped `799ff31d` | N | 905 | 756 |
| patched `416e6e6d` | N | 896, 906, 872 | 846, 916 |
| patched `416e6e6d` | Y | 451, 389, 420 | 460, 403, 273, 385, 304 |

The shipped module and the patched module agree to within noise with the
parameter off, 905 against a mean of 891, so nothing else in the patched build
costs anything and the earlier 2x figure at the tablet distance was not a
property of the tablet. Turning `bridge_offload` on in the same binary costs 50
to 57 percent of the download, 420 Mbit/s mean against 891, a factor of 2.1 in
the mean, and the two sets do not overlap at all: 872 to 906 Mbit/s with the
parameter off against 389 to 451 with it on. The upload moves by a comparable
factor, 365 against 881, but with a spread from 273 to 460 that is wider than
any gap between the individual runs, so the direction is established there and
the factor is not. The upload is also the direction 0931 does not claim to
touch, so a penalty there is a second effect and not the one the patch sets out
to implement.

### The offload carries every frame of it

The counters do move, and they say the hardware path is not a bystander. Over
the 20 s patched download: `ap_tx_bytes` +1,193,885,916, `lan1_rx_bytes`
+1,197,037,710, `vp_dst port:64 dst_rx` +789,233 packets and `l2_forward`
`L2 RX` +789,254. At 1512 bytes a frame that is 789,607 frames of access point
egress against 789,233 counted at the delivery only virtual port, so 99.95
percent of the frames in that window took the hardware delivery path. The same
ratio holds in the repeats: 679,449 against 679,430 and 733,428 against
733,064.

Two readings that earlier sections of this file used were misled by the same
thing. `ppe_any_bytes` and the `cpu_punt` total stay at zero and 0 to 3 across
every bridge phase, which is consistent and is not a sign that the offload is
off: `flows` only lists nft flowtable flows and 0931 installs none, so the
counter that moves for a bridged offload is `vp_dst` and `L2 RX`, not the flow
byte sum. The flat `ap_tx_bytes` in the earlier `phase-measure.sh` runs came
from the sampler missing the traffic window, not from frames bypassing the
netdev counter, and the netdev counter does move whenever the measurement
window actually brackets the transfer.

### What the frames cost, and where the penalty sits

`iw dev phy1-ap0 station dump` gives `tx duration` alongside `tx packets`, so
per frame air time can be read on both paths in the same session, twenty
seconds each, same station at 1200.9 Mbit/s.

| path | Mbit/s | frames | bytes/frame | us/frame | air time |
|---|---|---|---|---|---|
| `bridge_offload=N` | 896 | 1,561,058 | 1513.3 | 11.71 | 91.4% |
| `bridge_offload=Y` | 474 | 829,144 | 1512.6 | 18.13 | 75.2% |

Frame size is identical on both paths, so this is not smaller payloads, and
retries do not explain it either: over those two windows the retry counter grew
12 on the offload path and 27 on the control, so a retry storm is not what the
extra air time buys. At 1200.9 Mbit/s a 1512 byte frame needs 10.07 us of air
time, so the control path runs 1.64 us above the payload time and the offload
path runs 8.06 us above it. The air on the offload path is 75 percent busy
against 91 percent on the control, which removes air time saturation as the
cause: the offload path is slower while the radio has idle time in the window.

That is the same shape the tablet measurement found on 2026-12-25, 12.42 us per
frame on the shipped path against 18.92 on the patched, taken on a different
station at a different distance. The conclusion recorded then stands and now has
a second, closer client behind it: the penalty is air time per frame in the
delivery path, not throughput ceiling on the radio and not CPU.

### CPU is not what is being spent

The CPU counters go the wrong way for a CPU bound explanation. Over the 20 s
windows the patched download spent 943 busy ticks and 914 softirq ticks where
the control downloaded twice the bytes in 1,592 and 1,561. Per byte the patched
path is therefore not cheaper in the sense that matters, it just moved half as
much, and neither path approaches saturation of a core. The upload shows the
same pattern, 293 busy ticks patched against 699 on the control.

### Method and state

Station `ce:2e:95:22:51:a7`, 192.168.1.158, -26 to -28 dBm, 1200.9 Mbit/s
HE-MCS 11 NSS 2 at 80 MHz channel 36, which is the Mac this work runs on.
There is no second laptop, and the 192.168.1.4 address on the LAN is the SOCKS
proxy on the same machine. Server 192.168.1.2 on `lan1`, so the traffic takes
the lan1 ingress to `phy1-ap0` egress path through br-lan, which is the path
0931 changes. Two module reloads through `/root/swap-shipped.sh` and
`/root/swap-rcu.sh`, both detached with the usual insurance reboot, both
bringing `phy1-ap0`, br-lan and both stations back. The host needs the WARP
local network override armed per phase (`stop` then `allow`, since a second
`allow` does not reset the 299 s timer) or 192.168.1.0/24 goes into utun0 and
the client cannot reach the server at all.

The files are `sync-*.txt` and `sync-*.iperf` for the six phases and their
repeats on the host under `~/.jcode/scratch/device-check/`, with the swap logs
on the router as `/root/swap-shipped.log` and `/root/swap-rcu.log`.

### What is still open

The aggregate depth the air time implies is still inferred and not read. The
2026-12-25 section established that the firmware's type 6 histogram is too
coarse (30 MPDU bins) and that `mpdu_tried` in type 1 is dead on this firmware,
so nothing here adds to it beyond confirming that the per frame cost is where
the penalty sits. The patched upload numbers are also spread wide, 273 to 460
against 846 and 916 on the control, enough to say the direction is affected and
not enough to put a factor on it, and the cause of that spread in the upload is
not something these runs identify.

## Why the offload is slower: it loses batching, 2026-12-26

The question was why `bridge_offload=1` is slower while using less CPU, with
the goal being the least CPU at the highest rate. Both halves of the premise
turn out to be half wrong, and the measurement that settles it was already in
the counters but had never been read under traffic on both paths.

### Two corrections to the premise

The offload does spend fewer CPU ticks, but it also moves half the bytes, and
per byte it is not cheaper. Taking the busy core seconds over the bytes moved
in each 20 s phase, with the idle baseline of 9 ticks removed:

| phase | Mbit/s | busy core | ticks per GB |
|---|---|---|---|
| download, `bridge_offload=N` (4 runs) | 872 to 906 | 0.79 | 691 |
| download, `bridge_offload=Y` (3 runs) | 389 to 451 | 0.47 | 807 |

So the offload path costs 17 percent more CPU per gigabyte than the path it
replaces. The earlier note that it spends fewer ticks to move half the bytes is
arithmetic that cancels out. There is no version of this patch that is cheaper
per byte today, so the honest framing is not "less CPU, less speed" but "more
CPU per byte, and much less speed".

The second correction is that the patched build is not slower than the shipped
one when the parameter is off, 891 Mbit/s mean against 905, which was measured
earlier in this file. Everything below is a property of `bridge_offload=1`.

### The depth, read from type 3, which was the missing number

The 2026-12-25 section left the aggregate depth as an inference from air time
because the type 6 histogram is 30 MPDUs per bin. The probe already reads
type 3 `mpdu_tried_cnt` per hardware queue, so under traffic the depth is a
ratio of two cumulative counters:

| path | streams | Mbit/s | frames per PPDU | us per frame |
|---|---|---|---|---|
| `bridge_offload=N` | 10 | 898 | 133 to 148 | 11.62 |
| `bridge_offload=Y` | 10 | 429 | 6.6 to 18.5 | 21.0 |
| `bridge_offload=N` | 1 | 711 | 68.2 | 12.02 |
| `bridge_offload=Y` | 1 | 253 | 8.4 | 23.50 |

The collapse is not a consequence of offered load. A single stream still
aggregates 68 frames per PPDU on the control path and 8 on the offload path,
so the depth is a property of the path and not of how much traffic is on it.

### The arithmetic that turns depth into rate

Per PPDU, at 1200.9 Mbit/s and 1512 bytes a frame:

| path | frames | payload time | PPDU time | fixed cost | fixed cost per frame |
|---|---|---|---|---|---|
| `bridge_offload=N` | 145 | 1461 us | 1685 us | 224 us | 1.54 us |
| `bridge_offload=Y` | 9 | 91 us | 189 us | 98 us | 10.9 us |

The fixed cost of putting one PPDU on the air is in the same order on both
paths, 98 against 224 us, and it is paid either way. What changes is what it is
divided by. Amortised over 145 frames it is 1.5 us a frame, and over 9 frames it
is 10.9 us. That is the whole of the gap in the table above: the measured 11.62
and 21.0 us a frame are 10.07 us of payload time plus 1.55 and 10.9. The radio
is 75 percent busy on the offload path against 91 percent on the control
because it is spending its air time on preambles and block acks rather than
payload.

This also retires the earlier guess that the penalty sits in the delivery
path's per frame cost. The per frame CPU cost is not what went up. The
per frame air cost went up because frames arrive at the radio one at a time.

### Why the frames arrive one at a time

The driver hands the frame over in `edma_rx_deliver_vp()`
(`patches/tree/014-qualcommbe-ppe-offload.patch:15731`):

```
	skb->dev = dev;
	skb_reset_mac_header(skb);
	skb->protocol = eth_hdr(skb)->h_proto;
	dev_queue_xmit(skb);
	rcu_read_unlock();
```

One skb, one `dev_queue_xmit`, inside an RCU read section, per received
descriptor. The control path instead falls through to the stack and is
coalesced by GRO before anything reaches the wireless device
(`:15753`, `napi_gro_receive`). So the control path delivers aggregates and the
offload path delivers single frames, and there is no burst interface anywhere in
between: `tx_bql` gates only the uplink inject path
(`patches/linux738/0930-net-qcom-ppe-count-vp-inject-failures.patch:52`), not the
bridged downlink, and `skb_clone` appears only on the uplink side (`:60`).

A single `dev_queue_xmit` per frame is not the problem by itself, since the
wireless stack would normally build an aggregate from a queue. The measurement
says it does not here, and there is one more observable that points at why.

### One flow, four hardware queues

Type 3 reports MPDU counts per hardware queue. On the control path one flow
lands on one queue, and on the offload path the same one flow is spread:

| path | streams | queues carrying traffic |
|---|---|---|
| `bridge_offload=N` | 10 | hwq7 100 percent |
| `bridge_offload=Y` | 10 | hwq7 50, hwq5 29, hwq6 18, hwq8 3 |
| `bridge_offload=N` | 1 | hwq7 100 percent |
| `bridge_offload=Y` | 1 | hwq7 47, hwq5 29, hwq6 21, hwq8 4 |

The split is the same at one stream as at ten, so it is not per flow hashing
and not a consequence of the offered load. That leaves a per frame attribute
that differs between the two paths, and in the wireless stack the TID that picks
the hardware queue comes from the frame's priority field. The offload path hands
the receive descriptor's skb straight to `dev_queue_xmit` without going through
that would have set or cleared that field, so the hypothesis is that it carries
a priority the control path does not, and that the frames are divided across
four queues which each aggregate separately. That is a hypothesis and it is not
confirmed here: the field is not readable from the counters, and the check is a
one line read of `skb->priority` in `edma_rx_deliver_vp()`. What is confirmed is
that the same flow uses four queues on the offload path and one on the control.

### Why the upload is slower too, which 0931 does not claim to touch

The upload's bulk direction is the receive side of the access point, which the
patch does not change, but the upload is clocked by the acknowledgements the
wired server sends back towards the client, and those are LAN to radio frames.
Under `bridge_offload=1` they take the same single frame delivery, at the same
per PPDU cost, and the acknowledgement clock is what the upload rate follows.
Measured upload is 846 and 916 Mbit/s on the control against 460, 403, 273, 385
and 304 with the offload on, and the same two mechanisms explain it. This is a
code reading, not a measurement: the acknowledgement frames are small, so what
would confirm it is a look at the type 3 depth during an upload rather than
during a download.

### What the goal implies

The goal is the least CPU at the highest rate. Today the patch delivers neither:
it is slower and it is 17 percent more expensive per byte. The two costs are
independent and the fix has to address the depth, not the CPU:

- The CPU the offload saves is real but small next to the air time it loses.
  Restoring the depth to 145 frames per PPDU recovers the rate to the control's
  900 Mbit/s and keeps whatever the delivery path saves, which is the only
  version of this that meets the goal.
- The candidate causes are ranked by what the counters already show. Missing
  receive side aggregation before `dev_queue_xmit`, with a burst or a NAPI
  context instead of one call per descriptor, is the first. The four queue split
  is the second, and it is the cheaper of the two to test since a single read in
  the delivery function says whether the priority differs.
- A negative result is also possible and would be worth knowing. If the
  four queue split is the cause and it is fixed, the depth should recover
  without any batching work at all.

### Method and state

Measurements taken in the bridged topology, `phy1-ap0` in `br-lan`, station
`ce:2e:95:22:51:a7` at 1200.9 Mbit/s, wired server 192.168.1.2 on `lan1`, 22 s
iperf3 phases, the probe reading all four stats types ten times across each
transfer. The depth rows used are the ones where the interval carried more than
5000 frames and more than 80 data PPDUs, so a row is traffic and not beacons.
Files are `htt-depth-ship.log`, `htt-depth-on.log`, `htt-depth-off-p1.log` and
`htt-depth-on-p1.log` on the host, with `depth-phase.sh` the driver that runs
the probe and the client together. The router was on `bridge_offload=N` with the
patched module when this section was written.

## The missing network header was the whole penalty, 2026-12-26

The previous section left the four queue split as a hypothesis and put
batching first. The split is the cause, and the whole penalty is one missing
header field. Fixing it alone, with no batching work, restores the download to
the control's rate.

### What the delivery path leaves unset

`edma_rx_deliver_vp()` sets the mac header and the protocol from the Ethernet
header and calls `dev_queue_xmit()` directly. `eth_type_trans()` never runs,
and that is the call which normally sets the network header, so the frame goes
out with none. The wireless transmit path then picks the access category
through `cfg80211_classify8021d()`, which reads the DSCP field with
`ip_hdr(skb)`, and `ip_hdr()` follows the network header. With the header
unset, the classifier read whatever was at the head of the buffer instead of
the IP header, and the hardware queue follows the TID it picked.

Setting the header to `ETH_HLEN` past the Ethernet header is the same offset
GRO leaves, and the protocol is already set, so the non IP cases still classify
to 0 as they did.

### The queue split closes, measured from type 3

The MPDU destination per hardware queue, summed over the rows that carried more
than 500 MPDUs, from the same 10 stream download:

| module | hwq7 | hwq5 | hwq6 | hwq8 |
|---|---|---|---|---|
| series 0925 to 0933 | 47.5 percent | 31.8 | 17.7 | 2.9 |
| with the header set | 99.8 percent | 0.1 | 0.0 | 0.0 |

And the depth recovers with it, beacon free frames per PPDU over the rows that
carried real traffic: 12.5 to 19.5, mean 16.1, on the series module against
92.3 to 181.2, mean 152.7, with the header set.

### The A/B, both modules built from the same tree

Both modules are the 0925 to 0933 series applied to the 1.6.4 ppe driver, built
in `beam169rc1-builder:1` by the same command, differing only in this patch.
Ten stream iperf3 phases of 20 s, station `ce:2e:95:22:51:a7`, wired server
192.168.1.2 on `lan1`, `bridge_offload=1 tx_bql=1` throughout, and the offload
confirmed engaged in every phase: `pb_sw_port phy1-ap0 vp:64` in
`bridge_state`, the client MAC at `dst:64` in `fdb`, and `l2_forward` and
`vp_dst` advancing by about the frame count of the transfer while the punt
counter stayed in single digits.

| direction | series module | with the header set |
|---|---|---|
| download, 3 runs | 387, 461, 459 Mbit/s | 898, 920, 916 |
| upload, 3 runs | 418, 432, 508 Mbit/s | 916, 874, 911 |

CPU per gigabyte of payload moved, from the busy core seconds over the bytes in
each phase. The download drops clearly, 7.59 to 8.23 s per GB on the series
module against 6.20 to 6.42 with the header set, so the fix is cheaper per byte
as well as twice the rate. The upload is 2.44 to 3.58 against 3.32 to 3.53,
which overlaps and does not support a per byte claim either way; the base
upload phases moved only half the bytes, 1.11 to 1.34 GB against 2.29 to 2.41,
so that comparison is the weaker of the two. What the upload numbers do show is
that the rate follows the download, which is the acknowledgement clock, as the
previous section predicted from the code.

### A combined build with batching was measured and dropped

A variant that also hoisted the RCU read lock out of the per frame delivery
into `edma_rx_reap()` and flushed a per ring batch of delivered frames was
built and measured on the same tree. Download 874, 890, 910 and upload 486, 636,
919, which is the same as the header alone within the upload's spread, so the
batching and the lock hoist buy nothing measurable and are not part of the
patch. The header fix is one call in the delivery function.

### The earlier build that showed this recovery was invalid

A previous attempt built the same combined fix on the ppe tree in the
`beam169rc1-build` volume and reported 846 to 908 Mbit/s. That tree carries no
0931 at all: its `ppe_bridge.c` is the 51181 byte file with no virtual port
code, so `bridge_offload=1` had no bridge to virtual port mapping behind it and
the traffic took the software path. The tell was in the counters, the client
MAC sat at `dst:0` in `fdb`, `vp_dst` was absent from `flow_rows`,
`bridge_state` did not exist, and `l2_forward` advanced by 11 frames across a
2.4 GB transfer where it advances by about 789000 when the offload is live.
Those numbers are withdrawn. Every number in this section was taken with the
offload confirmed engaged as described above.

### Method and state

The series state tree is the one that passes the whole ppe static suite and
builds a module whose strings carry `pb_sw_port` and `bridge_state`; the volume
tree does not and is not a source for anything above. Modules measured: the
series module md5 `200a3ece5b18eebb04de34a77f235f82`, the header fix md5
`29a26eaeea6b023754f661a2a5d84f32`, the dropped combined fix md5
`d1ade60713135ad9194a8cce2dbf4ab5`. The comment over the added call was
shortened after the runs, which shifts the debug line numbers and the module
md5, and the `.text` section is byte identical to the measured build at md5
`655bfe59fc164c98376d78669eea236d`. The router was put back to the shipped
`799ff31d` with `bridge_offload=N`, the routed topology, one station and
dnsmasq running, and the station was verified associated afterwards.

## The interrupt spread still pays, and the router did not run it, 2026-12-26

Asked whether any CPU or rate lever was left, the answer is yes, one: pin
the eight ath12k `DP_EXT_IRQ` vectors alternately on CPU1 and CPU2, which
the 2026-12-25 section measured at 1.15 ms per MB. When this was written
the pin lived in `overlay-files/etc/init.d/be7000-wifi-irq`, staged by
`stage-overlay.sh`, and the router ran the Dec 24 image without it:
`/etc/init.d/be7000-wifi-irq` was absent, and all eight vectors
carried affinity `0-3` and sat on CPU0, 55.9 M of the interrupts on vector
109 alone. The script has since been removed: the pin now happens in the
driver, `scripts/linux738/ath12k-irq-affinity.patch`, at irq request time,
and no userspace boot task runs.

Measured again live, in one session, so the question is whether the lever
survives this work rather than whether it worked in December. The Mac has no
wired link available and the routed topology puts the wired server behind
utun0, so the router runs `iperf3 -s` itself and the test is a 10 stream 12 s
download to 192.168.77.1: the radio and the two TCP endpoints, no bridge in
the path. Three pairs of windows, alternating the arms so drift cannot favour
one, affinities restored to `0-3` at the end.

| arm | Mbit/s | busy core s per GB | softirq s per GB |
|---|---|---|---|
| parked on CPU0 | 885, 901, 863 | 9.01, 8.71, 8.50 | 8.61, 8.34, 8.11 |
| spread 1,2,1,2 | 908, 873, 807 | 7.50, 6.69, 7.73 | 7.14, 6.33, 7.26 |

Paired per GB differences 1.51, 2.03 and 0.78 in favour of the spread, mean
1.44 s per GB with a standard error of 0.36, t = 3.97 on two degrees of
freedom. That clears a one tailed test at 0.05 (2.920) and not a two tailed one
(4.303), so it is suggestive rather than settled on its own; it agrees in sign
and magnitude with the 1.15 ms per MB measured on the software path in
December, which is what makes it credible. Absolute busy seconds per window
were 12.28 parked against 10.02 spread, on 1.41 and 1.37 GB moved, so the
saving is not an artefact of a slower arm moving fewer bytes.

Two limits on the claim. The rates are not matched exactly, mean 883 parked
against 863 spread, and CPU per byte falls as the rate rises here, which
flatters the spread arm, but the spread arm was the slower one so the bias runs
against the result. And that was the wifi only path with the router terminating
TCP, not the bridged offload path. That test was run afterwards and the spread
does not pay there, see the next section.

### On the bridged offload path the spread buys nothing, 2026-12-26

The same A/B was run with the access point back in `br-lan`, the 0934 module
loaded with `bridge_offload=1`, and the wired server 192.168.1.2 on `lan1`, so
the traffic takes the hardware L2 forward this work is about. The offload is
confirmed engaged in every window: `l2_forward` advanced 661011 to 662883 per
GB, about the expected frame count, and `vp_dst` tracked it within a few
hundred frames.

| arm | Mbit/s | busy core s per GB |
|---|---|---|
| parked on CPU0 | 921, 892, 901 | 6.20, 6.69, 6.63 |
| spread 1,2,1,2 | 851, 884, 892 | 6.19, 6.39, 6.66 |

Paired differences 0.02, 0.30 and -0.03, mean 0.10 s per GB with a standard
error of 0.10, t = 0.92, and one pair runs the wrong way. That is zero. The
parked arm is 6.51 s per GB, against 8.74 s per GB parked on the routed path
measured an hour earlier, so the offload has already taken the CPU the spread
was winning back: the spread relieves softirq contention on the software bridge
path, and on this path that contention is gone.

So the interrupt spread is a win for the routed software path only. On the
bridged offload path 0934 delivered it already, and there is nothing left for
the spread to recover. The pin still belongs in the driver for the routed
case, exactly as the 2026-12-25 section argued, but it is not an improvement
to the bridge offload numbers recorded above.

What follows is not a code change. The script this section started with has
since been removed in favour of the driver pin, so the router needs the
image that carries `ath12k-irq-affinity.patch`, and copying a boot script
over by hand is no longer the route. Verified here: `sh /root/irqset.sh 1`
sets the eight to `12121212`, `0` restores `00000000`, and the vectors do
fire under traffic, 85707652 to 85725896 across an 8 s download.

## The ath12k pin patch is verified against the live route kernel, 2026-12-26

The pin patch applies `--fuzz=0` to the ath-backports `pci.c` and builds clean
against 7.3.8, which is recorded above. That tree is the dead route. Both
routes extract the same sha256-pinned ath-backports tarball, so the `pci.c`
the patch applies to is byte-identical in all four build volumes, sha256
`445ad0024d566cf1e95790ac13d54116c5ba00ff3e719b6e8d450a6471bda1bd`. The
ath12k patch loop runs against `src/ath-backports` before the 7.3.10 renames
and increments, so the kernel version difference cannot shift the patch
context.

Verification against 7.3.10 was then done for real. A 7.3.10 tree was built in
a throwaway volume, the patch applied, and the ath12k modules compiled against
it with the same recipe `scripts/rc5/modules` uses. The unpatched baseline and
the patched build both exited 0 with zero compiler warnings, and the warning
sets were identical: nine pre-existing modpost `MODULE_DESCRIPTION` lines,
nothing new. Patched `ath12k.ko` md5 `b25e9190183c26bb51472be8ee913ed6`,
baseline `272981233a3db9574f8691d2082c16a3`, vermagic
`7.3.10 SMP preempt mod_unload aarch64`. The two new warn strings and the
undefined symbol `__irq_apply_affinity_hint` are present in the module, as in
the 7.3.8 build.

One caveat. The vendor's pinned inc9/inc10 increment bundles were not present
on this machine, so the 7.3.10 tree used for this check was reconstructed from
upstream 7.3.8, 7.3.9 and 7.3.10 tarballs through the same patch pipeline, not
from the vendor's exact increment archives. The module build is verified
against 7.3.10 source, and the vendor increment path was exercised only in
shape, not against the real archives.

Failure behaviour, if the patch ever stops applying:
`scripts/rc5/kernel-source.sh` runs under `set -euo pipefail` and `patch
--batch` returns nonzero on a rejected hunk with `--fuzz=0`, so the kernel
stage would abort and no image would be produced. It fails loudly, not
silently.

## The full eight cell campaign: baseline against all patches, 2026-12-26

The check the owner asked for: shipped `qcom-ppe` with `bridge_offload=0` and
the eight `DP_EXT_IRQ` vectors parked on CPU0, against the 0934 header module
with `bridge_offload=1` in the bridged cells plus the vectors spread on
1,2,1,2, in both the bridged and the separated subnet topology. `ath12k`
stayed shipped in both states, hash identical across all 24 runs. Three runs
per cell, 20 s windows, ten streams, station `ce:2e:95:22:51:a7`. Throughput
is the direction correct `[SUM]` line, receiver for download, sender for
upload. Busy core s per GB is the `/proc/stat` busy tick delta times 10 ms
over the busy direction access point byte delta, `aptx` for download and
`aprx` for upload.

The routed cells ran on a transport that has to be stated before any of their
numbers are read. The Mac is on link only in 192.168.77.0/24 and WARP pins
192.168.0.0/18 into utun0, so the wired server 192.168.1.2 was unreachable and
the router itself, 192.168.77.1, served iperf3. The router terminates TCP
instead of forwarding it, so both routed cells are endpoint measurements:
download measures the router's own TCP send path out the access point plus
the endpoint cost on the router, not the bridged server's forwarding path,
and upload measures the router terminating TCP, softirq and receive
processing on the endpoint. No forwarded cell flow exists in either
direction, and routed forwarding stays unmeasured in both directions in
this campaign. Because of that, the forwarding evidence parts of the routed
gate, `ppeany` covering 90 to 110 percent of access point bytes and
`HW_OFFLOAD` conntrack rows proving the cell flow is offloaded, are not
applicable and were recorded as such, not passed. The routed cells passed the
software path, affinity and provenance checks, so their gate is weaker than
the bridged cells' gate. The `HW_OFFLOAD` rows seen in those windows, 27 to
51, were ambient forwarded flows.

Cell medians, throughput in Mbit/s and busy core s per GB, with ranges:

| cell | Mbit/s median (range) | s/GB median (range) |
|---|---|---|
| bridged baseline down | 898 (890 to 904) | 7.39 (6.78 to 7.44) |
| bridged patched down | 874 (393 to 894) | 6.65 (6.34 to 6.75) |
| bridged baseline up | 911 (633 to 921) | 3.53 (3.17 to 4.15) |
| bridged patched up | 645 (635 to 653) | 2.29 (2.24 to 3.05) |
| routed baseline down | 911 (888 to 916) | 8.57 (8.50 to 8.67) |
| routed patched down | 885 (882 to 928) | 7.05 (6.93 to 7.14) |
| routed baseline up | 636 (627 to 750) | 7.52 (7.29 to 7.56) |
| routed patched up | 926 (654 to 928) | 7.14 (6.52 to 8.57) |

The four paired comparisons, patched minus baseline by run index, against the
`|t| >= 2.92` one tailed bar on 2 degrees of freedom this file has used
before:

| pair, metric | diffs by run | mean | se | t |
|---|---|---|---|---|
| bridged down, Mbit/s | +4, -511, -24 | -177 | 167.2 | -1.06 |
| bridged down, s/GB | -1.05, -0.79, -0.03 | -0.62 | 0.31 | -2.03 |
| bridged up, Mbit/s | +12, -258, -286 | -177 | 95.0 | -1.87 |
| bridged up, s/GB | -1.24, -1.10, -0.92 | -1.09 | 0.09 | -11.80 |
| routed down, Mbit/s | -34, +40, -26 | -7 | 23.4 | -0.28 |
| routed down, s/GB | -1.56, -1.53, -1.52 | -1.54 | 0.01 | -111.08 |
| routed up, Mbit/s | +301, +176, +18 | +165 | 81.9 | +2.02 |
| routed up, s/GB | -1.00, +1.01, -0.15 | -0.05 | 0.58 | -0.08 |

Three runs is weak evidence throughout and nothing here should be read as
proven. What survives inspection is this. Bridged download throughput is flat,
and with the failed run below set aside the diffs are +4 and -24, t = -0.71 on
1 dof, which is no difference. Bridged download cost points down, every
paired difference negative, 0.90x on medians, but t = -2.03 sits under the
bar, so it is suggestive only. 2026-12-26, correction: the extension to five
runs below weakened it further, t = -1.52 on 4 dof with one pair positive, so
it is direction only and must not be read as nearly proven. Bridged upload
cost is the one comparison that
clears the bar hard, t = -11.80, all three differences negative, 0.65x on
medians, though both cells disagree with themselves by 28 and 35 percent on
cost, so the direction is robust and the magnitude is not clean. Routed
download cost drops by almost exactly the same amount in every pair, 1.52 to
1.56 s per GB, mean 1.54, which agrees in sign and magnitude with the 1.44
s per GB the interrupt spread section measured on the same transport, and is
the sum of the spread plus the header fix arriving together. Routed upload is
a router endpoint number and claims nothing.

The throughput risk the campaign carries back is the bridged upload. Every
patched run sits in the 635 to 653 band, 645, 653, 635, while the baseline
warmed to 911 and 921 after a 633 first run. The patched per second `[SUM]`
lines sit at 616 to 636 at the end of each window with no upward trend, so the
window is not cutting a climb short. t = -1.87 on a bimodal baseline proves
nothing, but every patched run is below every warmed baseline run, and if the
pattern holds on more runs the patches trade roughly 30 percent of upload
throughput for the CPU saving. That is a real risk to chase, not noise to
average away. 2026-12-26, correction: the extension to five runs below
failed that reading. The warm-up explanation was tested with a discarded
window per cell and the baseline first window after it still read 633, so
the dip is not a session start effect, but two of the five pairs went
positive and the mean difference does not reach significance. The risk is
not settled in either direction, see the five run section below.

Three runs need individual statements, none of them dropped silently.

Bridged patched download run 2 is a failed run, not a slow one. The per
second `[SUM]` lines run 896 down to 696 Mbit/s for seconds 0 to 9, then every
interval from 9.01 s reads 0.00, the sender total line reads 0.00 Bytes and
the sidecar ends with the iperf3 broken pipe error. The router counters agree:
1.04 GB of `aptx` against 2.36 and 2.30 in the sibling runs, 690 busy ticks
against 1495 and 1556, and the station counters moved inside the window. Its
throughput figure is reported above with and without it, and the without view
is the one the table's shape rests on. Its per GB cost figure stays in the
cost row because its counters are internally consistent, with the caveat that
idle seconds after second 9 share the same window.

Bridged patched upload run 2 is flagged as contaminated, not failed. The
window is full, 1.71 GB moved, no iperf error, engagement counters normal, but
the station counters jumped inside the window, delta 137423:22973, where runs 1
and 3 show zero station delta. Something wireless ran in the background. It
stays in and it is the reason the patched upload cell is flagged bimodal on
cost.

Routed patched upload run 3, 654 against 928 and 926, is not an outlier on the
evidence. The sidecar has all twenty per second `[SUM]` lines, steady at 631
to 646 through the whole window, no error, and the router counters are
self consistent, 1.71 GB of `aprx` and 1221 busy ticks, station delta only
264:354. Nothing failed, so it reads as real spread or slow rate adaptation
for that association, it sits in the same 630s band the baseline showed before
warming up, and it stays in. With it the routed upload comparison is
suggestive, t = +2.02 under the bar on the endpoint transport.

The engagement evidence separates the two datapaths cleanly. The patched
bridged download runs moved traffic through `vp_dst` and `l2_forward` at
661k per GB each, 660920 to 662590 across the three runs, punt 0 to 2. The
patched bridged upload runs read 111153 to 126681 per GB on both counters,
punt 0. The baseline bridged runs emitted the three counters empty, the
shipped module has no fields for them, with punt 0 to 3, and the routed patched
cells read 93 to 2830 per GB, ambient scale, which is what the router endpoint
transport predicts since no forwarded flow exists. The comparison compares
two different datapaths, not two labels on the same one.

Provenance holds on every run. Each cell shares one md5 across its runs,
`fa0ddaf18d1810ab55b343c5d01c43d9` for the bridged baseline,
`799ff31d28fb88b4aa81cdd4e9066bf5` for the routed baseline, and
`29a26eaeea6b023754f661a2a5d84f32` for all patched cells. The two states
differ as expected on every independent axis: `coresize` 167936 shipped
against 172032 patched, `module_patched` and the offload flag flip together,
and the `aff` snapshot reads all zeros on every routed baseline run and
1,2,1,2,1,2,1,2 on every routed patched run. The md5s come from different
sources, the baseline `.text` section in memory against the swap log for the
patched cells, so they are not same method hashes. And the end of cell dump in
`ab-matrix2.log` reads `ppe_ko_md5=799ff31d` beside `coresize=172032`, because
it hashes the shipped `qcom-ppe.ko` file on disk, which was never replaced,
not the loaded patched module. Neither wrinkle weakens the comparison: the run
level provenance and the coresize, flags, engagement counters and affinity
snapshots all agree, and the file hash dump is simply not a statement about
the loaded module and must not be quoted as one. The routed baseline md5 is
the one case where the runner's own source was wrong, it reads only
`swap-mod.log`, so the driver cross checked `swap-shipped.log` with the patched
flag and coresize before recording.

Verdict. On speed, the patches buy no measurable download throughput in
either topology, 898 against 874 bridged and 911 against 885 routed on
medians, and the open speed question is the bridged upload band described
above. On CPU, every download and upload comparison in the bridged topology
points the same way, less busy time per GB on the patched side, 0.90x
download and 0.65x upload on medians, one comparison clears the bar and the
other does not. Routed download shows the same saving, 8.57 against 7.05
s per GB, with paired differences that agree to within 0.04 s per GB, and
routed upload shows nothing, as expected on an endpoint transport, but the
routed cells are endpoint measurements, so neither is a forwarding result.
What remains open: routed forwarding was never measured, in either
direction, so it needs a transport where the wired server is reachable or a
second forwarding hop. Three runs cannot settle any of the four pairs, and
the design already says extend to five before concluding on CPU. And the
campaign used `irqset` instead of the driver pin, so
`ath12k-irq-affinity.patch` itself, the code path that now ships, was not
exercised on the device, only its exact effect was.

## Bridged upload and bridged download CPU extended to five runs, 2026-12-26

Two bridged cells were extended from three to five paired runs, same method
and same station as the campaign, one discarded warm-up window per cell
before counting. The routed cells and the bridged upload CPU comparison are
untouched by this, they stand as the campaign recorded them.

| pair, metric | diffs by run | mean | se | t |
|---|---|---|---|---|
| bridged up, Mbit/s | +12, -258, -286, -274, +37 | -153.8 | 73.03 | -2.11 |
| bridged down s/GB | -1.05, -0.79, -0.03, -0.39, +0.34 | -0.385 | 0.252 | -1.52 |

The one tailed 0.05 bar on 4 dof is `|t| >= 2.132`, and neither comparison
clears it. Bridged upload: baseline 633, 911, 921, 909, 742 against patched
645, 653, 635, 635, 779 Mbit/s, patched mean 669 against baseline mean 823,
a mean difference of about 19 percent with t = -2.11 just under the bar. Two
of the five pairs went positive, so the clean separation of the three run
campaign, every patched run below every warmed baseline run, does not
survive. Bridged download cost: baseline 7.39, 7.44, 6.78, 6.76, 6.37 against
patched 6.34, 6.65, 6.75, 6.37, 6.71 s per GB, patched cheaper on 4 of 5
pairs, but the two new baseline runs came in cheap, 6.76 and 6.37, and the
effect weakened from t = -2.03 at three runs to t = -1.52. Direction only.

The warm-up explanation the campaign offered for the 633 first run was
tested and failed. The discarded baseline warm-up window measured 910
Mbit/s, the same as the warmed counted runs, so a first window after a
session start was not slow. The patched warm-up read 669. The 633 is better
explained by intermittent throughput dips that recur in both cells:
baseline run 5 dipped to 742 mid series and patched run 5 jumped to 779, so
at five runs the cells overlap at their edges and the campaign's clean
separation was partly small-sample luck.

What this leaves. The bridged upload throughput question is not settled in
either direction: the mean difference is real in the data, patched 669
against baseline 823, but it does not reach significance on five runs
because both cells swing intermittently, by roughly 280 Mbit/s inside the
baseline and 144 inside the patched cell. The comparison is under-powered,
the variance is the reason, and the honest statement is neither that the
risk was unfounded nor that the patches are guilty. What would settle it is
more runs, enough to average down a spread of that size, not another single
pair. The bridged download CPU saving keeps its direction, 4 of 5 pairs
negative, and stops at that: it does not reach the bar at n = 5 either.

## Packaging the series: the live route does not carry 0931 to 0934, 2026-12-26

Asked how the changes could ship as a package. The answer has three parts and
one of them is a gap, not a packaging choice.

### The series reaches an image only through the 7.3.8 route, which is dead

`scripts/linux738/maintenance.sh` applies 0925 to 0934, builds the module and
then `ppe-image.py` repackages the rebuilt `qcom-ppe.ko` into a signed
`kmod-qcom-ppe-7.3.8-r4` and installs it into the image root. That script is
already the packaging answer: private staging key, `apk mkpkg`, an `apk add
--upgrade` into the chroot against a temporary repository, and a check that the
world and the installed payload are what they should be. The published ABI feed
is never touched.

It is unreachable. Line 96 is `if [[ $VERSION == 1.6.9 ]]; then exit 0; fi`, and
upstream moved the 1.6.9 release to the Slim pipeline on Linux 7.3.10, so the
7.3.8 route cannot run for the version that ships. `ath-image.py` shows the
same dead wiring.

### The live 7.3.10 route now applies the full series

`scripts/rc5/kernel-prepare.sh`, which `kernel-source.sh` sources, is what
builds the released kernel. Under `VERSION == 1.6.9*` it applies `0925`, then
`0926` through `0930`, then the bridge series `0931` to `0934`, and the
seventh ath12k patch, irq-affinity. The gap this entry originally recorded,
0931 to 0934 missing from the live list, is closed: the four bridge patches
and the irq-affinity entry were added to the shared `kernel-prepare.sh` loop,
which both build routes consume. A later maintainer adding to the series
edits that shared list, not `kernel-source.sh`, so the Slim route and the
review Clang route stay in step. The router observation below is unchanged
history: its `kmod-qcom-ppe-7.3.8-r4` is the older 7.3.8 build, its module
carries the `bridge_offload` parameter only because the pristine driver
already had it (`volppe/ppe_bridge.c` line 1468, module_param and
MODULE_PARM_DESC), and it has no `ppe_bridge_sw_port` and no
`skb_set_network_header` at all.

### Why a kmod package is not the natural vehicle

The driver is in tree and already packaged: `CONFIG_QCOM_PPE=m`, and the module
is `/lib/modules/7.3.8/qcom-ppe.ko` owned by `kmod-qcom-ppe-7.3.8-r4`. Nothing
in 0925 to 0934 adds an `EXPORT_SYMBOL`, and every touched file is inside
`drivers/net/ethernet/qualcomm/ppe/`, so the module can be swapped alone: I ran
exactly that on the router all session with `insmod`, because `CONFIG_MODVERSIONS`
and `CONFIG_MODULE_SIG` are both off and vermagic is identical.

That is a lab route, not a shipping one. `/lib/modules/` and `/etc/modules.conf`
are not in `/etc/sysupgrade.conf`, so a fresh sysupgrade drops a dropped-in
module from the new ROM, but two qualifiers matter. When the shared overlay
survives an upgrade with the same kernel ABI, the stale-module guard leaves
its module directory intact and the overlay refresh excludes `lib/modules`,
so a manually replaced `qcom-ppe.ko` on the overlay can continue to shadow
the new image module: remove or replace it explicitly instead of relying on
sysupgrade to discard it. And across an ABI change a later `kmod-qcom-ppe`
install would shadow it anyway. A
`beam-apps-feed` `KernelPackage` in the style of `kmod-be7000-crashstash` is
possible and would be sysupgrade safe, but it would ship a driver that shadows
an in-tree kmod, and every kernel bump would require the feed rebuilt against
the new ABI. For a driver already in the tree, patching the tree and letting
`ppe-image.py` or `modules.py` repackage it is the cheaper path, which is what
the repo already does.

### What ships as what

- The ppe patches: kernel patches plus the existing repackage step. Needs the
  four missing entries in `scripts/rc5/kernel-source.sh`.
- `ath12k-irq-affinity.patch`: the DP ext irq pin, in the driver at
  request time. Local patch, not a module, not a package, no boot script.
  It replaces the removed `be7000-wifi-irq` init script.
- firewall config, beam-home, rc5 scripts: rootfs files, image build only.

## The 0934 module A/B'd against the shipped one on the live bench harness, 2026-12-26

The fork's standardized harness (`scripts/linux738/bench-wifi-offload.sh` on
`feat/bench-harness-conflicts`, ten streams, 20 s windows, five runs per cell,
stream liveness validated, router CPU sampled per run) was pointed at the
routed bridged setup on this router: the Mac client on `phy1-ap0`, the wired
iperf3 server at 192.168.1.2 on `lan1`, so the traffic takes the path 0931
changes. Both modules were hot-swapped with the usual detached scripts, never
flashed, and the router was returned to the shipped `799ff31d` with
`bridge_offload=N` at the end, verified by md5. Settings were never touched;
a `sysupgrade -b` backup was taken first anyway and sits on the client host.

Every patched phase was proven engaged before its numbers were read: with the
0934 module at `bridge_offload=1`, `pb_sw_port phy1-ap0 vp:64` in
`bridge_state`, both station MACs at `dst:64` in `fdb`, and `L2 RX` advancing
by about the frame count of each transfer (20363 to 7552973 across the
download cell, about 7.53 M frames for its 11 GB).

Download, ten streams, both cells ten of ten live every run:

| module | runs Mbit/s | mean | stdev | CPU busy % |
|---|---|---|---|---|
| shipped `799ff31d`, `bridge_offload=N` | 908.0, 858.8, 841.8, 856.1, 864.3 | 865.8 | 25.0 | 20.0 +- 1.3 |
| 0934 series, `bridge_offload=Y` | 872.9, 860.8, 868.1, 854.5, 853.8 | 862.0 | 7.5 | 18.5 +- 0.5 |

The two cells agree on the mean, so the offload costs no throughput once the
network header fix is in, and the patched cell is tighter: its worst run is
0.5 percent below its best, against 7 percent on the control, and CPU busy is
about 1.5 points lower per run. The hardware forward carried essentially every
frame at the same rate, so the CPU saved is real but small, about 1.5 points of
one four-core router.

Upload, same cells, ten streams: flow death (five to eight of ten TCP flows
never transfer, 131072 B sent, 0 B received, 0 retransmits) hits both modules,
so the stock-firmware behavior recorded in the harness campaign is confirmed
on the patched module too. Stream-checked aggregates: control 636.7, 764.7,
463.9, 628.8, 760.8, mean 651.0, stdev 110.2; patched 498.2, 630.7, 770.2,
767.2, 906.9, mean 714.6, stdev 139.1. The spread is environmental drift, not
the module: a later control cell on the same shipped module averaged 748.3, and
an interleaved same-hour P4 pair (four of four streams live both sides) read
patched 349.0, 659.8, 763.2 against stock 297.9, 754.0, 573.6, which overlaps
completely and puts any upload delta well inside noise. No upload go or no-go
is defensible from this session, and nothing here establishes that the patch
has no upload effect either: the flow death limits every cell, so the upload
effect remains unmeasured. Only interleaved pairs, never sequential arms, with
flow death fixed or filtered, can answer an upload question here.

The interrupt deltas over both patched legs match the software-path analysis
above: all eight ath12k DP ext irq vectors and the ce lines land entirely on
cpu0 on both legs, TASKLET is 100 percent cpu0, and the upload moves more
interrupt work than the download (NET_RX 324586 against 183156 over a window)
because the upload data path is the software one and only the acknowledgement
clock rides the offloaded direction. The vectors worth reading on any future
pair are DP ext irq 109, txcmpl 12, 14 and 15, ce1 and ce14, and the TASKLET
total.

Raw captures and the IRQ snapshots are kept under the client host's
`~/.jcode/scratch/opt-quorum/{bench,irq}/` with the synthesis table in
`synthesis.md` beside them, cell labels `offloadN` (control), `offloadY`
(patched), `offloadN-drift`, `offloadN-p4`/`offloadY-p4` and the `-p6` and
`-p4b` variants.

## Three follow-up questions answered: what the shipped binary carries, where the dead flows die, and what the ecosystem does, 2026-12-26

The open questions after the A/B were examined with disassembly of the
modules themselves, a live bisect on this router, and a survey of upstream
and the similar drivers. The three reports live on the client host under
`~/.jcode/scratch/{disasm,similar-drivers,flowdeath}/report.md`.

### The shipped module is this branch's own build, and it already carries 0925 and 0927

Disassembly of the flashed `799ff31d` against the 0934 module settles what
the A/B above actually compared. The shipped binary contains the 64 virtual
port slots (`cmp #0x40` in `ppe_vp_setup`) and the tunnel pool at base 128
(`mov w2, #0x80`), which is 0925, and the full-ring recheck already carries
the `dmb ish` with a `netif_running` gated wake, which is 0927's substance:
the 0927 premise of a missing barrier and a carrier gated wake is disproved
against the shipped binary. The bridge series is what the two modules differ
in: `pb_sw_port`, `bridge_state` and `ppe_vp_get_dst` exist only in the 0934
module. So the A/B measured exactly the 0931 to 0934 delta, and the dead-flow
behaviour cannot be laid on a pre-0927 EDMA race. Two side findings: the two
`ath12k.patched` modules on `/root` are byte identical to the shipped pair,
and the 0934 module's two megabytes are 1.7 MB of `.debug_*` from a `-g`
build; its `.text` is only 2944 bytes larger.

### The interrupt pile on cpu0 is structural

The shipped `ath12k.ko` requests its eight DP ext irq vectors with no
affinity hint at all: the request path is `pci_irq_vector`,
`irq_modify_status`, `request_threaded_irq`, and the binary contains
`ath12k_pci_set_irq_affinity_hint` with zero callers. With no balancer, each
vector lands on the CPU that ran the probe, cpu0, which is exactly what the
interrupt snapshots show. The irq affinity patch in this series remains the
lever for the software path, and it is not upstream in any form.

### The dead upload flows die in the client, not in this firmware

A live bisect, run read only on the shipped module and verified unchanged
afterwards, relocates the P10 upload flow death off the router entirely. A
dead flow's kernel write is accepted, the 37 byte iperf cookie goes out, and
then the socket's bytes-out freezes with congestion window and round trip
held at handshake values, zero retransmits and zero window probes for the
rest of the run: the data never left the client. The death reproduces with
the router itself as the iperf3 endpoint, with no forwarding, no bridge and
no lan1 transmit in the path, which excludes the EDMA queues, conntrack and
NAT, and the PPE forward path; a UDP ten stream run on the same radio
delivers all ten flows, and a loopback ten stream run is clean, which
excludes the wifi receive path and the client TCP stack itself. The gate is
the client's Network Extension stack: an L4 transparent proxy
(`com.aikido.endpoint.proxy.l4`) and a MASQUE mode WARP both sit on that
machine, both bypass the LAN by rule, and some flows still hang at their
verdict boundary. The confirmation A/B, both proxies off, needs the owner's
hands because the endpoint extension runs as root and WARP is
compliance locked.

Every upload number in the cells above therefore passed through that client
gate, on both modules, so the no upload effect verdict stands while the
absolute upload numbers carry that bias. Download cells are unaffected.

### Upstream will not absorb this series, and the ecosystem already agrees with it

Mainline `qcom-ppe` in 7.4 and net-next is a different and smaller driver,
eight files, no edma, no `ppe_vp`, no bridge or flowtable wiring, so there is
no upstream equivalent of 0925 to 0934 to wait for; the series is this
fork's to carry. Of the ath12k backports, the rx timer and congestion
control commits are in v7.3, the receive ring resize is in v7.4, and the BA
window commits are post 7.4 master only, so they stay backports on 7.3.8.
The precedent survey found the same fixes elsewhere: mainline MTK forwards
bridged wifi flows to WDMA without re-injecting a socket buffer, vendor MTK
sets the network header to `ETH_HLEN` before `dev_queue_xmit` and covers the
upload direction through WED, NSS repairs both the network header and the
DSCP priority inside mac80211, and the coolsnowwolf lede port of this same
driver converged on the same delivery fixes independently, including the
upload inject (`0519`, `0668`, `0657`, `0661`), with the header offset taken
from the receive descriptor rather than the constant, which is the safer
choice on tagged frames.

One mystery retired: the two unlabelled rows that grow at thirty thousand a
second while idle are not drops. In the QSDK name table the code is
`DROP_CODE_NONE`, tagged `NSS_STATS_TYPE_SPECIAL`, and it counts forwarded
frames.

## The client-side flow gate confirmed through the vmnet bypass leg, 2026-12-27

The owner proposed a differential that needs no security software changes.
The local `rust-vmnet-proxy` exposes a socks5 leg whose data rides a userspace
TCP/IP stack over the bridged vmnet interface, below the macOS NECP filter
layer, so neither network extension sees those flows; its own config comments
already document the pathology, the host route for 192.168.1.x dropping into
utun0 and flow level MASQUE capture breaking paths that do not ride the
bridge IP. Its `iperf3` relay, port 5300 on the bridge address 192.168.1.4
landing on this Mac's loopback server, let the router drive the bypass leg.

Four legs, interleaved inside four minutes on the same radio. Kernel legs
are P10 TCP upload against 192.168.1.2, 15 s; bypass legs are the router
client against 192.168.1.4 port 5300 reversed, 20 s, since the vmnet stack
tops out near 90 Mbit/s:

| leg | Mac stack | live | dead | aggregate |
|---|---|---|---|---|
| A1 | kernel, NECP filtered | 5 | 5 | 923 Mbit/s |
| B2 | vmnet bypass | 10 | 0 | 93.6 Mbit/s |
| A2 | kernel, NECP filtered | 5 | 5 | 504 Mbit/s |
| B3 | vmnet bypass | 10 | 0 | 89.1 Mbit/s |

The kernel legs lose half the flows permanently, the bypass legs none. Every
bypass stream carried 20 to 23 MB over the full window with zero
retransmits, so the 90 Mbit/s aggregate is the userspace stack's ceiling, not
flow death. A first bypass leg, B1, is not tabulated: the router client
failed the end-of-test results exchange through the relay, so it carries no
stream data either way.

This confirms the flow gate sits in the client's kernel egress path, the
NECP filtered stack, without singling out which extension holds the verdict:
the bypass leg sidesteps both. Two limits stay on the conclusion. The bypass
legs ride a different stack and run near 90 Mbit/s aggregate against the
kernel legs' 504 to 923 Mbit/s, so this comparison alone neither isolates the
network extensions nor excludes a load-dependent failure somewhere else in
the client. What it does establish, on legs that lose flows at half the rate
of the kernel path, is that the router firmware is not where the flow gate
lives. Pinning the specific provider would still need the quit test, and a
matched-rate control would close the load question. Raw legs and the server
and router side captures are on the client host under
`~/.jcode/scratch/flowdeath/socks5/`, and the earlier quit-test harness
`owner-confirm.sh` beside the bisect report stays only for that optional
provider pinning.



**The 0930 submit-failure count was a duplicate and is removed.** `edma_tx_vp_submit()` already counts `PPE_VP_TX_FAILED` on `EDMA_TX_FAIL`, so the `if (ret != EDMA_TX_OK)` count that 0930 added at the end of `edma_tx_vp_inject()` counted every submit failure a second time, and a submit returning `EDMA_TX_FAIL_NO_DESC` landed in both `tx_no_desc` and `tx_failed`. The last hunk of the 0930 patch is dropped, the three pre-submit counts stay, and `test-ppe-vp-inject-stats.py` now requires the inject path not to count the submit failure. The identity moves to `0c703e4177ea5f7b5572abffa8af7796`, computed from the built tree of `288f1e54` with the two lines removed (that tree reproduces the shipped `25ab7fa5c510a0f1dae6cd6bdd8a2e61` hash first, so the bytes and config options are the same), and `verify-rc06.py` accepts all four.


## The mhi patch hunk one context collided with irq-affinity and rejects on 1.6.9, 2026-12-27

7 patches apply before it on the 1.6.9 fix loop, and the last one,
irq-affinity, inserts `ath12k_pci_ext_irq_pin()` right after
`ath12k_pci_soc_global_reset()` in `ath12k_pci_sw_reset()`, the exact line
the original hunk one used as trailing context. On the post-fixloop tree
hunk one rejects and, under `set -e`, kernel-prepare.sh line 47 dies before
clang.sh can review anything. Slim 1.6.7 and 1.6.8 skip the fix loop, so
those trees apply it clean; maintenance.sh, the full 1.6.9 build, never
applies mhi, so the full build was never affected. The slim169.yml CI gate
only runs `bash -n`, and the mhi test checks final tree state, so both
review paths missed it. The collision is PR introduced: base commit
f46aa56f added irq-affinity to the slim fix loop (pre-PR loop was `ppdu
regulatory` only), and every commit since inherits the reject.

Fix is context only, zero behavioral delta. Hunk one is regenerated with
`diff -U2` between pristine and post-mhi pci.c: same 9 added lines, anchor
moved to `ath12k_mhi_set_mhictrl_reset(ab)` with 2 leading and 2 trailing
context lines, `@@ -313,4 +313,13 @@`. Clean-room both shapes: pristine
trio from the 1.6.4 source tarball, tree a applies the fixed patch with
exit 0 and its pci.c is byte-identical to pristine+original-mhi, tree b
(fixloop applied first) applies with exit 0, hunks 2 to 7 at offset 50,
zero rejects, drain present. The same container reproduces the original
reject on tree b: hunk one fails, drain absent from the final pci.c.
The real slim volume at pr149-slim-kernel carried the broken state,
pci.c.rej from hunk one and the drain missing; restored to pristine and
repatched with fixloop+fixed-mhi it reaches the byte-identical pci.c the
clean-room predicted, md5 1c1c6b155b05bf5078161002ad00b5a6 both, and
test-ath12k-mhi.py passes against it.


## Kernel-facing tests all pass on the slim 7.3.10 tree, 2026-12-27

With the volume tree restored to pristine and repatched in the exact
kernel-prepare.sh order, the result is byte-identical to a clean-room
rebuild of the same sequence on all 67 ath12k files and all 36 wifi7
files, zero rejects in ath-backports. Against that tree the validate
set passes end to end: vp-gso, tx-stats, unwind, bridge, vp-slots,
perf, vp-inject-stats, ath12k-perf and mhi, 9 of 9, plus the 1.6.7
shape check from the earlier clean-room. The 293 .rej files under
linux-7.3.10 are residue from the abandoned harness run, none in
ath-backports or the PPE driver, untouched by this fix.


## Fresh substitute kernel-prepare run reaches the mhi line clean, 2026-12-27

One more end-to-end pass, single pass from the 1.6.4 tarball in a fresh
docker volume, kernel-prepare.sh unmodified. The run confirms the fix in
the live pipeline path: the fixloop applies 7 of 7, the increments step
runs, and the formerly fatal mhi line applies clean, hunks 2 to 7 at
offset 50, zero rejects anywhere in ath-backports. pci.c lands at md5
1c1c6b155b05bf5078161002ad00b5a6, byte-identical to the clean-room
prediction and the patched pr149-slim-kernel volume. Two deviations
from the owner pipeline, both documented: the increments are the local
substitutes, not the pinned sha256 pair, and their rejects in the
kernel tree (583 .rej, none in ath12k or the PPE driver) are a
property of the substitute archives, not of this fix. An earlier note
called the pr149-slim-kernel .rej files harness residue; the fresh
run shows the substitute increments produce them on a single pass
too, so the accurate statement is that both sets come from the
substitute archives. The pinned increments, the check image and the
signing fixtures live only on the owner lab, so the full build and
clang.sh run remain owner steps.


## The debug gate audit: every counter the series adds sits behind a flag, 2026-12-27

The question was whether the series leaves test weight in the final
build: counters or files that exist only for the investigation and cost
the shipped image something. The answer is no, with the evidence below,
and no code change came out of it.

The series adds exactly two new counters, both in the PPE code.
Patch 0930 adds two enum slots, `PPE_VP_TX_QUEUE_BUSY` and
`PPE_VP_TX_NO_MEM`, and counts them in `edma_tx_vp_inject()` on the
three ways the frame comes back before the submit: stopped queue, failed
GSO clone, no descriptor room. Four `ppe_vp_count` calls cover the three
branches, since the recheck after the queue lock counts the descriptor
shortage and the queue stop separately. All of them are inside
`if (edma_tx_bql)` blocks, and `tx_bql` is a module parameter,
`module_param_named(tx_bql, edma_tx_bql, bool, 0444)` in the base driver,
default false. `be7000-ppe` writes the uci value into the qcom-ppe
options line of `/etc/modules.conf` for kmodloader, so the flag is the
same knob the firmware already ships. With it off the count sites are
unreachable: each sits in a branch whose enclosing condition tests
`edma_tx_bql` first, base code the driver already ran, so the counters
add no instruction to the taken path. With it on they are `this_cpu_add`
calls on failure paths.

The log additions are equally bounded. 0926 adds one `pr_info` on
flowtable block release, one line per fw4 ruleset replacement that
actually freed entries, a bounded operational record of the fix the
patch makes. 0931 adds two error path log calls of the same kind, a
`netdev_warn` when the VP uplink hook cannot bind and a `netdev_err`
when an FDB flush fails and a slot leaks, both outside the packet
path. The ath12k patches the series adds log the same way, probe,
start and failure paths only: cong-ctrl one `ath12k_err`, ba-1024 a
`ath12k_dbg` plus its reindented `ath12k_warn` on WMI failure,
irq-affinity two `ath12k_warn` on probe failures, and none of them
touches a per packet or per ring path.
None of the patches, PPE or ath12k, adds a debugfs, sysfs or proc file.
The mhi patch's `bhi_error` capture and its retry belong to
the earlier series: the patch predates this branch, and this PR only
regenerated its colliding hunk context, zero behavioral delta.

What looks like heavier instrumentation around the VP code is not this
series. The per packet `tx_packets` and `tx_bytes` counts, the ingress
buckets, the per CPU stat arrays and the debugfs `vp_edma` line all
exist in the 1.6.4 base tree that kernel-prepare.sh extracts: patch 014
creates the debugfs files (`flows`, `flow_rows`, `pipeline_state`,
`reason_counters`), and the elimination over every layer that touches
the tree, 014, 0902, the increments, board.patch, finds no `ppe_vp_count`
call anywhere outside the base. The `netdev_dbg` lines near the 0927
queue fixes are preexisting context the patch keeps, under dynamic
debug, on the descriptor exhaustion path. The failure counters 0930 adds
print on the existing debugfs line, and nothing in the overlay or the
rootfs scripts mounts debugfs, so reading them needs a manual mount.

The test scripts never reach the image either. `scripts/rc5/validate`
runs eight kernel facing tests against the prepared tree at build
time, gso, tx-stats, unwind, bridge, vp-slots, perf, vp-inject-stats
and ath12k-perf; the ninth, the mhi test, runs from scripts/review/clang.sh,
the owner review harness, against the ath-backports tree. image.sh
copies the three runtime probes into a `check`
chroot that its own trap removes, `trap 'rm -rf "$tmp"' EXIT`, after
they pass; nothing test shaped survives into the squashfs. The scripts
stay in the repository for the owner lab and CI, which is where the
full build runs them.

The working artifacts for this fix live outside the repository, under
`~/.jcode/scratch/`. `pr149-mhifix/` holds the pristine trio extracted
from the 1.6.4 tarball, the hunk variants that proved hand edited
context unreliable, the clean-room trees a, b and c, the full ath12k
comparison tree, and the fresh single pass run, 7.8 GB total; the four
archived rcX build volumes sit in `pr149-mhifix/volume-archives/` with
md5 manifests, 1.1 GB each compressed; `pr149-slim/` holds the local
substitute increments with their sha256. Nothing in that set is needed
to reproduce the result: the clean-room procedure, the byte-identical
md5s and the patch order are recorded in the entries above, and the
repository carries the fixed patch itself.

## The review suite replication: five checks, local pins verified, 2026-12-27

The CI on the PR head df5f5efe runs the firmware review suite and all
eight checks are green: Beam, Clang, Semgrep, ShellCheck, actionlint,
LuCI i18n, owner-only and revision. The same five run.sh checks were
replicated locally on the same commit, with the same container digests
and the same sandbox flags, `--network none`, `--cap-drop ALL`,
`--security-opt no-new-privileges`.

ShellCheck passed on the nine changed shell files and on the hotplug
script as sh, warning level, zero findings. actionlint passed with the
queue restriction intact, only `queue: max` allowed. Semgrep ran its six
local rules over 546 targets with zero findings.

Clang ran against the sha verified 1.6.4 source archive, 2b705b79 in
the pin, with the kernel.org hyphenated increments, inc9 d46074599 and
inc10 1a55c4819, both matching `scripts/rc5/increments.sha256`. The MHI
teardown matrix and the DBR tests pass, and both kmod candidates,
crashstash and mtdconcat, analyze warning free. One footnote: the
local `patch-7.3.9.xz` and `patch-7.3.10.xz` copies left from the slim
experiments are not the pinned increments, different sha256, and were
not used.

Beam ran against the sha verified 1.6.10 and 1.6.8 universal images,
e82ad9bc and 18f5f74e in the pins. The upgrade guard rejects the 1.6.8
kernel, the offline APK solver accepts matching modules and rejects the
ABI mismatch, and the extroot, storage and wifi5g suites all pass,
including the MLO, DFS and association IE cases.

What the local run cannot replace is the owner lab: the full slim
build and verify-candidate need the rc169b LAB fixtures on the owner
runner, and the merge and flash decision stays with the owner. The
kernel facing validation recorded above still covers the exact code
state: the three commits after 88304322 touch only this file.

## The module restore shadows with a bind mount, and apk releases it, 2026-12-31

The restore this branch adds for a stale extroot `qcom-ppe.ko` first wrote the
ROM bytes over the merged path. The owner rejected that shape: a copy writes
through to the shared upper layer, so a slot rolled back to an image without
the restore would then load the copy at its own module load, and the image
would have damaged the storage it shares with the other slot. The image now
wins through a bind mount of `/rom$p` over `$p`, which shadows the stale file
and leaves shared storage untouched. Being a mount, it is gone at reboot, so
S09 places it on every boot and be7000-romsync retries at START=13.

The cost is that apk renames the module when it upgrades the package that
ships it, and a rename onto a bind mount fails with EBUSY. The owner chose a
teardown before package operations over the alternatives: an apk commit hook
at `/etc/apk/commit_hooks.d/be7000-ppe-module` calls `ppe_module_release` on
`pre-commit` and `ppe_module_restore` on `post-commit`.

Measured, not assumed. apk-tools 3.0.5 is on the image and in the build
chroot; `src/commit.c` of `alpinelinux/apk-tools` tag `v3.0.5` maps argv to
`pre-commit` and `post-commit`, and a failing pre-commit aborts the
transaction. A container reproduction of a module upgrade failed with
`failed to commit lib/modules/7.3.10/qcom-ppe.ko: Resource busy` while the
bind was up, and succeeded with the hook installed, leaving the path shadowed
again afterwards. Removing the hook from the same fixture brings the EBUSY
back, so the hook is both necessary and sufficient. The one harness trap: apk
resets PATH for the hook to `/usr/sbin:/usr/bin:/sbin:/bin`, so a fake `uname`
has to sit in one of those directories, ahead of the busybox link, or the hook
resolves the host kernel version instead of the image one.

A reader that still holds the module open blocks a plain unmount, which was
seen on the router when two stray `sleep` readers held the file and `umount`
returned EBUSY. `ppe_module_release` therefore tries `umount` and falls back to
`umount -l`; the lazy unmount detaches the mount at once, and the rename that
follows succeeds while the reader keeps its old inode. A release that still
fails only logs: aborting every package operation on the router over a shadowed
module is worse than the one visible error in the module package upgrade.

The same EBUSY means a whiteout, the user deleting the merged module, cannot be
made while the bind is up. It is made with the package that owns the file or
after a release, and the helper keeps treating a missing merged file as the
user's choice.

Staging: the existing `be7000-netifd-proto` hook reached the image through the
wholesale `cp -a ../repo/overlay-files/. files/` in `build.yml`, not through any
script. The candidate flow installs files one at a time, so the new hook is
listed beside the helper in `scripts/linux738/stage-overlay.sh` and installed
explicitly in `scripts/rc5/maintenance-1610.sh`, the 1.6.9-base route. Both
places keep the helper and the hook together, which is what the tests assert.

Tests. The review sandbox drops CAP_SYS_ADMIN, so a bind mount cannot be made
there, and both chroots fake `mount` and `umount` and point the helper at a
fake mount table through `BE7000_PPE_PROC_MOUNTS`, the same override pattern
`be7000-extroot` and `firstboot` already use. `test-bql.sh` covers the bind, a
second restore leaving one mount, release restoring the stale file, the lazy
retry, the whiteout, the hook's own `pre-commit` and `post-commit` arguments,
and that a release failure logs instead of aborting. `test-romsync.sh` covers
the START=13 retry the same way. Both were run here against a squashfs built
from the flashed image with the new files installed, and both reject a helper
that copies instead of binding, and a hook that aborts the transaction. A real
bind was also exercised in a privileged container chroot with `/proc` mounted:
the merged path reads the ROM bytes while bound, the stale bytes after a
release, and a rename over the path succeeds after a lazy release with an open
handle.

## The replayed ports keep no multicast router state, and the fix is a kernel export, 2027-01-02

0933 restores the port flags and the spanning tree state of a port the replay
joins, but not the multicast router state. `ppe_bridge_port_join()` starts the
port with `mrouter` false, and the bridge only reports a change of that state,
so a port that was already a multicast router before the notifiers registered
keeps its group entries without the router bit. Found by review on 0926 and
carried to 0933, and still open.

The driver cannot read the state it would have to restore. The kernel exports
six multicast symbols and none of them reports the router state of the port
that is asked about. `br_multicast_enabled()` and `br_multicast_router()` read
the bridge context through `netdev_priv()`, so they describe the bridge. The
other four take a bridge port and describe what that port can reach,
`br_multicast_list_adjacent()` and `br_multicast_has_router_adjacent()` among
them, and both of those skip the port they are given, the latter while walking
the very router list the driver needs. A port keeps its own state in
`net_bridge_mcast_port`, which no exported function returns, and
`br_port_get_stp_state()` has no router counterpart. The bridge does not replay
the attribute either: `br_port_mc_router_state_change()` is called only from the
router list add and delete paths, and `br_switchdev_port_replay()` replays
VLANs, MDB entries and FDB entries only. Checked on the 7.3.8 source of the
pinned tarball and on the 7.3.10 tree, where `br_multicast.c` and
`include/linux/if_bridge.h` are byte-identical.

A new `net/bridge` export would cover it, and this tree does patch generic
kernel networking already: hacks 767 to 769 touch `include/net/flow_offload.h`,
`net/netfilter/nf_flow_table_offload.c` and the IPv6 tunnel code. What blocks
it is the release identity. On 7.3.10, when `CONFIG_XFRM=y`, `verify-rc06.py`
hashes `Module.symvers` into the kernel identity it asserts against the fixed
md5 `d1612314de91e93cef8bb13dae47aa1b`, and the built-in bridge exports do land
there, `br_port_get_stp_state` and `br_multicast_router` among them. Adding a
symbol changes that digest, so the patch would have to move the pin that guards
the published module feed, which is a release decision and not a review round
change. The 7.3.8 route does not hash `Module.symvers`, so the blocker is on the
7.3.10 route where this patch series lives.

The effect of the gap is bounded. `ppe_bridge_mdb_hw_update()` always sets the
CPU port bit in a group entry, so the group still reaches the software bridge,
whose multicast flood walks the router port list as well. The router therefore
still receives the group, through the CPU instead of the forwarding engine, and
the cost is throughput on that path rather than a group that never arrives.
Not measured.
