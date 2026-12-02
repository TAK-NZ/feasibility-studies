. /dev/shm/ocsp-spike/lib.sh
echo "== missing file"; java -Djava.security.properties=/nonexistent/x.security -XshowSettings:properties -version 2>&1 | grep -i "security\|error\|warn\|exception" | head -5; echo "rc=$?"
echo "== file with ocsp.enable"; echo 'ocsp.enable=true' > $D/t.security
cat > $D/P.java <<'J'
public class P { public static void main(String[] a){ System.out.println("ocsp.enable=" + java.security.Security.getProperty("ocsp.enable")); } }
J
cd $D && java -Djava.security.properties=$D/t.security $D/P.java 2>&1 | tail -2; java -Djava.security.properties=/nonexistent/x $D/P.java 2>&1 | tail -2; java $D/P.java 2>&1 | tail -1
