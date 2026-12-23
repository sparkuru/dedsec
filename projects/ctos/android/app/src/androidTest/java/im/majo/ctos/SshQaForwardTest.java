package im.majo.ctos;

import static org.junit.Assert.assertEquals;
import static org.junit.Assert.assertFalse;
import static org.junit.Assert.assertNotNull;
import static org.junit.Assert.assertTrue;

import android.app.Instrumentation;
import android.content.Context;
import android.os.Process;
import android.os.SystemClock;
import androidx.test.platform.app.InstrumentationRegistry;
import java.io.ByteArrayOutputStream;
import java.io.DataInputStream;
import java.io.IOException;
import java.io.InputStream;
import java.io.OutputStream;
import java.net.InetAddress;
import java.net.ServerSocket;
import java.net.Socket;
import java.nio.charset.StandardCharsets;
import java.security.SecureRandom;
import java.util.ArrayList;
import java.util.Arrays;
import java.util.List;
import java.util.Locale;
import java.util.Map;
import java.util.UUID;
import org.junit.Assume;
import org.junit.Before;
import org.junit.Test;

/**
 * Headless acceptance for configuration-driven forwarding on the isolated QA SSH
 * service reached through ADB reverse. The real production config evaluator,
 * connector, forward sessions and forward manager are used with an in-memory
 * synthetic vault and synthetic saved credentials; no Activity, UI, real vault
 * file or real account is touched.
 *
 * <p>Required instrumentation arguments are {@code qaPassword}, the one-time
 * synthetic password (never printed), and {@code qaFingerprint}, the expected
 * Ed25519 host-key fingerprint. The only direct endpoint used is
 * 127.0.0.1:32228 as qauser; the server permits forwarding to its own loopback
 * 127.0.0.1:2222.</p>
 */
public final class SshQaForwardTest {
    private static final String TARGET = "im.majo.ctos.qa1008";
    private static final String TEST = TARGET + ".test";
    private static final String ALIAS = "qa-forward";
    private static final String HOST = "127.0.0.1";
    private static final int PORT = 32228;
    private static final String USER = "qauser";
    private static final int SERVER_LOOPBACK = 2222;
    /** Fixed, isolated-container port; a zero remote port is rejected by the evaluator. */
    private static final int REMOTE_PORT = 15086;
    private static final long TIMEOUT_MILLIS = SshRoleContext.MAX_LIFETIME_MILLIS;

    /** Normal runs of another target skip; inside the QA package isolation is asserted. */
    @Before public void onlyIsolatedQaPackage() {
        Instrumentation instrumentation = InstrumentationRegistry.getInstrumentation();
        Context target = instrumentation.getTargetContext();
        Assume.assumeTrue("Only " + TARGET + " runs this acceptance test",
                TARGET.equals(target.getPackageName()));
        assertEquals("Unexpected test package", TEST,
                instrumentation.getContext().getPackageName());
        assertEquals("Unexpected target UID", target.getApplicationInfo().uid, Process.myUid());
        assertTrue("System UID cannot be a QA package",
                Process.myUid() >= Process.FIRST_APPLICATION_UID);
    }

