package im.majo.ctos;

/** Adapts one authenticated native session to the LocalForward pump seam. */
final class SshNativeForwardChannel implements SshLocalForwardService.Channel {
    private final SshNativeSession session;
    private final AutoCloseable connection;
    private final String host;
    private final int port;
    private boolean opened;
    private boolean cancelled;

    SshNativeForwardChannel(SshNativeSession session, String host, int port) {
        this(session, null, host, port);
    }

    SshNativeForwardChannel(SshNativeSession session, AutoCloseable connection, String host, int port) {
        if (session == null || host == null || host.isEmpty() || port < 1 || port > 65535)
            throw new IllegalArgumentException("Invalid SSH forward channel");
        this.session = session;
        this.connection = connection;
        this.host = host;
        this.port = port;
    }

    @Override public void cancel() {
        if (cancelled) return;
        cancelled = true;
        try { session.cancel(); } catch (Exception ignored) { }
        try { session.close(); } catch (Exception ignored) { }
        if (connection != null) {
            try { connection.close(); } catch (Exception ignored) { }
        }
    }

    @Override public synchronized int write(byte[] bytes) throws Exception {
        if (cancelled) throw new VaultException("SSH_SESSION_CANCELLED", "The SSH forward is closed");
        ensureOpen();
        return session.writeShell(bytes);
    }

    @Override public synchronized byte[] read(int maximum) throws Exception {
        if (cancelled) throw new VaultException("SSH_SESSION_CANCELLED", "The SSH forward is closed");
        ensureOpen();
        return session.readShell(maximum);
    }

    @Override public synchronized void step() throws Exception {
        if (cancelled) return;
        ensureOpen();
        session.step();
    }

    @Override public boolean live() {
        if (cancelled) return false;
        try {
            SshNativeSession.ShellStatus status = session.shellStatus();
            return status.phase != SshNativeSession.ShellPhase.CLOSED
                    && status.phase != SshNativeSession.ShellPhase.REJECTED;
        } catch (VaultException failure) { return false; }
    }

    private void ensureOpen() throws VaultException {
        if (opened) return;
        session.beginForward(host, port);
        opened = true;
        for (int turn = 0; turn < 200_000; turn++) {
            SshNativeSession.ShellStatus status = session.shellStatus();
            if (status.phase == SshNativeSession.ShellPhase.RUNNING) {
                return;
            }
            if (status.phase == SshNativeSession.ShellPhase.REJECTED
                    || status.phase == SshNativeSession.ShellPhase.CLOSED) {
                throw new VaultException("SSH_FORWARD_OPEN", "The SSH forward channel was rejected");
            }
            session.step();
        }
        throw new VaultException("SSH_FORWARD_OPEN", "The SSH forward channel did not open");
    }

    @Override public void close() { cancel(); }
}
