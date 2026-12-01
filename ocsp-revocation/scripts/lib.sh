# lib.sh - helpers sourced by the phase scripts; runs inside the TAK Server task (Dev).
D=/dev/shm/ocsp-spike; FILES=/opt/tak/certs/files; CA=enrollment-ca-02; PORT=${OCSP_PORT:-2560}
mkdir -p "$D"
ms() { date +%s%3N; }
# probe <name> [port]: TLS 1.2 handshake with the client certificate; prints ACCEPTED or REFUSED (<alert>) and the time in ms
probe() {
  local n=$1 p=${2:-8089} t0 out
  t0=$(ms)
  out=$( (sleep 2) | timeout 10 openssl s_client -tls1_2 -connect localhost:$p -cert "$D/$n.pem" -key "$D/$n.key" 2>&1 )
  if grep -qi "alert" <<<"$out"; then echo "$n:$p REFUSED ($(grep -io 'alert [a-z ]*' <<<"$out" | head -1)) $(( $(ms) - t0 )) ms"
  elif grep -q "Cipher is" <<<"$out"; then echo "$n:$p ACCEPTED $(( $(ms) - t0 )) ms"
  else echo "$n:$p NO-HANDSHAKE $(( $(ms) - t0 )) ms: $(grep -i 'error\|refused\|errno' <<<"$out" | head -1)"; fi
}
# revoke_idx <name> [reason]: what `openssl ca -revoke` writes into the index
revoke_idx() {
  local n=$1 r=${2:-keyCompromise} ser exp sub
  ser=$(openssl x509 -in "$D/$n.pem" -noout -serial | cut -d= -f2)
  exp=$(date -u -d "$(openssl x509 -in "$D/$n.pem" -noout -enddate | cut -d= -f2)" +%y%m%d%H%M%SZ)
  sub=$(openssl x509 -in "$D/$n.pem" -noout -subject -nameopt compat | sed 's/^subject=//')
  if grep -q "$ser" "$D/index.txt"; then echo "$n already revoked in the index"; return 0; fi
  printf 'R\t%s\t%s,%s\t%s\tunknown\t%s\n' "$exp" "$(date -u +%y%m%d%H%M%SZ)" "$r" "$ser" "$sub" >> "$D/index.txt"
  echo "revoked $n serial $ser at $(date -u +%T.%3N)"
}
start_responder() { # [index] [port] [name]
  local idx=${1:-$D/index.txt} port=${2:-$PORT} nm=${3:-responder}
  setsid nohup openssl ocsp -index "$idx" -port "$port" -rsigner "$D/ocsp.pem" -rkey "$D/ocsp.key" -CA "$FILES/enrollment-ca.pem" -timeout 5 -text > "$D/$nm.log" 2>&1 &
  echo $! > "$D/$nm.pid"; sleep 1; kill -0 "$(cat "$D/$nm.pid")" 2>/dev/null && echo "responder $nm up on $port (pid $(cat "$D/$nm.pid"))" || { echo "responder failed"; tail -5 "$D/$nm.log"; }
}
stop_responder() { local nm=${1:-responder}; [ -f "$D/$nm.pid" ] && kill "$(cat "$D/$nm.pid")" 2>/dev/null; rm -f "$D/$nm.pid"; echo "responder $nm stopped"; }
port_open() { (exec 3<>/dev/tcp/127.0.0.1/$1) 2>/dev/null; }
# fastprobe <name> [port]: one handshake, prints ACCEPTED or REFUSED (alert)
fastprobe() {
  local n=$1 p=${2:-8089} out
  out=$(timeout 6 openssl s_client -tls1_2 -connect localhost:$p -cert "$D/$n.pem" -key "$D/$n.key" < /dev/null 2>&1)
  if grep -qi "alert" <<<"$out"; then echo "REFUSED($(grep -io 'alert [a-z ]*' <<<"$out" | head -1 | sed 's/alert //'))"
  elif grep -q "Cipher is" <<<"$out"; then echo ACCEPTED; else echo "NO-HANDSHAKE"; fi
}
# time_to_refusal <name> [limit_s]: from now, probe every 0.5 s until REFUSED
time_to_refusal() {
  local n=$1 lim=${2:-60} t0 r now
  t0=$(ms)
  while :; do
    r=$(fastprobe "$n"); now=$(( $(ms) - t0 ))
    echo "  +${now} ms $n $r"
    case $r in REFUSED*) echo "$n refused after ${now} ms"; return 0;; esac
    [ $now -gt $((lim*1000)) ] && { echo "$n NOT refused within ${lim} s"; return 1; }
    sleep 0.5
  done
}
kms_key_of() { IFS=',' read -ra pairs <<< "$PKI_KMS_CA_KEYS"; for p in "${pairs[@]}"; do [ "${p%%=*}" = "$1" ] && echo "${p#*=}"; done; }
start_go() { # [extra args]  Go responder, Enrollment CA 02 signed through KMS
  setsid nohup /tmp/ocsp-responder -listen 127.0.0.1:$PORT -ca "$FILES/enrollment-ca.pem=$D/index.txt=$(kms_key_of $CA)" "$@" > $D/go-responder.log 2>&1 < /dev/null &
  echo $! > $D/go-responder.pid; sleep 2; kill -0 "$(cat $D/go-responder.pid)" 2>/dev/null && echo "go responder up (pid $(cat $D/go-responder.pid))" || { echo "go responder failed"; tail -5 $D/go-responder.log; }
}
stop_go() { [ -f $D/go-responder.pid ] && kill "$(cat $D/go-responder.pid)" 2>/dev/null; rm -f $D/go-responder.pid; echo "go responder stopped"; }
api() { # method path  (admin certificate, port 8443)
  curl -sk -m 20 -X "$1" --cert-type P12 --cert "$FILES/admin.p12:atakatak" "https://localhost:8443$2"
}
