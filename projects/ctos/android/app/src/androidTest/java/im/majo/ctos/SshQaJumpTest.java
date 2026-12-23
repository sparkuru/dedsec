package im.majo.ctos;

import static org.junit.Assert.assertEquals;
import static org.junit.Assert.assertFalse;
import static org.junit.Assert.assertNotNull;
import static org.junit.Assert.assertTrue;

import android.content.Context;
import android.os.Bundle;
import android.os.SystemClock;
import androidx.test.platform.app.InstrumentationRegistry;
import java.io.ByteArrayOutputStream;
import java.io.IOException;
import java.lang.reflect.Field;
import java.nio.charset.StandardCharsets;
import java.security.SecureRandom;
import java.util.ArrayList;
import java.util.Arrays;
import java.util.List;
import java.util.Locale;
import java.util.UUID;
import java.util.function.Predicate;
import org.junit.Assume;
import org.junit.Test;

/**
 * Headless two-hop ProxyJump acceptance for the isolated QA SSH service reached through
 * ADB reverse. The production connector, JNI client and an in-memory synthetic vault are
 * used; no Activity, screen-lock state, real vault file or real account is touched.
 *
 * <p>The jump is {@code 127.0.0.1:32228}; the target is reached only through the jump's
 * {@code direct-tcpip} channel to {@code 127.0.0.1:2222}, the same test sshd. Both hops
 * use the same synthetic account and password but different ports, so each host key is
 * reviewed and trusted separately.</p>
 *
 * <p>Required instrumentation arguments are {@code qaPassword}, the one-time synthetic
 * password (never printed), and {@code qaFingerprint}, the expected Ed25519 host-key
 * fingerprint.</p>
 */
public final class SshQaJumpTest {
    private static final String TARGET_PACKAGE = "im.majo.ctos.qa1008";
    private static final String HOST = "127.0.0.1";
    private static final int JUMP_PORT = 32228;
    private static final int TARGET_PORT = 2222;
    private static final String USER = "qauser";
    private static final long TIMEOUT_MILLIS = SshRoleContext.MAX_LIFETIME_MILLIS;
    private static final String CONFIG = "Host jump\n"
            + "    HostName " + HOST + "\n"
            + "    Port " + JUMP_PORT + "\n"
            + "    User " + USER + "\n"
            + "    PreferredAuthentications password\n"
            + "    UserKnownHostsFile ~/.ssh/known_hosts\n"
            + "    StrictHostKeyChecking ask\n"
            + "Host target\n"
            + "    HostName " + HOST + "\n"
            + "    Port " + TARGET_PORT + "\n"
            + "    User " + USER + "\n"
            + "    PreferredAuthentications password\n"
            + "    UserKnownHostsFile ~/.ssh/known_hosts\n"
            + "    StrictHostKeyChecking ask\n"
            + "    ProxyJump jump\n";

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
     * The only host-key decision point. The synthetic known_hosts starts empty, so the jump
     * is reviewed first (hop 0) and the target second (hop 1); each is accepted only for its
     * exact endpoint and the exact Ed25519 fingerprint supplied by qaFingerprint.
     */
    private static final class Events implements SshPasswordConnector.Events {
        private final String expectedFingerprint;
        private final List<Integer> reviews = new ArrayList<>();
        private SshPasswordConnector connector;

        Events(String expectedFingerprint) { this.expectedFingerprint = expectedFingerprint; }

        @Override public void present(SshHostKeyReviewMailbox.Ticket ticket) throws VaultException {
            assertFalse("A changed host key is never accepted", ticket.changed);
            assertEquals("The host-key review is not for the exact isolated host", HOST, ticket.host);
            assertEquals("The QA service must present an Ed25519 host key", "ssh-ed25519", ticket.keyType);
            assertEquals("The QA service host key does not match qaFingerprint",
                    expectedFingerprint, ticket.fingerprint);
            int expectedHop = reviews.size();
            assertEquals("The host-key review is not for the expected ProxyJump hop",
                    expectedHop, ticket.hop);
            assertEquals("The host-key review is not for the exact hop endpoint",
                    expectedHop == 0 ? JUMP_PORT : TARGET_PORT, ticket.port);
            reviews.add(ticket.hop);
            assertTrue("The exact host-key review was not accepted",
                    connector.decide(ticket.id, ticket.binding, true));
        }

