#!/bin/bash
# Helpers for the study scripts. Source after 00-env.sh.
CLUSTER=ignite-spike
SERVICE=ignite
LOG_GROUP=/ignite-spike
ts() { date -u +%H:%M:%S; }
tasks() { aws ecs list-tasks --cluster "${CLUSTER}" --service-name "${SERVICE}" --query 'taskArns[]' --output text | tr '\t' '\n' | awk -F/ '{print $NF}'; }
# task id, private IP, status, startedAt
task_info() {
  aws ecs describe-tasks --cluster "${CLUSTER}" --tasks "$@" \
    --query 'tasks[].[taskArn,attachments[0].details[?name==`privateIPv4Address`]|[0].value,lastStatus,startedAt]' --output text | sed 's#arn:[^ ]*/##'
}
# log lines of a task: server_log <task id> [start epoch seconds]
server_log() {
  aws logs filter-log-events --log-group-name "${LOG_GROUP}" --log-stream-names "server/ignite/$1" \
    --start-time "$(( ${2:-0} * 1000 ))" --query 'events[].message' --output text 2>/dev/null | tr '\t' '\n' | grep -aE "Topology snapshot|^DNS|^STUDY|Exception|Failed|failed|Node FAILED|left" | cut -c1-230
}
# topology lines only, with the log timestamps
topo() { server_log "$@" | grep -a "Topology snapshot"; }
last_servers() { topo "$1" | tail -1 | sed -E 's/.*servers=([0-9]+).*/\1/'; }
# --- client tasks (C4, C5) and replacement runs (C2, C3) ---
CLIENT_FAMILY() { aws cloudformation describe-stacks --stack-name IgniteDiscoverySpike --query 'Stacks[0].Outputs[?OutputKey==`ClientTaskDefinition`].OutputValue' --output text; }
SG_ID() { aws cloudformation describe-stacks --stack-name IgniteDiscoverySpike --query 'Stacks[0].Outputs[?OutputKey==`SecurityGroupId`].OutputValue' --output text; }
# run_client <seconds> <key> -> prints the task id
run_client() {
  aws ecs run-task --cluster "${CLUSTER}" --launch-type FARGATE --task-definition "$(CLIENT_FAMILY)" \
    --network-configuration "awsvpcConfiguration={subnets=[${SUBNET_A},${SUBNET_B}],securityGroups=[$(SG_ID)],assignPublicIp=DISABLED}" \
    --overrides "{\"containerOverrides\":[{\"name\":\"client\",\"command\":[\"$1\",\"$2\"]}]}" \
    --query 'tasks[0].taskArn' --output text | awk -F/ '{print $NF}'
}
client_log() {
  aws logs filter-log-events --log-group-name "${LOG_GROUP}" --log-stream-names "client/client/$1" \
    --query 'events[].message' --output text 2>/dev/null | tr '\t' '\n' | grep -aE "^CLIENT|Exception|ERROR" | cut -c1-230
}
# wait_new_server <old ids...>: prints the id of a RUNNING server task that is not in the list (waits up to 10 min)
wait_new_server() {
  for i in $(seq 1 120); do
    for t in $(tasks); do
      case " $* " in *" $t "*) continue;; esac
      st=$(aws ecs describe-tasks --cluster "${CLUSTER}" --tasks "$t" --query 'tasks[0].lastStatus' --output text)
      [ "$st" = RUNNING ] && { echo "$t"; return 0; }
    done
    sleep 5
  done
  return 1
}
# wait_servers <task id> <n> <max seconds>: waits until the last topology line of the task shows servers=n
wait_servers() {
  local end=$(( $(date +%s) + $3 ))
  while [ "$(date +%s)" -lt "${end}" ]; do
    [ "$(last_servers "$1")" = "$2" ] && { echo "$(ts) $1 shows servers=$2"; return 0; }
    sleep 5
  done
  echo "$(ts) $1 did NOT show servers=$2 within $3 s"; return 1
}
