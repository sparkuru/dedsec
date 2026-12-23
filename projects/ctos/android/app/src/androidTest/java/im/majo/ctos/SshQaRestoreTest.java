package im.majo.ctos;

import static org.junit.Assert.assertArrayEquals;
import static org.junit.Assert.assertEquals;
import static org.junit.Assert.assertFalse;
import static org.junit.Assert.assertNotNull;
import static org.junit.Assert.assertTrue;
import static org.junit.Assert.fail;

import android.os.Bundle;
import android.os.SystemClock;
import androidx.test.platform.app.InstrumentationRegistry;
import java.io.IOException;
import java.nio.charset.StandardCharsets;
import java.security.SecureRandom;
import java.util.Arrays;
import java.util.List;
import java.util.Map;
import java.util.UUID;
import org.junit.Assume;
import org.junit.Before;
import org.junit.Test;

/**
 * Headless AC9/AC10 acceptance for the isolated im.majo.ctos.qa1008 package.
 *
 * <p>An SSH password is explicitly saved beside a TOTP entry, the vault is exported, and
 * the ciphertext is restored into a second fresh in-memory store through the production
 * candidate reviewer. The restored store must keep both entries, its saved password must
 * still open 127.0.0.1:32228 as qauser, and a wrong source or target password must not
 * change the target. The two stores are two in-memory instances, not two devices.</p>
 *
 * <p>Required instrumentation arguments are {@code qaPassword}, the one-time synthetic
 * password (never printed), and {@code qaFingerprint}, the expected Ed25519 host-key
 * fingerprint. No Activity, UI, real vault file, real account or device state is used.</p>
 */
public final class SshQaRestoreTest {
    private static final String TARGET_PACKAGE = "im.majo.ctos.qa1008";
    private static final String HOST = "127.0.0.1";
    private static final int PORT = 32228;
    private static final String USER = "qauser";
    private static final String TOTP_ID = "qa-restore-totp";
    private static final String TOTP_IDENTITY = "QA:restore";
    private static final String TOTP_LABEL = "QA restore";
    private static final String TOTP_SEED = "12345678901234567890";
    private static final long TIMEOUT_MILLIS = SshRoleContext.MAX_LIFETIME_MILLIS;

    @Before public void onlyIsolatedQaPackage() {
        Assume.assumeTrue("Only the isolated QA package is in scope",
                TARGET_PACKAGE.equals(InstrumentationRegistry.getInstrumentation()
                        .getTargetContext().getPackageName()));
    }

