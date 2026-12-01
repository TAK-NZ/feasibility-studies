# Phase 6 (C8): two Enrollment CAs behind one responder. CA 02 is the real one (KMS key); the second is a throwaway
# software CA made here, because Dev's Enrollment CA 01 cannot issue (its key is not in KMS).
. /dev/shm/ocsp-spike/lib.sh
cd $D; X=$D/x
mkdir -p $X; openssl genpkey -algorithm RSA -pkeyopt rsa_keygen_bits:2048 -out $X/ca.key 2> /dev/null
openssl req -x509 -new -key $X/ca.key -subj "/O=TAK.NZ/CN=Throwaway Enrollment CA 01" -days 5 -out $X/ca.pem -addext "basicConstraints=critical,CA:TRUE,pathlen:0" -addext "keyUsage=critical,keyCertSign,cRLSign" 2> /dev/null
for n in x-good x-bad; do openssl req -new -newkey rsa:2048 -nodes -keyout $X/$n.key -subj "/O=TAK/CN=$n" -out $X/$n.csr 2> /dev/null
  openssl x509 -req -in $X/$n.csr -CA $X/ca.pem -CAkey $X/ca.key -CAcreateserial -out $X/$n.pem -days 2 2> /dev/null; done
S=$(openssl x509 -in $X/x-bad.pem -noout -serial | cut -d= -f2)
printf 'R\t261231000000Z\t261201000000Z,keyCompromise\t%s\tunknown\t/O=TAK/CN=x-bad\n' $S > $X/index.txt; cp index.txt.attr $X/index.txt.attr
stop_go; start_go -ca "$X/ca.pem=$X/index.txt=$X/ca.key"; : > $D/go-responder.log
q() { openssl ocsp -issuer $2 -cert $1 -url http://127.0.0.1:$PORT -CAfile $2 -VAfile $2 -no_nonce 2>&1 | grep -E "^$1: |Response verify|Cert Status" | tr '\n' ' '; echo; }
echo "CA 02 (KMS), valid spk-m:"; q $D/spk-m.pem $FILES/enrollment-ca.pem
echo "CA 02 (KMS), revoked spk-a:"; q $D/spk-a.pem $FILES/enrollment-ca.pem
echo "second CA (software key), valid x-good:"; q $X/x-good.pem $X/ca.pem
echo "second CA (software key), revoked x-bad:"; q $X/x-bad.pem $X/ca.pem
echo "== log"; cat $D/go-responder.log | tail -8
stop_go; start_go
