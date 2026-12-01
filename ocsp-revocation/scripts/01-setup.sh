# 01-setup.sh - responder signing certificate, test client certificates, a copy of the real index.
. /dev/shm/ocsp-spike/lib.sh 2>/dev/null || true
cd "$D"
cat > ext.cnf <<EXT
[ client ]
basicConstraints=CA:FALSE
keyUsage=critical,digitalSignature,keyEncipherment
extendedKeyUsage=clientAuth
subjectKeyIdentifier=hash
authorityKeyIdentifier=keyid
authorityInfoAccess=OCSP;URI:http://127.0.0.1:$PORT
[ client_noaia ]
basicConstraints=CA:FALSE
keyUsage=critical,digitalSignature,keyEncipherment
extendedKeyUsage=clientAuth
subjectKeyIdentifier=hash
authorityKeyIdentifier=keyid
[ ocsp ]
basicConstraints=CA:FALSE
keyUsage=critical,digitalSignature
extendedKeyUsage=OCSPSigning
subjectKeyIdentifier=hash
authorityKeyIdentifier=keyid
1.3.6.1.5.5.7.48.1.5=ASN1:NULL
EXT
/opt/tak/scripts/kms-ca.sh config > /dev/null 2>&1
mk() { # name section
  openssl req -new -newkey rsa:2048 -nodes -keyout "$1.key" -subj "/O=TAK/OU=TAK Unit/CN=$1" -out "$1.csr" 2> /dev/null
  /opt/tak/scripts/kms-ca.sh sign "$CA" "$FILES/enrollment-ca.pem" "$1.csr" "$1.pem" 30 "$2" "$D/ext.cnf" > "$1.sign.log" 2>&1 || { echo "sign $1 failed"; tail -3 "$1.sign.log"; }
}
[ -f ocsp.pem ] || mk ocsp ocsp
for n in "$@"; do case $n in *-noaia) mk "$n" client_noaia ;; *) mk "$n" client ;; esac; done
[ -f index.txt ] || { cp "$FILES/crl/db/$CA/index.txt" index.txt; cp "$FILES/crl/db/$CA/index.txt.attr" index.txt.attr; }
ls "$D"/*.pem | xargs -n1 basename
openssl x509 -in "$D/${1}.pem" -noout -ext authorityInfoAccess,extendedKeyUsage -serial -issuer 2>&1 | head -8
