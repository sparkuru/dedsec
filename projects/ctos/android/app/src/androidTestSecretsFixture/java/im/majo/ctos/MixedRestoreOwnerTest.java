package im.majo.ctos;

import static org.junit.Assert.*;

import android.content.Context;
import androidx.test.platform.app.InstrumentationRegistry;
import java.io.File;
import java.nio.charset.StandardCharsets;
import java.util.Collections;
import java.util.UUID;
import org.junit.Test;

/**
 * Exercises the real process owner. The only variable is the candidate build
 * input: the normal build must stay fail-closed, the candidate build mounts the
 * production reviewer and approval.
 */
public final class MixedRestoreOwnerTest {
    private static final char[] SOURCE_PASSWORD = "owner-source-password".toCharArray();
    private static final char[] TARGET_PASSWORD = "owner-target-password".toCharArray();

    @Test public void productionOwnerMatchesTheCandidateBoundary() throws Exception {
        Context target = InstrumentationRegistry.getInstrumentation().getTargetContext();
        assertEquals("im.majo.ctos.secretsfixture", target.getPackageName());
        removeVaultFiles(target);
        AppSecrets core = AppSecretsOwner.acquire(target);
        byte[] source = savedPasswordManifest("source.example.invalid", "source-user", SOURCE_PASSWORD);
        try {
            new VaultStore(target).commit(
                    savedPasswordManifest("target.example.invalid", "target-user", TARGET_PASSWORD), null, () -> { });
            core.session.foreground(true);
            if (BuildConfig.MIXED_RESTORE_CANDIDATE) {
                AppSecrets.ImportPreview preview = core.preview(source, SOURCE_PASSWORD, TARGET_PASSWORD,
                        "owner-candidate", () -> { });
                assertNotNull("The candidate owner must publish a review", preview.reviewMap());
                core.importCommit(preview.id, preview.reviewBinding, true, () -> { });
                try (AppSecrets.Verified expected = AppSecrets.verify(source, SOURCE_PASSWORD);
                        AppSecrets.Verified actual = AppSecrets.verify(new VaultStore(target).read(), SOURCE_PASSWORD)) {
                    assertArrayEquals(expected.plaintext, actual.plaintext);
                }
                try {
                    AppSecrets.verify(new VaultStore(target).read(), TARGET_PASSWORD);
                    fail("The old target password must not unlock the imported vault");
                } catch (VaultException expected) {
                    assertEquals("VAULT_AUTHENTICATION", expected.code);
                }
            } else {
                try {
                    core.preview(source, SOURCE_PASSWORD, TARGET_PASSWORD, "owner-normal", () -> { });
                    fail("A normal build must not accept a mixed restore");
                } catch (VaultException expected) {
                    assertEquals("VAULT_SSH_REVIEW_REQUIRED", expected.code);
                }
            }
        } finally {
            core.lock();
            removeVaultFiles(target);
            VaultCodec.wipe(source);
        }
    }

    private static byte[] savedPassword(char[] user) {
        return ("saved-password-" + new String(user)).getBytes(StandardCharsets.UTF_8);
    }

    private static byte[] savedPasswordManifest(String host, String user, char[] password) throws Exception {
        SshPasswordProfile profile = new SshPasswordProfile(host, 22, user);
        SshSavedPassword saved = new SshSavedPassword(profile);
        try (VaultManifest manifest = new VaultManifest(
                java.util.Arrays.asList(
                        new VaultManifest.Entry(VaultManifest.EntryType.TOTP, "totp", "synthetic:account",
                                "synthetic", "SHA1", 6, 30, new byte[20]),
                        new VaultManifest.Entry(VaultManifest.EntryType.SSH_PASSWORD, saved.entryId,
                                saved.target, "synthetic", "", 0, 0, savedPassword(user.toCharArray()))),
                Collections.emptyList(), Collections.emptyList(),
                Collections.singletonList(saved.account()))) {
            byte[] salt = VaultEnvelope.random(16), key = VaultEnvelope.derive(password, salt);
            try {
                byte[] plain = manifest.encode();
                try { return VaultEnvelope.encrypt(UUID.randomUUID(), 1, salt, key, plain).encode(); }
                finally { VaultCodec.wipe(plain); }
            } finally { VaultCodec.wipe(key); }
        }
    }

    private static void removeVaultFiles(Context target) {
        for (String name : new String[] {"app-secrets.bin", "app-secrets.bin.bak", "app-secrets.bin.new",
                "vault-export-journal.json", "vault-export-journal.json.bak", "vault-export-journal.json.new"})
            assertTrue("Owned vault file removal failed: " + name,
                    !new File(target.getNoBackupFilesDir(), name).exists()
                            || new File(target.getNoBackupFilesDir(), name).delete());
    }
}
