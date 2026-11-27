package im.majo.thanoxbridge.test.location20261127.probe;

import android.app.Activity;
import android.content.Intent;
import android.content.pm.ApplicationInfo;
import android.content.pm.PackageInfo;
import android.content.pm.PackageManager;
import android.content.pm.Signature;
import android.os.Build;
import android.os.Bundle;
import android.os.IBinder;
import android.os.Parcel;
import android.os.Process;
import android.util.Log;

import java.io.FileInputStream;
import java.io.InputStream;
import java.nio.charset.StandardCharsets;
import java.security.MessageDigest;
import java.util.Arrays;
import java.util.Collections;
import java.util.HashSet;
import java.util.Locale;
import java.util.Set;

/** Explicit, fixture-only location observations on the designated development board. */
public final class LocationProbeActivity extends Activity {
    private static final String PREFIX = "im.majo.thanoxbridge.test.location20261127.";
    private static final String CALLER = PREFIX + "probe";
    private static final String THANOX_PACKAGE = "github.tornaco.android.thanos";
    private static final String BOARD = "rk3568_firefly_aioj";
    private static final String COARSE = "android.permission.ACCESS_COARSE_LOCATION";
    private static final String FINE = "android.permission.ACCESS_FINE_LOCATION";
    private static final String BACKGROUND = "android.permission.ACCESS_BACKGROUND_LOCATION";
    private static final String ROOT = "github.tornaco.android.thanos.core.IThanos";
    private static final String PKG_MANAGER = "github.tornaco.android.thanos.core.pm.IPkgManager";
    private static final String OPS = "github.tornaco.android.thanos.core.ops.IOps";
    private static final String TAG = "ThanoxLocationProbe";
    private static final int USER_ID_RANGE = 100000;
    private static final Set<String> STATES = immutableSet(
            "DEFAULT", "NOT_SET", "DENY", "IGNORE", "ASK", "ALLOW_ALWAYS",
            "ALLOW_FOREGROUND_ONLY", "UNKNOWN");

