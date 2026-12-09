package im.majo.ctos;

import java.io.DataInputStream;
import java.io.IOException;
import java.io.InputStream;
import java.io.OutputStream;
import java.net.InetAddress;
import java.net.InetSocketAddress;
import java.net.ServerSocket;
import java.net.Socket;
import java.net.SocketTimeoutException;
import java.nio.charset.StandardCharsets;
import java.util.Set;
import java.util.concurrent.ConcurrentHashMap;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;
import java.util.concurrent.TimeUnit;
import java.util.concurrent.atomic.AtomicBoolean;

/**
 * Loopback-only SOCKS4/4a/5 DynamicForward backed by the same direct-tcpip
 * channel seam. One listener auto-detects the client protocol from the first
 * byte, matching OpenSSH's DynamicForward behavior.
 */
final class SshDynamicForwardService implements AutoCloseable {
    private static final int BUFFER = 32768;
    private static final int HANDSHAKE_TIMEOUT_MILLIS = 30_000;
    private static final int MAX_IDENTIFIER = 255;
    private final String bindAddress;
    private final int bindPort;
    private final SshLocalForwardService.Channels channels;
    private final AtomicBoolean stopped = new AtomicBoolean();
    private final Set<Socket> activeSockets = ConcurrentHashMap.newKeySet();
    private final ExecutorService workers = Executors.newCachedThreadPool(task -> {
        Thread thread = new Thread(task, "ctos-dynamic-forward");
        thread.setDaemon(true);
        return thread;
    });
    private volatile ServerSocket listener;
    private volatile Throwable lastFailure;

    SshDynamicForwardService(String bindAddress, int bindPort,
            SshLocalForwardService.Channels channels) {
        this(bindAddress, bindPort, channels, false);
    }

    SshDynamicForwardService(String bindAddress, int bindPort,
            SshLocalForwardService.Channels channels, boolean allowExternal) {
        if (!allowExternal && !loopback(bindAddress))
            throw new IllegalArgumentException("DynamicForward bind address must be loopback");
        this.bindAddress = bindAddress;
        this.bindPort = bindPort;
        this.channels = channels;
    }

    void start() throws IOException {
        if (stopped.get()) throw new IOException("SSH forward is closed");
        ServerSocket next = new ServerSocket();
        try {
            next.setReuseAddress(false);
            next.bind(new InetSocketAddress(InetAddress.getByName(bindAddress), bindPort), 16);
        } catch (IOException | RuntimeException failure) {
            closeQuietly(next);
            throw failure;
        }
        listener = next;
        Thread accept = new Thread(this::acceptLoop, "ctos-dynamic-forward-accept");
        accept.setDaemon(true);
        accept.start();
    }

    int localPort() {
        ServerSocket current = listener;
        return current == null ? -1 : current.getLocalPort();
    }

    Throwable lastFailure() { return lastFailure; }

    private void acceptLoop() {
        while (!stopped.get()) {
            try {
                Socket socket = listener.accept();
                if (stopped.get()) { closeQuietly(socket); break; }
                activeSockets.add(socket);
                try {
                    workers.execute(() -> serve(socket));
                } catch (RuntimeException rejected) {
                    activeSockets.remove(socket);
                    closeQuietly(socket);
                    if (!stopped.get()) lastFailure = rejected;
                }
            } catch (IOException failure) {
                if (!stopped.get()) lastFailure = failure;
                break;
            }
        }
    }

    private void serve(Socket socket) {
        SshLocalForwardService.Channel channel = null;
        boolean socks4 = false;
        try {
            if (stopped.get()) { activeSockets.remove(socket); closeQuietly(socket); return; }
            socket.setTcpNoDelay(true);
            socket.setSoTimeout(HANDSHAKE_TIMEOUT_MILLIS);
            DataInputStream input = new DataInputStream(socket.getInputStream());
            OutputStream output = socket.getOutputStream();
            int version = input.readUnsignedByte();
            Request request;
            if (version == 4) {
                socks4 = true;
                request = readSocks4(input, output);
            } else if (version == 5) {
                request = readSocks5(input, output);
            } else {
                throw new IOException("Invalid SOCKS version");
            }
            channel = channels.open(request.host, request.port);
            if (stopped.get()) { channel.cancel(); return; }
            output.write(socks4 ? socks4Reply(true) : socks5Reply());
            output.flush();
            pump(socket, input, output, channel);
        } catch (Throwable failure) {
            lastFailure = failure;
            closeQuietly(socket);
        } finally {
            if (channel != null) channel.cancel();
            activeSockets.remove(socket);
        }
    }

    private static Request readSocks4(DataInputStream input, OutputStream output) throws IOException {
        int command = input.readUnsignedByte();
        int port = input.readUnsignedShort();
        byte[] address = new byte[4];
        input.readFully(address);
        readNullTerminated(input, MAX_IDENTIFIER);
        String host;
        if (address[0] == 0 && address[1] == 0 && address[2] == 0 && address[3] != 0) {
            // SOCKS4a carries the destination name after the user identifier.
            host = readNullTerminatedString(input, MAX_IDENTIFIER);
        } else if (address[0] == 0 && address[1] == 0 && address[2] == 0) {
            output.write(socks4Reply(false));
            output.flush();
            throw new IOException("Invalid SOCKS4 address");
        } else {
            host = InetAddress.getByAddress(address).getHostAddress();
        }
        if (command != 1) {
            output.write(socks4Reply(false));
            output.flush();
            throw new IOException("Only SOCKS4 CONNECT is supported");
        }
        if (host.isEmpty() || host.indexOf('\0') >= 0) {
            output.write(socks4Reply(false));
            output.flush();
            throw new IOException("Invalid SOCKS4 domain");
        }
        if (port == 0) {
            output.write(socks4Reply(false));
            output.flush();
            throw new IOException("Invalid SOCKS port");
        }
        return new Request(host, port);
    }

