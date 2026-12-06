import java.time.Duration;
import java.util.concurrent.atomic.AtomicBoolean;
import tak.server.cluster.leases.ClusterWork;
import tak.server.cluster.leases.ClusterWorkCoordinator;
import tak.server.cluster.leases.LeaseTiming;
import tak.server.cluster.leases.store.KubernetesLeaseStore;

/**
 * One pod: TAK Server's own ClusterWorkCoordinator with its own KubernetesLeaseStore, and one piece of work.
 * Prints "WORK START|STOP <pod> <epoch ms>" so a run can be checked for overlap. Args: podName leaseSeconds runSeconds [workCount]
 */
public class PodC2 {
  public static void main(String[] a) throws Exception {
    String pod = a[0];
    int leaseSeconds = Integer.parseInt(a[1]);
    int runSeconds = Integer.parseInt(a[2]);
    int works = a.length > 3 ? Integer.parseInt(a[3]) : 1;
    LeaseTiming timing = new LeaseTiming(leaseSeconds);
    var store = KubernetesLeaseStore.getLeaseStore("tak-test", timing.storeTimeoutNanos() > 0 ? Duration.ofNanos(timing.storeTimeoutNanos()) : Duration.ofSeconds(5));
    ClusterWorkCoordinator c = ClusterWorkCoordinator.start("messaging", store, timing, pod, () -> 2, () -> true, () -> { });
    for (int i = 0; i < works; i++) {
      final String key = "federation/outgoing/test" + i;
      c.register(new ClusterWork() {
        public String key() { return key; }
        public void start() { System.out.println("WORK START " + key + " " + pod + " " + System.currentTimeMillis()); }
        public void stop() { System.out.println("WORK STOP " + key + " " + pod + " " + System.currentTimeMillis()); }
      });
    }
    System.out.println("POD READY " + pod + " " + System.currentTimeMillis() + " timing=" + timing);
    Thread.sleep(runSeconds * 1000L);
    c.shutdown();
    System.out.println("POD DONE " + pod + " " + System.currentTimeMillis());
    System.exit(0);
  }
}
