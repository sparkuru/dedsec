package im.majo.thanoxbridge.test.rootcamera20261202;

import android.content.Context;

import org.json.JSONObject;

final class ProbeIdentity {
    static final String TARGET = "im.majo.thanoxbridge.test.rootcamera20261202";
    static int packageUid = 10248;
    static boolean failCollect;

    static JSONObject collect(Context context, String arm) {
        if (failCollect) throw new IllegalStateException("identity failure");
        return new JSONObject().put("arm", arm).put("package_uid", packageUid);
    }

    static void validateTarget(Context context) {}
}
