package im.majo.ctos;

import static org.junit.Assert.*;

import java.nio.charset.StandardCharsets;
import java.util.List;
import java.util.Map;
import org.junit.Test;

public final class SshManifestRestoreReviewerTest {
    private static final String TARGET = "target:example.invalid:22:user";
    private static final String KEY = "key:ctos-key-abc";

    private static VaultManifest.FileObject file(VaultManifest.FileType type, String id, String path,
            String identity, String content) {
        return new VaultManifest.FileObject(type, id, path, identity,
                content.getBytes(StandardCharsets.US_ASCII), List.of());
    }

    private static VaultManifest.Entry entry(VaultManifest.EntryType type, String id, String identity,
            String secret) {
        return new VaultManifest.Entry(type, id, identity, "label", "", 0, 0,
                secret.getBytes(StandardCharsets.US_ASCII));
    }

    private static VaultManifest manifest(List<VaultManifest.Entry> entries, List<VaultManifest.FileObject> files)
            throws Exception {
        return new VaultManifest(entries, files);
    }

    private static boolean has(List<?> conflicts, String kind, String status, String sourceId, String targetId) {
        for (Object object : conflicts) {
            Map<?, ?> map = (Map<?, ?>) object;
            if (kind.equals(map.get("kind")) && status.equals(map.get("status"))
                    && sourceId.equals(map.get("sourceObjectId"))
                    && targetId.equals(map.get("targetObjectId"))) return true;
        }
        return false;
    }

    private static int size(Map<String, Object> map, String key) {
        return ((List<?>) map.get(key)).size();
    }

    @Test public void unchangedContentHasFullCoverageAndNoTrustRows() throws Exception {
        VaultManifest source = manifest(
                List.of(entry(VaultManifest.EntryType.SSH_PASSWORD, "p1", TARGET, "secret")),
                List.of(file(VaultManifest.FileType.KNOWN_HOSTS, "h1", "ssh/known_hosts", "hid", "host key"),
                        file(VaultManifest.FileType.CONFIG, "c1", "ssh/config", "cid", "Host a")));
        VaultManifest target = manifest(
                List.of(entry(VaultManifest.EntryType.SSH_PASSWORD, "p1", TARGET, "secret")),
                List.of(file(VaultManifest.FileType.KNOWN_HOSTS, "h1", "ssh/known_hosts", "hid", "host key"),
                        file(VaultManifest.FileType.CONFIG, "c1", "ssh/config", "cid", "Host a")));
        SshRestoreReview review = new SshManifestRestoreReviewer().review(source, target);
        Map<String, Object> map = review.toMap();
        assertEquals(6, size(map, "coverage"));
        assertEquals(0, size(map, "trustChanges"));
        assertEquals(0, size(map, "conflicts"));
        review.bind(source, target, "reviewer", "1", 1, new byte[32], new byte[32]);
        review.close();
    }

    @Test public void trustFilesBecomeFileLevelTrustConflicts() throws Exception {
        VaultManifest source = manifest(List.of(), List.of(
                file(VaultManifest.FileType.KNOWN_HOSTS, "same", "ssh/known_hosts", "id", "new key"),
                file(VaultManifest.FileType.KNOWN_HOSTS, "imported", "ssh/extra_hosts", "id2", "extra key")));
        VaultManifest target = manifest(List.of(), List.of(
                file(VaultManifest.FileType.KNOWN_HOSTS, "same", "ssh/known_hosts", "id", "old key"),
                file(VaultManifest.FileType.KNOWN_HOSTS, "removed", "ssh/old_hosts", "id3", "old key")));
        SshRestoreReview review = new SshManifestRestoreReviewer().review(source, target);
        Map<String, Object> map = review.toMap();
        List<?> conflicts = (List<?>) map.get("conflicts");
        assertEquals(0, size(map, "trustChanges"));
        assertTrue(has(conflicts, "trust", "content_changed", "same", "same"));
        assertTrue(has(conflicts, "trust", "unknown_mapping", "imported", ""));
        assertTrue(has(conflicts, "trust", "target_removed", "", "removed"));
        review.close();
    }

