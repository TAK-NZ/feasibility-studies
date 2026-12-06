# Can TAK Server's cluster work run on ECS against an emulated Kubernetes API?

**Status: C1 to C5 (contract part) done locally with TAK's own classes; C6 (two real TAK tasks on Dev) not started. The question and criteria were written before any result existed.**

## Question
TAK Server 5.9 decides which cluster node runs "leased" work (outgoing federation connections, multicast inputs, static subscriptions, departed-node cleanup) through the Kubernetes Lease API, and finds its Ignite servers through the Kubernetes Endpoints API when `clusterKubernetes` is true. ECS has neither. Can a small service that answers just the requests TAK sends make that work run correctly on ECS, with TAK Server unchanged?

Why it matters: on a 2-node cluster on Dev, an outgoing federation that connects on a standalone stack never starts (tak-infra#254).

## What the 5.9 jars send (read from the bytecode before the test)
- Lease store (`tak.server.cluster.leases.store.KubernetesLeaseStore`, chosen only when `TAKIgniteConfig.xml` has `clusterKubernetes=true`): HTTPS to `KUBERNETES_SERVICE_HOST:KUBERNETES_SERVICE_PORT` (defaults `kubernetes.default.svc`, 443), certificate checked against `/var/run/secrets/kubernetes.io/serviceaccount/ca.crt` with hostname verification, `Authorization: Bearer <token file>`. Calls: list (`GET .../leases?labelSelector=app.kubernetes.io/part-of=tak-work`), get, create (`POST`, 201 or 409), replace (`PUT`, 200, 404 or 409), delete (`DELETE` with `preconditions.resourceVersion`, 200, 202, 404 or 409), all under `/apis/coordination.k8s.io/v1/namespaces/<igniteClusterNamespace>/leases`.
- The same flag switches Ignite discovery from `TcpDiscoveryVmIpFinder` (`igniteHost`) to `TcpDiscoveryKubernetesIpFinder` with service name `takserver-ignite`: `GET https://kubernetes.default.svc.cluster.local:443/api/v1/namespaces/<ns>/endpoints/takserver-ignite` with the token, trusting any certificate, and the host name fixed in the 5.9 code (TAK does not call `setMasterUrl`).

## Pass/fail criteria
| # | Criterion | Pass |
|---|---|---|
| C1 | TAK's own `KubernetesLeaseStore` class runs list, get, create, replace and delete against the emulator over HTTPS | all five verbs work; a stale `resourceVersion` gives a conflict on replace and delete; a second create of the same lease gives a conflict |
| C2 | Two nodes run TAK's own `ClusterWorkCoordinator` for the same work item | the work runs on exactly one node at any time, over at least 5 minutes, with no overlap |
| C3 | The node that holds the work is killed (`kill -9`) | the other node starts the work within 45 s (3 times the 15 s default lease) |
| C4 | The emulator is stopped for 60 s and started again | no manual action is needed afterwards; the work runs on exactly one node again within 60 s of the emulator returning; what the holder does while the emulator is away is recorded |
| C5 | The Ignite Kubernetes finder is fed by the emulator's Endpoints answer | a TAK Ignite client finds the servers of the tier through it and joins |
| C6 | Two TAK tasks on Dev with `clusterKubernetes=true` and the emulator | an outgoing federation is `CONNECTED` on exactly one node; after that node's task is stopped it is `CONNECTED` on the other within 90 s |
| C7 | Operating it | the emulator needs no state that cannot be lost: after losing all of it, C4 still passes; one task or several, with the trade-off stated |

Go if C1 to C6 pass and C7 has a stated answer. Go with conditions if C6 passes but C3 or C4 exceed their limits by less than a factor of two. No-go otherwise.

## Results (local, TAK Server 5.9-RELEASE-24 classes, emulator on the dev box)
The harness runs the real classes from `takserver-common-5.9-RELEASE-24.jar` on Temurin 25: `KubernetesLeaseStore`, `ClusterWorkCoordinator` with `LeaseTiming(15)` (the default lease) and Ignite's `TcpDiscoveryKubernetesIpFinder`. Only the Kubernetes API is replaced.

| # | Result | Evidence |
|---|---|---|
| C1 | **Pass.** All 11 checks: empty list and 404 at the start, create (201), a second create (409), get, list, replace with the current version (200, new version), replace with a stale version (409), delete with a stale version (409), delete (200), get (404). | `results/c1.txt`, `results/c1-emulator.log` |
| C2 | **Pass.** Two pods, one work item: never more than one holder, 0 ms with two holders, over 167.8 s (pod A) plus 198.1 s (pod B) of holding. A third pod that joined later never started the work. | `results/c2-c3.txt`, `results/c2-c3-pods.log` |
| C3 | **Pass.** `docker kill` (SIGKILL) of the holder: the other pod started the work **22.8 s** later (limit 45 s). | `results/c2-c3.txt` |
| C4 | **Pass.** Emulator stopped for 60 s and started again **with empty state**: the holder stopped its work 12.8 s after the emulator went away (the lease could not be renewed, so it let go), and the same pod started it again **2.9 s** after the emulator returned. Never two holders; no manual step. | `results/c4.txt`, `results/c4-warnings.txt` (each failed list call logs "could not read the work leases: could not reach the Kubernetes API") |
| C5, contract part | **Pass.** Ignite's finder, configured as TAK 5.9 does (service `takserver-ignite`, a namespace), takes the emulator's Endpoints answer and returns the addresses. It returns each address with port 0, so Ignite's default discovery range (47500 upward) is used. | `results/c5-contract.txt` |

Other things measured:
- A pod that starts with no lease present takes about **32 s** (15 s lease) before its work starts (`WORK START` 32.3 s after the start of pod A in C2); a take-over after a kill takes 22.8 s.
- While the emulator is away, a holder stops its work after 12.8 s. Work that TAK keeps in a lease (outgoing federation, multicast inputs) is therefore interrupted for about the length of an emulator outage plus the 3 s to 33 s to restart. This is by design in TAK's coordinator (a holder that cannot renew must stop).

## What this does not show yet
- C5 with the fixed host name `kubernetes.default.svc.cluster.local:443` and a real TAK JVM joining the Ignite tier through it.
- C6: an outgoing federation on two real TAK tasks on Dev. Everything above used a stand-in work item and not a federation connection, a multicast input or a static subscription.
- C7: the emulator keeps its state in memory, so it must run as **one** task (two tasks would each have their own leases and both nodes could hold the same work). C4 shows that losing all of its state is harmless, so a single task with a restart policy is enough for correctness; availability is the length of a task restart plus the restart of the work. A shared store (DynamoDB conditional writes) would allow two tasks and is not tested.
- The emulator's TLS: TAK's lease store verifies the certificate and host name against `ca.crt`, so a real deployment needs a CA and a server certificate with the name TAK uses, and the CA certificate in each TAK task. The Ignite finder trusts any certificate.
- Name resolution of `kubernetes.default.svc.cluster.local` in the VPC (a private DNS namespace `default.svc.cluster.local` with a service `kubernetes` is the likely route).

## Verdict
Not final. The 5.9 classes accept the emulation for the lease half and for the Endpoints half, and the coordinator behaves correctly on loss of the holder and of the emulator. C6 decides.
