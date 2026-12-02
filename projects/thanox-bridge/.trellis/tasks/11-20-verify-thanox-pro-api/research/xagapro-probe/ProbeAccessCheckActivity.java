package im.majo.thanoxbridge.test.xagapro20261202.accesscheck;

import android.app.Activity;
import android.content.ComponentName;
import android.content.Intent;
import android.content.pm.ActivityInfo;
import android.content.pm.PackageManager;
import android.os.Bundle;
import android.os.Process;
import android.util.Log;

/** Checks that a separate ordinary UID cannot launch the guarded probe. */
public final class ProbeAccessCheckActivity extends Activity {
    private static final String PROBE = "im.majo.thanoxbridge.test.xagapro20261202.probe";
    private static final String DUMP = "android.permission.DUMP";

    @Override
    public void onCreate(Bundle savedInstanceState) {
        super.onCreate(savedInstanceState);
        String result = "ERROR";
        try {
            ComponentName target = new ComponentName(PROBE, PROBE + ".PhoneProbeActivity");
            ActivityInfo info = getPackageManager().getActivityInfo(target, 0);
            if (!DUMP.equals(info.permission) || checkSelfPermission(DUMP) != PackageManager.PERMISSION_DENIED) {
                throw new IllegalStateException("unexpected component or caller permission");
            }
            try {
                startActivity(new Intent().setComponent(target));
                result = "UNEXPECTED_START";
            } catch (SecurityException expected) {
                result = "DENIED";
            }
        } catch (Exception error) {
            result = "ERROR_" + error.getClass().getSimpleName();
        } finally {
            Log.i("ThanoxProbeAccess", "callerUid=" + Process.myUid() + ";result=" + result);
            finish();
        }
    }
}
