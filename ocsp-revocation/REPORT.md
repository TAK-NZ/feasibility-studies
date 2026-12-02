# ocsp-revocation

## Question
Can TAK Server on the tak-infra PKI (Enrollment CA key in AWS KMS, client certificates signed by the enrollment signer) refuse a revoked client certificate within seconds, without a rolling deployment, by using OCSP next to the CRL?

Today a revocation edits the CRL of the issuing Enrollment CA, and TAK Server reads CRL files only at start, so a revocation needs a rolling deployment of 4 to 9 minutes (`tak-infra/docs/KMS_CA_KEYS.md`, "Revoking a certificate").

## Starting point (a handoff from another project, not yet reproduced here)
A Raspberry Pi 5 with TAK Server 5.8 and a plain OpenSSL CA refused a revoked certificate on 8089 within 2 to 8 seconds with `enableOCSP="true"` on the main `<tls>` element, a certificate carrying an OCSP address (Authority Information Access, AIA), and a responder started with `openssl ocsp -index`. It reported: port 8443 ignores OCSP; a stopped responder let the revoked certificate in; certificates without the AIA were never checked. This study tests whether the same holds on our PKI and our container.

## Test bed
Dev (AKL): AWS account 814704514736, ap-southeast-6, ECS cluster `TAK-Demo-BaseInfra`, service `TAK-Demo-TakInfra-TakServer`, TAK Server 5.8-RELEASE-103, OpenSSL 3.0.2, Java 17. Enrollment CA 02 is the current generation with its key in KMS. The truststore `truststore-intermediate-ca.jks` holds Enrollment CA 01 and 02, Intermediate CA 01 and Root CA 01. Everything is done by hand in the running task (no image change); the task is replaced at the end.

## Pass/fail criteria (fixed before any test ran)
A "connection" is a TLS 1.2 client handshake to port 8089 from inside the task with a client certificate. "Refused" means TAK Server ends the handshake with a certificate alert.

| # | Criterion | Pass |
|---|---|---|
| C1 | A certificate with an OCSP address, revoked in the responder's index after TAK Server started, is refused. | Refused within 30 s of the index change, no restart of any TAK Server process after the change. |
| C2 | A valid certificate with the address, and a certificate without it, are accepted while OCSP is on. | Both accepted. |
| C3 | Behaviour with the responder stopped is recorded. | Recorded, either outcome. A "revoked certificate accepted" outcome is not a fail by itself, but the report must say what protects against it. |
| C4 | A live connection of a revoked certificate can be dropped through the TAK Server API. | The connection closes within 30 s of the call. |
| C5 | Port 8443 behaviour with a revoked certificate is recorded. | Recorded. |
| C6 | 50 simultaneous new connections with a valid certificate against the responder. | All accepted, and the slowest handshake is under 5 s. |
| C7 | The responder can sign with a KMS key. | One OCSP response signed through `kms:Sign` verifies with `openssl ocsp -VAfile`; latency recorded (p50 and p95 of 50 requests). |
| C8 | Two Enrollment CA generations can be served. | Revoked and valid certificates of both CA 01 and CA 02 answered correctly. |
| C9 | Port 8443 with `ocsp.enable=true` set only in the API JVM (a `java.security.properties` file, no TAK Server code change; added after C5 showed 8443 sends no OCSP request, following an independent reading of `ServerConfiguration.java`). | A revoked certificate is refused on 8443 within 30 s of the index change, no restart after the change. |

Go (build it): C1, C2, C4, C6, C7 and C8 pass. Go with conditions: C1 and C2 pass and the other failures have a stated workaround. No-go: C1 or C2 fails.

## Verdict
**Go, with conditions.** On Dev, with TAK Server 5.8 and certificates signed by the Enrollment CA key in KMS, OCSP refused a revoked certificate 29 to 38 ms after the responder's index changed, on port 8089 and on port 8443, with no restart of any TAK Server process after the change. The conditions are in "What a build would have to do".

## Results
All times are from the Dev task, 2026-12-01. Test certificates were signed by Enrollment CA 02 through `kms-ca.sh sign` with an OCSP address (`authorityInfoAccess = OCSP;URI:http://127.0.0.1:2560`) and are not known to LDAP.

