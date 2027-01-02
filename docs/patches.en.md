# Patches

[Русская версия](patches.md) · [中文](patches.zh.md)

**1.6.12 Slim** · [Beam Home on your phone](beam-home.en.md)

Linux 7.3.10, Wi-Fi backports 7.2, ath12k r12 and PPE r7. The kernel includes XFRM. IPsec modules are available separately for the matching kernel ABI. Beam WRT uses Xiaomi board data on both bands and retains per-device calibration. You can try the previous Beam WRT data for each band. The 2.4 GHz trial requires a reboot. If you do not confirm the trial in time, the previous selection is restored.

r12 retains queue handling fixes for band transitions. Measurements on one access point do not establish throughput through a second mesh node. [ath12k r12](benchmarks.en.md#ath12k-r12)

## 1.6.8 source archive

Beam WRT 1.6.8 for Xiaomi BE7000 RC06 uses Linux 7.3.8 and Wi-Fi backports 7.2. [Release notes](release-notes/v1.6.8.md#english)

The [repository](../patches) tracks the port and OpenWrt patches. To inspect the code shipped in 1.6.8, use [beam-wrt-v1.6.8-linux7.3.8-source.tar.zst](https://github.com/timofey-maykov/be7000-openwrt/releases/download/v1.6.8/beam-wrt-v1.6.8-linux7.3.8-source.tar.zst). It includes the prepared `linux-7.3.8/` and `ath-backports/` trees. Do not reapply the patches from `replay/` to these trees. [Build notes](building.en.md)

## Wi-Fi offload

The PPE changes in this section, 0925 to 0934 and the fw4 device resolution, belong to the `candidate169` build profile, the unreleased 1.6.9-rc1 branch image of this PR; the released profiles, including 1.6.11 Slim, reproduce their pinned trees without the offload series. Hardware offload of routed flows now includes the Wi-Fi access points. [0925](../patches/linux738/0925-net-qcom-ppe-wifi-vp-slots.patch) raises the number of PPE virtual ports for wireless devices from 8 to 64 and moves the tunnel pool above it, from base 72 to 128 with 128 ids instead of 184, still one per tunnel. A wireless device that is a flow endpoint takes one VP slot, and a fully used configuration with split 5 GHz and MLO can present 48 offloadable netdevs, because both drivers cap a radio at 16+1 vdevs.

[The firewall4 patch](../scripts/linux738/fw4-wifi-offload.patch) ports the upstream device resolution into the image's fw4 (firewall4 2025.03.17~b6e51575-r2). The flowtable device list now also contains the wireless interfaces of the zone networks by name, the name prefix hostapd uses for the port of a 4-address station, the station VLAN names from vlan_file, the layer 3 device of a zone network and the absent ports of a bridge by name, whose hooks bind when the device registers. Names a listed prefix covers are dropped, the kernel refuses such a list.

Before, no flow entering or leaving an access point was offloaded. fw4 built the device list from the zone physical devices only, netifd creates a wireless interface after the ruleset was written when its radio comes up late, and hostapd creates a BSS only after the DFS channel check. The access point was missing from the list and nft_dev_path_info refused every flow through it. The [fw4 test](../scripts/linux738/test-fw4-offload.sh) runs the image's own fw4.uc through ten scenarios, the [VP slot test](../scripts/linux738/test-ppe-vp-slots.py) checks the kernel table bounds.

On a new install hardware offload of routed flows is on by default: the packaged candidate169 image, `openwrt-qualcommbe-ipq95xx-xiaomi_be7000-squashfs-sysupgrade-candidate169.bin` on Linux 7.3.10, ships an [/etc/config/firewall](../overlay-files/etc/config/firewall) with both options set. An upgrade restores the user's saved config on top of the image, so an existing choice, whether off, software or hardware, is kept. Flows the PPE does not take stay in software offload on the CPU. It can still be switched under Network, Hardware offload, or with `/usr/libexec/be7000-ppe nat on`. LAN port bridging in the PPE is a separate setting, off by default, and applies after a reboot; the wireless bridge path below exists only in builds that carry 0931 to 0934. The historical 7.3.8 test build, `BUILD=linux7.3.8-59390254d397`, is older than that series: it has the firewall config and the routed offload, not the wireless bridge path.

Three PPE driver fixes close failures seen on this hardware. [0926](../patches/linux738/0926-net-qcom-ppe-flush-flows-on-block-release.patch) flushes a flowtable block's flows when its last callback releases. Replacing a ruleset unregisters the flowtable hooks first, so the core's destroy commands found no callback and left every hardware entry programmed, filling the table after a few fw4 reloads. [0927](../patches/linux738/0927-net-qcom-ppe-edma-close-tx-queue-stop-wake-races.patch) closes the EDMA transmit queue stop and wake races: the recheck of a full ring now orders against the completion with `mb()`, a completion wakes the queue regardless of carrier, and open and close act on every queue. A queue could stay stopped for good before, and the driver has no transmit timeout. [0928](../patches/linux738/0928-net-qcom-ppe-keep-uplink-vlan-tag.patch) keeps the classified C-tag towards the CPU port on a routed VLAN uplink, so PPPoE over VLAN can finish LCP, and leaves the egress frame limit room for the tag, which was exactly MTU plus header and dropped full-size frames. The [test](../scripts/linux738/test-ppe-perf.py) checks the patched kernel source.

Bridged Wi-Fi offloads too now, in four patches. [0931](../patches/linux738/0931-net-qcom-ppe-bridge-offload-to-wifi-vp.patch) gives each software port of an offloaded bridge a PPE virtual port and points the station FDB entries at it instead of the CPU port, so the hardware carries the frame to the client. [0932](../patches/linux738/0932-net-qcom-ppe-publish-bridge-before-notifiers.patch) publishes the bridge state before its notifiers are registered, so a port that joins a bridge does not miss the event. [0933](../patches/linux738/0933-net-qcom-ppe-join-ports-already-in-bridge.patch) walks the PPE ports once at probe and joins the ones already in a bridge: netifd enslaves lan1 and lan2 to br-lan before the notifiers are registered, and those events were lost. Without 0933 the ports sat outside the VSI, every frame took the invalid-VSI punt path, and the L2 tables stayed empty. [0934](../patches/linux738/0934-net-qcom-ppe-set-network-header-on-delivered-frames.patch) sets the network header on delivered frames: the transmit classifier reads the DSCP through it to pick the hardware queue, and without it one flow spread over four queues and lost two thirds of its rate.

It offloads, and the CPU difference it was measured with is real but small, about 1.5 busy points of a four-core router across the two builds of the paired runs, so the saving is not attributable to offload alone. In a 45 s bridged download the L2 table made 1,039,452 lookups against 1,039,042 virtual port deliveries, 0.04 percent apart, and the hardware learned the station MAC. The rate matched A/B has not closed yet: the offload phases cost 9.70 and 8.93 ms per MB at 279 and 298 Mbps, the one control sample 7.15 at 460 Mbps. The rate gap explains only a small part of that difference: measured from the per-second rows of every phase here, cost per MB barely depends on rate, r = -0.10 pooled over fourteen phases, so the rate covers about a fifth of the gap at most. Download throughput is settled: before the network header fix one flow spread over four hardware queues and the paired runs moved 1.2 to 2 times faster with the offload off, but with the full series the download cells agree on the mean, 862.0 Mbps against 865.8, and CPU busy runs about 1.5 points lower; that paired comparison ran on different builds, images 1.6.9 and 1.6.10, so it settles the download direction across those builds, not a same-image A/B. Restricted to the overlapping rate band the offload phase is not cheaper, and the sample count there is too thin to claim a loss. A later comparison on the same image reported lower upload with bridge offload on, 90.1 Mbit/s against 408, but both upload medians were measured over an unvalidated relay path, so neither is a router measurement and the cause of the difference is unresolved, see the [benchmarks page](benchmarks.en.md). That comparison settles nothing about upload, and a controlled rerun has not been done. What is settled is the direction: the software bridge decision the offload removes is a small part of the receive softirq, and the ath12k transmit and the EDMA ring stay in the path either way. So 0931 ships as L2 groundwork, with download throughput parity settled and the CPU saving recorded but small, not as a performance change. The [notes](../scripts/linux738/OFFLOAD-NOTES.md) record this and the other attempts: page_mode=1 is 22 to 38 percent worse, the AQL scheduler costs 28 Mbps of rate and saves no CPU, the EDMA mitigation packet count at 64 changes nothing, and the edma_rx_napi_budget and mitigation timer parameters do not reach the hardware at all.

Four ath12k patches from upstream Qualcomm submissions raise Wi-Fi throughput and reduce latency. [RX timer](../scripts/linux738/ath12k-rx-timer.patch) services the receive rings after 200 us instead of 500, which the larger value deferred under sparse traffic. [RXDMA ring](../scripts/linux738/ath12k-rxdma-ring.patch) doubles the receive buffer ring from 4096 to 8192 entries, about 9 to 10 MiB of memory, within the limit the hal declares for this radio. [Congestion control](../scripts/linux738/ath12k-cong-ctrl.patch) sets the firmware MSDU limit to the TX descriptor count, which lifts the drop threshold under many clients. [BA buffer](../scripts/linux738/ath12k-ba-1024.patch) configures the block ack buffer whenever HE is enabled and extends it to 1024 MPDUs on EHT links, 256 otherwise. Qualcomm tested all four on this radio. The [test](../scripts/linux738/test-ath12k-perf.sh) checks the patched tree.

These apply to `ath-backports` only. Both builds compile that tree and pack `ath12k.ko` and `ath12k_wifi7.ko` into a newly signed `kmod-ath12k`, so these four reach the installed module as well. The Slim build signs it into its own module feed; the legacy 7.3.8 rc builds mint `kmod-ath12k-7.3.8.7.2-r9` into the image root from the private staging key, leaving the published feed untouched.

## 1.6.8 · RC06

**SSH and package builds.** The image includes signed Dropbear 2026.95-r2 with the SSH restart fix. Building the collectd temperature module only pulls iptables libraries when the iptables plugin is enabled. Build logs now include the first errors.

**Extroot and USB.** Boot waits longer for connected USB storage and preserves the configured UUID if the drive is late. Known older stock store files on extroot no longer shadow the new image. The startup script checks hashes and preserves files on disk and custom endpoints.

[collectd](../patches/feeds/packages/0004-collectd-conditional-iptables.patch) · [USB](../overlay-files/lib/preinit/79_be7000_extroot_seed) · [beam-store-sync](../overlay-files/etc/init.d/beam-store-sync) · [Dropbear](dropbear.md)

## 1.6.7 · RC06

[0924](../patches/linux738/0924-esmt-qpic-readid.patch) · [DTB / ABI](../scripts/linux738/verify-rc06.py)

- **Boot on ESMT.** Linux now matches the four bytes QPIC returns for F50D1G41LB, including the manufacturer ID. ECC4 and the partition layout are unchanged.
- **CPU power.** Restored the S1 supply for all four cores and kept schedutil. The output now has a distinct name, `mp5496-s1`, so Linux cannot match it to its own input. The voltage table is unchanged.
- **USB migration.** Copy settings from the active mount, including `/rom/overlay`. Check the copy before switching, preserve the old fstab on failure and limit reboot retries to two.

[Wi-Fi 5 GHz](../scripts/linux738/beam-wifi5g.patch) · [QWRT 111 MiB](../scripts/linux738/qwrt111.patch) · [MTD / UBI](../overlay-files/lib/functions/be7000-layout.sh)

- **5 GHz.** Retain settings across mode changes, show channel and power per MLO link and recover from failed radio startup.
- **Add-ons.** Refresh indexes in the background, detect installed Hybrid Failover and roamd and repair missing LuCI panels.
- **Extroot.** Retry theme, filesystem module and Hybrid Failover DNS recovery after interrupted upgrades.

## 1.6.5 · BQL

**Ethernet BQL is on by default.** It limits the bytes queued for transmission and can reduce latency under load. Open **Network → Hardware offload → Ethernet queue (BQL)** in LuCI to see the current state and change the setting for the next boot. You can undo a pending change before rebooting. Hardware NAT and LAN bridging have separate controls.

The [PPE helper](../overlay-files/usr/libexec/be7000-ppe) sets `tx_bql` before loading the PPE r7 driver. The [BQL test](../scripts/linux738/test-bql.sh) runs during the build. The [OpenVPN patch](../patches/feeds/packages/0003-openvpn-netifd-dco.patch) applies to the optional feed packages.

## 1.6.4 · PPE

The [PPE driver](../scripts/linux738/edma-bql.patch) now releases the extra reference when `skb_segment_list()` returns the input packet. The [regression test](../scripts/linux738/test-ppe-vp-gso.py) covers both BQL modes and software fallback.

## 1.6.3 · extroot

The updater now replaces a stale copy on USB. Compatible local LuCI themes stay registered in APK when the kernel ABI changes. Linux 7.3.8 and the signed module feed are unchanged from 1.6.2.

## 1.6.2 · Ethernet and Wi-Fi

- [0922](../patches/linux738/0922-net-qcom-ppe-sample-tx-errors.patch) Avoids false TX error spikes when two live port counters change between reads.
- [0923](../patches/linux738/0923-net-qcom-ppe-stable-tx-queue.patch) Uses socket queue caching and flow hashing for EDMA. Previously, switching CPU cores could send one TCP stream through different rings and reorder packets.
- [BQL](../scripts/linux738/edma-bql.patch) Accounts for bytes per Ethernet TX ring. Off by default. For testing, load `qcom-ppe` with `tx_bql=1`.
- [AQL](../scripts/linux738/ath12k-aql.patch) On 5 GHz ath12k tracks estimated airtime per client and releases it on completion or drop.

## QCA8084 clock checks during boot

In 1.6.1, patch [0921](../patches/0921-clk-qcom-qca8k-keep-mdio-out-of-enable-lock.patch) fixes `scheduling while atomic` during boot. When the kernel checked unused clocks, the QCA8084 driver read registers over MDIO under a spinlock. The driver now checks RX and TX clocks for all five ports in `.is_prepared`, where it can wait for MDIO transactions to complete.

The BE7000 logged two such warnings during boot on 1.6.0, none during the 1.6.1 trial boot and two again after returning to the original slot. This test did not establish a link to random reboots.

## Additional patches in the 1.6.1 archive

The root of `replay/` contains copies of all 16 patches from the root of `patches/`. The table lists the remaining patches in the archive. The watchdog series reuses numbers from the kernel series, so use the full path.

| Archive path | Change |
|---|---|
| `replay/0919-net-qcom-ppe-track-tx-dma-mappings.patch` | EDMA records each TX fragment’s DMA address and length in the ring for NAPI completion and error cleanup. |
| `replay/0920-net-qcom-ppe-avoid-edma-macro-shadowing.patch` | RX and TX descriptor macros no longer shadow their arguments with local variables. |
| `profiles/be7000-pcie2-port.patch` | Places QCN9274 under the correct PCIe node so ath12k sees `board_id = 0x02` and the reserved 5 GHz memory. |
| `replay/316.patch` | ath12k allocates callback state before submitting a REO command and registers it under the same lock. |
| `replay/317.patch` | After a failed REO flush, ath12k keeps the RX queue mapped for DMA until datapath teardown. |
| `replay/318.patch` | ath12k flushes the REO queue extension segments before releasing the queue. |
| `replay/319-wifi-ath12k-fix-truncated-tx-buffer-dma-address.patch` | ath12k preserves the upper bits of the buffer DMA address in the TX descriptor. |
| `replay/403-wifi-ath12k-match-tx-completions-to-station-lifetime.patch` | ath12k matches EAPOL TX completions to the original station instance even after peer ID reuse. |
| `replay/404-wifi-ath12k-fix-eapol-descriptor-and-snap-rx.patch` | ath12k sends received SNAP EAPOL frames to the control port. The TX address fix is in 319. |
| `replay/awg-patches/001-wireguard-noise-reject-response-after-intermediate-initiation.patch` | AmneziaWG rejects a stale response after a new handshake initiation. |
| `replay/awg-patches/002-wireguard-send-append-trailer-after-expanding-head.patch` | AmneziaWG appends the trailer after expanding the packet headroom. |
| `replay/watchdog/0908-watchdog-qcom-add-early-boot-opt-in.patch` | Allows the DTS to opt into early watchdog startup. |
| `replay/watchdog/0909-dt-bindings-watchdog-qcom-trial-bark-dump.patch` | Documents the pretimeout dump interval in the device tree binding. |
| `replay/watchdog/0910-watchdog-qcom-dump-on-trial-bark.patch` | Dumps diagnostics on the trial watchdog pretimeout. |
| `replay/watchdog/0911-watchdog-qcom-enforce-trial-deadline.patch` | Enforces the trial boot deadline before handoff. |
| `replay/watchdog/0912-watchdog-qcom-active-trial-cutoff.patch` | Uses an active timer to enforce the trial deadline. |
| `replay/watchdog/0913-watchdog-qcom-expired-stop-and-late-timer.patch` | Handles stop requests after expiry and late timer callbacks. |
| `replay/watchdog/0914-watchdog-qcom-cancel-trial-timers-on-detach.patch` | Cancels trial timers when the driver detaches. |

### Layouts, extroot and crash logs

The same `sysupgrade.bin` supports the stock two-slot layout and single-slot QWRT. Trial boot rollback requires two slots. Use Factory UBI only for the first installation on the stock layout. [Installation and upgrades](qwrt-install.md)

The archive includes `replay/watchdog/watchdog-normal.py` to let QWRT switch the watchdog to normal operation.

After an upgrade, [the extroot preinit script](../overlay-files/lib/preinit/79_be7000_extroot_seed) restores storage settings from the backup before `mount_root`. If the drive is unavailable, the backup stays in internal storage.

The DTS reserves RAM for crashstash. After a warm reboot, run `be7000-last-crash` to read the saved log. A power cut can erase it. Uploading the full log requires a separate opt-in in LuCI. [Crash reports](crash-reports.md)

## Why the first patches were needed

The image from the port would not start on my board. The LED blinks white rapidly, there is no network and no Wi-Fi, and after seven power cycles the bootloader goes back to stock. In the port's discussion thread I am not the only one describing this, and it usually gets blamed on board revisions. The UART on the board is 1.8 V and I had no adapter for it, so I looked for the cause in logs that the firmware itself writes to flash. How that was done is in [debugging.en.md](debugging.en.md).

It turned out that startup is broken by three bugs that feed into each other.

1. **The QCA8084 PHY driver**, right after configuration, waits 100 ms for the BaseR link and returns an error if it fails. But the link depends on a signal sent by the SoC, and the SoC only starts sending it once the port is opened. If the bootloader managed to configure the SerDes, the check passes. On mine it did not, the log had `BaseR link failed!` and `PPE port 1 failed to connect phylink`. Patch 0901 turns the error into a warning.
2. **qcom-ppe**, after that error, tears itself down and calls `napi_disable()` on a NAPI that is already disabled. Such a call never returns. `insmod` hangs, and since modules are loaded by `S10boot`, nothing after that starts at all. No network, no SSH, no Wi-Fi. Patch 0900.
3. **In the same place, in the port cleanup**, once the hang is removed, the index `i` goes negative and the code reads memory before the start of the array. The result is an oops. Patch 0902.

The last two patches fix real driver bugs and do not depend on the board, they are worth sending upstream. The first one is a workaround, the proper fix would be to configure the SoC's SerDes before attaching the PHY.

## Kernel patches in the repository

Older lists include 0904. The OpenWrt base already fixed the EDMA RX DMA direction, so [6cf0665](https://github.com/timofey-maykov/be7000-openwrt/commit/6cf0665176b45fe308ec21bdcc20174fd1469d7b) removed the duplicate.

| Patch `patches/` | Change |
|---|---|
| [0900](../patches/0900-net-qcom-ppe-fix-napi-disable-hang.patch) | qcom-ppe: do not disable NAPI a second time when tearing down the rings, otherwise insmod hangs forever holding RTNL |
| [0901](../patches/0901-net-phy-qca8084-baser-wait-non-fatal.patch) | QCA8084: missing BaseR when attaching the PHY is no longer an error but a warning |
| [0902](../patches/0902-net-qcom-ppe-fix-port-unwind.patch) | qcom-ppe: the index does not go negative when rolling back the port setup |
| [0903](../patches/0903-net-phy-qca8084-redo-xpcs-setup-after-baser-lock.patch) | QCA8084: if BaseR did not lock when attaching, redo the XPCS setup on the first link up |
| [0905](../patches/0905-net-qcom-ppe-edma-rx-no-stale-next-skb.patch) | qcom-ppe: EDMA receive takes the next buffer on every round, before, after a dropped frame the loop took one already freed |
| [0906](../patches/0906-net-qcom-ppe-write-whole-table-rows.patch) | qcom-ppe: rows of multi-word PPE tables are written whole, the hardware loses a single-word write |
| [0907](../patches/0907-net-qcom-ppe-bridge-offload-opt-in.patch) | qcom-ppe: bridging the ports in the PPE is enabled by the module parameter bridge_offload, off by default |
| [0908](../patches/0908-spi-qpic-snand-vendor-ecc-strength.patch) | spi-qpic-snand: the ECC strength comes from the flash model, from the same table as in stock (GigaDevice GD5F1GQ5REYIG 8 bits, ESMT F50D1G41LB 4 bits and 15 more parts), not from the DTS. On newer boards with the ESMT part the firmware did not boot at all before |
| [0909](../patches/0909-spi-qpic-snand-no-stale-ecc-context.patch) | SPI NAND sets the ECC context before the first page access and clears the reference on detach. |
| [0910](../patches/0910-net-phy-qca8084-eee-default-off.patch) | QCA8084: EEE is no longer advertised by default. With some link partners (Eltex and Huawei ISP ONTs at 1 Gbit/s) EEE causes a storm of rx CRC errors, UDP loss and link flaps, and the SoC MAC cannot signal LPI anyway. It can be turned back on with ethtool --set-eee |
| [0912](../patches/0912-net-qcom-ppe-program-flow-pmtu.patch) | PPE programs the IP MTU per flow, using the actual PPPoE interface MTU for PPPoE traffic. |
| [0913](../patches/0913-net-qcom-ppe-count-vp-uplink-path.patch) | Counts Wi-Fi uplink packets reaching the virtual port and EDMA. |
| [0914](../patches/0914-net-qcom-ppe-inject-from-nft-flowtable.patch) | Passes eligible Wi-Fi packets from the nft flowtable to EDMA. |
| [0915](../patches/0915-net-qcom-ppe-report-vp-hardware-ingress.patch) | Reports hardware ingress on the virtual port and the counter read result in `counter_read`. |
| [0916](../patches/0916-net-qcom-ppe-deliver-foreign-fdb-events.patch) | Delivers bridge FDB events to PPE when a client moves from LAN to Wi-Fi. |
| [0921](../patches/0921-clk-qcom-qca8k-keep-mdio-out-of-enable-lock.patch) | Moves QCA8084 clock reads over MDIO to `.is_prepared`. |

## OpenWrt tree changes

The kravasuper port applies to [OpenWrt base](../patches/port/BASE) `d958caf`. The CI path `target/linux/qualcommbe/patches-6.18` belongs to the earlier kernel.

| `patches/port/` | Change |
|---|---|
| [0001](../patches/port/0001-qualcommbe-add-Xiaomi-BE7000-support.patch), [0002](../patches/port/0002-qualcommbe-update-Xiaomi-BE7000-support.patch), [0003](../patches/port/0003-qualcommbe-update-Xiaomi-BE7000-support.patch) | Initial Xiaomi BE7000 port for qualcommbe and two updates. |
| [0004](../patches/port/0004-mac80211-drop-ath11k-951-and-ath12k-307-both-are-in-.patch) | Drops duplicate ath11k 951 and ath12k 307 patches from mac80211. |
| [0005](../patches/port/0005-mac80211-ath11k-950-no-max_tx_ring-in-backports-7.2.patch) | Adapts ath11k 950 to backports 7.2 without `max_tx_ring`. |

| Patch `patches/tree/` | Change |
|---|---|
| [001](../patches/tree/001-dts-be7000.patch) | BE7000 DTS: switching of the 5 GHz RF path (TLMM6 and TLMM7) as on stock, without it 5 GHz reception is weak; kernel parameters for mtdoops and the settings volume |
| [002](../patches/tree/002-image-be7000.patch) | device profile: kmod-ath11k-ahb, without it the built-in 2.4 GHz radio is left without a driver |
| [003](../patches/tree/003-sysupgrade-slot.patch) | Original sysupgrade change for writing to the running slot. [Upgrades on both layouts](qwrt-install.md) |
| [004](../patches/tree/004-kernel-config-mtdoops.patch) | mtdoops in the kernel config |
| [005](../patches/tree/005-dts-be7000-no-l2-rpm-vote.patch) | BE7000 DTS: the kernel does not vote the l2 regulator over RPM, same as stock. With that request some boards had no reception on the UNIPHY0 lane from the QCA8084, i.e. no Ethernet at all. USB gets a fixed 1.8 V supply |
| [006](../patches/tree/006-dts-be7000-mlo-global-mem.patch) | BE7000 DTS: a 12 MB reservation for the MLO global memory of the 5 GHz dual-MAC firmware, like stock mlo_global_mem |
| [007](../patches/tree/007-dts-be7000-rf-select-pinctrl.patch) | Uses pinctrl for the 5 GHz RF path so radio mode can change at runtime. |
| [008](../patches/tree/008-iwinfo-freqlist-per-radio.patch) | iwinfo lists frequencies per radio. |
| [009](../patches/tree/009-image-keep-openwrt-prefix.patch) | Keeps the `openwrt` prefix in image names. |
| [010](../patches/tree/010-kernel-config-cma.patch) | Enables CMA for reserved pools defined in the DTS. |
| [011](../patches/tree/011-dts-be7000-tz-reservations.patch) | Reserves memory for TrustZone and the boot chain. |
| [012](../patches/tree/012-dts-be7000-reserve-crashstash.patch) | Reserves 512 KiB for crashstash. |
| [013](../patches/tree/013-sysupgrade-no-provisioning-volume.patch) | Skips the `provisioning` volume so the stock bootloader finds the kernel in UBI volume 0. |
| [014](../patches/tree/014-qualcommbe-ppe-offload.patch) | PPE hardware offload, the series from OpenWrt PR 24178, see below |
| [015](../patches/tree/015-ath11k-firmware-skip-hash.patch) | ath11k-firmware: the hash of the archive made from git is not checked. It depends on the git, tar and zstd of the build machine, and after the CI runner image changed the same commit packed to another hash and the build stopped with "Hash mismatch". The source commit itself stays pinned |
| [016](../patches/tree/016-dts-be7000-cpu-voltage-floor.patch) | Sets a CPU supply voltage floor of 875 mV. |
| [017](../patches/tree/017-base-files-openwrt-compatible-release.patch) | Provides OpenWrt-compatible release metadata for third-party scripts. |
| [020](../patches/tree/020-qcom-ppe-depend-on-nf-flow.patch) | Makes `kmod-qcom-ppe` depend on `kmod-nf-flow`. |

## LuCI and packages

These patches change package sources. Some packages are optional and must be installed separately.

| `patches/feeds/luci/` | Change |
|---|---|
| [010](../patches/feeds/luci/010-confirm-new-lan-address.patch) | Allows confirmation after signing back in at the new LAN address. The rollback window is 120 seconds. |

| `patches/luci/` | Change |
|---|---|
| [network-js-mlo.diff](../patches/luci/network-js-mlo.diff) | Uses the first radio of an MLO network where LuCI expects a single radio name. |
| [wireless-js-be7000.diff](../patches/luci/wireless-js-be7000.diff) | Adds the 5 GHz mode panel to the wireless page. |

| `patches/feeds/packages/` | Change |
|---|---|
| [0001](../patches/feeds/packages/0001-minidlna-ffmpeg-channel-layout.patch) | Adapts MiniDLNA to the pinned FFmpeg channel layout API. |
| [0002](../patches/feeds/packages/0002-ffmpeg-v4l2m2m-filter-dependencies.patch) | Enables the FFmpeg V4L2 M2M filter only when its dependencies are present. |

| `patches/feeds/roamd/` | Change |
|---|---|
| [0001](../patches/feeds/roamd/0001-leave-mlo-networks-alone.patch) | Leaves MLO network settings unchanged. |
| [0002](../patches/feeds/roamd/0002-no-self-update-check-on-beam-wrt.patch) | Skips the upstream roamd self-update check on Beam WRT. |
| [0003](../patches/feeds/roamd/0003-beam-wrt-nodes-install-from-their-own-feed.patch) | Lets a Beam WRT node install roamd from its own feed. |
| [0004](../patches/feeds/roamd/0004-beam-wrt-node-packages-from-the-controller.patch) | Lets the Beam WRT controller supply packages from its feed to a node. |

| `beam-apps-feed/zapret-manager-beam/patches/` | Change |
|---|---|
| [001](../beam-apps-feed/zapret-manager-beam/patches/001-steer-plugin-registry.patch) | Zapret Manager checks plugins against the Steer registry. |
| [002](../beam-apps-feed/zapret-manager-beam/patches/002-steer-remove-real-packages.patch) | Steer removal skips packages that are absent and stops with an error if the installed package list cannot be read. |

## Hardware offload (PPE)

The original BE7000 port sent packets to the CPU. Tree patch 014 adds PPE routing and NAT based on patches 0500–0520 from OpenWrt PR 24178. The series covers switchdev bridging, the L3 flow table, netfilter flowtable, IPv6, PPPoE, WAN VLANs and Wi-Fi virtual ports.

- 0906. The PPE applies a row of a multi-word table only when the whole row is written. The series changed single words, so the ports had no L3 interface and PPPoE had no router MAC bit. Flows were installed but never hit, all traffic went to the CPU with code L3 no-route.
- mac80211 [393](../patches/mac80211-subsys/393-wifi-mac80211-end-forward-path-at-ap-interface.patch) (patches/mac80211-subsys). ath12k has no net_fill_forward_path, mac80211 returned an error then, and the kernel dropped the whole path through the bridge to a Wi-Fi client. The flow kept br-lan as its output device and the PPE rejected every reply direction. Now the path ends at the Wi-Fi interface itself for an access point.
- 0905. A bug in the receive path of the driver itself, there without offload too.
- 0907. The PPE bridge started as soon as a port joined a bridge. Now it is a separate choice.

In an early WAN download test, before the fixes all packets reached the CPU with no route. After the fixes PPE routed and translated 86% of packets. About 2% reached the CPU at connection setup and 12% for other reasons. These figures describe that test only.

![Where download packets go with offload on](img/ppe-packet-path-en.svg)

Enable offload under Network, Hardware offload. The CPU still handles part of the Wi-Fi uplink path. Eligible flows reach PPE through a virtual port. Bridge offload is a separate option and defaults to off.

## Ethernet reception on some boards

Before 1.3.0, on some boards Ethernet reception did not work after installation. There was a link, but the MAC did not receive a single frame, while Wi-Fi worked. The cause was power. The l2 regulator in the DTS came from the Qualcomm reference board, and the kernel's RPM request for it silenced the SoC receiver on the 10G-QXGMII lane to the QCA8084, while every lane register and clock matched stock. Found on zerc00l's board, which we could reach remotely for testing. The fix is patch 005. The history of the search is in [issue #1](https://github.com/timofey-maykov/be7000-openwrt/issues/1) and in the 4PDA thread.

## Two radios on 5 GHz

On stock the QCN9274 5 GHz module can run as two independent radios (5G-1 and 5G-2). For that stock loads a different firmware, dual-MAC, with different board data (board id 0x1008 instead of 0x02). It is already inside firmware-2.bin and ath12k can load it, but chose it only from the OTP board id, which the BE7000 does not have.

| Patch `patches/mac80211-ath12k/` | Change |
|---|---|
| [308](../patches/mac80211-ath12k/308-wifi-ath12k-dt-board-id-selects-dualmac.patch) | the DTS board id also selects the dual-MAC firmware |
| [309](../patches/mac80211-ath12k/309-wifi-ath12k-pci-fixed-mem-keep-all-segments.patch) | with fixed radio memory, hand the firmware every segment it asked for: dual-MAC asks for six, including MLO global memory, and never answers a reply with fewer |
| [310](../patches/mac80211-ath12k/310-wifi-ath12k-board-id-parameter.patch) | ath12k board_id module parameter: overrides the DTS board id, with bit 0x1000 it lifts the DTS radio count cap |

The mode is switched by be7000-5g-split (on, off, status) or the 5 GHz mode block at the top of Network, Wireless. The script sets the parameter, rebinds the module on the PCI bus without rebooting the router and adds a second 5 GHz radio to the Wi-Fi config with copies of the first one's networks. The choice is kept in /etc/config/be7000. At boot an init script at S09, before ath12k loads, prepares the mode and the module starts in it right away. The board data for dual-MAC is the stock one (bdwlan.b1008), shipped as board.bin.

Like stock (set_5g_split), in the two-radio mode the script flips the RF lines. TLMM6 goes to 1 and TLMM7 to 0, the other way round for one radio. The DTS sets these lines with a pinctrl state instead of gpio-hogs, otherwise they could not be changed at runtime (tree 007). Stock has its own calibration for two radios, at ART offset 0x33000, for one radio 0x65000. The script puts the right one into the file ath12k asks for.

With two radios iwinfo gives each radio only its own channels (tree 008), before that LuCI offered the lower radio the upper one's channels and the AP did not start.

## 5 GHz scanning and recovery

When the QCN9274 firmware crashes, ath12k restarts it and builds the datapath again. If hostapd was removing an MLO interface with connected clients or LuCI was asking for channel statistics at that moment, the kernel crashed and the router rebooted.

| Patch `patches/mac80211-ath12k/` | Change |
|---|---|
| [311](../patches/mac80211-ath12k/311-wifi-ath12k-skip-links-without-vdev-on-scan-failure.patch) | On scan failure, ath12k skips links without a vdev. |
| [312](../patches/mac80211-ath12k/312-wifi-ath12k-keep-peer-table-valid-during-recovery.patch) | the peer address table is no longer freed under a reader during firmware recovery, and a lookup in a missing table finds nothing instead of reading address zero |
| [313](../patches/mac80211-ath12k/313-wifi-ath12k-keep-crash-flush-until-rings-are-rebuilt.patch) | CRASH_FLUSH is cleared only after the CE and DP rings are set up again, otherwise WMI commands sent during recovery went into rings pointing at freed memory |
| [314](../patches/mac80211-ath12k/314-wifi-ath12k-keep-link-sta-table-valid-during-recovery.patch) | the same for the link station address table, and after a failed recovery WMI commands and data are refused at once instead of going into half torn down rings |
| [315](../patches/mac80211-ath12k/315-wifi-ath12k-skip-links-without-vdev-on-ml-station-remove.patch) | removing an MLO station skips links that were left without a vdev by a firmware crash, before the kernel read address zero on such a link |
