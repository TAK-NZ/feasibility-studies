# Phase 0: OCSP off. Every certificate is accepted; revoking in the (copied) index changes nothing.
. /dev/shm/ocsp-spike/lib.sh
echo "== OCSP off, nothing revoked"; for n in spk-a spk-b spk-c-noaia; do probe $n; done
revoke_idx spk-a
echo "== OCSP off, spk-a revoked in the index only"; probe spk-a
