package im.majo.ctos;

import java.io.File;
import java.io.FileOutputStream;
import java.io.IOException;
import java.io.InputStream;
import java.io.OutputStream;
import java.security.MessageDigest;
import java.util.ArrayList;
import java.util.Arrays;
import java.util.Collections;
import java.util.HashSet;
import java.util.LinkedHashSet;
import java.util.List;
import java.util.Set;
import java.util.function.LongSupplier;
import java.util.regex.Pattern;

/** Application-management bounds and snapshot copying; Android API ownership stays in AppManagerBridge. */
final class AppManagerPolicy {
    static final String APK_MIME = "application/vnd.android.package-archive";
    static final long MIN_SNAPSHOT_SPACE_RESERVE = 64L * 1024 * 1024;
    static final long MAX_SNAPSHOT_SPACE_RESERVE = 1024L * 1024 * 1024;
    static final int ROOT_INSTALL_TIMEOUT_SECONDS = 180;
    static final int ROOT_PERMISSION_TIMEOUT_SECONDS = 30;
    private static final int FIRST_RUNTIME_PERMISSION_TARGET_SDK = 23;
    private static final int UID_PER_USER_RANGE = 100_000;
    private static final long SPACE_CHECK_INTERVAL = 1024L * 1024;
    private static final Pattern PACKAGE = Pattern.compile("[A-Za-z0-9_]+(?:\\.[A-Za-z0-9_]+)*");
    private static final Pattern PERMISSION = Pattern.compile("[A-Za-z0-9_]+(?:\\.[A-Za-z0-9_]+)+");
    private static final Pattern TOKEN = Pattern.compile("[a-f0-9]{32}");
    private static final Pattern SNAPSHOT_NAME = Pattern.compile("[a-f0-9]{32}\\.apk");
    private static final Pattern SNAPSHOT_PATH = Pattern.compile("/.+/app-manager/[a-f0-9]{32}\\.apk");
    private static final Set<String> SPECIAL_ACCESS_PERMISSIONS = Collections.unmodifiableSet(
            new HashSet<>(Arrays.asList(
                    "android.permission.ACCESS_NOTIFICATION_POLICY",
                    "android.permission.MANAGE_EXTERNAL_STORAGE",
                    "android.permission.MANAGE_MEDIA",
                    "android.permission.PACKAGE_USAGE_STATS",
                    "android.permission.REQUEST_IGNORE_BATTERY_OPTIMIZATIONS",
                    "android.permission.REQUEST_INSTALL_PACKAGES",
                    "android.permission.SCHEDULE_EXACT_ALARM",
                    "android.permission.SYSTEM_ALERT_WINDOW",
                    "android.permission.USE_EXACT_ALARM",
                    "android.permission.USE_FULL_SCREEN_INTENT",
                    "android.permission.WRITE_SETTINGS")));

    private AppManagerPolicy() { }

    static boolean validPackage(String packageName) {
        return packageName != null && packageName.length() <= 255 && PACKAGE.matcher(packageName).matches();
    }

    static String permissionKind(boolean metadataKnown, boolean dangerous, boolean appOp,
            boolean specialAccess) {
        if (dangerous) return "runtime";
        if (specialAccess) return "special";
        if (appOp) return "appop";
        return metadataKnown ? "other" : "unknown";
    }

    static boolean isSpecialAccessPermission(String permission) {
        return SPECIAL_ACCESS_PERMISSIONS.contains(permission);
    }

    static boolean validPermissionName(String permission) {
        return permission != null && permission.length() <= 512
                && PERMISSION.matcher(permission).matches();
    }

    /** Null means PackageManager facts are sufficient for a narrowly scoped runtime change. */
    static String permissionBlockedReason(String targetPackage, String selfPackage, boolean systemApp,
            Boolean sharedUid, int targetSdk, String kind, Boolean granted, Boolean policyRevoked) {
        if (targetPackage != null && targetPackage.equals(selfPackage))
            return "不能修改 ctOS 自身权限";
        if (systemApp) return "系统应用权限只读";
        if (sharedUid == null) return "无法确认 UID 归属，当前只读";
        if (sharedUid) return "共享 UID 应用权限只读";
        if (targetSdk < FIRST_RUNTIME_PERMISSION_TARGET_SDK)
            return "旧版应用不支持运行时权限管理";
        if ("unknown".equals(kind)) return "权限类型未知，无法安全修改";
        if ("special".equals(kind)) return "特殊访问权限需在系统设置中管理";
        if ("appop".equals(kind)) return "AppOps 状态不能通过包级权限修改";
        if (!"runtime".equals(kind)) return "此项不是可单独修改的危险运行时权限";
        if (granted == null) return "授权状态未知，无法安全修改";
        if (policyRevoked == null) return "无法确认 Android 权限策略状态，当前只读";
        if (policyRevoked) return "此权限受设备管理策略固定";
        return null;
    }

