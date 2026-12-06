# tak-k8s-lease-emulation
Feasibility study: can TAK Server 5.9's cluster work (leased federation, multicast inputs, static subscriptions, departed-node cleanup) and Ignite discovery run on ECS against a small emulation of the Kubernetes Lease and Endpoints APIs? The question, the criteria and the results are in [REPORT.md](REPORT.md).
## Layout
| Path | Content |
|---|---|
| `emulator/emulator.py` | The stand-in API server (Python standard library). Lease list/get/create/replace/delete with `resourceVersion` conflicts, and Endpoints answered from a DNS name. State is a dict in memory. |
| `harness/` | Java programs that run **TAK Server's own classes** (from the 5.9 `takserver.war`) against the emulator: `LeaseStoreC1` (the lease store), `PodC2` (the work coordinator with one piece of work, prints `WORK START/STOP`), `FinderC5` (Ignite's Kubernetes finder). |
| `scripts/` | `10-make-certs.sh`, `11-extract-jars.sh`, `20-c2-c3.sh`, `30-c4.sh`, `analyze.py`, `lib.sh`. |
| `results/` | Raw output of the runs the report quotes. |
## Dev part (C5 and C6)
The Dev run used the tak-infra branch `spike/k8s-api-emulator` (commit 7a4b155): `docker/k8s-api-emulator` (this folder's `emulator.py`, a Dockerfile), `lib/constructs/k8s-api-emulator.ts`, the changes to `write-ignite-config.sh` and the TAK task, and the context switch `--context clusterK8sApi=true` on top of `clusterEnabled=true`. Run `scripts/k8s-api-make-certs.sh` there first (throwaway CA and certificate, git-ignored). The commands and numbers are in REPORT.md.

## Reproduce (local part, C1 to C5 contract)
Needs Docker (image `eclipse-temurin:25-jammy`), Python 3 and OpenSSL, and the TAK Server 5.9 docker bundle (not in this repository; it is TAK.gov software).
1. `scripts/10-make-certs.sh` creates a throwaway CA and a server certificate for `kubernetes.default.svc.cluster.local` in `work/certs`.
2. Unpack `takserver.war` from the bundle and run `scripts/11-extract-jars.sh <path to takserver.war>`.
3. Put a service account in `work/sa`: `printf test > work/sa/token; cp work/certs/ca.crt work/sa/`.
4. C1: `source scripts/lib.sh; start_emulator 8443; run_java c1 eclipse-temurin:25-jammy java -cp "/takjars/*" /h/LeaseStoreC1.java; stop_emulator`.
5. C2 and C3: `scripts/20-c2-c3.sh 15 420 200` (about 8 minutes). C4: `scripts/30-c4.sh 15 330 120 60` (about 6 minutes).
6. C5 contract: start the emulator with `EMU_ENDPOINTS=takserver-ignite=localhost`, then run `FinderC5.java` with the master URL `https://kubernetes.default.svc.cluster.local:8443`.
`work/` is git-ignored.
