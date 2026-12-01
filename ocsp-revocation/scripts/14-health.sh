. /dev/shm/ocsp-spike/lib.sh
api GET /Marti/api/subscriptions/all | head -c 120; echo
echo "CoreConfig OCSP: $(grep -c enableOCSP /opt/tak/CoreConfig.xml)"; pgrep -fc "takserver.war"