        @Override public void dismiss(SshHostKeyReviewMailbox.Ticket ticket) { }

        int reviews() { return reviews.size(); }
    }

    @Test public void proxyJumpRunsTargetShellMarkerAfterSeparateHostTrust() throws Exception {
        Bundle arguments = InstrumentationRegistry.getArguments();
        Context context = InstrumentationRegistry.getInstrumentation().getTargetContext();
        Assume.assumeTrue("This QA acceptance test runs only in " + TARGET_PACKAGE,
                TARGET_PACKAGE.equals(context.getPackageName()));
        String passwordText = arguments.getString("qaPassword");
        String fingerprint = arguments.getString("qaFingerprint");
        assertNotNull("qaPassword instrumentation argument is required", passwordText);
        assertNotNull("qaFingerprint instrumentation argument is required", fingerprint);
        assertTrue("qaFingerprint must be an Ed25519 SHA256 fingerprint",
                fingerprint.matches("SHA256:[A-Za-z0-9+/]{43}"));

        byte[] password = passwordText.getBytes(StandardCharsets.UTF_8);
        char[] vaultPassword = ("qa-vault-" + UUID.randomUUID()).toCharArray();
        MemoryStore store = null;
        AppSecrets vault = null;
        SshPasswordConnector connector = null;
        SshNativeSession.TerminalChain chain = null;
        boolean unlocked = false;
        try {
            assertTrue("qaPassword must be a bounded non-empty UTF-8 secret",
                    password.length > 0 && password.length <= 8192);
            store = new MemoryStore(syntheticVaultEnvelope(vaultPassword));
            vault = new AppSecrets(store, SystemClock::elapsedRealtime);
            vault.attachSshValidator(new SshPasswordManifestValidator());
            vault.session.foreground(true);
            vault.unlock(vaultPassword, () -> { });
            unlocked = true;

            long deadline = SystemClock.elapsedRealtime() + TIMEOUT_MILLIS;
            Events first = new Events(fingerprint);
            connector = openConnector(vault, deadline, first, password);
            VaultException trustSaved = null;
            try { connector.create(() -> false); }
            catch (VaultException failure) { trustSaved = failure; }
            assertNotNull("The target host trust must stop the first connection", trustSaved);
            assertEquals("The target host trust must report a saved receipt",
                    "SSH_JUMP_TRUST_SAVED", trustSaved.code);
            assertEquals("Both ProxyJump hops must be reviewed exactly once", 2, first.reviews());
            assertTrue("Each hop must persist its own trust decision", store.commits() >= 2);
            requireTwoHopRoute(connector);

            connector.close();
            connector = null;

            vault.session.foreground(true);
            vault.unlock(vaultPassword, () -> { });
            deadline = SystemClock.elapsedRealtime() + TIMEOUT_MILLIS;
            requireSeparateTrustEntries(vault, deadline, fingerprint);
            Events second = new Events(fingerprint);
            connector = openConnector(vault, deadline, second, password);
            SshNativeSession session = connector.create(() -> false);
            assertNotNull("The trusted two-hop ProxyJump connection did not establish", session);
            assertEquals("Trusted hosts must not be reviewed again", 0, second.reviews());
            requireTwoHopRoute(connector);
            chain = SshNativeSession.terminalChain(session);
            exerciseTargetShell(session, chain, deadline);
        } finally {
            try {
                if (chain != null) chain.close();
            } finally {
                try {
                    if (connector != null) connector.close();
                } finally {
                    try {
                        if (unlocked) vault.session.lock();
                    } finally {
                        if (store != null) store.wipe();
                        VaultCodec.wipe(password);
                        Arrays.fill(vaultPassword, '\0');
                    }
                }
            }
        }
    }

    private static SshPasswordConnector openConnector(AppSecrets vault, long deadline, Events events,
            byte[] password) throws Exception {
        SshPasswordConnector connector = new SshPasswordConnector(vault, null, "target",
                configBinding(vault, deadline), "", deadline, () -> { }, events);
        events.connector = connector;
        connector.useServerDrivenAuthentication();
        connector.setJumpCredentials(List.of(
                SshPasswordConnector.JumpCredential.temporaryPassword(password),
                SshPasswordConnector.JumpCredential.temporaryPassword(password)));
        return connector;
    }