    @Override
    public void onCreate(Bundle savedInstanceState) {
        super.onCreate(savedInstanceState);
        String token = "invalid";
        String target = "invalid";
        String mode = "invalid";
        String phase = "INPUT";
        String result = "ERROR_BEFORE_WRITE";
        String errorType = "none";
        String before = "unavailable";
        String after = "unavailable";
        String beforeHash = "unavailable";
        String afterHash = "unavailable";
        int callerUid = Process.myUid();
        int uid = -1;
        int op = -1;
        boolean writeAttempted = false;
        try {
            Intent intent = getIntent();
            String suppliedToken = intent.getStringExtra("token");
            String suppliedTarget = intent.getStringExtra("target");
            String suppliedMode = intent.getStringExtra("mode");
            String suppliedSigner = intent.getStringExtra("cert");
            String suppliedApkSha256 = intent.getStringExtra("apkSha256");
            String suppliedBaseline = intent.getStringExtra("baseline");
            int suppliedUid = intent.getIntExtra("uid", -1);
            int suppliedOp = intent.getIntExtra("op", -1);
            Fixture fixture = fixtureFor(suppliedTarget);
            boolean validToken = suppliedToken != null && suppliedToken.matches("[A-Za-z0-9_-]{1,32}");
            boolean validMode = modeAllowed(suppliedOp, suppliedMode);
            if (validToken) token = suppliedToken;
            if (fixture != null) target = fixture.packageName;
            if (validMode) {
                mode = suppliedMode;
                op = suppliedOp;
            }
            if (suppliedUid >= 10000 && suppliedUid < USER_ID_RANGE) uid = suppliedUid;
            if (!validToken || fixture == null || !validMode ||
                    suppliedSigner == null || !suppliedSigner.matches("[A-Fa-f0-9]{64}") ||
                    suppliedApkSha256 == null || !suppliedApkSha256.matches("[A-Fa-f0-9]{64}") ||
                    uid < 10000 || uid >= USER_ID_RANGE || uid != suppliedUid || uid == callerUid ||
                    callerUid < 10000 || callerUid >= USER_ID_RANGE ||
                    Build.VERSION.SDK_INT != 30 || !BOARD.equals(Build.PRODUCT) ||
                    !CALLER.equals(getPackageName())) {
                throw new IllegalArgumentException("invalid input or environment");
            }
            String signer = suppliedSigner.toLowerCase(Locale.ROOT);
            String apkSha256 = suppliedApkSha256.toLowerCase(Locale.ROOT);
            boolean readOnly = "READ".equals(mode);
            if (!readOnly && (!hasBooleanExtra(intent, "capBackground") ||
                    !hasBooleanExtra(intent, "capRuntime") || !hasBooleanExtra(intent, "capOneTime") ||
                    suppliedBaseline == null || !suppliedBaseline.matches("[A-Fa-f0-9]{64}"))) {
                throw new IllegalArgumentException("missing expected capabilities or baseline");
            }

            phase = "IDENTITY";
            requireSeparateSigner(signer);
            TargetIdentity identity = checkedTarget(fixture, uid, signer, apkSha256, null);
            checkThanoxPackage();
            phase = "SERVICE";
            IBinder root = rootService();
            IBinder manager = childBinder(root, 4, PKG_MANAGER);
            IBinder ops = childBinder(root, 31, OPS);

            phase = "BEFORE_READ";
            verifyTargetAndUid(fixture, uid, signer, identity, manager);
            Snapshot initial = snapshot(ops, fixture);
            verifyTargetAndUid(fixture, uid, signer, identity, manager);
            before = initial.toLog();
            beforeHash = initial.sha256(fixture, uid, signer, identity, callerUid);
            Log.i(TAG, prefix(token, callerUid, fixture.packageName, uid, op, mode)
                    + ";phase=BEFORE;snapshotSha256=" + beforeHash + ";" + before);

            phase = "BEFORE_MAPPING";
            initial.validateMappings();
            if (!readOnly) {
                phase = "PRE_WRITE";
                requireExplicitPermission(fixture, op);
                String baseline = suppliedBaseline.toLowerCase(Locale.ROOT);
                if (!baseline.equals(beforeHash)) throw new IllegalStateException("stale baseline");
                initial.validateForWrite(fixture, op, mode,
                        intent.getBooleanExtra("capBackground", false),
                        intent.getBooleanExtra("capRuntime", false),
                        intent.getBooleanExtra("capOneTime", false));
                verifyTargetAndUid(fixture, uid, signer, identity, manager);
                Snapshot current = snapshot(ops, fixture);
                verifyTargetAndUid(fixture, uid, signer, identity, manager);
                current.validateMappings();
                current.validateForWrite(fixture, op, mode,
                        intent.getBooleanExtra("capBackground", false),
                        intent.getBooleanExtra("capRuntime", false),
                        intent.getBooleanExtra("capOneTime", false));
                if (!initial.sameAs(current) ||
                        !baseline.equals(current.sha256(fixture, uid, signer, identity, callerUid))) {
                    throw new IllegalStateException("state changed before write");
                }
                verifyTargetAndUid(fixture, uid, signer, identity, manager);
                phase = "WRITE";
                writeAttempted = true;
                Log.i(TAG, prefix(token, callerUid, fixture.packageName, uid, op, mode)
                        + ";phase=WRITE_ATTEMPTED;result=UNCERTAIN_UNTIL_READBACK");
                setMode(ops, op, fixture.packageName, mode);
                phase = "AFTER_WRITE";
                verifyTargetAndUid(fixture, uid, signer, identity, manager);
            }

            phase = "AFTER_READ";
            Snapshot observed = snapshot(ops, fixture);
            verifyTargetAndUid(fixture, uid, signer, identity, manager);
            after = observed.toLog();
            afterHash = observed.sha256(fixture, uid, signer, identity, callerUid);
            Log.i(TAG, prefix(token, callerUid, fixture.packageName, uid, op, mode)
                    + ";phase=AFTER;snapshotSha256=" + afterHash + ";" + after);
            observed.validateMappings();
            if (readOnly) {
                result = observed.hasErrors() || initial.hasErrors() ? "READ_PARTIAL" : "READ_OK";
            } else {
                observed.validateEffectiveInformation(fixture);
                PermInfo observedInfo = observed.operations[op].info;
                if (observedInfo == null || "UNKNOWN".equals(observedInfo.state)) {
                    throw new IllegalStateException("post-write information unavailable");
                }
                result = mode.equals(observedInfo.state) ? "WRITE_READBACK_MATCH" : "WRITE_READBACK_DIFFERENT";
            }
        } catch (Throwable error) {
            result = writeAttempted ? "UNCERTAIN_AFTER_WRITE_ATTEMPT" : "ERROR_BEFORE_WRITE";
            errorType = error.getClass().getSimpleName();
        } finally {
            Log.i(TAG, prefix(token, callerUid, target, uid, op, mode)
                    + ";phase=" + phase + ";result=" + result + ";error=" + errorType
                    + ";beforeSha256=" + beforeHash + ";afterSha256=" + afterHash
                    + ";before=" + before + ";after=" + after);
            finish();
        }
    }

