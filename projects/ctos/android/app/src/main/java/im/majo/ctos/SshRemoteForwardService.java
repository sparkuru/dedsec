package im.majo.ctos;

import java.io.InputStream;
import java.io.OutputStream;
import java.net.InetAddress;
import java.net.Socket;
import java.net.SocketTimeoutException;
import java.nio.charset.StandardCharsets;

/** One serialized remote tcpip-forward channel backed by a fixed local target. */
final class SshRemoteForwardService implements AutoCloseable {
    private static final int BUFFER = 32768;
    private final SshNativeSession session;
    private final String bindHost;
    private final int bindPort;
    private final String localHost;
    private final int localPort;
    private volatile boolean closed;
    private int assignedPort = -1;

    SshRemoteForwardService(SshNativeSession session, String bindHost, int bindPort,
            String localHost, int localPort) {
        if (session == null || bindHost == null || bindHost.isEmpty()
                || bindPort < 0 || bindPort > 65535
                || localHost == null || localHost.isEmpty() || localPort < 1 || localPort > 65535)
            throw new IllegalArgumentException("Invalid remote forward");
        this.session = session;
        this.bindHost = bindHost;
        this.bindPort = bindPort;
        this.localHost = localHost;
        this.localPort = localPort;
    }

    int assignedPort() { return assignedPort; }

    /** Requests the remote listener and returns its actual port. */
    int start() throws Exception {
        session.beginRemoteForward(bindHost, bindPort);
        for (int turn = 0; turn < 200_000; turn++) {
            int[] status = session.remoteForwardStatus();
            if (status[0] == 1) { assignedPort = status[1]; return assignedPort; }
            if (status[0] < 0) throw new VaultException("SSH_REMOTE_FORWARD", "Remote forwarding failed");
            session.step();
        }
        throw new VaultException("SSH_REMOTE_FORWARD", "Remote forwarding did not start");
    }

    /** Accepts one remote forwarded-tcpip channel and pumps it to the fixed local target.
     * @return false when no inbound channel became ready before the timeout. */
    boolean pumpOnce(long timeoutMillis) throws Exception {
        long deadline = System.nanoTime() + timeoutMillis * 1_000_000L;
        boolean ready = false;
        while (System.nanoTime() < deadline) {
            SshNativeSession.ShellStatus status = session.shellStatus();
            if (status.phase == SshNativeSession.ShellPhase.RUNNING) { ready = true; break; }
            if (status.phase == SshNativeSession.ShellPhase.REJECTED)
                throw new VaultException("SSH_REMOTE_FORWARD", "Remote forwarded channel was rejected");
            session.step();
            Thread.sleep(2);
        }
        if (!ready) return false;
        try (Socket socket = new Socket(InetAddress.getByName(localHost), localPort)) {
            socket.setTcpNoDelay(true);
            socket.setSoTimeout(5);
            InputStream input = socket.getInputStream();
            OutputStream output = socket.getOutputStream();
            byte[] buffer = new byte[BUFFER];
            // Stop is delivered as an interrupt; the owner thread still closes the session.
            while (!closed && !Thread.currentThread().isInterrupted()) {
                session.step();
                byte[] received;
                while ((received = session.readShell(BUFFER)) != null && received.length > 0) {
                    output.write(received); output.flush();
                }
                try {
                    int count = input.read(buffer);
                    if (count < 0) break;
                    if (count > 0) {
                        int offset = 0;
                        while (offset < count) {
                            byte[] part = new byte[count - offset];
                            System.arraycopy(buffer, offset, part, 0, part.length);
                            int accepted = session.writeShell(part);
                            if (accepted <= 0) throw new VaultException("SSH_REMOTE_FORWARD", "Remote forward write failed");
                            offset += accepted;
                        }
                    }
                } catch (SocketTimeoutException ignored) { }
                SshNativeSession.ShellStatus status = session.shellStatus();
                if (status.phase == SshNativeSession.ShellPhase.CLOSED) break;
            }
        }
        return true;
    }

    @Override public void close() {
        if (closed) return;
        closed = true;
        try { session.cancel(); } catch (Exception ignored) { }
        try { session.close(); } catch (Exception ignored) { }
    }
}
