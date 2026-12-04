package im.majo.ctos;

/**
 * A close step failed, but its exact resource contract keeps the failed stage
 * pending and permits the original owner to retry it. This is not a generic
 * retry permit: sticky or unknown results must never use this marker.
 */
final class SshCleanupRetryable extends VaultException {
    final Object owner;

    SshCleanupRetryable(Object owner, String code, String message, Throwable cause) {
        super(code, message);
        if (owner == null) throw new IllegalArgumentException("A cleanup marker needs its exact owner");
        this.owner = owner;
        if (cause != null) initCause(cause);
    }

    SshCleanupRetryable(Object owner, SshCleanupRetryable cause) {
        this(owner, cause.code, cause.getMessage(), cause);
    }
}
