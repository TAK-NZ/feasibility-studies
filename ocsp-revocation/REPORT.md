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

## Results
Not yet run.
