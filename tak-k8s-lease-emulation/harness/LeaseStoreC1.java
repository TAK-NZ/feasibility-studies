import java.time.Duration;
import java.util.Map;
import java.util.Optional;
import tak.server.cluster.leases.store.KubernetesLeaseStore;
import tak.server.cluster.leases.store.LeaseStore;
import tak.server.cluster.leases.store.LeaseStore.Record;

/** C1: TAK Server's own KubernetesLeaseStore against the emulator. Prints PASS/FAIL per check. */
public class LeaseStoreC1 {
  static int failed = 0;
  static void check(String what, boolean ok, Object detail) {
    System.out.println((ok ? "PASS " : "FAIL ") + what + "  " + detail);
    if (!ok) failed++;
  }
  public static void main(String[] a) {
    LeaseStore s = KubernetesLeaseStore.getLeaseStore("tak-test", Duration.ofSeconds(5));
    String key = "federation/outgoing/leasetest";
    check("list is empty at the start", s.list().isEmpty(), s.list());
    check("get of a missing lease is empty", s.get(key).isEmpty(), "");
    Optional<Record> c = s.create(key, "pod-a", 15, Map.of("note", "x"));
    check("create returns the record", c.isPresent() && "pod-a".equals(c.get().holder()), c);
    check("second create of the same key is a conflict (empty)", s.create(key, "pod-b", 15, Map.of()).isEmpty(), "");
    Optional<Record> g = s.get(key);
    check("get returns the lease with holder, seconds and attributes", g.isPresent() && g.get().leaseSeconds() == 15 && "x".equals(g.get().attributes().get("note")), g);
    check("list returns it", s.list().size() == 1, s.list());
    Record v1 = g.get();
    Optional<Record> r = s.replace(v1, "pod-a", 15, Map.of("note", "y"));
    check("replace with the current version works and moves the version", r.isPresent() && !r.get().version().equals(v1.version()), r);
    check("replace with the stale version is a conflict (empty)", s.replace(v1, "pod-b", 15, Map.of()).isEmpty(), "");
    check("delete with the stale version is refused", !s.delete(v1), "");
    check("delete with the current version works", s.delete(r.get()), "");
    check("get after delete is empty", s.get(key).isEmpty(), "");
    System.out.println(failed == 0 ? "C1 PASS" : "C1 FAIL (" + failed + ")");
    System.exit(failed == 0 ? 0 : 1);
  }
}
