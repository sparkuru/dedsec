package im.majo.ctos;

import java.util.ArrayList;
import java.util.Arrays;
import java.util.Collections;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.Objects;

/**
 * Production-shaped SSH restore review: complete object coverage plus
 * file-level trust conflicts. It deliberately produces no per-host
 * {@code TrustChange} rows because a known_hosts host mapping would need a
 * parser that the review path does not own; trust files are instead surfaced
 * as {@code TRUST} conflicts keyed by their exact object ids. Key-binding and
 * account metadata are covered as explicit rows carrying only non-secret
 * fields.
 *
 * <p>Production registration remains intentionally absent until device SAF
 * mixed-restore acceptance; the JVM contract does not enable it.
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
        Map<String, VaultManifest.FileObject> targetFiles = target == null ? Collections.emptyMap() : files(target);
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
        Map<String, VaultManifest.Entry> targetEntries = target == null ? Collections.emptyMap() : entries(target);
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

        Map<String, VaultSshMetadata.KeyBinding> sourceBindings = bindings(source);
        Map<String, VaultSshMetadata.KeyBinding> targetBindings = target == null
                ? Collections.emptyMap() : bindings(target);
        for (VaultSshMetadata.KeyBinding binding : sourceBindings.values()) {
            VaultSshMetadata.KeyBinding old = targetBindings.get(binding.id);
            if (old == null) continue;
            if (!sameKeyBinding(binding, old)) {
                conflicts.add(new SshRestoreReview.Conflict(SshRestoreReview.Kind.KEY_BINDING,
                        binding.privateFileId.equals(old.privateFileId)
                                ? SshRestoreReview.ConflictStatus.CONTENT_CHANGED
                                : SshRestoreReview.ConflictStatus.IDENTITY_CHANGED,
                        binding.id, old.id));
            }
        }
        for (VaultSshMetadata.KeyBinding old : targetBindings.values()) {
            if (sourceBindings.containsKey(old.id)) continue;
            conflicts.add(new SshRestoreReview.Conflict(SshRestoreReview.Kind.KEY_BINDING,
                    SshRestoreReview.ConflictStatus.TARGET_REMOVED, "", old.id));
        }

        Map<String, VaultSshMetadata.Account> sourceAccounts = accounts(source);
        Map<String, VaultSshMetadata.Account> targetAccounts = target == null
                ? Collections.emptyMap() : accounts(target);
        for (VaultSshMetadata.Account account : sourceAccounts.values()) {
            VaultSshMetadata.Account old = targetAccounts.get(account.id);
            if (old == null) continue;
            if (!sameAccount(account, old)) {
                conflicts.add(new SshRestoreReview.Conflict(SshRestoreReview.Kind.ACCOUNT,
                        account.targetIdentity.equals(old.targetIdentity)
                                ? SshRestoreReview.ConflictStatus.CONTENT_CHANGED
                                : SshRestoreReview.ConflictStatus.IDENTITY_CHANGED,
                        account.id, old.id));
            }
        }
        for (VaultSshMetadata.Account old : targetAccounts.values()) {
            if (sourceAccounts.containsKey(old.id)) continue;
            conflicts.add(new SshRestoreReview.Conflict(SshRestoreReview.Kind.ACCOUNT,
                    SshRestoreReview.ConflictStatus.TARGET_REMOVED, "", old.id));
        }
        return new SshRestoreReview(coverage, Collections.emptyList(), conflicts);
    }

    private static boolean sameKeyBinding(VaultSshMetadata.KeyBinding left, VaultSshMetadata.KeyBinding right) {
        return left.id.equals(right.id) && left.privateFileId.equals(right.privateFileId)
                && Objects.equals(left.publicFileId, right.publicFileId)
                && left.certificateFileIds.equals(right.certificateFileIds)
                && Objects.equals(left.passphraseEntryId, right.passphraseEntryId);
    }

    private static boolean sameAccount(VaultSshMetadata.Account left, VaultSshMetadata.Account right) {
        return left.id.equals(right.id) && left.targetIdentity.equals(right.targetIdentity)
                && left.host.equals(right.host) && left.port == right.port
                && left.username.equals(right.username) && left.authKind == right.authKind
                && left.credentialId.equals(right.credentialId);
    }

    private static void addCoverage(List<SshRestoreReview.Coverage> coverage,
            SshRestoreReview.Side side, VaultManifest manifest) throws VaultException {
        for (VaultManifest.FileObject file : manifest.files)
            coverage.add(SshRestoreReview.Coverage.file(side, file));
        for (VaultManifest.Entry entry : manifest.entries) {
            if (entry.type != VaultManifest.EntryType.TOTP)
                coverage.add(SshRestoreReview.Coverage.credential(side, entry));
        }
        for (VaultSshMetadata.KeyBinding binding : manifest.keyBindings)
            coverage.add(SshRestoreReview.Coverage.keyBinding(side, manifest, binding));
        for (VaultSshMetadata.Account account : manifest.accounts)
            coverage.add(SshRestoreReview.Coverage.account(side, manifest, account));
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

    private static Map<String, VaultSshMetadata.KeyBinding> bindings(VaultManifest manifest) {
        Map<String, VaultSshMetadata.KeyBinding> result = new LinkedHashMap<>();
        for (VaultSshMetadata.KeyBinding binding : manifest.keyBindings) result.put(binding.id, binding);
        return result;
    }

    private static Map<String, VaultSshMetadata.Account> accounts(VaultManifest manifest) {
        Map<String, VaultSshMetadata.Account> result = new LinkedHashMap<>();
        for (VaultSshMetadata.Account account : manifest.accounts) result.put(account.id, account);
        return result;
    }

    private static SshRestoreReview.Kind kind(VaultManifest.FileType type) {
        return type == VaultManifest.FileType.KNOWN_HOSTS
                ? SshRestoreReview.Kind.TRUST : SshRestoreReview.Kind.FILE;
    }
}
