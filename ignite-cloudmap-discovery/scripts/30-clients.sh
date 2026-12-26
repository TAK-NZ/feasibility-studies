#!/bin/bash
# C4: client A (100 s), client B started 40 s later (60 s). Both configured like TAK Server's cluster mode.
cd "$(dirname "$0")"; source ./00-env.sh >/dev/null; source ./lib.sh
echo "== C4 $(ts) UTC; servers: $(tasks | tr '\n' ' ')"
a="$(run_client 100 keyA)"; echo "$(ts) client A task ${a}"
sleep 40
b="$(run_client 60 keyB)"; echo "$(ts) client B task ${b}"
sleep 120
for c in "${a}" "${b}"; do echo "--- client ${c}"; client_log "${c}"; done
