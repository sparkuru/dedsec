package im.majo.ctos;

import static org.junit.Assert.assertArrayEquals;
import static org.junit.Assert.assertEquals;
import static org.junit.Assert.assertFalse;
import static org.junit.Assert.assertNotNull;
import static org.junit.Assert.assertNull;
import static org.junit.Assert.assertThrows;
import static org.junit.Assert.assertTrue;

import android.app.Activity;
import android.app.Instrumentation;
import android.app.UiAutomation;
import android.content.ActivityNotFoundException;
import android.content.ComponentName;
import android.content.ContentResolver;
import android.content.Context;
import android.content.Intent;
import android.content.IntentFilter;
import android.content.pm.ApplicationInfo;
import android.content.pm.PackageInfo;
import android.content.pm.PackageManager;
import android.content.pm.PermissionInfo;
import android.content.pm.ResolveInfo;
import android.net.Uri;
import android.os.Build;
import android.os.Bundle;
import android.os.ParcelFileDescriptor;
import android.os.SystemClock;
import android.provider.DocumentsContract;
import android.provider.Settings;
import androidx.test.platform.app.InstrumentationRegistry;
import io.flutter.plugin.common.MethodCall;
import io.flutter.plugin.common.MethodChannel;
import java.io.File;
import java.io.FileInputStream;
import java.io.IOException;
import java.io.InputStream;
import java.io.OutputStream;
import java.lang.reflect.Field;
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
import java.util.concurrent.atomic.AtomicBoolean;
import org.junit.Assume;
import org.junit.Test;

/** Real host-bridge checks: current-user inventory, scoped permission control and cleanup. */
public final class AppManagerDeviceTest {
    private final Instrumentation instrumentation = InstrumentationRegistry.getInstrumentation();
    private static final String PERMISSION_TEST_PACKAGE = "im.majo.ctos.test";
    private static final String CAMERA_PERMISSION = "android.permission.CAMERA";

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

    /** Test-only RootAccess adapter. Shell mutations are allowlisted to this test APK's CAMERA. */
    private static final class UiAutomationRootAccess implements AppManagerBridge.RootAccess {
        private final UiAutomation automation;
        private final int currentUserId;
        volatile boolean authorized;
        volatile int calls;

        UiAutomationRootAccess(UiAutomation automation, int currentUserId) {
            this.automation = automation;
            this.currentUserId = currentUserId;
        }

        @Override public boolean isAuthorized() { return authorized; }

        @Override public AppManagerBridge.RootCommandResult installApk(File apk, long length, int userId) {
            throw new UnsupportedOperationException("AppManagerDeviceTest does not install packages");
        }

        @Override public AppManagerBridge.RootCommandResult changePermission(String packageName,
                String permission, int userId, boolean grant) throws IOException {
            if (!authorized) throw new SecurityException("Test Root adapter is not enabled");
            if (!PERMISSION_TEST_PACKAGE.equals(packageName) || !CAMERA_PERMISSION.equals(permission)
                    || userId != currentUserId)
                throw new SecurityException("Test Root adapter target is outside the CAMERA fixture");
            String command = AppManagerPolicy.rootPermissionCommand(packageName, permission, userId, grant);
            calls++;
            StringBuilder output = new StringBuilder();
            try (InputStream input = new ParcelFileDescriptor.AutoCloseInputStream(
                    automation.executeShellCommand(command))) {
                byte[] buffer = new byte[512];
                int count;
                int kept = 0;
                while ((count = input.read(buffer)) != -1) {
                    int copy = Math.min(count, 4096 - kept);
                    if (copy > 0) {
                        output.append(new String(buffer, 0, copy, java.nio.charset.StandardCharsets.UTF_8));
                        kept += copy;
                    }
                }
            }
            // PackageManager readback in AppManagerBridge is the authoritative result check.
            String text = output.toString();
            return new AppManagerBridge.RootCommandResult(text.trim().isEmpty() ? 0 : 1, text, false);
        }
    }

    private UiAutomationRootAccess newRoot() {
        int currentUserId = instrumentation.getTargetContext().getApplicationInfo().uid / 100_000;
        return new UiAutomationRootAccess(instrumentation.getUiAutomation(), currentUserId);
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

    private Uri writeInstalledApkFixture(Context targetContext) throws Exception {
        Context fixtureContext = instrumentation.getContext();
        targetContext.startActivity(new Intent().setClassName(fixtureContext.getPackageName(),
                ExportFixtureGrantActivity.class.getName())
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK));
        ContentResolver resolver = targetContext.getContentResolver();
        Uri tree = DocumentsContract.buildTreeDocumentUri("im.majo.ctos.export.fixture", "root");
        long deadline = SystemClock.elapsedRealtime() + 5000;
        while (true) {
            try (android.database.Cursor cursor = resolver.query(
                    DocumentsContract.buildDocumentUriUsingTree(tree, "root"),
                    new String[] {DocumentsContract.Document.COLUMN_DOCUMENT_ID}, null, null, null)) {
                if (cursor == null || !cursor.moveToFirst())
                    throw new IOException("APK content fixture did not initialize");
                break;
            } catch (SecurityException waitingForGrant) {
                if (SystemClock.elapsedRealtime() >= deadline) throw waitingForGrant;
                SystemClock.sleep(50);
            }
        }

        Uri created = DocumentsContract.createDocument(resolver,
                DocumentsContract.buildDocumentUriUsingTree(tree, "root"), AppManagerPolicy.APK_MIME,
                "ctos-install-fixture-" + SystemClock.elapsedRealtime() + ".apk");
        assertNotNull("APK content fixture document was not created", created);
        Uri document = DocumentsContract.buildDocumentUriUsingTree(tree,
                DocumentsContract.getDocumentId(created));
        try (InputStream input = new FileInputStream(targetContext.getApplicationInfo().sourceDir);
                OutputStream output = resolver.openOutputStream(document, "w")) {
            if (output == null) throw new IOException("APK content fixture could not be opened for writing");
            byte[] buffer = new byte[64 * 1024];
            int count;
            while ((count = input.read(buffer)) != -1) output.write(buffer, 0, count);
        } catch (Exception | Error failure) {
            try {
                DocumentsContract.deleteDocument(resolver, document);
            } catch (Exception cleanupFailure) {
                failure.addSuppressed(cleanupFailure);
            }
            throw failure;
        }
        return document;
    }

    private static boolean hasSelfCandidate(Context context, Intent intent) {
        return !selfCandidates(context, intent).isEmpty();
    }

