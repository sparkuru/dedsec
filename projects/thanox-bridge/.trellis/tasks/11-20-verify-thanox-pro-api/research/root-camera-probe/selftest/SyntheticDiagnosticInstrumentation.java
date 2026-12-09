package im.majo.thanoxbridge.test.rootcamera20261202;

import android.app.Activity;
import android.app.Instrumentation;
import android.os.Build;
import android.os.Bundle;
import android.os.Parcel;
import android.os.Process;
import android.os.SystemClock;

import org.json.JSONObject;

import java.lang.reflect.Field;
import java.lang.reflect.Method;
import java.util.concurrent.atomic.AtomicBoolean;

/** Exercises only the diagnostic extractor with a fabricated Parcel exception. */
public final class SyntheticDiagnosticInstrumentation extends Instrumentation {
    private static final String PACKAGE = "im.majo.thanoxbridge.test.diagnosticselftest20261204";
    private static final String EXCEPTION_CLASS = "android.os.ServiceSpecificException";

    @Override
    public void onCreate(Bundle arguments) {
        super.onCreate(arguments);
        start();
    }

    @Override
    public void onStart() {
        Bundle output = new Bundle();
        int result = Activity.RESULT_CANCELED;
        try {
            output.putString("input", "synthetic_parcel_no_camera");
            output.putInt("sdk", Build.VERSION.SDK_INT);
            output.putInt("uid", Process.myUid());
            output.putInt("pid", Process.myPid());
            output.putString("package", getTargetContext().getPackageName());
            if (Build.VERSION.SDK_INT != 35 || Process.myUid() / 100000 != 0
                    || !PACKAGE.equals(getTargetContext().getPackageName())) {
                throw new IllegalStateException("unexpected environment");
            }
            RuntimeException cause = syntheticCause();
            output.putString("synthetic_cause_class", cause.getClass().getName());
            if (!EXCEPTION_CLASS.equals(cause.getClass().getName())) {
                throw new IllegalStateException("unexpected synthetic cause");
            }
            checkReflection(cause, output);
            collectSnapshot(cause, output);
            result = Activity.RESULT_OK;
        } catch (Throwable error) {
            output.putString("failure_class", error.getClass().getName());
        }
        finish(result, output);
    }

    private static RuntimeException syntheticCause() {
        Parcel parcel = Parcel.obtain();
        try {
            parcel.writeInt(-8);
            parcel.writeString("cannot open camera without camera permission");
            parcel.writeInt(0);
            parcel.writeInt(1);
            parcel.setDataPosition(0);
            try {
                parcel.readException();
            } catch (RuntimeException expected) {
                return expected;
            }
            throw new IllegalStateException("synthetic parcel did not throw");
        } finally {
            parcel.recycle();
        }
    }

    private static void checkReflection(RuntimeException cause, Bundle output) {
        try {
            Class<?> type = Class.forName(EXCEPTION_CLASS);
            Field code = type.getField("errorCode");
            output.putInt("direct_reflection_code", code.getInt(cause));
            output.putString("direct_reflection", "available");
        } catch (Throwable error) {
            output.putString("direct_reflection", "unavailable");
            output.putString("direct_reflection_error_class", error.getClass().getName());
        }
    }

    private void collectSnapshot(RuntimeException cause, Bundle output) throws Exception {
        CameraAttempt attempt = new CameraAttempt(getTargetContext(), null, null, 1000);
        Field slotField = CameraAttempt.class.getDeclaredField("DIAGNOSTIC_IN_FLIGHT");
        slotField.setAccessible(true);
        AtomicBoolean slot = (AtomicBoolean) slotField.get(null);
        Method start = CameraAttempt.class.getDeclaredMethod("startDiagnostic", SecurityException.class);
        start.setAccessible(true);
        start.invoke(attempt, new SecurityException("synthetic", cause));
        long deadline = SystemClock.elapsedRealtime() + 2000;
        while (slot.get() && SystemClock.elapsedRealtime() < deadline) SystemClock.sleep(10);
        if (slot.get()) {
            output.putString("diagnostic", "pending");
            return;
        }
        Field lockField = CameraAttempt.class.getDeclaredField("lock");
        lockField.setAccessible(true);
        Method snapshot = CameraAttempt.class.getDeclaredMethod("snapshotLocked", boolean.class);
        snapshot.setAccessible(true);
        JSONObject value;
        synchronized (lockField.get(attempt)) {
            value = (JSONObject) snapshot.invoke(attempt, false);
        }
        output.putString("diagnostic", "completed_or_skipped");
        if (value.isNull("service_specific_cause_code")) {
            output.putString("cause_code", "not_available");
        } else {
            output.putInt("cause_code", value.getInt("service_specific_cause_code"));
        }
        output.putString("marker", value.getString("service_specific_message_marker"));
    }
}
