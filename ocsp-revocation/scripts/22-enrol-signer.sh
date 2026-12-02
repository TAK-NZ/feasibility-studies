# Enrol through the real signer with the request that TAK Server's WSTEPClient sends (as in pkg/ces/handler_test.go).
# usage: 22-enrol-signer.sh <name> ...
. /dev/shm/ocsp-spike/lib.sh
cd $D
PW=$(/opt/tak/scripts/enrollment-signer.sh password)
for n in "$@"; do
  openssl req -new -newkey rsa:2048 -nodes -keyout $n.key -subj "/O=TAK/OU=TAK Unit/CN=$n" -outform DER -out $n.csr.der 2> /dev/null
  python3 - "$n" "$PW" <<'PY'
import base64,sys,re,subprocess
n,pw=sys.argv[1],sys.argv[2]
D='/dev/shm/ocsp-spike/'
b=base64.b64encode(open(D+n+'.csr.der','rb').read()).decode()
b='\n'.join(b[i:i+64] for i in range(0,len(b),64))+'\n'
soap=('<?xml version="1.0"?><SOAP-ENV:Envelope xmlns:SOAP-ENV="http://www.w3.org/2003/05/soap-envelope"><SOAP-ENV:Header>'
'<To xmlns="http://www.w3.org/2005/08/addressing">https://localhost:8447/CES</To>'
'<Action xmlns="http://www.w3.org/2005/08/addressing">http://schemas.microsoft.com/windows/pki/2009/01/enrollment/RST/wstep</Action>'
'<MessageID xmlns="http://www.w3.org/2005/08/addressing">uuid:1</MessageID>'
'<wsse:Security xmlns:wsse="http://docs.oasis-open.org/wss/2004/01/oasis-200401-wss-wssecurity-secext-1.0.xsd"><wsse:UsernameToken>'
'<wsse:Username>takserver</wsse:Username><wsse:Password>'+pw+'</wsse:Password></wsse:UsernameToken></wsse:Security>'
'</SOAP-ENV:Header><SOAP-ENV:Body><RequestSecurityToken xmlns="http://docs.oasis-open.org/ws-sx/ws-trust/200512">'
'<TokenType>http://docs.oasis-open.org/wss/2004/01/oasis-200401-wss-x509-token-profile-1.0#X509v3</TokenType>'
'<RequestType>http://docs.oasis-open.org/ws-sx/ws-trust/200512/Issue</RequestType>'
'<BinarySecurityToken xmlns="http://docs.oasis-open.org/wss/2004/01/oasis-200401-wss-wssecurity-secext-1.0.xsd" ValueType="http://schemas.microsoft.com/windows/pki/2009/01/enrollment#PKCS10" EncodingType="http://docs.oasis-open.org/wss/2004/01/oasis-200401-wss-wssecurity-secext-1.0.xsd#base64binary">'+b+'</BinarySecurityToken>'
'<AdditionalContext xmlns="http://schemas.xmlsoap.org/ws/2006/12/authorization"><ContextItem Name="CertificateTemplate"><Value>TAKClient</Value></ContextItem></AdditionalContext>'
'</RequestSecurityToken></SOAP-ENV:Body></SOAP-ENV:Envelope>')
open(D+n+'.soap','w').write(soap)
PY
  curl -sk -m 30 -H 'Content-Type: application/soap+xml' --data-binary @$n.soap https://localhost:8447/CES -o $n.resp
  python3 - "$n" <<'PY'
import re,sys,base64,subprocess
n=sys.argv[1]; D='/dev/shm/ocsp-spike/'
t=open(D+n+'.resp').read()
m=re.search(r'<(?:\w+:)?BinarySecurityToken[^>]*>([^<]+)<',t)
if not m: print(n,'no token:',t[:300]); sys.exit()
open(D+n+'.p7','wb').write(base64.b64decode(re.sub(r'\s','',m.group(1))))
pem=subprocess.run(['openssl','pkcs7','-inform','DER','-in',D+n+'.p7','-print_certs'],capture_output=True,text=True).stdout
blocks=re.findall(r'-----BEGIN CERTIFICATE-----.*?-----END CERTIFICATE-----',pem,re.S)
for b in blocks:
    s=subprocess.run(['openssl','x509','-noout','-subject'],input=b,capture_output=True,text=True).stdout
    if 'CN = '+n in s or 'CN='+n in s: open(D+n+'.pem','w').write(b+'\n'); print(n,'issued;',len(blocks),'certs in the chain file')
PY
done
openssl x509 -in $D/$1.pem -noout -subject -issuer -serial -ext authorityInfoAccess,extendedKeyUsage 2>&1 | head -10
