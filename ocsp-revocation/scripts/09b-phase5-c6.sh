# Phase 5 (rerun of the C6 and C7 part): the first run blocked on `wait`, which also waited for the responder started
# in the same shell. C5 and C3b of that run are in the report.
. /dev/shm/ocsp-spike/lib.sh
pkill -f 09-phase5.sh; stop_go 2>/dev/null; start_go; : > $D/go-responder.log
echo "=== C6: 50 simultaneous new connections with the valid certificate spk-m"
t0=$(ms); rm -f $D/c6.*; P=""; for i in $(seq 1 50); do ( s=$(ms); r=$(fastprobe spk-m); echo "$r $(( $(ms) - s ))" > $D/c6.$i ) & P="$P $!"; done; wait $P
echo "wall $(( $(ms) - t0 )) ms"; cat $D/c6.* | awk '{c[$1]++; t[NR]=$2} END {for (k in c) print k, c[k]; n=asort(t); print "handshake ms: min", t[1], "median", t[int(n/2)], "max", t[n]}'
echo "=== C7: sign latency of the last requests (ms), and a response checked with openssl"
grep -o 'sign_ms=[0-9]*' $D/go-responder.log | cut -d= -f2 | sort -n | awk '{a[NR]=$1} END {print "n="NR, "p50="a[int(NR*0.5)], "p95="a[int(NR*0.95)], "max="a[NR]}'
openssl ocsp -issuer $FILES/enrollment-ca.pem -cert $D/spk-m.pem -url http://127.0.0.1:$PORT -CAfile $FILES/enrollment-ca.pem -VAfile $FILES/enrollment-ca.pem 2>&1 | head -6
openssl ocsp -issuer $FILES/enrollment-ca.pem -cert $D/spk-a.pem -url http://127.0.0.1:$PORT -CAfile $FILES/enrollment-ca.pem -VAfile $FILES/enrollment-ca.pem 2>&1 | head -6
