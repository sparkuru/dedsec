package im.majo.thanoxbridge.test.rootcamera20261202;

import android.content.Context;
import android.hardware.camera2.CameraAccessException;
import android.hardware.camera2.CameraDevice;
import android.hardware.camera2.CameraManager;
import android.os.Handler;

import org.json.JSONObject;

import java.util.concurrent.CountDownLatch;
import java.util.concurrent.TimeUnit;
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
        enum Mode { OPENED, PREOPEN_DENIED, EXCEPTION, SECURITY_EXCEPTION, CALLBACK_THEN_EXCEPTION }
        final Mode mode;
        final CountDownLatch invoked = new CountDownLatch(1);
        final FakeDevice device = new FakeDevice();
        volatile CameraDevice.StateCallback callback;

        FakeManager(Mode mode) {
            this.mode = mode;
        }

        @Override
        public String[] getCameraIdList() {
            if (mode == Mode.PREOPEN_DENIED) throw new SecurityException("pre-open");
            return new String[] {"0"};
        }

        @Override
        public void openCamera(String id, CameraDevice.StateCallback state, Handler handler)
                throws CameraAccessException {
            callback = state;
            device.callback = state;
            invoked.countDown();
            if (mode == Mode.OPENED) {
                state.onOpened(device);
                return;
            }
            if (mode == Mode.SECURITY_EXCEPTION) throw new SecurityException("open denied");
            if (mode == Mode.CALLBACK_THEN_EXCEPTION) state.onError(device, 4);
            throw new CameraAccessException(4);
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
        System.out.println("CameraAttemptTest passed");
    }
}