    static int userIdForUid(int uid) {
        return uid < 0 ? -1 : uid / UID_PER_USER_RANGE;
    }

    static String apkHandlerState(String selfPackage, String resolvedPackage, String resolvedClass,
            boolean systemActivity, Boolean listedAsCandidate) {
        if (resolvedPackage == null || resolvedPackage.isEmpty()
                || resolvedClass == null || resolvedClass.trim().isEmpty()) return "unknown";
        if (looksLikeResolver(resolvedClass)) {
            if (systemActivity && isKnownResolver(resolvedClass) && Boolean.FALSE.equals(listedAsCandidate))
                return "chooser";
            return "unknown";
        }
        if (!Boolean.TRUE.equals(listedAsCandidate) || selfPackage == null || selfPackage.isEmpty())
            return "unknown";
        return resolvedPackage.equals(selfPackage) ? "self" : "other";
    }

    private static boolean looksLikeResolver(String className) {
        return className != null && className.toLowerCase(java.util.Locale.ROOT).contains("resolver");
    }

    private static boolean isKnownResolver(String className) {
        return "com.android.internal.app.ResolverActivity".equals(className)
                || "com.android.intentresolver.ResolverActivity".equals(className);
    }

    static boolean validToken(String token) {
        return token != null && TOKEN.matcher(token).matches();
    }

    static boolean validSnapshotName(String name) {
        return name != null && SNAPSHOT_NAME.matcher(name).matches();
    }

    static long versionCode(long value) {
        return value;
    }

    static String shellQuote(String value) {
        if (value == null) throw new IllegalArgumentException("Value is required");
        return "'" + value.replace("'", "'\\''") + "'";
    }

    /** One fixed Root permission operation; every variable is a validated token. */
    static String rootPermissionCommand(String packageName, String permission, int userId, boolean grant) {
        if (!validPackage(packageName)) throw new IllegalArgumentException("Invalid package name");
        if (!validPermissionName(permission)) throw new IllegalArgumentException("Invalid permission name");
        if (userId < 0 || userId >= UID_PER_USER_RANGE)
            throw new IllegalArgumentException("Invalid current user");
        return "pm " + (grant ? "grant" : "revoke") + " --user " + userId + " "
                + packageName + " " + permission;
    }

    static boolean validApkSize(long size) {
        return size > 0;
    }

    static long snapshotSpaceReserve(long totalSpace) {
        long onePercent = totalSpace > 0 ? totalSpace / 100 : 0;
        return Math.max(MIN_SNAPSHOT_SPACE_RESERVE,
                Math.min(MAX_SNAPSHOT_SPACE_RESERVE, onePercent));
    }

    static boolean importSizeExceedsNetSpace(long reportedSize, long initialNetSpace) {
        return reportedSize > 0 && reportedSize > initialNetSpace;
    }

    static boolean needsImportSizeConfirmation(long reportedSize, long actualBytes,
            long initialNetSpace, boolean confirmationHandled) {
        return !confirmationHandled
                && (reportedSize <= 0 || actualBytes > reportedSize)
                && actualBytes > initialNetSpace / 2;
    }

    static boolean hasInstallStagingSpace(long availableSpace, long apkSize) {
        return apkSize > 0 && availableSpace >= apkSize;
    }

    static boolean importTimedOut(long now, long lastProgressAt, boolean waitingForConfirmation,
            long timeoutMillis) {
        return !waitingForConfirmation && now >= lastProgressAt
                && now - lastProgressAt >= timeoutMillis;
    }

    static final class SnapshotCopyException extends Exception {
        final String code;

        SnapshotCopyException(String code, String message) {
            super(message);
            this.code = code;
        }
    }

    static long checkedApkBytes(long total, long count) throws SnapshotCopyException {
        if (total < 0 || count < 0 || count > Long.MAX_VALUE - total)
            throw new SnapshotCopyException("TOO_LARGE", "APK 文件大小超出安全表示范围");
        return total + count;
    }

    interface SnapshotCopyControl {
        boolean isCurrent();

        default void beforeWrite(long nextBytes) throws SnapshotCopyException { }

        default void onProgress(long copiedBytes) { }

        default void outputOpened(OutputStream output) { }

