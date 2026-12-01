# C6 again with a Python client that times the handshake itself. Control: a certificate without the OCSP address.
. /dev/shm/ocsp-spike/lib.sh
H=$D/hs.py
cat > $H <<"HSEOF"
# hs.py <cert-name> <n> [port] [parallel]: n handshakes to TAK Server (TLS 1.2), `parallel` at a time; prints timing
import ssl, socket, sys, time, threading, collections
D = '/dev/shm/ocsp-spike'
name, n = sys.argv[1], int(sys.argv[2])
port = int(sys.argv[3]) if len(sys.argv) > 3 else 8089
par = int(sys.argv[4]) if len(sys.argv) > 4 else n
res = []; lock = threading.Lock(); sem = threading.Semaphore(par)
def one():
    with sem:
        ctx = ssl.SSLContext(ssl.PROTOCOL_TLS_CLIENT); ctx.check_hostname = False; ctx.verify_mode = ssl.CERT_NONE
        ctx.maximum_version = ssl.TLSVersion.TLSv1_2
        ctx.load_cert_chain(f'{D}/{name}.pem', f'{D}/{name}.key')
        t0 = time.time(); r = 'ACCEPTED'
        try:
            with socket.create_connection(('localhost', port), timeout=40) as s:
                with ctx.wrap_socket(s) as ss:
                    ss.settimeout(0.3)
                    try: ss.recv(1)
                    except socket.timeout: pass
                    except ssl.SSLError as e: r = 'REFUSED(' + str(e).split('] ')[-1][:40] + ')'
        except ssl.SSLError as e: r = 'REFUSED(' + str(e).split('] ')[-1][:40] + ')'
        except Exception as e: r = 'ERROR(' + type(e).__name__ + ')'
        with lock: res.append((r, time.time() - t0))
th = [threading.Thread(target=one) for _ in range(n)]
t0 = time.time()
[t.start() for t in th]; [t.join() for t in th]
ms = sorted(int(x[1] * 1000) for x in res)
print(f'{name} port {port} n={n} parallel={par}:', dict(collections.Counter(x[0] for x in res)), f'wall {int((time.time()-t0)*1000)} ms; time to handshake end ms: min {ms[0]} median {ms[len(ms)//2]} p95 {ms[max(0,int(len(ms)*.95)-1)]} max {ms[-1]}')
HSEOF
for args in "spk-m 1" "spk-m 10" "spk-c-noaia 50" "spk-m 50" "spk-m 50" "spk-c-noaia 50"; do python3 $H $args; sleep 3; done
grep -ac serial= $D/go-responder.log
