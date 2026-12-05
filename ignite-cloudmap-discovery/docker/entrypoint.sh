#!/bin/bash
# Server task: log what DNS says about the discovery name whenever it changes, then run the stock ignite.sh.
# DISCOVERY_HOST is the Cloud Map name, DISCOVERY_ADDR is "<name>:47500..47600".
: "${DISCOVERY_HOST:?}" "${DISCOVERY_ADDR:?}"
export JVM_OPTS="${JVM_OPTS:--Xms512m -Xmx1g -server -Djava.net.preferIPv4Stack=true}"
(
  prev="?"
  while true; do
    cur="$(getent ahostsv4 "${DISCOVERY_HOST}" | awk '{print $1}' | sort -u | tr '\n' ' ')"
    if [ "${cur}" != "${prev}" ]; then
      echo "DNS $(date -u +%H:%M:%S.%3N) ${DISCOVERY_HOST} -> ${cur:-(no answer)}"
      prev="${cur}"
    fi
    sleep 1
  done
) &
# Run 2 step (see REPORT.md, C1): Ignite checks once, at start, whether the discovery name resolves to this node's own
# address. A non-shared IP finder only lets a node form a new cluster when it does; the Cloud Map record of a task appears
# some seconds after the process starts. So wait until the name resolves to our own address before starting Ignite.
# WAIT_FOR_OWN_ADDRESS=0 switches this off (run 1).
if [ "${WAIT_FOR_OWN_ADDRESS:-1}" = "1" ]; then
  own="$(hostname -i | awk '{print $1}')"
  waited=0
  until getent ahostsv4 "${DISCOVERY_HOST}" | awk '{print $1}' | grep -qx "${own}"; do
    sleep 1; waited=$((waited + 1))
    [ "${waited}" -ge "${DNS_WAIT_SECONDS:-180}" ] && { echo "STUDY gave up waiting for ${own} in DNS after ${waited} s"; break; }
  done
  echo "STUDY $(date -u +%H:%M:%S.%3N) own address ${own} is in DNS after ${waited} s"
fi
echo "STUDY started $(date -u +%H:%M:%S.%3N) own address $(hostname -i)"
exec /opt/ignite/bin/ignite.sh /config/server.xml
