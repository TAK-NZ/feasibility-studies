# End-to-end check of the built feature on Dev (part 1): state of the new task, then a real enrolment through TAK Server.
. /dev/shm/ocsp-spike/lib.sh
echo "== task state"
echo "PKI_ENROLLMENT_OCSP=$PKI_ENROLLMENT_OCSP"
grep -o 'keymanager="SunX509"[^>]*>' /opt/tak/CoreConfig.xml | head -1
cat /opt/tak/ocsp-api.security
echo "api JVM: $(tr '\0' ' ' < /proc/$(pgrep -f 'spring.profiles.active=api' | head -1)/cmdline | grep -o 'java.security.properties=[^ ]*')"
echo "signer: $(tr '\0' ' ' < /proc/$(pgrep -f '/opt/tak/bin/enrollment-signer' | head -1)/cmdline | grep -o -- '-ocsp[^ ]* [^ ]*' | tr '\n' ' ')"
port_open 2560 && echo "2560 open" || echo "2560 CLOSED"
echo "== enrol through TAK Server (signClient/v2 with the admin certificate)"
cd $D; openssl req -new -newkey rsa:2048 -nodes -keyout e2e1.key -subj "/O=TAK/OU=TAK Unit/CN=e2e-user1" -out e2e1.csr 2> /dev/null
curl -sk -m 30 --cert-type P12 --cert $FILES/admin.p12:atakatak -X POST -H 'Accept: application/json' --data-binary @e2e1.csr "https://localhost:8443/Marti/api/tls/signClient/v2?clientUid=e2e-user1&version=3" > e2e1.json; head -c 300 e2e1.json; echo
python3 - <<'PY'
import json
d=json.load(open('/dev/shm/ocsp-spike/e2e1.json'))
c=d['signedCert'].replace('\n','')
pem='-----BEGIN CERTIFICATE-----\n'+'\n'.join(c[i:i+64] for i in range(0,len(c),64))+'\n-----END CERTIFICATE-----\n'
open('/dev/shm/ocsp-spike/e2e1.pem','w').write(pem)
print('keys:',sorted(d))
PY
openssl x509 -in e2e1.pem -noout -subject -issuer -serial -ext authorityInfoAccess,extendedKeyUsage 2>&1 | head -12
