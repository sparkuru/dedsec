package im.majo.ctos;

import static org.junit.Assert.assertEquals;
import static org.junit.Assert.assertFalse;
import static org.junit.Assert.assertNull;
import static org.junit.Assert.assertTrue;
import static org.junit.Assert.fail;

import java.io.ByteArrayInputStream;
import java.io.ByteArrayOutputStream;
import java.io.File;
import java.io.IOException;
import java.io.InputStream;
import java.io.OutputStream;
import java.nio.file.Files;
import java.security.MessageDigest;
import java.util.Arrays;
import java.util.Collections;
import java.util.LinkedHashSet;
import java.util.List;
import java.util.Set;
import java.util.function.BooleanSupplier;
import java.util.concurrent.atomic.AtomicInteger;
import org.junit.Test;

public final class AppManagerPolicyTest {
    private static final String TOKEN = "0123456789abcdef0123456789abcdef";
    private static final String SNAPSHOT = "/data/user/0/im.majo.ctos/cache/app-manager/" + TOKEN + ".apk";
    private static final long TEST_RESERVE = 64L * 1024 * 1024;

    private static AppManagerPolicy.SnapshotCopyControl copyControl(BooleanSupplier current) {
        return current::getAsBoolean;
    }

    private static AppManagerPolicy.SignatureFacts single(String cert) {
        return new AppManagerPolicy.SignatureFacts(List.of(cert), Set.of(cert), false, false);
    }

    private static AppManagerPolicy.SignatureFacts multi(String... certs) {
        List<String> current = Arrays.asList(certs);
        return new AppManagerPolicy.SignatureFacts(current, new LinkedHashSet<>(current), true, false);
    }

    private static AppManagerPolicy.SignatureFacts rotated(String current, String... past) {
        Set<String> history = new LinkedHashSet<>();
        history.add(current);
        history.addAll(Arrays.asList(past));
        return new AppManagerPolicy.SignatureFacts(List.of(current), history, false, true);
    }

    @Test public void permissionKindsSeparateRuntimeAppOpsSpecialAndUnknown() {
        assertEquals("runtime", AppManagerPolicy.permissionKind(true, true, true, false));
        assertEquals("special", AppManagerPolicy.permissionKind(false, false, true, true));
        assertEquals("appop", AppManagerPolicy.permissionKind(false, false, true, false));
        assertEquals("other", AppManagerPolicy.permissionKind(true, false, false, false));
        assertEquals("unknown", AppManagerPolicy.permissionKind(false, false, false, false));
        assertTrue(AppManagerPolicy.isSpecialAccessPermission("android.permission.WRITE_SETTINGS"));
        assertFalse(AppManagerPolicy.isSpecialAccessPermission("android.permission.INTERNET"));
    }

    @Test public void permissionRowsStayWithinTheUidUserRange() {
        assertEquals(0, AppManagerPolicy.userIdForUid(10_042));
        assertEquals(10, AppManagerPolicy.userIdForUid(1_010_042));
        assertEquals(-1, AppManagerPolicy.userIdForUid(-1));
    }

    @Test public void permissionMutationCommandHasOnlyGrantOrRevokeAndValidatedTokens() {
        assertTrue(AppManagerPolicy.validPermissionName("android.permission.CAMERA"));
        assertTrue(AppManagerPolicy.validPermissionName("im.majo.ctos.test.permission.CAMERA"));
        for (String bad : new String[] {null, "", ".android.permission.CAMERA",
                "android.permission.", "android.permission.CAMERA;id", "android.permission.CAMERA\n"})
            assertFalse(AppManagerPolicy.validPermissionName(bad));

        assertEquals("pm grant --user 10 im.majo.ctos.test android.permission.CAMERA",
                AppManagerPolicy.rootPermissionCommand(
                        "im.majo.ctos.test", "android.permission.CAMERA", 10, true));
        assertEquals("pm revoke --user 0 im.majo.ctos.test android.permission.CAMERA",
                AppManagerPolicy.rootPermissionCommand(
                        "im.majo.ctos.test", "android.permission.CAMERA", 0, false));
        for (String[] pair : new String[][] {
                {"../escape", "android.permission.CAMERA"},
                {"im.majo.ctos.test", "android.permission.CAMERA;pm install"}}) {
            try {
                AppManagerPolicy.rootPermissionCommand(pair[0], pair[1], 0, true);
                fail("Accepted an unsafe permission command token");
            } catch (IllegalArgumentException expected) {
                // The command can contain only one validated package and permission token.
            }
        }
        try {
            AppManagerPolicy.rootPermissionCommand(
                    "im.majo.ctos.test", "android.permission.CAMERA", -1, true);
            fail("Accepted a non-current user id");
        } catch (IllegalArgumentException expected) {
            // Permission commands are limited to a valid Android user id.
        }
    }

