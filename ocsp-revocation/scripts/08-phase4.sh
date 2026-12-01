# Phase 4: (C3) responder stopped, then unresponsive (SIGSTOP); (C4) drop a live connection through the API.
. /dev/shm/ocsp-spike/lib.sh
echo "=== C3a: responder stopped (connection refused on 2560); spk-i revoked in the index"
stop_go; revoke_idx spk-i; echo "spk-i: $(probe spk-i)"
echo "=== responder back"; start_go; echo "spk-i: $(fastprobe spk-i)"
echo "=== C3b: responder alive but not answering (SIGSTOP); spk-k revoked in the index"
revoke_idx spk-k; kill -STOP $(cat $D/go-responder.pid)
t0=$(ms); r=$(fastprobe spk-k); echo "spk-k: $r after $(( $(ms) - t0 )) ms (valid cert spk-l: $(fastprobe spk-l) )"
kill -CONT $(cat $D/go-responder.pid); sleep 1; echo "after SIGCONT spk-k: $(fastprobe spk-k)"
echo "=== C4: live connection of spk-j, revoke, kick through the API"
( sleep 90 | openssl s_client -tls1_2 -connect localhost:8089 -cert $D/spk-j.pem -key $D/spk-j.key > $D/hold-j.log 2>&1 ) &
sleep 4; echo "held connection alive: $(pgrep -f 's_client.*spk-j' > /dev/null && echo yes || echo no)"
api GET /Marti/api/subscriptions/all | python3 -c "
import sys,json
d=json.load(sys.stdin)
for s in d['data']:
    if 'spk-' in (s.get('dn') or '')+(s.get('username') or ''): print('subscription:',s.get('subscriptionUid'),s.get('dn'),s.get('username'))
" | tee $D/subs.txt
revoke_idx spk-j; sleep 3
echo "live connection after revoke (no kick): $(pgrep -f 's_client.*spk-j' > /dev/null && echo still-open || echo closed)"
UID_J=$(grep -o 'subscription: [^ ]*' $D/subs.txt | head -1 | awk '{print $2}')
echo "kick uid=$UID_J"; t0=$(ms); api DELETE "/Marti/api/subscriptions/delete/$UID_J"; echo
for i in $(seq 1 30); do pgrep -f 's_client.*spk-j' > /dev/null || break; sleep 0.5; done
echo "connection closed $(( $(ms) - t0 )) ms after the kick call; new connection: $(fastprobe spk-j)"
