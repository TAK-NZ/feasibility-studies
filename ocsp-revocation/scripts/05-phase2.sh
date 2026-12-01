# Phase 2 (C1): revoke a certificate in the index while TAK Server runs; time to the first refusal. No TAK restart.
. /dev/shm/ocsp-spike/lib.sh
echo "before: spk-b $(fastprobe spk-b)"
revoke_idx spk-b
time_to_refusal spk-b 60
echo "== again with spk-d (revoke, then probe at once)"; echo "before: spk-d $(fastprobe spk-d)"; revoke_idx spk-d; time_to_refusal spk-d 60
