#!/bin/bash
# C3b, second form: a client whose JVM starts during the freeze (the client task is started 38 s before the freeze, so its
# JVM starts at about the freeze). Records how long the join takes. Run it against a cluster with the failure detection timeout under test.
cd "$(dirname "$0")"; source ./00-env.sh >/dev/null; source ./lib.sh
read -r victim survivor <<< "$(tasks | tr '\n' ' ')"
echo "== freeze with a client joining $(ts) UTC: victim ${victim}, survivor ${survivor}, failure detection timeout ${FD:-600} s"
client="$(run_client 400 keyF)"; echo "$(ts) client task ${client}"
sleep 38
cat > /tmp/freeze.sh <<'EOS'
pkill -STOP -f CommandLineStartup; echo frozen
EOS
timeout 60 aws ecs execute-command --cluster "${CLUSTER}" --task "${victim}" --container ignite --interactive \
  --command "bash -c 'echo $(base64 -w0 /tmp/freeze.sh) | base64 -d | bash'" 2>&1 | grep -a frozen
echo "$(ts) FROZEN"
for i in $(seq 1 90); do client_log "${client}" | grep -q "JOINED" && break; sleep 10; done
echo "== client"; client_log "${client}"
echo "== survivor"; server_log "${survivor}" "$(( $(date +%s) - 900 ))" | grep -a "Topology snapshot" | tail -4 | cut -c1-120
aws ecs stop-task --cluster "${CLUSTER}" --task "${victim}" --reason "study" --query 'task.lastStatus' --output text
aws ecs stop-task --cluster "${CLUSTER}" --task "${client}" --reason "study" --query 'task.lastStatus' --output text
echo DONE
