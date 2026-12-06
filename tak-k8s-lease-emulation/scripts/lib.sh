# shared helpers; source this file
STUDY="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
start_emulator() { # start_emulator [port] ; logs to work/emulator.log, pid in work/emulator.pid
  local port=${1:-8443}
  EMU_PORT=$port EMU_CERT=$STUDY/work/certs/server.crt EMU_KEY=$STUDY/work/certs/server.key EMU_ENDPOINTS="${EMU_ENDPOINTS:-}" \
    nohup python3 -u "$STUDY/emulator/emulator.py" >> "$STUDY/work/emulator.log" 2>&1 < /dev/null &
  echo $! > "$STUDY/work/emulator.pid"; sleep 1
}
stop_emulator() { kill "$(cat "$STUDY/work/emulator.pid")" 2>/dev/null || true; }
# run_java <name> <extra docker args...> -- <java args...> : a TAK-classpath JVM with the service account files and the Kubernetes env of a pod
run_java() {
  local name=$1; shift
  docker run --rm --name "$name" --add-host kubernetes.default.svc.cluster.local:host-gateway \
    -v "$STUDY/work/lib:/takjars:ro" -v "$STUDY/harness:/h:ro" -v "$STUDY/work/sa:/var/run/secrets/kubernetes.io/serviceaccount:ro" \
    -e KUBERNETES_SERVICE_HOST=kubernetes.default.svc.cluster.local -e KUBERNETES_SERVICE_PORT=${EMU_PORT:-8443} "$@"
}
# pod <name> <lease seconds> <run seconds> [works] : start a pod container in the background; output in work/<name>.log
pod() {
  local name=$1; shift
  run_java "$name" -d eclipse-temurin:25-jammy java -Dlogback.configurationFile=/h/logback.xml -cp "/takjars/*" /h/PodC2.java "$name" "$@" > /dev/null
  ( docker logs -f "$name" > "$STUDY/work/$name.log" 2>&1 & ) 
}
