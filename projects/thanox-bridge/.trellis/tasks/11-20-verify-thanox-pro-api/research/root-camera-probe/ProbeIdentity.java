package im.majo.thanoxbridge.test.rootcamera20261202;

import android.app.ActivityManager;
import android.content.Context;
import android.content.pm.ApplicationInfo;
import android.content.pm.PackageInfo;
import android.content.pm.PackageManager;
import android.os.Build;
import android.os.Process;

import org.json.JSONObject;

import java.io.BufferedReader;
import java.io.FileInputStream;
import java.io.InputStreamReader;
import java.lang.reflect.Method;
import java.nio.charset.StandardCharsets;

final class ProbeIdentity {
    static final String TARGET = "im.majo.thanoxbridge.test.rootcamera20261202";

    private ProbeIdentity() {}

    static void validateTarget(Context context) throws Exception {
        if (Build.VERSION.SDK_INT != 35 || Process.myUid() / 100000 != 0
                || !TARGET.equals(context.getPackageName())) {
            throw new IllegalStateException("wrong target, Android version or user");
        }
        PackageInfo info = context.getPackageManager().getPackageInfo(TARGET, 0);
        ApplicationInfo app = info.applicationInfo;
        if (app == null || app.uid != Process.myUid() || app.targetSdkVersion != 35
                || (app.flags & ApplicationInfo.FLAG_SYSTEM) != 0 || info.sharedUserId != null) {
            throw new IllegalStateException("unsupported target identity");
        }
    }

    static JSONObject collect(Context context, String arm) throws Exception {
        JSONObject result = new JSONObject();
        result.put("arm", arm);
        result.put("pid", Process.myPid());
        result.put("uid", Process.myUid());
        result.put("sdk", Build.VERSION.SDK_INT);
        result.put("process_cmdline", readOneLine("/proc/self/cmdline"));
        result.put("selinux_context", readOneLine("/proc/self/attr/current"));
        JSONObject status = new JSONObject();
        try (BufferedReader reader = new BufferedReader(new InputStreamReader(
                new FileInputStream("/proc/self/status"), StandardCharsets.UTF_8))) {
            String line;
            while ((line = reader.readLine()) != null) {
                int split = line.indexOf(':');
                if (split < 0) continue;
                String key = line.substring(0, split);
                if (key.equals("Name") || key.equals("Pid") || key.equals("PPid")
                        || key.equals("Uid") || key.equals("Gid") || key.equals("Groups")
                        || key.equals("CapInh") || key.equals("CapPrm") || key.equals("CapEff")
                        || key.equals("CapBnd") || key.equals("NoNewPrivs")
                        || key.equals("Seccomp")) {
                    status.put(key, line.substring(split + 1).trim());
                }
            }
        } catch (Exception error) {
            status.put("read_error", error.getClass().getName());
        }
        result.put("proc_status", status);
        ActivityManager.RunningAppProcessInfo importance =
                new ActivityManager.RunningAppProcessInfo();
        try {
            ActivityManager.getMyMemoryState(importance);
            result.put("importance_source", "ActivityManager.getMyMemoryState");
            result.put("importance_returned_pid", importance.pid);
            result.put("importance_returned_uid", importance.uid);
            if (ProcessImportance.isObserved(
                    importance.pid, importance.uid, Process.myPid(), Process.myUid())) {
                result.put("my_process_importance", importance.importance);
                result.put("importance_status", "returned_pid_uid_match");
            } else {
                // AOSP may leave the default FOREGROUND importance when the
                // calling PID has no ActivityManager process record.
                result.put("my_process_importance", JSONObject.NULL);
                result.put("importance_status", "unknown_pid_uid_not_returned");
            }
        } catch (Exception error) {
            result.put("my_process_importance", JSONObject.NULL);
            result.put("importance_status", "unknown_error");
            result.put("importance_error", error.getClass().getName());
        }
        result.put("binder_service_caller", "not_observed");
        result.put("stream_or_capture", "not_attempted");
        if (context == null) {
            result.put("package_context", JSONObject.NULL);
            return result;
        }
        result.put("package_context", context.getPackageName());
        result.put("target_sdk", context.getApplicationInfo().targetSdkVersion);
        result.put("attribution_tag", context.getAttributionTag() == null
                ? JSONObject.NULL : context.getAttributionTag());
        try {
            Method method = context.getClass().getMethod("getOpPackageName");
            Object value = method.invoke(context);
            result.put("context_op_package", value == null ? JSONObject.NULL : value);
        } catch (Exception error) {
            result.put("context_op_package", JSONObject.NULL);
            result.put("context_op_package_error", error.getClass().getName());
        }
        result.put("self_camera_permission", context.checkSelfPermission(
                "android.permission.CAMERA") == PackageManager.PERMISSION_GRANTED
                ? "granted" : "denied");
        try {
            PackageManager manager = context.getPackageManager();
            result.put("package_uid", manager.getPackageUid(TARGET, 0));
            result.put("package_camera_permission", manager.checkPermission(
                    "android.permission.CAMERA", TARGET) == PackageManager.PERMISSION_GRANTED
                    ? "granted" : "denied");
        } catch (Exception error) {
            result.put("package_lookup_error", error.getClass().getName());
        }
        return result;
    }

    private static String readOneLine(String path) {
        try (BufferedReader reader = new BufferedReader(new InputStreamReader(
                new FileInputStream(path), StandardCharsets.UTF_8))) {
            String value = reader.readLine();
            return value == null ? "unavailable" : value.replace('\0', ' ').trim();
        } catch (Exception error) {
            return "unavailable:" + error.getClass().getName();
        }
    }
}
