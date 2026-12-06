#!/usr/bin/env bash
# Copy the jars the harness needs out of takserver.war of the TAK Server 5.9 docker bundle. Usage: 11-extract-jars.sh <takserver.war>
set -euo pipefail
WAR=${1:?path to takserver.war}
cd "$(dirname "$0")/.."; mkdir -p work/lib
for p in takserver-common json-smart accessors-smart asm slf4j-api logback-classic logback-core ignite-core ignite-kubernetes guava failureaccess jackson-databind jackson-core jackson-annotations; do
  unzip -oqj "$WAR" "WEB-INF/lib/$p-*.jar" -d work/lib 2>/dev/null || true
done
ls work/lib
