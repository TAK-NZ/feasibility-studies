#!/usr/bin/env python3
"""Match the phases of a Device Farm run with what the server received.

usage: analyse.py <run.json> <verify.jsonl> [...]

The run.json files come from devicefarm.py, verify.jsonl from the verify command on the server.
"""

import datetime
import json
import sys


def time_of(text):
    # Go writes nanoseconds, Python reads microseconds
    text = text.replace("Z", "+00:00")
    if "." in text:
        head, tail = text.split(".", 1)
        zone = tail[tail.index("+"):]
        text = f"{head}.{tail[:tail.index('+')][:6]:0<6}{zone}"
    return datetime.datetime.fromisoformat(text)


def sessions(path):
    """The last line of every publisher session, keyed by its start."""
    found = {}
    with open(path) as f:
        for line in f:
            record = json.loads(line)
            if record["kind"] in ("session", "progress") and record["klv"]:
                found[record["start"]] = record
    return list(found.values())


def analyse(run_path, verify_path):
    with open(run_path) as f:
        run = json.load(f)
    received = sessions(verify_path)
    print(f"{run['device']}, {run['os']}")
    for phase in run["phases"]:
        # the app starts about 10 s before the phase and is closed a few seconds after it
        start = time_of(phase["start"])
        end = time_of(phase["end"])
        mine = sorted(
            (s for s in received
             if start - datetime.timedelta(seconds=30) <= time_of(s["start"]) < end
             # one that was over before the phase began is left over from the phase before
             and time_of(s["last"]) >= start),
            key=lambda s: s["start"],
        )
        line = f"  {phase['name']:<11} {phase['seconds']:>5} s  sessions {len(mine)}"
        if not mine:
            print(line + "  nothing received")
            continue
        first, last = mine[0], mine[-1]
        klv = sum(s["klv"] for s in mine)
        frames = sum(s["frames"] for s in mine)
        expected = last["lastSeq"] - first["firstSeq"] + 1  # 10 KLV packets and 30 frames per second
        covered = (min(time_of(last["last"]), end) - start).total_seconds() / phase["seconds"]
        # only silences inside the phase: closing the app can leave a late tail after it
        gaps = [g["sec"] for s in mine for g in s.get("gaps") or [] if time_of(g["end"]) <= end]
        print(
            f"{line}  KLV {klv}/{expected} ({100 * klv / expected:.3f}%)"
            f"  bad {sum(s['badKlv'] for s in mine)}"
            f"  frames {frames}/{expected * 3} ({100 * frames / (expected * 3):.3f}%)"
            f"  covered {100 * covered:.1f}%"
            f"  longest gap {max(gaps, default=0):.1f} s"
        )


if __name__ == "__main__":
    for i in range(1, len(sys.argv), 2):
        analyse(sys.argv[i], sys.argv[i + 1])