    private static Fixture fixtureFor(String name) {
        if ((PREFIX + "coarse").equals(name)) return new Fixture(name, immutableSet(COARSE));
        if ((PREFIX + "fine").equals(name)) {
            return new Fixture(name, immutableSet(FINE), immutableSet(COARSE, FINE));
        }
        if ((PREFIX + "foreground").equals(name)) return new Fixture(name, immutableSet(COARSE, FINE));
        if ((PREFIX + "background").equals(name)) return new Fixture(name, immutableSet(COARSE, FINE, BACKGROUND));
        return null;
    }

    private static Set<String> immutableSet(String... values) {
        return Collections.unmodifiableSet(new HashSet<>(Arrays.asList(values)));
    }

    private static boolean modeAllowed(int op, String mode) {
        return (op == 0 || op == 1) && ("READ".equals(mode) || "ALLOW_ALWAYS".equals(mode) ||
                "ALLOW_FOREGROUND_ONLY".equals(mode) || "ASK".equals(mode) ||
                "IGNORE".equals(mode) || "DENY".equals(mode));
    }

    private static boolean hasBooleanExtra(Intent intent, String name) {
        return intent.hasExtra(name) &&
                intent.getBooleanExtra(name, false) == intent.getBooleanExtra(name, true);
    }

    private static String operationName(int op) {
        if (op == 0) return "COARSE_LOCATION";
        if (op == 1) return "FINE_LOCATION";
        throw new IllegalArgumentException("invalid operation");
    }

    private static String operationPermission(int op) {
        if (op == 0) return COARSE;
        if (op == 1) return FINE;
        throw new IllegalArgumentException("invalid operation");
    }

    private static void requireExplicitPermission(Fixture fixture, int op) {
        if (!fixture.explicitPermissions.contains(operationPermission(op))) {
            throw new IllegalArgumentException("selected permission is not declared");
        }
    }

    private void checkThanoxPackage() throws Exception {
        PackageInfo info = getPackageManager().getPackageInfo(THANOX_PACKAGE, 0);
        if (!THANOX_PACKAGE.equals(info.packageName) || !"9.6-prc".equals(info.versionName) ||
                info.getLongVersionCode() != 3404474L) {
            throw new IllegalStateException("incompatible Thanox package metadata");
        }
    }

    private void requireSeparateSigner(String targetSigner) throws Exception {
        PackageInfo caller = getPackageManager().getPackageInfo(CALLER, PackageManager.GET_SIGNING_CERTIFICATES);
        ApplicationInfo app = caller.applicationInfo;
        if (!CALLER.equals(caller.packageName) || app == null || !CALLER.equals(app.packageName) ||
                app.uid != Process.myUid() || app.targetSdkVersion != 35 || caller.sharedUserId != null ||
                (app.flags & (ApplicationInfo.FLAG_SYSTEM | ApplicationInfo.FLAG_UPDATED_SYSTEM_APP)) != 0 ||
                targetSigner.equals(singleSignerDigest(caller))) {
            throw new IllegalStateException("probe and target must use different signers");
        }
    }

