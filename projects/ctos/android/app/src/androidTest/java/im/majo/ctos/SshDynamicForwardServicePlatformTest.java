package im.majo.ctos;

import static org.junit.Assert.assertEquals;

import java.io.IOException;
import java.io.InputStream;
import java.io.OutputStream;
import java.net.Socket;
import org.junit.Test;

/** Android-runtime isolation for the SOCKS listener; no SSH session is involved. */
public final class SshDynamicForwardServicePlatformTest {
    @Test public void managerStartsADynamicListenerThatAnswers() throws Exception {
        int freePort;
        try (java.net.ServerSocket probe = new java.net.ServerSocket(
                0, 1, java.net.InetAddress.getByName("127.0.0.1"))) {
            freePort = probe.getLocalPort();
        }
        SshConfigEvaluator.Forward forward = new SshConfigEvaluator.Forward(
                SshConfigEvaluator.Forward.DYNAMIC, true, freePort, 0, "127.0.0.1", "");
        SshForwardPlan plan = new SshForwardPlan(forward, 0);
        SshForwardManager.Sessions sessions = () -> {
            throw new AssertionError("no SSH session is expected for a greeting");
        };
        SshForwardManager manager = new SshForwardManager(java.util.List.of(plan), sessions, false, false, 0);
        try {
            manager.start();
            java.util.Map<String, Object> state = manager.status().get(0);
            assertEquals("listening", state.get("state"));
            int port = (Integer) state.get("port");
            try (Socket socket = new Socket("127.0.0.1", port)) {
                socket.setSoTimeout(5_000);
                OutputStream output = socket.getOutputStream();
                InputStream input = socket.getInputStream();
                output.write(new byte[] {5, 1, 0});
                output.flush();
                assertEquals(5, input.read());
                assertEquals(0, input.read());
            }
        } finally {
            manager.close();
        }
    }

    @Test public void socks5GreetingIsAnsweredOnDevice() throws Exception {
        SshLocalForwardService.Channels channels = (host, port) -> {
            throw new IOException("no channel is expected for a greeting");
        };
        SshDynamicForwardService service = new SshDynamicForwardService("127.0.0.1", 0, channels);
        service.start();
        int port = service.localPort();
        try (Socket socket = new Socket("127.0.0.1", port)) {
            socket.setSoTimeout(5_000);
            OutputStream output = socket.getOutputStream();
            InputStream input = socket.getInputStream();
            output.write(new byte[] {5, 1, 0});
            output.flush();
            assertEquals(5, input.read());
            assertEquals(0, input.read());
        } finally {
            service.close();
        }
        try {
            new Socket("127.0.0.1", port);
            throw new AssertionError("the listener survived close");
        } catch (IOException expected) { }
    }
}
