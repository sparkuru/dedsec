package im.majo.ctos;

import static org.junit.Assert.*;

import java.io.IOException;
import java.net.InetAddress;
import java.net.InetSocketAddress;
import java.net.ServerSocket;
import java.net.Socket;
import java.util.List;
import java.util.Map;
import org.junit.Test;

/** Product forwarding listener lifetime without opening a real SSH session. */
public final class SshForwardManagerTest {
    private static SshConfigEvaluator.Forward forward(int type, String listenHost, int listenPort,
            String connectHost, int connectPort) throws Exception {
        return new SshConfigEvaluator.Forward(type, listenHost != null, listenPort, connectPort,
                listenHost == null ? "" : listenHost, connectHost == null ? "" : connectHost);
    }

    private static SshForwardPlan plan(int type, String listenHost, int listenPort,
            String connectHost, int connectPort) throws Exception {
        return new SshForwardPlan(forward(type, listenHost, listenPort, connectHost, connectPort), 0);
    }

    private static int freePort() throws IOException {
        try (ServerSocket socket = new ServerSocket(0, 1, InetAddress.getByName("127.0.0.1"))) {
            return socket.getLocalPort();
        }
    }

    @Test public void externalListenerRequiresTheExactExposureApproval() throws Exception {
        SshForwardManager.Sessions sessions = () -> { throw new AssertionError("no session expected"); };
        SshForwardPlan external = plan(SshConfigEvaluator.Forward.LOCAL, "0.0.0.0", freePort(),
                "dest.internal", 80);
        SshForwardManager manager = new SshForwardManager(List.of(external), sessions, true, false, 0);
        try { manager.start(); fail(); } catch (IllegalArgumentException expected) { }
        finally { manager.close(); }
        SshForwardManager approved = new SshForwardManager(List.of(external), sessions, true, true, 0);
        approved.start();
        assertEquals("listening", approved.status().get(0).get("state"));
        approved.close();
    }

    @Test public void gatewayPortsWidensTheDefaultLocalListenerOnlyAfterConfirmation() throws Exception {
        SshForwardPlan loopbackDefault = new SshForwardPlan(
                forward(SshConfigEvaluator.Forward.LOCAL, null, freePort(), "dest.internal", 80), 0);
        SshForwardPlan widenedDefault = new SshForwardPlan(
                forward(SshConfigEvaluator.Forward.LOCAL, null, freePort(), "dest.internal", 80), 1);
        assertEquals(SshForwardPlan.Exposure.LOOPBACK, loopbackDefault.exposure);
        assertEquals(SshForwardPlan.Exposure.WILDCARD, widenedDefault.exposure);
        assertTrue(widenedDefault.requiresConfirmation());
        assertEquals("127.0.0.1", SshForwardManager.localBind(loopbackDefault, 0));
        assertEquals("0.0.0.0", SshForwardManager.localBind(widenedDefault, 1));
        SshForwardPlan remote = new SshForwardPlan(
                forward(SshConfigEvaluator.Forward.REMOTE, null, 0, "dest.internal", 80), 0);
        assertEquals(SshForwardPlan.Exposure.REMOTE, remote.exposure);
        assertTrue(remote.serverDecided);
        assertTrue(remote.requiresConfirmation());
    }

    @Test public void exitOnForwardFailureStopsTheWholeSetAndReleasesPorts() throws Exception {
        int busy;
        try (ServerSocket blocker = new ServerSocket(0, 1, InetAddress.getByName("127.0.0.1"))) {
            busy = blocker.getLocalPort();
            SshForwardPlan blocked = plan(SshConfigEvaluator.Forward.LOCAL, "127.0.0.1", busy,
                    "dest.internal", 80);
            SshForwardManager manager = new SshForwardManager(List.of(blocked),
                    () -> { throw new AssertionError("no session expected"); }, true, true, 0);
            try { manager.start(); fail(); } catch (IOException expected) { }
            finally { manager.close(); }
        }
    }