    private TargetIdentity checkedTarget(Fixture fixture, int uid, String signer, String expectedApkSha256,
            TargetIdentity previous) throws Exception {
        PackageInfo info = getPackageManager().getPackageInfo(
                fixture.packageName, PackageManager.GET_PERMISSIONS | PackageManager.GET_SIGNING_CERTIFICATES);
        ApplicationInfo app = info.applicationInfo;
        Set<String> effective = info.requestedPermissions == null ? Collections.emptySet() :
                new HashSet<>(Arrays.asList(info.requestedPermissions));
        if (app == null || !fixture.packageName.equals(info.packageName) ||
                !fixture.packageName.equals(app.packageName) || app.uid != uid ||
                app.uid / USER_ID_RANGE != 0 || app.targetSdkVersion != 35 ||
                (app.flags & (ApplicationInfo.FLAG_SYSTEM | ApplicationInfo.FLAG_UPDATED_SYSTEM_APP |
                        ApplicationInfo.FLAG_HAS_CODE)) != 0 || info.sharedUserId != null ||
                info.requestedPermissions == null || info.requestedPermissions.length != effective.size() ||
                !fixture.effectivePermissions.equals(effective) || !signer.equals(singleSignerDigest(info)) ||
                info.firstInstallTime <= 0 || info.lastUpdateTime < info.firstInstallTime ||
                info.getLongVersionCode() != 1L || app.sourceDir == null || app.sourceDir.isEmpty() ||
                (app.splitSourceDirs != null && app.splitSourceDirs.length != 0) ||
                (info.splitNames != null && info.splitNames.length != 0)) {
            throw new IllegalStateException("target identity mismatch");
        }
        String actualApkSha256 = fileSha256(app.sourceDir);
        if (!expectedApkSha256.equals(actualApkSha256)) {
            throw new IllegalStateException("target APK mismatch");
        }
        TargetIdentity current = new TargetIdentity(
                info.firstInstallTime, info.lastUpdateTime, info.getLongVersionCode(), app.sourceDir,
                actualApkSha256);
        if (previous != null && !previous.sameAs(current)) {
            throw new IllegalStateException("target installation changed");
        }
        return current;
    }

    private static String singleSignerDigest(PackageInfo info) throws Exception {
        Signature[] signers = info.signingInfo == null ? null : info.signingInfo.getApkContentsSigners();
        if (signers == null || signers.length != 1) throw new IllegalStateException("invalid signing identity");
        return hex(MessageDigest.getInstance("SHA-256").digest(signers[0].toByteArray()));
    }

    private static String fileSha256(String path) throws Exception {
        MessageDigest digest = MessageDigest.getInstance("SHA-256");
        try (InputStream input = new FileInputStream(path)) {
            byte[] buffer = new byte[16384];
            int length;
            while ((length = input.read(buffer)) != -1) digest.update(buffer, 0, length);
        }
        return hex(digest.digest());
    }

    private static String hex(byte[] bytes) {
        StringBuilder value = new StringBuilder();
        for (byte item : bytes) value.append(String.format(Locale.ROOT, "%02x", item & 0xff));
        return value.toString();
    }

    private void verifyTargetAndUid(Fixture fixture, int uid, String signer, TargetIdentity identity, IBinder manager)
            throws Exception {
        checkThanoxPackage();
        checkedTarget(fixture, uid, signer, identity.apkSha256, identity);
        if (thanoxUid(manager, fixture.packageName) != uid) throw new IllegalStateException("Thanox UID mismatch");
        checkedTarget(fixture, uid, signer, identity.apkSha256, identity);
    }

    private Snapshot snapshot(IBinder ops, Fixture fixture) throws Exception {
        OpObservation[] operations = new OpObservation[] {
                readOperation(ops, 0, fixture.packageName), readOperation(ops, 1, fixture.packageName),
        };
        int[] grants = new int[] {
                permissionState(COARSE, fixture.packageName), permissionState(FINE, fixture.packageName),
                permissionState(BACKGROUND, fixture.packageName),
        };
        return new Snapshot(operations, grants);
    }

    private OpObservation readOperation(IBinder ops, int op, String packageName) {
        String name = null;
        String permission = null;
        PermInfo info = null;
        String error = "none";
        try {
            name = readString(ops, OPS, 3, op);
        } catch (Exception failure) {
            error = appendError(error, "name", failure);
        }
        try {
            permission = readString(ops, OPS, 4, op);
        } catch (Exception failure) {
            error = appendError(error, "permission", failure);
        }
        try {
            info = readInfo(ops, op, packageName);
        } catch (Exception failure) {
            error = appendError(error, "info", failure);
        }
        return new OpObservation(name, permission, info, error);
    }

