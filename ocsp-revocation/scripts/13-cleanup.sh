# Cleanup: stop the responder, put CoreConfig.xml back, restart the TAK Server JVMs without the API property, drop the keys.
. /dev/shm/ocsp-spike/lib.sh
stop_go 2>/dev/null; stop_responder 2>/dev/null
cp $D/CoreConfig.xml.orig /opt/tak/CoreConfig.xml; grep -c enableOCSP /opt/tak/CoreConfig.xml
pkill -TERM -f "takserver.war|takserver-retention.jar|takserver-pm.jar"; for i in $(seq 1 60); do pgrep -f "takserver.war" > /dev/null || break; sleep 1; done
cd /opt/tak && setsid nohup /opt/tak/configureInDocker.sh init > /tmp/tak-restart.log 2>&1 < /dev/null &
for i in $(seq 1 90); do port_open 8089 && port_open 8443 && break; sleep 4; done; echo "8089 and 8443 open after ~$((i*4))s"
sleep 20; echo "java.security.properties in the API JVM: $(tr '\0' ' ' < /proc/$(pgrep -f 'spring.profiles.active=api' | head -1)/cmdline | grep -c java.security.properties)"
echo "spk-n (no longer checked by OCSP): $(fastprobe spk-n)"
rm -f $D/*.key $D/x/*.key /tmp/ocsp-responder; ls $D | head -3
