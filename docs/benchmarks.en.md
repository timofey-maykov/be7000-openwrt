# Measurements

[Русский](benchmarks.md) · [中文](benchmarks.zh.md)

## 1.6.12 Slim on a Xiaomi BE7000

We upgraded an earlier 1.6.12 build to the release image with sysupgrade and USB extroot. Both Wi-Fi bands worked at first boot and after reboot. The 5 GHz radio kept channel 36 and 160 MHz width. Settings, packages and the backup slot were unchanged.

We used four parallel iperf3 streams between a laptop and the router. Each pair measured download to the laptop followed by upload, with a two-second warm-up and ten seconds of traffic per direction.

Immediately after reboot, four pairs measured 940–1413 Mbps down and 397–652 Mbps up. After the laptop switched to 2.4 GHz and back to 5 GHz, three pairs measured 1364–1376 Mbps down and 840–963 Mbps up.

Two separate 45-second uploads averaged 749 and 874 Mbps. The cause of the lowest result remains unknown. These tests measured local network throughput.

## 1.6.11 Slim on a physical BE7000

**On a physical Xiaomi BE7000** we installed 1.6.11 Slim in slot 0 with USB extroot. Both Wi-Fi bands, internet access and Hybrid Failover worked on first boot and after a reboot. All 286 package versions and 33 configuration files were preserved. The router replayed the ext4 journal on the second boot. Beam Guard did not trigger a rollback.

The device ran the `recovery7d` build of 1.6.11 Slim. On both boots, the kernel and root filesystem checksums matched the flashed image. Backup slot 1 was unchanged. We checked the LuCI login page and the local Beam Home page over HTTPS. This run did not include a forced HF failover or remote login.

## ath12k r12

We then installed ath12k r12 separately on the same router and verified transitions between 5 and 2.4 GHz in both directions across two boots. Both driver modules matched the release image byte for byte. An earlier build with r12 built in passed `sysupgrade -T` on the BE7000. After the Beam Guard changes we tested the final image with the same kernel and driver on virtual routers.

Time from the 802.11v request to Mac authorization on the other band includes the client decision and polling. Ping results are shown separately. These times do not measure the outage itself.

| Paired test | First boot | Second boot |
| --- | ---: | ---: |
| 5 GHz → 2.4 GHz | 230 ms | 490 ms |
| 2.4 GHz → 5 GHz | 620 ms | 540 ms |
| ping | 57/58 | 58/58 |
| Peak RTT | 428 ms | 385 ms |

A separate first successful switch to 2.4 GHz took 460 ms. Camera stability and throughput through a second mesh node have not been measured on r12. The results below are from earlier versions.

## PPE

Memory use during 5 GHz Wi-Fi uploads over PPPoE on a BE7000 RC06. PPE, BQL and `rx-gro-list` were enabled in both runs. The 1.6.2 sample used normal traffic. On 1.6.4 I ran three 18-second `iperf3` uploads capped at 32 Mbit/s. The 110-second window includes pauses. The workloads differ, so these figures only describe memory use.

| Version | Time, s | EDMA, MiB | Initial SUnreclaim, MiB | Final, MiB |
| --- | ---: | ---: | ---: | ---: |
| 1.6.2 | 96 | 99.6 | 312.9 | 388.2 |
| 1.6.4 | 110 | 217.4 | 75.18 | 74.93 |

Traffic comes from `vp_edma` port 64 in `/sys/kernel/debug/ppe/flow_rows`. Memory comes from `SUnreclaim` in `/proc/meminfo`. The previous growth did not recur during this short 1.6.4 test.

## Method

Wi-Fi. `iperf3 -s` on the router, the Wi-Fi client runs

```
iperf3 -c 192.168.11.1 -P 4 -t 15
iperf3 -c 192.168.11.1 -P 4 -t 15 -R
```

The first line measures client to router, the second router to client. Four streams, 15 seconds, the received total. Router CPU load comes from the same iperf3 report (`remote_total`). Here the router itself receives and sends the traffic, so this is Wi-Fi speed together with its CPU, not routing.