| # | Result | Evidence |
|---|---|---|
| C1 | **Pass** | With the Go responder (below), three certificates were revoked in the index while TAK Server ran. The first probe after each change was refused with `certificate revoked`: 29, 30 and 29 ms. With `enableOCSP="true"` set at the start and nothing restarted afterwards. |
| C2 | **Pass** | A valid certificate with the address and a certificate without it were both accepted with OCSP on. The responder answered `good` (Go) or `unknown` (openssl) for serials not in the index; TAK Server accepted both. |
| C3 | **Recorded, fails open** | See "Failure behaviour". |
| C4 | **Pass** | A live connection stayed open after its certificate was revoked. `GET /Marti/api/subscriptions/all` (admin certificate) listed it as `tls:14`; `DELETE /Marti/api/subscriptions/delete/tls:14` returned "Successfully deleted subscription"; the connection was closed at the next poll, 5.1 s after the call began (the figure includes the API call), and a new connection with that certificate was refused. |
| C5 | **Recorded** | With `enableOCSP="true"` only, port 8443 accepted a revoked certificate and sent no request to the responder (0 requests), as in `ServerConfiguration.java`, which reads only the first `<crl>` and never `enableOCSP`. See C9. |
| C6 | **Inconclusive, not caused by OCSP** | See below. |
| C7 | **Pass** | `openssl ocsp -VAfile enrollment-ca.pem` printed `Response verify OK` for a `good` and a `revoked` answer; the signature is made with `kms:Sign` on the CA key itself, so no delegated responder certificate is needed. Signing time over 48 requests: p50 11 ms, p95 19 ms, max 36 ms. |
| C8 | **Pass, with a deviation** | One responder process answered correctly for Enrollment CA 02 (KMS key) and for a throwaway second CA with a software key, for a valid and a revoked certificate each. Dev's real Enrollment CA 01 cannot issue (its key is not in KMS), so a throwaway CA stood in for it; the test shows the issuer matching and index choice, not CA 01 itself. |
| C9 | **Pass** | With `-Djava.security.properties=<file with ocsp.enable=true>` added to the API JVM only (no TAK Server code change), port 8443 sent an OCSP request for a valid certificate (responder count 139 to 140) and refused a revoked one 38 ms after the index change (`certificate unknown` alert), and refused the one revoked earlier. Port 8089 kept refusing. |

### C6, 50 simultaneous connections
The criterion (all accepted, slowest handshake under 5 s) was not met, and the cause is not OCSP:
- A single valid certificate took 5.07 s to complete the handshake, 10 at once took up to 10.2 s, and 50 at once took 30 to 36 s in total, with 5 to 14 connection resets out of 50.
- The control, a certificate without the OCSP address (no OCSP request at all), behaved the same: minimum 5.0 s, median 15 to 20 s, 5 and 14 resets in two runs.
- The responder answered in 11 to 19 ms and logged 139 requests across the runs.
- The 5 s per handshake appears for every accepted certificate here. I did not find why; a lookup of an unknown user is a guess. These certificates are not known to LDAP, so the test cannot say how a real user's handshake behaves.

### Failure behaviour (C3)
- **Responder stopped (connection refused):** the revoked certificate was accepted (5 s, same as any accepted certificate). Java falls back to the CRL, and the CRL does not list the new revocation until TAK Server restarts. This is the "fails open" the handoff described, and it is the CRL fallback, not a separate setting.
- **Responder alive but not answering (SIGSTOP):** every new handshake stalled, 20 s for both a valid and a revoked certificate, and then both were accepted. A hung responder therefore delays all new connections and lets a revoked certificate in. Java's OCSP connect and read time-outs (`com.sun.security.ocsp.timeout` and `readtimeout`) were not tested.
- **Single-threaded responder:** `openssl ocsp` serves one connection at a time. Java keeps its connection to the responder open, so a second handshake waited for the first connection to close (the `-timeout 5`), and one revocation test showed an ACCEPTED answer for a revoked certificate in that window. The measurements with `openssl ocsp` are therefore not used for C1. The Go responder (`responder/`, a concurrent `net/http` server) does not have the problem.
- **Certificates without the OCSP address** are never checked by OCSP and fall back to the CRL.

## What a build would have to do
1. **Signer adds the address.** The enrollment signer adds the AIA extension to every client certificate, as it already adds the channels key usage. Certificates issued before are not checked by OCSP; they keep relying on the CRL and the rolling deployment until they expire or are regenerated.
2. **Responder inside the signer service,** on loopback only, concurrent, answering from the `openssl ca` index files of every Enrollment CA that `revoke-cert.sh` already writes, signing with the Enrollment CA key in KMS. This prototype is about 270 lines of Go.
3. **TAK Server settings.** `enableOCSP="true"` on the main `<tls>` element (`createCoreConfig.sh`), and `ocsp.enable=true` in the API JVM (a `java.security.properties` file passed through `JAVA_TOOL_OPTIONS` or the `configureInDocker.sh` command line; not tested how to deliver it in the image).
4. **Keep the CRL and the rolling deployment.** `revoke-cert.sh` keeps writing the CRL and starting the rolling deployment, so a revocation takes effect at once through OCSP and is permanent after the deployment. That bounds the fail-open window.
5. **Alarm on the responder** (down or slow), because a failed responder is silent for security and slow for users.
6. **Set short OCSP time-outs** in the TAK Server JVMs if the stall test is a concern (untested).
7. **Revocation script** also drops the live connection through the API, as in C4.

