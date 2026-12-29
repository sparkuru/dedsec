package im.majo.ctos;

import java.util.ArrayList;
import java.util.Collections;
import java.util.HashSet;
import java.util.LinkedHashSet;
import java.util.List;
import java.util.Set;
import java.util.regex.Pattern;

/** Pure application-management policy. Android API ownership stays in AppManagerBridge. */
final class AppManagerPolicy {
    static final String APK_MIME = "application/vnd.android.package-archive";
    private static final Pattern PACKAGE = Pattern.compile("[A-Za-z0-9_]+(?:\\.[A-Za-z0-9_]+)*");
    private static final Pattern TOKEN = Pattern.compile("[a-f0-9]{32}");
    private static final Pattern SNAPSHOT_NAME = Pattern.compile("[a-f0-9]{32}\\.apk");
    private static final Pattern SNAPSHOT_PATH = Pattern.compile("/.+/app-manager/[a-f0-9]{32}\\.apk");

    private AppManagerPolicy() { }

    static boolean validPackage(String packageName) {
        return packageName != null && packageName.length() <= 255 && PACKAGE.matcher(packageName).matches();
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

    /** One fixed Root install invocation: only the owned snapshot path, size and current user vary. */
    static String rootInstallCommand(String canonicalPath, int userId, long size) {
        if (userId < 0 || userId >= 100000) throw new IllegalArgumentException("Invalid current user");
        if (size <= 0 || size > 256L * 1024 * 1024) throw new IllegalArgumentException("Invalid APK size");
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
