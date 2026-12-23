package im.majo.ctos;

import java.io.IOException;
import java.util.ArrayList;
import java.util.Collections;
import java.util.List;
import java.util.Map;
import java.util.concurrent.CompletableFuture;
import java.util.concurrent.TimeUnit;

/**
 * Owns the forwarding listeners for one live SSH terminal. Local/dynamic
 * listeners open a fresh authenticated session per accepted TCP connection;
 * remote forwards keep one dedicated authenticated session and pump it.
 */
final class SshForwardManager implements AutoCloseable {
    private static final long REMOTE_PUMP_TIMEOUT_MILLIS = 30_000;

    interface Sessions {
        Session open() throws Exception;
        default void exposure(String digest) { }
        default void refresh(List<SshForwardPlan> expected) throws Exception { }
    }
    interface Session extends AutoCloseable {
        SshNativeSession nativeSession();
        @Override void close();
    }

    private final List<SshForwardPlan> plans;
    private final Sessions sessions;
    private final boolean exitOnForwardFailure;
    private final boolean allowExternal;
    private final int gatewayPorts;
    private final List<AutoCloseable> resources = new ArrayList<>();
    private final List<SshLocalForwardService> locals = new ArrayList<>();
    private final List<Thread> pumps = new ArrayList<>();
    private final List<Map<String, Object>> states = Collections.synchronizedList(new ArrayList<>());
    private volatile boolean closed;
    private volatile String failureCode;
    private volatile Throwable channelFailure;
    private volatile Throwable remoteFailure;

    SshForwardManager(List<SshForwardPlan> plans, Sessions sessions,
            boolean exitOnForwardFailure, boolean allowExternal, int gatewayPorts) {
        if (plans == null || sessions == null) throw new IllegalArgumentException("A forward plan is required");
        if (plans.size() > 32 || gatewayPorts < 0 || gatewayPorts > 2)
            throw new IllegalArgumentException("Invalid forward plan");
        this.plans = Collections.unmodifiableList(new ArrayList<>(plans));
        this.sessions = sessions;
        this.exitOnForwardFailure = exitOnForwardFailure;
        this.allowExternal = allowExternal;
        this.gatewayPorts = gatewayPorts;
    }

    void start() throws Exception {
        sessions.exposure(allowExternal ? SshForwardPlan.digest(plans) : "");
        sessions.refresh(plans);
        for (SshForwardPlan plan : plans) {
            if (closed) throw new IOException("SSH forwarding is closed");
            try {
                startOne(plan);
            } catch (Exception | Error failure) {
                failureCode = code(failure);
                if (exitOnForwardFailure) {
                    close();
                    throw failure;
                }
                states.add(VaultCollections.map("type", type(plan), "bind", bind(plan),
                        "port", plan.listenPort, "state", "failed", "error", failureCode));
            }
        }
    }

    private void startOne(SshForwardPlan plan) throws Exception {
        if (plan.requiresConfirmation() && !allowExternal)
            throw new IllegalArgumentException("Forwarding exposure was not confirmed");
        switch (plan.type) {
            case SshConfigEvaluator.Forward.LOCAL -> {
                String bind = localBind(plan, gatewayPorts);
                requireExposure(plan, bind);
                SshLocalForward spec = new SshLocalForward(bind, plan.listenPort,
                        plan.connectHost, plan.connectPort);
                SshLocalForwardService service = new SshLocalForwardService(spec, channels(), allowExternal);
                service.start();
                resources.add(service);
                locals.add(service);
                states.add(VaultCollections.map("type", "local", "bind", bind,
                        "port", service.localPort(), "state", "listening"));
            }
            case SshConfigEvaluator.Forward.DYNAMIC -> {
                String bind = localBind(plan, gatewayPorts);
                requireExposure(plan, bind);
                SshDynamicForwardService service = new SshDynamicForwardService(
                        bind, plan.listenPort, channels(), allowExternal);
                service.start();
                resources.add(service);
                states.add(VaultCollections.map("type", "dynamic", "bind", bind,
                        "port", service.localPort(), "state", "listening"));
            }
            default -> startRemote(plan);
        }
    }

