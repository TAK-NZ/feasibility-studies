# Phase 3 (C1, C7): the Go responder signs with the Enrollment CA 02 key in KMS. Revoke while TAK Server runs; time to refusal.
. /dev/shm/ocsp-spike/lib.sh
stop_responder 2>/dev/null; stop_go 2>/dev/null; start_go
for n in spk-f spk-g spk-h; do echo "before: $n $(fastprobe $n)"; done
for n in spk-f spk-g spk-h; do revoke_idx $n; time_to_refusal $n 60; sleep 3; done
echo "== responder log"; tail -12 $D/go-responder.log