    @Test public void localAndDynamicForwardsReachQaServiceAndReleasePorts() throws Exception {
        byte[] password = qaPassword();
        String fingerprint = qaFingerprint();
        char[] vaultPassword = ("qa-vault-" + UUID.randomUUID()).toCharArray();
        int localPort = freePort();
        int dynamicPort = freePort(localPort);
        Fixture fixture = null;
        SshForwardManager manager = null;
        try {
            fixture = new Fixture(vaultPassword, localDynamicConfig(localPort, dynamicPort),
                    password, fingerprint);
            assertEquals("The config did not produce two forward plans", 2, fixture.plans.size());
            assertEquals(SshConfigEvaluator.Forward.LOCAL, fixture.plans.get(0).type);
            assertEquals(SshConfigEvaluator.Forward.DYNAMIC, fixture.plans.get(1).type);
            assertFalse("A loopback plan must not need an exposure confirmation",
                    fixture.exposureConfirmed);
            manager = new SshForwardManager(fixture.plans,
                    SshForwardSessions.password(fixture.vault, ALIAS, fixture.binding, "", null),
                    fixture.exitOnFailure, false, fixture.gatewayPorts);
            manager.start();
            assertEquals(localPort, port(manager, "local"));
            assertEquals(dynamicPort, port(manager, "dynamic"));
            try (Socket socket = new Socket(HOST, localPort)) {
                socket.setSoTimeout(10_000);
                String received = banner(socket.getInputStream());
                assertTrue("The LocalForward delivered no SSH banner:" + forwardDetail(manager),
                        received.startsWith("SSH-"));
            }
            try (Socket socket = new Socket(HOST, dynamicPort)) {
                socket.setSoTimeout(10_000);
                DataInputStream input = new DataInputStream(socket.getInputStream());
                OutputStream output = socket.getOutputStream();
                output.write(new byte[] {5, 1, 0});
                output.flush();
                assertEquals(5, input.readUnsignedByte());
                assertEquals(0, input.readUnsignedByte());
                output.write(new byte[] {5, 1, 0, 1, 127, 0, 0, 1,
                        (byte)(SERVER_LOOPBACK >> 8), (byte)SERVER_LOOPBACK});
                output.flush();
                byte[] reply = new byte[10];
                input.readFully(reply);
                assertEquals("The SOCKS5 CONNECT was not accepted:" + forwardDetail(manager),
                        0, reply[1]);
                assertTrue("The DynamicForward delivered no SSH banner:" + forwardDetail(manager),
                        banner(input).startsWith("SSH-"));
            }
        } finally {
            if (manager != null) manager.close();
            if (fixture != null) fixture.close();
            VaultCodec.wipe(password);
            Arrays.fill(vaultPassword, '\0');
        }
        assertRefused(localPort);
        assertRefused(dynamicPort);
    }

    @Test public void remoteForwardListensOnlyOnContainerLoopback() throws Exception {
        byte[] password = qaPassword();
        String fingerprint = qaFingerprint();
        char[] vaultPassword = ("qa-vault-" + UUID.randomUUID()).toCharArray();
        Fixture fixture = null;
        SshForwardManager manager = null;
        try (ServerSocket destination = new ServerSocket(0, 1, InetAddress.getByName(HOST))) {
            destination.setSoTimeout(15_000);
            fixture = new Fixture(vaultPassword, remoteConfig(destination.getLocalPort()),
                    password, fingerprint);
            assertEquals("The config did not produce one remote forward plan",
                    1, fixture.plans.size());
            assertEquals("RemoteForward must be a remote plan",
                    SshConfigEvaluator.Forward.REMOTE, fixture.plans.get(0).type);
            assertEquals("The fixed remote listen port must be preserved",
                    REMOTE_PORT, fixture.plans.get(0).listenPort);
            assertTrue("RemoteForward is decided by the server", fixture.plans.get(0).serverDecided);
            assertEquals("The requested bind must stay loopback",
                    SshForwardPlan.Exposure.REMOTE, fixture.plans.get(0).exposure);
            assertTrue("The exact exposure digest must be confirmed", fixture.exposureConfirmed);
            assertEquals("GatewayPorts must remain disabled", 0, fixture.gatewayPorts);
            manager = new SshForwardManager(fixture.plans,
                    SshForwardSessions.password(fixture.vault, ALIAS, fixture.binding, "", null),
                    fixture.exitOnFailure, fixture.exposureConfirmed, fixture.gatewayPorts);
            manager.start();
            assertEquals("The RemoteForward status must report the fixed port",
                    REMOTE_PORT, port(manager, "remote"));

            fixture.beginShell(fingerprint);
            ShellReader shell = new ShellReader(fixture.session, fixture.chain);

            String bindMarker = "CTOS_BIND_" + randomId();
            List<String> bound = listeners(shell.run(fixture.deadline,
                    bindCommand(REMOTE_PORT, bindMarker), bindMarker), REMOTE_PORT);
            assertLoopbackOnly(bound, REMOTE_PORT, forwardDetail(manager));

            String triggerMarker = "CTOS_TRIGGER_" + randomId();
            String triggerText = shell.run(fixture.deadline,
                    triggerCommand(REMOTE_PORT, triggerMarker), triggerMarker);
            assertTrue("The container could not reach the RemoteForward listener:"
                            + forwardDetail(manager),
                    hasLine(triggerText, "CTOS_TRIGGER_OK"));
            try (Socket accepted = destination.accept()) {
                accepted.setSoTimeout(10_000);
                StringBuilder received = new StringBuilder();
                for (int value; received.length() < 64
                        && (value = accepted.getInputStream().read()) >= 0; ) {
                    if (value == '\n') break;
                    received.append((char) value);
                }
                assertEquals("The RemoteForward did not deliver the marker",
                        "CTOS_REMOTE_PING", received.toString().trim());
            }

            manager.close();
            boolean released = false;
            for (int attempt = 0; attempt < 10 && !released; attempt++) {
                String marker = "CTOS_RELEASED_" + attempt + "_" + randomId();
                released = listeners(shell.run(fixture.deadline,
                        bindCommand(REMOTE_PORT, marker), marker), REMOTE_PORT).isEmpty();
                if (!released) SystemClock.sleep(200);
            }
            assertTrue("The RemoteForward listener was not released", released);
        } finally {
            if (manager != null) manager.close();
            if (fixture != null) fixture.close();
            VaultCodec.wipe(password);
            Arrays.fill(vaultPassword, '\0');
        }
    }