    private void startRemote(SshForwardPlan plan) throws Exception {
        CompletableFuture<Integer> ready = new CompletableFuture<>();
        Thread pump = new Thread(() -> {
            Session session = null;
            try {
                // Create, request the listener and pump on the same event-loop
                // thread; the native session rejects cross-thread I/O.
                session = sessions.open();
                SshRemoteForwardService service = new SshRemoteForwardService(session.nativeSession(),
                        remoteBind(plan, gatewayPorts), plan.listenPort, plan.connectHost, plan.connectPort);
                int assigned = service.start();
                states.add(VaultCollections.map("type", "remote", "bind", remoteBind(plan, gatewayPorts),
                        "port", assigned, "state", "listening"));
                ready.complete(assigned);
                while (!closed && !Thread.currentThread().isInterrupted()) {
                    if (service.pumpOnce(REMOTE_PUMP_TIMEOUT_MILLIS)) continue;
                }
            } catch (Throwable failure) {
                if (!closed) { failureCode = code(failure); remoteFailure = failure; }
                ready.completeExceptionally(failure);
            } finally {
                // This pump thread created the session, so only it may perform the
                // owner-thread native close and connector release. External Stop
                // interrupts the pump instead of closing the service's session.
                Thread.interrupted();
                if (session != null) session.close();
            }
        }, "ctos-remote-forward");
        pump.setDaemon(true);
        pumps.add(pump);
        pump.start();
        try {
            ready.get(60, TimeUnit.SECONDS);
        } catch (java.util.concurrent.ExecutionException failure) {
            // The pump already failed and is closing its own session; do not
            // interrupt that owner-thread cleanup.
            // Keep the listener's own failure code instead of wrapping it in ExecutionException.
            Throwable cause = failure.getCause();
            if (cause instanceof Exception) throw (Exception) cause;
            if (cause instanceof Error) throw (Error) cause;
            throw new IllegalStateException(cause);
        } catch (Exception failure) {
            pump.interrupt();
            throw failure;
        }
    }

    private SshLocalForwardService.Channels channels() {
        return (host, port) -> {
            if (closed) throw new IOException("SSH forwarding is closed");
            Session session = null;
            try {
                session = sessions.open();
                return new SshNativeForwardChannel(session.nativeSession(), session, host, port);
            } catch (Exception | Error failure) {
                channelFailure = failure;
                if (session != null) session.close();
                throw failure;
            }
        };
    }

    private void requireExposure(SshForwardPlan plan, String bind) {
        if (!allowExternal && !loopback(bind))
            throw new IllegalArgumentException("Forwarding exposure was not confirmed");
    }

    /**
     * OpenSSH's default local listener is loopback, but GatewayPorts widens a
     * missing listen host to the wildcard address. An explicit wildcard maps to
     * IPv4 any because the planner has already required confirmation for it.
     */
    static String localBind(SshForwardPlan plan, int gatewayPorts) {
        String host = plan.listenHost;
        if (host == null || host.isEmpty()) return gatewayPorts > 0 ? "0.0.0.0" : "127.0.0.1";
        if (host.equals("*")) return "0.0.0.0";
        return host;
    }

    static String remoteBind(SshForwardPlan plan, int gatewayPorts) {
        if (plan.listenHost != null && !plan.listenHost.isEmpty()) return plan.listenHost;
        return gatewayPorts > 0 ? "*" : "localhost";
    }

    List<Map<String, Object>> status() {
        synchronized (states) { return new ArrayList<>(states); }
    }

    String failureCode() { return failureCode; }

    String failureDetail() {
        Throwable detail = channelFailure != null ? channelFailure : remoteFailure;
        if (detail == null) for (SshLocalForwardService service : locals)
            if (service.lastFailure() != null) { detail = service.lastFailure(); break; }
        if (detail == null) return "";
        // Keep the stable code visible; Throwable.toString() only shows the message.
        if (detail instanceof VaultException) {
            VaultException failure = (VaultException) detail;
            return failure.code + ": " + failure.getMessage();
        }
        return detail.toString();
    }

    @Override public void close() {
        if (closed) return;
        closed = true;
        for (Thread pump : pumps) pump.interrupt();
        for (int index = resources.size() - 1; index >= 0; index--) {
            try { resources.get(index).close(); } catch (Exception ignored) { }
        }
        resources.clear();
        pumps.clear();
    }

    private static boolean loopback(String host) {
        if (host == null) return true;
        String value = host;
        if (value.startsWith("[") && value.endsWith("]")) value = value.substring(1, value.length() - 1);
        return value.isEmpty() || value.equalsIgnoreCase("localhost") || value.startsWith("127.")
                || value.equals("::1");
    }

    private static String type(SshForwardPlan plan) {
        return plan.type == SshConfigEvaluator.Forward.LOCAL ? "local"
                : plan.type == SshConfigEvaluator.Forward.DYNAMIC ? "dynamic" : "remote";
    }

    private static String bind(SshForwardPlan plan) {
        return plan.listenHost == null || plan.listenHost.isEmpty() ? "localhost" : plan.listenHost;
    }

    private static String code(Throwable failure) {
        return failure instanceof VaultException ? ((VaultException) failure).code : "SSH_FORWARD_FAILED";
    }
}