Memory. `MemTotal` and `MemAvailable` from `/proc/meminfo` 10 minutes after boot, with every service of the build and Wi-Fi on both bands.

The conditions go next to the numbers. That is the channel, the width, the signal at the client and the 5 GHz mode. Without them numbers cannot be compared.

## Results

A 1.4.0 test build (OpenWrt main d958caf, kernel 6.18.52), September 30, 2026. The client is a MacBook with Wi-Fi 7 (802.11be), in the same room as the router.

| 5 GHz mode | Client channel | Signal | Client → router | Router → client | Router CPU |
|---|---|---|---|---|---|
| One radio | 149, 80 MHz, EHT | -51 dBm | 211 Mbit/s | 545 Mbit/s | 8 % / 5 % |
| MLO, 36 at 160 MHz and 149 at 80 MHz | 149, 80 MHz, EHT, one link | -54 dBm | 81 Mbit/s | 441 Mbit/s | 6 % / 4 % |

![5 GHz Wi-Fi speed in one-radio and MLO mode](img/bench-wifi-5g-en.svg)

In two-radio and MLO mode the radio firmware splits the four chains of the QCN9274 in half, two per radio. That is why one client is faster in one-radio mode. Two radios and MLO pay off with many clients on different channels. The MacBook joins the MLO network on one link, not as an MLD, so it cannot show two links adding up.

Memory is 881,336 kB in total, 509,712 kB of it available.

## Hardware offload on a wired connection

The measurement was made by zh8416 on build 1.4.4. The topology is a main router, the BE7000 behind it on its WAN port, and a computer on a LAN cable, with 2.5 Gbit/s ports throughout. iperf3 runs as a server on the WAN side, the client runs `iperf3 -c <address> -P 4 -t 15` and the same with `-R`. Offload was switched off and on under Network, Hardware offload. CPU load is 100 % minus idle over ten samples of `top -b -n 10 -d 1`, averaged, over all cores together.

| | Up, speed | Down, speed | CPU up | CPU down |
|---|---|---|---|---|
| Offload off | 2.26 Gbit/s | 2.24 Gbit/s | 42.7 % | 60.1 % |
| Offload on | 2.28 Gbit/s | 2.25 Gbit/s | 36.5 % | 41.5 % |

With offload on, `/proc/net/nf_conntrack` held 15 to 27 entries marked `HW_OFFLOAD`, with it off none. The speed did not change because a 2.5 Gbit/s port is already at the practical TCP limit of about 2.3 Gbit/s without offload. The gain shows only in CPU load, and more in the down direction.

Two caveats. Almost all the load that remains with offload is softirq, 35 to 39 %, and it would be much lower if the PPE forwarded the whole flow. What exactly stays on the CPU is not clear yet. There were also more retransmissions in the down direction with offload, 8465 and 10646 against 6642 and 6068 without it, about three in a thousand packets, and the speed was not affected. It is one measurement on one router.

## Wi-Fi offload bench, bridged and routed

December 27, 2026, BE7000. The full matrix: bridge versus routed topology, `flow_offloading_hw` off and on, branch firmware versus official 1.6.10. The `flow_offloading`/`flow_offloading_hw` firewall toggle is a runtime path selector and does not change the `bridge_offload` module parameter.

Rig. A wired box at 192.168.1.2 runs iperf3. It sends through the BE7000 to a relay on a Mac over 5 GHz, channel 36, 80 MHz, EHT, 2SS, HE-MCS11, PHY 1200.9 Mbit/s. The relay is the proxy's native iperf3 relay listening on port 5300, an iperf3 data forwarder, not a SOCKS5 listener; the socks5 proxy on port 1080 is only the SSH management path. 10 parallel streams, 45 second windows, both directions. Bridged: the AP sits in lan, the Wi-Fi side stays in 192.168.1.0/24. Routed: the AP sits in wlan, 192.168.77.0/24, no NAT on the test path. The same rig ran every cell.

