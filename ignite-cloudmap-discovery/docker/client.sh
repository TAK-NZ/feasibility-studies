#!/bin/bash
# Client task: Ignite client configured like TAK Server's cluster mode. Arguments: <seconds to stay> <cache key>.
# Same --add-opens list as bin/ignite.sh for Java 17.
: "${DISCOVERY_HOST:?}" "${DISCOVERY_ADDR:?}"
. /opt/ignite/bin/include/jvmdefaults.sh
OPTS="$(getJavaSpecificOpts 17 "")"
cd /opt/study
# shellcheck disable=SC2086
exec java ${OPTS} -Djava.net.preferIPv4Stack=true -DIGNITE_QUIET=false -DIGNITE_UPDATE_NOTIFIER=false \
  -cp "/opt/ignite/libs/*:/opt/ignite/libs/ignite-spring/*:/opt/ignite/libs/ignite-indexing/*" \
  Client.java "${DISCOVERY_ADDR}" "${1:-120}" "${2:-key}"