    private static String appendError(String previous, String field, Exception failure) {
        return ("none".equals(previous) ? "" : previous + ".") + field + "_" +
                failure.getClass().getSimpleName();
    }

    private int permissionState(String permission, String packageName) {
        int state = getPackageManager().checkPermission(permission, packageName);
        if (state != PackageManager.PERMISSION_GRANTED && state != PackageManager.PERMISSION_DENIED) {
            throw new IllegalStateException("invalid Android permission result");
        }
        return state;
    }

    private static String prefix(String token, int callerUid, String target, int uid, int op, String mode) {
        return "token=" + token + ";callerUid=" + callerUid + ";target=" + target + ";targetUid=" + uid
                + ";op=" + op + ";requested=" + mode;
    }

    private static String safeValue(String value) {
        return value != null && value.matches("[A-Za-z0-9_.:-]{1,128}") ? value : "unavailable";
    }

    private static IBinder rootService() throws Exception {
        Class<?> serviceManager = Class.forName("android.os.ServiceManager");
        IBinder root = (IBinder) serviceManager.getDeclaredMethod("getService", String.class)
                .invoke(null, "tv_input");
        if (root == null || !ROOT.equals(root.getInterfaceDescriptor()) ||
                !"9.6".equals(readString(root, ROOT, 19, null)) ||
                !"I am Thanox!!!".equals(readString(root, ROOT, 20, null))) {
            throw new IllegalStateException("incompatible Thanox service");
        }
        return root;
    }

    private static IBinder childBinder(IBinder root, int code, String expectedDescriptor) throws Exception {
        Parcel data = Parcel.obtain();
        Parcel reply = Parcel.obtain();
        try {
            data.writeInterfaceToken(ROOT);
            if (!root.transact(code, data, reply, 0)) throw new IllegalStateException("unsupported binder");
            reply.readException();
            IBinder child = reply.readStrongBinder();
            requireEnd(reply);
            if (child == null || !expectedDescriptor.equals(child.getInterfaceDescriptor())) {
                throw new IllegalStateException("incompatible interface");
            }
            return child;
        } finally {
            data.recycle();
            reply.recycle();
        }
    }

    private static String readString(IBinder binder, String descriptor, int code, Integer argument)
            throws Exception {
        Parcel data = Parcel.obtain();
        Parcel reply = Parcel.obtain();
        try {
            data.writeInterfaceToken(descriptor);
            if (argument != null) data.writeInt(argument);
            if (!binder.transact(code, data, reply, 0)) throw new IllegalStateException("unsupported string");
            reply.readException();
            String value = requiredString(reply);
            requireEnd(reply);
            return value;
        } finally {
            data.recycle();
            reply.recycle();
        }
    }

    private static int thanoxUid(IBinder manager, String target) throws Exception {
        Parcel data = Parcel.obtain();
        Parcel reply = Parcel.obtain();
        try {
            data.writeInterfaceToken(PKG_MANAGER);
            writeTarget(data, target);
            if (!manager.transact(2, data, reply, 0)) throw new IllegalStateException("unsupported UID");
            reply.readException();
            if (reply.dataAvail() != Integer.BYTES) throw new IllegalStateException("malformed UID");
            int uid = reply.readInt();
            requireEnd(reply);
            return uid;
        } finally {
            data.recycle();
            reply.recycle();
        }
    }

    private static PermInfo readInfo(IBinder ops, int op, String target) throws Exception {
        Parcel data = Parcel.obtain();
        Parcel reply = Parcel.obtain();
        try {
            data.writeInterfaceToken(OPS);
            data.writeInt(op);
            writeTarget(data, target);
            if (!ops.transact(2, data, reply, 0)) throw new IllegalStateException("unsupported info");
            reply.readException();
            int present = requiredInt(reply);
            if (present != 0 && present != 1) throw new IllegalStateException("invalid presence marker");
            PermInfo info = null;
            if (present == 1) {
                String state = requiredString(reply);
                if (!STATES.contains(state)) throw new IllegalStateException("invalid operation state");
                boolean background = requiredBoolean(reply);
                boolean runtime = requiredBoolean(reply);
                boolean oneTime = requiredBoolean(reply);
                requiredString(reply);
                info = new PermInfo(state, background, runtime, oneTime);
            }
            requireEnd(reply);
            return info;
        } finally {
            data.recycle();
            reply.recycle();
        }
    }

