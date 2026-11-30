package im.majo.thanoxbridge.test.direct20261130.probe;

import android.app.Activity;
import android.content.pm.ApplicationInfo;
import android.content.pm.PackageInfo;
import android.content.pm.PackageManager;
import android.content.pm.Signature;
import android.os.Bundle;
import android.os.Process;
import android.util.Log;

import java.security.MessageDigest;
import java.util.Arrays;
import java.util.HashSet;
import java.util.Map;
import java.util.Set;
import java.util.TreeMap;

/** Reads package metadata for the dedicated compatibility fixtures only. */
public final class PackageInfoProbeActivity extends Activity {
    private static final String TAG = "ThanoxPackageInfoProbe";
    private static final String CALLER = "im.majo.thanoxbridge.test.direct20261130.probe";
    private static final String PREFIX = "im.majo.thanoxbridge.test.direct20261130.";
    private static final String[] TARGETS = {
            PREFIX + "empty30", PREFIX + "roots30", PREFIX + "empty35", PREFIX + "roots35"
    };
    private static final int[] TARGET_SDKS = {30, 30, 35, 35};
    private static final int USER_ID_RANGE = 100000;
    private static final int FLAGS = PackageManager.GET_PERMISSIONS
            | PackageManager.GET_SIGNING_CERTIFICATES;

    @Override
    public void onCreate(Bundle state) {
        super.onCreate(state);
        String token = getIntent().getStringExtra("token");
        if (token == null || !token.matches("[A-Za-z0-9]{1,32}")) {
            Log.i(TAG, "token=invalid;event=finish;status=FAIL;error=InvalidToken");
            finish();
            return;
        }

        String stage = "caller";
        try {
            PackageManager manager = getPackageManager();
            int callerUid = Process.myUid();
            PackageInfo caller = manager.getPackageInfo(CALLER, FLAGS);
            require(CALLER.equals(getPackageName()) && CALLER.equals(caller.packageName));
            require(callerUid >= 10000 && callerUid < 20000);
            require(caller.applicationInfo != null && caller.applicationInfo.uid == callerUid);
            require(caller.applicationInfo.targetSdkVersion == 35 && caller.sharedUserId == null);
            require((caller.applicationInfo.flags
                    & (ApplicationInfo.FLAG_SYSTEM | ApplicationInfo.FLAG_UPDATED_SYSTEM_APP)) == 0);
            byte[] callerSigner = singleSigner(caller);
            Log.i(TAG, "token=" + token + ";event=begin;callerUid=" + callerUid
                    + ";callerUser=0;callerSignerSha256=" + sha256(callerSigner));

            Set<Integer> seenUids = new HashSet<>();
            seenUids.add(callerUid);
            for (int index = 0; index < TARGETS.length; index++) {
                stage = TARGETS[index];
                PackageInfo target = manager.getPackageInfo(TARGETS[index], FLAGS);
                require(TARGETS[index].equals(target.packageName));
                require(target.applicationInfo != null && target.sharedUserId == null);
                ApplicationInfo app = target.applicationInfo;
                require(TARGETS[index].equals(app.packageName));
                require(app.uid >= 10000 && app.uid < 20000 && app.uid / USER_ID_RANGE == 0
                        && seenUids.add(app.uid));
                require(app.targetSdkVersion == TARGET_SDKS[index]);
                require((app.flags & (ApplicationInfo.FLAG_SYSTEM | ApplicationInfo.FLAG_UPDATED_SYSTEM_APP
                        | ApplicationInfo.FLAG_HAS_CODE)) == 0);
                byte[] targetSigner = singleSigner(target);
                require(!Arrays.equals(callerSigner, targetSigner));
                logTarget(token, target, app, targetSigner);
            }

            stage = "absent";
            try {
                manager.getPackageInfo(PREFIX + "absent", FLAGS);
                throw new IllegalStateException();
            } catch (PackageManager.NameNotFoundException expected) {
                Log.i(TAG, "token=" + token + ";event=absent;outcome=NameNotFoundException");
            }
            Log.i(TAG, "token=" + token + ";event=finish;status=PASS;targetCount=" + TARGETS.length);
        } catch (Exception error) {
            Log.i(TAG, "token=" + token + ";event=finish;status=FAIL;error="
                    + error.getClass().getSimpleName() + ";stage=" + stage);
        } finally {
            finish();
        }
    }

    private static void logTarget(String token, PackageInfo target, ApplicationInfo app,
            byte[] targetSigner) throws Exception {
        String[] names = target.requestedPermissions;
        int[] flags = target.requestedPermissionsFlags;
        require(names != null || flags == null || flags.length == 0);
        require(names == null || names.length == 0 || flags != null);
        require(names == null || flags == null || flags.length == names.length);

        String requestedKind = names == null ? "null" : names.length == 0 ? "empty" : "present";
        String flagsKind = flags == null ? "null" : flags.length == 0 ? "empty" : "present";
        Map<String, Integer> permissions = new TreeMap<>();
        if (names != null) {
            for (int index = 0; index < names.length; index++) {
                String name = names[index];
                require(name != null && name.matches("[A-Za-z0-9_.]+"));
                require(!permissions.containsKey(name));
                permissions.put(name, flags[index]);
            }
        }
        StringBuilder entries = new StringBuilder();
        for (Map.Entry<String, Integer> entry : permissions.entrySet()) {
            if (entries.length() > 0) entries.append(',');
            entries.append(entry.getKey()).append(':').append(entry.getValue());
        }
        Log.i(TAG, "token=" + token + ";event=target;package=" + target.packageName
                + ";uid=" + app.uid + ";user=0;targetSdk=" + app.targetSdkVersion
                + ";targetSignerSha256=" + sha256(targetSigner) + ";signerDistinct=true"
                + ";requestedKind=" + requestedKind + ";flagsKind=" + flagsKind
                + ";permissionCount=" + permissions.size() + ";permissions=[" + entries + "]");
    }

    private static byte[] singleSigner(PackageInfo info) {
        require(info.signingInfo != null && !info.signingInfo.hasMultipleSigners());
        Signature[] signers = info.signingInfo.getApkContentsSigners();
        require(signers != null && signers.length == 1 && signers[0] != null);
        byte[] bytes = signers[0].toByteArray();
        require(bytes.length > 0);
        return bytes;
    }

    private static String sha256(byte[] value) throws Exception {
        byte[] digest = MessageDigest.getInstance("SHA-256").digest(value);
        char[] hex = "0123456789abcdef".toCharArray();
        StringBuilder result = new StringBuilder(digest.length * 2);
        for (byte valueByte : digest) {
            int unsigned = valueByte & 0xff;
            result.append(hex[unsigned >>> 4]).append(hex[unsigned & 0x0f]);
        }
        return result.toString();
    }

    private static void require(boolean condition) {
        if (!condition) throw new IllegalStateException();
    }
}
