# Phase 1: responder on, enableOCSP="true" on the main <tls> element, restart the TAK Server JVMs (config, messaging, api).
. /dev/shm/ocsp-spike/lib.sh
CC=/opt/tak/CoreConfig.xml
[ -f $D/CoreConfig.xml.orig ] || cp $CC $D/CoreConfig.xml.orig
if ! grep -q 'enableOCSP="true"' $CC; then
  sed -i '/truststoreFile="\/opt\/tak\/certs\/files\/truststore-intermediate-ca.jks"/ s/<tls /<tls enableOCSP="true" /' $CC
fi
grep -c 'enableOCSP="true"' $CC; grep -o '<tls enableOCSP="true"[^>]\{0,60\}' $CC
stop_responder 2>/dev/null; start_responder
pkill -TERM -f "takserver.war|takserver-retention.jar|takserver-pm.jar"; for i in $(seq 1 60); do pgrep -f "takserver.war" > /dev/null || break; sleep 1; done
echo "old JVMs gone after ${i}s at $(date -u +%T)"
cd /opt/tak && setsid nohup /opt/tak/configureInDocker.sh init > $D/tak-restart.log 2>&1 < /dev/null &
for i in $(seq 1 90); do port_open 8089 && break; sleep 4; done
echo "8089 listening after ~$((i*4))s at $(date -u +%T)"; sleep 20
echo "== OCSP on: spk-a revoked in the index (CRL does not list it)"; probe spk-a
echo "== valid with AIA"; probe spk-b
echo "== valid without AIA"; probe spk-c-noaia
echo "== responder log (last request)"; tail -25 $D/responder.log