    @Test public void permissionMutationRequiresKnownEditableRuntimePermissionFacts() {
        assertNull(AppManagerPolicy.permissionBlockedReason("org.example.app", "im.majo.ctos",
                false, false, 35, "runtime", false, false));
        assertEquals("不能修改 ctOS 自身权限", AppManagerPolicy.permissionBlockedReason(
                "im.majo.ctos", "im.majo.ctos", false, false, 35, "runtime", false, false));
        assertEquals("系统应用权限只读", AppManagerPolicy.permissionBlockedReason(
                "org.example.app", "im.majo.ctos", true, false, 35, "runtime", false, false));
        assertEquals("无法确认 UID 归属，当前只读", AppManagerPolicy.permissionBlockedReason(
                "org.example.app", "im.majo.ctos", false, null, 35, "runtime", false, false));
        assertEquals("共享 UID 应用权限只读", AppManagerPolicy.permissionBlockedReason(
                "org.example.app", "im.majo.ctos", false, true, 35, "runtime", false, false));
        assertEquals("旧版应用不支持运行时权限管理", AppManagerPolicy.permissionBlockedReason(
                "org.example.app", "im.majo.ctos", false, false, 22, "runtime", false, false));
        assertEquals("权限类型未知，无法安全修改", AppManagerPolicy.permissionBlockedReason(
                "org.example.app", "im.majo.ctos", false, false, 35, "unknown", false, false));
        assertEquals("特殊访问权限需在系统设置中管理", AppManagerPolicy.permissionBlockedReason(
                "org.example.app", "im.majo.ctos", false, false, 35, "special", false, false));
        assertEquals("授权状态未知，无法安全修改", AppManagerPolicy.permissionBlockedReason(
                "org.example.app", "im.majo.ctos", false, false, 35, "runtime", null, false));
        assertEquals("无法确认 Android 权限策略状态，当前只读", AppManagerPolicy.permissionBlockedReason(
                "org.example.app", "im.majo.ctos", false, false, 35, "runtime", false, null));
        assertEquals("此权限受设备管理策略固定", AppManagerPolicy.permissionBlockedReason(
                "org.example.app", "im.majo.ctos", false, false, 35, "runtime", false, true));
    }

    @Test public void validatesPackagesTokensAndSnapshotNames() {
        assertTrue(AppManagerPolicy.validPackage("android"));
        assertTrue(AppManagerPolicy.validPackage("im.majo.ctos"));
        assertFalse(AppManagerPolicy.validPackage(""));
        assertFalse(AppManagerPolicy.validPackage("../etc"));
        assertFalse(AppManagerPolicy.validPackage("a..b"));
        assertFalse(AppManagerPolicy.validPackage("a-b"));
        assertTrue(AppManagerPolicy.validToken(TOKEN));
        assertFalse(AppManagerPolicy.validToken(TOKEN.toUpperCase()));
        assertFalse(AppManagerPolicy.validToken("short"));
        assertTrue(AppManagerPolicy.validSnapshotName(TOKEN + ".apk"));
        assertFalse(AppManagerPolicy.validSnapshotName(TOKEN + ".partial"));
        assertFalse(AppManagerPolicy.validSnapshotName("../" + TOKEN + ".apk"));
    }