## Build check on Dev (after the study)
The build is `TAK-NZ/tak-infra`, branch `feature/enrollment-ocsp` (responder in the enrollment signer, address in the certificates, `enableOCSP`, the API JVM property, `revoke-cert.sh` dropping live connections, alarm `OcspResponderUnhealthy`). It was checked on the same Dev task, with the image built from that branch and `PKI_ENROLLMENT_OCSP=1`:
- The task shows `enableOCSP="true"` on the main `<tls>` element, `ocsp.enable=true` in `/opt/tak/ocsp-api.security`, `-Djava.security.properties=/opt/tak/ocsp-api.security` on the API JVM, the signer started with `-ocsp-ca` for Enrollment CA 02 (its KMS key and its index), and port 2560 open on the loopback address.
- Three certificates issued by the real signer with the request that TAK Server's WSTEPClient sends (`scripts/22-enrol-signer.sh`) carry `Authority Information Access: OCSP - URI:http://127.0.0.1:2560` and the channels key usage. This is the first test of C2 and C1 with certificates from the signer and not from `kms-ca.sh sign`.
- With one of them held open on port 8089, `/opt/tak/scripts/revoke-cert.sh <cert> --reason keyCompromise --no-restart` (`scripts/23-e2e-revoke.sh`) wrote the CRL and the index, said "OCSP: new connections with this certificate are refused from now on" and "dropped 1 live connection(s)", and returned after 11.3 s (the CRL signing through KMS and the API calls). After it: a new connection with that certificate was refused with `certificate revoked` on 8089 and `certificate unknown` on 8443; the two other certificates were accepted on both ports; the held connection was closed. The TAK Server JVMs had not been restarted (all 20 min old).
- The health probe of the start script (an OCSP request for a serial that was never issued, verified against the current Enrollment CA) printed `Response verify OK`.
Not repeated in the build check: the responder down or hung, 50 simultaneous handshakes, a second CA. The unit tests cover the second CA, the index change and the cache.
- The CloudFormation deploy of the branch failed on Dev in the `WebTakOidcSetup` custom resource (its Lambda could not reach `account.dev.tak.nz`, ETIMEDOUT, unrelated to this change) and rolled back, so the Dev task runs a task definition that was registered by hand from the pushed image (revision 27: the old settings plus `PKI_ENROLLMENT_OCSP=1`). The CDK part (the setting, the alarm) is covered by unit tests and a `cdk diff` that shows only the alarm and the task definition; it has not been deployed.

## Limitations
- One task, one TAK Server version (5.8-RELEASE-103), loopback only, and handshakes from `openssl s_client` and Python, not from ATAK, WinTAK or CloudTAK.
- Certificates were made with `kms-ca.sh sign`, not by the enrollment signer. The signer change (item 1) was not written or tested.
- The index files were a copy, not the live ones, so no real revocation or CRL was changed, and no alert was raised.
- The test users are unknown to LDAP, so the 5 s handshake delay and the concurrency numbers do not describe real users.
- Not tested: responder down on 8443; responder time-outs; response caching; clients that hold many connections; Enrollment CA 01 itself; the federation ports (they have their own `<tls>` element without CRL or OCSP); a TAK Server restart with OCSP on (it restarted three times, once with only the API JVM restarted); how long Java would keep an `unknown` or `good` answer (none seen: each handshake sent a request).
- The claim in the handoff that OCSP gives `unknown` for serials not in the index was seen with `openssl ocsp`; the Go responder answers `good`.

## Cost
`kms:Sign` is one call per OCSP request, so one per new connection with a certificate that has the address. KMS lists about USD 0.03 per 10 000 requests in most regions (not checked for ap-southeast-6), so a TAK server with 100 new connections per hour makes about 72 000 requests a month, about USD 0.22.

## Test bed state
After the test, `CoreConfig.xml` was restored, the three TAK Server JVMs were restarted without the API property, the responder was stopped, the key files and the responder binary were removed, and the uploaded binary was removed from the Dev config bucket. The test certificates (30 days, not revoked: `spk-n`, `spk-p`, `spk-q`, `spk-m`, `spk-l`, `spk-e`, `spk-c-noaia`) remain valid until they expire but their private keys are gone. The task was not replaced.
