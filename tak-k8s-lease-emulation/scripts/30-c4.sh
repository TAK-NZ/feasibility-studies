#!/usr/bin/env bash
# C4 and the state-loss part of C7: two pods hold one work item; the emulator is stopped for OUTAGE seconds and started again with EMPTY state.
# usage: 30-c4.sh [lease seconds=15] [run seconds=330] [outage at=120] [outage seconds=60]
set -uo pipefail
source "$(dirname "$0")/lib.sh"
LEASE=${1:-15}; RUN=${2:-330}; AT=${3:-120}; OUT=${4:-60}
cd "$STUDY"; rm -f work/pod*.log; : > work/emulator.log; stop_emulator; start_emulator 8443
docker rm -f podA podB >/dev/null 2>&1 || true
pod podA $LEASE $RUN; pod podB $LEASE $RUN
echo "started at $(date +%s%3N)"
sleep $AT
echo "holder before outage: $(grep -h 'WORK START' work/podA.log work/podB.log | tail -1)"
T1=$(date +%s%3N); stop_emulator; echo "emulator stopped at $T1"
sleep $OUT
T2=$(date +%s%3N); : >> work/emulator.log; echo "--- restart with empty state" >> work/emulator.log; start_emulator 8443; echo "emulator started at $T2"
sleep $((RUN - AT - OUT + 10))
echo "== events (epoch ms; stop=$T1 start=$T2)"; grep -h "WORK" work/podA.log work/podB.log | sort -k5 -n
python3 scripts/analyze.py work | tee results/c4.txt
echo "emulator stopped $T1, started $T2" >> results/c4.txt
grep -h "WORK\|POD" work/pod*.log > results/c4-pods.log; grep -hiE "WARN|ERROR" work/podA.log work/podB.log | cut -c1-200 | sort | uniq -c | sort -rn | head -10 > results/c4-warnings.txt
stop_emulator
