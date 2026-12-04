package im.majo.thanoxbridge.test.rootcamera20261202;

import android.content.Context;

import org.json.JSONObject;

final class CameraAttempt {
    interface LateResult {
        void onLateResult(JSONObject result);
    }

    static String mode = "success";
    static boolean invoked;
    static LateResult deferred;
    private final LateResult late;

    CameraAttempt(Context context, String cameraId, LateResult late) {
        this.late = late;
    }

    JSONObject run() {
        invoked = true;
        if ("throw".equals(mode)) throw new IllegalStateException("attempt failure");
        if ("throw-unreportable".equals(mode)) {
            ProbeIdentity.failCollect = true;
            throw new IllegalStateException("attempt failure");
        }
        if ("late-after-throw".equals(mode)) {
            deferred = late;
            throw new IllegalStateException("attempt failure");
        }
        if ("late-before-result".equals(mode)) {
            late.onLateResult(new JSONObject().put("request_settled", true));
        }
        if ("late-after-unresolved".equals(mode)) deferred = late;
        return new JSONObject().put("request_settled", "success".equals(mode));
    }

    static void fireDeferred() {
        if (deferred != null) {
            LateResult callback = deferred;
            deferred = null;
            callback.onLateResult(new JSONObject().put("request_settled", true));
        }
    }

    boolean awaitSettled(long seconds) {
        if ("late".equals(mode) || "late-throw".equals(mode)) {
            late.onLateResult(new JSONObject().put("request_settled", true));
            if ("late-throw".equals(mode)) throw new IllegalStateException("wait failure");
            return true;
        }
        if ("late-before-result".equals(mode)) return true;
        return false;
    }
}