Method. Each cell is 3 pairs, off then on back to back, which keeps the interval between the two states short. The order is the same in every pair, so a steady drift in radio conditions biases all pairs the same way and the pairing does not remove it. Observed noise 3 to 5 percent. The toggle is runtime only, `uci` `flow_offloading_hw` plus a `fw4` reload, inside one firmware session, no reboot. Medians over the 3 pairs. Never means over reruns: a window with a visible failure was rerun, not averaged in. CPU is busy cores, user+system+irq+softirq summed over 4 cores, from `/proc/stat` deltas at HZ=100. Masquerade stayed on so Wi-Fi clients kept internet.

Firmware. Branch image 15e311f8 (1.6.10 r20260929-d958caf plus the Wi-Fi offload patch series) and official 1.6.10 e82ad9bc. sysupgrade kept settings in both directions, both images sha256-verified before flash.

| Firmware, topology | DL off | DL on | UL off (s) | UL on (s) | CPU DL off/on | CPU UL off/on |
|---|---:|---:|---:|---:|---|---|
| branch, bridged | 780 | 774 | 483 | 707 | 0.60/0.62 | 0.27/0.46 |
| branch, routed | 773 | 783 | 695 | 630 | 0.61/0.58 | 0.39/0.45 |
| 1.6.10, bridged | 804 | 800 | 684 | 747 | 0.60/0.56 | 0.47/0.43 |
| 1.6.10, routed | 707 | 586 | 622 | 356 | 0.95/0.40 | 0.69/0.15 |

Throughput in Mbit/s, receiver side, medians, per `flow_offloading_hw` state. CPU in median busy cores, off/on. Both directions of this matrix went through the same relay, which was never checked against the rate it carried: the run predates the relay guards and the `relay_cpu` sample, so a limit on the relay can hide a difference in either direction.

Findings.

On the branch the download medians move 1 to 2 percent between the `flow_offloading_hw` states, inside the noise. The upload medians differ more than the noise: 483 versus 707 Mbit/s bridged and 695 versus 630 Mbit/s routed, the pairs disagree on direction, the relay path behind them is unvalidated, and this matrix alone does not show whether the `flow_offloading_hw` toggle or the radio caused it.

The offload engages. Mid-test on routed, conntrack entries for the 192.168.1.2 to 192.168.77.186:5300 flows carry the `[HW_OFFLOAD]` tag, PPE per-flow counters tick at iperf volume, for example `192.168.1.2:40880 -> 192.168.77.186:5300 packets:176064 bytes:158578586`, and PPE port counters show about 4x fewer punt-to-CPU packets with hw on, from a labeled session-console capture.

On official 1.6.10 the download drops when hw is on. Routed DL median 586 Mbit/s against 707 with hw off, busy cores down from 0.95 to 0.40. Bridged collapses intermittently: one pair fell to 447/145 Mbit/s, console probes oscillated 753 -> 347 and recovered to 774/821/763 only with hw off. How the reported upload drop, 356 Mbit/s, relates to the toggle stays open, because those columns come from the unvalidated relay path.

The download drop is measured, from the result files. The cause attribution comes from code inspection, not from the captures: 1.6.10 lists `phy1-ap0` in the hw flowtable but its kernel lacks the 0925-0928 reliability fixes and the 0931-0934 bridge-to-wifi-VP delivery series, plus the `.sta*` device prefix, so hw-bound flows hit an incomplete path.

Config verdict. The unreleased 1.6.9-rc1 branch image of this PR sets `flow_offloading=1`, `flow_offloading_hw=1`, `bridge_offload=N` on a clean install, and bridge offload stays opt-in; no released image carries this default. This is the current configuration, not a recommendation. See the next section.

Reproduction hints.

- ssh runs through a socks5 proxy chain. A sentinel, `echo XBG7`, and an awk filter strip the login banner.
- Probe the relay IP before each run. It changes per topology, .4 or .197 on the lan bridge, 77.186 on routed wlan, and it re-DHCPs after reboots, about 25 s INIT-REBOOT fallback.
- busybox on the router has no `nohup` and scp falls back to no sftp. Pipe files with `cat | ssh 'cat > file'` and run sysupgrade in the foreground.
- After each flash check the markers: the nft flowtable device list, `/sys/module/qcom_ppe/parameters/bridge_offload`, `/sys/kernel/debug/ppe/` counters, `grep HW_OFFLOAD /proc/net/nf_conntrack`.

