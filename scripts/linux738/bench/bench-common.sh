#!/bin/bash
# Common helpers for the PR149 wifi offload benchmark scripts.
# Source this file: . "$(dirname "$0")/bench-common.sh"
# The scripts drive two targets over ssh:
#   ROUTER_HOST: the BE7000 under test, root ssh.
#   CLIENT_HOST: the wired client running iperf3 against the relay.
# When the lab is only reachable through a local socks5 proxy, pass
# SOCKS_PROXY=host:port (default off) and every ssh call goes through
# `nc -X 5 -x $SOCKS_PROXY`.
# Method notes that must survive every generalization:
#   CPU cost is user+system+irq+softirq tick deltas summed over cpu0-3,
#   divided by HZ (100 on this kernel) times the window length, so the
#   unit is busy cores, not a percentage. analyze-busy-cores.py does this.
#   Each measurement is a fresh iperf3 run; the matrices rerun the same
#   window per state instead of averaging several runs into one number.

BENCH_DIR=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)

ROUTER_HOST=${ROUTER_HOST:-root@192.168.1.100}
CLIENT_HOST=${CLIENT_HOST:-root@192.168.1.2}
RELAY_IP=${RELAY_IP:-}
RELAY_PORT=${RELAY_PORT:-5300}
SOCKS_PROXY=${SOCKS_PROXY:-}
DUR=${DUR:-45}
PAIRS=${PAIRS:-3}
STREAMS=${STREAMS:-10}

die() { echo "ERROR: $*" >&2; exit 1; }

rssh() {
  if [ -n "$SOCKS_PROXY" ]; then
    ssh -o ProxyCommand="nc -X 5 -x $SOCKS_PROXY %h %p" -o ConnectTimeout=10 "$@"
  else
    ssh -o ConnectTimeout=10 "$@"
  fi
}
RT() { rssh "$ROUTER_HOST" "$@"; }
R2() { rssh "$CLIENT_HOST" "$@"; }

wait_router() { # up to WAIT_LOOPS x WAIT_STEP seconds after a reboot
  local _
  for _ in $(seq 1 "${WAIT_LOOPS:-60}"); do
    RT "echo XBG7" 2>/dev/null | grep -q XBG7 && return 0
    sleep "${WAIT_STEP:-5}"
  done
  echo "ERROR: router did not come back" >&2
  return 1
}

# Optional relay discovery: take $RELAY_IP if set, else probe each
# RELAY_CANDIDATES (space separated) with a 2 s single-stream iperf3
# from the client until one accepts the port.
find_relay() {
  local ip
  if [ -n "$RELAY_IP" ]; then
    echo "$RELAY_IP"
    return 0
  fi
  for ip in ${RELAY_CANDIDATES:-192.168.1.4 192.168.1.197}; do
    if R2 "iperf3 -c $ip -p $RELAY_PORT -P 1 -t 2" 2>&1 | grep -q "connected"; then
      echo "$ip"
      return 0
    fi
  done
  return 1
}

usage() { # print the leading comment block of a script, minus the '# '
  awk 'NR>1 && /^#/ {sub(/^# ?/, ""); print; next} NR>1 {exit}' "$BENCH_DIR/${1:-bench-common.sh}"
}