    @Test public void rootInstallHasOneFixedCommandShape() {
        assertEquals(180, AppManagerPolicy.ROOT_INSTALL_TIMEOUT_SECONDS);
        String command = AppManagerPolicy.rootInstallCommand(SNAPSHOT, 10, 12345L);
        assertEquals("pm install --user 10 -r -S 12345 < '" + SNAPSHOT + "'", command);
        String quoted = AppManagerPolicy.rootInstallCommand(
                "/data/a'b/app-manager/" + TOKEN + ".apk", 0, 7L);
        assertEquals("pm install --user 0 -r -S 7 < '/data/a'\\''b/app-manager/" + TOKEN + ".apk'", quoted);
        for (String bad : new String[] {
                "", "relative/app-manager/" + TOKEN + ".apk",
                "/data/cache/app-manager/" + TOKEN + ".partial",
                "/data/cache/other/" + TOKEN + ".apk",
                "/data/cache/../app-manager/" + TOKEN + ".apk",
                "/data/cache/app-manager/" + TOKEN + ".apk\nid",
                "/data//cache/app-manager/" + TOKEN + ".apk"}) {
            try {
                AppManagerPolicy.rootInstallCommand(bad, 0, 1L);
                fail("Accepted unsafe path: " + bad);
            } catch (IllegalArgumentException expected) {
                // Only the host-owned canonical snapshot path may reach the fixed command.
            }
        }
        for (int userId : new int[] {-1, 100000}) {
            try {
                AppManagerPolicy.rootInstallCommand(SNAPSHOT, userId, 1L);
                fail("Accepted invalid user id: " + userId);
            } catch (IllegalArgumentException expected) {
                // Root installs are limited to a valid current user id.
            }
        }
        for (long size : new long[] {0L, -1L}) {
            try {
                AppManagerPolicy.rootInstallCommand(SNAPSHOT, 0, size);
                fail("Accepted invalid size: " + size);
            } catch (IllegalArgumentException expected) {
                // -S must receive the verified byte count of one bounded snapshot.
            }
        }
    }

    @Test public void apkSizeHasNoLegacyTwoGibLimitAndRejectsLongOverflow() throws Exception {
        long beyondLegacyLimit = 2L * 1024 * 1024 * 1024 + 1;
        for (long size : new long[] {1, 256L * 1024 * 1024 + 1, Integer.MAX_VALUE,
                beyondLegacyLimit, Long.MAX_VALUE}) {
            assertTrue(AppManagerPolicy.validApkSize(size));
            assertEquals("pm install --user 0 -r -S " + size + " < '" + SNAPSHOT + "'",
                    AppManagerPolicy.rootInstallCommand(SNAPSHOT, 0, size));
        }
        assertEquals(Long.MAX_VALUE, AppManagerPolicy.checkedApkBytes(Long.MAX_VALUE - 1, 1));
        for (long[] pair : new long[][] {{Long.MAX_VALUE, 1}, {-1, 1}, {1, -1}}) {
            try {
                AppManagerPolicy.checkedApkBytes(pair[0], pair[1]);
                fail("Accepted an invalid byte count");
            } catch (AppManagerPolicy.SnapshotCopyException expected) {
                assertEquals("TOO_LARGE", expected.code);
            }
        }
    }

    @Test public void snapshotReserveTracksPartitionSizeWithinTheConfiguredBounds() {
        long mebibyte = 1024L * 1024;
        assertEquals(AppManagerPolicy.MIN_SNAPSHOT_SPACE_RESERVE,
                AppManagerPolicy.snapshotSpaceReserve(1024L * mebibyte));
        assertEquals(100L * mebibyte,
                AppManagerPolicy.snapshotSpaceReserve(10_000L * mebibyte));
        assertEquals(AppManagerPolicy.MAX_SNAPSHOT_SPACE_RESERVE,
                AppManagerPolicy.snapshotSpaceReserve(200L * 1024 * mebibyte));
        assertEquals(AppManagerPolicy.MIN_SNAPSHOT_SPACE_RESERVE,
                AppManagerPolicy.snapshotSpaceReserve(0));
    }

    @Test public void declaredSizeBeyondNetSpaceFailsBeforeCopy() {
        assertFalse(AppManagerPolicy.importSizeExceedsNetSpace(-1, 1024));
        assertFalse(AppManagerPolicy.importSizeExceedsNetSpace(1024, 1024));
        assertTrue(AppManagerPolicy.importSizeExceedsNetSpace(1025, 1024));
    }

    @Test public void unknownOrUnderreportedSizeConfirmsOnlyAfterHalfNetSpaceAndOnlyOnce() {
        assertFalse(AppManagerPolicy.needsImportSizeConfirmation(-1, 512, 1024, false));
        assertTrue(AppManagerPolicy.needsImportSizeConfirmation(-1, 513, 1024, false));
        assertFalse(AppManagerPolicy.needsImportSizeConfirmation(400, 450, 1024, false));
        assertTrue(AppManagerPolicy.needsImportSizeConfirmation(400, 513, 1024, false));
        assertFalse(AppManagerPolicy.needsImportSizeConfirmation(400, 513, 1024, true));
        assertFalse(AppManagerPolicy.needsImportSizeConfirmation(700, 700, 1024, false));
    }