    private static String localDynamicConfig(int localPort, int dynamicPort) {
        return "Host " + ALIAS + "\n"
                + "    HostName " + HOST + "\n"
                + "    Port " + PORT + "\n"
                + "    User " + USER + "\n"
                + "    PreferredAuthentications password\n"
                + "    StrictHostKeyChecking ask\n"
                + "    UserKnownHostsFile ~/.ssh/known_hosts\n"
                + "    LocalForward 127.0.0.1:" + localPort + " 127.0.0.1:" + SERVER_LOOPBACK + "\n"
                + "    DynamicForward 127.0.0.1:" + dynamicPort + "\n";
    }

    private static String remoteConfig(int destinationPort) {
        return "Host " + ALIAS + "\n"
                + "    HostName " + HOST + "\n"
                + "    Port " + PORT + "\n"
                + "    User " + USER + "\n"
                + "    PreferredAuthentications password\n"
                + "    StrictHostKeyChecking ask\n"
                + "    UserKnownHostsFile ~/.ssh/known_hosts\n"
                + "    RemoteForward 127.0.0.1:" + REMOTE_PORT + " 127.0.0.1:" + destinationPort + "\n";
    }

    private static byte[] qaPassword() {
        String value = InstrumentationRegistry.getArguments().getString("qaPassword");
        assertNotNull("qaPassword instrumentation argument is required", value);
        byte[] password = value.getBytes(StandardCharsets.UTF_8);
        assertTrue("qaPassword must be a bounded non-empty UTF-8 secret",
                password.length > 0 && password.length <= 8192);
        return password;
    }

    private static String qaFingerprint() {
        String value = InstrumentationRegistry.getArguments().getString("qaFingerprint");
        assertNotNull("qaFingerprint instrumentation argument is required", value);
        assertTrue("qaFingerprint must be an Ed25519 SHA256 fingerprint",
                value.matches("SHA256:[A-Za-z0-9+/]{43}"));
        return value;
    }

    private static int freePort(int... excluded) throws IOException {
        for (;;) {
            int candidate;
            try (ServerSocket probe = new ServerSocket(0, 1, InetAddress.getByName(HOST))) {
                candidate = probe.getLocalPort();
            }
            boolean skip = false;
            for (int value : excluded) if (value == candidate) skip = true;
            if (!skip) return candidate;
        }
    }

    private static Map<String, Object> state(SshForwardManager manager, String type) {
        for (Map<String, Object> entry : manager.status())
            if (type.equals(entry.get("type"))) return entry;
        throw new AssertionError("The " + type + " forward is missing: " + manager.status());
    }

    private static int port(SshForwardManager manager, String type) {
        Map<String, Object> current = state(manager, type);
        assertEquals("The " + type + " forward did not start: " + current + forwardDetail(manager),
                "listening", current.get("state"));
        assertEquals("The " + type + " forward bound an unexpected address: " + current,
                HOST, current.get("bind"));
        return (Integer) current.get("port");
    }

