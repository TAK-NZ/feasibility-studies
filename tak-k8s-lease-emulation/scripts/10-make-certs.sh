#!/usr/bin/env bash
# CA and server certificate for the emulator. Output goes to ./work (git-ignored). The server certificate carries the names TAK uses.
set -euo pipefail
cd "$(dirname "$0")/.."; mkdir -p work/certs; cd work/certs
openssl req -x509 -newkey rsa:2048 -nodes -days 30 -subj "/CN=tak-k8s-emulator-test-ca" -keyout ca.key -out ca.crt 2>/dev/null
openssl req -newkey rsa:2048 -nodes -subj "/CN=kubernetes.default.svc.cluster.local" -keyout server.key -out server.csr 2>/dev/null
printf 'subjectAltName=DNS:kubernetes.default.svc.cluster.local,DNS:kubernetes.default.svc,DNS:localhost,DNS:emulator\n' > san.ext
openssl x509 -req -in server.csr -CA ca.crt -CAkey ca.key -CAcreateserial -days 30 -extfile san.ext -out server.crt 2>/dev/null
echo "certs in $(pwd)"