    @Test public void installStagingRequiresOneSnapshotSizeOfFreeSpace() {
        assertTrue(AppManagerPolicy.hasInstallStagingSpace(1024, 1024));
        assertFalse(AppManagerPolicy.hasInstallStagingSpace(1023, 1024));
        assertFalse(AppManagerPolicy.hasInstallStagingSpace(Long.MAX_VALUE, 0));
    }

    @Test public void stalledImportTimesOutAfterThirtySecondsButConfirmationWaitDoesNot() {
        assertFalse(AppManagerPolicy.importTimedOut(39_999, 10_000, false, 30_000));
        assertTrue(AppManagerPolicy.importTimedOut(40_000, 10_000, false, 30_000));
        assertFalse(AppManagerPolicy.importTimedOut(90_000, 10_000, true, 30_000));
        assertFalse(AppManagerPolicy.importTimedOut(9_999, 10_000, false, 30_000));
    }

    @Test public void unknownLengthStreamIsCopiedAndHashedWithoutAskingItsSize() throws Exception {
        byte[] source = new byte[150_000];
        for (int i = 0; i < source.length; i++) source[i] = (byte) (i * 31);
        InputStream input = new ByteArrayInputStream(source) {
            @Override public int available() { throw new AssertionError("length must not be required"); }
        };
        ByteArrayOutputStream output = new ByteArrayOutputStream();
        MessageDigest digest = MessageDigest.getInstance("SHA-256");
        List<Long> progress = new java.util.ArrayList<>();
        assertEquals(source.length, AppManagerPolicy.copyApk(input, output, digest,
                () -> TEST_RESERVE + source.length, TEST_RESERVE,
                new AppManagerPolicy.SnapshotCopyControl() {
                    @Override public boolean isCurrent() { return true; }
                    @Override public void onProgress(long copiedBytes) { progress.add(copiedBytes); }
                }));
        assertTrue(Arrays.equals(source, output.toByteArray()));
        assertTrue(MessageDigest.isEqual(MessageDigest.getInstance("SHA-256").digest(source), digest.digest()));
        assertEquals(Arrays.asList(64L * 1024, 128L * 1024, 150_000L), progress);
    }

    @Test public void shrinkingSpaceStopsTheCopyAndRemovesThePartialFile() throws Exception {
        File directory = Files.createTempDirectory("ctos-apk-copy").toFile();
        File partial = new File(directory, "snapshot.partial");
        AtomicInteger probes = new AtomicInteger();
        InputStream unknownLength = repeatingInput(2L * 1024 * 1024);
        try {
            try {
                AppManagerPolicy.copySnapshot(unknownLength, partial, MessageDigest.getInstance("SHA-256"),
                        () -> TEST_RESERVE
                                + (probes.getAndIncrement() == 0 ? 1024L * 1024 : 0),
                        TEST_RESERVE, copyControl(() -> true));
                fail("Copy continued after storage was exhausted");
            } catch (AppManagerPolicy.SnapshotCopyException expected) {
                assertEquals("STORAGE", expected.code);
                assertTrue(expected.getMessage().contains("空间不足"));
            }
            assertTrue("space must be checked again while copying", probes.get() >= 2);
            assertFalse("failed copies must not leave partial files", partial.exists());
        } finally {
            Files.deleteIfExists(partial.toPath());
            Files.deleteIfExists(directory.toPath());
        }
    }

    @Test public void copyRequiresSpaceForTheNextBytesAboveTheReserve() throws Exception {
        for (long extra : new long[] {0, 1}) {
            ByteArrayOutputStream output = new ByteArrayOutputStream();
            try {
                long count = AppManagerPolicy.copyApk(new ByteArrayInputStream(new byte[] {7}), output,
                        MessageDigest.getInstance("SHA-256"),
                        () -> TEST_RESERVE + extra, TEST_RESERVE, copyControl(() -> true));
                assertEquals(1, extra);
                assertEquals(1, count);
                assertEquals(7, output.toByteArray()[0]);
            } catch (AppManagerPolicy.SnapshotCopyException expected) {
                assertEquals(0, extra);
                assertEquals("STORAGE", expected.code);
                assertEquals(0, output.size());
            }
        }
    }