    /** Stable code and detail plus the listener table for a failed forward. */
    private static String forwardDetail(SshForwardManager manager) {
        return " code=" + manager.failureCode() + " detail=" + manager.failureDetail()
                + " status=" + manager.status();
    }

    private static void assertRefused(int port) throws IOException {
        try (Socket socket = new Socket()) {
            socket.connect(new java.net.InetSocketAddress(InetAddress.getByName(HOST), port), 1_000);
            throw new AssertionError("The forward port " + port + " still accepts connections");
        } catch (IOException expected) { }
    }

    /** Read one SSH identification line; the payload is never logged. */
    private static String banner(InputStream input) throws IOException {
        ByteArrayOutputStream line = new ByteArrayOutputStream();
        while (line.size() < 256) {
            int value = input.read();
            if (value < 0) break;
            line.write(value);
            if (value == '\n') break;
        }
        return new String(line.toByteArray(), StandardCharsets.US_ASCII);
    }

    private static String bindCommand(int port, String marker) {
        String hex = String.format(Locale.ROOT, "%04X", port);
        return "grep -h -i ':" + hex + "' /proc/net/tcp /proc/net/tcp6 2>/dev/null"
                + " | sed 's/^/CTOS_LINE /'; echo " + marker;
    }

    private static String triggerCommand(int port, String marker) {
        return "timeout 3 bash -c 'echo CTOS_REMOTE_PING > /dev/tcp/127.0.0.1/" + port + "'"
                + " && echo CTOS_TRIGGER_OK || echo CTOS_TRIGGER_FAILED; echo " + marker;
    }

    /** Local addresses of the LISTEN entries for one port, from /proc/net/tcp[6]. */
    private static List<String> listeners(String text, int port) {
        String suffix = String.format(Locale.ROOT, ":%04X", port);
        List<String> result = new ArrayList<>();
        for (String line : text.split("\n", -1)) {
            String value = line.trim();
            if (!value.startsWith("CTOS_LINE ")) continue;
            String[] fields = value.substring("CTOS_LINE ".length()).trim().split("\\s+");
            if (fields.length < 4 || !"0A".equals(fields[3])) continue;
            if (fields[1].toUpperCase(Locale.ROOT).endsWith(suffix)) result.add(fields[1]);
        }
        return result;
    }

    /**
     * Every remote listener must be IPv4 or IPv6 loopback; a wildcard bind is
     * external exposure and fails even if the server accepted the request.
     */
    private static void assertLoopbackOnly(List<String> addresses, int port, String detail) {
        assertFalse("The RemoteForward has no LISTEN entry:" + detail, addresses.isEmpty());
        String hex = String.format(Locale.ROOT, "%04X", port);
        boolean ipv4 = false;
        for (String address : addresses) {
            String value = address.toUpperCase(Locale.ROOT);
            boolean v4 = value.equals("0100007F:" + hex);
            boolean v6 = value.equals("00000000000000000000000001000000:" + hex)
                    || value.equals("0000000000000000FFFF00000100007F:" + hex);
            assertTrue("The RemoteForward must listen only on IPv4/IPv6 loopback, got "
                    + address + detail, v4 || v6);
            assertFalse("The RemoteForward must never listen on a wildcard address: "
                    + address + detail, value.startsWith("00000000:")
                    || value.startsWith("00000000000000000000000000000000:"));
            ipv4 |= v4;
        }
        assertTrue("The requested IPv4 127.0.0.1 listener is missing: " + addresses + detail,
                ipv4);
    }

    private static boolean hasLine(String text, String expected) {
        for (String line : text.split("\n", -1)) if (expected.equals(line.trim())) return true;
        return false;
    }

    private static String randomId() {
        return UUID.randomUUID().toString().replace("-", "").toUpperCase(Locale.ROOT);
    }

