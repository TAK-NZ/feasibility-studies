#!/bin/bash
# run-on-dev.sh <script> [args...]   run a script inside the Dev TAK Server task through ECS Exec, in the background;
#                                    its output goes to /dev/shm/ocsp-spike/<script>.log
# run-on-dev.sh --log <script>       print that log
# Needs AWS credentials for the Dev account (profile syd). The helper library lib.sh is sent with every script.
# ECS Exec returns the output only when the session ends and the end is not always prompt, so a script runs detached.
set -euo pipefail
export AWS_PROFILE="${AWS_PROFILE:-syd}" AWS_REGION="${AWS_REGION:-ap-southeast-6}"
HERE="$(cd "$(dirname "$0")" && pwd)"
TASK=$(aws ecs list-tasks --cluster TAK-Demo-BaseInfra --service-name TAK-Demo-TakInfra-TakServer --query 'taskArns[0]' --output text | awk -F/ '{print $NF}')
exec_cmd() { timeout "${TIMEOUT:-45}" aws ecs execute-command --cluster TAK-Demo-BaseInfra --task "$TASK" --container TakServer --interactive --command "$1" 2>&1 | grep -a -v "Session Manager\|Starting session\|Exiting\|^$" || true; }
if [ "$1" = "--log" ]; then exec_cmd "bash -c \"cat /dev/shm/ocsp-spike/$2.log 2>&1\""; exit 0; fi
SCRIPT="$1"; shift
PAYLOAD=$(mktemp)
{ echo 'mkdir -p /dev/shm/ocsp-spike; cat > /dev/shm/ocsp-spike/lib.sh <<"LIBEOF"'; cat "$HERE/lib.sh"; echo 'LIBEOF'; cat "$HERE/$SCRIPT"; } > "$PAYLOAD"
B=$(base64 -w0 "$PAYLOAD")
ARGS=$(printf '%q ' "$@")
L=/dev/shm/ocsp-spike/$SCRIPT
exec_cmd "bash -c \"mkdir -p /dev/shm/ocsp-spike; echo $B | base64 -d > $L; setsid nohup bash -c 'bash $L $ARGS > $L.log 2>&1; echo == finished >> $L.log' > /dev/null 2>&1 < /dev/null & sleep 1; echo started $SCRIPT\""
