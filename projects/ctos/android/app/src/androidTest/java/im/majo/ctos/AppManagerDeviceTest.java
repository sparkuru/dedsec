package im.majo.ctos;

import static org.junit.Assert.assertArrayEquals;
import static org.junit.Assert.assertEquals;
import static org.junit.Assert.assertFalse;
import static org.junit.Assert.assertNotNull;
import static org.junit.Assert.assertNull;
import static org.junit.Assert.assertTrue;

import android.app.Activity;
import android.app.Instrumentation;
import android.content.Context;
import android.content.Intent;
import android.net.Uri;
import android.os.SystemClock;
import androidx.test.platform.app.InstrumentationRegistry;
import io.flutter.plugin.common.MethodCall;
import io.flutter.plugin.common.MethodChannel;
import java.io.File;
import java.nio.file.Files;
import java.security.MessageDigest;
import java.util.Collections;
import java.util.HashMap;
import java.util.HashSet;
import java.util.List;
import java.util.Map;
import java.util.Set;
import java.util.concurrent.CountDownLatch;
import java.util.concurrent.TimeUnit;
import org.junit.Test;

/** Real host-bridge checks: current-user inventory, untrusted URIs, fixed Root flow and cleanup. */
public final class AppManagerDeviceTest {
    private final Instrumentation instrumentation = InstrumentationRegistry.getInstrumentation();

    private static final class RecordingResult implements MethodChannel.Result {
        final CountDownLatch done = new CountDownLatch(1);
        volatile boolean success;
        volatile boolean notImplemented;
        volatile Object value;
        volatile String code, message;

        @Override public void success(Object result) {
            value = result;
            success = true;
            done.countDown();
        }

        @Override public void error(String errorCode, String errorMessage, Object details) {
            code = errorCode;
            message = errorMessage;
            done.countDown();
        }

        @Override public void notImplemented() {
            notImplemented = true;
            done.countDown();
        }

        RecordingResult await() throws Exception {
            assertTrue("Host did not answer the MethodChannel call", done.await(30, TimeUnit.SECONDS));
            return this;
        }
    }

    private static final class FakeRoot implements AppManagerBridge.RootAccess {
        volatile boolean authorized;
        volatile int calls;
        volatile int userId = -1;
        volatile long size = -1;
        volatile File file;

        @Override public boolean isAuthorized() { return authorized; }

        @Override public AppManagerBridge.RootCommandResult installApk(File apk, long length, int uid) {
            calls++;
            file = apk;
            size = length;
            userId = uid;
            return new AppManagerBridge.RootCommandResult(0, "Success\n", false);
        }
    }

    private RecordingResult invoke(AppManagerBridge bridge, String method, Object args) throws Exception {
        RecordingResult result = new RecordingResult();
        instrumentation.runOnMainSync(() -> assertTrue(bridge.handle(new MethodCall(method, args), result)));
        return result.await();
    }

    private AppManagerBridge startBridge(Activity activity, AppManagerBridge.RootAccess root) {
        AppManagerBridge[] holder = new AppManagerBridge[1];
        instrumentation.runOnMainSync(() -> { holder[0] = new AppManagerBridge(activity, null, root); });
        return holder[0];
    }

