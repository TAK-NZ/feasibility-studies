# Phase 5: (C5) port 8443, (C3b) unresponsive responder with a long limit, (C6) 50 concurrent handshakes,
# (C7) KMS-signed response verifies and its latency, (C8) two CAs behind one responder.
. /dev/shm/ocsp-spike/lib.sh
stop_go 2>/dev/null; start_go; : > $D/go-responder.log
echo "=== C5: port 8443 (spk-a is revoked in the index; the CRL does not list it)"
echo "8443 spk-a: $(fastprobe spk-a 8443)"; echo "8443 spk-m (valid): $(fastprobe spk-m 8443)"
echo "requests that 8443 sent to the responder:"; grep -c serial= $D/go-responder.log
echo "=== C3b with a 45 s limit: responder stopped with SIGSTOP"
kill -STOP $(cat $D/go-responder.pid)
t0=$(ms); out=$(timeout 45 openssl s_client -tls1_2 -connect localhost:8089 -cert $D/spk-l.pem -key $D/spk-l.key < /dev/null 2>&1); echo "valid spk-l: $(grep -q 'Cipher is' <<<"$out" && echo ACCEPTED || echo "no handshake: $(grep -io 'alert [a-z ]*' <<<"$out" | head -1)") after $(( $(ms) - t0 )) ms"
t0=$(ms); out=$(timeout 45 openssl s_client -tls1_2 -connect localhost:8089 -cert $D/spk-a.pem -key $D/spk-a.key < /dev/null 2>&1); echo "revoked spk-a: $(grep -q 'Cipher is' <<<"$out" && echo ACCEPTED || echo "no handshake: $(grep -io 'alert [a-z ]*' <<<"$out" | head -1)") after $(( $(ms) - t0 )) ms"
kill -CONT $(cat $D/go-responder.pid); sleep 2; : > $D/go-responder.log
echo "=== C6: 50 simultaneous new connections with the valid certificate spk-m"
t0=$(ms); rm -f $D/c6.*; for i in $(seq 1 50); do ( s=$(ms); r=$(fastprobe spk-m); echo "$r $(( $(ms) - s ))" > $D/c6.$i ) & done; wait
echo "wall $(( $(ms) - t0 )) ms"; cat $D/c6.* | awk '{c[$1]++; t[NR]=$2} END {for (k in c) print k, c[k]; n=asort(t); print "handshake ms: min", t[1], "median", t[int(n/2)], "max", t[n]}'
echo "=== C7: sign latency of the last requests (ms), and a response checked with openssl"
grep -o 'sign_ms=[0-9]*' $D/go-responder.log | cut -d= -f2 | sort -n | awk '{a[NR]=$1} END {print "n="NR, "p50="a[int(NR*0.5)], "p95="a[int(NR*0.95)], "max="a[NR]}'
openssl ocsp -issuer $FILES/enrollment-ca.pem -cert $D/spk-m.pem -url http://127.0.0.1:$PORT -CAfile $FILES/enrollment-ca.pem -VAfile $FILES/enrollment-ca.pem 2>&1 | head -6
openssl ocsp -issuer $FILES/enrollment-ca.pem -cert $D/spk-a.pem -url http://127.0.0.1:$PORT -CAfile $FILES/enrollment-ca.pem -VAfile $FILES/enrollment-ca.pem 2>&1 | head -6