    private static void setMode(IBinder ops, int op, String target, String mode) throws Exception {
        Parcel data = Parcel.obtain();
        Parcel reply = Parcel.obtain();
        try {
            data.writeInterfaceToken(OPS);
            data.writeInt(op);
            writeTarget(data, target);
            data.writeString(mode);
            if (!ops.transact(1, data, reply, 0)) throw new IllegalStateException("unsupported write");
            reply.readException();
            requireEnd(reply);
        } finally {
            data.recycle();
            reply.recycle();
        }
    }

    private static void writeTarget(Parcel data, String target) {
        data.writeInt(1);
        data.writeString(target);
        data.writeInt(0);
    }

    private static int requiredInt(Parcel parcel) {
        if (parcel.dataAvail() < Integer.BYTES) throw new IllegalStateException("truncated integer");
        return parcel.readInt();
    }

    private static boolean requiredBoolean(Parcel parcel) {
        int value = requiredInt(parcel);
        if (value != 0 && value != 1) throw new IllegalStateException("invalid boolean");
        return value == 1;
    }

    private static String requiredString(Parcel parcel) {
        if (parcel.dataAvail() < Integer.BYTES) throw new IllegalStateException("truncated string");
        String value = parcel.readString();
        if (value == null) throw new IllegalStateException("null string");
        return value;
    }

    private static void requireEnd(Parcel parcel) {
        if (parcel.dataAvail() != 0) throw new IllegalStateException("unexpected trailing data");
    }

    private static final class Fixture {
        final String packageName;
        final Set<String> explicitPermissions;
        final Set<String> effectivePermissions;

        Fixture(String packageName, Set<String> permissions) {
            this(packageName, permissions, permissions);
        }

        Fixture(String packageName, Set<String> explicitPermissions, Set<String> effectivePermissions) {
            this.packageName = packageName;
            this.explicitPermissions = explicitPermissions;
            this.effectivePermissions = effectivePermissions;
        }
    }

    private static final class TargetIdentity {
        final long firstInstallTime;
        final long lastUpdateTime;
        final long versionCode;
        final String sourceDir;
        final String apkSha256;

        TargetIdentity(long firstInstallTime, long lastUpdateTime, long versionCode, String sourceDir,
                String apkSha256) {
            this.firstInstallTime = firstInstallTime;
            this.lastUpdateTime = lastUpdateTime;
            this.versionCode = versionCode;
            this.sourceDir = sourceDir;
            this.apkSha256 = apkSha256;
        }

        boolean sameAs(TargetIdentity other) {
            return firstInstallTime == other.firstInstallTime && lastUpdateTime == other.lastUpdateTime &&
                    versionCode == other.versionCode && sourceDir.equals(other.sourceDir) &&
                    apkSha256.equals(other.apkSha256);
        }
    }

    private static final class PermInfo {
        final String state;
        final boolean background;
        final boolean runtime;
        final boolean oneTime;

        PermInfo(String state, boolean background, boolean runtime, boolean oneTime) {
            this.state = state;
            this.background = background;
            this.runtime = runtime;
            this.oneTime = oneTime;
        }

        boolean sameAs(PermInfo other) {
            return other != null && state.equals(other.state) && background == other.background &&
                    runtime == other.runtime && oneTime == other.oneTime;
        }

        String toLog() {
            return state + ",bg:" + background + ",runtime:" + runtime + ",oneTime:" + oneTime;
        }
    }

    private static final class OpObservation {
        final String name;
        final String permission;
        final PermInfo info;
        final String error;

        OpObservation(String name, String permission, PermInfo info, String error) {
            this.name = name;
            this.permission = permission;
            this.info = info;
            this.error = error;
        }

        boolean sameAs(OpObservation other) {
            return sameString(name, other.name) && sameString(permission, other.permission) &&
                    error.equals(other.error) && (info == null ? other.info == null : info.sameAs(other.info));
        }

