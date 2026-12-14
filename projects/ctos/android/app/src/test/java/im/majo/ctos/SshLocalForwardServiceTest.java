package im.majo.ctos;

import static org.junit.Assert.assertArrayEquals;
import static org.junit.Assert.assertEquals;
import static org.junit.Assert.assertTrue;
import static org.junit.Assert.fail;

import java.io.IOException;
import java.io.InputStream;
import java.io.OutputStream;
import java.net.InetAddress;
import java.net.Socket;
import java.util.ArrayDeque;
import java.util.Arrays;
import java.util.concurrent.atomic.AtomicInteger;
import org.junit.Test;

public final class SshLocalForwardServiceTest {
    private static final class EchoChannel implements SshLocalForwardService.Channel {
        final ArrayDeque<byte[]> output = new ArrayDeque<>();
        boolean cancelled;
        @Override public void cancel() { cancelled = true; }
        @Override public int write(byte[] bytes) {
            output.add(bytes.clone());
            return bytes.length;
        }
        @Override public byte[] read(int maximum) {
            byte[] next = output.poll();
            return next == null ? new byte[0] : next;
        }
        @Override public void step() { }
        @Override public boolean live() { return !cancelled; }
        @Override public void close() { cancel(); }
    }

    private static final class Factory implements SshLocalForwardService.Channels {
        final EchoChannel channel = new EchoChannel();
        int opens;
        @Override public SshLocalForwardService.Channel open(String host, int port) {
            opens++;
            assertEquals("target.invalid", host);
            assertEquals(80, port);
            return channel;
        }
    }

    @Test public void listenerPumpsOneConnectionAndClosesOnStop() throws Exception {
        Factory factory = new Factory();
        SshLocalForward spec = new SshLocalForward("127.0.0.1", 0, "target.invalid", 80);
        SshLocalForwardService service = new SshLocalForwardService(spec, factory);
        try {
            service.start();
            int port = service.localPort();
            assertTrue(port > 0);
            try (Socket socket = new Socket(InetAddress.getByName("127.0.0.1"), port)) {
                OutputStream output = socket.getOutputStream();
                InputStream input = socket.getInputStream();
                byte[] payload = "forward-check".getBytes(java.nio.charset.StandardCharsets.US_ASCII);
                output.write(payload);
                output.flush();
                byte[] received = new byte[payload.length];
                int offset = 0;
                while (offset < received.length) {
                    int count = input.read(received, offset, received.length - offset);
                    if (count < 0) break;
                    offset += count;
                }
                assertArrayEquals(payload, Arrays.copyOf(received, offset));
            }
            assertEquals(1, factory.opens);
        } finally {
            service.close();
            service.awaitStopped(2000);
        }
        assertTrue(factory.channel.cancelled);
    }

    @Test public void stopClosesEverySimultaneousConnection() throws Exception {
        java.util.List<EchoChannel> channels =
                java.util.Collections.synchronizedList(new java.util.ArrayList<>());
        SshLocalForwardService service = new SshLocalForwardService(
                new SshLocalForward("127.0.0.1", 0, "target.invalid", 80), (host, port) -> {
                    EchoChannel channel = new EchoChannel();
                    channels.add(channel);
                    return channel;
                });
        Socket first = null, second = null;
        try {
            service.start();
            int port = service.localPort();
            first = new Socket(InetAddress.getByName("127.0.0.1"), port);
            second = new Socket(InetAddress.getByName("127.0.0.1"), port);
            assertEcho(first, "first-connection");
            assertEcho(second, "second-connection");
            assertEquals(2, channels.size());
        } finally {
            service.close();
            service.awaitStopped(2000);
            if (first != null) first.close();
            if (second != null) second.close();
        }
        for (EchoChannel channel : channels) assertTrue(channel.cancelled);
    }

    private static void assertEcho(Socket socket, String text) throws Exception {
        socket.setSoTimeout(5000);
        byte[] payload = text.getBytes(java.nio.charset.StandardCharsets.US_ASCII);
        socket.getOutputStream().write(payload);
        socket.getOutputStream().flush();
        byte[] received = new byte[payload.length];
        int offset = 0;
        while (offset < received.length) {
            int count = socket.getInputStream().read(received, offset, received.length - offset);
            if (count < 0) break;
            offset += count;
        }
        assertArrayEquals(payload, Arrays.copyOf(received, offset));
    }

    @Test public void nonLoopbackBindIsRejected() {
        try {
            new SshLocalForwardService(new SshLocalForward("0.0.0.0", 1234, "target.invalid", 80),
                    (host, port) -> { throw new AssertionError("must not open"); });
        } catch (IllegalArgumentException expected) {
            assertTrue(expected.getMessage().contains("loopback"));
        }
    }

    @Test public void portConflictFailsWithoutReplacingTheExistingListener() throws Exception {
        Factory factory = new Factory();
        SshLocalForwardService first = new SshLocalForwardService(
                new SshLocalForward("127.0.0.1", 0, "target.invalid", 80), factory);
        SshLocalForwardService second = new SshLocalForwardService(
                new SshLocalForward("127.0.0.1", 0, "target.invalid", 80), factory);
        try {
            first.start();
            SshLocalForward spec = new SshLocalForward("127.0.0.1", first.localPort(), "target.invalid", 80);
            second = new SshLocalForwardService(spec, factory);
            try { second.start(); fail("a conflicting bind must fail"); }
            catch (IOException expected) { }
            try (Socket socket = new Socket(InetAddress.getByName("127.0.0.1"), first.localPort())) {
                OutputStream output = socket.getOutputStream();
                InputStream input = socket.getInputStream();
                byte[] payload = "still-bound".getBytes(java.nio.charset.StandardCharsets.US_ASCII);
                output.write(payload); output.flush();
                byte[] received = new byte[payload.length];
                int offset = 0;
                while (offset < received.length) {
                    int count = input.read(received, offset, received.length - offset);
                    if (count < 0) break;
                    offset += count;
                }
                assertArrayEquals(payload, Arrays.copyOf(received, offset));
            }
        } finally {
            second.close();
            first.close();
            first.awaitStopped(2000);
            second.awaitStopped(2000);
        }
    }

    @Test public void channelOpenFailureClosesTheLocalSocketAndKeepsTheListener() throws Exception {
        AtomicInteger opens = new AtomicInteger();
        EchoChannel channel = new EchoChannel();
        SshLocalForwardService service = new SshLocalForwardService(
                new SshLocalForward("127.0.0.1", 0, "target.invalid", 80), (host, port) -> {
                    if (opens.getAndIncrement() == 0) throw new IOException("synthetic channel refusal");
                    return channel;
                });
        try {
            service.start();
            try (Socket failed = new Socket(InetAddress.getByName("127.0.0.1"), service.localPort())) {
                failed.setSoTimeout(3000);
                assertEquals(-1, failed.getInputStream().read());
            } catch (java.net.SocketException expected) { }
            try (Socket socket = new Socket(InetAddress.getByName("127.0.0.1"), service.localPort())) {
                OutputStream output = socket.getOutputStream();
                InputStream input = socket.getInputStream();
                byte[] payload = "after-refusal".getBytes(java.nio.charset.StandardCharsets.US_ASCII);
                output.write(payload); output.flush();
                byte[] received = new byte[payload.length];
                int offset = 0;
                while (offset < received.length) {
                    int count = input.read(received, offset, received.length - offset);
                    if (count < 0) break;
                    offset += count;
                }
                assertArrayEquals(payload, Arrays.copyOf(received, offset));
            }
            assertEquals(2, opens.get());
        } finally {
            service.close();
            service.awaitStopped(2000);
        }
    }
}
