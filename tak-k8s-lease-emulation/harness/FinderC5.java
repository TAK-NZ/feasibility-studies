import java.util.Collection;
import java.net.InetSocketAddress;
import org.apache.ignite.spi.discovery.tcp.ipfinder.kubernetes.TcpDiscoveryKubernetesIpFinder;

/** C5 (contract part): Ignite's Kubernetes finder, configured like TAK 5.9 does (service name takserver-ignite, a namespace), against the emulator. Arg: master URL. */
public class FinderC5 {
  public static void main(String[] a) throws Exception {
    TcpDiscoveryKubernetesIpFinder f = new TcpDiscoveryKubernetesIpFinder();
    f.setServiceName("takserver-ignite");
    f.setNamespace("tak-test");
    if (a.length > 0) f.setMasterUrl(a[0]);
    Collection<InetSocketAddress> addrs = f.getRegisteredAddresses();
    System.out.println("addresses: " + addrs);
    System.out.println(addrs.isEmpty() ? "C5 contract FAIL (none)" : "C5 contract PASS (" + addrs.size() + ")");
  }
}
