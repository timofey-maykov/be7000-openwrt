#!/bin/bash
# qcom_ppe bridge_offload Y/N matrix, same-subnet bridged relay topology.
# bridge_offload is a load-time module parameter (mode 0444) synced from
# uci be7000.ppe.bridge_offload into /etc/modules.conf by the be7000-ppe
# init script, so every state change needs a uci commit plus a reboot.
# Order: all pairs in the current state, reboot to the flipped state,
# all pairs again, reboot back. Per-pair windows are rerun, not averaged.
# Optional phases (--reasons): PPE reason_counters snapshots around the
# UL leg of pair 1 only, keeping the output file small.
# Gaps, not implemented here, tracked for the next runs:
# TODO: interleave Y/N per pair (each state change costs a reboot here)
# TODO: reconnect repeat: tear the streams down and re-establish between legs
# TODO: capped runs (iperf3 -b) next to uncapped, retransmit accounting
# Usage:
#   ./bridge-yn-matrix.sh [--reasons]
# Env: ROUTER_HOST CLIENT_HOST RELAY_IP RELAY_PORT SOCKS_PROXY DUR PAIRS STREAMS
set -u
. "$(dirname "$0")/bench-common.sh"

REASONS=0
for arg in "$@"; do
  case "$arg" in
    --reasons) REASONS=1 ;;
    --help) usage "$(basename "$0")"; exit 0 ;;
    *) die "unknown flag: $arg (see --help)" ;;
  esac
done

state() { RT "cat /sys/module/qcom_ppe/parameters/bridge_offload" 2>/dev/null; }

switch_state() { # 0|1, reboot, wait, report
  RT "uci set be7000.ppe.bridge_offload='$1'; uci commit be7000" >/dev/null 2>&1
  RT "reboot" >/dev/null 2>&1 || true
  sleep 30
  wait_router || die "router did not come back after reboot"
  sleep 15
  echo "--- after reboot: bridge_offload=$(state) modules.conf: $(RT 'grep bridge_offload /etc/modules.conf' 2>/dev/null)"
}

sample() {
  RT "date +%s; grep '^cpu' /proc/stat | tail -4; grep NET_RX /proc/softirqs; cat /sys/kernel/debug/ppe/l2_forward | head -5" 2>/dev/null
}

reasons() { RT "cat /sys/kernel/debug/ppe/reason_counters" 2>/dev/null | grep -v "packets:0 bytes:0"; }

run_pairs() { # state label Y|N
  local s=$1 p
  for p in $(seq 1 "$PAIRS"); do
    echo "### pair $p state=$s @ $(date -u +%FT%TZ) relay=$RELAY_IP"
    sample
    echo "--- DL (client -> relay, $STREAMS streams):"
    R2 "iperf3 -c $RELAY_IP -p $RELAY_PORT -P $STREAMS -t $DUR" 2>&1 | grep -E "SUM.*(receiver|sender)" | tail -2
    sample
    echo "--- UL (relay -> client, $STREAMS streams):"
    if [ "$REASONS" = 1 ] && [ "$p" = 1 ]; then echo "--- reason pre-UL:"; reasons; fi
    R2 "iperf3 -c $RELAY_IP -p $RELAY_PORT -P $STREAMS -t $DUR -R" 2>&1 | grep -E "SUM.*(receiver|sender)" | tail -2
    if [ "$REASONS" = 1 ] && [ "$p" = 1 ]; then echo "--- reason post-UL:"; reasons; fi
    sample
  done
  echo "--- single-stream UL 20s (per-flow cap diagnostic) state=$s:"
  R2 "iperf3 -c $RELAY_IP -p $RELAY_PORT -P 1 -t 20 -R" 2>&1 | grep -E "SUM.*(receiver|sender)" | tail -2
}

[ -n "$RELAY_IP" ] || RELAY_IP=$(find_relay) || die "no relay reachable, set RELAY_IP"
OUT=${OUT:-bridge-yn-matrix-results.txt}

{
echo "=== BRIDGE Y/N MATRIX $(date -u +%FT%TZ) ==="
echo "--- start state: bridge_offload=$(state) modules.conf: $(RT 'grep bridge_offload /etc/modules.conf' 2>/dev/null)"

echo "===== PHASE Y (bridge_offload=1, current) ====="
run_pairs Y

echo "===== switching to N: uci set + reboot ====="
switch_state 0
RELAY_IP=$(find_relay) || die "relay not found after reboot"
echo "--- relay after reboot: $RELAY_IP"

echo "===== PHASE N (bridge_offload=0) ====="
run_pairs N

echo "===== restoring Y: uci set + reboot ====="
switch_state 1
RELAY_IP=$(find_relay) || echo "WARN: relay not found after restore reboot (non-fatal, state verified above)"
echo "=== done $(date -u +%FT%TZ) ==="
} >> "$OUT" 2>&1
echo "bridge y/n matrix done -> $OUT"