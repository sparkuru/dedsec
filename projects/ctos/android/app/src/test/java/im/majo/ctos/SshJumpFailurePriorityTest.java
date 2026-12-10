package im.majo.ctos;

import static org.junit.Assert.assertEquals;
import static org.junit.Assert.assertSame;

import java.util.concurrent.CountDownLatch;
import java.util.concurrent.TimeUnit;
import java.util.concurrent.atomic.AtomicBoolean;
import java.util.concurrent.atomic.AtomicInteger;
import org.junit.Test;

public final class SshJumpFailurePriorityTest {
    @Test public void onlyCancelledRevokedViewBecomesCancellation() {
        VaultException revoked = new VaultException("SSH_FILE_VIEW", "revoked");
        assertEquals("SSH_CANCELLED", SshPasswordConnector.jumpCancellationDiagnostic(
                revoked, () -> true, () -> false).code);
        assertSame(revoked, SshPasswordConnector.jumpCancellationDiagnostic(revoked, () -> false, () -> false));
        for (String code : new String[] {"VAULT_LOCKED", "VAULT_CHANGED", "VAULT_EXPIRED", "SSH_TIMED_OUT"}) {
            VaultException original = new VaultException(code, "original lifecycle failure");
            assertSame(original, SshPasswordConnector.jumpCancellationDiagnostic(original, () -> true, () -> false));
        }
    }

    @Test public void unconfirmedTrustOutranksCancellation() {
        VaultException revoked = new VaultException("SSH_FILE_VIEW", "revoked");
        assertEquals("VAULT_COMMIT_UNCERTAIN", SshPasswordConnector.jumpCancellationDiagnostic(
                revoked, () -> true, () -> true).code);
        VaultException uncertain = new VaultException("VAULT_COMMIT_UNCERTAIN", "uncertain");
        assertSame(uncertain, SshPasswordConnector.jumpCancellationDiagnostic(uncertain, () -> true, () -> false));
    }

    private static VaultException trust(VaultException failure, boolean cancelled, boolean uncertain,
            AppSecrets.EffectGuard live, int[] exactReads, boolean... exact) throws Exception {
        java.util.concurrent.atomic.AtomicInteger index = new java.util.concurrent.atomic.AtomicInteger();
        return SshPasswordConnector.jumpTrustDiagnostic(failure, () -> cancelled, () -> uncertain, live,
                () -> {
                    exactReads[0]++;
                    return exact[Math.min(index.getAndIncrement(), exact.length - 1)];
                });
    }

    @Test public void exactTrustRefusalNeedsTwoReadsBeforeRequestingReview() throws Exception {
        VaultException unknown = new VaultException("SSH_HOSTKEY_UNKNOWN", "unknown jump host");
        int[] reads = {0};
        assertEquals("SSH_JUMP_HOST_TRUST_REQUIRED",
                trust(unknown, false, false, () -> { }, reads, true, true).code);
        assertEquals(2, reads[0]);
        reads[0] = 0;
        assertSame(unknown, trust(unknown, false, false, () -> { }, reads, true, false));
        assertEquals(2, reads[0]);
        reads[0] = 0;
        assertSame(unknown, trust(unknown, false, false, () -> { }, reads, false));
        assertEquals(1, reads[0]);
    }

    @Test public void changedTrustRefusalWithoutExactOwnerReportsTrustFailure() throws Exception {
        VaultException changed = new VaultException("SSH_HOST_KEY_CHANGED", "changed");
        int[] reads = {0};
        VaultException result = trust(changed, false, false, () -> { }, reads, false);
        assertEquals("SSH_JUMP_HOST_TRUST_FAILED", result.code);
        assertEquals(1, reads[0]);
    }

    @Test public void ordinaryFailureSkipsTheLiveAndExactChecks() throws Exception {
        VaultException ordinary = new VaultException("SSH_AUTHENTICATION", "ordinary");
        int[] reads = {0};
        assertSame(ordinary, trust(ordinary, false, false, () -> {
            throw new AssertionError("an ordinary failure must not check the live guard");
        }, reads, true, true));
        assertEquals(0, reads[0]);
    }

    @Test public void liveCancellationDuringTrustDiagnosisWinsOverTheOriginalFailure() throws Exception {
        VaultException unknown = new VaultException("SSH_HOSTKEY_UNKNOWN", "unknown jump host");
        int[] reads = {0};
        VaultException result = trust(unknown, true, false, () -> {
            throw new VaultException("SSH_FILE_VIEW", "revoked");
        }, reads);
        assertEquals("SSH_CANCELLED", result.code);
        assertEquals(0, reads[0]);
    }

    @Test public void uncertaintyAppearingDuringCancellationIsNotReportedAsCancelled() throws Exception {
        AtomicBoolean pending = new AtomicBoolean();
        AtomicInteger reads = new AtomicInteger();
        CountDownLatch checkingCancellation = new CountDownLatch(1);
        CountDownLatch uncertaintyRecorded = new CountDownLatch(1);
        Thread writer = new Thread(() -> {
            try {
                if (!checkingCancellation.await(5, TimeUnit.SECONDS)) return;
                pending.set(true);
            } catch (InterruptedException failure) { Thread.currentThread().interrupt(); }
            finally { uncertaintyRecorded.countDown(); }
        });
        writer.start();
        try {
            VaultException result = SshPasswordConnector.jumpCancellationDiagnostic(
                    new VaultException("SSH_FILE_VIEW", "revoked"), () -> {
                        checkingCancellation.countDown();
                        try {
                            if (!uncertaintyRecorded.await(5, TimeUnit.SECONDS)) throw new AssertionError("writer timed out");
                        } catch (InterruptedException failure) {
                            Thread.currentThread().interrupt(); throw new AssertionError(failure);
                        }
                        return true;
                    }, () -> { reads.incrementAndGet(); return pending.get(); });
            assertEquals("VAULT_COMMIT_UNCERTAIN", result.code);
            assertEquals(2, reads.get());
        } finally { writer.join(5_000); }
    }
}
