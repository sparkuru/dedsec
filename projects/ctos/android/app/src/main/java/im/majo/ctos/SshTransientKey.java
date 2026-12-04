package im.majo.ctos;

import java.nio.ByteBuffer;
import java.security.MessageDigest;
import java.util.UUID;

/** One selected private-key phrase, never a saved entry or reusable key capability. */
final class SshTransientKey implements AutoCloseable {
    final String entryId = "once-key-" + UUID.randomUUID();
    private final AppSecrets vault;
    private final SshConnectionMaterial.Key key;
    private final SshConnectionMaterial.KeyAccount account;
    private final long deadline;
    private final AppSecrets.EffectGuard origin;
    private final SshRoleContext.Clock clock;
    private byte[] phrase, bodyDigest;
    private SshRoleContext role;
    private SshAuthenticationSelection selection;
    private Thread owner;
    private final boolean deferred;
    private final SshSessionOwner.Cancellation phraseCancellation;
    private boolean attempted, closed;

    SshTransientKey(AppSecrets vault, SshPasswordProfile profile, SshConnectionMaterial.Key key,
            byte[] privateBody, byte[] phrase, long deadline, AppSecrets.EffectGuard origin,
            SshRoleContext.Clock clock) throws VaultException {
        this(vault, profile, key, privateBody, phrase, deadline, origin, clock, false, null);
    }

    static SshTransientKey deferred(AppSecrets vault, SshPasswordProfile profile, SshConnectionMaterial.Key key,
            byte[] privateBody, long deadline, AppSecrets.EffectGuard origin, SshRoleContext.Clock clock,
            SshSessionOwner.Cancellation cancellation) throws VaultException {
        return new SshTransientKey(vault, profile, key, privateBody, null, deadline, origin, clock, true, cancellation);
    }

    private SshTransientKey(AppSecrets vault, SshPasswordProfile profile, SshConnectionMaterial.Key key,
            byte[] privateBody, byte[] phrase, long deadline, AppSecrets.EffectGuard origin,
            SshRoleContext.Clock clock, boolean deferred, SshSessionOwner.Cancellation cancellation) throws VaultException {
        if (!deferred) SshSavedPassword.validateSecret(phrase);
        else if (phrase != null || cancellation == null) throw invalid();
        if (vault == null || profile == null || key == null || !key.encrypted || privateBody == null
                || origin == null || clock == null || deadline <= clock.now()
                || deadline - clock.now() > SshRoleContext.MAX_LIFETIME_MILLIS) throw invalid();
        this.vault = vault; this.key = key; account = new SshConnectionMaterial.KeyAccount(profile, key);
        this.deadline = deadline; this.origin = origin; this.clock = clock;
        this.deferred = deferred; phraseCancellation = cancellation;
        this.phrase = phrase == null ? null : phrase.clone(); bodyDigest = VaultCodec.digest(privateBody);
    }

    synchronized boolean needsPhrase() { return deferred && !closed && !attempted && phrase == null; }

    void supplyPhrase(SshRoleContext candidate, SshHostKeyAuthority.Proof hostKey, SshKexProof kex,
            AppSecrets.EffectGuard guard, byte[] value) throws VaultException {
        try {
            SshSavedPassword.validateSecret(value);
            SshAuthenticationSelection chosen;
            synchronized (this) {
                if (!deferred || closed || attempted || phrase != null || candidate != role
                        || guard == null || hostKey == null || kex == null)
                    throw invalid();
                chosen = selection;
            }
            requireSelection(chosen); guard.check();
            hostKey.requireMatches(candidate); kex.requireMatches(candidate, hostKey);
            installDeferredPhrase(chosen, value.clone());
            guard.check(); requireSelection(chosen); hostKey.requireMatches(candidate); kex.requireMatches(candidate, hostKey);
        } catch (VaultException | RuntimeException | Error failure) { close(); throw failure; }
    }

    private void installDeferredPhrase(SshAuthenticationSelection chosen, byte[] candidate) throws VaultException {
        boolean installed = false;
        try {
            synchronized (this) {
                if (closed || attempted || phrase != null || selection != chosen) throw invalid();
                if (!phraseCancellation.admitTerminalIo())
                    throw new VaultException("SSH_CANCELLED", "The SSH connection was cancelled");
                phrase = candidate;
                installed = true;
            }
        } finally { if (!installed) VaultCodec.wipe(candidate); }
    }

    /** Bind one explicit per-hop key; jumps use a non-zero hop and endpoint target. */
    void bindJump(SshRoleContext candidate, SshAuthenticationSelection chosen) throws VaultException {
        try {
            origin.check(); candidate.requireActive(clock);
            chosen.requireMatches(candidate, SshCredentialBridge.Kind.PRIVATE_KEY, clock);
            byte[] expected = key.publicBlob(), actual = chosen.publicKeyBlob();
            try {
                if (candidate.deadline > deadline || candidate.hop < 0
                        || !account.target.equals(candidate.targetIdentity)
                        || !account.profile.host.equals(candidate.host) || account.profile.port != candidate.port
                        || !account.profile.username.equals(chosen.username) || !entryId.equals(chosen.entryId)
                        || !key.path.equals(chosen.path) || !key.identity.equals(chosen.keyIdentity)
                        || !MessageDigest.isEqual(expected, actual)) throw invalid();
            } finally { VaultCodec.wipe(expected); VaultCodec.wipe(actual); }
            synchronized (this) {
                if (closed || attempted || role != null || selection != null) throw invalid();
                role = candidate; selection = chosen; owner = Thread.currentThread();
            }
        } catch (VaultException failure) { throw failure; }
        catch (RuntimeException | Error failure) { throw invalid(); }
    }