    /** Remove terminal control sequences and CR/backspace redraws before matching text. */
    private static String plainText(String raw) {
        String withoutOsc = raw.replaceAll("\u001B\\][^\u0007]*(?:\u0007|\u001B\\\\)", "");
        String withoutCsi = withoutOsc.replaceAll("\u001B\\[[0-9;?]*[ -/]*[@-~]", "");
        StringBuilder text = new StringBuilder();
        for (int index = 0; index < withoutCsi.length(); index++) {
            char value = withoutCsi.charAt(index);
            if (value == '\r') continue;
            if (value == '\b') {
                if (text.length() > 0) text.setLength(text.length() - 1);
                continue;
            }
            text.append(value);
        }
        return text.toString();
    }

    /** Synthetic vault storage; only this test process owns the envelope bytes. */
    private static final class MemoryStore implements AppSecrets.Store {
        private byte[] envelope;
        private int commits;

        MemoryStore(byte[] envelope) { this.envelope = envelope.clone(); }

        @Override public synchronized byte[] read() {
            return envelope == null ? null : envelope.clone();
        }

        @Override public synchronized byte[] quickMaterial() { return new byte[0]; }

        @Override public void commit(byte[] bytes, byte[] wrapper, AppSecrets.EffectGuard guard)
                throws IOException, VaultException {
            if (bytes == null || guard == null) throw new IOException("Invalid synthetic vault commit");
            guard.beforeCommit();
            byte[] replacement = bytes.clone();
            synchronized (this) {
                VaultCodec.wipe(envelope);
                envelope = replacement;
                commits++;
            }
        }

        synchronized int commits() { return commits; }

        synchronized void wipe() {
            VaultCodec.wipe(envelope);
            envelope = null;
        }
    }

    /**
     * The only host-key decision point. The synthetic known_hosts starts empty, so
     * first contact is NEW; it is accepted only for the exact isolated endpoint and
     * the exact Ed25519 fingerprint supplied by qaFingerprint.
     */
    private static final class Events implements SshPasswordConnector.Events {
        private final String expectedFingerprint;
        private SshPasswordConnector connector;
        private int reviews;

        Events(String expectedFingerprint) { this.expectedFingerprint = expectedFingerprint; }

        @Override public void present(SshHostKeyReviewMailbox.Ticket ticket) throws VaultException {
            assertFalse("A changed host key is never accepted", ticket.changed);
            assertEquals("The review is not for the exact isolated host", HOST, ticket.host);
            assertEquals("The review is not for the exact isolated port", PORT, ticket.port);
            assertEquals("The review is not for the direct QA connection", 0, ticket.hop);
            assertEquals("The QA service must present an Ed25519 host key",
                    "ssh-ed25519", ticket.keyType);
            assertEquals("The QA service host key does not match qaFingerprint",
                    expectedFingerprint, ticket.fingerprint);
            reviews++;
            assertTrue("The exact host-key review was not accepted",
                    connector.decide(ticket.id, ticket.binding, true));
        }

        @Override public void dismiss(SshHostKeyReviewMailbox.Ticket ticket) { }

        int reviews() { return reviews; }
    }

    /**
     * One synthetic vault. After the first host-trust write the session is
     * re-established before any forwarding session starts, matching the proven
     * SshQaJumpTest recovery.
     */
    private static final class Fixture implements AutoCloseable {
        private final char[] vaultPassword;
        private MemoryStore store;
        private AppSecrets vault;
        private String binding;
        private String exposure;
        private List<SshForwardPlan> plans;
        private long deadline;
        private boolean exposureConfirmed, exitOnFailure;
        private int gatewayPorts;
        private SshPasswordConnector shellConnector;
        private SshNativeSession session;
        private SshNativeSession.TerminalChain chain;
        private boolean unlocked;

