package im.majo.thanoxbridge.test.location20261127.canary;

import android.app.Activity;
import android.content.Intent;
import android.content.pm.PackageManager;
import android.os.Build;
import android.os.Bundle;
import android.os.Process;
import android.util.Log;

/** Checks whether an ordinary app can launch the protected fixture probe. */
public final class LocationCanaryActivity extends Activity {
    private static final String CALLER = "im.majo.thanoxbridge.test.location20261127.canary";
    private static final String PROBE = "im.majo.thanoxbridge.test.location20261127.probe";
    private static final String ACTIVITY = PROBE + ".LocationProbeActivity";
    private static final String TAG = "ThanoxLocationCanary";

    @Override
    public void onCreate(Bundle savedInstanceState) {
        super.onCreate(savedInstanceState);
        String token = "invalid";
        String result = "ERROR";
        String errorType = "none";
        try {
            String suppliedToken = getIntent().getStringExtra("token");
            int uid = Process.myUid();
            if (suppliedToken == null || !suppliedToken.matches("[A-Za-z0-9_-]{1,32}") ||
                    uid < 10000 || uid >= 100000 || Build.VERSION.SDK_INT != 30 ||
                    !"rk3568_firefly_aioj".equals(Build.PRODUCT) || !CALLER.equals(getPackageName())) {
                throw new IllegalArgumentException("invalid input or environment");
            }
            token = suppliedToken;
            if (checkSelfPermission("android.permission.DUMP") != PackageManager.PERMISSION_DENIED) {
                throw new IllegalStateException("canary holds DUMP");
            }
            Intent candidate = new Intent();
            candidate.setClassName(PROBE, ACTIVITY);
            try {
                startActivity(candidate);
                result = "ALLOWED";
            } catch (SecurityException denied) {
                result = "DENIED";
            }
        } catch (Throwable error) {
            errorType = error.getClass().getSimpleName();
        } finally {
            Log.i(TAG, "token=" + token + ";callerUid=" + Process.myUid() +
                    ";result=" + result + ";error=" + errorType);
            finish();
        }
    }
}
