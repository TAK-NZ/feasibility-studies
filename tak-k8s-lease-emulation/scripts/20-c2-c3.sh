#!/usr/bin/env bash
# C2 (exclusivity) and C3 (failover after kill -9). Two pods; after KILL_AT seconds the current holder is killed; a third pod joins afterwards.
# usage: 20-c2-c3.sh [lease seconds=15] [run seconds=420] [kill at=200]
set -uo pipefail
source "$(dirname "$0")/lib.sh"
LEASE=${1:-15}; RUN=${2:-420}; KILL_AT=${3:-200}
cd "$STUDY"; rm -f work/pod*.log; : > work/emulator.log; stop_emulator; start_emulator 8443
docker rm -f podA podB podC >/dev/null 2>&1 || true
pod podA $LEASE $RUN; pod podB $LEASE $RUN
echo "started A and B at $(date +%s%3N)"
sleep $KILL_AT
HOLDER=$(grep -h "WORK START" work/podA.log work/podB.log | sort -k5 -n | tail -1 | awk '{print $4}')
KT=$(date +%s%3N); docker kill "$HOLDER" >/dev/null; echo "killed $HOLDER at $KT"
sleep 5; pod podC $LEASE $((RUN - KILL_AT - 5))
sleep $((RUN - KILL_AT + 10))
python3 scripts/analyze.py work --kill "$HOLDER=$KT" | tee results/c2-c3.txt
echo "kill: $HOLDER at $KT" >> results/c2-c3.txt
cp work/emulator.log results/c2-c3-emulator.log; grep -h "WORK\|POD" work/pod*.log > results/c2-c3-pods.log
stop_emulator