        default void outputClosed(OutputStream output) { }
    }

    /** Copy an unknown-length source without trusting its reported size or buffering the APK. */
    static long copyApk(InputStream input, OutputStream output, MessageDigest digest,
            LongSupplier usableSpace, long reserveBytes, SnapshotCopyControl control)
            throws SnapshotCopyException {
        byte[] buffer = new byte[64 * 1024];
        long total = 0, spaceBudget = 0;
        int emptyReads = 0;
        while (true) {
            if (!control.isCurrent())
                throw new SnapshotCopyException("CANCELLED", "APK 读取已取消，请重新选择文件");
            int count;
            try {
                count = input.read(buffer);
            } catch (SecurityException error) {
                throw new SnapshotCopyException("PERMISSION_DENIED", "没有读取所选 APK 的权限，请重新选择文件");
            } catch (IOException error) {
                throw new SnapshotCopyException("IO", "读取 APK 文件失败，请重新选择文件后重试");
            }
            if (count < 0) return total;
            if (count == 0) {
                if (++emptyReads >= 16)
                    throw new SnapshotCopyException("IO", "读取 APK 文件没有进展，请重新选择文件后重试");
                continue;
            }
            emptyReads = 0;
            long next = checkedApkBytes(total, count);
            control.beforeWrite(next);
            if (!control.isCurrent())
                throw new SnapshotCopyException("CANCELLED", "APK 读取已取消，请重新选择文件");
            if (spaceBudget < count) {
                long available;
                try {
                    available = usableSpace.getAsLong();
                } catch (RuntimeException error) {
                    throw new SnapshotCopyException("STORAGE", "无法检查 APK 临时缓存空间，请检查存储后重试");
                }
                if (reserveBytes < 0 || available < reserveBytes || available - reserveBytes < count)
                    throw new SnapshotCopyException("STORAGE", "存储空间不足，无法保存 APK 临时副本，请清理空间后重试");
                spaceBudget = Math.min(SPACE_CHECK_INTERVAL, available - reserveBytes);
            }
            try {
                output.write(buffer, 0, count);
            } catch (IOException | SecurityException error) {
                throw new SnapshotCopyException("STORAGE", "保存 APK 临时副本失败，请检查存储空间和写入权限后重试");
            }
            digest.update(buffer, 0, count);
            total = next;
            spaceBudget -= count;
            control.onProgress(total);
        }
    }

    /** Own the partial file and remove it on every unsuccessful copy, sync or close. */
    static long copySnapshot(InputStream input, File partial, MessageDigest digest,
            LongSupplier usableSpace, long reserveBytes, SnapshotCopyControl control)
            throws SnapshotCopyException {
        boolean created = false, complete = false;
        try {
            if (!control.isCurrent())
                throw new SnapshotCopyException("CANCELLED", "APK 读取已取消，请重新选择文件");
            if (!partial.createNewFile())
                throw new SnapshotCopyException("IO", "无法创建 APK 临时副本，请重试");
            created = true;
            long total;
            FileOutputStream output = new FileOutputStream(partial);
            try (FileOutputStream owned = output) {
                control.outputOpened(owned);
                total = copyApk(input, owned, digest, usableSpace, reserveBytes, control);
                if (!control.isCurrent())
                    throw new SnapshotCopyException("CANCELLED", "APK 读取已取消，请重新选择文件");
                owned.getFD().sync();
            } finally {
                control.outputClosed(output);
            }
            complete = true;
            return total;
        } catch (IOException | SecurityException error) {
            throw new SnapshotCopyException("STORAGE", "保存 APK 临时副本失败，请检查存储空间和写入权限后重试");
        } finally {
            if (created && !complete) {
                try { partial.delete(); } catch (SecurityException ignored) { }
            }
        }
    }

    /** One fixed Root install invocation: only the owned snapshot path, size and current user vary. */
    static String rootInstallCommand(String canonicalPath, int userId, long size) {
        if (userId < 0 || userId >= 100000) throw new IllegalArgumentException("Invalid current user");
        if (!validApkSize(size)) throw new IllegalArgumentException("Invalid APK size");
        if (canonicalPath == null || canonicalPath.isEmpty() || canonicalPath.length() > 4096
                || !canonicalPath.startsWith("/") || canonicalPath.indexOf('\0') >= 0
                || canonicalPath.indexOf('\n') >= 0 || canonicalPath.indexOf('\r') >= 0
                || canonicalPath.contains("/../") || canonicalPath.contains("/./") || canonicalPath.contains("//")
                || !SNAPSHOT_PATH.matcher(canonicalPath).matches())
            throw new IllegalArgumentException("Invalid APK snapshot path");
        return "pm install --user " + userId + " -r -S " + size + " < " + shellQuote(canonicalPath);
    }

