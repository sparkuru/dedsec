package im.majo.ctos;

import java.io.IOException;
import java.io.InputStream;
import java.io.OutputStream;
import java.net.InetAddress;
import java.net.InetSocketAddress;
import java.net.ServerSocket;
import java.net.Socket;
import java.net.SocketTimeoutException;
import java.util.Objects;
import java.util.Set;
import java.util.concurrent.ConcurrentHashMap;
import java.util.concurrent.CountDownLatch;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;
import java.util.concurrent.TimeUnit;
import java.util.concurrent.atomic.AtomicBoolean;

/**
 * One loopback-only LocalForward listener. A channel is opened for each local
 * connection through the supplied factory; STOP closes the listener and every
 * active socket/channel and never retries closed resources.
 */
final class SshLocalForwardService implements AutoCloseable {
    interface Channel extends AutoCloseable {
        void cancel();
        int write(byte[] bytes) throws Exception;
        byte[] read(int maximum) throws Exception;
        void step() throws Exception;
        boolean live();
    }

    interface Channels {
        Channel open(String host, int port) throws Exception;
    }

    private static final int BUFFER = 32768;
    private final SshLocalForward forward;
    private final Channels channels;
    private final AtomicBoolean stopped = new AtomicBoolean();
    private final Set<Socket> activeSockets = ConcurrentHashMap.newKeySet();
    private final CountDownLatch stoppedLatch = new CountDownLatch(1);
    private final ExecutorService workers = Executors.newCachedThreadPool(task -> {
        Thread thread = new Thread(task, "ctos-local-forward");
        thread.setDaemon(true);
        return thread;
    });
    private volatile ServerSocket listener;
    private Thread acceptThread;
    private volatile Throwable lastFailure;

    Throwable lastFailure() { return lastFailure; }

    SshLocalForwardService(SshLocalForward forward, Channels channels) {
        this(forward, channels, false);
    }

    SshLocalForwardService(SshLocalForward forward, Channels channels, boolean allowExternal) {
        this.forward = Objects.requireNonNull(forward);
        this.channels = Objects.requireNonNull(channels);
        if (!allowExternal && !loopback(forward.bindAddress))
            throw new IllegalArgumentException("LocalForward bind address must be loopback");
        if (allowExternal && forward.bindAddress.isEmpty())
            throw new IllegalArgumentException("LocalForward bind address is required");
    }

    void start() throws IOException {
        if (stopped.get()) throw new IOException("SSH forward is closed");
        ServerSocket next = new ServerSocket();
        try {
            next.setReuseAddress(false);
            next.bind(new InetSocketAddress(InetAddress.getByName(forward.bindAddress), forward.bindPort), 16);
        } catch (IOException | RuntimeException failure) {
            closeQuietly(next);
            throw failure;
        }
        listener = next;
        acceptThread = new Thread(this::acceptLoop, "ctos-local-forward-accept");
        acceptThread.setDaemon(true);
        acceptThread.start();
    }

    int localPort() {
        ServerSocket current = listener;
        return current == null ? -1 : current.getLocalPort();
    }

    private void acceptLoop() {
        while (!stopped.get()) {
            Socket socket = null;
            try {
                socket = listener.accept();
                if (stopped.get()) { closeQuietly(socket); break; }
                Socket accepted = socket;
                activeSockets.add(accepted);
                try {
                    workers.execute(() -> serve(accepted));
                } catch (RuntimeException rejected) {
                    activeSockets.remove(accepted);
                    closeQuietly(accepted);
                    if (!stopped.get()) lastFailure = rejected;
                }
            } catch (IOException failure) {
                if (!stopped.get()) { lastFailure = failure; closeQuietly(socket); }
                break;
            }
        }
    }

    private void serve(Socket socket) {
        Channel channel = null;
        try {
            if (stopped.get()) { activeSockets.remove(socket); closeQuietly(socket); return; }
            socket.setTcpNoDelay(true);
            channel = channels.open(forward.host, forward.hostPort);
            if (stopped.get()) { channel.cancel(); return; }
            Channel current = channel;
            // The native session requires every step/read/write on the thread
            // that created it. Keep the whole pump on this worker thread.
            socket.setSoTimeout(10);
            InputStream input = socket.getInputStream();
            OutputStream output = socket.getOutputStream();
            byte[] buffer = new byte[BUFFER];
            while (!stopped.get()) {
                current.step();
                byte[] received;
                while ((received = current.read(BUFFER)) != null && received.length > 0) {
                    output.write(received);
                    output.flush();
                }
                int available = input.available();
                if (available > 0) {
                    int count = input.read(buffer, 0, Math.min(available, buffer.length));
                    if (count < 0) break;
                    if (count > 0) writeAll(current, buffer, count);
                } else {
                    try {
                        int value = input.read();
                        if (value < 0) break;
                        writeAll(current, new byte[] {(byte)value}, 1);
                    } catch (SocketTimeoutException ignored) { }
                }
                if (!current.live()) break;
                Thread.sleep(1);
            }
            closeQuietly(socket);
        } catch (Throwable failure) {
            lastFailure = failure;
            closeQuietly(socket);
        } finally {
            // Cancel on the worker that created the native channel: the native
            // session rejects cross-thread I/O and may leave the transferred
            // socket open if close runs here.
            if (channel != null) channel.cancel();
            activeSockets.remove(socket);
        }
    }

    private static void writeAll(Channel channel, byte[] data, int count) throws Exception {
        int offset = 0;
        while (offset < count && !Thread.currentThread().isInterrupted()) {
            byte[] part = new byte[count - offset];
            System.arraycopy(data, offset, part, 0, part.length);
            int accepted = channel.write(part);
            if (accepted <= 0) throw new IOException("SSH forward rejected input");
            offset += accepted;
        }
    }

    @Override public void close() {
        if (!stopped.compareAndSet(false, true)) return;
        ServerSocket current = listener;
        if (current != null) closeQuietly(current);
        // Closing the accepted sockets unblocks each worker, which cancels its
        // own native channel on the creating thread before terminate waits.
        for (Socket socket : activeSockets) closeQuietly(socket);
        activeSockets.clear();
        workers.shutdownNow();
        try { workers.awaitTermination(2000, TimeUnit.MILLISECONDS); }
        catch (InterruptedException interrupted) { Thread.currentThread().interrupt(); }
        stoppedLatch.countDown();
    }

    void awaitStopped(long millis) throws InterruptedException { stoppedLatch.await(millis, TimeUnit.MILLISECONDS); }

    private static boolean loopback(String value) {
        return "127.0.0.1".equals(value) || "::1".equals(value) || "localhost".equalsIgnoreCase(value);
    }

    private static void closeQuietly(AutoCloseable value) {
        if (value == null) return;
        try { value.close(); } catch (Exception ignored) { }
    }
}
