#!/usr/bin/env python3
# Compute per-window busy cores from a matrix results file.
# Busy cores = sum over cpu0-3 of user+system+irq+softirq tick deltas,
# divided by HZ (100 on the BE7000 kernel) times the window seconds.
# One output row per iperf3 window: never average several runs into one
# number, each [SUM] line is its own measurement.
# Windows are consecutive sample triples (pre, mid, post) per pair/state:
# pre->mid is DL, mid->post is UL.
# Usage: analyze-busy-cores.py RESULTS.txt [HZ]
import re, sys

path = sys.argv[1] if len(sys.argv) > 1 else "fw4-hw-matrix-results.txt"
hz_arg = float(sys.argv[2]) if len(sys.argv) > 2 else 100.0
lines = open(path).read().splitlines()

samples = []  # {"t", "cpu": [[10 fields] x4], "netrx", "pair", "state"}
pair = state = "?"
i = 0
while i < len(lines):
    l = lines[i]
    m = re.match(r"### pair (\S+) state=(\S+)", l)
    if m:
        pair, state = m.group(1), m.group(2)
    if re.fullmatch(r"\d{10}", l.strip()):
        cur = {"t": int(l.strip()), "cpu": [], "netrx": None, "pair": pair, "state": state}
        i += 1
        while i < len(lines) and lines[i].startswith("cpu"):
            f = [int(x) for x in lines[i].split()[1:11]]
            while len(f) < 10:
                f.append(0)
            cur["cpu"].append(f)
            i += 1
        if i < len(lines) and lines[i].lstrip().startswith("NET_RX:"):
            cur["netrx"] = [int(x) for x in lines[i].split()[1:5]]
            i += 1
        if cur["cpu"]:
            samples.append(cur)
        continue
    i += 1

if len(samples) < 3:
    sys.exit(f"need at least 3 samples with cpu rows, found {len(samples)} in {path}")

# calibrate HZ from total tick sums across the full span, use it when
# close to the argument (the kernel tick rate is fixed, this only checks it)
t0, t1 = samples[0]["t"], samples[-1]["t"]
total = lambda s: sum(sum(f) for f in s["cpu"])
hz_cal = (total(samples[-1]) - total(samples[0])) / (t1 - t0) / len(samples[0]["cpu"])
hz = round(hz_cal / 10) * 10 if abs(hz_cal - hz_arg) < 30 else hz_cal
print(f"window span {t1-t0}s, calibrated HZ={hz:.1f} (per-cpu avg)")

def busy_cores(a, b):
    busy = 0
    for c in range(min(4, len(a["cpu"]))):
        d = [b["cpu"][c][k] - a["cpu"][c][k] for k in range(8)]
        busy += d[0] + d[2] + d[5] + d[6]  # user+system+irq+softirq
    return busy / (hz * (b["t"] - a["t"]))

print(f"{'pair':>4} {'state':>5} {'dir':>3} {'dur':>5} {'cores_busy':>10} {'NET_RX_d':>9}")
for idx in range(0, len(samples) - 2, 3):
    pre, mid, post = samples[idx:idx + 3]
    if not (pre["pair"] == mid["pair"] == post["pair"] and pre["state"] == post["state"]):
        continue  # triple must belong to one pair/state block
    for wname, a, b in (("DL", pre, mid), ("UL", mid, post)):
        dt = b["t"] - a["t"]
        netrx = ""
        if a["netrx"] and b["netrx"]:
            netrx = str(sum(b["netrx"][c] - a["netrx"][c] for c in range(min(4, len(a["netrx"])))))
        print(f"{pre['pair']:>4} {pre['state']:>5} {wname:>3} {dt:>5} {busy_cores(a, b):>10.3f} {netrx:>9}")

# throughput: every [SUM] receiver line, in file order
sums = [l for l in lines if "[SUM]" in l and "receiver" in l]
for l in sums:
    m = re.search(r"([\d.]+) Mbits/sec", l)
    if m:
        print(f"receiver Mbps: {m.group(1)}  ({l.strip()})")