    private static Request readSocks5(DataInputStream input, OutputStream output) throws IOException {
        int methods = input.readUnsignedByte();
        if (methods == 0 || methods > 8) throw new IOException("Invalid SOCKS greeting");
        boolean noAuth = false;
        for (int index = 0; index < methods; index++) if (input.readUnsignedByte() == 0) noAuth = true;
        if (!noAuth) {
            output.write(new byte[] {5, (byte)0xff}); output.flush();
            throw new IOException("SOCKS authentication is not available");
        }
        output.write(new byte[] {5, 0}); output.flush();
        if (input.readUnsignedByte() != 5 || input.readUnsignedByte() != 1
                || input.readUnsignedByte() != 0) throw new IOException("Only SOCKS CONNECT is supported");
        int type = input.readUnsignedByte();
        String host;
        if (type == 1) {
            byte[] address = new byte[4]; input.readFully(address);
            host = InetAddress.getByAddress(address).getHostAddress();
        } else if (type == 3) {
            int length = input.readUnsignedByte();
            if (length < 1 || length > MAX_IDENTIFIER) throw new IOException("Invalid SOCKS domain");
            byte[] name = new byte[length]; input.readFully(name);
            host = new String(name, StandardCharsets.US_ASCII);
        } else if (type == 4) {
            byte[] address = new byte[16]; input.readFully(address);
            host = InetAddress.getByAddress(address).getHostAddress();
        } else throw new IOException("Invalid SOCKS address type");
        if (host.isEmpty() || host.indexOf('\0') >= 0) throw new IOException("Invalid SOCKS domain");
        int port = input.readUnsignedShort();
        if (port == 0) throw new IOException("Invalid SOCKS port");
        return new Request(host, port);
    }

    private void pump(Socket socket, InputStream input, OutputStream output,
            SshLocalForwardService.Channel channel) throws Exception {
        socket.setSoTimeout(10);
        byte[] buffer = new byte[BUFFER];
        while (!stopped.get()) {
            channel.step();
            byte[] received;
            while ((received = channel.read(BUFFER)) != null && received.length > 0) {
                output.write(received);
                output.flush();
            }
            int available = input.available();
            if (available > 0) {
                int count = input.read(buffer, 0, Math.min(available, buffer.length));
                if (count < 0) break;
                if (count > 0) writeAll(channel, buffer, count);
            } else {
                try {
                    int value = input.read();
                    if (value < 0) break;
                    writeAll(channel, new byte[] {(byte)value}, 1);
                } catch (SocketTimeoutException ignored) { }
            }
            if (!channel.live()) break;
            Thread.sleep(1);
        }
        closeQuietly(socket);
    }

    private static void writeAll(SshLocalForwardService.Channel channel, byte[] data, int count)
            throws Exception {
        int offset = 0;
        while (offset < count && !Thread.currentThread().isInterrupted()) {
            byte[] part = new byte[count - offset];
            System.arraycopy(data, offset, part, 0, part.length);
            int accepted = channel.write(part);
            if (accepted <= 0) throw new IOException("SSH forward rejected input");
            offset += accepted;
        }
    }

    private static void readNullTerminated(DataInputStream input, int maximum) throws IOException {
        readNullTerminatedString(input, maximum);
    }

    private static String readNullTerminatedString(DataInputStream input, int maximum) throws IOException {
        StringBuilder value = new StringBuilder();
        for (int index = 0; index <= maximum; index++) {
            int next = input.readUnsignedByte();
            if (next == 0) return value.toString();
            if (index == maximum) throw new IOException("SOCKS identifier is too long");
            value.append((char) next);
        }
        throw new IOException("SOCKS identifier is too long");
    }

    private static byte[] socks4Reply(boolean success) {
        return new byte[] {0, (byte)(success ? 0x5a : 0x5b), 0, 0, 0, 0, 0, 0};
    }

    private static byte[] socks5Reply() {
        return new byte[] {5, 0, 0, 1, 0, 0, 0, 0, 0, 0};
    }

    @Override public void close() {
        if (!stopped.compareAndSet(false, true)) return;
        ServerSocket current = listener;
        if (current != null) closeQuietly(current);
        for (Socket socket : activeSockets) closeQuietly(socket);
        activeSockets.clear();
        workers.shutdownNow();
        try { workers.awaitTermination(2000, TimeUnit.MILLISECONDS); }
        catch (InterruptedException interrupted) { Thread.currentThread().interrupt(); }
    }

    private static boolean loopback(String value) {
        return "127.0.0.1".equals(value) || "::1".equals(value) || "localhost".equalsIgnoreCase(value);
    }

    private static void closeQuietly(AutoCloseable value) {
        if (value == null) return;
        try { value.close(); } catch (Exception ignored) { }
    }

    private static final class Request {
        final String host;
        final int port;
        Request(String host, int port) { this.host = host; this.port = port; }
    }
}