    @Test public void existingPartialFileIsNotOverwrittenOrRemoved() throws Exception {
        File directory = Files.createTempDirectory("ctos-apk-existing").toFile();
        File partial = new File(directory, "snapshot.partial");
        try {
            Files.write(partial.toPath(), new byte[] {42});
            try {
                AppManagerPolicy.copySnapshot(new ByteArrayInputStream(new byte[] {1}), partial,
                        MessageDigest.getInstance("SHA-256"), () -> Long.MAX_VALUE,
                        TEST_RESERVE, copyControl(() -> true));
                fail("Existing partial file was overwritten");
            } catch (AppManagerPolicy.SnapshotCopyException expected) {
                assertEquals("IO", expected.code);
            }
            assertTrue(Arrays.equals(new byte[] {42}, Files.readAllBytes(partial.toPath())));
        } finally {
            Files.deleteIfExists(partial.toPath());
            Files.deleteIfExists(directory.toPath());
        }
    }

    @Test public void sourceFailureAndCancellationRemovePartialFiles() throws Exception {
        File directory = Files.createTempDirectory("ctos-apk-fail").toFile();
        File partial = new File(directory, "snapshot.partial");
        try {
            InputStream broken = new InputStream() {
                private boolean first = true;
                @Override public int read() throws IOException { throw new IOException("source failed"); }
                @Override public int read(byte[] buffer, int offset, int length) throws IOException {
                    if (!first) throw new IOException("source failed");
                    first = false;
                    buffer[offset] = 42;
                    return 1;
                }
            };
            try {
                AppManagerPolicy.copySnapshot(broken, partial, MessageDigest.getInstance("SHA-256"),
                        () -> Long.MAX_VALUE, TEST_RESERVE, copyControl(() -> true));
                fail("Read failure was ignored");
            } catch (AppManagerPolicy.SnapshotCopyException expected) {
                assertEquals("IO", expected.code);
            }
            assertFalse(partial.exists());

            AtomicInteger checks = new AtomicInteger();
            try {
                AppManagerPolicy.copySnapshot(repeatingInput(128 * 1024), partial,
                        MessageDigest.getInstance("SHA-256"), () -> Long.MAX_VALUE, TEST_RESERVE,
                        copyControl(() -> checks.getAndIncrement() == 0));
                fail("Cancelled copy continued");
            } catch (AppManagerPolicy.SnapshotCopyException expected) {
                assertEquals("CANCELLED", expected.code);
            }
            assertFalse(partial.exists());
        } finally {
            Files.deleteIfExists(partial.toPath());
            Files.deleteIfExists(directory.toPath());
        }
    }

    @Test public void nonAdvancingSourceFailsAndRemovesPartialFile() throws Exception {
        File directory = Files.createTempDirectory("ctos-apk-stalled").toFile();
        File partial = new File(directory, "snapshot.partial");
        InputStream stalled = new InputStream() {
            @Override public int read() { return 0; }
            @Override public int read(byte[] buffer, int offset, int count) { return 0; }
        };
        try {
            try {
                AppManagerPolicy.copySnapshot(stalled, partial, MessageDigest.getInstance("SHA-256"),
                        () -> Long.MAX_VALUE, TEST_RESERVE, copyControl(() -> true));
                fail("Non-advancing source was accepted");
            } catch (AppManagerPolicy.SnapshotCopyException expected) {
                assertEquals("IO", expected.code);
            }
            assertFalse(partial.exists());
        } finally {
            Files.deleteIfExists(partial.toPath());
            Files.deleteIfExists(directory.toPath());
        }
    }

    @Test public void diskWriteFailureIsReportedClearly() throws Exception {
        OutputStream broken = new OutputStream() {
            @Override public void write(int value) throws IOException { throw new IOException("disk full"); }
            @Override public void write(byte[] bytes, int offset, int length) throws IOException {
                throw new IOException("disk full");
            }
        };
        try {
            AppManagerPolicy.copyApk(new ByteArrayInputStream(new byte[] {1}), broken,
                    MessageDigest.getInstance("SHA-256"), () -> Long.MAX_VALUE,
                    TEST_RESERVE, copyControl(() -> true));
            fail("Disk failure was ignored");
        } catch (AppManagerPolicy.SnapshotCopyException expected) {
            assertEquals("STORAGE", expected.code);
            assertTrue(expected.getMessage().contains("存储空间"));
        }
    }

