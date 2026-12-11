package im.majo.ctos;

import java.util.ArrayList;
import java.util.Arrays;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;

/**
 * Production-shaped SSH restore review: complete object coverage plus
 * file-level trust conflicts. It deliberately produces no per-host
 * {@code TrustChange} rows because a known_hosts host mapping would need a
 * parser that the review path does not own; trust files are instead surfaced
 * as {@code TRUST} conflicts keyed by their exact object ids.
 *
 * <p>It is not mounted in production yet; the public vault integration is a
 * separate decision.
 */
final class SshManifestRestoreReviewer implements AppSecrets.SshRestoreReviewer {
    @Override public SshRestoreReview review(VaultManifest source, VaultManifest target)
            throws VaultException {
        if (source == null) throw VaultException.invalid();
        List<SshRestoreReview.Coverage> coverage = new ArrayList<>();
        addCoverage(coverage, SshRestoreReview.Side.SOURCE, source);
        if (target != null) addCoverage(coverage, SshRestoreReview.Side.TARGET, target);

        List<SshRestoreReview.Conflict> conflicts = new ArrayList<>();
        Map<String, VaultManifest.FileObject> sourceFiles = files(source);
        Map<String, VaultManifest.FileObject> targetFiles = target == null ? Map.of() : files(target);
        for (VaultManifest.FileObject file : sourceFiles.values()) {
            VaultManifest.FileObject old = targetFiles.get(file.id);
            SshRestoreReview.Kind kind = kind(file.type);
            if (old == null) {
                // An imported trust file has no host-level mapping in this review.
                if (kind == SshRestoreReview.Kind.TRUST)
                    conflicts.add(new SshRestoreReview.Conflict(kind,
                            SshRestoreReview.ConflictStatus.UNKNOWN_MAPPING, file.id, ""));
            } else if (!file.identity.equals(old.identity) || file.type != old.type) {
                conflicts.add(new SshRestoreReview.Conflict(kind,
                        SshRestoreReview.ConflictStatus.IDENTITY_CHANGED, file.id, old.id));
            } else if (!Arrays.equals(file.content, old.content)) {
                conflicts.add(new SshRestoreReview.Conflict(kind,
                        SshRestoreReview.ConflictStatus.CONTENT_CHANGED, file.id, old.id));
            }
        }
        for (VaultManifest.FileObject old : targetFiles.values()) {
            if (sourceFiles.containsKey(old.id)) continue;
            conflicts.add(new SshRestoreReview.Conflict(kind(old.type),
                    SshRestoreReview.ConflictStatus.TARGET_REMOVED, "", old.id));
        }

        Map<String, VaultManifest.Entry> sourceEntries = entries(source);
        Map<String, VaultManifest.Entry> targetEntries = target == null ? Map.of() : entries(target);
        for (VaultManifest.Entry entry : sourceEntries.values()) {
            VaultManifest.Entry old = targetEntries.get(entry.id);
            if (old == null) continue;
            if (!entry.identity.equals(old.identity) || entry.type != old.type) {
                conflicts.add(new SshRestoreReview.Conflict(SshRestoreReview.Kind.CREDENTIAL,
                        SshRestoreReview.ConflictStatus.IDENTITY_CHANGED, entry.id, old.id));
            } else if (!Arrays.equals(entry.secret, old.secret)
                    || !entry.label.equals(old.label) || entry.digits != old.digits
                    || entry.period != old.period) {
                conflicts.add(new SshRestoreReview.Conflict(SshRestoreReview.Kind.CREDENTIAL,
                        SshRestoreReview.ConflictStatus.CONTENT_CHANGED, entry.id, old.id));
            }
        }
        for (VaultManifest.Entry old : targetEntries.values()) {
            if (sourceEntries.containsKey(old.id)) continue;
            conflicts.add(new SshRestoreReview.Conflict(SshRestoreReview.Kind.CREDENTIAL,
                    SshRestoreReview.ConflictStatus.TARGET_REMOVED, "", old.id));
        }
        return new SshRestoreReview(coverage, List.of(), conflicts);
    }

    private static void addCoverage(List<SshRestoreReview.Coverage> coverage,
            SshRestoreReview.Side side, VaultManifest manifest) throws VaultException {
        for (VaultManifest.FileObject file : manifest.files)
            coverage.add(SshRestoreReview.Coverage.file(side, file));
        for (VaultManifest.Entry entry : manifest.entries) {
            if (entry.type != VaultManifest.EntryType.TOTP)
                coverage.add(SshRestoreReview.Coverage.credential(side, entry));
        }
    }

    private static Map<String, VaultManifest.FileObject> files(VaultManifest manifest) {
        Map<String, VaultManifest.FileObject> result = new LinkedHashMap<>();
        for (VaultManifest.FileObject file : manifest.files) result.put(file.id, file);
        return result;
    }

    private static Map<String, VaultManifest.Entry> entries(VaultManifest manifest) {
        Map<String, VaultManifest.Entry> result = new LinkedHashMap<>();
        for (VaultManifest.Entry entry : manifest.entries) {
            if (entry.type != VaultManifest.EntryType.TOTP) result.put(entry.id, entry);
        }
        return result;
    }

    private static SshRestoreReview.Kind kind(VaultManifest.FileType type) {
        return type == VaultManifest.FileType.KNOWN_HOSTS
                ? SshRestoreReview.Kind.TRUST : SshRestoreReview.Kind.FILE;
    }
}