    private static Set<ComponentName> selfCandidates(Context context, Intent intent) {
        Set<ComponentName> result = new HashSet<>();
        List<ResolveInfo> candidates = context.getPackageManager().queryIntentActivities(
                intent, PackageManager.MATCH_DEFAULT_ONLY);
        for (ResolveInfo candidate : candidates) {
            if (candidate.activityInfo != null
                    && context.getPackageName().equals(candidate.activityInfo.packageName)) {
                result.add(new ComponentName(candidate.activityInfo.packageName, candidate.activityInfo.name));
            }
        }
        return result;
    }

    private static Set<ComponentName> systemCandidates(Context context, Intent intent) {
        Set<ComponentName> result = new HashSet<>();
        for (ResolveInfo candidate : context.getPackageManager().queryIntentActivities(
                intent, PackageManager.MATCH_DEFAULT_ONLY)) {
            if (candidate.activityInfo == null || candidate.activityInfo.applicationInfo == null) continue;
            int flags = candidate.activityInfo.applicationInfo.flags;
            if ((flags & (ApplicationInfo.FLAG_SYSTEM | ApplicationInfo.FLAG_UPDATED_SYSTEM_APP)) != 0)
                result.add(new ComponentName(candidate.activityInfo.packageName, candidate.activityInfo.name));
        }
        return result;
    }

    private static boolean hasLauncher(Context context) {
        Intent launcher = new Intent(Intent.ACTION_MAIN).addCategory(Intent.CATEGORY_LAUNCHER)
                .setPackage(context.getPackageName());
        for (ResolveInfo candidate : context.getPackageManager().queryIntentActivities(launcher, 0)) {
            if (candidate.activityInfo != null && context.getPackageName().equals(candidate.activityInfo.packageName)
                    && MainActivity.class.getName().equals(candidate.activityInfo.name)) return true;
        }
        return false;
    }

    private static int fixtureReads(ContentResolver resolver, Uri fixture) {
        Bundle count = resolver.call(fixture, "readCount", null, null);
        assertNotNull(count);
        return count.getInt("reads");
    }

    private static AppManagerBridge activityBridge(Activity activity) throws Exception {
        Field field = MainActivity.class.getDeclaredField("appManager");
        field.setAccessible(true);
        AppManagerBridge bridge = (AppManagerBridge) field.get(activity);
        assertNotNull(bridge);
        return bridge;
    }

    private void assertNoImport(AppManagerBridge bridge) throws Exception {
        RecordingResult pending = invoke(bridge, "pending", null);
        assertTrue(pending.success);
        assertNull(pending.value);
        RecordingResult progress = invoke(bridge, "importProgress", null);
        assertTrue(progress.success);
        assertNull(progress.value);
    }

    @Test(timeout = 45000) public void apkHandlerProbeReturnsIndependentTypedStatusWithoutOpeningProvider() throws Exception {
        Context context = instrumentation.getTargetContext();
        Activity activity = startMain();
        AppManagerBridge bridge = startBridge(activity, newRoot());
        Instrumentation.ActivityMonitor detailsMonitor = null;
        Instrumentation.ActivityMonitor manageMonitor = null;
        Instrumentation.ActivityMonitor applicationsMonitor = null;
        try {
            Intent probe = AppManagerBridge.apkHandlerProbeIntent(Intent.ACTION_VIEW);
            assertEquals(Intent.ACTION_VIEW, probe.getAction());
            assertEquals("content", probe.getData().getScheme());
            assertEquals("im.majo.ctos.probe", probe.getData().getAuthority());
            assertEquals("/test.apk", probe.getData().getPath());
            assertEquals(AppManagerPolicy.APK_MIME, probe.getType());

            Intent install = AppManagerBridge.apkHandlerProbeIntent(Intent.ACTION_INSTALL_PACKAGE);
            assertEquals(Intent.ACTION_INSTALL_PACKAGE, install.getAction());
            assertEquals(probe.getData(), install.getData());
            assertEquals(probe.getType(), install.getType());

            RecordingResult statusResult = invoke(bridge, "apkHandlerStatus", null);
            assertTrue(statusResult.success);
            Map<?, ?> status = (Map<?, ?>) statusResult.value;
            assertTrue(java.util.Arrays.asList("self", "other", "chooser", "unknown")
                    .contains(status.get("state")));
            assertTrue(status.get("candidate") == null || status.get("candidate") instanceof Boolean);
            assertTrue(status.get("canInstall") == null || status.get("canInstall") instanceof Boolean);
            assertTrue(status.get("label") == null || status.get("label") instanceof String);
            assertTrue(status.get("installRequest") instanceof Map);
            Map<?, ?> request = (Map<?, ?>) status.get("installRequest");
            assertTrue(java.util.Arrays.asList("self", "other", "chooser", "unknown")
                    .contains(request.get("state")));
            assertTrue(request.get("candidate") == null || request.get("candidate") instanceof Boolean);
            assertTrue(request.get("label") == null || request.get("label") instanceof String);
            assertFalse(request.containsKey("canInstall"));
            assertTrue(status.get("enabled") instanceof Boolean);
            assertTrue(status.get("enhancementSupported") instanceof Boolean);
            assertTrue(status.get("enhancementCleanupOnly") instanceof Boolean);

            Intent ownSettings = AppManagerBridge.apkHandlerSettingsIntent(context.getPackageName());
            assertEquals(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, ownSettings.getAction());
            assertEquals("package", ownSettings.getData().getScheme());
            assertEquals(context.getPackageName(), ownSettings.getData().getSchemeSpecificPart());
            Intent fallbackSettings = AppManagerBridge.apkHandlerSettingsIntent(null);
            assertEquals(Settings.ACTION_MANAGE_APPLICATIONS_SETTINGS, fallbackSettings.getAction());

            Instrumentation.ActivityResult intercepted =
                    new Instrumentation.ActivityResult(Activity.RESULT_CANCELED, null);
            detailsMonitor = instrumentation.addMonitor(
                    new IntentFilter(Settings.ACTION_APPLICATION_DETAILS_SETTINGS), intercepted, true);
            manageMonitor = instrumentation.addMonitor(
                    new IntentFilter(Settings.ACTION_MANAGE_APPLICATIONS_SETTINGS), intercepted, true);
            applicationsMonitor = instrumentation.addMonitor(
                    new IntentFilter(Settings.ACTION_APPLICATION_SETTINGS), intercepted, true);
            RecordingResult openResult = invoke(bridge, "openApkHandlerSettings", null);
            assertTrue(openResult.success);
            assertEquals(Boolean.TRUE, openResult.value);
            assertTrue(detailsMonitor.getHits() + manageMonitor.getHits() + applicationsMonitor.getHits() > 0);
        } finally {
            if (detailsMonitor != null) instrumentation.removeMonitor(detailsMonitor);
            if (manageMonitor != null) instrumentation.removeMonitor(manageMonitor);
            if (applicationsMonitor != null) instrumentation.removeMonitor(applicationsMonitor);
            instrumentation.runOnMainSync(bridge::close);
            instrumentation.runOnMainSync(activity::finish);
        }
    }