    private static String configBinding(AppSecrets vault, long deadline) throws Exception {
        AppSecrets.BundleContext context = vault.newBundleContext(deadline, () -> { });
        try (SshConnectionMaterial.Snapshot snapshot = vault.sshLibrarySnapshot(context)) {
            return SshConnectionMaterial.configBinding(snapshot, "target");
        } finally { vault.cancelBundleContext(context); }
    }

    /** A direct fallback would have no jump hops; require the real two-hop chain. */
    private static void requireTwoHopRoute(SshPasswordConnector connector) throws Exception {
        Field field = SshPasswordConnector.class.getDeclaredField("jumpHops");
        field.setAccessible(true);
        Object hops = field.get(connector);
        assertTrue("The connection must use the two-hop ProxyJump route",
                hops instanceof List<?> && ((List<?>) hops).size() == 2);
    }

    /**
     * The same host key must be matched for each endpoint under its own port entry.
     * The production known-hosts inspector handles literal, hashed and shared host
     * selectors, so this does not assume a raw text layout.
     */
    private static void requireSeparateTrustEntries(AppSecrets vault, long deadline,
            String expectedFingerprint) throws Exception {
        AppSecrets.BundleContext context = vault.newBundleContext(deadline, () -> { });
        try (SshConnectionMaterial.Snapshot snapshot = vault.sshLibrarySnapshot(context)) {
            VaultManifest.FileObject hosts = SshConnectionMaterial.file(snapshot.manifest,
                    SshConnectionMaterial.HOSTS);
            assertNotNull("The synthetic known_hosts is missing", hosts);
            requireTrustedEndpoint(hosts.content, JUMP_PORT, deadline, expectedFingerprint);
            requireTrustedEndpoint(hosts.content, TARGET_PORT, deadline, expectedFingerprint);
        } finally { vault.cancelBundleContext(context); }
    }

    private static void requireTrustedEndpoint(byte[] hosts, int port, long deadline,
            String expectedFingerprint) throws Exception {
        try (SshHostTrustMaterial.Result result =
                SshHostTrustMaterial.inspect(hosts, HOST, port, false, deadline)) {
            assertEquals("The " + port + " endpoint must have exactly one trusted host key",
                    1, result.records.size());
            assertTrue("The " + port + " endpoint trust is not an ordinary record", result.canForget);
            SshHostTrustMaterial.Record record = result.records.get(0);
            assertEquals("The " + port + " endpoint must trust an Ed25519 host key",
                    "ssh-ed25519", record.algorithm);
            assertEquals("The " + port + " endpoint trust does not match qaFingerprint",
                    expectedFingerprint, record.fingerprint);
            assertEquals("The " + port + " endpoint trust is not an ordinary record",
                    "none", record.marker);
        }
    }

    /** Run an independent marker line in the target shell, then prove its cleanup. */
    private static void exerciseTargetShell(SshNativeSession session, SshNativeSession.TerminalChain chain,
            long deadline) throws Exception {
        session.beginShell(80, 24);
        SshNativeSession.ShellStatus status;
        while ((status = chain.status()).phase != SshNativeSession.ShellPhase.RUNNING) {
            assertFalse("The target PTY shell closed before it became ready", status.phase.terminal());
            assertTrue("The target PTY shell did not start before the deadline",
                    SystemClock.elapsedRealtime() < deadline);
            chain.step();
            SystemClock.sleep(5);
        }

        PtyReader reader = new PtyReader(session, chain);
        String marker = "CTOS_QA_JUMP_" + UUID.randomUUID().toString()
                .replace("-", "").toUpperCase(Locale.ROOT);
        write(session, chain, deadline, "M=" + marker + "\n"
                + "printf '%s\\n' \"$M\" > \"$HOME/.$M\"\n"
                + "cat \"$HOME/.$M\"\n"
                + "rm -f \"$HOME/.$M\"\n"
                + "[ ! -e \"$HOME/.$M\" ] && printf '%s\\n' \"${M}_CLEAN\"\n"
                + "id -un\n"
                + "unset M\n");
        assertTrue("The independent target marker was not observed",
                reader.await(deadline, text -> hasLine(text, marker)));
        assertTrue("The target marker file was not cleaned",
                reader.await(deadline, text -> hasLine(text, marker + "_CLEAN")));
        assertTrue("The target shell did not run as " + USER,
                reader.await(deadline, text -> hasLine(text, USER)));
    }