    private static InputStream repeatingInput(long length) {
        return new InputStream() {
            long remaining = length;
            @Override public int read() {
                if (remaining == 0) return -1;
                remaining--;
                return 1;
            }
            @Override public int read(byte[] buffer, int offset, int count) {
                if (remaining == 0) return -1;
                int result = (int) Math.min(remaining, count);
                Arrays.fill(buffer, offset, offset + result, (byte) 1);
                remaining -= result;
                return result;
            }
        };
    }

    @Test public void apkHandlerOnlyTreatsKnownSystemResolverProxiesAsChooser() {
        assertEquals("self", AppManagerPolicy.apkHandlerState("im.majo.ctos", "im.majo.ctos",
                "im.majo.ctos.MainActivity", false, true));
        assertEquals("other", AppManagerPolicy.apkHandlerState("im.majo.ctos", "com.example.viewer",
                "com.example.viewer.OpenActivity", false, true));
        assertEquals("unknown", AppManagerPolicy.apkHandlerState("im.majo.ctos", "com.example.viewer",
                "com.example.viewer.OpenActivity", false, false));
        assertEquals("unknown", AppManagerPolicy.apkHandlerState("im.majo.ctos", "com.example.viewer",
                "com.example.viewer.OpenActivity", false, null));
        assertEquals("unknown", AppManagerPolicy.apkHandlerState("im.majo.ctos", "com.oem.bridge",
                "com.oem.bridge.ProxyActivity", true, false));
        assertEquals("unknown", AppManagerPolicy.apkHandlerState("im.majo.ctos", "im.majo.ctos",
                "im.majo.ctos.MainActivity", false, false));
        assertEquals("chooser", AppManagerPolicy.apkHandlerState("im.majo.ctos", "android",
                "com.android.internal.app.ResolverActivity", true, false));
        assertEquals("chooser", AppManagerPolicy.apkHandlerState("im.majo.ctos", "com.android.intentresolver",
                "com.android.intentresolver.ResolverActivity", true, false));
        assertEquals("unknown", AppManagerPolicy.apkHandlerState("im.majo.ctos", "android",
                "com.android.internal.app.ResolverActivity", true, true));
        assertEquals("unknown", AppManagerPolicy.apkHandlerState("im.majo.ctos", "com.vendor.resolver",
                "com.vendor.resolver.ProxyActivity", true, false));
        assertEquals("unknown", AppManagerPolicy.apkHandlerState("im.majo.ctos", "com.example.viewer",
                null, false, true));
        assertEquals("unknown", AppManagerPolicy.apkHandlerState("im.majo.ctos", "android",
                "com.android.internal.app.ResolverActivity", false, false));
        assertEquals("unknown", AppManagerPolicy.apkHandlerState("im.majo.ctos", null,
                null, false, null));
    }

    @Test public void versionCodePreservesTheFullLongValue() {
        assertEquals(0L, AppManagerPolicy.versionCode(0L));
        assertEquals(42L, AppManagerPolicy.versionCode(42L));
        assertEquals(0x1_0000_0000L, AppManagerPolicy.versionCode(0x1_0000_0000L));
        assertEquals(0x7fff_ffff_ffff_ffffL, AppManagerPolicy.versionCode(0x7fff_ffff_ffff_ffffL));
    }

