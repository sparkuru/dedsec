package im.majo.ctos;

/**
 * Unchecked form of a cleanup step that explicitly did not begin.
 * It is used only where an internal interface cannot declare a checked
 * exception (for example VaultSession.Revocation); callers that can report a
 * checked result must translate it to SshCleanupNotStarted.
 */
final class SshCleanupNotStartedRuntime extends IllegalStateException {
    final Object owner;
    final String code;

    SshCleanupNotStartedRuntime(Object owner, String code, String message) {
        super(message);
        if (owner == null) throw new IllegalArgumentException("A cleanup marker needs its exact owner");
        this.owner = owner;
        this.code = code;
    }

    SshCleanupNotStartedRuntime(Object owner, SshCleanupNotStartedRuntime cause) {
        this(owner, cause.code, cause.getMessage());
        initCause(cause);
    }
}
