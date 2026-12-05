import java.util.Arrays;
import java.util.Collections;
import java.util.TreeSet;
import org.apache.ignite.Ignite;
import org.apache.ignite.IgniteCache;
import org.apache.ignite.Ignition;
import org.apache.ignite.cluster.ClusterNode;
import org.apache.ignite.configuration.IgniteConfiguration;
import org.apache.ignite.spi.discovery.tcp.TcpDiscoverySpi;
import org.apache.ignite.spi.discovery.tcp.ipfinder.vm.TcpDiscoveryVmIpFinder;

/**
 * An Ignite client node configured like TAK Server's cluster mode (IgniteConfigurationHolder.getIgniteConfiguration,
 * clusterEnabled="true", clusterKubernetes="false"): client mode, TcpDiscoveryVmIpFinder at host:47500..47600, local
 * discovery port 47500 with a range of 100, a user attribute for the profile. Nothing else is set.
 * Arguments: discovery address, seconds to stay, cache key.
 */
public class Client {
    static String now() { return java.time.LocalTime.now(java.time.ZoneOffset.UTC).toString().substring(0, 12); }

    public static void main(String[] args) throws Exception {
        String addr = args[0];
        int seconds = Integer.parseInt(args[1]);
        String key = args[2];

        IgniteConfiguration cfg = new IgniteConfiguration();
        TcpDiscoverySpi spi = new TcpDiscoverySpi();
        TcpDiscoveryVmIpFinder finder = new TcpDiscoveryVmIpFinder();
        finder.setAddresses(Arrays.asList(addr));
        spi.setIpFinder(finder);
        spi.setLocalPort(47500);
        spi.setLocalPortRange(100);
        cfg.setDiscoverySpi(spi);
        cfg.setClientMode(true);
        cfg.setUserAttributes(Collections.singletonMap("tak.profile", "messaging"));
        cfg.setMetricsLogFrequency(0);

        long t0 = System.currentTimeMillis();
        System.out.println("CLIENT " + now() + " starting, discovery " + addr
            + ", networkaddress.cache.ttl=" + java.security.Security.getProperty("networkaddress.cache.ttl"));
        try (Ignite ignite = Ignition.start(cfg)) {
            long joined = System.currentTimeMillis() - t0;
            System.out.println("CLIENT " + now() + " JOINED in " + joined + " ms: servers="
                + ignite.cluster().forServers().nodes().size() + " clients=" + ignite.cluster().forClients().nodes().size());

            IgniteCache<String, String> cache = ignite.getOrCreateCache("study");
            String value = "from-" + key + "@" + now();
            cache.put(key, value);
            System.out.println("CLIENT " + now() + " PUT " + key + "=" + value);
            System.out.println("CLIENT " + now() + " GET " + key + "=" + cache.get(key));

            String last = "";
            long end = System.currentTimeMillis() + seconds * 1000L;
            while (System.currentTimeMillis() < end) {
                TreeSet<String> servers = new TreeSet<>();
                for (ClusterNode n : ignite.cluster().forServers().nodes())
                    servers.add(n.addresses().toString());
                String keys = String.valueOf(cache.size());
                String state = "servers=" + servers.size() + " " + servers + " clients="
                    + ignite.cluster().forClients().nodes().size() + " cacheSize=" + keys;
                if (!state.equals(last)) {
                    System.out.println("CLIENT " + now() + " TOPOLOGY " + state);
                    last = state;
                }
                Thread.sleep(1000);
            }
            // keys of other clients
            StringBuilder all = new StringBuilder();
            cache.forEach(e -> all.append(e.getKey()).append('=').append(e.getValue()).append("; "));
            System.out.println("CLIENT " + now() + " ENTRIES " + all);
        }
        System.out.println("CLIENT " + now() + " DONE");
    }
}
