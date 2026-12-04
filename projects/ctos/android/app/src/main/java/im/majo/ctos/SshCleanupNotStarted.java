package im.majo.ctos;

/**
 * A close/cleanup step refused before performing any effect on its exact owner.
 * Only the original owner may retry the same step; unknown results must stay
 * unconfirmed instead of being converted into this marker.
 */
final class SshCleanupNotStarted extends VaultException {
    final Object owner;

    SshCleanupNotStarted(Object owner, String message) {
        this(owner, "SSH_SESSION_CLEANUP", message);
    }

    SshCleanupNotStarted(Object owner, String code, String message) {
        super(code, message);
        if (owner == null) throw new IllegalArgumentException("A cleanup marker needs its exact owner");
        this.owner = owner;
    }

    SshCleanupNotStarted(Object owner, SshCleanupNotStarted cause) {
        this(owner, cause.getMessage());
        initCause(cause);
    }
}