    @Test public void apkEnhancementCleanupOnlyPolicyDoesNotInvokeRoot() {
        for (String operation : new String[] {"inspect", "enable", "restore", "restoreLegacy"}) {
            assertTrue(AppManagerBridge.enhancementOperationAllowed(operation, true, false));
            assertFalse(AppManagerBridge.enhancementOperationAllowed(operation, false, false));
        }
        assertTrue(AppManagerBridge.enhancementOperationAllowed("inspect", false, true));
        assertTrue(AppManagerBridge.enhancementOperationAllowed("restore", false, true));
        assertTrue(AppManagerBridge.enhancementOperationAllowed("restoreLegacy", false, true));
        assertFalse(AppManagerBridge.enhancementOperationAllowed("enable", false, true));
        assertFalse(AppManagerBridge.enhancementOperationAllowed("unexpected", true, true));
    }

    @Test public void apkEnhancementRequiresItsOwnRootExecutionContext() {
        ToolExecutionContext enhancement = ToolExecutionContext.declare(
                "apps.apkEnhancement", ToolExecutionContext.Requirement.ROOT);
        enhancement.requireRootApkEnhancement();
        assertThrows(IllegalArgumentException.class, () -> ToolExecutionContext.declare(
                "apps.apkEnhancement", ToolExecutionContext.Requirement.APP));
        ToolExecutionContext[] otherOperations = {
                ToolExecutionContext.declare("hftp", ToolExecutionContext.Requirement.APP),
                ToolExecutionContext.declare("hftp.networkRelay", ToolExecutionContext.Requirement.ROOT),
                ToolExecutionContext.declare("apps.install", ToolExecutionContext.Requirement.ROOT),
                ToolExecutionContext.declare("apps.permission", ToolExecutionContext.Requirement.ROOT)
        };
        for (ToolExecutionContext other : otherOperations)
            assertThrows(IllegalArgumentException.class, other::requireRootApkEnhancement);
        assertThrows(IllegalArgumentException.class, enhancement::requireRootRelay);
        assertThrows(IllegalArgumentException.class, enhancement::requireRootInstall);
        assertThrows(IllegalArgumentException.class, enhancement::requireRootPermission);
    }

    @Test(timeout = 120000) public void apkReceiverSwitchPreservesLauncherPickerAndSystemFallback() throws Exception {
        Context context = instrumentation.getTargetContext();
        PackageManager manager = context.getPackageManager();
        ComponentName receiver = new ComponentName(context.getPackageName(),
                context.getPackageName() + ".ApkReceiver");
        int originalState = manager.getComponentEnabledSetting(receiver);
        Uri fixture = Uri.parse("content://im.majo.ctos.apkswitch.fixture/fixture.apk");
        Intent view = new Intent(Intent.ACTION_VIEW).setDataAndType(fixture, AppManagerPolicy.APK_MIME);
        Intent install = new Intent(Intent.ACTION_INSTALL_PACKAGE)
                .setDataAndType(fixture, AppManagerPolicy.APK_MIME);
        Activity activity = startMain();
        AppManagerBridge bridge = activityBridge(activity);
        Instrumentation.ActivityMonitor pickerMonitor = null;
        try {
            manager.setComponentEnabledSetting(receiver, PackageManager.COMPONENT_ENABLED_STATE_DEFAULT,
                    PackageManager.DONT_KILL_APP);
            assertTrue(hasLauncher(context));
            assertEquals("VIEW must resolve only to ApkReceiver", Collections.singleton(receiver),
                    selfCandidates(context, view));
            assertEquals("INSTALL_PACKAGE must resolve only to ApkReceiver", Collections.singleton(receiver),
                    selfCandidates(context, install));
            Set<ComponentName> viewSystem = systemCandidates(context, view);
            Set<ComponentName> installSystem = systemCandidates(context, install);
            assertFalse("The system must offer a VIEW fallback", viewSystem.isEmpty());
            assertFalse("The system must offer an INSTALL_PACKAGE fallback", installSystem.isEmpty());

            RecordingResult invalidSwitch = invoke(bridge, "setApkReceiverEnabled",
                    Collections.singletonMap("enabled", "false"));
            assertFalse(invalidSwitch.success);
            assertEquals("PARAMETERS", invalidSwitch.code);
            RecordingResult invalidEnhancement = invoke(bridge, "apkEnhancement",
                    Collections.singletonMap("operation", "unexpected"));
            assertFalse(invalidEnhancement.success);
            assertEquals("PARAMETERS", invalidEnhancement.code);
            Map<?, ?> initialStatus = (Map<?, ?>) invoke(bridge, "apkHandlerStatus", null).value;
            assertEquals(Boolean.TRUE, initialStatus.get("enabled"));
            assertEquals(Boolean.TRUE, ((Map<?, ?>) initialStatus.get("installRequest")).get("candidate"));
            assertTrue(initialStatus.get("enhancementSupported") instanceof Boolean);
            assertTrue(initialStatus.get("enhancementCleanupOnly") instanceof Boolean);
            if (!"PLR110".equalsIgnoreCase(Build.MODEL)
                    && Boolean.FALSE.equals(initialStatus.get("enhancementSupported"))
                    && Boolean.FALSE.equals(initialStatus.get("enhancementCleanupOnly"))) {
                RecordingResult unsupported = invoke(bridge, "apkEnhancement",
                        Collections.singletonMap("operation", "inspect"));
                assertTrue(unsupported.success);
                assertEquals("unsupported", unsupported.value);
            }

            int readsBeforeControl = fixtureReads(context.getContentResolver(), fixture);
            instrumentation.runOnMainSync(() -> assertTrue(bridge.handleIntent(new Intent(view), false)));
            RecordingResult control = invoke(bridge, "pending", null);
            assertTrue(control.success);
            assertTrue(control.value instanceof Map);
            assertTrue("Enabled import must read the fixture",
                    fixtureReads(context.getContentResolver(), fixture) > readsBeforeControl);
            assertTrue(invoke(bridge, "discard", Collections.singletonMap(
                    "token", ((Map<?, ?>) control.value).get("token"))).success);

            RecordingResult disabled = invoke(bridge, "setApkReceiverEnabled",
                    Collections.singletonMap("enabled", false));
            assertTrue(disabled.success);
            assertEquals(Boolean.FALSE, disabled.value);
            assertEquals(PackageManager.COMPONENT_ENABLED_STATE_DISABLED,
                    manager.getComponentEnabledSetting(receiver));
            Map<?, ?> disabledStatus = (Map<?, ?>) invoke(bridge, "apkHandlerStatus", null).value;
            assertEquals(Boolean.FALSE, disabledStatus.get("enabled"));
            assertEquals(Boolean.FALSE, disabledStatus.get("candidate"));
            assertEquals(Boolean.FALSE, ((Map<?, ?>) disabledStatus.get("installRequest")).get("candidate"));
            assertFalse(hasSelfCandidate(context, view));
            assertFalse(hasSelfCandidate(context, install));
            viewSystem.retainAll(systemCandidates(context, view));
            installSystem.retainAll(systemCandidates(context, install));
            assertFalse("A system VIEW candidate must remain", viewSystem.isEmpty());
            assertFalse("A system INSTALL_PACKAGE candidate must remain", installSystem.isEmpty());
            assertTrue("Launcher must remain available", hasLauncher(context));
            Intent launch = manager.getLaunchIntentForPackage(context.getPackageName());
            assertNotNull(launch);
            instrumentation.runOnMainSync(() -> activity.startActivity(launch.addFlags(
                    Intent.FLAG_ACTIVITY_CLEAR_TOP | Intent.FLAG_ACTIVITY_SINGLE_TOP)));
            instrumentation.waitForIdleSync();
            assertFalse(activity.isFinishing());

            assertNoImport(bridge);
            int disabledReads = fixtureReads(context.getContentResolver(), fixture);
            for (Intent probe : new Intent[] {view, install}) {
                Intent directMain = new Intent(probe).setClass(context, MainActivity.class)
                        .addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP | Intent.FLAG_ACTIVITY_CLEAR_TOP);
                instrumentation.runOnMainSync(() -> assertTrue(bridge.handleIntent(new Intent(directMain), true)));
                assertNoImport(bridge);
                instrumentation.runOnMainSync(() -> activity.startActivity(directMain));
                instrumentation.waitForIdleSync();
                instrumentation.runOnMainSync(() -> {
                    assertEquals(fixture, activity.getIntent().getData());
                    assertNull(activity.getIntent().getAction());
                });
                assertNoImport(bridge);
                assertEquals("Disabled explicit requests must not read their provider", disabledReads,
                        fixtureReads(context.getContentResolver(), fixture));

                Intent directAlias = new Intent(probe).setComponent(receiver)
                        .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK);
                try {
                    context.startActivity(directAlias);
                    throw new AssertionError("Disabled alias accepted an explicit request");
                } catch (ActivityNotFoundException | SecurityException expected) {
                    // Android rejects the disabled component before any import starts.
                }
            }