    @Test public void signaturePolicyCoversNewSameMismatchRotationAndMultiSigner() {
        AppManagerPolicy.SignatureResult freshSingle = AppManagerPolicy.compareSignatures(null, single("A"));
        assertTrue(freshSingle.compatible);
        assertTrue(freshSingle.description.contains("新安装"));

        AppManagerPolicy.SignatureResult freshMulti = AppManagerPolicy.compareSignatures(null, multi("A", "B"));
        assertTrue(freshMulti.compatible);
        assertTrue(freshMulti.description.contains("多签名"));

        AppManagerPolicy.SignatureResult same = AppManagerPolicy.compareSignatures(single("A"), single("A"));
        assertTrue(same.compatible);
        assertTrue(same.description.contains("一致"));

        AppManagerPolicy.SignatureResult mismatch = AppManagerPolicy.compareSignatures(single("A"), single("B"));
        assertFalse(mismatch.compatible);
        assertTrue(mismatch.description.contains("不一致"));

        AppManagerPolicy.SignatureResult rotation = AppManagerPolicy.compareSignatures(
                single("OLD"), rotated("NEW", "OLD"));
        assertTrue(rotation.compatible);
        assertTrue(rotation.description.contains("轮换"));
        assertFalse(rotation.description.contains("可以覆盖"));

        AppManagerPolicy.SignatureResult forgedRotation = AppManagerPolicy.compareSignatures(
                single("OLD"), single("NEW"));
        assertFalse(forgedRotation.compatible);

        AppManagerPolicy.SignatureResult rotationMissingOld = AppManagerPolicy.compareSignatures(
                single("OTHER"), rotated("NEW", "OLD"));
        assertFalse(rotationMissingOld.compatible);

        AppManagerPolicy.SignatureResult multiSame = AppManagerPolicy.compareSignatures(
                multi("B", "A"), multi("A", "B"));
        assertTrue(multiSame.compatible);
        assertTrue(multiSame.description.contains("多签名一致"));

        AppManagerPolicy.SignatureResult multiChanged = AppManagerPolicy.compareSignatures(
                multi("A", "B"), multi("A", "C"));
        assertFalse(multiChanged.compatible);

        AppManagerPolicy.SignatureResult multiToSingle = AppManagerPolicy.compareSignatures(
                multi("A", "B"), single("A"));
        assertFalse(multiToSingle.compatible);
        AppManagerPolicy.SignatureResult singleToMulti = AppManagerPolicy.compareSignatures(
                single("A"), multi("A", "B"));
        assertFalse(singleToMulti.compatible);

        AppManagerPolicy.SignatureResult unsigned = AppManagerPolicy.compareSignatures(
                single("A"), new AppManagerPolicy.SignatureFacts(Collections.emptyList(),
                        Collections.emptySet(), false, false));
        assertFalse(unsigned.compatible);
        assertTrue(unsigned.description.contains("签名无效"));

        AppManagerPolicy.SignatureResult unknownInstalled = AppManagerPolicy.compareSignatures(
                new AppManagerPolicy.SignatureFacts(Collections.emptyList(), Collections.emptySet(), false, false),
                single("A"));
        assertFalse(unknownInstalled.compatible);

        AppManagerPolicy.SignatureResult newRotation = AppManagerPolicy.compareSignatures(
                null, rotated("NEW", "OLD"));
        assertTrue(newRotation.compatible);
        assertTrue(newRotation.description.contains("轮换"));
    }

    @Test public void rootInstallCapabilityIsSeparateFromTheRelayAdapter() {
        ToolExecutionContext install = ToolExecutionContext.declare(
                "apps.install", ToolExecutionContext.Requirement.ROOT);
        install.requireRootInstall();
        try {
            install.requireRootRelay();
            fail("Root package install must not enter the relay adapter");
        } catch (IllegalArgumentException expected) {
            // The two fixed Root capabilities are independent.
        }
        ToolExecutionContext relay = ToolExecutionContext.declare(
                "hftp.networkRelay", ToolExecutionContext.Requirement.ROOT);
        try {
            relay.requireRootInstall();
            fail("Root relay must not enter the package installer");
        } catch (IllegalArgumentException expected) {
            // The two fixed Root capabilities are independent.
        }
    }

    @Test public void compatibilityChecksMinimumSdkAndSupportedAbis() {
        AppManagerPolicy.CompatibilityResult modern = AppManagerPolicy.compatibility(
                28, List.of("arm64-v8a"), 34, List.of("arm64-v8a", "x86_64"));
        assertTrue(modern.compatible);
        assertTrue(modern.text.contains("兼容"));
        assertTrue(modern.text.contains("arm64-v8a"));

        AppManagerPolicy.CompatibilityResult deniedSdk = AppManagerPolicy.compatibility(
                35, List.of(), 34, List.of("arm64-v8a"));
        assertFalse(deniedSdk.compatible);
        assertTrue(deniedSdk.text.contains("不兼容"));
        assertTrue(deniedSdk.text.contains("35"));

        AppManagerPolicy.CompatibilityResult deniedAbi = AppManagerPolicy.compatibility(
                28, List.of("armeabi-v7a"), 34, List.of("arm64-v8a", "x86_64"));
        assertFalse(deniedAbi.compatible);
        assertTrue(deniedAbi.text.contains("不兼容"));

        AppManagerPolicy.CompatibilityResult pureJava = AppManagerPolicy.compatibility(
                1, List.of(), 34, List.of("arm64-v8a"));
        assertTrue(pureJava.compatible);
        assertTrue(pureJava.text.contains("无原生 ABI"));
    }
}
