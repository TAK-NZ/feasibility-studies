# Can TAK Server's cluster work run on ECS against an emulated Kubernetes API?

**Status: done. C1 to C5 pass; C6 does not pass as written, for reasons that are not the emulator (see "Dev with two real TAK tasks"). The question and criteria were written before any result existed and were not changed afterwards.**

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

## Dev with two real TAK tasks (TAK Server 5.9-RELEASE-24, 2 Ignite servers, 3 NATS servers, one emulator task)
The emulator ran as a one-task ECS service (tak-infra branch `spike/k8s-api-emulator`, commit 7a4b155) behind the private DNS name `kubernetes.default.svc.cluster.local` (a Cloud Map namespace `default.svc.cluster.local`, service `kubernetes`). The TAK tasks got `clusterKubernetes="true"`, the token and a throwaway CA certificate as the service account files, and `KUBERNETES_SERVICE_HOST` and `_PORT`.

| Check | Result |
|---|---|
| C5 with the fixed host name and real TAK JVMs | **Pass.** Both TAK tasks started, joined the Ignite tier through the emulator's Endpoints answer (the emulator log shows the `endpoints/takserver-ignite` calls), and were healthy with ports 8089, 8443, 8446 and 9001 open and the admin API at 200. The Java HTTP client of the lease store accepted the certificate and host name. |
| Lease limit gone | **Yes.** No "no lease store" line. One node claimed `messaging/subscription-cache-departed` and `messaging/federation-departed`, the two pieces of work that never ran before. |
| C6a: an outgoing federation runs on exactly one node | **Pass for ownership.** `claimed messaging/federation-outgoing/<name>` and `making outgoing federation connection` are logged on one node only, and only that node had a TCP connection to port 9001 (3 sockets; the other node 0). |
| C6b: it is `CONNECTED` | **Not shown.** The test peer was the cluster's own federation server; its second connection from the same certificate was refused ("Disallowing duplicate federate connection"), so the status was `RETRY_SCHEDULED`. A standalone stack (the control in tak-infra#254) connected to the same address, so this is a test-design problem, not a finding. |
| C6c: take-over within 90 s after the holder's task is stopped | **Fail as measured: 126 s.** `ecs stop-task` was issued at 05:52:30; the other node started the federation at 05:54:36. The stopped task needed 3 minutes to stop (ECS `stoppingAt` 05:52:31, `stoppedAt` 05:55:33; exit code 143), and its JVM kept the lease until it exited. This is how long a TAK task takes to shut down, not how long the lease takes. |
| C3 on real TAK (hard failure) | **Pass.** `kill -9` of the messaging JVM of the node that held `federation-departed`: the other node claimed it **21 s** later (05:56:15 to 05:56:36), the same as the local result (22.8 s). |

**What stopped a clean federation test.** The emulator is not the cause. An outgoing federation added through the API is saved by whichever config JVM answers (the Ignite config service is not sticky), into that task's own `/opt/tak/conf/CoreConfig.xml`, not into the shared `/opt/tak/persistent-config/CoreConfig.xml` that start-tak.sh builds. Consequences seen on Dev:
- After one `POST /Marti/api/outgoingconnections` that returned 200, the entry was listed on one node and not on the other, or on neither.
- The entry that was listed on one node (`leasetest3`) sat in the local file of the *other* task, and a task replacement lost the entries that task held.
- Two nodes only claim work that their own config lists, so the second node could not take over an entry that only the first had.
- A `DELETE` returned 200 on both nodes and left a different entry on each; a repeat cleaned it up.
This is a prerequisite to fix for the federation (and for any admin change in the CoreConfig) in a cluster, independent of leases. It is the "CoreConfig in a cluster" item already open in `docs/roadmap/CLUSTERING.md` of tak-infra, and now has a concrete failure.

## What this does not show
- An outgoing federation that is `CONNECTED` on one node of the cluster, and its take-over, with a peer other than the cluster itself and with the config entry present on both nodes.
- Multicast inputs, static subscriptions, and the departed-node cleanup with real traffic. The cleanup work was claimed and started; nothing needed cleaning.
- The emulator's TLS and CA in production. The spike used a throwaway 90-day certificate baked into the image and the CA certificate in an environment variable. A real design needs a generated CA, the key in Secrets Manager, and rotation.
- C7. One task is correct (C4 shows lost state is harmless) and ECS restarted nothing during the tests; its availability is a task restart. A shared store would allow two tasks and was not tested.

## Verdict
By the rule fixed beforehand, **not a go yet**: C1 to C5 pass, C6 passes for ownership and the real hard-failure take-over (21 s), but does not pass for `CONNECTED` (not shown) or for the 90 s limit (126 s, caused by the 3 minutes a TAK task needs to stop). Recommendation, from what was measured:
1. **The emulation works.** TAK 5.9 accepts it unchanged on ECS, for both the lease store and the Ignite finder, and it removes the "no lease store" limit. A hard failure of a holder moves its work in about 21 s. It is worth building properly (generated CA and key in Secrets Manager, no baked certificate, one task with a restart policy, tests).
2. **Fix the CoreConfig persistence in a cluster first.** Without it the federation entries are not consistent between nodes, so the leases have nothing reliable to lease. This is the next piece of work, not the emulator.
3. **Shorten the stop of a TAK task** (or accept that a graceful stop moves leased work after the task has exited, about 3 minutes). A graceful shutdown that releases the leases at once would remove most of it; not looked at.
4. After 1 and 2: repeat C6 with a real peer (a second TAK server) and both nodes listing the entry; that run decides go or no-go.
