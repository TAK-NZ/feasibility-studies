#!/bin/bash
# C1: two server tasks started together form one cluster.
cd "$(dirname "$0")"; source ./00-env.sh >/dev/null; source ./lib.sh
echo "== C1 $(ts)"
for t in $(tasks); do echo "task $t"; done
task_info $(tasks)
for t in $(tasks); do echo "--- $t"; server_log "$t"; done
