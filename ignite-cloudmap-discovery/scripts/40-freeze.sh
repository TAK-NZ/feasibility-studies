#!/bin/bash
# C3b (recorded, no pass/fail): a frozen server (SIGSTOP of the JVM: sockets stay open, nothing answers), the failure that only
# the failure detection timeout catches. What does the survivor see, and does a client that starts during the freeze join?
cd "$(dirname "$0")"; source ./00-env.sh >/dev/null; source ./lib.sh
read -r victim survivor <<< "$(tasks | tr '\n' ' ')"
echo "== freeze $(ts) UTC: victim ${victim}, survivor ${survivor}; failure detection timeout ${FD:-600} s"
cat > /tmp/freeze.sh <<'EOS'
pkill -STOP -f CommandLineStartup; echo frozen
EOS
timeout 60 aws ecs execute-command --cluster "${CLUSTER}" --task "${victim}" --container ignite --interactive \
  --command "bash -c 'echo $(base64 -w0 /tmp/freeze.sh) | base64 -d | bash'" 2>&1 | grep -a frozen
t0=$(date +%s); echo "$(ts) FROZEN"
sleep 30
client="$(run_client 1200 keyE)"; echo "$(ts) client keyE started 30 s after the freeze: ${client}"
end=$(( t0 + 1500 ))
while [ "$(date +%s)" -lt "${end}" ]; do
  s="$(last_servers "${survivor}")"
  if [ "${s}" = 1 ]; then echo "$(ts) survivor shows servers=1 (dropped the frozen node), $(( $(date +%s) - t0 )) s after the freeze"; break; fi
  sleep 10
done
echo "== survivor"; server_log "${survivor}" "${t0}" | grep -avE "Failed to resolve address" | cut -c1-230
echo "== client so far"; client_log "${client}"
echo "$(ts) now stop the frozen task and wait for the replacement"
aws ecs stop-task --cluster "${CLUSTER}" --task "${victim}" --reason "study c3b" --query 'task.lastStatus' --output text
new="$(wait_new_server "${victim}" "${survivor}")"; echo "$(ts) replacement RUNNING: ${new}"
wait_servers "${new}" 2 600
echo "== client at the end"; sleep 60; client_log "${client}"
echo "== replacement"; server_log "${new}" "${t0}" | grep -avE "Failed to resolve address" | cut -c1-230
echo DONE
