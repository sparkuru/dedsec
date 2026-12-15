package im.majo.ctos;

import static org.junit.Assert.*;

import java.io.IOException;
import java.nio.charset.StandardCharsets;
import java.util.Arrays;
import java.util.List;
import java.util.UUID;
import org.junit.Before;
import org.junit.Test;

/** The candidate mount is the only difference between normal and candidate builds. */
public final class MixedRestoreCandidateWiringTest {
    private static final char[] SOURCE_PASSWORD = "candidate-source-password".toCharArray();
    private static final char[] TARGET_PASSWORD = "candidate-target-password".toCharArray();
    private MemoryStore store;
    private AppSecrets vault;
    private byte[] source;

    private static final class MemoryStore implements AppSecrets.Store {
        byte[] bytes;
        @Override public byte[] read() { return bytes == null ? null : bytes.clone(); }
        @Override public byte[] quickMaterial() { return null; }
        @Override public void commit(byte[] next, byte[] quick, AppSecrets.EffectGuard guard)
                throws IOException, VaultException {
            guard.beforeCommit();
            bytes = next.clone();
        }
    }

    @Before public void setup() throws Exception {
        store = new MemoryStore();
        store.bytes = savedPasswordManifest("target.example.invalid", "target-user", TARGET_PASSWORD);
        vault = new AppSecrets(store, System::currentTimeMillis);
        vault.session.foreground(true);
        source = savedPasswordManifest("source.example.invalid", "source-user", SOURCE_PASSWORD);
    }

    @Test public void normalBuildKeepsMixedRestoreClosed() throws Exception {
        AppSecretsOwner.configure(vault, false);
        byte[] before = store.bytes.clone();
        try {
            vault.preview(source, SOURCE_PASSWORD, TARGET_PASSWORD, "normal-restore", () -> { });
            fail("A normal build must not accept a mixed restore without a reviewer");
        } catch (VaultException expected) {
            assertEquals("VAULT_SSH_REVIEW_REQUIRED", expected.code);
        }
        assertArrayEquals("A rejected preview must not change the target", before, store.bytes);
    }

    @Test public void candidateMountReviewsAndCommitsTheSameMixedRestore() throws Exception {
        AppSecretsOwner.configure(vault, true);
        AppSecrets.ImportPreview preview = vault.preview(source, SOURCE_PASSWORD, TARGET_PASSWORD,
                "candidate-restore", () -> { });
        boolean credential = false, account = false;
        for (Object object : (List<?>) preview.reviewMap().get("coverage")) {
            String kind = String.valueOf(((java.util.Map<?, ?>) object).get("kind"));
            if ("credential".equals(kind)) credential = true;
            if ("account".equals(kind)) account = true;
        }
        assertTrue("The review must cover the saved SSH password", credential);
        assertTrue("The review must cover the saved account", account);
        assertFalse("The review must not expose the password", preview.reviewMap().toString()
                .contains(new String(savedPassword("source-user".toCharArray()), StandardCharsets.UTF_8)));
        try {
            vault.importCommit(preview.id, "0".repeat(64), true, () -> { });
            fail("A different review binding must be rejected");
        } catch (VaultException expected) {
            assertEquals("VAULT_TRUST_REVIEW", expected.code);
        }
        // A rejected commit retires that preview; the user reviews again.
        preview = vault.preview(source, SOURCE_PASSWORD, TARGET_PASSWORD, "candidate-restore-2", () -> { });
        vault.importCommit(preview.id, preview.reviewBinding, true, () -> { });
        try (AppSecrets.Verified expected = AppSecrets.verify(source, SOURCE_PASSWORD);
                AppSecrets.Verified actual = AppSecrets.verify(store.bytes, SOURCE_PASSWORD)) {
            assertArrayEquals(expected.plaintext, actual.plaintext);
        }
        try {
            AppSecrets.verify(store.bytes, TARGET_PASSWORD);
            fail("The old target password must not unlock the imported vault");
        } catch (VaultException expected) {
            assertEquals("VAULT_AUTHENTICATION", expected.code);
        }
        assertFalse("Import must lock the session", vault.session.unlocked());
    }

    private static byte[] savedPassword(char[] user) {
        return ("saved-password-" + new String(user)).getBytes(StandardCharsets.UTF_8);
    }

    private static byte[] savedPasswordManifest(String host, String user, char[] password) throws Exception {
        SshPasswordProfile profile = new SshPasswordProfile(host, 22, user);
        SshSavedPassword saved = new SshSavedPassword(profile);
        try (VaultManifest manifest = new VaultManifest(
                Arrays.asList(
                        new VaultManifest.Entry(VaultManifest.EntryType.TOTP, "totp", "synthetic:account",
                                "synthetic", "SHA1", 6, 30, new byte[20]),
                        new VaultManifest.Entry(VaultManifest.EntryType.SSH_PASSWORD, saved.entryId,
                                saved.target, "synthetic", "", 0, 0, savedPassword(user.toCharArray()))),
                java.util.Collections.emptyList(), java.util.Collections.emptyList(),
                java.util.Collections.singletonList(saved.account()))) {
            byte[] salt = VaultEnvelope.random(16), key = VaultEnvelope.derive(password, salt);
            try {
                byte[] plain = manifest.encode();
                try { return VaultEnvelope.encrypt(UUID.randomUUID(), 1, salt, key, plain).encode(); }
                finally { VaultCodec.wipe(plain); }
            } finally { VaultCodec.wipe(key); }
        }
    }
}
