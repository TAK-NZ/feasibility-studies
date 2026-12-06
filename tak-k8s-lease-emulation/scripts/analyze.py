#!/usr/bin/env python3
"""Read WORK START/STOP lines of the pod logs (and optional kill times) and report overlap and gaps per work key.
usage: analyze.py <work dir> [--kill pod=epoch_ms ...]"""
import glob, re, sys, collections
d = sys.argv[1]
kills = {a.split("=")[0]: int(a.split("=")[1]) for a in sys.argv[2:] if "=" in a}
ev = []  # (t, kind, key, pod)
for f in glob.glob(d + "/pod*.log"):
    for line in open(f, errors="replace"):
        m = re.search(r"WORK (START|STOP) (\S+) (\S+) (\d+)", line)
        if m: ev.append((int(m.group(4)), m.group(1), m.group(2), m.group(3)))
for pod, t in kills.items(): ev.append((t, "STOP", "*", pod))  # a killed pod holds nothing after the kill
ev.sort()
open_ = collections.defaultdict(dict)   # key -> pod -> start
ivs = collections.defaultdict(list)     # key -> [(start, end, pod)]
maxc = collections.Counter(); overlap_ms = collections.Counter()
last_t = None
for t, kind, key, pod in ev:
    for k in list(open_):
        n = len(open_[k])
        if last_t is not None and n > 1: overlap_ms[k] += t - last_t
        maxc[k] = max(maxc[k], n)
    last_t = t
    keys = [key] if key != "*" else list(open_)
    for k in keys:
        if kind == "START": open_[k][pod] = t
        elif pod in open_[k]:
            ivs[k].append((open_[k].pop(pod), t, pod))
for k in sorted(set(list(ivs) + list(open_))):
    for pod, s in open_[k].items(): ivs[k].append((s, None, pod))
    seq = sorted(ivs[k])
    print(f"{k}: max concurrent holders = {maxc[k]}, time with more than one holder = {overlap_ms[k]} ms")
    prev_end = None
    for s, e, pod in seq:
        gap = f", gap since previous holder stopped {s - prev_end} ms" if prev_end is not None else ""
        print(f"   {pod}: start {s}  stop {e if e else 'still running'}  ({(e - s) / 1000:.1f} s){gap}" if e else f"   {pod}: start {s}  still running{gap}")
        prev_end = e
