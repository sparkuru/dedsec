package im.majo.ctos;

import static org.junit.Assert.assertEquals;
import static org.junit.Assert.fail;

import java.nio.charset.StandardCharsets;
import java.util.List;
import org.junit.Test;

public final class SshLocalForwardTest {
    private static byte[] config(String value) { return value.getBytes(StandardCharsets.UTF_8); }

    @Test public void parsesBoundedLocalForwardBindings() throws Exception {
        List<SshLocalForward> values = SshLocalForward.parse(config(
                "Host target\n  LocalForward 8080 example.invalid:80\n"
                        + "LocalForward 127.0.0.1:8443 internal.invalid:443\n"));
        assertEquals(2, values.size());
        assertEquals("127.0.0.1", values.get(0).bindAddress);
        assertEquals(8080, values.get(0).bindPort);
        assertEquals("example.invalid", values.get(0).host);
        assertEquals(80, values.get(0).hostPort);
        assertEquals("127.0.0.1", values.get(1).bindAddress);
        assertEquals(8443, values.get(1).bindPort);
    }

    @Test public void rejectsAmbiguousOrEscapingForwardValues() {
        for (String value : new String[] {
                "LocalForward\n",
                "LocalForward 0 host:80\n",
                "LocalForward 8080 host:0\n",
                "LocalForward 8080 host\n",
                "LocalForward 8080 host:80 extra\n",
                "LocalForward \"8080\" host:80\n",
                "LocalForward 8080 host:80\nLocalForward 1 host:1\n"
                        + "LocalForward 2 host:2\nLocalForward 3 host:3\nLocalForward 4 host:4\n"
                        + "LocalForward 5 host:5\nLocalForward 6 host:6\nLocalForward 7 host:7\n"
                        + "LocalForward 8 host:8\nLocalForward 9 host:9\nLocalForward 10 host:10\n"
                        + "LocalForward 11 host:11\nLocalForward 12 host:12\nLocalForward 13 host:13\n"
                        + "LocalForward 14 host:14\nLocalForward 15 host:15\nLocalForward 16 host:16\n"
                        + "LocalForward 17 host:17\nLocalForward 18 host:18\nLocalForward 19 host:19\n"
                        + "LocalForward 20 host:20\nLocalForward 21 host:21\nLocalForward 22 host:22\n"
                        + "LocalForward 23 host:23\nLocalForward 24 host:24\nLocalForward 25 host:25\n"
                        + "LocalForward 26 host:26\nLocalForward 27 host:27\nLocalForward 28 host:28\n"
                        + "LocalForward 29 host:29\nLocalForward 30 host:30\nLocalForward 31 host:31\n"
                        + "LocalForward 32 host:32\nLocalForward 33 host:33\n"}) {
            try { SshLocalForward.parse(config(value)); fail(value); }
            catch (VaultException expected) { assertEquals("SSH_FORWARD_INVALID", expected.code); }
        }
    }
}
