package im.majo.thanoxbridge.test.rootcamera20261202;

import android.content.Context;
import android.hardware.camera2.CameraAccessException;
import android.hardware.camera2.CameraDevice;
import android.hardware.camera2.CameraManager;
import android.os.Handler;

import org.json.JSONObject;

import java.lang.reflect.Field;
import java.util.concurrent.CountDownLatch;
import java.util.concurrent.TimeUnit;
import java.util.concurrent.atomic.AtomicInteger;
import java.util.concurrent.atomic.AtomicReference;

/** Exercises the actual attempt logic with controlled CameraManager callbacks. */
public final class CameraAttemptTest {
    private CameraAttemptTest() {}

    private static final class FakeDevice extends CameraDevice {
        private StateCallback callback;
        private boolean closed;

        @Override
        public void close() {
            closed = true;
            callback.onClosed(this);
        }
    }

    private static final class FakeManager extends CameraManager {
        enum Mode {
            OPENED, PREOPEN_DENIED, EXCEPTION, SECURITY_EXCEPTION, CALLBACK_THEN_EXCEPTION,
            BLOCK_PREFLIGHT, BLOCK_OPEN
        }
        final Mode mode;
        final CountDownLatch invoked = new CountDownLatch(1);
        final CountDownLatch preflightEntered = new CountDownLatch(1);
        final CountDownLatch releasePreflight = new CountDownLatch(1);
        final CountDownLatch releaseOpen = new CountDownLatch(1);
        final CountDownLatch openReturning = new CountDownLatch(1);
        final FakeDevice device = new FakeDevice();
        volatile CameraDevice.StateCallback callback;

        FakeManager(Mode mode) {
            this.mode = mode;
        }

        @Override
        public String[] getCameraIdList() {
            if (mode == Mode.PREOPEN_DENIED) throw new SecurityException("pre-open");
            if (mode == Mode.BLOCK_PREFLIGHT) {
                preflightEntered.countDown();
                awaitGate(releasePreflight);
            }
            return new String[] {"0"};
        }

        @Override
        public void openCamera(String id, CameraDevice.StateCallback state, Handler handler)
                throws CameraAccessException {
            callback = state;
            device.callback = state;
            invoked.countDown();
            if (mode == Mode.BLOCK_OPEN) {
                awaitGate(releaseOpen);
                openReturning.countDown();
                return;
            }
            if (mode == Mode.OPENED) {
                state.onOpened(device);
                return;
            }
            if (mode == Mode.SECURITY_EXCEPTION) throw new SecurityException("open denied");
            if (mode == Mode.CALLBACK_THEN_EXCEPTION) state.onError(device, 4);
            throw new CameraAccessException(4);
        }
    }

    private static void awaitGate(CountDownLatch gate) {
        try {
            if (!gate.await(5, TimeUnit.SECONDS)) throw new AssertionError("gate not released");
        } catch (InterruptedException error) {
            Thread.currentThread().interrupt();
            throw new AssertionError("worker interrupted", error);
        }
    }

    private static final class AttemptRunner extends Thread {
        final CameraAttempt attempt;
        final CountDownLatch finished = new CountDownLatch(1);
        volatile JSONObject result;
        volatile Throwable failure;
        volatile boolean interruptRestored;

        AttemptRunner(CameraAttempt attempt) {
            this.attempt = attempt;
            setDaemon(true);
        }

        @Override
        public void run() {
            try {
                result = attempt.run();
            } catch (Throwable error) {
                failure = error;
                interruptRestored = isInterrupted();
            } finally {
                finished.countDown();
            }
        }
    }

    private static void await(CountDownLatch latch, String message) throws InterruptedException {
        if (!latch.await(3, TimeUnit.SECONDS)) throw new AssertionError(message);
    }