            IntentFilter pickerFilter = new IntentFilter(Intent.ACTION_OPEN_DOCUMENT);
            pickerFilter.addCategory(Intent.CATEGORY_OPENABLE);
            pickerFilter.addDataType(AppManagerPolicy.APK_MIME);
            pickerMonitor = instrumentation.addMonitor(pickerFilter,
                    new Instrumentation.ActivityResult(Activity.RESULT_CANCELED, null), true);
            RecordingResult picked = new RecordingResult();
            instrumentation.runOnMainSync(() -> {
                assertTrue(bridge.handle(new MethodCall("pick", null), picked));
                assertTrue(bridge.onActivityResult(85, Activity.RESULT_OK,
                        new Intent().setDataAndType(fixture, AppManagerPolicy.APK_MIME)));
            });
            picked.await();
            assertTrue("The internal picker must still import", picked.success);
            assertTrue(picked.value instanceof Map);
            assertTrue(fixtureReads(context.getContentResolver(), fixture) > disabledReads);
            assertTrue(invoke(bridge, "discard", Collections.singletonMap(
                    "token", ((Map<?, ?>) picked.value).get("token"))).success);

            RecordingResult enabled = invoke(bridge, "setApkReceiverEnabled",
                    Collections.singletonMap("enabled", true));
            assertTrue(enabled.success);
            assertEquals(Boolean.TRUE, enabled.value);
            assertEquals(PackageManager.COMPONENT_ENABLED_STATE_ENABLED,
                    manager.getComponentEnabledSetting(receiver));
            Map<?, ?> restored = (Map<?, ?>) invoke(bridge, "apkHandlerStatus", null).value;
            assertEquals(Boolean.TRUE, restored.get("enabled"));
            assertEquals(Boolean.TRUE, restored.get("candidate"));
            assertEquals(Boolean.TRUE, ((Map<?, ?>) restored.get("installRequest")).get("candidate"));
            assertEquals(Collections.singleton(receiver), selfCandidates(context, view));
            assertEquals(Collections.singleton(receiver), selfCandidates(context, install));
            assertTrue(hasLauncher(context));
        } finally {
            try {
                manager.setComponentEnabledSetting(receiver, originalState,
                        PackageManager.DONT_KILL_APP);
                assertEquals(originalState, manager.getComponentEnabledSetting(receiver));
            } finally {
                if (pickerMonitor != null) instrumentation.removeMonitor(pickerMonitor);
                instrumentation.runOnMainSync(activity::finish);
            }
        }
    }

    @Test public void installPermissionSettingsFallbackStaysOnThisAppsPackage() {
        Context context = instrumentation.getTargetContext();
        Intent[] attempted = new Intent[2];
        int[] calls = {0};
        boolean opened = AppManagerBridge.launchInstallPermissionSettings(context, intent -> {
            int index = calls[0]++;
            attempted[index] = new Intent(intent);
            return index == 1;
        });

        assertTrue(opened);
        assertEquals(2, calls[0]);
        assertEquals(Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES, attempted[0].getAction());
        assertEquals("package", attempted[0].getData().getScheme());
        assertEquals(context.getPackageName(), attempted[0].getData().getSchemeSpecificPart());
        assertEquals(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, attempted[1].getAction());
        assertEquals("package", attempted[1].getData().getScheme());
        assertEquals(context.getPackageName(), attempted[1].getData().getSchemeSpecificPart());
    }

    @Test(timeout = 90000) public void installPackageIntentUsesApkPreviewAndRejectsOtherInputs() throws Exception {
        Context context = instrumentation.getTargetContext();
        Activity activity = startMain();
        AppManagerBridge bridge = startBridge(activity, newRoot());
        Uri fixture = null;
        try {
            fixture = writeInstalledApkFixture(context);
            Intent installCandidate = new Intent(Intent.ACTION_INSTALL_PACKAGE)
                    .setDataAndType(fixture, AppManagerPolicy.APK_MIME);
            Intent viewCandidate = new Intent(Intent.ACTION_VIEW)
                    .setDataAndType(fixture, AppManagerPolicy.APK_MIME);
            assertTrue("Standard install request must list ctOS as a default candidate",
                    hasSelfCandidate(context, installCandidate));
            assertTrue("Existing VIEW request must remain a default candidate",
                    hasSelfCandidate(context, viewCandidate));
            assertFalse("A different MIME type must not list ctOS",
                    hasSelfCandidate(context, new Intent(Intent.ACTION_INSTALL_PACKAGE)
                            .setDataAndType(fixture, "application/zip")));
            assertFalse("A file URI must not list ctOS",
                    hasSelfCandidate(context, new Intent(Intent.ACTION_INSTALL_PACKAGE)
                            .setDataAndType(Uri.parse("file:///sdcard/fake.apk"), AppManagerPolicy.APK_MIME)));
            assertFalse("A raw path must not list ctOS",
                    hasSelfCandidate(context, new Intent(Intent.ACTION_INSTALL_PACKAGE)
                            .setDataAndType(Uri.parse("/data/local/tmp/fake.apk"), AppManagerPolicy.APK_MIME)));
            assertFalse("A package URI must not list ctOS",
                    hasSelfCandidate(context, new Intent(Intent.ACTION_INSTALL_PACKAGE)
                            .setDataAndType(Uri.parse("package:com.example.app"), AppManagerPolicy.APK_MIME)));

            installCandidate.addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION);
            installCandidate.putExtra("android.intent.extra.INSTALLER_PACKAGE_NAME", "com.example.caller");
            installCandidate.putExtra("android.intent.extra.NOT_UNKNOWN_SOURCE", true);
            installCandidate.putExtra("android.intent.extra.AUTO_INSTALL", true);
            instrumentation.runOnMainSync(() -> assertTrue(bridge.handleIntent(installCandidate, false)));
            RecordingResult previewResult = invoke(bridge, "pending", null);
            assertTrue(previewResult.success);
            assertTrue(previewResult.value instanceof Map);
            Map<?, ?> preview = (Map<?, ?>) previewResult.value;
            assertEquals(context.getPackageName(), preview.get("package"));
            assertEquals(new File(context.getApplicationInfo().sourceDir).length(),
                    ((Number) preview.get("size")).longValue());
            assertEquals(Boolean.TRUE, preview.get("signatureValid"));
            assertTrue(preview.get("token") instanceof String);
            RecordingResult discarded = invoke(bridge, "discard",
                    Collections.singletonMap("token", preview.get("token")));
            assertTrue(discarded.success);
            assertNull(discarded.value);

            instrumentation.runOnMainSync(() -> assertTrue(bridge.handleIntent(
                    new Intent(Intent.ACTION_INSTALL_PACKAGE).setDataAndType(
                            Uri.parse("content://example.invalid/app.apk"), "application/zip"), true)));
            RecordingResult wrongType = invoke(bridge, "pending", null);
            assertFalse(wrongType.success);
            assertEquals("UNSUPPORTED_TYPE", wrongType.code);

            instrumentation.runOnMainSync(() -> assertTrue(bridge.handleIntent(
                    new Intent(Intent.ACTION_VIEW).setDataAndType(
                            Uri.parse("file:///sdcard/fake.apk"), AppManagerPolicy.APK_MIME), true)));
            RecordingResult fileUri = invoke(bridge, "pending", null);
            assertFalse(fileUri.success);
            assertEquals("UNSUPPORTED_URI", fileUri.code);

            instrumentation.runOnMainSync(() -> assertTrue(bridge.handleIntent(
                    new Intent(Intent.ACTION_INSTALL_PACKAGE).setDataAndType(
                            Uri.parse("/data/local/tmp/fake.apk"), AppManagerPolicy.APK_MIME), false)));
            RecordingResult pathUri = invoke(bridge, "pending", null);
            assertFalse(pathUri.success);
            assertEquals("UNSUPPORTED_URI", pathUri.code);

            instrumentation.runOnMainSync(() -> assertTrue(bridge.handleIntent(
                    new Intent(Intent.ACTION_INSTALL_PACKAGE).setDataAndType(
                            Uri.parse("package:com.example.app"), AppManagerPolicy.APK_MIME), false)));
            RecordingResult packageUri = invoke(bridge, "pending", null);
            assertFalse(packageUri.success);
            assertEquals("UNSUPPORTED_URI", packageUri.code);
        } finally {
            try {
                instrumentation.runOnMainSync(bridge::close);
            } finally {
                try {
                    if (fixture != null) {
                        assertTrue("Owned APK content fixture must be deleted",
                                DocumentsContract.deleteDocument(context.getContentResolver(), fixture));
                    }
                } finally {
                    instrumentation.runOnMainSync(activity::finish);
                }
            }
        }
    }

    @Test public void installPermissionSettingsReturnsFalseWhenBothOwnPagesFail() {
        Context context = instrumentation.getTargetContext();
        int[] calls = {0};
        boolean opened = AppManagerBridge.launchInstallPermissionSettings(context, intent -> {
            assertEquals(context.getPackageName(), intent.getData().getSchemeSpecificPart());
            calls[0]++;
            return false;
        });

        assertFalse(opened);
        assertEquals(2, calls[0]);
    }

    @Test(timeout = 45000) public void openInstallPermissionSettingsIsNoArgAndReturnsLaunchStatus() throws Exception {
        Activity activity = startMain();
        AppManagerBridge bridge = startBridge(activity, newRoot());
        Instrumentation.ActivityMonitor unknownSourcesMonitor = null;
        Instrumentation.ActivityMonitor detailsMonitor = null;
        try {
            RecordingResult invalid = invoke(bridge, "openInstallPermissionSettings",
                    Collections.singletonMap("package", "com.android.settings"));
            assertFalse(invalid.success);
            assertEquals("PARAMETERS", invalid.code);

            Instrumentation.ActivityResult intercepted =
                    new Instrumentation.ActivityResult(Activity.RESULT_CANCELED, null);
            IntentFilter unknownSourcesFilter =
                    new IntentFilter(Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES);
            unknownSourcesFilter.addDataScheme("package");
            unknownSourcesMonitor = instrumentation.addMonitor(
                    unknownSourcesFilter, intercepted, true);
            IntentFilter detailsFilter =
                    new IntentFilter(Settings.ACTION_APPLICATION_DETAILS_SETTINGS);
            detailsFilter.addDataScheme("package");
            detailsMonitor = instrumentation.addMonitor(
                    detailsFilter, intercepted, true);
            RecordingResult opened = invoke(bridge, "openInstallPermissionSettings", null);
            assertTrue(opened.success);
            assertEquals(Boolean.TRUE, opened.value);
            assertEquals(1, unknownSourcesMonitor.getHits());
            assertEquals(0, detailsMonitor.getHits());
        } finally {
            if (unknownSourcesMonitor != null) instrumentation.removeMonitor(unknownSourcesMonitor);
            if (detailsMonitor != null) instrumentation.removeMonitor(detailsMonitor);
            instrumentation.runOnMainSync(bridge::close);
            instrumentation.runOnMainSync(activity::finish);
        }
    }

    @Test(timeout = 45000) public void hostMethodsAreTypedAndRejectUntrustedUris() throws Exception {
        Context context = instrumentation.getTargetContext();
        Activity activity = startMain();
        UiAutomationRootAccess root = newRoot();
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
            RecordingResult progress = invoke(bridge, "importProgress", null);
            assertTrue(progress.success);
            assertNull(progress.value);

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

    @Test(timeout = 45000) public void permissionRowsReturnTypedCurrentUserPackageMetadata() throws Exception {
        Context context = instrumentation.getTargetContext();
        Activity activity = startMain();
        UiAutomationRootAccess root = newRoot();
        AppManagerBridge bridge = startBridge(activity, root);
        try {
            int currentUserId = context.getApplicationInfo().uid / 100_000;
            RecordingResult result = invoke(bridge, "permissionRows", null);
            assertTrue(result.success);
            assertNull(result.code);
            assertTrue(result.value instanceof List);

            Set<String> uniqueRows = new HashSet<>();
            boolean foundOwnInternet = false;
            for (Object value : (List<?>) result.value) {
                assertTrue(value instanceof Map);
                Map<?, ?> row = (Map<?, ?>) value;
                assertTrue(row.get("package") instanceof String);
                assertTrue(row.get("label") instanceof String);
                assertTrue(row.get("permission") instanceof String);
                assertTrue(row.get("title") instanceof String);
                assertFalse(((String) row.get("title")).isEmpty());
                assertTrue(java.util.Arrays.asList("runtime", "appop", "special", "other", "unknown")
                        .contains(row.get("kind")));
                assertTrue(row.get("granted") == null || row.get("granted") instanceof Boolean);
                assertTrue(row.containsKey("blockedReason"));
                assertTrue(row.get("blockedReason") == null || row.get("blockedReason") instanceof String);
                assertTrue(row.get("system") instanceof Boolean);
                assertTrue(row.get("uid") instanceof Integer);
                assertTrue(row.get("userId") instanceof Integer);
                assertTrue(row.get("versionCode") instanceof Long);
                assertTrue(row.get("lastUpdateTime") instanceof Long);
                int uid = (Integer) row.get("uid");
                int userId = (Integer) row.get("userId");
                assertTrue(uid >= 0);
                assertEquals(currentUserId, userId);
                assertEquals(uid / 100_000, userId);
                String packageName = (String) row.get("package");
                String permission = (String) row.get("permission");
                assertTrue("Duplicate package permission", uniqueRows.add(packageName + ":" + permission));
                if (context.getPackageName().equals(packageName)
                        && "android.permission.INTERNET".equals(permission)) {
                    foundOwnInternet = true;
                    assertTrue("ctOS's own permissions must be read-only",
                            row.get("blockedReason") instanceof String
                                    && !((String) row.get("blockedReason")).isEmpty());
                }
            }
            assertTrue("The current app's declared permission must be visible", foundOwnInternet);
            assertEquals(0, root.calls);

            RecordingResult invalidArguments = invoke(bridge, "permissionRows",
                    Collections.singletonMap("package", context.getPackageName()));
            assertFalse(invalidArguments.success);
            assertEquals("PARAMETERS", invalidArguments.code);

            instrumentation.runOnMainSync(bridge::close);
            RecordingResult unavailable = invoke(bridge, "permissionRows", null);
            assertFalse(unavailable.success);
            assertEquals("UNAVAILABLE", unavailable.code);
        } finally {
            instrumentation.runOnMainSync(bridge::close);
            instrumentation.runOnMainSync(activity::finish);
        }
    }

    @SuppressWarnings("deprecation")
    @Test(timeout = 90000) public void cameraPermissionChangeOnlyTouchesTheTemporaryTestPackageAndRestoresIt()
            throws Exception {
        Context targetContext = instrumentation.getTargetContext();
        Context testContext = instrumentation.getContext();
        Activity activity = startMain();
        UiAutomationRootAccess root = newRoot();
        AppManagerBridge bridge = startBridge(activity, root);
        PackageManager manager = targetContext.getPackageManager();
        boolean fixtureReady = false;
        boolean mutationStarted = false;
        boolean originalGranted = false;
        Map<?, ?> fixtureRow = null;
        try {
            String testPackage = testContext.getPackageName();
            Assume.assumeTrue("Permission fixture must be the dedicated test APK",
                    PERMISSION_TEST_PACKAGE.equals(testPackage));

            PackageInfo info;
            try {
                info = manager.getPackageInfo(testPackage, PackageManager.GET_PERMISSIONS);
            } catch (PackageManager.NameNotFoundException missing) {
                Assume.assumeNoException(missing);
                return;
            }
            Assume.assumeTrue(info.applicationInfo != null);
            Assume.assumeTrue((info.applicationInfo.flags
                    & (android.content.pm.ApplicationInfo.FLAG_SYSTEM
                            | android.content.pm.ApplicationInfo.FLAG_UPDATED_SYSTEM_APP)) == 0);
            Assume.assumeTrue(info.applicationInfo.targetSdkVersion >= 23);
            Assume.assumeTrue(info.applicationInfo.uid / 100_000
                    == targetContext.getApplicationInfo().uid / 100_000);
            Assume.assumeTrue(info.sharedUserId == null || info.sharedUserId.isEmpty());
            String[] uidPackages = manager.getPackagesForUid(info.applicationInfo.uid);
            Assume.assumeTrue(uidPackages != null && uidPackages.length == 1
                    && testPackage.equals(uidPackages[0]));
            boolean cameraDeclared = false;
            if (info.requestedPermissions != null) {
                for (String permission : info.requestedPermissions)
                    if (CAMERA_PERMISSION.equals(permission)) cameraDeclared = true;
            }
            Assume.assumeTrue(cameraDeclared);
            PermissionInfo cameraInfo;
            try {
                cameraInfo = manager.getPermissionInfo(CAMERA_PERMISSION, 0);
            } catch (PackageManager.NameNotFoundException missing) {
                Assume.assumeNoException(missing);
                return;
            }
            Assume.assumeTrue((cameraInfo.protectionLevel & PermissionInfo.PROTECTION_MASK_BASE)
                    == PermissionInfo.PROTECTION_DANGEROUS);

            root.authorized = true;
            fixtureRow = findPermissionRow(bridge, testPackage, CAMERA_PERMISSION);
            Assume.assumeTrue("Dedicated CAMERA permission row must be visible", fixtureRow != null);
            Assume.assumeTrue(fixtureRow.containsKey("blockedReason"));
            Object blockedReason = fixtureRow.get("blockedReason");
            Assume.assumeTrue(blockedReason == null
                    || (blockedReason instanceof String && ((String) blockedReason).isEmpty()));
            Assume.assumeTrue(fixtureRow.get("granted") instanceof Boolean);
            originalGranted = manager.checkPermission(CAMERA_PERMISSION, testPackage)
                    == PackageManager.PERMISSION_GRANTED;
            Assume.assumeTrue(originalGranted == (Boolean) fixtureRow.get("granted"));
            fixtureReady = true;

            Map<String, Object> extraArgument = permissionChangeArgs(fixtureRow, originalGranted,
                    !originalGranted);
            extraArgument.put("shell", "pm install");
            RecordingResult extraArgumentResult = invoke(bridge, "changePermission", extraArgument);
            assertFalse(extraArgumentResult.success);
            assertEquals("PARAMETERS", extraArgumentResult.code);
            Map<String, Object> unsafePermission = permissionChangeArgs(fixtureRow, originalGranted,
                    !originalGranted);
            unsafePermission.put("permission", CAMERA_PERMISSION + ";pm install");
            RecordingResult unsafePermissionResult = invoke(bridge, "changePermission", unsafePermission);
            assertFalse(unsafePermissionResult.success);
            assertEquals("PARAMETERS", unsafePermissionResult.code);
            assertEquals("Invalid arguments must not reach the UiAutomation shell", 0, root.calls);

            Map<String, Object> stale = permissionChangeArgs(fixtureRow, originalGranted, !originalGranted);
            stale.put("versionCode", ((Number) fixtureRow.get("versionCode")).longValue() + 1L);
            Map<?, ?> staleResult = permissionChangeResult(invoke(bridge, "changePermission", stale));
            assertEquals(Boolean.FALSE, staleResult.get("ok"));
            assertEquals("STALE_TARGET", staleResult.get("code"));
            assertEquals("Stale identity must not reach the UiAutomation shell", 0, root.calls);

            Map<String, Object> wrongUser = permissionChangeArgs(fixtureRow, originalGranted, !originalGranted);
            wrongUser.put("userId", ((Integer) fixtureRow.get("userId")) + 1);
            Map<?, ?> wrongUserResult = permissionChangeResult(
                    invoke(bridge, "changePermission", wrongUser));
            assertEquals(Boolean.FALSE, wrongUserResult.get("ok"));
            assertEquals("WRONG_USER", wrongUserResult.get("code"));
            assertEquals("Non-current user must not reach the UiAutomation shell", 0, root.calls);

            mutationStarted = true;
            Map<?, ?> granted = permissionChangeResult(invoke(bridge, "changePermission",
                    permissionChangeArgs(fixtureRow, originalGranted, true)));
            assertEquals(Boolean.TRUE, granted.get("ok"));
            assertEquals(Boolean.TRUE, granted.get("granted"));
            assertEquals(Boolean.TRUE, findPermissionRow(bridge, testPackage, CAMERA_PERMISSION).get("granted"));

            Map<?, ?> revoked = permissionChangeResult(invoke(bridge, "changePermission",
                    permissionChangeArgs(fixtureRow, true, false)));
            assertEquals(Boolean.TRUE, revoked.get("ok"));
            assertEquals(Boolean.FALSE, revoked.get("granted"));
            assertEquals(Boolean.FALSE, findPermissionRow(bridge, testPackage, CAMERA_PERMISSION).get("granted"));

            if (originalGranted) {
                Map<?, ?> restored = permissionChangeResult(invoke(bridge, "changePermission",
                        permissionChangeArgs(fixtureRow, false, true)));
                assertEquals(Boolean.TRUE, restored.get("ok"));
                assertEquals(Boolean.TRUE, restored.get("granted"));
            }
            assertEquals(originalGranted, manager.checkPermission(CAMERA_PERMISSION, testPackage)
                    == PackageManager.PERMISSION_GRANTED);
            assertTrue("At least one fixture permission operation should use UiAutomation", root.calls > 0);
        } finally {
            try {
                if (fixtureReady && mutationStarted) {
                    boolean currentGranted = manager.checkPermission(CAMERA_PERMISSION,
                            PERMISSION_TEST_PACKAGE) == PackageManager.PERMISSION_GRANTED;
                    if (currentGranted != originalGranted) {
                        Map<?, ?> restored = permissionChangeResult(invoke(bridge, "changePermission",
                                permissionChangeArgs(fixtureRow, currentGranted, originalGranted)));
                        assertEquals(Boolean.TRUE, restored.get("ok"));
                    }
                    assertEquals("Only the dedicated test package may be changed and its initial state restored",
                            originalGranted, manager.checkPermission(CAMERA_PERMISSION,
                                    PERMISSION_TEST_PACKAGE) == PackageManager.PERMISSION_GRANTED);
                }
            } finally {
                instrumentation.runOnMainSync(bridge::close);
                instrumentation.runOnMainSync(activity::finish);
            }
        }
    }

    private Map<?, ?> findPermissionRow(AppManagerBridge bridge, String packageName, String permission)
            throws Exception {
        RecordingResult rowsResult = invoke(bridge, "permissionRows", null);
        assertTrue(rowsResult.success);
        assertTrue(rowsResult.value instanceof List);
        for (Object value : (List<?>) rowsResult.value) {
            if (!(value instanceof Map)) continue;
            Map<?, ?> row = (Map<?, ?>) value;
            if (packageName.equals(row.get("package")) && permission.equals(row.get("permission")))
                return row;
        }
        return null;
    }

    private static Map<String, Object> permissionChangeArgs(Map<?, ?> row, boolean expectedGranted,
            boolean grant) {
        Map<String, Object> args = new HashMap<>();
        args.put("package", row.get("package"));
        args.put("permission", row.get("permission"));
        args.put("uid", row.get("uid"));
        args.put("userId", row.get("userId"));
        args.put("versionCode", row.get("versionCode"));
        args.put("lastUpdateTime", row.get("lastUpdateTime"));
        args.put("expectedGranted", expectedGranted);
        args.put("grant", grant);
        return args;
    }

    private static Map<?, ?> permissionChangeResult(RecordingResult result) {
        assertTrue(result.success);
        assertTrue(result.value instanceof Map);
        return (Map<?, ?>) result.value;
    }

    @Test(timeout = 45000) public void importProgressAndCancellationMatchTheActiveRequest() throws Exception {
        Activity activity = startMain();
        AppManagerBridge bridge = startBridge(activity, newRoot());
        try {
            String id = "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa";
            AppManagerBridge.ImportRequest request =
                    new AppManagerBridge.ImportRequest(1, false, id, null);
            CountDownLatch resourcesClosed = new CountDownLatch(2);
            request.attachInput(new InputStream() {
                @Override public int read() { return -1; }
                @Override public void close() { resourcesClosed.countDown(); }
            });
            request.attachOutput(new OutputStream() {
                @Override public void write(int value) { }
                @Override public void close() { resourcesClosed.countDown(); }
            });
            java.lang.reflect.Field field = AppManagerBridge.class.getDeclaredField("importRequest");
            field.setAccessible(true);
            instrumentation.runOnMainSync(() -> {
                try { field.set(bridge, request); }
                catch (IllegalAccessException error) { throw new AssertionError(error); }
            });

            RecordingResult waiter = new RecordingResult();
            instrumentation.runOnMainSync(() ->
                    assertTrue(bridge.handle(new MethodCall("pending", null), waiter)));
            RecordingResult progressResult = invoke(bridge, "importProgress", null);
            assertTrue(progressResult.success);
            assertTrue(progressResult.value instanceof Map);
            Map<?, ?> progress = (Map<?, ?>) progressResult.value;
            assertEquals(id, progress.get("id"));
            assertEquals(Boolean.FALSE, progress.get("pick"));
            assertEquals(0L, progress.get("bytes"));
            assertEquals(-1L, progress.get("total"));
            assertEquals("copy", progress.get("stage"));

            long checkNow = SystemClock.elapsedRealtime();
            request.stage = "check";
            request.lastProgressAt = checkNow - 31_000L;
            assertFalse("Local APK checking must not time out at 31 seconds", request.isStalled(checkNow));
            request.lastProgressAt = checkNow - 5L * 60 * 1000 - 1;
            assertTrue("Local APK checking must time out after five minutes", request.isStalled(checkNow));
            request.stage = "copy";
            request.lastProgressAt = checkNow;

            RecordingResult wrongContinue = invoke(bridge, "continueImport",
                    Collections.singletonMap("id", "bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb"));
            assertEquals(Boolean.FALSE, wrongContinue.value);
            RecordingResult unmatchedCancel = invoke(bridge, "cancelImport",
                    Collections.singletonMap("id", "another-request"));
            assertEquals(Boolean.FALSE, unmatchedCancel.value);
            RecordingResult wrongCancel = invoke(bridge, "cancelImport",
                    Collections.singletonMap("id", "bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb"));
            assertEquals(Boolean.FALSE, wrongCancel.value);

            RecordingResult cancelled = invoke(bridge, "cancelImport", Collections.singletonMap("id", id));
            assertEquals(Boolean.TRUE, cancelled.value);
            assertTrue("Cancellation must close the active source and partial output",
                    resourcesClosed.await(5, TimeUnit.SECONDS));
            waiter.await();
            assertTrue(waiter.success);
            assertNull(waiter.value);
            assertNull(invoke(bridge, "importProgress", null).value);
            assertEquals(Boolean.FALSE,
                    invoke(bridge, "cancelImport", Collections.singletonMap("id", id)).value);

            String confirmId = "dddddddddddddddddddddddddddddddd";
            AppManagerBridge.ImportRequest confirmRequest =
                    new AppManagerBridge.ImportRequest(2, false, confirmId, null);
            instrumentation.runOnMainSync(() -> {
                try { field.set(bridge, confirmRequest); }
                catch (IllegalAccessException error) { throw new AssertionError(error); }
            });
            AtomicBoolean confirmationReturned = new AtomicBoolean();
            AtomicBoolean confirmationFailed = new AtomicBoolean();
            Thread confirmation = new Thread(() -> {
                try { confirmRequest.awaitConfirmation(); }
                catch (AppManagerPolicy.SnapshotCopyException error) { confirmationFailed.set(true); }
                finally { confirmationReturned.set(true); }
            });
            confirmation.start();
            long waitUntil = SystemClock.elapsedRealtime() + 2000;
            while (!confirmRequest.isWaitingForConfirmation()
                    && SystemClock.elapsedRealtime() < waitUntil) Thread.yield();
            assertTrue("Large import must wait for confirmation off the UI thread",
                    confirmRequest.isWaitingForConfirmation());
            Map<?, ?> confirmProgress = (Map<?, ?>) invoke(bridge, "importProgress", null).value;
            assertEquals("confirm", confirmProgress.get("stage"));
            RecordingResult continued = invoke(bridge, "continueImport",
                    Collections.singletonMap("id", confirmId));
            assertEquals(Boolean.TRUE, continued.value);
            confirmation.join(5000);
            assertTrue(confirmationReturned.get());
            assertFalse(confirmationFailed.get());
            assertEquals(Boolean.TRUE,
                    invoke(bridge, "cancelImport", Collections.singletonMap("id", confirmId)).value);

            String pickId = "cccccccccccccccccccccccccccccccc";
            RecordingResult pickResult = new RecordingResult();
            AppManagerBridge.ImportRequest pickRequest =
                    new AppManagerBridge.ImportRequest(3, true, pickId, pickResult);
            instrumentation.runOnMainSync(() -> {
                try { field.set(bridge, pickRequest); }
                catch (IllegalAccessException error) { throw new AssertionError(error); }
            });
            RecordingResult pickCancelled = invoke(bridge, "cancelImport",
                    Collections.singletonMap("id", pickId));
            assertEquals(Boolean.TRUE, pickCancelled.value);
            pickResult.await();
            assertTrue(pickResult.success);
            assertNull(pickResult.value);
        } finally {
            instrumentation.runOnMainSync(bridge::close);
            instrumentation.runOnMainSync(activity::finish);
        }
    }

    @Test(timeout = 45000) public void rootInstallWithoutAuthorizationNeverCallsTheTestAdapter() throws Exception {
        Activity activity = startMain();
        UiAutomationRootAccess root = newRoot();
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