## bridge_offload, bridged, Y versus N

December 27, 2026, later the same evening, BE7000, bridged topology, branch firmware. The knob this time is `be7000.ppe.bridge_offload`, a load-time module parameter synced to `/etc/modules.conf` by the init script, so every state change needs a reboot. Same rig, same 3 pairs, 10 streams, 45 second windows, both directions. A second agent recomputed every number from the raw captures, and a rerun about 40 minutes later reproduced them.

| state | DL median | UL median | DL busy cores | UL busy cores |
|---|---:|---:|---:|---:|
| bridge_offload=Y | 644 | 90.1 | 0.39 | 0.05 |
| bridge_offload=N | 656 | 408 | 0.41 | 0.21 |

Throughput in Mbit/s, receiver side, medians. The rerun gave UL 90.2 versus 469 with DL 669 versus 658, same shape.

One more trap, recorded after the fact. The upload cells above, 90.1 with Y and 408 with N, were measured before the relay guards and the relay CPU sample existed, on the same unvalidated relay path, so neither median is a router measurement and the cause of the difference is unresolved. A separate bypass probe put the vmnet userspace stack near 90 Mbit/s, which matches the Y upload, but it does not explain the 408 with N: that number exceeds the ceiling the probe measured, so the two upload cells cannot both be explained by one relay limit. Treat both upload medians as superseded and unvalidated, not router numbers; the CPU column keeps its meaning, and the download column is unvalidated too, because those legs crossed the same relay. A rerun with the `relay_cpu` sample now in the bench scripts has to re-establish both throughput rows.

The upload medians above, 90.1 with Y and 408 with N, are superseded and establish nothing about the router, so the conclusions drawn from them are withdrawn until a controlled rerun exists: the single-flow cap of 62.5 Mbit/s, the throughput tradeoff, and the deployment advice that follows. The download comparison is unresolved for the same reason: those legs crossed the same relay, whose capacity the run never measured, so a real difference between Y and N could be hidden behind a relay limit. Do not read the download rows as a wash. CPU readings stay as observations, with no saving demonstrated at equivalent throughput: Y measured 0.05 busy cores on upload against 0.21 for N, a fraction of one core out of four.

In-flight evidence under Y: the l2_forward RX counter tracks download linearly, 2.88M to 4.51M packets over 30 s with zero drops, and crawls on upload, roughly 20x slower, so some upload still bridges at L2. With the parameter off the debugfs node reports nothing, a state artifact, not missing data.

One trap worth recording. The bridged cells in the matrix above ran with bridge_offload still N at runtime: the uci value is load-time and no reboot had applied it yet. Their upload, 467 to 756 Mbit/s, is N-state data. The CPU fingerprint confirms it, 0.26 to 0.51 busy cores on upload, matching N, not the 0.05 of Y.

Config verdict. The unreleased 1.6.9-rc1 branch image sets `flow_offloading=1`, `flow_offloading_hw=1`, `bridge_offload=N`, and bridge offload stays opt-in. Whether Y costs upload throughput is unresolved: the upload cells it would rest on are the superseded relay-path numbers above, and the controlled rerun has not been done.

Reproduction hints, same as the section above, plus two. The parameter only loads at boot: toggle uci, reboot, then verify `/sys/module/qcom_ppe/parameters/bridge_offload`. And the relay re-DHCPs across those reboots: read the fresh lease from the proxy log before each phase, the old IP answers nothing.

## Scope of the measurements

- The bidirectional wired WAN/LAN test used 1.4.4. It does not establish routing or NAT throughput on 1.6.11.
- MLO association was verified on one link. Simultaneous traffic over two links on one client remains unverified.
- An explanation for the softirq load that remains with offload on, and a second measurement on another router. If you can, send a measurement with the method above, with offload and without.
