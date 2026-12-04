package im.majo.thanoxbridge.test.rootcamera20261202;

import android.content.Context;
import android.os.Build;
import android.os.Looper;
import android.os.Process;

import org.json.JSONObject;

import java.lang.reflect.Method;

/** Fixed-target entry point for an externally UID-switched app_process. */
public final class RootCameraProbe {
    private RootCameraProbe() {}

    public static void main(String[] args) {
        Context context = null;
        boolean cameraAttemptStarted = false;
        try {
            if (args.length != 2 || !args[0].matches("[a-z0-9-]{1,40}")
                    || !args[1].matches("[A-Za-z0-9._-]{1,80}")
                    || Build.VERSION.SDK_INT != 35 || Process.myUid() / 100000 != 0) {
                throw new IllegalArgumentException("invalid token, camera ID or environment");
            }
            if (Looper.getMainLooper() == null) Looper.prepareMainLooper();
            Class<?> activityThread = Class.forName("android.app.ActivityThread");
            Method systemMain = activityThread.getDeclaredMethod("systemMain");
            systemMain.setAccessible(true);
            Object thread = systemMain.invoke(null);
            Method getSystemContext = activityThread.getDeclaredMethod("getSystemContext");
            getSystemContext.setAccessible(true);
            Context systemContext = (Context) getSystemContext.invoke(thread);
            context = systemContext.createPackageContext(ProbeIdentity.TARGET, 0);
            JSONObject identity = ProbeIdentity.collect(context, "root_launched_uid_switched");
            identity.put("token", args[0]);
            identity.put("camera_attempt_started", false);
            if (!ProbeIdentity.TARGET.equals(context.getPackageName())
                    || identity.optInt("package_uid", -1) != Process.myUid()) {
                identity.put("outcome", "package_context_or_uid_mismatch");
                print("RESULT", identity);
                return;
            }
            ProbeIdentity.validateTarget(context);
            final String identitySnapshot = identity.toString();
            CameraAttempt attempt = new CameraAttempt(context, args[1], result -> {
                try {
                    JSONObject late = new JSONObject(identitySnapshot);
                    late.put("camera_attempt_started", true);
                    late.put("camera", result);
                    late.put("phase", "late_settlement");
                    print("LATE", late);
                } catch (Exception ignored) {
                    // Missing late output remains unresolved.
                }
            });
            cameraAttemptStarted = true;
            JSONObject camera = attempt.run();
            identity.put("camera_attempt_started", true);
            identity.put("camera", camera);
            identity.put("phase", "initial");
            print("RESULT", identity);
            if (!identity.getJSONObject("camera").getBoolean("request_settled")
                    && !attempt.awaitSettled(30)) {
                JSONObject unresolved = new JSONObject();
                unresolved.put("token", args[0]);
                unresolved.put("outcome", "still_unresolved");
                unresolved.put("camera_attempt_started", true);
                print("UNRESOLVED", unresolved);
            }
        } catch (Throwable error) {
            try {
                JSONObject failure = ProbeIdentity.collect(context, "root_launched_uid_switched");
                failure.put("token", args.length > 0 ? args[0] : "invalid");
                failure.put("outcome", "context_or_environment_error");
                failure.put("camera_attempt_started", cameraAttemptStarted);
                failure.put("error_class", error.getClass().getName());
                Throwable cause = error.getCause();
                if (cause != null) failure.put("cause_class", cause.getClass().getName());
                print("RESULT", failure);
            } catch (Throwable ignored) {
                System.out.println("RESULT {\"outcome\":\"unreportable_environment_error\"}");
            }
        }
    }

    private static void print(String prefix, JSONObject result) {
        System.out.println(prefix + " " + result);
        System.out.flush();
    }
}