    static final class SignatureFacts {
        final List<String> current;
        final Set<String> history;
        final boolean multiple, hasPast, valid;

        SignatureFacts(List<String> current, Set<String> history, boolean multiple, boolean hasPast) {
            LinkedHashSet<String> unique = new LinkedHashSet<>();
            if (current != null) for (String item : current) if (item != null && !item.isEmpty()) unique.add(item);
            this.current = Collections.unmodifiableList(new ArrayList<>(unique));
            HashSet<String> combined = new HashSet<>(unique);
            if (history != null) for (String item : history) if (item != null && !item.isEmpty()) combined.add(item);
            this.history = Collections.unmodifiableSet(combined);
            this.multiple = multiple || unique.size() > 1;
            this.hasPast = hasPast && combined.size() > unique.size();
            this.valid = !unique.isEmpty();
        }
    }

    static final class SignatureResult {
        final String description;
        final boolean compatible;

        SignatureResult(String description, boolean compatible) {
            this.description = description;
            this.compatible = compatible;
        }
    }

    static SignatureResult compareSignatures(SignatureFacts installed, SignatureFacts candidate) {
        if (candidate == null || !candidate.valid)
            return new SignatureResult("签名无效：APK 未签名或签名信息缺失", false);
        if (installed == null) {
            if (candidate.multiple)
                return new SignatureResult("新安装：多签名 APK（" + candidate.current.size() + " 个签名证书）", true);
            if (candidate.hasPast)
                return new SignatureResult("新安装：APK 含签名轮换历史（" + candidate.current.size() + " 个签名证书）", true);
            return new SignatureResult("新安装：签名有效（" + candidate.current.size() + " 个签名证书）", true);
        }
        if (!installed.valid || installed.current.isEmpty())
            return new SignatureResult("无法核实已安装应用签名，已拒绝覆盖安装", false);
        if (installed.multiple || candidate.multiple) {
            if (installed.multiple && candidate.multiple
                    && new HashSet<>(installed.current).equals(new HashSet<>(candidate.current))
                    && installed.current.size() == candidate.current.size())
                return new SignatureResult("多签名一致（" + candidate.current.size() + " 个签名证书）", true);
            return new SignatureResult("签名不一致：多签名证书组合与已安装应用不同，不能覆盖安装", false);
        }
        if (new HashSet<>(installed.current).equals(new HashSet<>(candidate.current))
                && installed.current.size() == candidate.current.size())
            return new SignatureResult("签名一致（" + candidate.current.size() + " 个签名证书）", true);
        if (candidate.hasPast && candidate.current.size() == 1 && installed.current.size() == 1
                && candidate.history.contains(installed.current.get(0)))
            return new SignatureResult("签名轮换：新 APK 的签名证书历史包含已安装证书，安装时由系统核验", true);
        return new SignatureResult("签名不一致：证书不同且没有有效的签名轮换历史，不能覆盖安装", false);
    }

    static final class CompatibilityResult {
        final String text;
        final boolean compatible;

        CompatibilityResult(String text, boolean compatible) {
            this.text = text;
            this.compatible = compatible;
        }
    }

    static CompatibilityResult compatibility(int minSdk, List<String> abis, int deviceSdk, List<String> deviceAbis) {
        List<String> apkAbis = abis == null ? Collections.emptyList() : abis;
        List<String> supported = deviceAbis == null ? Collections.emptyList() : deviceAbis;
        if (minSdk > deviceSdk)
            return new CompatibilityResult("不兼容：APK 最低需要 Android API " + minSdk + "，当前设备为 API " + deviceSdk, false);
        if (!apkAbis.isEmpty()) {
            boolean match = false;
            for (String abi : apkAbis) if (supported.contains(abi)) { match = true; break; }
            if (!match)
                return new CompatibilityResult("不兼容：APK 仅包含 ABI " + join(apkAbis)
                        + "，当前设备支持 " + join(supported), false);
        }
        StringBuilder text = new StringBuilder("兼容当前设备（最低 API ").append(minSdk);
        if (apkAbis.isEmpty()) text.append("，无原生 ABI 要求");
        else text.append("，ABI ").append(join(apkAbis));
        return new CompatibilityResult(text.append("）").toString(), true);
    }

    private static String join(List<String> values) {
        return String.join("、", values);
    }
}