    /** Synthetic vault storage; only this test process owns the envelope bytes. */
    private static final class MemoryStore implements AppSecrets.Store {
        private byte[] envelope;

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
            }
        }

        synchronized void wipe() {
            VaultCodec.wipe(envelope);
            envelope = null;
        }
    }

    /**
     * Only the exact QA endpoint and the supplied Ed25519 fingerprint may be accepted.
     * A saved password is read from the vault by the product, so no password prompt is
     * expected here.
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

        @Override public void present(SshPasswordMailbox.Ticket ticket) {
            throw new AssertionError("A restored saved password must be read from the vault, not prompted");
        }

        @Override public void dismiss(SshPasswordMailbox.Ticket ticket) { }

        int reviews() { return reviews; }
    }

    @Test public void mixedRestoreKeepsSshLoginAndTotpAndWrongPasswordsKeepTarget() throws Exception {
        Bundle arguments = InstrumentationRegistry.getArguments();
        String passwordText = arguments.getString("qaPassword");
        String fingerprint = arguments.getString("qaFingerprint");
        assertNotNull("qaPassword instrumentation argument is required", passwordText);
        assertNotNull("qaFingerprint instrumentation argument is required", fingerprint);
        assertTrue("qaFingerprint must be an Ed25519 SHA256 fingerprint",
                fingerprint.matches("SHA256:[A-Za-z0-9+/]{43}"));

        byte[] password = passwordText.getBytes(StandardCharsets.UTF_8);
        char[] sourcePassword = ("qa-source-" + UUID.randomUUID()).toCharArray();
        char[] targetPassword = ("qa-target-" + UUID.randomUUID()).toCharArray();
        MemoryStore sourceStore = null, targetStore = null;
        AppSecrets source = null, target = null;
        byte[] exported = null;
        SshPasswordConnector connector = null;
        try {
            assertTrue("qaPassword must be a bounded non-empty UTF-8 secret",
                    password.length > 0 && password.length <= 8192);
            SshPasswordProfile profile = new SshPasswordProfile(HOST, PORT, USER);

            sourceStore = new MemoryStore(emptyVaultEnvelope(sourcePassword));
            source = new AppSecrets(sourceStore, SystemClock::elapsedRealtime);
            AppSecretsOwner.configure(source, true);
            source.session.foreground(true);
            source.unlock(sourcePassword, () -> { });

            VaultOperation totpOperation = source.beginTotpSave(TOTP_ID);
            try {
                source.addTotp(totpOperation, TOTP_ID, TOTP_IDENTITY, TOTP_LABEL,
                        TOTP_SEED.getBytes(StandardCharsets.US_ASCII), () -> { });
            } finally {
                source.cancelOperation(totpOperation);
            }

            // AC9: explicitly save the QA password, rather than keeping it for one session.
            AppSecrets.SshEntryMutationContext context = source.newPasswordMutationContext(
                    source.session.epoch(), SystemClock.elapsedRealtime() + 60_000, () -> { },
                    profile, false);
            VaultOperation saveOperation = source.beginPasswordMutation(context, "qa-restore", true);
            try {
                source.savePassword(saveOperation, password, () -> { });
            } finally {
                source.cancelOperation(saveOperation);
                context.cancel();
            }

            exported = source.export(sourcePassword, () -> { });

            targetStore = new MemoryStore(emptyVaultEnvelope(targetPassword));
            target = new AppSecrets(targetStore, SystemClock::elapsedRealtime);
            AppSecretsOwner.configure(target, true);
            target.session.foreground(true);
            target.unlock(targetPassword, () -> { });

            final AppSecrets targetVault = target;
            final MemoryStore targetMemory = targetStore;
            final byte[] backup = exported;
            byte[] originalTarget = targetMemory.read();
            requireRejected("VAULT_AUTHENTICATION", () -> targetVault.preview(backup,
                    "wrong-source".toCharArray(), targetPassword, "wrong-source", () -> { }));
            assertArrayEquals("A wrong source password must not change the target",
                    originalTarget, targetMemory.read());
            requireRejected("VAULT_AUTHENTICATION", () -> targetVault.preview(backup,
                    sourcePassword, "wrong-target".toCharArray(), "wrong-target", () -> { }));
            assertArrayEquals("A wrong target password must not change the target",
                    originalTarget, targetMemory.read());

            // AC10: the production candidate reviewer must review the mixed projection.
            AppSecrets.ImportPreview preview = targetVault.preview(backup, sourcePassword,
                    targetPassword, "qa-restore", () -> { });
            assertNotNull("The production candidate reviewer must produce a review projection",
                    preview.reviewMap());
            target.importCommit(preview.id, preview.reviewBinding, true, () -> { });
            assertFalse("A completed restore locks the target", target.session.unlocked());

            target.unlock(sourcePassword, () -> { });
            SshSavedPassword saved = new SshSavedPassword(profile);
            try (AppSecrets.Verified verified = AppSecrets.verify(targetStore.read(), sourcePassword)) {
                VaultManifest.Entry totp = entry(verified.manifest, TOTP_ID,
                        VaultManifest.EntryType.TOTP);
                assertTrue("The TOTP seed did not survive the restore",
                        Arrays.equals(TOTP_SEED.getBytes(StandardCharsets.US_ASCII), totp.secret));
                assertTrue("The restored SSH account must match the QA profile",
                        saved.present(verified.manifest.accounts));
                VaultManifest.Entry ssh = entry(verified.manifest, saved.entryId,
                        VaultManifest.EntryType.SSH_PASSWORD);
                assertTrue("The saved SSH password did not survive the restore",
                        Arrays.equals(password, ssh.secret));
                assertEquals(saved.target, ssh.identity);
            }

            VaultOperation listOperation = target.beginTotpList();
            try {
                Map<String, Object> list = target.totpList(listOperation, 59);
                List<?> rows = (List<?>) list.get("entries");
                assertEquals("The restored vault must expose exactly one TOTP entry", 1, rows.size());
                Map<?, ?> row = (Map<?, ?>) rows.get(0);
                assertEquals(TOTP_ID, row.get("entryId"));
                assertEquals(TOTP_IDENTITY, row.get("identity"));
                assertEquals("The restored TOTP entry generated the wrong code", "287082", row.get("code"));
            } finally {
                target.cancelOperation(listOperation);
            }

            Events events = new Events(fingerprint);
            connector = new SshPasswordConnector(target, profile, new byte[0], true, false,
                    SystemClock.elapsedRealtime() + TIMEOUT_MILLIS, () -> { }, events);
            events.connector = connector;
            SshNativeSession session = connector.create(() -> false);
            assertNotNull("The restored saved password did not establish the exact QA SSH session",
                    session);
            assertEquals("The exact QA host key must be reviewed once", 1, events.reviews());
        } finally {
            try {
                if (connector != null) connector.close();
            } finally {
                if (target != null) target.session.lock();
                if (source != null) source.session.lock();
                if (targetStore != null) targetStore.wipe();
                if (sourceStore != null) sourceStore.wipe();
                if (exported != null) VaultCodec.wipe(exported);
                VaultCodec.wipe(password);
                Arrays.fill(sourcePassword, '\0');
                Arrays.fill(targetPassword, '\0');
            }
        }
    }

    private interface Throwing { void run() throws Exception; }

    private static void requireRejected(String code, Throwing operation) throws Exception {
        try {
            operation.run();
            fail("Expected " + code);
        } catch (VaultException failure) {
            assertEquals(code, failure.code);
        }
    }

    private static VaultManifest.Entry entry(VaultManifest manifest, String id,
            VaultManifest.EntryType type) {
        for (VaultManifest.Entry entry : manifest.entries)
            if (entry.id.equals(id) && entry.type == type) return entry;
        throw new AssertionError("The restored vault is missing " + type);
    }

    /** Encrypt an empty manifest for an in-memory store; no file or platform keystore is used. */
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