    private static boolean hasLine(String text, String expected) {
        for (String line : text.split("\n", -1)) if (expected.equals(line.trim())) return true;
        return false;
    }

    private static void write(SshNativeSession session, SshNativeSession.TerminalChain chain,
            long deadline, String text) throws Exception {
        byte[] bytes = text.getBytes(StandardCharsets.UTF_8);
        try {
            int offset = 0;
            while (offset < bytes.length) {
                assertTrue("The PTY input deadline expired", SystemClock.elapsedRealtime() < deadline);
                int accepted = session.writeShell(Arrays.copyOfRange(bytes, offset, bytes.length));
                if (accepted > 0) offset += accepted;
                chain.step();
                SystemClock.sleep(5);
            }
        } finally {
            VaultCodec.wipe(bytes);
        }
    }

    /** Bounded PTY pump that keeps all output read so far for later assertions. */
    private static final class PtyReader {
        private static final int MAX_CAPTURED_OUTPUT = 256 * 1024;
        private final SshNativeSession session;
        private final SshNativeSession.TerminalChain chain;
        private final ByteArrayOutputStream output = new ByteArrayOutputStream();

        PtyReader(SshNativeSession session, SshNativeSession.TerminalChain chain) {
            this.session = session;
            this.chain = chain;
        }

        boolean await(long deadline, Predicate<String> condition) throws Exception {
            for (;;) {
                chain.step();
                SshNativeSession.ShellStatus status = chain.status();
                if (status.bufferedBytes > 0) {
                    int maximum = Math.min(status.bufferedBytes, SshNativeSession.MAX_SHELL_IO_BYTES);
                    byte[] bytes = session.readShell(maximum);
                    if (bytes != null) {
                        if (output.size() + bytes.length > MAX_CAPTURED_OUTPUT)
                            throw new AssertionError("PTY output exceeded the bounded capture");
                        output.write(bytes, 0, bytes.length);
                    }
                }
                if (condition.test(text())) return true;
                if (status.phase.terminal() || SystemClock.elapsedRealtime() >= deadline) return false;
                SystemClock.sleep(5);
            }
        }

        String text() {
            return plainText(new String(output.toByteArray(), StandardCharsets.UTF_8));
        }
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

    /** Encrypt the synthetic two-host config for the in-memory store; no file or keystore is used. */
    private static byte[] syntheticVaultEnvelope(char[] password) throws Exception {
        byte[] config = CONFIG.getBytes(StandardCharsets.US_ASCII);
        byte[] hosts = new byte[0];
        byte[] salt = new byte[16];
        new SecureRandom().nextBytes(salt);
        byte[] key = null, plain = null;
        VaultEnvelope envelope = null;
        try (VaultManifest manifest = new VaultManifest(List.of(), List.of(
                new VaultManifest.FileObject(VaultManifest.FileType.CONFIG,
                        SshConnectionMaterial.id("config", SshConnectionMaterial.ROOT),
                        SshConnectionMaterial.ROOT,
                        SshConnectionMaterial.id("config-owner", SshConnectionMaterial.ROOT),
                        config, List.of(SshConnectionMaterial.HOSTS)),
                new VaultManifest.FileObject(VaultManifest.FileType.KNOWN_HOSTS,
                        SshConnectionMaterial.id("hosts", SshConnectionMaterial.HOSTS),
                        SshConnectionMaterial.HOSTS,
                        SshConnectionMaterial.id("hosts-owner", SshConnectionMaterial.HOSTS),
                        hosts, List.of())), List.of(), List.of())) {
            key = VaultEnvelope.derive(password, salt);
            plain = manifest.encode();
            envelope = VaultEnvelope.encrypt(UUID.randomUUID(), 1, salt, key, plain);
            return envelope.encode();
        } finally {
            VaultCodec.wipe(config);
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
