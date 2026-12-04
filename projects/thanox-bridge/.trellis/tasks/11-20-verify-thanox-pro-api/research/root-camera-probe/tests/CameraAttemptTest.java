package im.majo.thanoxbridge.test.rootcamera20261202;

import android.content.Context;
import android.hardware.camera2.CameraAccessException;
import android.hardware.camera2.CameraDevice;
import android.hardware.camera2.CameraManager;
import android.os.Handler;
import android.os.ServiceSpecificException;

import org.json.JSONObject;

import java.lang.reflect.Field;
import java.lang.reflect.Method;
import java.util.Iterator;
import java.util.concurrent.CountDownLatch;
import java.util.concurrent.TimeUnit;
import java.util.concurrent.atomic.AtomicBoolean;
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
            BLOCK_PREFLIGHT, BLOCK_OPEN, PREOPEN_CUSTOM_SECURITY, CUSTOM_SECURITY,
            CALLBACK_THEN_SECURITY, CAMERA_ACCESS_WITH_SERVICE_CAUSE
        }
        final Mode mode;
        final SecurityException securityException;
        final CountDownLatch invoked = new CountDownLatch(1);
        final CountDownLatch preflightEntered = new CountDownLatch(1);
        final CountDownLatch releasePreflight = new CountDownLatch(1);
        final CountDownLatch releaseOpen = new CountDownLatch(1);
        final CountDownLatch openReturning = new CountDownLatch(1);
        final FakeDevice device = new FakeDevice();
        volatile CameraDevice.StateCallback callback;
        volatile Thread workerThread;

        FakeManager(Mode mode) {
            this(mode, null);
        }

        FakeManager(Mode mode, SecurityException securityException) {
            this.mode = mode;
            this.securityException = securityException;
        }

        @Override
        public String[] getCameraIdList() {
            workerThread = Thread.currentThread();
            if (mode == Mode.PREOPEN_DENIED) throw new SecurityException("pre-open");
            if (mode == Mode.PREOPEN_CUSTOM_SECURITY) throw securityException;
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
            if (mode == Mode.CALLBACK_THEN_SECURITY) state.onError(device, 4);
            if (mode == Mode.CUSTOM_SECURITY || mode == Mode.CALLBACK_THEN_SECURITY) {
                throw securityException;
            }
            if (mode == Mode.CAMERA_ACCESS_WITH_SERVICE_CAUSE) {
                CameraAccessException error = new CameraAccessException(4);
                error.initCause(new ServiceSpecificException(1,
                        "cannot open camera without camera permission"));
                throw error;
            }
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

    private static SecurityException securityWithCause(Throwable cause) {
        return new SecurityException("outer private message", cause);
    }

    private static void awaitDiagnosticDrain() throws Exception {
        Field field = CameraAttempt.class.getDeclaredField("DIAGNOSTIC_IN_FLIGHT");
        field.setAccessible(true);
        AtomicBoolean inFlight = (AtomicBoolean) field.get(null);
        long deadline = System.nanoTime() + TimeUnit.SECONDS.toNanos(3);
        while (inFlight.get()) {
            if (System.nanoTime() >= deadline) throw new AssertionError("diagnostic did not finish");
            Thread.yield();
        }
    }

    private static void awaitWorkerDone(FakeManager manager) throws InterruptedException {
        Thread worker = manager.workerThread;
        if (worker == null) throw new AssertionError("camera worker was not observed");
        worker.join(3000);
        if (worker.isAlive()) throw new AssertionError("camera worker did not finish scheduling");
    }

    private static JSONObject currentSnapshot(CameraAttempt attempt) throws Exception {
        Field lockField = CameraAttempt.class.getDeclaredField("lock");
        lockField.setAccessible(true);
        Method snapshot = CameraAttempt.class.getDeclaredMethod("snapshotLocked", boolean.class);
        snapshot.setAccessible(true);
        synchronized (lockField.get(attempt)) {
            return (JSONObject) snapshot.invoke(attempt, false);
        }
    }

    private static JSONObject runPreflightSecurity(SecurityException error) throws Exception {
        awaitDiagnosticDrain();
        FakeManager manager = new FakeManager(FakeManager.Mode.PREOPEN_CUSTOM_SECURITY, error);
        CameraAttempt attempt = new CameraAttempt(context(manager), "0", null, 1000);
        JSONObject result = attempt.run();
        check(result, "outcome", "security_exception");
        check(result, "call_exception", "security_exception");
        check(result, "call_exception_detail", error.getClass().getName());
        check(result, "open_invoked", false);
        check(result, "request_settled", true);
        if (manager.invoked.getCount() != 1) throw new AssertionError("preflight opened camera");
        awaitWorkerDone(manager);
        awaitDiagnosticDrain();
        return currentSnapshot(attempt);
    }

    private static void checkDiagnostic(JSONObject result, Object code, String marker) {
        check(result, "service_specific_cause_code", code);
        check(result, "service_specific_message_marker", marker);
        Iterator<String> keys = result.keys();
        while (keys.hasNext()) {
            Object value = result.get(keys.next());
            if (value instanceof String && (((String) value).contains("private.package")
                    || ((String) value).contains("private-camera")
                    || ((String) value).contains("PID 123")
                    || ((String) value).contains("outer private message")
                    || ((String) value).contains("private failure")
                    || ((String) value).contains("secret"))) {
                throw new AssertionError("exception message leaked into snapshot");
            }
        }
    }

    private static void testServiceCauseDiagnostics() throws Exception {
        String validation = "Caller private.package PID 123 cannot open camera 0 "
                + "without camera permission";
        String initialization = "No permission to open camera private-camera";
        String priority = "Cannot change the priority of a client private.package PID 123 "
                + "without SYSTEM_CAMERA permissions";

        checkDiagnostic(runPreflightSecurity(new SecurityException("secret")),
                JSONObject.NULL, "not_available");
        checkDiagnostic(runPreflightSecurity(securityWithCause(new RuntimeException("secret"))),
                JSONObject.NULL, "not_available");
        checkDiagnostic(runPreflightSecurity(securityWithCause(new RuntimeException(
                new ServiceSpecificException(1, validation)))), JSONObject.NULL, "not_available");
        checkDiagnostic(runPreflightSecurity(securityWithCause(new ServiceSpecificException(17, null))),
                17, "not_available");
        checkDiagnostic(runPreflightSecurity(securityWithCause(new ServiceSpecificException(1,
                "x".repeat(1025 - validation.length()) + validation))), 1, "message_too_long");
        checkDiagnostic(runPreflightSecurity(securityWithCause(new ServiceSpecificException(1,
                "x".repeat(1024 - validation.length()) + validation))), 1, "validation_text");
        checkDiagnostic(runPreflightSecurity(securityWithCause(new ServiceSpecificException(1,
                validation))), 1, "validation_text");
        checkDiagnostic(runPreflightSecurity(securityWithCause(new ServiceSpecificException(2,
                initialization))), 2, "initialization_text");
        checkDiagnostic(runPreflightSecurity(securityWithCause(new ServiceSpecificException(-1,
                priority))), -1, "priority_text");
        checkDiagnostic(runPreflightSecurity(securityWithCause(new ServiceSpecificException(1,
                "private.package PID 123 cannot open camera"))), 1, "other");
        checkDiagnostic(runPreflightSecurity(securityWithCause(new ServiceSpecificException(1, ""))),
                1, "other");

        AtomicInteger exactMessageReads = new AtomicInteger();
        ServiceSpecificException throwingExact = new ServiceSpecificException(1, "secret", () -> {
            exactMessageReads.incrementAndGet();
            throw new IllegalStateException("private failure");
        });
        checkDiagnostic(runPreflightSecurity(securityWithCause(throwingExact)),
                JSONObject.NULL, "not_available");
        if (exactMessageReads.get() != 1) throw new AssertionError("exact-class getter not tested");

        AtomicInteger subclassMessageReads = new AtomicInteger();
        ServiceSpecificException brokenMessage = new ServiceSpecificException(1, "secret") {
            @Override
            public String getMessage() {
                subclassMessageReads.incrementAndGet();
                throw new IllegalStateException("private failure");
            }
        };
        checkDiagnostic(runPreflightSecurity(securityWithCause(brokenMessage)),
                JSONObject.NULL, "not_available");
        if (subclassMessageReads.get() != 0) throw new AssertionError("inspected service subclass");
        SecurityException brokenCause = new SecurityException("secret") {
            @Override
            public synchronized Throwable getCause() {
                throw new IllegalStateException("private failure");
            }
        };
        checkDiagnostic(runPreflightSecurity(brokenCause), JSONObject.NULL, "not_available");

        FakeManager nonSecurity = new FakeManager(FakeManager.Mode.CAMERA_ACCESS_WITH_SERVICE_CAUSE);
        JSONObject nonSecurityResult = new CameraAttempt(context(nonSecurity), "0", null, 500).run();
        check(nonSecurityResult, "call_exception", "camera_access_exception");
        check(nonSecurityResult, "request_settled", false);
        checkDiagnostic(nonSecurityResult, JSONObject.NULL, "not_available");
        nonSecurity.callback.onError(nonSecurity.device, 4);

        awaitDiagnosticDrain();
        FakeManager callbackFirst = new FakeManager(FakeManager.Mode.CALLBACK_THEN_SECURITY,
                securityWithCause(new ServiceSpecificException(1, validation)));
        CameraAttempt callbackAttempt = new CameraAttempt(context(callbackFirst), "0", null, 1000);
        JSONObject callbackResult = callbackAttempt.run();
        check(callbackResult, "outcome", "on_error");
        check(callbackResult, "call_exception", "security_exception");
        check(callbackResult, "open_invoked", true);
        check(callbackResult, "on_closed", true);
        check(callbackResult, "request_settled", true);
        awaitWorkerDone(callbackFirst);
        awaitDiagnosticDrain();
        checkDiagnostic(currentSnapshot(callbackAttempt), 1, "validation_text");

        awaitDiagnosticDrain();
        FakeManager delayedCallback = new FakeManager(FakeManager.Mode.CUSTOM_SECURITY,
                securityWithCause(new ServiceSpecificException(1, validation)));
        AtomicReference<JSONObject> lateResult = new AtomicReference<>();
        CountDownLatch reported = new CountDownLatch(1);
        CameraAttempt attempt = new CameraAttempt(context(delayedCallback), "0", result -> {
            lateResult.set(result);
            reported.countDown();
        }, 500);
        JSONObject pending = attempt.run();
        await(delayedCallback.invoked, "security open was not invoked");
        check(pending, "outcome", "timeout");
        check(pending, "open_invoked", true);
        check(pending, "open_call_returned", true);
        check(pending, "request_settled", false);
        check(pending, "resource_state", "unconfirmed");
        check(pending, "call_exception_detail", SecurityException.class.getName());
        awaitWorkerDone(delayedCallback);
        awaitDiagnosticDrain();
        checkDiagnostic(currentSnapshot(attempt), 1, "validation_text");
        delayedCallback.callback.onError(delayedCallback.device, 4);
        await(reported, "no late security callback settlement");
        check(lateResult.get(), "request_settled", true);
        check(lateResult.get(), "on_closed", true);
        checkDiagnostic(lateResult.get(), 1, "validation_text");

        awaitDiagnosticDrain();
        FakeManager brokenAfterAdmission = new FakeManager(FakeManager.Mode.CUSTOM_SECURITY,
                securityWithCause(brokenMessage));
        CameraAttempt brokenAttempt = new CameraAttempt(context(brokenAfterAdmission), "0", null, 500);
        JSONObject brokenPending = brokenAttempt.run();
        check(brokenPending, "outcome", "timeout");
        check(brokenPending, "open_invoked", true);
        check(brokenPending, "open_call_returned", true);
        check(brokenPending, "request_settled", false);
        check(brokenPending, "resource_state", "unconfirmed");
        awaitWorkerDone(brokenAfterAdmission);
        awaitDiagnosticDrain();
        checkDiagnostic(currentSnapshot(brokenAttempt), JSONObject.NULL, "not_available");
        if (subclassMessageReads.get() != 0) throw new AssertionError("inspected service subclass");
        brokenAfterAdmission.callback.onError(brokenAfterAdmission.device, 4);
    }

    private static void testPreopenBlockingDiagnosticAndSingleFlight() throws Exception {
        awaitDiagnosticDrain();
        CountDownLatch entered = new CountDownLatch(1);
        CountDownLatch release = new CountDownLatch(1);
        AtomicInteger firstReads = new AtomicInteger();
        AtomicInteger laterReads = new AtomicInteger();
        AtomicInteger reports = new AtomicInteger();
        AtomicReference<CameraAttempt> attemptReference = new AtomicReference<>();
        AtomicReference<JSONObject> atEntry = new AtomicReference<>();
        SecurityException blockingCause = new SecurityException("secret",
                new ServiceSpecificException(1, "cannot open camera without camera permission")) {
            @Override
            public synchronized Throwable getCause() {
                firstReads.incrementAndGet();
                try {
                    atEntry.set(currentSnapshot(attemptReference.get()));
                } catch (Exception error) {
                    throw new AssertionError("cannot inspect diagnostic entry", error);
                }
                entered.countDown();
                awaitGate(release);
                return super.getCause();
            }
        };
        FakeManager manager = new FakeManager(FakeManager.Mode.PREOPEN_CUSTOM_SECURITY, blockingCause);
        CameraAttempt attempt = new CameraAttempt(context(manager), "0", result -> reports.incrementAndGet(), 1000);
        attemptReference.set(attempt);
        AttemptRunner runner = new AttemptRunner(attempt);
        runner.start();
        try {
            await(entered, "preflight diagnostic getter was not entered");
            check(atEntry.get(), "open_call_returned", true);
            check(atEntry.get(), "request_settled", true);
            await(runner.finished, "blocked diagnostic delayed preflight settlement");
            if (runner.failure != null) throw new AssertionError("attempt failed", runner.failure);
            awaitWorkerDone(manager);
            check(runner.result, "outcome", "security_exception");
            check(runner.result, "open_invoked", false);
            check(runner.result, "open_call_returned", true);
            check(runner.result, "request_settled", true);
            checkDiagnostic(runner.result, JSONObject.NULL, "not_available");
            if (manager.invoked.getCount() != 1) throw new AssertionError("preflight opened camera");

            for (int i = 0; i < 5; i++) {
                SecurityException later = new SecurityException("secret",
                        new ServiceSpecificException(1, "No permission to open camera")) {
                    @Override
                    public synchronized Throwable getCause() {
                        laterReads.incrementAndGet();
                        return super.getCause();
                    }
                };
                FakeManager next = new FakeManager(FakeManager.Mode.PREOPEN_CUSTOM_SECURITY, later);
                JSONObject result = new CameraAttempt(context(next), "0", null, 1000).run();
                awaitWorkerDone(next);
                check(result, "request_settled", true);
                checkDiagnostic(result, JSONObject.NULL, "not_available");
            }
            if (firstReads.get() != 1 || laterReads.get() != 0) {
                throw new AssertionError("more than one diagnostic entered while the slot was busy");
            }
            release.countDown();
            awaitDiagnosticDrain();
            checkDiagnostic(currentSnapshot(attempt), 1, "validation_text");
            if (reports.get() != 0) throw new AssertionError("diagnostic emitted an extra result");
            checkDiagnostic(runPreflightSecurity(securityWithCause(
                    new ServiceSpecificException(2, "No permission to open camera"))),
                    2, "initialization_text");
        } finally {
            release.countDown();
            runner.interrupt();
            runner.join(1000);
        }
    }

    private static void testAdmittedBlockingDiagnosticDoesNotDelaySettlement() throws Exception {
        awaitDiagnosticDrain();
        CountDownLatch entered = new CountDownLatch(1);
        CountDownLatch release = new CountDownLatch(1);
        AtomicReference<CameraAttempt> attemptReference = new AtomicReference<>();
        AtomicReference<JSONObject> atEntry = new AtomicReference<>();
        ServiceSpecificException blockingMessage = new ServiceSpecificException(1,
                "cannot open camera without camera permission", () -> {
                    try {
                        atEntry.set(currentSnapshot(attemptReference.get()));
                    } catch (Exception error) {
                        throw new AssertionError("cannot inspect diagnostic entry", error);
                    }
                    entered.countDown();
                    awaitGate(release);
                });
        SecurityException blockingCause = securityWithCause(blockingMessage);
        FakeManager manager = new FakeManager(FakeManager.Mode.CUSTOM_SECURITY, blockingCause);
        AtomicReference<JSONObject> late = new AtomicReference<>();
        AtomicInteger reports = new AtomicInteger();
        CountDownLatch reported = new CountDownLatch(1);
        CameraAttempt attempt = new CameraAttempt(context(manager), "0", result -> {
            late.set(result);
            reports.incrementAndGet();
            reported.countDown();
        }, 1000);
        attemptReference.set(attempt);
        AttemptRunner runner = new AttemptRunner(attempt);
        runner.start();
        try {
            await(entered, "exact-class message getter was not entered");
            check(atEntry.get(), "open_call_returned", true);
            check(atEntry.get(), "request_settled", false);
            await(runner.finished, "blocked diagnostic delayed timeout");
            if (runner.failure != null) throw new AssertionError("attempt failed", runner.failure);
            awaitWorkerDone(manager);
            check(runner.result, "outcome", "timeout");
            check(runner.result, "call_exception", "security_exception");
            check(runner.result, "open_invoked", true);
            check(runner.result, "open_call_returned", true);
            check(runner.result, "request_settled", false);
            check(runner.result, "resource_state", "unconfirmed");
            checkDiagnostic(runner.result, JSONObject.NULL, "not_available");
            manager.callback.onError(manager.device, 4);
            await(reported, "blocked diagnostic delayed late callback settlement");
            check(late.get(), "on_closed", true);
            check(late.get(), "request_settled", true);
            checkDiagnostic(late.get(), JSONObject.NULL, "not_available");
            if (reports.get() != 1) throw new AssertionError("unexpected late result count");
            release.countDown();
            awaitDiagnosticDrain();
            checkDiagnostic(currentSnapshot(attempt), 1, "validation_text");
            checkDiagnostic(late.get(), JSONObject.NULL, "not_available");
            if (reports.get() != 1) throw new AssertionError("diagnostic emitted an extra result");
        } finally {
            release.countDown();
            runner.interrupt();
            runner.join(1000);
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
        awaitWorkerDone(preopen);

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
        checkDiagnostic(success, JSONObject.NULL, "not_available");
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
        awaitWorkerDone(denied);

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
        testServiceCauseDiagnostics();
        testPreopenBlockingDiagnosticAndSingleFlight();
        testAdmittedBlockingDiagnosticDoesNotDelaySettlement();
        System.out.println("CameraAttemptTest passed");
    }
}
