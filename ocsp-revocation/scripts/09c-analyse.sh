. /dev/shm/ocsp-spike/lib.sh
python3 - <<'PY'
import glob,re,collections
D='/dev/shm/ocsp-spike'
res=[open(f).read().split() for f in glob.glob(D+'/c6.*')]
c=collections.Counter(r[0] for r in res); t=sorted(int(r[-1]) for r in res)
print("C6 results:",dict(c),"n=",len(t),"handshake ms min/median/p95/max:",t[0],t[len(t)//2],t[int(len(t)*.95)-1],t[-1])
s=sorted(int(x) for x in re.findall(r'sign_ms=(\d+)',open(D+'/go-responder.log',errors='ignore').read()))
print("C7 sign ms over",len(s),"requests: p50",s[len(s)//2],"p95",s[int(len(s)*.95)-1],"max",s[-1])
PY