    @Test public void credentialChangesKeepTheirExactIds() throws Exception {
        VaultManifest source = manifest(List.of(
                entry(VaultManifest.EntryType.SSH_PASSWORD, "changed", TARGET, "new secret"),
                entry(VaultManifest.EntryType.SSH_PASSWORD, "renamed", KEY, "phrase")), List.of());
        VaultManifest target = manifest(List.of(
                entry(VaultManifest.EntryType.SSH_PASSWORD, "changed", TARGET, "old secret"),
                entry(VaultManifest.EntryType.SSH_PASSWORD, "renamed",
                        "key:ctos-key-other", "phrase"),
                entry(VaultManifest.EntryType.SSH_PASSWORD, "removed", TARGET, "gone")), List.of());
        SshRestoreReview review = new SshManifestRestoreReviewer().review(source, target);
        List<?> conflicts = (List<?>) review.toMap().get("conflicts");
        assertTrue(has(conflicts, "credential", "content_changed", "changed", "changed"));
        assertTrue(has(conflicts, "credential", "identity_changed", "renamed", "renamed"));
        assertTrue(has(conflicts, "credential", "target_removed", "", "removed"));
        review.close();
    }

    @Test public void bindRejectsAProjectionForOtherManifests() throws Exception {
        VaultManifest source = manifest(List.of(), List.of(
                file(VaultManifest.FileType.CONFIG, "c1", "ssh/config", "cid", "Host a")));
        VaultManifest target = manifest(List.of(), List.of(
                file(VaultManifest.FileType.CONFIG, "c1", "ssh/config", "cid", "Host b")));
        VaultManifest other = manifest(List.of(), List.of(
                file(VaultManifest.FileType.CONFIG, "c2", "ssh/config", "cid", "Host c")));
        SshRestoreReview review = new SshManifestRestoreReviewer().review(source, target);
        try {
            review.bind(source, other, "reviewer", "1", 1, new byte[32], new byte[32]);
            fail("a projection for another target must be rejected");
        } catch (VaultException expected) { }
        review.close();
    }

    @Test public void metadataHasExplicitNonSecretRowsAndChangesBinding() throws Exception {
        VaultManifest source = metadataManifest("source", true, TARGET);
        VaultManifest target = metadataManifest("target", false, "target:other.invalid:22:user");
        SshManifestRestoreReviewer reviewer = new SshManifestRestoreReviewer();
        SshRestoreReview review = reviewer.review(source, target);
        Map<String, Object> map = review.toMap();
        assertEquals(12, size(map, "coverage"));
        List<?> conflicts = (List<?>) map.get("conflicts");
        assertTrue(has(conflicts, "key_binding", "content_changed", "binding", "binding"));
        assertTrue(has(conflicts, "account", "identity_changed", "account", "account"));
        assertFalse(map.toString().contains("passphrase-secret"));
        assertFalse(map.toString().contains("password-secret"));
        review.bind(source, target, "reviewer", "1", 1, new byte[32], new byte[32]);
        String bound = review.binding;
        review.close();

        VaultManifest otherTarget = metadataManifest("target", true, TARGET);
        SshRestoreReview other = reviewer.review(source, otherTarget);
        other.bind(source, otherTarget, "reviewer", "1", 1, new byte[32], new byte[32]);
        assertNotEquals(bound, other.binding);
        other.close();
    }

    private static VaultManifest metadataManifest(String suffix, boolean passphrase, String accountTarget)
            throws Exception {
        List<VaultManifest.Entry> entries = List.of(
                entry(VaultManifest.EntryType.SSH_KEY_PASSPHRASE, "phrase", KEY, "passphrase-secret"),
                entry(VaultManifest.EntryType.SSH_PASSWORD, "password", accountTarget, "password-secret"));
        List<VaultManifest.FileObject> files = List.of(
                file(VaultManifest.FileType.PRIVATE_KEY, "private", "keys/id", "ctos-key-abc", "private-" + suffix),
                file(VaultManifest.FileType.PUBLIC_KEY, "public", "keys/id.pub", "ctos-key-abc.pub", "public-" + suffix));
        List<VaultSshMetadata.KeyBinding> bindings = List.of(
                new VaultSshMetadata.KeyBinding("binding", "private", "public", List.of(),
                        passphrase ? "phrase" : null));
        List<VaultSshMetadata.Account> accounts = List.of(
                new VaultSshMetadata.Account("account", accountTarget, "example.invalid", 22, "user",
                        VaultSshMetadata.AuthKind.KEY, "binding"));
        return new VaultManifest(entries, files, bindings, accounts);
    }
}
