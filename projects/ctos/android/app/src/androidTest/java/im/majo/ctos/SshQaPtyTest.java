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
import java.nio.charset.StandardCharsets;
import java.security.SecureRandom;
import java.util.Arrays;
import java.util.Locale;
import java.util.UUID;
import java.util.function.Predicate;
import org.junit.Assume;
import org.junit.Test;

/**
 * Headless acceptance for the isolated QA SSH service reached through ADB reverse.
 * The production connector, JNI client and an in-memory synthetic vault are used; no
 * Activity, screen-lock state, real vault file or real account is touched.
 *
 * <p>Required instrumentation arguments are {@code qaPassword}, the one-time synthetic
 * password (never printed), and {@code qaFingerprint}, the expected Ed25519 host-key
 * fingerprint. Only 127.0.0.1:32228 as qauser is accepted.</p>
 */
public final class SshQaPtyTest {
    private static final String TARGET_PACKAGE = "im.majo.ctos.qa1008";
    private static final String HOST = "127.0.0.1";
    private static final int PORT = 32228;
    private static final String USER = "qauser";
    private static final long TIMEOUT_MILLIS = SshRoleContext.MAX_LIFETIME_MILLIS;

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
     * The only host-key decision point. The synthetic known_hosts starts empty, so first
     * contact is NEW; it is accepted only for the exact isolated endpoint and the exact
     * Ed25519 fingerprint supplied by qaFingerprint. Anything else stays unaccepted.
     */
    private static final class Events implements SshPasswordConnector.Events {
        private final String expectedFingerprint;
        private SshPasswordConnector connector;
        private int reviews;

        Events(String expectedFingerprint) { this.expectedFingerprint = expectedFingerprint; }

        @Override public void present(SshHostKeyReviewMailbox.Ticket ticket) throws VaultException {
            assertFalse("A changed host key is never accepted", ticket.changed);
            assertEquals("The host-key review is not for the exact isolated host", HOST, ticket.host);
            assertEquals("The host-key review is not for the exact isolated port", PORT, ticket.port);
            assertEquals("The host-key review is not for the direct QA connection", 0, ticket.hop);
            assertEquals("The QA service must present an Ed25519 host key", "ssh-ed25519", ticket.keyType);
            assertEquals("The QA service host key does not match qaFingerprint",
                    expectedFingerprint, ticket.fingerprint);
            reviews++;
            assertTrue("The exact host-key review was not accepted",
                    connector.decide(ticket.id, ticket.binding, true));
        }

        @Override public void dismiss(SshHostKeyReviewMailbox.Ticket ticket) { }

        int reviews() { return reviews; }
    }

    @Test public void passwordPtyRunsUniqueMarkerAndTabCompletedWhoami() throws Exception {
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
            store = new MemoryStore(emptyVaultEnvelope(vaultPassword));
            vault = new AppSecrets(store, SystemClock::elapsedRealtime);
            vault.attachSshValidator(new SshPasswordManifestValidator());
            vault.session.foreground(true);
            vault.unlock(vaultPassword, () -> { });
            unlocked = true;

            long deadline = SystemClock.elapsedRealtime() + TIMEOUT_MILLIS;
            Events events = new Events(fingerprint);
            connector = new SshPasswordConnector(vault, new SshPasswordProfile(HOST, PORT, USER),
                    password, false, false, deadline, () -> { }, events);
            events.connector = connector;
            SshNativeSession session = connector.create(() -> false);
            assertNotNull("The isolated SSH service did not establish a session", session);
            assertEquals("The exact QA host key must be reviewed once", 1, events.reviews());
            assertTrue("The approved host key must be persisted in the synthetic vault",
                    store.commits() >= 1);

            chain = SshNativeSession.terminalChain(session);
            exercisePty(session, chain, deadline);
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

    /** Run the marker command, then prove Tab completion of whoam before asserting qauser. */
    private static void exercisePty(SshNativeSession session, SshNativeSession.TerminalChain chain,
            long deadline) throws Exception {
        session.beginShell(80, 24);
        SshNativeSession.ShellStatus status;
        while ((status = chain.status()).phase != SshNativeSession.ShellPhase.RUNNING) {
            assertFalse("The PTY shell closed before it became ready", status.phase.terminal());
            assertTrue("The PTY shell did not start before the deadline",
                    SystemClock.elapsedRealtime() < deadline);
            chain.step();
            SystemClock.sleep(5);
        }

        PtyReader reader = new PtyReader(session, chain);
        String marker = "CTOS_QA_" + UUID.randomUUID().toString()
                .replace("-", "").toUpperCase(Locale.ROOT);
        write(session, chain, deadline, "echo " + marker + "\n");
        assertTrue("The unique marker was not observed in the PTY",
                reader.await(deadline, text -> hasLine(text, marker)));
        write(session, chain, deadline, "whoam");
        assertTrue("The typed whoam prefix was not echoed",
                reader.await(deadline, text -> text.contains("whoam")));
        write(session, chain, deadline, "\t");
        assertTrue("Tab did not complete whoam to whoami",
                reader.await(deadline, text -> text.contains("whoami")));
        reader.reset();
        write(session, chain, deadline, "\n");
        assertTrue("The completed whoami command did not report " + USER,
                reader.await(deadline, SshQaPtyTest::hasQaUserLine));
    }

    private static boolean hasLine(String text, String expected) {
        for (String line : text.split("\n", -1)) if (expected.equals(line.trim())) return true;
        return false;
    }

    private static boolean hasQaUserLine(String text) { return hasLine(text, USER); }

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

        void reset() { output.reset(); }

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

    /** Encrypt an empty manifest for the in-memory store; no file or platform keystore is used. */
    private static byte[] emptyVaultEnvelope(char[] password) throws Exception {
        byte[] salt = new byte[16];
        new SecureRandom().nextBytes(salt);
        byte[] key = null, plain = null;
        VaultEnvelope envelope = null;
        try (VaultManifest manifest = VaultManifest.empty()) {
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
