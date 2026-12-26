#!/bin/bash
# C2 (graceful) and C3 (hard) : replace one server task and watch the topology.
# Usage: 20-replace.sh graceful|hard
cd "$(dirname "$0")"; source ./00-env.sh >/dev/null; source ./lib.sh
mode="${1:?graceful or hard}"
set -u
read -r victim survivor <<< "$(tasks | tr '\n' ' ')"
echo "== ${mode} replacement $(ts) UTC: victim ${victim}, survivor ${survivor}"
echo "before: victim servers=$(last_servers "${victim}"), survivor servers=$(last_servers "${survivor}")"
t0=$(date +%s)
echo "$(ts) STOP (${mode})"
if [ "${mode}" = graceful ]; then
  aws ecs stop-task --cluster "${CLUSTER}" --task "${victim}" --reason "study c2" --query 'task.lastStatus' --output text
else
  cat > /tmp/kill.sh <<'EOS'
pkill -9 -f CommandLineStartup; echo killed
EOS
  timeout 60 aws ecs execute-command --cluster "${CLUSTER}" --task "${victim}" --container ignite --interactive \
    --command "bash -c 'echo $(base64 -w0 /tmp/kill.sh) | base64 -d | bash'" 2>&1 | grep -a killed
fi
client=""
if [ -n "${CLIENT_KEY:-}" ]; then client="$(run_client 200 "${CLIENT_KEY}")"; echo "$(ts) client ${CLIENT_KEY} started right after the stop: ${client}"; fi
new="$(wait_new_server "${victim}" "${survivor}")" || { echo "no replacement"; exit 1; }
echo "$(ts) replacement RUNNING: ${new}"
wait_servers "${survivor}" 2 900
wait_servers "${new}" 2 900
echo "== logs since the stop"
for t in "${survivor}" "${new}"; do echo "--- ${t}"; server_log "${t}" "${t0}" | grep -avE "Failed to resolve address from IP finder"; done
[ -n "${client}" ] && { sleep 150; echo "--- client ${client}"; client_log "${client}"; }
echo "--- victim (last lines)"; server_log "${victim}" "$(( t0 - 60 ))" | tail -5
echo "REPLACED victim=${victim} survivor=${survivor} new=${new}" > /tmp/last-replace.txt
