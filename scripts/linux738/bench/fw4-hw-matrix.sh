#!/bin/bash
# fw4 flow_offloading_hw on/off matrix, routed or bridged relay topology.
# For each pair, run DL then UL with hw offload off, then again with it on,
# and sample router counters around every leg. fw4 reload switches the
# state live, no reboot. The matrix is rerun per state per pair on
# purpose: each window is an independent measurement, not an average.
# Optional phases (--counters): conntrack OFFLOAD row count and the PPE
# debugfs flow table, read between legs.
# Gaps, not implemented here, tracked for the next runs:
# TODO: interleave off/on/off per pair instead of off then on
# TODO: third state with the software flowtable only (flow_offloading=1, _hw=0)
# TODO: capture the iperf3 Retr column and capped runs (iperf3 -b) next to uncapped
# TODO: qdisc drops and backlog, per-core IRQ/softirq deltas, TX ring occupancy
# TODO: skb/GSO segmentation stats, dev_queue_xmit tracing, GRO control
# TODO: reconnect repeat: tear the streams down and re-establish between legs
# Usage:
#   ./fw4-hw-matrix.sh [--counters]
# Env: ROUTER_HOST CLIENT_HOST RELAY_IP RELAY_PORT SOCKS_PROXY DUR PAIRS STREAMS
set -u
. "$(dirname "$0")/bench-common.sh"

COUNTERS=0
for arg in "$@"; do
  case "$arg" in
    --counters) COUNTERS=1 ;;
    --help) usage "$(basename "$0")"; exit 0 ;;
    *) die "unknown flag: $arg (see --help)" ;;
  esac
done

[ -n "$RELAY_IP" ] || RELAY_IP=$(find_relay) || die "no relay reachable, set RELAY_IP"
OUT=${OUT:-fw4-hw-matrix-results.txt}

setoff() { # on|off, live fw4 reload, print the flowtable state
  RT "uci set firewall.@defaults[0].flow_offloading_hw=\$([ '$1' = on ] && echo 1 || echo 0); fw4 reload" >/dev/null 2>&1
  sleep 3
  echo "--- state=$1 flowtable: $(RT "nft list ruleset | grep -A4 'flowtable ft' | head -6" 2>/dev/null | tr '\n' ' ')"
}

sample() { # pre|post around each leg
  RT "date +%s; grep '^cpu' /proc/stat | tail -4; grep NET_RX /proc/softirqs" 2>/dev/null
  if [ "$COUNTERS" = 1 ]; then
    echo "ct_offload: $(RT "grep -c OFFLOAD /proc/net/nf_conntrack" 2>/dev/null)"
    RT "head -3 /sys/kernel/debug/ppe/flows" 2>/dev/null
  fi
}

{
echo "=== FW4 HW MATRIX $(date -u +%FT%TZ) relay=$RELAY_IP streams=$STREAMS dur=$DUR ==="
for p in $(seq 1 "$PAIRS"); do
  for state in off on; do
    setoff "$state"
    echo "### pair $p state=$state @ $(date -u +%FT%TZ)"
    sample
    echo "--- DL (client -> relay, $STREAMS streams):"
    R2 "iperf3 -c $RELAY_IP -p $RELAY_PORT -P $STREAMS -t $DUR" 2>&1 | grep -E "SUM.*(receiver|sender)" | tail -2
    sample
    echo "--- UL (relay -> client, $STREAMS streams):"
    R2 "iperf3 -c $RELAY_IP -p $RELAY_PORT -P $STREAMS -t $DUR -R" 2>&1 | grep -E "SUM.*(receiver|sender)" | tail -2
    sample
  done
done
setoff on
echo "=== done $(date -u +%FT%TZ) ==="
} >> "$OUT" 2>&1
echo "fw4 hw matrix done -> $OUT"