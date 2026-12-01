# C9: set ocsp.enable=true in the API JVM only (-Djava.security.properties), restart that JVM, test port 8443.
. /dev/shm/ocsp-spike/lib.sh
echo 'ocsp.enable=true' > $D/api.security
PID=$(pgrep -f "spring.profiles.active=api" | head -1); echo "api pid $PID"
ARGS=$(tr '\0' '\n' < /proc/$PID/cmdline | sed 's#^takserver.war$#-Djava.security.properties='$D'/api.security\ntakserver.war#' | tr '\n' ' ')
echo "$ARGS" | grep -o "java.security.properties=[^ ]*"
kill -TERM $PID; for i in $(seq 1 60); do kill -0 $PID 2>/dev/null || break; sleep 1; done; echo "old api JVM gone after ${i}s"
cd /opt/tak; . ./setenv.sh 2>/dev/null
setsid nohup $ARGS > $D/api-restart.log 2>&1 < /dev/null &
for i in $(seq 1 90); do port_open 8443 && break; sleep 4; done; echo "8443 open after ~$((i*4))s"; sleep 30
echo "responder requests so far: $(grep -ac serial= $D/go-responder.log)"
echo "8443 valid spk-n: $(fastprobe spk-n 8443)"; sleep 1
echo "responder requests after an 8443 probe: $(grep -ac serial= $D/go-responder.log)"
echo "== revoke spk-o in the index, probe 8443 every 0.5 s"
revoke_idx spk-o; t0=$(ms)
for i in $(seq 1 60); do r=$(fastprobe spk-o 8443); echo "  +$(( $(ms) - t0 )) ms $r"; case $r in REFUSED*) break;; esac; sleep 0.5; done
echo "8443 already-revoked spk-a: $(fastprobe spk-a 8443)"
echo "8089 still refuses spk-o: $(fastprobe spk-o 8089)"