    private static void testPreflightWaitEnded(boolean interrupt) throws Exception {
        FakeManager manager = new FakeManager(FakeManager.Mode.BLOCK_PREFLIGHT);
        AtomicReference<JSONObject> late = new AtomicReference<>();
        CountDownLatch reported = new CountDownLatch(1);
        CameraAttempt attempt = new CameraAttempt(context(manager), "0", result -> {
            late.set(result);
            reported.countDown();
        }, interrupt ? 5000 : 1000);
        AttemptRunner runner = new AttemptRunner(attempt);
        runner.start();
        try {
            await(manager.preflightEntered, "preflight did not start");
            if (runner.finished.getCount() == 0) throw new AssertionError("wait ended before preflight");
            if (interrupt) runner.interrupt();
            await(runner.finished, "wait did not end");
            if (interrupt) {
                if (!(runner.failure instanceof InterruptedException) || !runner.interruptRestored) {
                    throw new AssertionError("interruption was not propagated and restored", runner.failure);
                }
            } else {
                if (runner.failure != null) throw new AssertionError("attempt failed", runner.failure);
                check(runner.result, "outcome", "timeout");
                check(runner.result, "open_invoked", false);
                check(runner.result, "request_settled", false);
            }
            if (manager.invoked.getCount() != 1) throw new AssertionError("open during preflight");
            manager.releasePreflight.countDown();
            await(reported, "no late preflight settlement");
            if (!attempt.awaitSettled(1)) throw new AssertionError("late settlement not recorded");
            check(late.get(), "outcome", "open_not_admitted");
            check(late.get(), "open_invoked", false);
            check(late.get(), "open_call_returned", true);
            check(late.get(), "request_settled", true);
            if (manager.invoked.getCount() != 1) throw new AssertionError("open admitted after wait ended");
        } finally {
            manager.releasePreflight.countDown();
            runner.interrupt();
            runner.join(1000);
        }
    }

    private static void testAdmittedOpenOutlivesWait(boolean interrupt) throws Exception {
        FakeManager manager = new FakeManager(FakeManager.Mode.BLOCK_OPEN);
        AtomicReference<JSONObject> late = new AtomicReference<>();
        CountDownLatch reported = new CountDownLatch(1);
        CameraAttempt attempt = new CameraAttempt(context(manager), "0", result -> {
            late.set(result);
            reported.countDown();
        }, interrupt ? 5000 : 1000);
        AttemptRunner runner = new AttemptRunner(attempt);
        runner.start();
        try {
            await(manager.invoked, "open was not admitted");
            if (runner.finished.getCount() == 0) throw new AssertionError("wait ended before admission");
            if (interrupt) runner.interrupt();
            await(runner.finished, "wait blocked by platform call");
            if (interrupt) {
                if (!(runner.failure instanceof InterruptedException) || !runner.interruptRestored) {
                    throw new AssertionError("interruption was not propagated and restored", runner.failure);
                }
                if (attempt.awaitSettled(0) || reported.getCount() != 1) {
                    throw new AssertionError("interruption settled an admitted open");
                }
            } else {
                if (runner.failure != null) throw new AssertionError("attempt failed", runner.failure);
                check(runner.result, "outcome", "timeout");
                check(runner.result, "open_invoked", true);
                check(runner.result, "open_call_returned", false);
                check(runner.result, "request_settled", false);
            }
            manager.releaseOpen.countDown();
            await(manager.openReturning, "open remained blocked");
            if (attempt.awaitSettled(0) || reported.getCount() != 1) {
                throw new AssertionError("admitted open settled without a closing callback");
            }
            manager.callback.onOpened(manager.device);
            await(reported, "no late admitted-open settlement");
            if (!attempt.awaitSettled(1)) throw new AssertionError("late settlement not recorded");
            check(late.get(), "open_invoked", true);
            check(late.get(), "on_opened", true);
            check(late.get(), "on_closed", true);
            check(late.get(), "request_settled", true);
            if (!manager.device.closed) throw new AssertionError("late camera not closed");
        } finally {
            manager.releaseOpen.countDown();
            runner.interrupt();
            runner.join(1000);
        }
    }

