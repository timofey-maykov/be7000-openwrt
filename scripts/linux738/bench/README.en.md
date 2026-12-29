# Wi-Fi offload benchmark scripts

These are the measurement scripts behind the PR [#149](https://github.com/timofey-maykov/be7000-openwrt/pull/149) numbers. They drive a BE7000 under test and a wired iperf3 client over ssh, against a wifi relay that runs `iperf3 -s -p 5300` (the scripts default to `RELAY_PORT=5300`). The full results and the analysis live in [`../OFFLOAD-NOTES.md`](../OFFLOAD-NOTES.md) and [`../../../docs/benchmarks.en.md`](../../../docs/benchmarks.en.md).

## Layout

| File | Purpose |
| --- | --- |
| `bench-common.sh` | ssh helpers, socks5 relay option, router wait, relay discovery |
| `fw4-hw-matrix.sh` | `flow_offloading_hw` off/on matrix, DL and UL, live fw4 reload |
| `bridge-yn-matrix.sh` | `qcom_ppe bridge_offload` Y/N matrix, uci plus reboot per state |
| `inflight-capture.sh` | PPE debugfs and conntrack evidence sampled mid-run |
| `analyze-busy-cores.py` | per-window busy cores and throughput from a results file |
| `sample-bridge-yn-run.txt` | trimmed raw output of one bridge Y/N pair |

## Usage

Every script takes `--help`. Targets and tuning are environment variables:

```sh
ROUTER_HOST=root@192.168.1.100 CLIENT_HOST=root@192.168.1.2 \
RELAY_IP=192.168.1.198 ./fw4-hw-matrix.sh --counters

SOCKS_PROXY=127.0.0.1:1080 ./bridge-yn-matrix.sh --reasons

./analyze-busy-cores.py bridge-yn-matrix-results.txt
```

`SOCKS_PROXY` routes all ssh through a socks5 relay with `nc -X 5`, off by default. `RELAY_IP` skips discovery; without it the client probes `RELAY_CANDIDATES` (default `192.168.1.4 192.168.1.197`) until one accepts the port. `DUR` (45), `PAIRS` (3), `STREAMS` (10) size the matrix.

## Method

CPU cost is user+system+irq+softirq tick deltas summed over cpu0-3, divided by HZ (100 on this kernel) times the window length: busy cores, not a percentage. Each matrix window is a fresh iperf3 run and a row of its own, rerun per state per pair, never averaged into one number. `fw4-hw-matrix.sh --counters` and `bridge-yn-matrix.sh --reasons` add the optional counter phases: conntrack `OFFLOAD` rows and the PPE debugfs flow table, or the PPE drop reason counters.

### Where a rate cap sits

Every sample in `bridge-yn-matrix.sh` also prints a `relay_cpu` line: the `%cpu` of the process listening on `RELAY_PORT` on the machine the script runs on. The relay is the proxy's native iperf3 forwarder, it runs on the operator Mac together with the script, so this is a local `lsof` plus `ps` read, not an ssh one. It is best effort: no local listener on the port prints `relay_cpu: unavailable`, and a blank sample never fails a leg.

Reading a capped leg:

- `relay_cpu` near 100 percent with the router's busy cores low means the relay's userspace stack is the ceiling. This rule is what the sample is for. The superseded 90.1 Mbit/s upload in `docs/benchmarks.en.md` was measured before the sample existed, so it carries no `relay_cpu` reading and stays unvalidated either way.
- Router busy cores near saturation with low `relay_cpu` means the router is the cap.
- Both sides low with a flat rate points at the radio or the path budget, not at either endpoint.
- `relay_cpu: unavailable` means the sample cannot discriminate; check where the relay actually listens before trusting the leg.

What it cannot do: the sample is a whole-process `%cpu` taken around the leg, not a per-leg delta, it says nothing about relay memory or context switches, and a relay on any host other than the operator Mac stays invisible to it.

## Not covered yet

Interleaved off/on/off ordering, routed software versus hardware flowtable comparison, reconnect repetition, uncapped versus shaped runs, TCP retransmit accounting, qdisc drops and backlog, per-core IRQ and softirq mapping, TX ring occupancy, skb and GSO segmentation, `dev_queue_xmit` tracing and GRO control are not implemented. Each one has a TODO marker where it belongs in the scripts above.