        Fixture(char[] vaultPassword, String config, byte[] qaPassword, String fingerprint)
                throws Exception {
            this.vaultPassword = vaultPassword;
            deadline = SystemClock.elapsedRealtime() + TIMEOUT_MILLIS;
            store = new MemoryStore(initialEnvelope(vaultPassword, config, qaPassword));
            vault = new AppSecrets(store, SystemClock::elapsedRealtime);
            SshPasswordConnector first = null;
            try {
                vault.attachSshValidator(new SshPasswordManifestValidator());
                vault.session.foreground(true);
                vault.unlock(vaultPassword, () -> { });
                unlocked = true;
                String[] evaluated = evaluate(vault, deadline);
                binding = evaluated[0];
                exposure = evaluated[1];
                Events events = new Events(fingerprint);
                first = new SshPasswordConnector(vault, ALIAS, binding, "", new byte[0],
                        true, false, deadline, () -> { }, events);
                events.connector = first;
                first.setForwardExposure(exposure);
                SshNativeSession established = first.create(() -> false);
                assertNotNull("The isolated SSH service did not establish a session", established);
                assertEquals("The exact QA host key must be reviewed once", 1, events.reviews());
                assertTrue("The approved host key must be persisted in the synthetic vault",
                        store.commits() >= 1);
                plans = first.forwardPlans();
                exposureConfirmed = first.forwardExposureConfirmed();
                exitOnFailure = first.forwardExitOnFailure();
                gatewayPorts = first.forwardGatewayPorts();
            } finally {
                if (first != null) first.close();
            }
            // A trust write can revoke the session; restore foreground and unlock
            // exactly as the passed jump acceptance does before forwarding starts.
            vault.session.foreground(true);
            vault.unlock(vaultPassword, () -> { });
            assertTrue("The vault session was not restored", vault.session.unlocked());
            deadline = SystemClock.elapsedRealtime() + TIMEOUT_MILLIS;
            String[] evaluated = evaluate(vault, deadline);
            binding = evaluated[0];
            exposure = evaluated[1];
        }

        void beginShell(String fingerprint) throws Exception {
            Events events = new Events(fingerprint);
            shellConnector = new SshPasswordConnector(vault, ALIAS, binding, "", new byte[0],
                    true, false, deadline, () -> { }, events);
            events.connector = shellConnector;
            shellConnector.setForwardExposure(exposure);
            session = shellConnector.create(() -> false);
            assertNotNull("The trusted shell session did not establish", session);
            assertEquals("A trusted host key must not be reviewed again", 0, events.reviews());
            chain = SshNativeSession.terminalChain(session);
            session.beginShell(80, 24);
            SshNativeSession.ShellStatus status;
            while ((status = chain.status()).phase != SshNativeSession.ShellPhase.RUNNING) {
                assertFalse("The PTY shell closed before it became ready", status.phase.terminal());
                assertTrue("The PTY shell did not start before the deadline",
                        SystemClock.elapsedRealtime() < deadline);
                chain.step();
                SystemClock.sleep(5);
            }
        }

        @Override public void close() {
            try { if (chain != null) chain.close(); else if (session != null) session.close(); }
            catch (Exception ignored) { }
            try { if (shellConnector != null) shellConnector.close(); } catch (Exception ignored) { }
            if (unlocked && vault != null) vault.session.lock();
            if (store != null) store.wipe();
            Arrays.fill(vaultPassword, '\0');
        }
    }

    /** Bounded PTY command runner used only for container-side observations. */
    private static final class ShellReader {
        private static final int MAX_CAPTURED_OUTPUT = 64 * 1024;
        private final SshNativeSession session;
        private final SshNativeSession.TerminalChain chain;
        private final ByteArrayOutputStream output = new ByteArrayOutputStream();

        ShellReader(SshNativeSession session, SshNativeSession.TerminalChain chain) {
            this.session = session;
            this.chain = chain;
        }

        String run(long deadline, String command, String marker) throws Exception {
            output.reset();
            byte[] bytes = (command + "\n").getBytes(StandardCharsets.US_ASCII);
            try {
                int offset = 0;
                while (offset < bytes.length) {
                    assertTrue("The PTY input deadline expired",
                            SystemClock.elapsedRealtime() < deadline);
                    int accepted = session.writeShell(Arrays.copyOfRange(bytes, offset, bytes.length));
                    if (accepted > 0) offset += accepted;
                    chain.step();
                    SystemClock.sleep(5);
                }
            } finally {
                VaultCodec.wipe(bytes);
            }
            for (;;) {
                chain.step();
                SshNativeSession.ShellStatus status = chain.status();
                if (status.bufferedBytes > 0) {
                    int maximum = Math.min(status.bufferedBytes, SshNativeSession.MAX_SHELL_IO_BYTES);
                    byte[] read = session.readShell(maximum);
                    if (read != null) {
                        if (output.size() + read.length > MAX_CAPTURED_OUTPUT)
                            throw new AssertionError("PTY output exceeded the bounded capture");
                        output.write(read, 0, read.length);
                    }
                }
                String text = plainText(new String(output.toByteArray(), StandardCharsets.UTF_8));
                if (hasLine(text, marker)) return text;
                if (status.phase.terminal() || SystemClock.elapsedRealtime() >= deadline)
                    throw new AssertionError("The shell marker was not observed: " + marker);
                SystemClock.sleep(5);
            }
        }
    }