    private static void testClosedBeforeOpenReturns() throws Exception {
        FakeManager manager = new FakeManager(FakeManager.Mode.BLOCK_OPEN);
        AtomicReference<JSONObject> late = new AtomicReference<>();
        CountDownLatch reported = new CountDownLatch(1);
        CameraAttempt attempt = new CameraAttempt(context(manager), "0", result -> {
            late.set(result);
            reported.countDown();
        }, 1000);
        AttemptRunner runner = new AttemptRunner(attempt);
        runner.start();
        try {
            await(manager.invoked, "open was not admitted");
            manager.callback.onOpened(manager.device);
            if (!manager.device.closed || attempt.awaitSettled(0) || reported.getCount() != 1) {
                throw new AssertionError("closed callback settled while open was still blocked");
            }
            await(runner.finished, "timeout blocked by platform call");
            if (runner.failure != null) throw new AssertionError("attempt failed", runner.failure);
            check(runner.result, "outcome", "timeout");
            check(runner.result, "open_invoked", true);
            check(runner.result, "on_closed", true);
            check(runner.result, "open_call_returned", false);
            check(runner.result, "request_settled", false);
            manager.releaseOpen.countDown();
            await(reported, "no settlement after open returned");
            if (!attempt.awaitSettled(1)) throw new AssertionError("late settlement not recorded");
            check(late.get(), "on_closed", true);
            check(late.get(), "open_call_returned", true);
            check(late.get(), "request_settled", true);
        } finally {
            manager.releaseOpen.countDown();
            runner.interrupt();
            runner.join(1000);
        }
    }

    private static void testInterruptionAfterSettlementWinsLock() throws Exception {
        FakeManager manager = new FakeManager(FakeManager.Mode.EXCEPTION);
        AtomicInteger reportCount = new AtomicInteger();
        AtomicReference<JSONObject> late = new AtomicReference<>();
        CountDownLatch reported = new CountDownLatch(1);
        CameraAttempt attempt = new CameraAttempt(context(manager), "0", result -> {
            late.set(result);
            reportCount.incrementAndGet();
            reported.countDown();
        }, 5000);
        Field lockField = CameraAttempt.class.getDeclaredField("lock");
        lockField.setAccessible(true);
        Object attemptLock = lockField.get(attempt);
        Field returnedField = CameraAttempt.class.getDeclaredField("openCallReturned");
        returnedField.setAccessible(true);
        AttemptRunner runner = new AttemptRunner(attempt);
        runner.start();
        try {
            await(manager.invoked, "open was not admitted");
            long deadline = System.nanoTime() + TimeUnit.SECONDS.toNanos(3);
            while (true) {
                synchronized (attemptLock) {
                    if (returnedField.getBoolean(attempt)) break;
                }
                if (System.nanoTime() >= deadline) throw new AssertionError("open did not return");
                Thread.yield();
            }
            synchronized (attemptLock) {
                runner.interrupt();
                while (runner.getState() != Thread.State.BLOCKED) {
                    if (runner.finished.getCount() == 0 || System.nanoTime() >= deadline) {
                        throw new AssertionError("interrupted wait did not reach settlement lock");
                    }
                    Thread.yield();
                }
                manager.callback.onError(manager.device, 4);
                if (!attempt.awaitSettled(0) || reported.getCount() != 1) {
                    throw new AssertionError("settlement did not precede interruption decision");
                }
            }
            await(runner.finished, "interrupted runner did not finish");
            await(reported, "already-settled interruption lost its late result");
            if (!(runner.failure instanceof InterruptedException) || !runner.interruptRestored) {
                throw new AssertionError("interruption was not propagated and restored", runner.failure);
            }
            if (reportCount.get() != 1) throw new AssertionError("late result reported more than once");
            check(late.get(), "open_call_returned", true);
            check(late.get(), "on_closed", true);
            check(late.get(), "request_settled", true);
        } finally {
            runner.interrupt();
            runner.join(1000);
        }
    }

    private static Context context(FakeManager manager) {
        return new Context() {
            @Override
            public Object getSystemService(String name) {
                return manager;
            }
        };
    }

    private static void check(JSONObject result, String key, Object expected) {
        Object actual = result.get(key);
        if (!expected.equals(actual)) {
            throw new AssertionError(key + ": expected=" + expected + ", actual=" + actual);
        }
    }

