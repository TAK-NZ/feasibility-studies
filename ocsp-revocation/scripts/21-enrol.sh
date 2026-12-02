. /dev/shm/ocsp-spike/lib.sh
cd $D
P="--cert-type P12 --cert $FILES/admin.p12:atakatak"
echo "admin cert only:"; curl -sk -m 30 $P -X POST -H 'Accept: application/json' --data-binary @e2e1.csr -i "https://localhost:8443/Marti/api/tls/signClient/v2?clientUid=e2e-user1&version=3" | head -12
echo "admin cert + GET config:"; curl -sk -m 30 $P -i "https://localhost:8443/Marti/api/tls/config" | head -5
echo "cert enroll port 8446 GET config with basic:"; curl -sk -m 30 -u "ldapservice:$LDAP_Password" -i "https://localhost:8446/Marti/api/tls/config" | head -5