        String toLog() {
            return "name:" + safeValue(name) + ",permission:" + safeValue(permission) +
                    ",info:" + (info == null ? "null" : info.toLog()) + ",error:" + safeValue(error);
        }
    }

    private static boolean sameString(String left, String right) {
        return left == null ? right == null : left.equals(right);
    }

    private static final class Snapshot {
        final OpObservation[] operations;
        final int[] grants;

        Snapshot(OpObservation[] operations, int[] grants) {
            this.operations = operations;
            this.grants = grants;
        }

        boolean hasErrors() {
            return !"none".equals(operations[0].error) || !"none".equals(operations[1].error);
        }

        void validateMappings() {
            for (int code = 0; code < operations.length; code++) {
                OpObservation op = operations[code];
                if (!operationName(code).equals(op.name) || !operationPermission(code).equals(op.permission)) {
                    throw new IllegalStateException("unknown operation mapping");
                }
            }
        }

        void validateEffectiveInformation(Fixture fixture) {
            if (hasErrors()) throw new IllegalStateException("operation information unreadable");
            for (int code = 0; code < operations.length; code++) {
                if (fixture.effectivePermissions.contains(operationPermission(code)) && operations[code].info == null) {
                    throw new IllegalStateException("effective operation information unavailable");
                }
                if (operations[code].info != null && "UNKNOWN".equals(operations[code].info.state)) {
                    throw new IllegalStateException("unknown operation state");
                }
            }
        }

        void validateForWrite(Fixture fixture, int code, String mode,
                boolean expectedBackground, boolean expectedRuntime, boolean expectedOneTime) {
            validateEffectiveInformation(fixture);
            PermInfo info = operations[code].info;
            if (info == null || !info.runtime || "UNKNOWN".equals(info.state) ||
                    info.background != expectedBackground || info.runtime != expectedRuntime ||
                    info.oneTime != expectedOneTime ||
                    ("ALLOW_FOREGROUND_ONLY".equals(mode) && !info.background) ||
                    ("ASK".equals(mode) && !info.oneTime)) {
                throw new IllegalStateException("unsupported or changed operation capability");
            }
        }

        boolean sameAs(Snapshot other) {
            return Arrays.equals(grants, other.grants) && operations[0].sameAs(other.operations[0]) &&
                    operations[1].sameAs(other.operations[1]);
        }

        String sha256(Fixture fixture, int uid, String signer, TargetIdentity identity, int callerUid)
                throws Exception {
            StringBuilder canonical = new StringBuilder();
            appendCanonical(canonical, fixture.packageName);
            appendCanonical(canonical, "0");
            appendCanonical(canonical, Integer.toString(uid));
            appendCanonical(canonical, signer);
            appendCanonical(canonical, Long.toString(identity.firstInstallTime));
            appendCanonical(canonical, Long.toString(identity.lastUpdateTime));
            appendCanonical(canonical, Long.toString(identity.versionCode));
            appendCanonical(canonical, identity.sourceDir);
            appendCanonical(canonical, identity.apkSha256);
            appendCanonical(canonical, Integer.toString(callerUid));
            for (OpObservation operation : operations) {
                appendCanonical(canonical, operation.name);
                appendCanonical(canonical, operation.permission);
                appendCanonical(canonical, operation.error);
                PermInfo info = operation.info;
                appendCanonical(canonical, info == null ? null : info.state);
                if (info != null) {
                    appendCanonical(canonical, Boolean.toString(info.background));
                    appendCanonical(canonical, Boolean.toString(info.runtime));
                    appendCanonical(canonical, Boolean.toString(info.oneTime));
                }
            }
            for (int grant : grants) appendCanonical(canonical, Integer.toString(grant));
            return hex(MessageDigest.getInstance("SHA-256")
                    .digest(canonical.toString().getBytes(StandardCharsets.UTF_8)));
        }

        private static void appendCanonical(StringBuilder output, String value) {
            if (value == null) {
                output.append("-1:");
            } else {
                output.append(value.length()).append(':').append(value);
            }
        }

        String toLog() {
            return "op0={" + operations[0].toLog() + "},op1={" + operations[1].toLog() +
                    "},android={coarse:" + grants[0] + ",fine:" + grants[1] + ",background:" + grants[2] + "}";
        }
    }
}
