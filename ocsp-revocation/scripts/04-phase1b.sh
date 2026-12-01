# Phase 1b: the JVMs run with enableOCSP="true" (phase 1). Clean the index, start the responder, probe.
. /dev/shm/ocsp-spike/lib.sh
awk -F'\t' '!seen[$4]++' $D/index.txt > $D/index.new && cat $D/index.new > $D/index.txt; wc -l $D/index.txt
stop_responder 2>/dev/null; start_responder
port_open 8089 && echo "8089 open" || echo "8089 closed"
echo "== OCSP on: spk-a revoked in the index (the CRL does not list it)"; probe spk-a
echo "== valid with AIA"; probe spk-b
echo "== valid without AIA"; probe spk-c-noaia
echo "== responder log"; grep -c "OCSP Request Data\|OCSP Response Data" $D/responder.log; grep -i "Cert Status\|Serial Number" $D/responder.log | tail -8