    @Test public void failureWithoutExitPolicyKeepsOtherListenersAndReportsIt() throws Exception {
        int busy;
        try (ServerSocket blocker = new ServerSocket(0, 1, InetAddress.getByName("127.0.0.1"))) {
            busy = blocker.getLocalPort();
        } catch (IOException failure) { throw failure; }
        // Re-bind so the port stays occupied while the manager starts.
        try (ServerSocket blocker = new ServerSocket()) {
            blocker.setReuseAddress(false);
            blocker.bind(new InetSocketAddress(InetAddress.getByName("127.0.0.1"), busy));
            int open = freePort();
            SshForwardPlan blocked = plan(SshConfigEvaluator.Forward.LOCAL, "127.0.0.1", busy,
                    "dest.internal", 80);
            SshForwardPlan good = plan(SshConfigEvaluator.Forward.LOCAL, "127.0.0.1", open,
                    "dest.internal", 80);
            SshForwardManager manager = new SshForwardManager(List.of(blocked, good),
                    () -> { throw new AssertionError("no session expected"); }, false, true, 0);
            manager.start();
            List<Map<String, Object>> states = manager.status();
            assertEquals("failed", states.get(0).get("state"));
            assertEquals("listening", states.get(1).get("state"));
            try (Socket socket = new Socket("127.0.0.1", open)) { assertTrue(socket.isConnected()); }
            manager.close();
            try (Socket ignored = new Socket("127.0.0.1", open)) { fail("listener remained open"); }
            catch (IOException expected) { }
        }
    }

    @Test public void remoteListenerRequiresTheExactExposureApproval() throws Exception {
        SshForwardPlan remote = plan(SshConfigEvaluator.Forward.REMOTE, "127.0.0.1", 0,
                "127.0.0.1", 22);
        SshForwardManager.Sessions sessions = () -> {
            throw new AssertionError("no session expected before exposure approval");
        };
        SshForwardManager manager = new SshForwardManager(List.of(remote), sessions, true, false, 0);
        try { manager.start(); fail(); } catch (IllegalArgumentException expected) { }
        finally { manager.close(); }
    }

    @Test public void remoteStartFailureIsReportedWithoutExitPolicy() throws Exception {
        SshForwardPlan remote = plan(SshConfigEvaluator.Forward.REMOTE, "127.0.0.1", 0,
                "127.0.0.1", 22);
        SshForwardManager.Sessions sessions = () -> {
            throw new VaultException("SSH_FORWARD_OPEN", "server denied the remote listener");
        };
        SshForwardManager manager = new SshForwardManager(List.of(remote), sessions, false, true, 0);
        try {
            manager.start();
            assertEquals("SSH_FORWARD_OPEN", manager.failureCode());
            assertEquals("failed", manager.status().get(0).get("state"));
            assertEquals("SSH_FORWARD_OPEN: server denied the remote listener",
                    manager.failureDetail());
        } finally { manager.close(); }
    }

    @Test public void remoteStartFailureStopsWhenExitPolicyIsSet() throws Exception {
        SshForwardPlan remote = plan(SshConfigEvaluator.Forward.REMOTE, "127.0.0.1", 0,
                "127.0.0.1", 22);
        SshForwardManager.Sessions sessions = () -> {
            throw new VaultException("SSH_FORWARD_OPEN", "server denied the remote listener");
        };
        SshForwardManager manager = new SshForwardManager(List.of(remote), sessions, true, true, 0);
        try {
            manager.start();
            fail("ExitOnForwardFailure must fail the whole start");
        } catch (VaultException expected) {
            assertEquals("SSH_FORWARD_OPEN", expected.code);
        } finally { manager.close(); }
    }

    @Test public void dynamicListenerBindsLoopbackAndStops() throws Exception {
        int port = freePort();
        SshForwardPlan dynamic = plan(SshConfigEvaluator.Forward.DYNAMIC, null, port, null, 0);
        SshForwardManager manager = new SshForwardManager(List.of(dynamic),
                () -> { throw new AssertionError("no session expected"); }, true, true, 0);
        manager.start();
        assertEquals("listening", manager.status().get(0).get("state"));
        manager.close();
        try (Socket ignored = new Socket("127.0.0.1", port)) { fail("dynamic listener remained open"); }
        catch (IOException expected) { }
    }
}