    synchronized boolean boundTo(SshRoleContext candidate, SshAuthenticationSelection chosen) {
        return !closed && !attempted && role == candidate && selection == chosen;
    }

    void bind(SshRoleContext candidate, SshAuthenticationSelection chosen) throws VaultException {
        try {
            origin.check(); candidate.requireActive(clock);
            chosen.requireMatches(candidate, SshCredentialBridge.Kind.PRIVATE_KEY, clock);
            byte[] expected = key.publicBlob(), actual = chosen.publicKeyBlob();
            try {
                if (candidate.deadline > deadline || candidate.program != SshRoleContext.Program.CLIENT
                        || candidate.hop != 0 || !account.target.equals(candidate.targetIdentity)
                        || !account.profile.host.equals(candidate.host) || account.profile.port != candidate.port
                        || !account.profile.username.equals(chosen.username) || !entryId.equals(chosen.entryId)
                        || !key.path.equals(chosen.path) || !key.identity.equals(chosen.keyIdentity)
                        || !MessageDigest.isEqual(expected, actual)) throw invalid();
            } finally { VaultCodec.wipe(expected); VaultCodec.wipe(actual); }
            synchronized (this) {
                if (closed || attempted || role != null) throw invalid();
                role = candidate; selection = chosen; owner = Thread.currentThread();
            }
        } catch (VaultException | RuntimeException | Error failure) { close(); throw failure; }
    }

    void requireSelection(SshAuthenticationSelection chosen) throws VaultException {
        synchronized (this) {
            if (closed || selection != chosen || role != chosen.role || owner != Thread.currentThread()) throw invalid();
        }
        if (clock.now() >= deadline) throw invalid();
        origin.check(); chosen.requireMatches(role, SshCredentialBridge.Kind.PRIVATE_KEY, clock);
    }

    byte[] take(SshRoleContext candidate, SshHostKeyAuthority.Proof hostKey, SshKexProof kex,
            SshAuthenticationSelection chosen, AppSecrets.EffectGuard callback) throws VaultException {
        byte[][] output = new byte[1][];
        AppSecrets.SshSecretReadContext context = null;
        VaultOperation operation = null;
        boolean delivered = false;
        try {
            if (callback == null || hostKey == null || kex == null || candidate != role) throw invalid();
            AppSecrets.EffectGuard guard = AppSecrets.boundGuard(callback, () -> {
                requireSelection(chosen); hostKey.requireMatches(candidate); kex.requireMatches(candidate, hostKey);
            });
            guard.check();
            synchronized (this) { if (attempted) throw invalid(); attempted = true; }
            context = vault.newTransientKeyReadContext(deadline, guard, chosen, this);
            operation = vault.beginSshPrivateKey(key.path, key.identity, candidate.targetIdentity, candidate.connectionId, context);
            operation.bindRole(candidate, hostKey);
            final VaultOperation exact = operation;
            AppSecrets.SshRoleGuard release = new AppSecrets.SshRoleGuard() {
                @Override public void check() throws VaultException { guard.check(); exact.requireRole(candidate, hostKey); }
                @Override public void publish(AppSecrets.EffectGuard copy) throws VaultException {
                    guard.publish(() -> { check(); copy.check(); });
                }
                @Override public void withRole(AppSecrets.EffectGuard copy) throws VaultException {
                    candidate.publishBound(clock, copy);
                }
                @Override public void copySecret(AppSecrets.EffectGuard copy) throws VaultException {
                    if (callback instanceof AppSecrets.SshStopCopyGuard)
                        ((AppSecrets.SshStopCopyGuard) callback).copySecret(copy);
                    else copy.check();
                }
            };
            vault.sshPrivateKey(operation, key.path, key.identity, candidate.targetIdentity, candidate.connectionId,
                    release, body -> {
                        byte[] actual = VaultCodec.digest(body);
                        try {
                            synchronized (this) {
                                if (closed || selection != chosen || role != candidate || owner != Thread.currentThread())
                                    throw invalid();
                                if (!MessageDigest.isEqual(bodyDigest, actual) || phrase == null || phrase.length == 0
                                        || body.length + phrase.length + 16 > VaultManifest.MAX_FILE_BYTES) throw invalid();
                                output[0] = new byte[16 + body.length + phrase.length];
                                ByteBuffer.wrap(output[0]).putInt(0x43534b42).putInt(1)
                                        .putInt(body.length).put(body).putInt(phrase.length).put(phrase);
                            }
                        } finally { VaultCodec.wipe(actual); }
                    });
            guard.check(); delivered = true; return output[0];
        } finally {
            vault.cancelOperation(operation); if (context != null) context.cancel();
            if (!delivered) VaultCodec.wipe(output[0]); close();
        }
    }

    @Override public synchronized void close() {
        closed = true; VaultCodec.wipe(phrase); VaultCodec.wipe(bodyDigest); phrase = bodyDigest = null;
    }
    private static VaultException invalid() {
        return new VaultException("SSH_CREDENTIAL_PROVIDER", "The one-use private-key passphrase is unavailable");
    }
}
