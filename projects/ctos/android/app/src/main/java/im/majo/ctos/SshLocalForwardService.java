package im.majo.ctos;

import java.io.IOException;
import java.io.InputStream;
import java.io.OutputStream;
import java.net.InetAddress;
import java.net.InetSocketAddress;
import java.net.ServerSocket;
import java.net.Socket;
import java.util.Objects;
import java.util.concurrent.CountDownLatch;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;
import java.util.concurrent.TimeUnit;
import java.util.concurrent.atomic.AtomicBoolean;
import java.util.concurrent.atomic.AtomicReference;

/**
 * One loopback-only LocalForward listener. A channel is opened for each local
 * connection through the supplied factory; STOP closes the listener, active
 * socket and channel and never retries closed resources.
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
    private final AtomicReference<Channel> activeChannel = new AtomicReference<>();
    private final AtomicReference<Socket> activeSocket = new AtomicReference<>();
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
        this.forward = Objects.requireNonNull(forward);
        this.channels = Objects.requireNonNull(channels);
        if (!loopback(forward.bindAddress))
            throw new IllegalArgumentException("LocalForward bind address must be loopback");
    }

    void start() throws IOException {
        if (stopped.get()) throw new IOException("SSH forward is closed");
        ServerSocket next = new ServerSocket();
        next.setReuseAddress(false);
        next.bind(new InetSocketAddress(InetAddress.getByName(forward.bindAddress), forward.bindPort), 16);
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
                workers.execute(() -> serve(accepted));
            } catch (IOException failure) {
                if (!stopped.get()) { lastFailure = failure; closeQuietly(socket); }
                break;
            }
        }
    }

    private void serve(Socket socket) {
        Channel channel = null;
        try {
            if (stopped.get()) return;
            socket.setTcpNoDelay(true);
            channel = channels.open(forward.host, forward.hostPort);
            if (stopped.get()) { channel.cancel(); return; }
            activeSocket.set(socket);
            activeChannel.set(channel);
            Channel current = channel;
            AtomicReference<Throwable> failure = new AtomicReference<>();
            Thread uplink = new Thread(() -> {
                try {
                    InputStream input = socket.getInputStream();
                    byte[] buffer = new byte[BUFFER];
                    int count;
                    while (!stopped.get() && (count = input.read(buffer)) >= 0) {
                        if (count == 0) continue;
                        int offset = 0;
                        while (offset < count && !stopped.get()) {
                            byte[] part = new byte[count - offset];
                            System.arraycopy(buffer, offset, part, 0, part.length);
                            int accepted = current.write(part);
                            if (accepted <= 0) throw new IOException("SSH forward rejected input");
                            offset += accepted;
                        }
                    }
                } catch (Throwable error) { failure.compareAndSet(null, error); }
            }, "ctos-local-forward-up");
            uplink.setDaemon(true);
            uplink.start();
            OutputStream output = socket.getOutputStream();
            byte[] buffer;
            while (!stopped.get()) {
                current.step();
                while ((buffer = current.read(BUFFER)) != null && buffer.length > 0) {
                    output.write(buffer);
                    output.flush();
                }
                if (!current.live()) break;
                Thread.sleep(5);
            }
            closeQuietly(socket);
            uplink.join(1000);
        } catch (Throwable failure) {
            lastFailure = failure;
            closeQuietly(socket);
        } finally {
            if (channel != null) channel.cancel();
            activeChannel.compareAndSet(channel, null);
            activeSocket.compareAndSet(socket, null);
        }
    }

    @Override public void close() {
        if (!stopped.compareAndSet(false, true)) return;
        ServerSocket current = listener;
        if (current != null) closeQuietly(current);
        Socket socket = activeSocket.getAndSet(null);
        if (socket != null) closeQuietly(socket);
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
