package im.majo.ctos;

import static org.junit.Assert.assertEquals;
import static org.junit.Assert.assertFalse;
import static org.junit.Assert.assertSame;
import static org.junit.Assert.assertTrue;
import static org.junit.Assert.fail;

import java.io.IOException;
import java.util.ArrayDeque;
import java.util.ArrayList;
import java.util.List;
import org.junit.Test;

/**
 * Android-runtime check for the terminal's exact "not started" close receipt.
 * It uses the fake Port seam and the real shared Cancellation; no vault,
 * account, socket or SSH server participates.
 */
public final class SshTerminalCloseRecoveryDeviceTest {
    private static final class Turns implements SshTerminalSession.Scheduler {
        final ArrayDeque<Runnable> turns = new ArrayDeque<>();
        @Override public void later(Runnable turn, long delay) { turns.add(turn); }
        boolean next() {
            if (turns.isEmpty()) return false;
            turns.remove().run();
            return true;
        }
    }

    private static final class Port implements SshTerminalSession.Port {
        SshNativeSession.ShellPhase phase = SshNativeSession.ShellPhase.CLOSED;
        int closes, cancels, notStartedCloses, retryableCloses, failedCloses;
        Runnable closeHook;

        @Override public void begin(int columns, int rows) { }
        @Override public SshTerminalSession.Status status() {
            return new SshTerminalSession.Status(phase, 0, null);
        }
        @Override public void step() { }
        @Override public int write(byte[] bytes) { return bytes.length; }
        @Override public byte[] read(int maximum) { return new byte[0]; }
        @Override public boolean resize(int columns, int rows) { return true; }
        @Override public boolean publicationLive() { return phase != SshNativeSession.ShellPhase.CLOSED; }
        @Override public void cancel() { cancels++; }
        @Override public void close() throws Exception {
            closes++;
            if (closeHook != null) closeHook.run();
            if (notStartedCloses-- > 0)
                throw new SshCleanupNotStarted(this, "close has not started");
            if (retryableCloses-- > 0)
                throw new SshCleanupRetryable(this, "SSH_SESSION_CLEANUP",
                        "close is retryable on this owner", null);
            if (failedCloses-- > 0) throw new IOException("close result is unknown");
        }
        @Override public boolean closeRetryable(Throwable failure) {
            if (failure instanceof SshCleanupNotStarted)
                return ((SshCleanupNotStarted)failure).owner == this;
            return failure instanceof SshCleanupRetryable
                    && ((SshCleanupRetryable)failure).owner == this;
        }
    }

    private static final class View implements SshRoleContext.PublicView,
            SshNativeSession.ViewBinding {
        boolean active = true;
        @Override public boolean active() { return active; }
        @Override public long token() { return 1; }
        @Override public void close() { active = false; }
    }

    private static final class Events implements SshTerminalSession.Sink {
        final List<String> states = new ArrayList<>();
        final List<String> reasons = new ArrayList<>();
        int unconfirmed;

        @Override public void data(byte[] bytes, Runnable consumed) { consumed.run(); }
        @Override public void cancellationUnconfirmed() { unconfirmed++; }
        @Override public void state(String state, Long exitStatus, String reason) {
            states.add(state);
            reasons.add(reason);
        }
    }

    private static final class Fixture {
        final Port port = new Port();
        final Turns turns = new Turns();
        final Events events = new Events();
        final SshSessionOwner.Cancellation cancellation = new SshSessionOwner.Cancellation();
        int releases;
        final SshTerminalSession session = new SshTerminalSession(port, turns, events,
                () -> releases++, cancellation);

        Fixture() { session.start(80, 24); }

        void drain() {
            for (int turn = 0; turn < 32 && turns.next(); turn++) { }
        }
    }

    private static String last(List<String> values) {
        return values.isEmpty() ? null : values.get(values.size() - 1);
    }

    @Test public void factoryInternalStopWithNotStartedCloseResumesOnce() {
        Fixture f = new Fixture();
        f.port.closeHook = f.session::requestCancel;
        f.port.notStartedCloses = 1;
        f.drain();
        assertTrue(f.session.closed());
        assertEquals(2, f.port.closes);
        assertEquals(0, f.port.cancels);
        assertEquals(1, f.releases);
        assertEquals(0, f.events.unconfirmed);
        assertEquals("closed", last(f.events.states));
    }

    @Test public void factoryInternalStopWithRetryableCloseResumesOnce() {
        Fixture f = new Fixture();
        f.port.closeHook = f.session::requestCancel;
        f.port.retryableCloses = 1;
        f.drain();
        assertTrue(f.session.closed());
        assertEquals(2, f.port.closes);
        assertEquals(0, f.port.cancels);
        assertEquals(1, f.releases);
        assertEquals(0, f.events.unconfirmed);
        assertEquals("closed", last(f.events.states));
    }

    @Test public void persistentNotStartedCloseIsBoundedAndRetainsOwner() {
        Fixture f = new Fixture();
        f.port.closeHook = f.session::requestCancel;
        f.port.notStartedCloses = 100;
        f.drain();
        assertFalse(f.session.closed());
        assertEquals(4, f.port.closes);
        assertEquals(0, f.releases);
        assertTrue(f.events.unconfirmed >= 1);
        assertEquals("SSH_TERMINAL_CLEANUP_PENDING", last(f.events.reasons));
    }

    @Test public void unsealedSharedViewCloseReportsExactNotStarted() throws Exception {
        View view = new View();
        SshSharedPublicView shared = new SshSharedPublicView(view, view, () -> view.active = false);
        try {
            shared.close();
            fail("An unsealed shared view must not start its cleanup");
        } catch (SshCleanupNotStarted failure) {
            assertSame(shared, failure.owner);
            assertEquals("SSH_SESSION_CLEANUP", failure.code);
        }
        shared.seal();
        shared.close();
        assertFalse(view.active);
    }

    @Test public void internalStopDoesNotHideLaterExternalReason() {
        SshSessionOwner.Cancellation cancellation = new SshSessionOwner.Cancellation();
        cancellation.cancelInternal();
        assertFalse(cancellation.externalStopRequested());
        assertEquals("SSH_CANCELLED", cancellation.stopCode());
        cancellation.cancel(SshSessionOwner.Cancellation.STOP_SCREEN);
        assertTrue(cancellation.externalStopRequested());
        assertEquals("SSH_SCREEN_LOCKED", cancellation.stopCode());
        assertEquals(SshSessionOwner.Cancellation.STOP_SCREEN, cancellation.stopReason());
    }

    @Test public void terminalInternalCancelDoesNotPublishUserStopCause() {
        Fixture f = new Fixture();
        f.session.requestCancelInternal();
        f.drain();
        assertTrue(f.session.closed());
        assertFalse(f.cancellation.externalStopRequested());
        assertEquals(1, f.port.cancels);
        assertEquals(1, f.releases);
    }

    @Test public void ordinaryUnknownCloseAfterInternalStopRetainsOwner() {
        Fixture f = new Fixture();
        f.port.closeHook = f.session::requestCancel;
        f.port.failedCloses = 1;
        f.drain();
        assertFalse(f.session.closed());
        assertEquals(1, f.port.closes);
        assertEquals(0, f.releases);
        assertTrue(f.events.unconfirmed >= 1);
        assertEquals("SSH_TERMINAL_CLEANUP_PENDING", last(f.events.reasons));
    }
}
