package im.majo.ctos;

import android.os.SystemClock;
import java.util.ArrayList;
import java.util.List;

/**
 * Builds one fresh authenticated native session for a forwarded TCP connection.
 * Only reusable credentials are accepted; every transient secret is rejected by
 * the caller before this factory exists. Host-key reviews fail closed: a
 * background forwarding channel must never mint trust or replay an old ticket.
 */
final class SshForwardSessions implements SshForwardManager.Sessions {
    private static final SshPasswordConnector.Events FAIL_CLOSED = new SshPasswordConnector.Events() {
        @Override public void present(SshHostKeyReviewMailbox.Ticket ticket) throws VaultException {
            throw new VaultException("SSH_FORWARD_TRUST",
                    "The forwarding session requires host-key confirmation; reconnect from the terminal");
        }
        @Override public void dismiss(SshHostKeyReviewMailbox.Ticket ticket) { }
        @Override public void present(SshKeyboardMailbox.Ticket ticket) throws VaultException {
            throw new VaultException("SSH_FORWARD_CREDENTIAL",
                    "Forwarding needs a saved password, saved key passphrase, or unencrypted managed key");
        }
        @Override public void dismiss(SshKeyboardMailbox.Ticket ticket) { }
        @Override public void present(SshPasswordMailbox.Ticket ticket) throws VaultException {
            throw new VaultException("SSH_FORWARD_CREDENTIAL",
                    "Forwarding needs a saved password, saved key passphrase, or unencrypted managed key");
        }
        @Override public void dismiss(SshPasswordMailbox.Ticket ticket) { }
    };

    private final AppSecrets vault;
    private final String alias, username, keyId;
    private volatile String binding;
    private final boolean savedPassword, savedPassphrase;
    private final List<SshPasswordConnector.JumpCredential> jumps;
    private final boolean jumpsReusable;
    private volatile String exposure = "";

    private SshForwardSessions(AppSecrets vault, String alias, String binding, String username,
            String keyId, boolean savedPassword, boolean savedPassphrase,
            List<SshPasswordConnector.JumpCredential> jumps) {
        this.vault = vault; this.alias = alias; this.binding = binding; this.username = username;
        this.keyId = keyId; this.savedPassword = savedPassword; this.savedPassphrase = savedPassphrase;
        List<SshPasswordConnector.JumpCredential> sanitized = new ArrayList<>();
        boolean reusable = true;
        if (jumps != null) for (SshPasswordConnector.JumpCredential credential : jumps) {
            switch (credential.kind) {
                case SAVED_PASSWORD -> sanitized.add(SshPasswordConnector.JumpCredential.savedPassword());
                case TEMPORARY_PASSWORD -> {
                    if (!credential.save) { reusable = false; break; }
                    sanitized.add(SshPasswordConnector.JumpCredential.savedPassword());
                }
                case PRIVATE_KEY -> sanitized.add(SshPasswordConnector.JumpCredential.privateKey(
                        credential.privateKeyId, new byte[0],
                        credential.useSavedPassphrase || credential.save));
                default -> reusable = false;
            }
        }
        this.jumps = sanitized;
        this.jumpsReusable = reusable;
    }

    static SshForwardSessions password(AppSecrets vault, String alias, String binding, String username,
            List<SshPasswordConnector.JumpCredential> jumps) {
        return new SshForwardSessions(vault, alias, binding, username, null, true, false, jumps);
    }

    static SshForwardSessions key(AppSecrets vault, String alias, String binding, String username,
            String keyId, boolean savedPassphrase, List<SshPasswordConnector.JumpCredential> jumps) {
        return new SshForwardSessions(vault, alias, binding, username, keyId, false, savedPassphrase, jumps);
    }

    @Override public void exposure(String digest) { exposure = digest == null ? "" : digest; }

    /** Re-read the current config binding after any terminal credential write. */
    @Override public void refresh(java.util.List<SshForwardPlan> expected) throws Exception {
        AppSecrets.BundleContext context = vault.newBundleContext(SystemClock.elapsedRealtime() + 60_000, () -> { });
        try (SshConnectionMaterial.Snapshot snapshot = vault.sshLibrarySnapshot(context)) {
            SshConfigEvaluator.ProfilePlan plan = SshConnectionMaterial.profilePlan(snapshot.manifest,
                    SshConnectionMaterial.ROOT, alias, username, SystemClock.elapsedRealtime() + 60_000,
                    () -> { });
            java.util.List<SshForwardPlan> current = SshForwardPlan.from(plan);
            if (!SshForwardPlan.digest(current).equals(SshForwardPlan.digest(expected)))
                throw new VaultException("VAULT_CHANGED", "The forwarding configuration changed; reconnect");
            binding = SshConnectionMaterial.configBinding(snapshot, alias);
        } finally { vault.cancelBundleContext(context); }
    }

    @Override public SshForwardManager.Session open() throws Exception {
        long deadline = SystemClock.elapsedRealtime() + 60_000;
        AppSecrets.EffectGuard guard = () -> {
            if (!vault.session.unlocked())
                throw new VaultException("VAULT_LOCKED", "Unlock the vault to open forwarded connections");
        };
        SshPasswordConnector connector = keyId == null
                ? new SshPasswordConnector(vault, alias, binding, username, new byte[0], true, false,
                        deadline, guard, FAIL_CLOSED)
                : new SshPasswordConnector(vault, null, keyId, alias, binding, username, new byte[0],
                        savedPassphrase, false, deadline, guard, FAIL_CLOSED);
        try {
            if (!jumpsReusable)
                throw new VaultException("SSH_FORWARD_CREDENTIAL",
                        "Every jump needs a saved password, saved key passphrase, or unencrypted managed key");
            connector.setForwardExposure(exposure);
            if (!jumps.isEmpty()) connector.setJumpCredentials(copy(jumps));
            SshNativeSession session = connector.create(() -> false);
            return new Owned(session, connector);
        } catch (Exception | Error failure) {
            try { connector.close(); } catch (Exception ignored) { }
            throw failure;
        }
    }

    /** Copy markers only; this class never keeps plaintext forwarding credentials. */
    private static List<SshPasswordConnector.JumpCredential> copy(
            List<SshPasswordConnector.JumpCredential> source) {
        List<SshPasswordConnector.JumpCredential> result = new ArrayList<>(source.size());
        for (SshPasswordConnector.JumpCredential credential : source) {
            switch (credential.kind) {
                case SAVED_PASSWORD -> result.add(SshPasswordConnector.JumpCredential.savedPassword());
                case PRIVATE_KEY -> result.add(SshPasswordConnector.JumpCredential.privateKey(
                        credential.privateKeyId, new byte[0], credential.useSavedPassphrase));
                case TEMPORARY_PASSWORD -> {
                    if (!credential.save)
                        throw new IllegalArgumentException("Transient jump passwords cannot forward");
                    result.add(SshPasswordConnector.JumpCredential.savedPassword());
                }
                default -> throw new IllegalArgumentException("This jump credential cannot forward");
            }
        }
        return result;
    }

    private static final class Owned implements SshForwardManager.Session {
        private final SshNativeSession session;
        private final SshPasswordConnector connector;

        Owned(SshNativeSession session, SshPasswordConnector connector) {
            this.session = session; this.connector = connector;
        }

        @Override public SshNativeSession nativeSession() { return session; }

        @Override public void close() {
            try { session.cancel(); } catch (Exception ignored) { }
            try { session.close(); } catch (Exception ignored) { }
            try { connector.close(); } catch (Exception ignored) { }
        }
    }
}
