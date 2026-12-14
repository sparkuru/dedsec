package im.majo.ctos;

import static org.junit.Assert.assertArrayEquals;
import static org.junit.Assert.assertEquals;
import static org.junit.Assert.assertTrue;

import java.io.DataInputStream;
import java.io.InputStream;
import java.io.OutputStream;
import java.net.InetAddress;
import java.net.Socket;
import java.nio.charset.StandardCharsets;
import java.util.ArrayDeque;
import java.util.ArrayList;
import java.util.List;
import org.junit.Test;

public final class SshDynamicForwardServiceTest {
    private static final class EchoChannel implements SshLocalForwardService.Channel {
        final ArrayDeque<byte[]> output = new ArrayDeque<>();
        boolean cancelled;
        @Override public void cancel() { cancelled = true; }
        @Override public int write(byte[] bytes) { output.add(bytes.clone()); return bytes.length; }
        @Override public byte[] read(int maximum) { byte[] next = output.poll(); return next == null ? new byte[0] : next; }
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
            assertEquals(443, port);
            return channel;
        }
    }

    private static final class RecordingFactory implements SshLocalForwardService.Channels {
        final List<EchoChannel> channels = new ArrayList<>();
        final List<String> hosts = new ArrayList<>();
        final List<Integer> ports = new ArrayList<>();
        @Override public SshLocalForwardService.Channel open(String host, int port) {
            EchoChannel channel = new EchoChannel();
            channels.add(channel);
            hosts.add(host);
            ports.add(port);
            return channel;
        }
    }

    @Test public void socksConnectPumpsThroughSuppliedChannelAndStops() throws Exception {
        Factory factory = new Factory();
        SshDynamicForwardService service = new SshDynamicForwardService("127.0.0.1", 0, factory);
        try {
            service.start();
            try (Socket socket = new Socket(InetAddress.getByName("127.0.0.1"), service.localPort())) {
                socket.setSoTimeout(5000);
                OutputStream output = socket.getOutputStream();
                DataInputStream input = new DataInputStream(socket.getInputStream());
                output.write(new byte[] {5, 1, 0}); output.flush();
                assertEquals(5, input.readUnsignedByte());
                assertEquals(0, input.readUnsignedByte());
                byte[] host = "target.invalid".getBytes(StandardCharsets.US_ASCII);
                byte[] request = new byte[7 + host.length];
                request[0] = 5; request[1] = 1; request[2] = 0; request[3] = 3;
                request[4] = (byte)host.length;
                System.arraycopy(host, 0, request, 5, host.length);
                request[5 + host.length] = 1; request[6 + host.length] = (byte)187;
                output.write(request); output.flush();
                for (int index = 0; index < 10; index++) input.readUnsignedByte();
                assertEcho(input, output, "socks-check");
            }
            assertEquals(1, factory.opens);
        } finally { service.close(); }
        assertTrue(factory.channel.cancelled);
    }

    @Test public void socks4aIpv4ConnectPumpsThroughSuppliedChannel() throws Exception {
        RecordingFactory factory = new RecordingFactory();
        SshDynamicForwardService service = new SshDynamicForwardService("127.0.0.1", 0, factory);
        try {
            service.start();
            try (Socket socket = new Socket(InetAddress.getByName("127.0.0.1"), service.localPort())) {
                socket.setSoTimeout(5000);
                OutputStream output = socket.getOutputStream();
                DataInputStream input = new DataInputStream(socket.getInputStream());
                output.write(new byte[] {4, 1, 1, (byte)187, 127, 0, 0, 1, 'u', 0}); output.flush();
                assertSocks4Accepted(input);
                assertEcho(input, output, "socks4-check");
            }
            assertEquals(List.of("127.0.0.1"), factory.hosts);
            assertEquals(List.of(443), factory.ports);
        } finally { service.close(); }
        for (EchoChannel channel : factory.channels) assertTrue(channel.cancelled);
    }

    @Test public void socks4aDomainConnectPumpsThroughSuppliedChannel() throws Exception {
        RecordingFactory factory = new RecordingFactory();
        SshDynamicForwardService service = new SshDynamicForwardService("127.0.0.1", 0, factory);
        try {
            service.start();
            try (Socket socket = new Socket(InetAddress.getByName("127.0.0.1"), service.localPort())) {
                socket.setSoTimeout(5000);
                OutputStream output = socket.getOutputStream();
                DataInputStream input = new DataInputStream(socket.getInputStream());
                byte[] request = concat(
                        new byte[] {4, 1, 1, (byte)187, 0, 0, 0, 1, 'u', 0},
                        "target.invalid".getBytes(StandardCharsets.US_ASCII), new byte[] {0});
                output.write(request); output.flush();
                assertSocks4Accepted(input);
                assertEcho(input, output, "socks4a-check");
            }
            assertEquals(List.of("target.invalid"), factory.hosts);
            assertEquals(List.of(443), factory.ports);
        } finally { service.close(); }
        for (EchoChannel channel : factory.channels) assertTrue(channel.cancelled);
    }

    @Test public void socks4BindIsRejectedWithFailureReply() throws Exception {
        RecordingFactory factory = new RecordingFactory();
        SshDynamicForwardService service = new SshDynamicForwardService("127.0.0.1", 0, factory);
        try {
            service.start();
            try (Socket socket = new Socket(InetAddress.getByName("127.0.0.1"), service.localPort())) {
                socket.setSoTimeout(5000);
                OutputStream output = socket.getOutputStream();
                DataInputStream input = new DataInputStream(socket.getInputStream());
                output.write(new byte[] {4, 2, 1, (byte)187, 127, 0, 0, 1, 0}); output.flush();
                assertEquals(0, input.readUnsignedByte());
                assertEquals(0x5b, input.readUnsignedByte());
            }
            assertTrue(factory.channels.isEmpty());
        } finally { service.close(); }
    }

    @Test public void closeUnblocksAnIncompleteHandshake() throws Exception {
        RecordingFactory factory = new RecordingFactory();
        SshDynamicForwardService service = new SshDynamicForwardService("127.0.0.1", 0, factory);
        service.start();
        Socket socket = new Socket(InetAddress.getByName("127.0.0.1"), service.localPort());
        try {
            socket.getOutputStream().write(5); // an unfinished SOCKS5 greeting
            socket.getOutputStream().flush();
            Thread.sleep(50);
            long started = System.nanoTime();
            service.close();
            long elapsedMillis = (System.nanoTime() - started) / 1_000_000;
            assertTrue("close must not wait for the handshake timeout", elapsedMillis < 2500);
        } finally {
            service.close();
            socket.close();
        }
        assertTrue(factory.channels.isEmpty());
    }

    @Test public void stopClosesEverySimultaneousSocksSession() throws Exception {
        java.util.List<EchoChannel> channels =
                java.util.Collections.synchronizedList(new java.util.ArrayList<>());
        SshDynamicForwardService service = new SshDynamicForwardService("127.0.0.1", 0,
                (host, port) -> {
                    assertEquals("target.invalid", host);
                    assertEquals(443, port);
                    EchoChannel channel = new EchoChannel();
                    channels.add(channel);
                    return channel;
                });
        Socket first = null, second = null;
        try {
            service.start();
            first = new Socket(InetAddress.getByName("127.0.0.1"), service.localPort());
            second = new Socket(InetAddress.getByName("127.0.0.1"), service.localPort());
            socks5Echo(first, "first-socks");
            socks5Echo(second, "second-socks");
            assertEquals(2, channels.size());
        } finally {
            service.close();
            if (first != null) first.close();
            if (second != null) second.close();
        }
        for (EchoChannel channel : channels) assertTrue(channel.cancelled);
    }

    private static void socks5Echo(Socket socket, String text) throws Exception {
        socket.setSoTimeout(5000);
        OutputStream output = socket.getOutputStream();
        DataInputStream input = new DataInputStream(socket.getInputStream());
        output.write(new byte[] {5, 1, 0});
        output.flush();
        assertEquals(5, input.readUnsignedByte());
        assertEquals(0, input.readUnsignedByte());
        byte[] host = "target.invalid".getBytes(StandardCharsets.US_ASCII);
        byte[] request = new byte[7 + host.length];
        request[0] = 5; request[1] = 1; request[2] = 0; request[3] = 3;
        request[4] = (byte)host.length;
        System.arraycopy(host, 0, request, 5, host.length);
        request[5 + host.length] = 1;
        request[6 + host.length] = (byte)187;
        output.write(request);
        output.flush();
        for (int index = 0; index < 10; index++) input.readUnsignedByte();
        assertEcho(input, output, text);
    }

    @Test public void nonLoopbackDynamicBindIsRejected() {
        try {
            new SshDynamicForwardService("0.0.0.0", 1080,
                    (host, port) -> { throw new AssertionError("must not open"); });
        } catch (IllegalArgumentException expected) {
            assertTrue(expected.getMessage().contains("loopback"));
        }
    }

    private static void assertSocks4Accepted(DataInputStream input) throws Exception {
        assertEquals(0, input.readUnsignedByte());
        assertEquals(0x5a, input.readUnsignedByte());
        for (int index = 0; index < 6; index++) input.readUnsignedByte();
    }

    private static void assertEcho(DataInputStream input, OutputStream output, String text)
            throws Exception {
        byte[] payload = text.getBytes(StandardCharsets.US_ASCII);
        output.write(payload); output.flush();
        byte[] received = new byte[payload.length];
        int offset = 0;
        while (offset < received.length) {
            int count = input.read(received, offset, received.length - offset);
            if (count < 0) break;
            offset += count;
        }
        assertArrayEquals(payload, java.util.Arrays.copyOf(received, offset));
    }

    private static byte[] concat(byte[]... parts) {
        int length = 0;
        for (byte[] part : parts) length += part.length;
        byte[] result = new byte[length];
        int offset = 0;
        for (byte[] part : parts) {
            System.arraycopy(part, 0, result, offset, part.length);
            offset += part.length;
        }
        return result;
    }
}
