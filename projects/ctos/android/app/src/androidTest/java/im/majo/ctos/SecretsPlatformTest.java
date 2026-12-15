package im.majo.ctos;

import static org.junit.Assert.*;
import android.app.Activity;
import android.app.Instrumentation;
import android.app.KeyguardManager;
import android.content.Intent;
import android.os.Handler;
import android.os.Looper;
import android.os.SystemClock;
import android.view.WindowManager;
import androidx.test.platform.app.InstrumentationRegistry;
import java.util.Arrays;
import org.junit.After;
import org.junit.Test;

/** Actual Android helper/crypto checks; all vault contents use this test's volatile store. */
public final class SecretsPlatformTest {
    private Activity activity;
    private final Instrumentation instrumentation = InstrumentationRegistry.getInstrumentation();
    private static final class MemoryStore implements AppSecrets.Store {
        byte[] bytes, wrapper;
        int commits;
        @Override public byte[] read() { return bytes == null ? null : bytes.clone(); }
        @Override public byte[] quickMaterial() { return wrapper == null ? null : wrapper.clone(); }
        @Override public void commit(byte[] next, byte[] quick, AppSecrets.EffectGuard guard) throws VaultException {
            guard.beforeCommit(); VaultCodec.wipe(bytes); VaultCodec.wipe(wrapper);
            bytes = next.clone(); wrapper = quick == null ? null : quick.clone(); commits++;
        }
        void close() { VaultCodec.wipe(bytes); VaultCodec.wipe(wrapper); }
    }
    private Activity launch() {
        // The x86_64 emulator's SwiftShader Vulkan path grows host memory without bound under
        // Impeller; disabling it for this test activity only keeps the emulator stable.
        activity = instrumentation.startActivitySync(new Intent(instrumentation.getTargetContext(), MainActivity.class)
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK).putExtra("enable-impeller", false));
        instrumentation.waitForIdleSync();
        return activity;
    }
    private interface MainCall { void run() throws Exception; }
    private void main(MainCall call) throws Exception {
        java.util.concurrent.atomic.AtomicReference<Throwable> failure = new java.util.concurrent.atomic.AtomicReference<>();
        instrumentation.runOnMainSync(() -> { try { call.run(); } catch (Throwable error) { failure.set(error); } });
        Throwable error = failure.get();
        if (error == null) return;
        if (error instanceof Exception) throw (Exception) error;
        throw new AssertionError(error);
    }
    private static Object field(Object owner, String name) throws ReflectiveOperationException {
        java.lang.reflect.Field value = owner.getClass().getDeclaredField(name);
        value.setAccessible(true);
        return value.get(owner);
    }
    private static void await(java.util.function.BooleanSupplier condition) {
        long deadline = SystemClock.elapsedRealtime() + 15000;
        while (!condition.getAsBoolean() && SystemClock.elapsedRealtime() < deadline) SystemClock.sleep(20);
        assertTrue("Expected asynchronous state was not reached", condition.getAsBoolean());
    }
    private static final class AuthRun {
        final MemoryStore store = new MemoryStore();
        final java.util.concurrent.ExecutorService worker = java.util.concurrent.Executors.newSingleThreadExecutor();
        final java.util.concurrent.atomic.AtomicInteger completions = new java.util.concurrent.atomic.AtomicInteger();
        final java.util.concurrent.ConcurrentLinkedQueue<String> codes = new java.util.concurrent.ConcurrentLinkedQueue<>();
        final byte[] material = new byte[32];
        AppSecrets own;
        AppAuthentication auth;
        VaultEnvelope envelope;
        void close() {
            // Mirror production close order: cancel the bound prompt before terminating work,
            // so a late platform callback cannot reach a terminated executor.
            if (auth != null) auth.cancel(null);
            if (own != null) own.lock();
            worker.shutdownNow();
            store.close();
        }
    }
    private AuthRun authRun(Activity host) throws Exception {
        AuthRun run = new AuthRun();
        run.own = new AppSecrets(run.store, SystemClock::elapsedRealtime);
        run.own.session.foreground(true);
        char[] password = "isolated-auth-fixture".toCharArray();
        try { run.own.create(password, password, () -> { }); }
        finally { Arrays.fill(password, '\0'); }
        run.envelope = run.own.current();
        run.auth = new AppAuthentication(host, new Handler(Looper.getMainLooper()), run.worker, run.own);
        return run;
    }
    private void startAuth(AuthRun run, String id) throws Exception {
        main(() -> run.auth.start(id, "enable", run.envelope, null, run.material.clone(), () -> { },
                failure -> { run.codes.add(failure == null ? "ok" : failure.code); run.completions.incrementAndGet(); }));
    }
    private static boolean managedUi(AppAuthentication auth) { return auth.managedUi(); }
    private static boolean awaitingSuccess(AppAuthentication auth) {
        try {
            Object request = field(auth, "active");
            return request != null && (boolean) field(request, "awaitingSuccess");
        } catch (ReflectiveOperationException error) { throw new AssertionError(error); }
    }
    @After public void finishActivity() {
        if (activity != null) instrumentation.runOnMainSync(() -> activity.finish());
    }
    @Test public void actualWindowPreservesNestedInheritedAndBackgroundOwners() {
        Activity host = launch();
        instrumentation.runOnMainSync(() -> {
            int original = host.getWindow().getAttributes().flags & WindowManager.LayoutParams.FLAG_SECURE;
            try {
                host.getWindow().clearFlags(WindowManager.LayoutParams.FLAG_SECURE);
                SensitiveWindow window = new SensitiveWindow(host);
                String first = window.acquire(), second = window.acquire();
                window.release(first); window.release(first);
                assertSecure(host, true);
                window.background(true); window.release(second); assertSecure(host, true);
                window.background(false); assertSecure(host, false);
                host.getWindow().addFlags(WindowManager.LayoutParams.FLAG_SECURE);
                SensitiveWindow inherited = new SensitiveWindow(host);
                String owner = inherited.acquire(); inherited.release(owner); assertSecure(host, true);
            } finally { host.getWindow().setFlags(original, WindowManager.LayoutParams.FLAG_SECURE); }
        });
    }
    private static void assertSecure(Activity host, boolean expected) {
        assertEquals(expected, (host.getWindow().getAttributes().flags & WindowManager.LayoutParams.FLAG_SECURE) != 0);
    }
    @Test public void insecureDeviceRefusesQuickAuthenticationBeforeAnyWorkerOrStoreEffect() {
        Activity host = launch();
        KeyguardManager keyguard = host.getSystemService(KeyguardManager.class);
        org.junit.Assume.assumeTrue("This fixture only exercises a device without a secure credential", keyguard != null && !keyguard.isDeviceSecure());
        MemoryStore store = new MemoryStore(); AppSecrets own = new AppSecrets(store, SystemClock::elapsedRealtime);
        own.session.foreground(true);
        instrumentation.runOnMainSync(() -> {
            AppAuthentication auth = new AppAuthentication(host, new Handler(Looper.getMainLooper()),
                    ignored -> { throw new AssertionError("Unavailable authentication must not dispatch work"); }, own);
            assertEquals(false, auth.availability().get("quickUnlockAvailable"));
            try {
                auth.start("isolated-unavailable", "enable", null, null, new byte[32], () -> { },
                        ignored -> { throw new AssertionError("Unavailable authentication has no completion"); });
                fail();
            } catch (VaultException expected) { assertEquals("VAULT_UNAVAILABLE", expected.code); }
            assertFalse(auth.managedUi()); assertEquals(0, store.commits);
        });
        own.lock(); store.close();
    }
    @Test public void actualAuthenticationBusyCancelTimeoutAndLateCallbacksCompleteOnce() throws Exception {
        Activity host = launch();
        KeyguardManager keyguard = host.getSystemService(KeyguardManager.class);
        org.junit.Assume.assumeTrue("Requires a secure device lock", keyguard != null && keyguard.isDeviceSecure());
        org.junit.Assume.assumeTrue("The cancellable prompt path under test is API30+",
                android.os.Build.VERSION.SDK_INT >= 30);
        MemoryStore store = new MemoryStore(); AppSecrets own = new AppSecrets(store, SystemClock::elapsedRealtime);
        own.session.foreground(true);
        char[] password = "isolated-auth-fixture".toCharArray();
        java.util.concurrent.ExecutorService worker = java.util.concurrent.Executors.newSingleThreadExecutor();
        java.util.concurrent.atomic.AtomicInteger completions = new java.util.concurrent.atomic.AtomicInteger();
        java.util.concurrent.ConcurrentLinkedQueue<String> codes = new java.util.concurrent.ConcurrentLinkedQueue<>();
        try {
            own.create(password, password, () -> { });
            VaultEnvelope envelope = own.current();
            Handler main = new Handler(Looper.getMainLooper());
            AppAuthentication auth = new AppAuthentication(host, main, worker, own);
            byte[] material = new byte[32];
            main(() -> auth.start("fixture-auth-1", "enable", envelope, null, material.clone(), () -> { },
                    failure -> { codes.add(failure == null ? "ok" : failure.code); completions.incrementAndGet(); }));
            main(() -> {
                try {
                    auth.start("fixture-auth-2", "enable", envelope, null, material.clone(), () -> { },
                            failure -> { codes.add("unexpected-second"); completions.incrementAndGet(); });
                    fail("Concurrent system authentication must be BUSY");
                } catch (VaultException expected) { assertEquals("BUSY", expected.code); }
            });
            main(() -> auth.cancel("fixture-auth-1"));
            await(() -> completions.get() == 1);
            assertEquals("VAULT_CANCELLED", codes.poll());
            assertFalse(auth.managedUi()); assertNull(field(auth, "active"));
            // Recovery: a fresh request is admitted after the terminal cancelled one.
            main(() -> auth.start("fixture-auth-3", "enable", envelope, null, material.clone(), () -> { },
                    failure -> { codes.add(failure == null ? "ok" : failure.code); completions.incrementAndGet(); }));
            Object request = field(auth, "active");
            assertNotNull(request); assertTrue(auth.managedUi());
            // Run the exact posted 120-second timeout callback instead of waiting for it.
            Runnable timeout = (Runnable) field(request, "timeout");
            main(timeout::run);
            await(() -> completions.get() == 2);
            assertEquals("VAULT_TIMED_OUT", codes.poll());
            assertNull(field(auth, "active"));
            // Late platform result, duplicate cancel and destroyed-activity callbacks complete nothing more.
            main(() -> { assertFalse(auth.onActivityResult(4242, Activity.RESULT_OK)); auth.cancel("fixture-auth-3"); auth.cancel(null); });
            main(() -> host.finish());
            main(() -> { auth.onPause(); auth.onResume(); auth.cancel(null); });
            assertEquals(2, completions.get()); assertTrue(codes.isEmpty());
        } finally {
            Arrays.fill(password, '\0');
            own.lock(); worker.shutdownNow(); store.close();
        }
    }

    @Test public void actualWindowNestedTransitionsKeepOwnersUntilLastRelease() {
        Activity host = launch();
        instrumentation.runOnMainSync(() -> {
            int original = host.getWindow().getAttributes().flags & WindowManager.LayoutParams.FLAG_SECURE;
            try {
                host.getWindow().clearFlags(WindowManager.LayoutParams.FLAG_SECURE);
                SensitiveWindow window = new SensitiveWindow(host);
                String page = window.acquire(), dialog = window.acquire();
                window.release(page); // route replaced while a dialog still owns protection
                assertSecure(host, true);
                window.background(true); // SAF picker covers the app
                window.release(dialog);
                assertSecure(host, true);
                window.background(false); // SAF returns
                assertSecure(host, false);
                String late = window.acquire();
                window.release(late); window.release(late);
                assertSecure(host, false);
                window.background(true); window.release("unknown-owner"); window.background(false);
                assertSecure(host, false);
            } finally { host.getWindow().setFlags(original, WindowManager.LayoutParams.FLAG_SECURE); }
        });
    }
    private boolean secure(Activity host) throws Exception {
        java.util.concurrent.atomic.AtomicBoolean value = new java.util.concurrent.atomic.AtomicBoolean();
        main(() -> value.set((host.getWindow().getAttributes().flags
                & WindowManager.LayoutParams.FLAG_SECURE) != 0));
        return value.get();
    }
    private String acquire(SensitiveWindow window) throws Exception {
        java.util.concurrent.atomic.AtomicReference<String> token = new java.util.concurrent.atomic.AtomicReference<>();
        main(() -> token.set(window.acquire()));
        return token.get();
    }
    private boolean hasFocus(Activity host) {
        java.util.concurrent.atomic.AtomicBoolean value = new java.util.concurrent.atomic.AtomicBoolean();
        instrumentation.runOnMainSync(() -> value.set(host.hasWindowFocus()));
        return value.get();
    }
    private java.io.File frameDir() {
        java.io.File dir = new java.io.File(instrumentation.getTargetContext().getExternalFilesDir(null),
                "window-frames-" + System.currentTimeMillis());
        assertTrue("Frame directory must be creatable", dir.mkdirs() || dir.isDirectory());
        return dir;
    }
    private void frame(java.io.File dir, String name) {
        android.graphics.Bitmap shot = instrumentation.getUiAutomation().takeScreenshot();
        if (shot == null) { android.util.Log.i("CtosWindowFrames", "frame=" + name + " result=null"); return; }
        try {
            java.io.File out = new java.io.File(dir, name + ".png");
            try (java.io.FileOutputStream stream = new java.io.FileOutputStream(out)) {
                assertTrue("Frame must encode", shot.compress(android.graphics.Bitmap.CompressFormat.PNG, 100, stream));
            }
            long nonBlack = 0;
            for (int y = 0; y < shot.getHeight(); y += 8) for (int x = 0; x < shot.getWidth(); x += 8)
                if ((shot.getPixel(x, y) & 0x00ffffff) != 0) nonBlack++;
            android.util.Log.i("CtosWindowFrames", "frame=" + name + " size=" + shot.getWidth() + "x" + shot.getHeight()
                    + " sampledNonBlack=" + nonBlack + " path=" + out.getAbsolutePath());
        } catch (java.io.IOException error) { throw new AssertionError(error); }
        finally { shot.recycle(); }
    }
    private void stage(java.io.File dir, String name, int frames) {
        android.util.Log.i("CtosWindowFrames", "stage=" + name + " at=" + SystemClock.elapsedRealtime());
        for (int index = 0; index < frames; index++) {
            frame(dir, String.format(java.util.Locale.ROOT, "%02d-%s", index, name));
            SystemClock.sleep(120);
        }
    }
    private void recents(java.io.File dir, String name, Activity host) throws Exception {
        instrumentation.getUiAutomation().performGlobalAction(
                android.accessibilityservice.AccessibilityService.GLOBAL_ACTION_RECENTS);
        SystemClock.sleep(1000);
        frame(dir, name);
        instrumentation.getUiAutomation().performGlobalAction(
                android.accessibilityservice.AccessibilityService.GLOBAL_ACTION_BACK);
        long deadline = SystemClock.elapsedRealtime() + 5000;
        while (!hasFocus(host) && SystemClock.elapsedRealtime() < deadline) SystemClock.sleep(100);
        if (!hasFocus(host)) {
            instrumentation.runOnMainSync(() -> host.startActivity(new Intent(host, MainActivity.class)
                    .addFlags(Intent.FLAG_ACTIVITY_REORDER_TO_FRONT)));
            await(() -> hasFocus(host));
        }
    }
    @Test public void actualWindowTransitionFrameStages() throws Exception {
        org.junit.Assume.assumeTrue("Frame stage capture was not requested",
                "true".equals(InstrumentationRegistry.getArguments().getString("ctosFrameStages")));
        Activity host = launch();
        java.io.File frames = frameDir();
        int original = host.getWindow().getAttributes().flags & WindowManager.LayoutParams.FLAG_SECURE;
        try {
            main(() -> host.getWindow().clearFlags(WindowManager.LayoutParams.FLAG_SECURE));
            SensitiveWindow window = new SensitiveWindow(host);
            stage(frames, "normal-before", 3); assertFalse(secure(host));
            recents(frames, "recents-normal", host);
            String page = acquire(window);
            stage(frames, "sensitive-page", 4); assertTrue(secure(host));
            recents(frames, "recents-sensitive", host);
            assertTrue(secure(host));
            String dialog = acquire(window);
            stage(frames, "nested-dialog", 4); assertTrue(secure(host));
            main(() -> window.release(page));
            stage(frames, "route-replaced-dialog-remains", 4); assertTrue(secure(host));
            main(() -> window.background(true));
            stage(frames, "backgrounded", 4); assertTrue(secure(host));
            main(() -> window.release(dialog));
            stage(frames, "last-owner-released-while-background", 4); assertTrue(secure(host));
            main(() -> window.background(false));
            stage(frames, "returned-normal", 4); assertFalse(secure(host));
            String again = acquire(window);
            stage(frames, "reacquired", 3); assertTrue(secure(host));
            main(() -> window.release(again));
            stage(frames, "final-normal", 3); assertFalse(secure(host));
        } finally {
            main(() -> host.getWindow().setFlags(original, WindowManager.LayoutParams.FLAG_SECURE));
            android.util.Log.i("CtosWindowFrames", "frames=" + frames.getAbsolutePath());
        }
    }
    @Test public void actualWindowKeepsProtectionAcrossRealDocumentPickerRoundTrip() throws Exception {
        Activity host = launch();
        boolean capture = "true".equals(InstrumentationRegistry.getArguments().getString("ctosFrameStages"));
        java.io.File frames = capture ? frameDir() : null;
        int original = host.getWindow().getAttributes().flags & WindowManager.LayoutParams.FLAG_SECURE;
        try {
            main(() -> host.getWindow().clearFlags(WindowManager.LayoutParams.FLAG_SECURE));
            SensitiveWindow window = new SensitiveWindow(host);
            String page = acquire(window);
            assertTrue(secure(host));
            Intent picker = new Intent(Intent.ACTION_OPEN_DOCUMENT)
                    .addCategory(Intent.CATEGORY_OPENABLE).setType("*/*");
            main(() -> host.startActivityForResult(picker, 4711));
            await(() -> !hasFocus(host));
            main(() -> window.background(true));
            assertTrue("The app window stays protected while the picker covers it", secure(host));
            if (frames != null) stage(frames, "saf-picker-open", 3);
            long deadline = SystemClock.elapsedRealtime() + 15000;
            while (!hasFocus(host) && SystemClock.elapsedRealtime() < deadline) {
                try { instrumentation.sendKeyDownUpSync(android.view.KeyEvent.KEYCODE_BACK); }
                catch (SecurityException error) {
                    try (android.os.ParcelFileDescriptor ignored = instrumentation.getUiAutomation()
                            .executeShellCommand("input keyevent KEYCODE_BACK")) { }
                }
                SystemClock.sleep(700);
            }
            assertTrue("Back from the real picker must return to the app", hasFocus(host));
            main(() -> window.background(false));
            assertTrue("Returning from SAF must restore the still-owned sensitive page", secure(host));
            if (frames != null) stage(frames, "saf-returned", 3);
            main(() -> window.release(page));
            assertFalse(secure(host));
            if (frames != null) stage(frames, "saf-final-normal", 2);
        } finally {
            main(() -> host.getWindow().setFlags(original, WindowManager.LayoutParams.FLAG_SECURE));
        }
    }
    @Test public void actualAuthenticationDefersSuccessfulEffectUntilForeground() throws Exception {
        org.junit.Assume.assumeTrue("Externally driven fingerprint fixture was not requested",
                "true".equals(InstrumentationRegistry.getArguments().getString("ctosAuthForegroundDeferral")));
        Activity host = launch();
        KeyguardManager keyguard = host.getSystemService(KeyguardManager.class);
        org.junit.Assume.assumeTrue("Requires a secure device lock", keyguard != null && keyguard.isDeviceSecure());
        org.junit.Assume.assumeTrue("API30+ prompt fixture", android.os.Build.VERSION.SDK_INT >= 30);
        AuthRun run = authRun(host);
        try {
            startAuth(run, "fixture-deferral");
            await(() -> managedUi(run.auth));
            main(() -> run.auth.onPause());
            // The external driver touches the enrolled fingerprint. The success callback must
            // park until the product is foreground again.
            long deadline = SystemClock.elapsedRealtime() + 15000;
            while (!awaitingSuccess(run.auth) && run.completions.get() == 0
                    && SystemClock.elapsedRealtime() < deadline) SystemClock.sleep(20);
            assertEquals("A successful prompt while backgrounded must not execute or complete; terminal="
                    + run.codes.peek(), 0, run.completions.get());
            assertTrue("The success callback must be pending foreground execution", awaitingSuccess(run.auth));
            main(() -> run.auth.onResume());
            await(() -> run.completions.get() == 1);
            assertEquals("ok", run.codes.poll());
            assertNotNull("The bound key operation must have persisted quick material", run.store.wrapper);
        } finally { run.close(); }
    }
    @Test public void authenticationErrorCodesMapToDocumentedVaultErrors() {
        // A real fingerprint lockout on API34 was observed to fall back to device credential
        // inside BiometricPrompt, so the app callback never receives the lockout code there.
        // This pins the product mapping for the codes the framework can still deliver.
        assertEquals("VAULT_LOCKED_OUT", AppAuthentication.authenticationError(
                android.hardware.biometrics.BiometricPrompt.BIOMETRIC_ERROR_LOCKOUT));
        assertEquals("VAULT_LOCKED_OUT", AppAuthentication.authenticationError(
                android.hardware.biometrics.BiometricPrompt.BIOMETRIC_ERROR_LOCKOUT_PERMANENT));
        assertEquals("VAULT_CANCELLED", AppAuthentication.authenticationError(
                android.hardware.biometrics.BiometricPrompt.BIOMETRIC_ERROR_USER_CANCELED));
        assertEquals("VAULT_CANCELLED", AppAuthentication.authenticationError(
                android.hardware.biometrics.BiometricPrompt.BIOMETRIC_ERROR_CANCELED));
        assertEquals("VAULT_UNAVAILABLE", AppAuthentication.authenticationError(
                android.hardware.biometrics.BiometricPrompt.BIOMETRIC_ERROR_HW_UNAVAILABLE));
    }

    @Test public void actualAndroidKdfCipherManagementAndPortableRestoreUseOnlyOwnMemoryStore() throws Exception {
        MemoryStore store = new MemoryStore(); AppSecrets own = new AppSecrets(store, SystemClock::elapsedRealtime);
        char[] first = "isolated-native-fixture-original".toCharArray(), next = "isolated-native-fixture-next".toCharArray();
        byte[] backup = null;
        long started = SystemClock.elapsedRealtime();
        try {
            own.session.foreground(true); own.create(first, first, () -> { }); assertTrue(own.session.unlocked());
            System.out.println("Isolated Android create elapsedMs=" + (SystemClock.elapsedRealtime() - started));
            TotpVaultAdapter totp = new TotpVaultAdapter(own);
            byte[] syntheticSeed = "12345678901234567890".getBytes(java.nio.charset.StandardCharsets.US_ASCII);
            try { totp.save(totp.saveRequest("native-totp"), "native-totp", "Fixture:synthetic", "Fixture", syntheticSeed, () -> { }); }
            finally { VaultCodec.wipe(syntheticSeed); }
            assertEquals("287082", own.totpCode(totp.request("native-totp"), "native-totp", 59));
            backup = own.export(first, () -> { });
            byte[] unchanged = store.read();
            try { own.export(next, () -> { }); fail(); }
            catch (VaultException expected) { assertEquals("VAULT_AUTHENTICATION", expected.code); }
            assertArrayEquals(unchanged, store.read()); VaultCodec.wipe(unchanged);
            own.changePassword(first, next, next, () -> { });
            try (AppSecrets.Verified fresh = AppSecrets.verify(store.read(), next);
                    AppSecrets.Verified historic = AppSecrets.verify(backup, first)) {
                assertArrayEquals(historic.plaintext, fresh.plaintext);
            }
            try { AppSecrets.verify(store.read(), first).close(); fail(); }
            catch (VaultException expected) { assertEquals("VAULT_AUTHENTICATION", expected.code); }
            AppSecrets.ImportPreview preview = own.preview(backup, first, next, "isolated-native-restore", () -> { });
            own.importCommit(preview.id, false, () -> { }); assertFalse(own.session.unlocked());
            own.unlock(first, () -> { }); assertTrue(own.session.unlocked());
            try (AppSecrets.Verified restored = AppSecrets.verify(store.read(), first)) { assertEquals(1, restored.manifest.entries.size()); }
            assertEquals("287082", own.totpCode(totp.request("native-totp"), "native-totp", 59));
            assertEquals(4, store.commits);
            System.out.println("Isolated Android create/auth/export/change/restore elapsedMs=" + (SystemClock.elapsedRealtime() - started));
            own.session.timeout(0); own.session.foreground(false); assertFalse(own.session.unlocked());
            own.session.foreground(true); own.unlock(first, () -> { }); own.session.timeout(1);
            own.session.foreground(false); SystemClock.sleep(1100); assertFalse(own.session.unlocked());
        } finally { own.lock(); store.close(); VaultCodec.wipe(backup); Arrays.fill(first, '\0'); Arrays.fill(next, '\0'); }
    }
}
