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
                byte[] payload = "socks-check".getBytes(StandardCharsets.US_ASCII);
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
            assertEquals(1, factory.opens);
        } finally { service.close(); }
        assertTrue(factory.channel.cancelled);
    }

    @Test public void nonLoopbackDynamicBindIsRejected() {
        try {
            new SshDynamicForwardService("0.0.0.0", 1080,
                    (host, port) -> { throw new AssertionError("must not open"); });
        } catch (IllegalArgumentException expected) {
            assertTrue(expected.getMessage().contains("loopback"));
        }
    }
}
