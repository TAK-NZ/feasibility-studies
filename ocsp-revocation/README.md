# ocsp-revocation
Feasibility study: can TAK Server refuse a revoked client certificate within seconds, without a restart, by using OCSP next to the CRL, on the tak-infra PKI with the Enrollment CA key in AWS KMS? The question, the pass/fail criteria and the result are in [REPORT.md](REPORT.md).
## Layout
| Path | Content |
|---|---|
| `responder/` | Go prototype of an OCSP responder: answers from `openssl ca` index files and signs with a KMS key (or a software key for a second CA). |
| `scripts/` | Scripts that run inside the Dev TAK Server task through ECS Exec, in the order of their numbers. |
| `work/` | Local scratch space. Git-ignored. |
## Reproduce
Needs: AWS credentials for the Dev account (profile `syd`, ap-southeast-6), a running tak-infra Dev stack with Enrollment CA 02 in KMS and ECS Exec enabled, Go 1.22 or later.
1. Build the responder: `cd responder && CGO_ENABLED=0 GOOS=linux GOARCH=amd64 go build -o /tmp/ocsp-responder .`, gzip it and put it where the task role can read it (the study used a `spike-ocsp/` prefix in the stack's config bucket and removed it afterwards). The task's `/dev/shm` is mounted noexec, so the script `06-fetch.sh` downloads it to `/tmp`.
2. `scripts/run-on-dev.sh <script> [args]` starts a script in the task in the background; `scripts/run-on-dev.sh --log <script>` prints its output. ECS Exec returns output only when the session ends, which is not always prompt, hence the detached run.
3. Run, in order: `01-setup.sh spk-a spk-b ...` (responder certificate and test certificates), `02-phase0.sh` (baseline, OCSP off), `03-phase1.sh` (writes `enableOCSP="true"`, restarts the TAK Server JVMs), `04-phase1b.sh`, `05-phase2.sh`, `06-fetch.sh`, `07-phase3.sh` (C1 with the Go responder), `08-phase4.sh` (C3, C4), `09b-phase5-c6.sh`, `10-phase6.sh` (C8), `11-c6.sh`, `12-c9.sh` (8443), and `13-cleanup.sh`. The build check of the tak-infra branch is `22-enrol-signer.sh <names>` (enrol through the real signer) and `23-e2e-revoke.sh` (revoke with `revoke-cert.sh`); both need a Dev task that runs the branch with `PKI_ENROLLMENT_OCSP=1`.
The responder needs `AWS_REGION` and credentials that may call `kms:Sign` and `kms:GetPublicKey` on the Enrollment CA key; in the task these come from the task role. The scripts create certificates with `kms-ca.sh sign`, so they only work in a tak-infra task.
## Notes
`09-phase5.sh` is kept as it ran. Its C6 part blocked on `wait` (the responder it had started in the same shell), so `09b-phase5-c6.sh` repeats that part; the C5 and C3b results come from the first run. `01-setup.sh` and `03-phase1.sh` were edited after their first run (see the commit history); the report states which numbers came from which responder.
