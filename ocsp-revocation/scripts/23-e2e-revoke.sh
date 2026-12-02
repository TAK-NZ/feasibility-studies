# End to end on Dev with certificates issued by the real signer: revoke-cert.sh --no-restart, no TAK Server restart.
. /dev/shm/ocsp-spike/lib.sh
echo "before: e2e-a 8089 $(fastprobe e2e-a 8089), 8443 $(fastprobe e2e-a 8443); e2e-b 8089 $(fastprobe e2e-b 8089), 8443 $(fastprobe e2e-b 8443); e2e-c 8089 $(fastprobe e2e-c 8089)"
( sleep 120 | openssl s_client -tls1_2 -connect localhost:8089 -cert $D/e2e-b.pem -key $D/e2e-b.key > $D/hold-b.log 2>&1 ) &
sleep 6; echo "held connection of e2e-b: $(pgrep -f 's_client.*e2e-b' > /dev/null && echo open || echo closed)"
api GET /Marti/api/subscriptions/all | python3 -c "
import sys,json
for s in json.load(sys.stdin)['data']:
    if 'e2e-' in (s.get('dn') or ''): print('subscription:', s.get('subscriptionUid'), s.get('dn'))"
echo "== revoke e2e-b with the real script (no restart)"
T0=$(ms); /opt/tak/scripts/revoke-cert.sh $D/e2e-b.pem --reason keyCompromise --no-restart 2>&1 | tail -8; echo "revoke-cert.sh took $(( $(ms) - T0 )) ms"
echo "after:  e2e-b 8089 $(fastprobe e2e-b 8089), 8443 $(fastprobe e2e-b 8443)"
echo "        e2e-a 8089 $(fastprobe e2e-a 8089), 8443 $(fastprobe e2e-a 8443); e2e-c 8089 $(fastprobe e2e-c 8089)"
sleep 1; echo "held connection of e2e-b after the script: $(pgrep -f 's_client.*e2e-b' > /dev/null && echo STILL-OPEN || echo closed)"
echo "== CRL and index hold the serial"
S=$(openssl x509 -in $D/e2e-b.pem -noout -serial | cut -d= -f2); echo "serial $S"
openssl crl -in $FILES/crl/enrollment-ca-02.crl -noout -text | grep -c "Serial Number: $S"; grep -c "$S" $FILES/crl/db/enrollment-ca-02/index.txt
echo "== responder health probe (as the start script does it)"
timeout 15 openssl ocsp -issuer $FILES/enrollment-ca.pem -serial 0x1 -url http://127.0.0.1:2560 -CAfile $FILES/enrollment-ca.pem -no_nonce -timeout 10 2>&1 | grep -E "Response verify|0x1:"
echo "== TAK Server processes were not restarted"; ps -eo pid,etime,args | grep "[t]akserver.war" | awk '{print $1, $2}' | head -3
