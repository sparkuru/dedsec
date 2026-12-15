package im.majo.ctos;

import android.content.Context;
import android.os.SystemClock;

/** Process-owned shared vault for Activity UI and future foreground service adapters. */
final class AppSecretsOwner {
    /**
     * Stable identity of the restore review implementation. Bump the version
     * whenever the projection or approval semantics change; an open preview
     * from an older registration is invalidated by the core.
     */
    static final String RESTORE_PROVIDER_ID = "ctos-ssh";
    static final String RESTORE_PROVIDER_VERSION = "1";
    private static AppSecrets instance;
    private AppSecretsOwner() { }

    static synchronized AppSecrets acquire(Context context) {
        if (instance == null) {
            AppSecrets created = new AppSecrets(new VaultStore(context.getApplicationContext()),
                    SystemClock::elapsedRealtime);
            try {
                configure(created, BuildConfig.MIXED_RESTORE_CANDIDATE);
            } catch (VaultException failure) {
                throw new IllegalStateException("Unable to configure the secrets owner", failure);
            }
            instance = created;
        }
        return instance;
    }

    /**
     * Attaches the production adapters. Mixed restore stays fail-closed in
     * every normal build because {@code MIXED_RESTORE_CANDIDATE} is false
     * unless the candidate build property was explicitly supplied.
     */
    static void configure(AppSecrets vault, boolean mixedRestoreCandidate) throws VaultException {
        vault.attachSshValidator(new SshPasswordManifestValidator());
        if (mixedRestoreCandidate)
            vault.attachSshRestoreReviewer(RESTORE_PROVIDER_ID, RESTORE_PROVIDER_VERSION,
                    new SshManifestRestoreReviewer(), new SshRestoreApproval());
    }
}