    /** Current config binding and, only when needed, the approved exposure digest. */
    private static String[] evaluate(AppSecrets vault, long deadline) throws Exception {
        AppSecrets.BundleContext context = vault.newBundleContext(deadline, () -> { });
        try (SshConnectionMaterial.Snapshot snapshot = vault.sshLibrarySnapshot(context)) {
            SshConfigEvaluator.ProfilePlan plan = SshConnectionMaterial.profilePlan(
                    snapshot.manifest, SshConnectionMaterial.ROOT, ALIAS, "", deadline, () -> { });
            List<SshForwardPlan> forwards = SshForwardPlan.from(plan);
            boolean exposure = false;
            for (SshForwardPlan forward : forwards) exposure |= forward.requiresConfirmation();
            return new String[] {SshConnectionMaterial.configBinding(snapshot, ALIAS),
                    exposure ? SshForwardPlan.digest(forwards) : ""};
        } finally {
            vault.cancelBundleContext(context);
        }
    }

    /** Initial synthetic manifest: one config, an empty known_hosts and one saved password. */
    private static byte[] initialEnvelope(char[] vaultPassword, String config, byte[] qaPassword)
            throws Exception {
        SshSavedPassword saved = new SshSavedPassword(
                new SshPasswordProfile(HOST, PORT, USER));
        byte[] configBytes = config.getBytes(StandardCharsets.US_ASCII);
        try (VaultManifest manifest = new VaultManifest(
                VaultCollections.list(new VaultManifest.Entry(
                        VaultManifest.EntryType.SSH_PASSWORD, saved.entryId, saved.target,
                        "QA", "", 0, 0, qaPassword)),
                VaultCollections.list(
                        new VaultManifest.FileObject(VaultManifest.FileType.CONFIG,
                                SshConnectionMaterial.id("config", SshConnectionMaterial.ROOT),
                                SshConnectionMaterial.ROOT,
                                SshConnectionMaterial.id("config-owner", SshConnectionMaterial.ROOT),
                                configBytes, VaultCollections.list(SshConnectionMaterial.HOSTS)),
                        new VaultManifest.FileObject(VaultManifest.FileType.KNOWN_HOSTS,
                                SshConnectionMaterial.id("hosts", SshConnectionMaterial.HOSTS),
                                SshConnectionMaterial.HOSTS,
                                SshConnectionMaterial.id("hosts-owner", SshConnectionMaterial.HOSTS),
                                new byte[0], VaultCollections.list())),
                VaultCollections.list(),
                VaultCollections.list(saved.account()))) {
            return envelope(vaultPassword, manifest);
        } finally {
            VaultCodec.wipe(configBytes);
        }
    }

    /** Encrypt a manifest for the in-memory store; no file or platform keystore is used. */
    private static byte[] envelope(char[] password, VaultManifest manifest) throws Exception {
        byte[] salt = new byte[16];
        new SecureRandom().nextBytes(salt);
        byte[] key = null, plain = null;
        VaultEnvelope envelope = null;
        try {
            key = VaultEnvelope.derive(password, salt);
            plain = manifest.encode();
            envelope = VaultEnvelope.encrypt(UUID.randomUUID(), 1, salt, key, plain);
            return envelope.encode();
        } finally {
            VaultCodec.wipe(salt);
            VaultCodec.wipe(key);
            VaultCodec.wipe(plain);
            if (envelope != null) {
                VaultCodec.wipe(envelope.salt);
                VaultCodec.wipe(envelope.nonce);
                VaultCodec.wipe(envelope.header);
                VaultCodec.wipe(envelope.ciphertext);
            }
        }
    }
}
