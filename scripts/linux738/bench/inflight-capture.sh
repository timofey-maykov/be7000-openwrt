#!/bin/bash
# In-flight evidence capture during an on-state DL and UL run: PPE debugfs
# flow table, vp_uplink slots, conntrack OFFLOAD rows and NET_RX counters,
# sampled one third into each leg. Routed or bridged topology.
# TODO: per-core IRQ/softirq mapping and TX ring occupancy are not sampled
# Usage:
#   ./inflight-capture.sh [--help]
# Env: ROUTER_HOST CLIENT_HOST RELAY_IP RELAY_PORT SOCKS_PROXY DUR STREAMS
set -u
. "$(dirname "$0")/bench-common.sh"

for arg in "$@"; do
  case "$arg" in
    --help) usage "$(basename "$0")"; exit 0 ;;
    *) die "unknown flag: $arg (see --help)" ;;
  esac
done

[ -n "$RELAY_IP" ] || RELAY_IP=$(find_relay) || die "no relay reachable, set RELAY_IP"
OUT=${OUT:-inflight-capture-results.txt}

inflight() { # label
  echo "=== inflight $1 $(date -u +%FT%TZ)"
  echo "=== flows"; RT "head -20 /sys/kernel/debug/ppe/flows" 2>/dev/null
  echo "=== vp_uplink"; RT "cat /sys/kernel/debug/ppe/vp_uplink" 2>/dev/null
  echo "=== ct_offload"; RT "grep OFFLOAD /proc/net/nf_conntrack | head -6" 2>/dev/null
  echo "=== softirq"; RT "grep NET_RX /proc/softirqs" 2>/dev/null
}

run_leg() { # label, iperf3 args
  R2 "iperf3 -c $RELAY_IP -p $RELAY_PORT -P $STREAMS -t $DUR $2" >/dev/null 2>&1 &
  local id=$!
  sleep $((DUR / 3))
  inflight "$1"
  wait "$id"
  echo "===== $1 done $(date -u +%FT%TZ)"
}

{
echo "===== IN-FLIGHT CAPTURE $(date -u +%FT%TZ) firmware: $(RT 'cat /etc/banner' 2>/dev/null | grep -m1 'Beam WRT')"
echo "--- hw offload on, flowtable flag: $(RT "nft list ruleset | grep -B1 -A5 'flowtable ft'" 2>/dev/null | tr '\n' ' ')"
run_leg "DL-on" ""      # client -> relay, wifi TX side
run_leg "UL-on" "-R"    # relay -> client, wifi RX side
inflight "idle-post"
echo "===== complete $(date -u +%FT%TZ)"
} >> "$OUT" 2>&1
echo "in-flight capture done -> $OUT"