    public static void main(String[] args) throws Exception {
        if (ProcessImportance.isObserved(0, 0, 1234, 10234)
                || ProcessImportance.isObserved(1234, 0, 1234, 10234)
                || ProcessImportance.isObserved(1235, 10234, 1234, 10234)
                || !ProcessImportance.isObserved(1234, 10234, 1234, 10234)) {
            throw new AssertionError("default/mismatched process importance must be unknown");
        }

        FakeManager preopen = new FakeManager(FakeManager.Mode.PREOPEN_DENIED);
        JSONObject before = new CameraAttempt(context(preopen), "0", null, 200).run();
        check(before, "outcome", "security_exception");
        check(before, "open_invoked", false);
        check(before, "request_settled", true);

        FakeManager background = new FakeManager(FakeManager.Mode.OPENED);
        JSONObject noLongerForeground = new CameraAttempt(context(background), "0", null,
                () -> false, 200).run();
        check(noLongerForeground, "outcome", "precondition_failed");
        check(noLongerForeground, "open_invoked", false);
        check(noLongerForeground, "request_settled", true);
        if (background.callback != null) throw new AssertionError("opened after foreground loss");

        FakeManager opened = new FakeManager(FakeManager.Mode.OPENED);
        JSONObject success = new CameraAttempt(context(opened), "0", null, 200).run();
        check(success, "outcome", "on_opened");
        check(success, "on_closed", true);
        check(success, "request_settled", true);
        if (!opened.device.closed) throw new AssertionError("opened camera not closed");

        FakeManager early = new FakeManager(FakeManager.Mode.CALLBACK_THEN_EXCEPTION);
        JSONObject earlyResult = new CameraAttempt(context(early), "0", null, 200).run();
        check(earlyResult, "outcome", "on_error");
        check(earlyResult, "call_exception", "camera_access_exception");
        check(earlyResult, "request_settled", true);
        check(earlyResult, "on_closed", true);

        FakeManager late = new FakeManager(FakeManager.Mode.EXCEPTION);
        AtomicReference<JSONObject> lateResult = new AtomicReference<>();
        CountDownLatch reported = new CountDownLatch(1);
        CameraAttempt attempt = new CameraAttempt(context(late), "0", result -> {
            lateResult.set(result);
            reported.countDown();
        }, 50);
        JSONObject pending = attempt.run();
        if (!late.invoked.await(1, TimeUnit.SECONDS)) throw new AssertionError("open not called");
        check(pending, "outcome", "timeout");
        check(pending, "call_exception", "camera_access_exception");
        check(pending, "open_call_returned", true);
        check(pending, "request_settled", false);
        late.callback.onError(late.device, 4);
        if (!reported.await(1, TimeUnit.SECONDS)) throw new AssertionError("late result missing");
        check(lateResult.get(), "outcome", "on_error");
        check(lateResult.get(), "on_closed", true);
        check(lateResult.get(), "request_settled", true);
        if (!late.device.closed) throw new AssertionError("late camera not closed");

        FakeManager lateOpen = new FakeManager(FakeManager.Mode.EXCEPTION);
        AtomicReference<JSONObject> lateOpenResult = new AtomicReference<>();
        CountDownLatch lateOpenReported = new CountDownLatch(1);
        JSONObject waiting = new CameraAttempt(context(lateOpen), "0", result -> {
            lateOpenResult.set(result);
            lateOpenReported.countDown();
        }, 50).run();
        check(waiting, "request_settled", false);
        lateOpen.callback.onOpened(lateOpen.device);
        if (!lateOpenReported.await(1, TimeUnit.SECONDS)) throw new AssertionError("late open missing");
        check(lateOpenResult.get(), "on_opened", true);
        check(lateOpenResult.get(), "on_closed", true);
        check(lateOpenResult.get(), "request_settled", true);
        check(lateOpenResult.get(), "call_exception", "camera_access_exception");
        if (!lateOpen.device.closed) throw new AssertionError("late opened camera not closed");

        FakeManager denied = new FakeManager(FakeManager.Mode.SECURITY_EXCEPTION);
        JSONObject deniedWithoutCallback = new CameraAttempt(context(denied), "0", null, 50).run();
        check(deniedWithoutCallback, "outcome", "timeout");
        check(deniedWithoutCallback, "call_exception", "security_exception");
        check(deniedWithoutCallback, "request_settled", false);

        FakeManager missing = new FakeManager(FakeManager.Mode.EXCEPTION);
        JSONObject unresolved = new CameraAttempt(context(missing), "0", null, 50).run();
        check(unresolved, "open_invoked", true);
        check(unresolved, "request_settled", false);
        check(unresolved, "resource_state", "unconfirmed");

        testPreflightWaitEnded(false);
        testPreflightWaitEnded(true);
        testAdmittedOpenOutlivesWait(false);
        testAdmittedOpenOutlivesWait(true);
        testClosedBeforeOpenReturns();
        testInterruptionAfterSettlementWinsLock();
        System.out.println("CameraAttemptTest passed");
    }
}