    private Activity startMain() {
        Context context = instrumentation.getTargetContext();
        return instrumentation.startActivitySync(new Intent(context, MainActivity.class)
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK | Intent.FLAG_ACTIVITY_CLEAR_TASK));
    }

    @Test(timeout = 45000) public void hostMethodsAreTypedAndRejectUntrustedUris() throws Exception {
        Context context = instrumentation.getTargetContext();
        Activity activity = startMain();
        FakeRoot root = new FakeRoot();
        AppManagerBridge bridge = startBridge(activity, root);
        try {
            RecordingResult list = invoke(bridge, "list", null);
            assertTrue(list.success);
            assertNull(list.code);
            assertTrue(list.value instanceof List);
            List<?> apps = (List<?>) list.value;
            Map<?, ?> own = null;
            Set<String> packages = new HashSet<>();
            for (Object row : apps) {
                assertTrue(row instanceof Map);
                Map<?, ?> app = (Map<?, ?>) row;
                assertTrue("Duplicate package", packages.add((String) app.get("package")));
                if (context.getPackageName().equals(app.get("package"))) own = app;
                assertTrue(app.get("versionCode") instanceof Long && ((Long) app.get("versionCode")) >= 0);
                assertTrue(app.get("uid") instanceof Integer && ((Integer) app.get("uid")) >= 0);
                assertTrue(app.get("system") instanceof Boolean);
                assertTrue(app.get("certs") instanceof List);
                assertTrue(app.get("permissions") instanceof List);
                assertTrue(app.get("granted") instanceof List);
            }
            assertNotNull("Current app must be listed for this user", own);
            assertFalse(((List<?>) own.get("certs")).isEmpty());

            Map<String, Object> detailArgs = new HashMap<>();
            detailArgs.put("package", context.getPackageName());
            RecordingResult detail = invoke(bridge, "detail", detailArgs);
            assertTrue(detail.success);
            Map<?, ?> detailMap = (Map<?, ?>) detail.value;
            assertEquals(context.getPackageName(), detailMap.get("package"));

            Map<String, Object> missingArgs = new HashMap<>();
            missingArgs.put("package", "com.example.ctos.missing" + Long.toHexString(System.nanoTime()));
            RecordingResult missing = invoke(bridge, "detail", missingArgs);
            assertFalse(missing.success);
            assertEquals("NOT_FOUND", missing.code);
            assertTrue(missing.message.contains("未安装") || missing.message.contains("不可见"));

            Map<String, Object> invalidArgs = new HashMap<>();
            invalidArgs.put("package", "../escape");
            RecordingResult invalid = invoke(bridge, "detail", invalidArgs);
            assertFalse(invalid.success);
            assertEquals("PARAMETERS", invalid.code);
            assertFalse(invalid.message.isEmpty());

            RecordingResult pending = invoke(bridge, "pending", null);
            assertTrue(pending.success);
            assertNull(pending.value);

            Map<String, Object> installArgs = new HashMap<>();
            installArgs.put("token", "00000000000000000000000000000000");
            installArgs.put("root", false);
            RecordingResult install = invoke(bridge, "install", installArgs);
            assertTrue(install.success);
            Map<?, ?> installResult = (Map<?, ?>) install.value;
            assertEquals(Boolean.FALSE, installResult.get("ok"));
            assertTrue(((String) installResult.get("code")).contains("TOKEN"));
            assertFalse(((String) installResult.get("message")).isEmpty());
            assertEquals(0, root.calls);

            Map<String, Object> discardArgs = new HashMap<>();
            discardArgs.put("token", "00000000000000000000000000000000");
            RecordingResult discard = invoke(bridge, "discard", discardArgs);
            assertTrue(discard.success);
            assertNull(discard.value);

            RecordingResult fileUri = new RecordingResult();
            instrumentation.runOnMainSync(() -> assertTrue(bridge.handleIntent(
                    new Intent(Intent.ACTION_VIEW, Uri.parse("file:///sdcard/fake.apk")), false)));
            RecordingResult untrusted = invoke(bridge, "pending", null);
            assertFalse(untrusted.success);
            assertEquals("UNSUPPORTED_URI", untrusted.code);
            assertTrue(untrusted.message.contains("content"));
            RecordingResult afterUntrusted = invoke(bridge, "pending", null);
            assertTrue(afterUntrusted.success);
            assertNull(afterUntrusted.value);

            RecordingResult wrongType = new RecordingResult();
            instrumentation.runOnMainSync(() -> assertTrue(bridge.handleIntent(
                    new Intent(Intent.ACTION_VIEW).setDataAndType(
                            Uri.parse("content://example.invalid/app.apk"), "application/zip"), false)));
            RecordingResult typeError = invoke(bridge, "pending", null);
            assertFalse(typeError.success);
            assertEquals("UNSUPPORTED_TYPE", typeError.code);
            assertEquals(0, root.calls);

            RecordingResult unknownMethod = invoke(bridge, "notARealMethod", null);
            assertTrue(unknownMethod.notImplemented);
        } finally {
            instrumentation.runOnMainSync(bridge::close);
            instrumentation.runOnMainSync(activity::finish);
        }
    }

    @Test(timeout = 45000) public void authorizedRootUsesOnlyTheOwnedSnapshotAndDiscardDeletesIt() throws Exception {
        Activity activity = startMain();
        FakeRoot root = new FakeRoot();
        AppManagerBridge bridge = startBridge(activity, root);
        File apk = null;
        try {
            // Drain the startup orphan cleanup before planting the exact test snapshot.
            RecordingResult list = invoke(bridge, "list", null);
            assertTrue(list.success);

            String token = "0123456789abcdef0123456789abcdef";
            File directory = new File(activity.getCacheDir(), "app-manager");
            assertTrue(directory.isDirectory() || directory.mkdirs());
            apk = new File(directory, token + ".apk").getCanonicalFile();
            byte[] bytes = new byte[] {1, 2, 3, 4};
            Files.write(apk.toPath(), bytes);
            AppManagerBridge.AppInfo candidate = new AppManagerBridge.AppInfo(
                    activity.getPackageName(), "ctOS", "1.0.0", 1L, android.os.Process.myUid(),
                    false, "本地 APK", Collections.singletonList("AA:BB"),
                    Collections.<String>emptyList(), Collections.<String>emptyList());
            byte[] digest = MessageDigest.getInstance("SHA-256").digest(bytes);
            AppManagerBridge.Snapshot snapshot = new AppManagerBridge.Snapshot(
                    token, apk, bytes.length, digest, SystemClock.elapsedRealtime(), candidate, null,
                    "新安装：签名有效（1 个签名证书）", true, true,
                    "兼容当前设备（最低 API 28，无原生 ABI 要求）", true, 28,
                    Collections.<String>emptyList());
            java.lang.reflect.Field field = AppManagerBridge.class.getDeclaredField("snapshot");
            field.setAccessible(true);
            instrumentation.runOnMainSync(() -> {
                try { field.set(bridge, snapshot); }
                catch (IllegalAccessException error) { throw new AssertionError(error); }
            });

            Map<String, Object> installArgs = new HashMap<>();
            installArgs.put("token", token);
            installArgs.put("root", true);
            root.authorized = false;
            RecordingResult denied = invoke(bridge, "install", installArgs);
            assertTrue(denied.success);
            Map<?, ?> deniedMap = (Map<?, ?>) denied.value;
            assertEquals(Boolean.FALSE, deniedMap.get("ok"));
            assertEquals("ROOT_REQUIRED", deniedMap.get("code"));
            assertEquals(0, root.calls);

            root.authorized = true;
            RecordingResult accepted = invoke(bridge, "install", installArgs);
            assertTrue(accepted.success);
            Map<?, ?> acceptedMap = (Map<?, ?>) accepted.value;
            assertEquals(Boolean.TRUE, acceptedMap.get("ok"));
            assertTrue(((String) acceptedMap.get("message")).contains("Root 安装成功"));
            assertEquals(1, root.calls);
            assertEquals(android.os.Process.myUid() / 100000, root.userId);
            assertEquals(bytes.length, root.size);
            assertEquals(apk.getCanonicalFile(), root.file.getCanonicalFile());

            Map<String, Object> discardArgs = new HashMap<>();
            discardArgs.put("token", token);
            RecordingResult discarded = invoke(bridge, "discard", discardArgs);
            assertTrue(discarded.success);
            assertNull(discarded.value);
            assertFalse("discard must remove the private snapshot", apk.exists());
            RecordingResult pending = invoke(bridge, "pending", null);
            assertTrue(pending.success);
            assertNull(pending.value);
        } finally {
            if (apk != null) apk.delete();
            instrumentation.runOnMainSync(bridge::close);
            instrumentation.runOnMainSync(activity::finish);
        }
    }

    @Test(timeout = 45000) public void parsesOwnApkIntoTheInstalledPreviewShape() throws Exception {
        Context context = instrumentation.getTargetContext();
        File source = new File(context.getApplicationInfo().sourceDir);
        assertTrue("Installed APK must be readable for the host parser", source.isFile());
        String token = "fedcba9876543210fedcba9876543210";
        byte[] digest = new byte[32];
        AppManagerBridge.Snapshot snapshot = AppManagerBridge.parseSnapshot(
                context, source, token, source.length(), digest);
        assertEquals(token, snapshot.token);
        assertEquals(context.getPackageName(), snapshot.candidate.packageName);
        assertFalse(snapshot.candidate.label.isEmpty());
        assertTrue(snapshot.candidate.versionCode >= 0);
        assertTrue(snapshot.candidate.uid >= 0);
        assertNotNull(snapshot.installed);
        assertEquals(context.getPackageName(), snapshot.installed.packageName);
        assertFalse(snapshot.candidate.certs.isEmpty());
        assertFalse(snapshot.installed.certs.isEmpty());
        assertTrue(snapshot.signatureValid);
        assertTrue(snapshot.signatureCompatible);
        assertTrue(snapshot.signature.contains("一致"));
        assertNotNull(snapshot.compatibility);
        assertTrue(snapshot.minSdk >= 1 && snapshot.minSdk <= android.os.Build.VERSION.SDK_INT);
        assertNotNull(snapshot.abis);
        assertEquals(source.length(), snapshot.size);
        assertArrayEquals(digest, snapshot.digest);

        File corrupt = new File(context.getCacheDir(), "app-manager-corrupt-test.apk");
        try {
            Files.write(corrupt.toPath(), new byte[] {0, 1, 2, 3, 4});
            try {
                AppManagerBridge.parseSnapshot(context, corrupt, token, 5, new byte[32]);
                org.junit.Assert.fail("Corrupt APK must be rejected");
            } catch (AppManagerBridge.Failure expected) {
                assertEquals("INVALID_APK", expected.code);
                assertTrue(expected.getMessage().contains("APK"));
            }
        } finally {
            corrupt.delete();
        }
    }
}
