package im.majo.ctos;

/**
 * Bounded metadata check for one exact restore consent. It is not a second
 * user-presence factor: the user's explicit confirmation happens in the
 * preview UI, and the core owns registration, epoch and deadline checks.
 */
final class SshRestoreApproval implements AppSecrets.ExactRestoreApproval {
    @Override public void requireApproved(SshRestoreReview review, AppSecrets.RestoreConsent consent)
            throws VaultException {
        if (review == null || consent == null) throw VaultException.invalid();
        review.requireOpen();
        if (!review.binding.equals(consent.reviewBinding)
                || !review.providerId.equals(consent.providerId)
                || !review.providerVersion.equals(consent.providerVersion)
                || review.providerRevision != consent.providerRevision
                || !review.sourceCipherDigest.equals(consent.sourceCipherDigest)
                || !review.targetCipherDigest.equals(consent.targetCipherDigest)
                || consent.previewId.isEmpty() || consent.epoch < 0 || consent.deadline <= 0) {
            throw new VaultException("VAULT_TRUST_REVIEW", "Restore review changed; review again");
        }
        review.requireOpen();
    }
}
