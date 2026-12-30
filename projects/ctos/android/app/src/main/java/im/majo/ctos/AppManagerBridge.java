package im.majo.ctos;

import android.app.Activity;
import android.app.AppOpsManager;
import android.app.PendingIntent;
import android.content.BroadcastReceiver;
import android.content.ComponentName;
import android.content.ContentResolver;
import android.content.Context;
import android.content.Intent;
import android.content.IntentFilter;
import android.content.res.AssetFileDescriptor;
import android.content.pm.ApplicationInfo;
import android.content.pm.ActivityInfo;
import android.content.pm.InstallSourceInfo;
import android.content.pm.PackageInfo;
import android.content.pm.PackageInstaller;
import android.content.pm.PackageManager;
import android.content.pm.PermissionInfo;
import android.content.pm.ResolveInfo;
import android.content.pm.Signature;
import android.content.pm.SigningInfo;
import android.database.Cursor;
import android.net.Uri;
import android.os.Build;
import android.os.CancellationSignal;
import android.os.Handler;
import android.os.Looper;
import android.os.StatFs;
import android.os.SystemClock;
import android.provider.OpenableColumns;
import android.provider.Settings;
import io.flutter.plugin.common.BinaryMessenger;
import io.flutter.plugin.common.MethodCall;
import io.flutter.plugin.common.MethodChannel;
import java.io.File;
import java.io.FileInputStream;
import java.io.FileNotFoundException;
import java.io.IOException;
import java.io.InputStream;
import java.io.OutputStream;
import java.nio.file.Files;
import java.nio.file.StandardCopyOption;
import java.security.MessageDigest;
import java.util.ArrayList;
import java.util.Arrays;
import java.util.Collections;
import java.util.HashMap;
import java.util.HashSet;
import java.util.LinkedHashMap;
import java.util.LinkedHashSet;
import java.util.List;
import java.util.Locale;
import java.util.Map;
import java.util.Set;
import java.util.TreeSet;
import java.util.UUID;
import java.util.concurrent.Future;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;
import java.util.concurrent.LinkedBlockingQueue;
import java.util.concurrent.RejectedExecutionException;
import java.util.concurrent.ScheduledExecutorService;
import java.util.concurrent.ScheduledFuture;
import java.util.concurrent.SynchronousQueue;
import java.util.concurrent.ThreadFactory;
import java.util.concurrent.ThreadPoolExecutor;
import java.util.concurrent.TimeUnit;
import java.util.concurrent.CountDownLatch;
import java.util.concurrent.atomic.AtomicInteger;
import java.util.regex.Matcher;
import java.util.regex.Pattern;
import java.util.zip.ZipEntry;
import java.util.zip.ZipFile;

/** App inventory, permission control, APK preview snapshots and fixed authorized Root operations. */
final class AppManagerBridge implements AutoCloseable {
    static final String CHANNEL = "ctos/apps";
    static final String APK_MIME = AppManagerPolicy.APK_MIME;
    static final long TOKEN_TTL_MS = 10L * 60 * 1000;
    private static final int PICK_REQUEST = 85;
    private static final long IMPORT_NO_PROGRESS_MS = 30_000L;
    private static final long LOCAL_CHECK_TIMEOUT_MS = 5L * 60 * 1000;
    private static final ExecutorService CLEANUP = Executors.newSingleThreadExecutor(
            daemonThreadFactory("ctos-app-manager-cleanup"));
    private static final ExecutorService SIGNAL_CANCELLER = Executors.newFixedThreadPool(2,
            daemonThreadFactory("ctos-apk-cancel-signal"));
    private static final ExecutorService APK_RECEIVER_WORKER = Executors.newSingleThreadExecutor(
            daemonThreadFactory("ctos-apk-receiver"));
    private static final ExecutorService APK_ENHANCEMENT_WORKER = Executors.newSingleThreadExecutor(
            daemonThreadFactory("ctos-apk-enhancement"));
    private static final ThreadPoolExecutor STREAM_CLOSER = new ThreadPoolExecutor(
            2, 2, 0L, TimeUnit.MILLISECONDS, new LinkedBlockingQueue<>(64),
            daemonThreadFactory("ctos-apk-stream-close"), new ThreadPoolExecutor.AbortPolicy());
    private static final int PACKAGE_FLAGS = PackageManager.GET_PERMISSIONS
            | PackageManager.GET_SIGNING_CERTIFICATES | PackageManager.GET_SIGNATURES;
    private static final int PERMISSION_QUERY_FLAGS = PackageManager.GET_PERMISSIONS;
    private static final int PERMISSION_METADATA_CACHE_LIMIT = 2048;
    private static final String ACTION_INSTALL_RESULT = "im.majo.ctos.action.APP_INSTALL_RESULT";
    private static final String ACTION_UNINSTALL_RESULT = "im.majo.ctos.action.APP_UNINSTALL_RESULT";
    private static final Uri APK_HANDLER_PROBE_URI = Uri.parse("content://im.majo.ctos.probe/test.apk");
    private static final Pattern PM_FAILURE = Pattern.compile("(INSTALL_[A-Z0-9_]+)");

    interface RootAccess {
        boolean isAuthorized();
        RootCommandResult installApk(File apk, long size, int userId) throws Exception;
        RootCommandResult changePermission(String packageName, String permission, int userId,
                boolean grant) throws Exception;
    }

    interface SettingsLauncher {
        boolean launch(Intent intent);
    }

    static final class RootCommandResult {
        final int exit;
        final String output;
        final boolean timedOut;

        RootCommandResult(int exit, String output, boolean timedOut) {
            this.exit = exit;
            this.output = output == null ? "" : output;
            this.timedOut = timedOut;
        }
    }

    private static final class PermissionChangeRequest {
        final String packageName;
        final String permission;
        final int uid;
        final int userId;
        final long versionCode;
        final long lastUpdateTime;
        final boolean expectedGranted;
        final boolean grant;

        PermissionChangeRequest(String packageName, String permission, int uid, int userId,
                long versionCode, long lastUpdateTime, boolean expectedGranted, boolean grant) {
            this.packageName = packageName;
            this.permission = permission;
            this.uid = uid;
            this.userId = userId;
            this.versionCode = versionCode;
            this.lastUpdateTime = lastUpdateTime;
            this.expectedGranted = expectedGranted;
            this.grant = grant;
        }
    }

    static final class Failure extends Exception {
        final String code;

        Failure(String code, String message) {
            super(message);
            this.code = code;
        }
    }

    static final class AppInfo {
        final String packageName, label, version, source;
        final long versionCode;
        final int uid;
        final boolean system;
        final List<String> certs, pastCerts, permissions, granted;

        AppInfo(String packageName, String label, String version, long versionCode, int uid, boolean system,
                String source, List<String> certs, List<String> permissions, List<String> granted) {
            this(packageName, label, version, versionCode, uid, system, source, certs,
                    Collections.emptyList(), permissions, granted);
        }

        AppInfo(String packageName, String label, String version, long versionCode, int uid, boolean system,
                String source, List<String> certs, List<String> pastCerts, List<String> permissions,
                List<String> granted) {
            this.packageName = packageName;
            this.label = label;
            this.version = version;
            this.versionCode = versionCode;
            this.uid = uid;
            this.system = system;
            this.source = source;
            this.certs = Collections.unmodifiableList(new ArrayList<>(certs));
            this.pastCerts = Collections.unmodifiableList(new ArrayList<>(pastCerts));
            this.permissions = Collections.unmodifiableList(new ArrayList<>(permissions));
            this.granted = Collections.unmodifiableList(new ArrayList<>(granted));
        }

        Map<String, Object> toMap() {
            Map<String, Object> map = new LinkedHashMap<>();
            map.put("package", packageName);
            map.put("label", label);
            map.put("version", version);
            map.put("versionCode", versionCode);
            map.put("uid", uid);
            map.put("system", system);
            map.put("source", source);
            map.put("certs", new ArrayList<>(certs));
            map.put("pastCerts", new ArrayList<>(pastCerts));
            map.put("permissions", new ArrayList<>(permissions));
            map.put("granted", new ArrayList<>(granted));
            return map;
        }
    }

    static final class Snapshot {
        final String token;
        final File file;
        final long size, created;
        final byte[] digest;
        final AppInfo candidate, installed;
        final String signature, compatibility;
        final boolean signatureValid, signatureCompatible, compatible;
        final int minSdk;
        final List<String> abis;

        Snapshot(String token, File file, long size, byte[] digest, long created,
                AppInfo candidate, AppInfo installed, String signature, boolean signatureValid,
                boolean signatureCompatible, String compatibility, boolean compatible,
                int minSdk, List<String> abis) {
            this.token = token;
            this.file = file;
            this.size = size;
            this.digest = digest.clone();
            this.created = created;
            this.candidate = candidate;
            this.installed = installed;
            this.signature = signature;
            this.signatureValid = signatureValid;
            this.signatureCompatible = signatureCompatible;
            this.compatibility = compatibility;
            this.compatible = compatible;
            this.minSdk = minSdk;
            this.abis = Collections.unmodifiableList(new ArrayList<>(abis));
        }
    }

    static final class ImportRequest {
        final long seq;
        final boolean pick;
        final String token;
        final MethodChannel.Result pickerResult;
        final CancellationSignal cancellationSignal = new CancellationSignal();
        private final Object gate = new Object();
        volatile long bytes;
        volatile long total = -1;
        volatile String stage = "copy";
        volatile long lastProgressAt = SystemClock.elapsedRealtime();
        volatile boolean cancelled;
        private boolean waitingForConfirmation;
        private boolean sizeMismatchConfirmed;
        private boolean continued;
        private InputStream input;
        private OutputStream output;
        private Future<?> future;
        private ScheduledFuture<?> timeout;

        ImportRequest(long seq, boolean pick, String token, MethodChannel.Result pickerResult) {
            this.seq = seq;
            this.pick = pick;
            this.token = token;
            this.pickerResult = pickerResult;
        }

        void setReportedSize(long value) {
            total = value > 0 ? value : -1;
        }

        void setFuture(Future<?> value) {
            boolean stop;
            synchronized (gate) {
                future = value;
                stop = cancelled;
            }
            if (stop && value != null) value.cancel(true);
        }

        void setTimeout(ScheduledFuture<?> value) {
            boolean stop;
            synchronized (gate) {
                timeout = value;
                stop = cancelled;
            }
            if (stop && value != null) value.cancel(false);
        }

        void cancelTimeout() {
            ScheduledFuture<?> timer;
            synchronized (gate) {
                timer = timeout;
                timeout = null;
            }
            if (timer != null) timer.cancel(false);
        }

        void attachInput(InputStream value) throws Failure {
            boolean stop;
            synchronized (gate) {
                stop = cancelled;
                if (!stop) input = value;
            }
            if (stop) {
                closeQuietly(value);
                throw new Failure("CANCELLED", "APK 读取已取消，请重新选择文件");
            }
        }

        void detachInput(InputStream value) {
            synchronized (gate) {
                if (input == value) input = null;
            }
        }

        void attachOutput(OutputStream value) {
            boolean stop;
            synchronized (gate) {
                stop = cancelled;
                if (!stop) output = value;
            }
            if (stop) closeQuietly(value);
        }

        void detachOutput(OutputStream value) {
            synchronized (gate) {
                if (output == value) output = null;
            }
        }

        void recordProgress(long copiedBytes) {
            bytes = copiedBytes;
            lastProgressAt = SystemClock.elapsedRealtime();
        }

        void beginCheck(long copiedBytes) {
            bytes = copiedBytes;
            total = copiedBytes;
            stage = "check";
            lastProgressAt = SystemClock.elapsedRealtime();
        }

        void awaitConfirmation() throws AppManagerPolicy.SnapshotCopyException {
            synchronized (gate) {
                if (cancelled)
                    throw new AppManagerPolicy.SnapshotCopyException(
                            "CANCELLED", "APK 读取已取消，请重新选择文件");
                waitingForConfirmation = true;
                stage = "confirm";
                while (!continued && !cancelled) {
                    try {
                        gate.wait();
                    } catch (InterruptedException interrupted) {
                        Thread.currentThread().interrupt();
                        throw new AppManagerPolicy.SnapshotCopyException(
                                "CANCELLED", "APK 读取已取消，请重新选择文件");
                    }
                }
                waitingForConfirmation = false;
                continued = false;
                if (cancelled)
                    throw new AppManagerPolicy.SnapshotCopyException(
                            "CANCELLED", "APK 读取已取消，请重新选择文件");
                stage = "copy";
                lastProgressAt = SystemClock.elapsedRealtime();
            }
        }

        boolean isSizeMismatchConfirmed() {
            synchronized (gate) {
                return sizeMismatchConfirmed;
            }
        }

        void confirmSizeMismatch() {
            synchronized (gate) {
                sizeMismatchConfirmed = true;
            }
        }

        boolean continueImport() {
            synchronized (gate) {
                if (cancelled || !waitingForConfirmation) return false;
                continued = true;
                gate.notifyAll();
                return true;
            }
        }

        boolean isWaitingForConfirmation() {
            synchronized (gate) {
                return waitingForConfirmation;
            }
        }

        boolean isStalled(long now) {
            long timeoutMillis = "check".equals(stage)
                    ? LOCAL_CHECK_TIMEOUT_MS : IMPORT_NO_PROGRESS_MS;
            return AppManagerPolicy.importTimedOut(
                    now, lastProgressAt, isWaitingForConfirmation(), timeoutMillis);
        }

        void markReportedSizeUnknown() {
            total = -1;
        }

        void cancel() {
            Future<?> task;
            ScheduledFuture<?> timer;
            synchronized (gate) {
                cancelled = true;
                waitingForConfirmation = false;
                gate.notifyAll();
                task = future;
                timer = timeout;
            }
            if (task != null) task.cancel(true);
            if (timer != null) timer.cancel(false);
        }

        void closeInput() {
            InputStream source;
            synchronized (gate) {
                source = input;
                input = null;
            }
            closeQuietly(source);
        }

        void cancelSignal() {
            try { cancellationSignal.cancel(); } catch (RuntimeException ignored) { }
        }

        void closeOutput() {
            OutputStream target;
            synchronized (gate) {
                target = output;
                output = null;
            }
            closeQuietly(target);
        }

        private static void closeQuietly(java.io.Closeable value) {
            if (value == null) return;
            try { value.close(); } catch (IOException | RuntimeException ignored) { }
        }
    }

    private enum OperationKind { ROOT_INSTALL, SYSTEM_INSTALL, UNINSTALL }

    private static final class Operation {
        final OperationKind kind;
        final Snapshot snapshot;
        final String token, packageName, callbackNonce;
        final MethodChannel.Result result;
        volatile int sessionId = -1;

        Operation(OperationKind kind, Snapshot snapshot, String token, String packageName,
                MethodChannel.Result result) {
            this.kind = kind;
            this.snapshot = snapshot;
            this.token = token;
            this.packageName = packageName;
            this.callbackNonce = UUID.randomUUID().toString().replace("-", "");
            this.result = result;
        }
    }

    private final Activity activity;
    private final RootAccess rootAccess;
    private final ContentResolver resolver;
    private final File cacheDir;
    private final Handler main = new Handler(Looper.getMainLooper());
    private final ExecutorService worker = Executors.newSingleThreadExecutor();
    private final ExecutorService rootWorker = Executors.newSingleThreadExecutor(
            daemonThreadFactory("ctos-app-manager-root"));
    private final ThreadPoolExecutor importWorker = new ThreadPoolExecutor(
            1, 2, 30L, TimeUnit.SECONDS, new SynchronousQueue<>(),
            daemonThreadFactory("ctos-apk-import"), new ThreadPoolExecutor.AbortPolicy());
    private final ScheduledExecutorService importWatchdog = Executors.newSingleThreadScheduledExecutor(
            daemonThreadFactory("ctos-apk-watchdog"));
    private final CountDownLatch cacheCleanupFinished = new CountDownLatch(1);
    private final AtomicInteger pendingRequestCode = new AtomicInteger(0x51000000);
    private final MethodChannel channel;
    private final Object lock = new Object();
    private final Object permissionMetadataLock = new Object();
    private final Map<String, PermissionMetadata> permissionMetadataCache = new LinkedHashMap<>(128, 0.75f, true);
    private volatile boolean closed;
    private boolean receiverRegistered;
    private Snapshot snapshot;
    private String pendingErrorCode, pendingErrorMessage;
    private ImportRequest importRequest;
    private long importSeq;
    private boolean pickerOpen;
    private MethodChannel.Result pickerResult;
    private Operation activeOperation;
    private final List<MethodChannel.Result> pendingWaiters = new ArrayList<>();

    private final BroadcastReceiver packageReceiver = new BroadcastReceiver() {
        @Override public void onReceive(Context context, Intent intent) {
            onPackageResult(intent);
        }
    };

    AppManagerBridge(Activity activity, BinaryMessenger messenger, RootAccess rootAccess) {
        this.activity = java.util.Objects.requireNonNull(activity);
        this.rootAccess = java.util.Objects.requireNonNull(rootAccess);
        this.resolver = activity.getContentResolver();
        this.cacheDir = new File(activity.getCacheDir(), "app-manager");
        if (messenger != null) {
            channel = new MethodChannel(messenger, CHANNEL);
            channel.setMethodCallHandler(this::handle);
        } else {
            channel = null;
        }
        IntentFilter filter = new IntentFilter();
        filter.addAction(ACTION_INSTALL_RESULT);
        filter.addAction(ACTION_UNINSTALL_RESULT);
        filter.addDataScheme("ctos");
        try {
            androidx.core.content.ContextCompat.registerReceiver(activity, packageReceiver, filter,
                    androidx.core.content.ContextCompat.RECEIVER_NOT_EXPORTED);
            receiverRegistered = true;
        } catch (RuntimeException ignored) { /* Operations fail clearly below if callbacks cannot be received. */ }
        worker.execute(() -> {
            try { cleanupOrphans(); }
            finally { cacheCleanupFinished.countDown(); }
        });
    }

    boolean handle(MethodCall call, MethodChannel.Result result) {
        try {
            switch (call.method) {
                case "list":
                    requireNoArgs(call);
                    list(result);
                    return true;
                case "permissionRows":
                    requireNoArgs(call);
                    permissionRows(result);
                    return true;
                case "changePermission": {
                    Map<?, ?> args = requireArgs(call, "package", "permission", "uid", "userId",
                            "versionCode", "lastUpdateTime", "expectedGranted", "grant");
                    changePermission(permissionChangeRequest(args), result);
                    return true;
                }
                case "detail": {
                    Map<?, ?> args = requireArgs(call, "package");
                    String packageName = packageArgument(args);
                    detail(packageName, result);
                    return true;
                }
                case "apkHandlerStatus":
                    requireNoArgs(call);
                    apkHandlerStatus(result);
                    return true;
                case "setApkReceiverEnabled": {
                    Map<?, ?> args = requireArgs(call, "enabled");
                    Object enabled = args.get("enabled");
                    if (!(enabled instanceof Boolean))
                        throw new Failure("PARAMETERS", "enabled 参数必须是布尔值");
                    setApkReceiverEnabled((Boolean) enabled, result);
                    return true;
                }
                case "apkEnhancement": {
                    Map<?, ?> args = requireArgs(call, "operation");
                    Object operation = args.get("operation");
                    if (!(operation instanceof String) || !knownEnhancementOperation((String) operation))
                        throw new Failure("PARAMETERS", "增强操作无效");
                    apkEnhancement((String) operation, result);
                    return true;
                }
                case "openApkHandlerSettings":
                    requireNoArgs(call);
                    openApkHandlerSettings(result);
                    return true;
                case "openInstallPermissionSettings":
                    requireNoArgs(call);
                    openInstallPermissionSettings(result);
                    return true;
                case "pick":
                    requireNoArgs(call);
                    pick(result);
                    return true;
                case "pending":
                    requireNoArgs(call);
                    pending(result);
                    return true;
                case "importProgress":
                    requireNoArgs(call);
                    importProgress(result);
                    return true;
                case "cancelImport": {
                    Map<?, ?> args = requireArgs(call, "id");
                    cancelImport(importIdArgument(args), result);
                    return true;
                }
                case "continueImport": {
                    Map<?, ?> args = requireArgs(call, "id");
                    continueImport(importIdArgument(args), result);
                    return true;
                }
                case "install": {
                    Map<?, ?> args = requireArgs(call, "token", "root");
                    String token = tokenArgument(args);
                    Object root = args.get("root");
                    if (!(root instanceof Boolean)) throw new Failure("PARAMETERS", "root 参数必须是布尔值");
                    install(token, (Boolean) root, result);
                    return true;
                }
                case "uninstall": {
                    Map<?, ?> args = requireArgs(call, "package");
                    uninstall(packageArgument(args), result);
                    return true;
                }
                case "discard": {
                    Map<?, ?> args = requireArgs(call, "token");
                    discard(tokenArgument(args), result);
                    return true;
                }
                default:
                    result.notImplemented();
                    return true;
            }
        } catch (Failure failure) {
            result.error(failure.code, failure.getMessage(), null);
            return true;
        } catch (RuntimeException error) {
            result.error("APPS", "应用管理操作失败，请重试", null);
            return true;
        }
    }

    private static void requireNoArgs(MethodCall call) throws Failure {
        Object args = call.arguments;
        if (args == null) return;
        if (args instanceof Map && ((Map<?, ?>) args).isEmpty()) return;
        throw new Failure("PARAMETERS", "该操作不接受参数");
    }

    private static Map<?, ?> requireArgs(MethodCall call, String... keys) throws Failure {
        Object args = call.arguments;
        if (!(args instanceof Map)) throw new Failure("PARAMETERS", "参数格式无效");
        Map<?, ?> values = (Map<?, ?>) args;
        Set<String> allowed = new HashSet<>(Arrays.asList(keys));
        for (Object key : values.keySet())
            if (!(key instanceof String) || !allowed.contains(key))
                throw new Failure("PARAMETERS", "包含不支持的参数");
        for (String key : keys)
            if (!values.containsKey(key)) throw new Failure("PARAMETERS", "缺少必要参数：" + key);
        return values;
    }

    private static String packageArgument(Map<?, ?> args) throws Failure {
        Object value = args.get("package");
        if (!(value instanceof String) || !AppManagerPolicy.validPackage((String) value))
            throw new Failure("PARAMETERS", "应用包名无效");
        return (String) value;
    }

    private static PermissionChangeRequest permissionChangeRequest(Map<?, ?> args) throws Failure {
        String packageName = packageArgument(args);
        Object rawPermission = args.get("permission");
        if (!(rawPermission instanceof String)
                || !AppManagerPolicy.validPermissionName((String) rawPermission))
            throw new Failure("PARAMETERS", "权限标识无效");
        int uid = nonNegativeIntArgument(args.get("uid"), "uid");
        int userId = nonNegativeIntArgument(args.get("userId"), "userId");
        long versionCode = nonNegativeLongArgument(args.get("versionCode"), "versionCode");
        long lastUpdateTime = nonNegativeLongArgument(args.get("lastUpdateTime"), "lastUpdateTime");
        Object expected = args.get("expectedGranted");
        Object grant = args.get("grant");
        if (!(expected instanceof Boolean) || !(grant instanceof Boolean))
            throw new Failure("PARAMETERS", "权限状态参数必须是布尔值");
        return new PermissionChangeRequest(packageName, (String) rawPermission, uid, userId,
                versionCode, lastUpdateTime, (Boolean) expected, (Boolean) grant);
    }

    private static int nonNegativeIntArgument(Object value, String name) throws Failure {
        long number = nonNegativeLongArgument(value, name);
        if (number > Integer.MAX_VALUE) throw new Failure("PARAMETERS", name + " 参数超出范围");
        return (int) number;
    }

    private static long nonNegativeLongArgument(Object value, String name) throws Failure {
        if (!(value instanceof Integer) && !(value instanceof Long))
            throw new Failure("PARAMETERS", name + " 参数格式无效");
        long number = ((Number) value).longValue();
        if (number < 0) throw new Failure("PARAMETERS", name + " 参数不能为负数");
        return number;
    }

    private static String tokenArgument(Map<?, ?> args) throws Failure {
        Object value = args.get("token");
        if (!(value instanceof String) || !AppManagerPolicy.validToken((String) value))
            throw new Failure("PARAMETERS", "APK 预览令牌无效");
        return (String) value;
    }

    private static String importIdArgument(Map<?, ?> args) throws Failure {
        Object value = args.get("id");
        if (!(value instanceof String))
            throw new Failure("PARAMETERS", "APK 导入请求标识无效");
        return (String) value;
    }

    private void list(MethodChannel.Result result) throws Failure {
        if (closed) throw new Failure("UNAVAILABLE", "应用管理已关闭");
        worker.execute(() -> {
            try {
                List<Map<String, Object>> rows = collectInstalledApps(activity);
                main.post(() -> {
                    if (!closed) result.success(rows);
                });
            } catch (RuntimeException error) {
                main.post(() -> {
                    if (!closed) result.error("APPS", "读取应用列表失败，请重试", null);
                });
            }
        });
    }

    private void permissionRows(MethodChannel.Result result) throws Failure {
        if (closed) throw new Failure("UNAVAILABLE", "应用管理已关闭");
        worker.execute(() -> {
            try {
                List<Map<String, Object>> rows = collectPermissionRows(activity);
                main.post(() -> {
                    if (!closed) result.success(rows);
                });
            } catch (RuntimeException error) {
                main.post(() -> {
                    if (!closed) result.error("APPS", "读取权限列表失败，请重试", null);
                });
            }
        });
    }

    private void changePermission(PermissionChangeRequest request, MethodChannel.Result result) throws Failure {
        if (closed) throw new Failure("UNAVAILABLE", "应用管理已关闭");
        try {
            rootWorker.execute(() -> runPermissionChange(request, result));
        } catch (RejectedExecutionException rejected) {
            throw new Failure("UNAVAILABLE", "权限操作当前不可用，请重新进入应用管理");
        }
    }

    private void runPermissionChange(PermissionChangeRequest request, MethodChannel.Result result) {
        Map<String, Object> response;
        try {
            PermissionTarget before = permissionTarget(activity, request);
            if (before.blockedReason != null) {
                response = permissionOutcome(false, "READ_ONLY", before.blockedReason, before.granted);
            } else if (before.granted == null) {
                response = permissionOutcome(false, "STATE_UNKNOWN", "授权状态未知，未执行操作", null);
            } else if (before.granted != request.expectedGranted) {
                response = permissionOutcome(false, "STATE_CHANGED", "权限状态已变化，请刷新后重新确认",
                        before.granted);
            } else if (before.granted == request.grant) {
                response = permissionOutcome(true, "OK", "权限状态已符合预期", before.granted);
            } else if (!rootAuthorized()) {
                response = permissionOutcome(false, "ROOT_UNAVAILABLE", "Root 授权不可用，权限未修改",
                        before.granted);
            } else {
                RootCommandResult command = null;
                Exception commandFailure = null;
                try {
                    command = rootAccess.changePermission(request.packageName, request.permission,
                            request.userId, request.grant);
                } catch (Exception error) {
                    commandFailure = error;
                }

                PermissionTarget after;
                try {
                    after = permissionTarget(activity, request);
                } catch (Failure failure) {
                    response = permissionOutcome(false, failure.code, failure.getMessage(), null);
                    postPermissionOutcome(result, response);
                    return;
                } catch (RuntimeException error) {
                    response = permissionOutcome(false, "VERIFY_FAILED",
                            "权限操作后无法回读，请刷新确认当前状态", null);
                    postPermissionOutcome(result, response);
                    return;
                }

                if (after.granted != null && after.granted == request.grant) {
                    response = permissionOutcome(true, "OK", "权限已变更并回读确认", after.granted);
                } else if (command != null && command.timedOut) {
                    response = permissionOutcome(false, "ROOT_TIMEOUT",
                            "权限操作超时，结果未知；请刷新确认，不要重复操作", after.granted);
                } else if (command != null && command.exit != 0
                        && fixedPermissionRejected(command.output)) {
                    response = permissionOutcome(false, "READ_ONLY",
                            "此权限受系统或设备管理策略固定", after.granted);
                } else if (commandFailure != null || command == null || command.exit != 0) {
                    response = permissionOutcome(false, "ROOT_FAILED",
                            "Root 未能修改该权限，请刷新确认授权状态", after.granted);
                } else {
                    response = permissionOutcome(false, "VERIFY_FAILED",
                            "权限变更后回读未确认，请刷新核实", after.granted);
                }
            }
        } catch (Failure failure) {
            response = permissionOutcome(false, failure.code, failure.getMessage(), null);
        } catch (RuntimeException error) {
            response = permissionOutcome(false, "APPS", "权限操作失败，请刷新确认当前状态", null);
        }
        postPermissionOutcome(result, response);
    }

    private boolean rootAuthorized() {
        try { return rootAccess.isAuthorized(); }
        catch (RuntimeException error) { return false; }
    }

    private void postPermissionOutcome(MethodChannel.Result result, Map<String, Object> response) {
        main.post(() -> {
            if (!closed) result.success(response);
        });
    }

    private static boolean fixedPermissionRejected(String output) {
        String normalized = output == null ? "" : output.toLowerCase(Locale.ROOT);
        return normalized.contains("system fixed permission")
                || normalized.contains("policy fixed permission");
    }

    private void detail(String packageName, MethodChannel.Result result) throws Failure {
        if (closed) throw new Failure("UNAVAILABLE", "应用管理已关闭");
        worker.execute(() -> {
            try {
                Map<String, Object> row = collectInstalledApp(activity, packageName);
                main.post(() -> {
                    if (!closed) result.success(row);
                });
            } catch (Failure failure) {
                main.post(() -> {
                    if (!closed) result.error(failure.code, failure.getMessage(), null);
                });
            } catch (RuntimeException error) {
                main.post(() -> {
                    if (!closed) result.error("APPS", "读取应用信息失败，请重试", null);
                });
            }
        });
    }

    private static final class ApkHandlerStatus {
        final String state;
        final Boolean candidate;
        final String label;
        final String settingsPackage;

        ApkHandlerStatus(String state, Boolean candidate, String label, String settingsPackage) {
            this.state = state;
            this.candidate = candidate;
            this.label = label;
            this.settingsPackage = settingsPackage;
        }

        Map<String, Object> toMap() {
            Map<String, Object> value = new LinkedHashMap<>();
            value.put("state", state);
            value.put("candidate", candidate);
            value.put("label", label);
            return value;
        }
    }

    static Intent apkHandlerProbeIntent(String action) {
        return new Intent(action).setDataAndType(APK_HANDLER_PROBE_URI, APK_MIME);
    }

    private static ComponentName apkReceiver(Context context) {
        return new ComponentName(context.getPackageName(), context.getPackageName() + ".ApkReceiver");
    }

    private static boolean apkReceiverEnabled(Context context) {
        int state = context.getPackageManager().getComponentEnabledSetting(apkReceiver(context));
        return state == PackageManager.COMPONENT_ENABLED_STATE_DEFAULT
                || state == PackageManager.COMPONENT_ENABLED_STATE_ENABLED;
    }

    static Intent apkHandlerSettingsIntent(String packageName) {
        if (AppManagerPolicy.validPackage(packageName)) {
            return new Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS)
                    .setData(Uri.fromParts("package", packageName, null));
        }
        return new Intent(Settings.ACTION_MANAGE_APPLICATIONS_SETTINGS);
    }

    static Intent installPermissionSettingsIntent(Context context) {
        return new Intent(Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES)
                .setData(Uri.fromParts("package", context.getPackageName(), null));
    }

    static Intent installPermissionDetailsIntent(Context context) {
        return new Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS)
                .setData(Uri.fromParts("package", context.getPackageName(), null));
    }

    static boolean launchInstallPermissionSettings(Context context, SettingsLauncher launcher) {
        try {
            if (launcher.launch(installPermissionSettingsIntent(context))) return true;
        } catch (RuntimeException ignored) {
            // Fall back to this app's details when the ROM cannot open the dedicated page.
        }
        try {
            return launcher.launch(installPermissionDetailsIntent(context));
        } catch (RuntimeException ignored) {
            return false;
        }
    }

    private void apkHandlerStatus(MethodChannel.Result result) throws Failure {
        if (closed) throw new Failure("UNAVAILABLE", "应用管理已关闭");
        worker.execute(() -> {
            Map<String, Object> value;
            try {
                value = inspectApkHandler(Intent.ACTION_VIEW).toMap();
                value.put("installRequest", inspectApkHandler(Intent.ACTION_INSTALL_PACKAGE).toMap());
                value.put("canInstall", canRequestPackageInstalls());
                value.put("enabled", apkReceiverEnabled(activity));
                value.put("enhancementSupported", ApkEnhancement.isSupported());
                value.put("enhancementCleanupOnly", ApkEnhancement.cleanupOnly());
            } catch (RuntimeException error) {
                main.post(() -> result.error("APPS", "读取 APK 入口状态失败，请重试", null));
                return;
            }
            Map<String, Object> reply = value;
            main.post(() -> {
                if (!closed) result.success(reply);
                else {
                    Map<String, Object> unknown = unknownApkHandlerStatus().toMap();
                    unknown.put("installRequest", unknownApkHandlerStatus().toMap());
                    unknown.put("canInstall", null);
                    unknown.put("enabled", reply.get("enabled"));
                    unknown.put("enhancementSupported", reply.get("enhancementSupported"));
                    unknown.put("enhancementCleanupOnly", reply.get("enhancementCleanupOnly"));
                    result.success(unknown);
                }
            });
        });
    }

    private void setApkReceiverEnabled(boolean enabled, MethodChannel.Result result) throws Failure {
        if (closed) throw new Failure("UNAVAILABLE", "应用管理已关闭");
        APK_RECEIVER_WORKER.execute(() -> {
            if (closed) {
                main.post(() -> result.error("UNAVAILABLE", "应用管理已关闭", null));
                return;
            }
            try {
                PackageManager manager = activity.getPackageManager();
                manager.setComponentEnabledSetting(apkReceiver(activity), enabled
                                ? PackageManager.COMPONENT_ENABLED_STATE_ENABLED
                                : PackageManager.COMPONENT_ENABLED_STATE_DISABLED,
                        PackageManager.DONT_KILL_APP);
                boolean actual = apkReceiverEnabled(activity);
                main.post(() -> result.success(actual));
            } catch (RuntimeException error) {
                main.post(() -> result.error("APPS", "切换 APK 入口失败，请重试", null));
            }
        });
    }

    private static boolean knownEnhancementOperation(String operation) {
        return "enable".equals(operation) || "inspect".equals(operation)
                || "restore".equals(operation) || "restoreLegacy".equals(operation);
    }

    static boolean enhancementOperationAllowed(String operation, boolean supported, boolean cleanupOnly) {
        if (!knownEnhancementOperation(operation)) return false;
        return supported || (cleanupOnly && !"enable".equals(operation));
    }

    private void apkEnhancement(String operation, MethodChannel.Result result) throws Failure {
        if (closed) throw new Failure("UNAVAILABLE", "应用管理已关闭");
        APK_ENHANCEMENT_WORKER.execute(() -> {
            if (closed) {
                main.post(() -> result.error("UNAVAILABLE", "应用管理已关闭", null));
                return;
            }
            String state;
            try {
                boolean allowed = enhancementOperationAllowed(operation,
                        ApkEnhancement.isSupported(), ApkEnhancement.cleanupOnly());
                if (allowed) {
                    ToolExecutionContext execution = ToolExecutionContext.declare(
                            "apps.apkEnhancement", ToolExecutionContext.Requirement.ROOT);
                    execution.requireRootApkEnhancement();
                    state = ApkEnhancement.run(operation);
                } else {
                    state = "unsupported";
                }
                if (!Arrays.asList("absent", "owned", "legacy", "conflict", "unsupported", "denied", "error")
                        .contains(state)) state = "error";
            } catch (RuntimeException error) {
                state = "error";
            }
            String reply = state;
            main.post(() -> result.success(reply));
        });
    }

    private void openApkHandlerSettings(MethodChannel.Result result) throws Failure {
        if (closed) throw new Failure("UNAVAILABLE", "应用管理已关闭");
        worker.execute(() -> {
            ApkHandlerStatus resolved = inspectApkHandler(Intent.ACTION_VIEW);
            main.post(() -> result.success(!closed && openApkHandlerSettingsOnMain(resolved)));
        });
    }

    private void openInstallPermissionSettings(MethodChannel.Result result) throws Failure {
        if (closed) throw new Failure("UNAVAILABLE", "应用管理已关闭");
        main.post(() -> result.success(!closed && openInstallPermissionSettingsOnMain()));
    }

    private boolean openInstallPermissionSettingsOnMain() {
        if (Looper.myLooper() != Looper.getMainLooper() || activity.isFinishing() || activity.isDestroyed())
            return false;
        return launchInstallPermissionSettings(activity, this::launchSettingsIntent);
    }

    private ApkHandlerStatus inspectApkHandler(String action) {
        PackageManager packageManager;
        try {
            packageManager = activity.getPackageManager();
        } catch (RuntimeException ignored) {
            return unknownApkHandlerStatus();
        }
        Intent probe = apkHandlerProbeIntent(action);
        List<ResolveInfo> candidates = null;
        Boolean candidate = null;
        try {
            candidates = packageManager.queryIntentActivities(probe, PackageManager.MATCH_DEFAULT_ONLY);
            if (candidates != null) candidate = containsPackage(candidates, activity.getPackageName());
        } catch (RuntimeException ignored) {
            // Keep candidate unknown when package visibility or the package manager is unavailable.
        }

        String state = "unknown";
        String label = null;
        String settingsPackage = null;
        try {
            ResolveInfo resolved = packageManager.resolveActivity(probe, PackageManager.MATCH_DEFAULT_ONLY);
            ActivityInfo info = resolved == null ? null : resolved.activityInfo;
            if (info != null && info.packageName != null) {
                Boolean resolverListed = candidates == null ? null : containsComponent(candidates, info);
                state = AppManagerPolicy.apkHandlerState(activity.getPackageName(), info.packageName,
                        info.name, isSystemActivity(packageManager, info), resolverListed);
                if ("self".equals(state) || "other".equals(state)) {
                    settingsPackage = info.packageName;
                    CharSequence resolvedLabel = resolved.loadLabel(packageManager);
                    label = resolvedLabel == null || resolvedLabel.length() == 0
                            ? info.packageName : resolvedLabel.toString();
                }
            }
        } catch (RuntimeException ignored) {
            // An unresolved or opaque proxy is reported as unknown.
        }

        return new ApkHandlerStatus(state, candidate, label, settingsPackage);
    }

    private Boolean canRequestPackageInstalls() {
        try {
            return activity.getPackageManager().canRequestPackageInstalls();
        } catch (RuntimeException ignored) {
            return null;
        }
    }

    private static ApkHandlerStatus unknownApkHandlerStatus() {
        return new ApkHandlerStatus("unknown", null, null, null);
    }

    private static boolean containsPackage(List<ResolveInfo> activities, String packageName) {
        for (ResolveInfo candidate : activities) {
            if (candidate != null && candidate.activityInfo != null
                    && packageName.equals(candidate.activityInfo.packageName)) return true;
        }
        return false;
    }

    private static Boolean containsComponent(List<ResolveInfo> activities, ActivityInfo target) {
        for (ResolveInfo candidate : activities) {
            ActivityInfo info = candidate == null ? null : candidate.activityInfo;
            if (info != null && target.packageName.equals(info.packageName)) {
                if (target.name == null || info.name == null) return null;
                if (target.name.equals(info.name)) return true;
            }
        }
        return false;
    }

    private static boolean isSystemActivity(PackageManager packageManager, ActivityInfo activityInfo) {
        ApplicationInfo appInfo = activityInfo.applicationInfo;
        if (appInfo == null) {
            try {
                appInfo = packageManager.getApplicationInfo(activityInfo.packageName, 0);
            } catch (PackageManager.NameNotFoundException | RuntimeException ignored) {
                return false;
            }
        }
        return (appInfo.flags & (ApplicationInfo.FLAG_SYSTEM | ApplicationInfo.FLAG_UPDATED_SYSTEM_APP)) != 0;
    }

    private boolean openApkHandlerSettingsOnMain(ApkHandlerStatus status) {
        if (Looper.myLooper() != Looper.getMainLooper() || activity.isFinishing() || activity.isDestroyed())
            return false;
        if (status.settingsPackage != null
                && launchSettingsIntent(apkHandlerSettingsIntent(status.settingsPackage))) return true;
        if (launchSettingsIntent(new Intent(Settings.ACTION_MANAGE_APPLICATIONS_SETTINGS))) return true;
        return launchSettingsIntent(new Intent(Settings.ACTION_APPLICATION_SETTINGS));
    }

    private boolean launchSettingsIntent(Intent intent) {
        try {
            activity.startActivity(intent);
            return true;
        } catch (RuntimeException error) {
            return false;
        }
    }

    private void pick(MethodChannel.Result result) throws Failure {
        synchronized (lock) {
            if (closed) throw new Failure("UNAVAILABLE", "应用管理已关闭");
            if (activeOperation != null || importRequest != null || pickerOpen)
                throw new Failure("BUSY", "正在处理其他应用管理操作，请稍候");
            pickerOpen = true;
            pickerResult = result;
        }
        try {
            Intent intent = new Intent(Intent.ACTION_OPEN_DOCUMENT)
                    .addCategory(Intent.CATEGORY_OPENABLE)
                    .setType(APK_MIME)
                    .addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION);
            activity.startActivityForResult(intent, PICK_REQUEST);
        } catch (RuntimeException error) {
            synchronized (lock) {
                if (pickerResult == result) {
                    pickerOpen = false;
                    pickerResult = null;
                }
            }
            result.error("UNAVAILABLE", "无法打开系统文件选择器，请重试", null);
        }
    }

    boolean onActivityResult(int requestCode, int resultCode, Intent data) {
        if (requestCode != PICK_REQUEST) return false;
        MethodChannel.Result result;
        synchronized (lock) {
            if (!pickerOpen) return true;
            pickerOpen = false;
            result = pickerResult;
            pickerResult = null;
        }
        if (result == null) return true;
        if (resultCode != Activity.RESULT_OK || data == null || data.getData() == null) {
            result.success(null);
            return true;
        }
        Uri uri = data.getData();
        String problem = contentUriProblem(uri);
        if (problem != null) {
            result.error("UNSUPPORTED_URI", problem, null);
            return true;
        }
        ImportRequest request;
        Snapshot replaced;
        synchronized (lock) {
            if (closed) return true;
            if (activeOperation != null || importRequest != null) {
                result.error("BUSY", "正在处理其他应用管理操作，请稍候", null);
                return true;
            }
            replaced = snapshot;
            snapshot = null;
            request = new ImportRequest(++importSeq, true, newToken(), result);
            importRequest = request;
        }
        if (replaced != null) scheduleDelete(replaced.file);
        beginImport(request, uri, data.getType(), false);
        return true;
    }

    private void pending(MethodChannel.Result result) throws Failure {
        if (closed) throw new Failure("UNAVAILABLE", "应用管理已关闭");
        Snapshot current = null;
        File expired = null;
        String errorCode = null, errorMessage = null;
        synchronized (lock) {
            if (importRequest != null && !importRequest.pick) {
                pendingWaiters.add(result);
                return;
            }
            if (pendingErrorCode != null) {
                errorCode = pendingErrorCode;
                errorMessage = pendingErrorMessage;
                pendingErrorCode = null;
                pendingErrorMessage = null;
            } else {
                current = snapshot;
                if (current != null && activeOperation == null
                        && SystemClock.elapsedRealtime() - current.created > TOKEN_TTL_MS) {
                    expired = current.file;
                    snapshot = null;
                    current = null;
                }
            }
        }
        if (expired != null) scheduleDelete(expired);
        if (errorCode != null) result.error(errorCode, errorMessage, null);
        else if (current == null) result.success(null);
        else result.success(previewMap(current));
    }

    private void importProgress(MethodChannel.Result result) {
        Map<String, Object> progress = null;
        synchronized (lock) {
            ImportRequest current = importRequest;
            if (!closed && current != null) {
                progress = new LinkedHashMap<>();
                progress.put("id", current.token);
                progress.put("pick", current.pick);
                progress.put("bytes", current.bytes);
                progress.put("total", current.total);
                progress.put("stage", current.stage);
            }
        }
        result.success(progress);
    }

    private void cancelImport(String id, MethodChannel.Result result) {
        ImportRequest current;
        synchronized (lock) {
            current = importRequest != null && importRequest.token.equals(id) ? importRequest : null;
        }
        result.success(current != null && terminateImport(current, null, true));
    }

    private void continueImport(String id, MethodChannel.Result result) {
        ImportRequest current;
        synchronized (lock) {
            current = importRequest != null && importRequest.token.equals(id) ? importRequest : null;
        }
        result.success(current != null && current.continueImport());
    }

    private boolean terminateImport(ImportRequest request, Failure failure, boolean userCancelled) {
        List<MethodChannel.Result> waiters = new ArrayList<>();
        boolean stale;
        synchronized (lock) {
            stale = importRequest != request;
            if (!stale) {
                importRequest = null;
                importSeq++;
                if (userCancelled) {
                    pendingErrorCode = null;
                    pendingErrorMessage = null;
                } else if (!request.pick && pendingWaiters.isEmpty() && failure != null) {
                    pendingErrorCode = failure.code;
                    pendingErrorMessage = failure.getMessage();
                } else if (!request.pick && failure != null) {
                    pendingErrorCode = null;
                    pendingErrorMessage = null;
                }
                waiters.addAll(pendingWaiters);
                pendingWaiters.clear();
            }
        }
        if (stale) return false;
        request.cancel();
        scheduleDelete(new File(cacheDir, request.token + ".partial"));
        scheduleDelete(new File(cacheDir, request.token + ".apk"));
        scheduleCloseResources(request);
        Runnable deliver = () -> {
            if (request.pick && request.pickerResult != null) {
                if (userCancelled) request.pickerResult.success(null);
                else if (failure != null) request.pickerResult.error(failure.code, failure.getMessage(), null);
            }
            if (!request.pick) {
                for (MethodChannel.Result waiter : waiters) {
                    if (userCancelled) waiter.success(null);
                    else if (failure != null) waiter.error(failure.code, failure.getMessage(), null);
                    else waiter.success(null);
                }
            }
        };
        if (Looper.myLooper() == Looper.getMainLooper()) deliver.run();
        else main.post(deliver);
        return true;
    }

    private void scheduleCloseResources(ImportRequest request) {
        try {
            SIGNAL_CANCELLER.execute(request::cancelSignal);
        } catch (RejectedExecutionException ignored) {
            // Keep signal cancellation off the caller thread during shutdown.
        }
        try {
            STREAM_CLOSER.execute(request::closeInput);
        } catch (RejectedExecutionException ignored) {
            // The process is shutting down; the import worker also closes both streams in finally.
        }
        try {
            STREAM_CLOSER.execute(request::closeOutput);
        } catch (RejectedExecutionException ignored) {
            // The process is shutting down; the import worker also closes both streams in finally.
        }
    }

    private void install(String token, boolean root, MethodChannel.Result result) {
        Snapshot selected;
        synchronized (lock) {
            if (closed) {
                result.success(failure("UNAVAILABLE", "应用管理已关闭"));
                return;
            }
            if (activeOperation != null || importRequest != null || pickerOpen) {
                result.success(failure("BUSY", "正在处理其他应用管理操作，请稍候再试"));
                return;
            }
            Snapshot current = snapshot;
            if (current == null || !current.token.equals(token)) {
                result.success(failure("TOKEN_UNKNOWN", "APK 预览不存在或已失效，请重新选择 APK"));
                return;
            }
            if (SystemClock.elapsedRealtime() - current.created > TOKEN_TTL_MS) {
                snapshot = null;
                scheduleDelete(current.file);
                result.success(failure("TOKEN_EXPIRED", "APK 预览已过期，请重新选择 APK"));
                return;
            }
            selected = current;
        }
        if (!selected.signatureValid) {
            result.success(failure("INVALID_SIGNATURE", "APK 签名无效，无法安装"));
            return;
        }
        if (!selected.signatureCompatible) {
            result.success(failure("SIGNATURE_MISMATCH", selected.signature));
            return;
        }
        if (!selected.compatible) {
            result.success(failure("INCOMPATIBLE", selected.compatibility));
            return;
        }
        if (root && !rootAccess.isAuthorized()) {
            result.success(failure("ROOT_REQUIRED", "Root 尚未授权，请先在概览中授权 Root 或选择系统安装"));
            return;
        }
        if (!root && !activity.getPackageManager().canRequestPackageInstalls()) {
            result.success(failure("PERMISSION_REQUIRED", "请先允许 ctOS 安装未知应用，授权后重试"));
            return;
        }
        if (!receiverRegistered) {
            result.success(failure("UNAVAILABLE", "系统安装回调不可用，请重启应用后重试"));
            return;
        }
        Operation operation = new Operation(root ? OperationKind.ROOT_INSTALL : OperationKind.SYSTEM_INSTALL,
                selected, token, null, result);
        synchronized (lock) {
            if (activeOperation != null) {
                result.success(failure("BUSY", "正在处理其他应用管理操作，请稍候再试"));
                return;
            }
            activeOperation = operation;
        }
        ExecutorService executor = operation.kind == OperationKind.ROOT_INSTALL ? rootWorker : worker;
        executor.execute(() -> {
            if (operation.kind == OperationKind.ROOT_INSTALL) runRootInstall(operation);
            else runSystemInstall(operation);
        });
    }

    private void uninstall(String packageName, MethodChannel.Result result) {
        if (packageName.equals(activity.getPackageName())) {
            result.success(failure("PROTECTED", "不能卸载 ctOS 自身"));
            return;
        }
        Operation operation = new Operation(OperationKind.UNINSTALL, null, null, packageName, result);
        synchronized (lock) {
            if (closed) {
                result.success(failure("UNAVAILABLE", "应用管理已关闭"));
                return;
            }
            if (activeOperation != null || importRequest != null || pickerOpen) {
                result.success(failure("BUSY", "正在处理其他应用管理操作，请稍候再试"));
                return;
            }
            if (!receiverRegistered) {
                result.success(failure("UNAVAILABLE", "系统卸载回调不可用，请重启应用后重试"));
                return;
            }
            activeOperation = operation;
        }
        worker.execute(() -> runUninstall(operation));
    }

    private void discard(String token, MethodChannel.Result result) throws Failure {
        if (closed) throw new Failure("UNAVAILABLE", "应用管理已关闭");
        Snapshot deleted = null;
        synchronized (lock) {
            if (activeOperation != null && token.equals(activeOperation.token))
                throw new Failure("BUSY", "正在处理该 APK，完成后再清理");
            if (snapshot != null && snapshot.token.equals(token)) {
                deleted = snapshot;
                snapshot = null;
            }
        }
        if (deleted == null) {
            result.success(null);
            return;
        }
        File file = deleted.file;
        worker.execute(() -> {
            deleteQuietly(file);
            main.post(() -> {
                if (!closed) result.success(null);
            });
        });
    }

    private void beginImport(ImportRequest request, Uri uri, String declaredMime, boolean requireMime) {
        ScheduledFuture<?> timeout = importWatchdog.scheduleWithFixedDelay(() -> {
            if (importIsCurrent(request)
                    && request.isStalled(SystemClock.elapsedRealtime())) {
                String message = "check".equals(request.stage)
                        ? "APK 本地检查超过 5 分钟，已停止并清理临时文件"
                        : "APK 外部读取 30 秒没有进展，已停止并清理临时文件";
                terminateImport(request, new Failure("TIMEOUT", message), false);
            }
        }, 1, 1, TimeUnit.SECONDS);
        request.setTimeout(timeout);
        try {
            request.setFuture(importWorker.submit(() -> {
                try {
                    Snapshot parsed = importUri(uri, declaredMime, requireMime, request);
                    main.post(() -> finishImport(request, parsed, null));
                } catch (Failure failure) {
                    main.post(() -> finishImport(request, null, failure));
                } catch (RuntimeException error) {
                    main.post(() -> finishImport(request, null,
                            new Failure("INVALID_APK", "APK 文件损坏或无法读取")));
                }
            }));
        } catch (RejectedExecutionException busy) {
            main.post(() -> finishImport(request, null,
                    new Failure("BUSY", "APK 导入通道繁忙，请稍后重试")));
        }
    }

    private void finishImport(ImportRequest request, Snapshot parsed, Failure failure) {
        Snapshot replaced = null;
        List<MethodChannel.Result> waiters = new ArrayList<>();
        String errorCode = null, errorMessage = null;
        boolean stale;
        synchronized (lock) {
            stale = closed || importRequest != request;
            if (!stale) {
                request.cancelTimeout();
                importRequest = null;
                if (failure != null) {
                    if (!request.pick) {
                        pendingErrorCode = failure.code;
                        pendingErrorMessage = failure.getMessage();
                        waiters.addAll(pendingWaiters);
                        pendingWaiters.clear();
                        if (!waiters.isEmpty()) {
                            pendingErrorCode = null;
                            pendingErrorMessage = null;
                        }
                        errorCode = failure.code;
                        errorMessage = failure.getMessage();
                    }
                } else {
                    replaced = snapshot;
                    snapshot = parsed;
                    pendingErrorCode = null;
                    pendingErrorMessage = null;
                    if (!request.pick) {
                        waiters.addAll(pendingWaiters);
                        pendingWaiters.clear();
                    }
                }
            }
        }
        if (stale) {
            if (parsed != null) scheduleDelete(parsed.file);
            return;
        }
        if (replaced != null && replaced != parsed) scheduleDelete(replaced.file);
        if (request.pick) {
            if (failure != null) request.pickerResult.error(failure.code, failure.getMessage(), null);
            else request.pickerResult.success(previewMap(parsed));
            return;
        }
        if (failure != null) {
            for (MethodChannel.Result waiter : waiters) waiter.error(errorCode, errorMessage, null);
            return;
        }
        for (MethodChannel.Result waiter : waiters) waiter.success(previewMap(parsed));
    }

    boolean handleIntent(Intent intent, boolean warm) {
        if (intent == null || (!Intent.ACTION_VIEW.equals(intent.getAction())
                && !Intent.ACTION_INSTALL_PACKAGE.equals(intent.getAction()))) return false;
        try {
            if (!apkReceiverEnabled(activity)) return true;
        } catch (RuntimeException error) {
            // Do not import an external request when its switch cannot be checked.
            return true;
        }
        Uri uri = intent.getData();
        String declaredMime = intent.getType();
        if (closed) return true;
        ImportRequest previous;
        synchronized (lock) {
            if (activeOperation != null || pickerOpen || (importRequest != null && importRequest.pick)) {
                pendingErrorCode = "BUSY";
                pendingErrorMessage = "正在处理其他应用管理操作，暂时无法预览新文件";
                if (warm) main.post(this::notifyIncoming);
                return true;
            }
            previous = importRequest;
        }
        String problem = contentUriProblem(uri);
        if (problem != null) {
            if (previous != null) {
                terminateImport(previous, new Failure("UNSUPPORTED_URI", problem), false);
                if (warm) notifyIncoming();
            } else rejectIncoming("UNSUPPORTED_URI", problem, warm);
            return true;
        }
        if (declaredMime != null && !declaredMime.isEmpty() && !APK_MIME.equals(declaredMime)) {
            Failure failure = new Failure("UNSUPPORTED_TYPE", "仅支持标准 APK 类型的文件");
            if (previous != null) {
                terminateImport(previous, failure, false);
                if (warm) notifyIncoming();
            } else rejectIncoming(failure.code, failure.getMessage(), warm);
            return true;
        }
        if (previous != null) terminateImport(previous, null, true);
        Snapshot replaced;
        ImportRequest request;
        synchronized (lock) {
            if (closed) return true;
            replaced = snapshot;
            snapshot = null;
            request = new ImportRequest(++importSeq, false, newToken(), null);
            importRequest = request;
            pendingErrorCode = null;
            pendingErrorMessage = null;
        }
        if (replaced != null) scheduleDelete(replaced.file);
        beginImport(request, uri, declaredMime, true);
        if (warm) notifyIncoming();
        return true;
    }

    private String contentUriProblem(Uri uri) {
        if (uri == null) return "未提供有效的 APK 文件地址";
        if (!"content".equals(uri.getScheme())) return "仅支持系统提供的 content:// APK 文件";
        String authority = uri.getAuthority();
        String text = uri.toString();
        if (authority == null || authority.isEmpty() || text.length() > 4096 || text.indexOf('\0') >= 0)
            return "APK 文件地址无效或过长";
        return null;
    }

    private void rejectIncoming(String code, String message, boolean warm) {
        List<MethodChannel.Result> waiters = new ArrayList<>();
        Snapshot replaced = null;
        synchronized (lock) {
            if (closed) return;
            importSeq++;
            importRequest = null;
            replaced = snapshot;
            snapshot = null;
            pendingErrorCode = code;
            pendingErrorMessage = message;
            waiters.addAll(pendingWaiters);
            pendingWaiters.clear();
            if (!waiters.isEmpty()) {
                pendingErrorCode = null;
                pendingErrorMessage = null;
            }
        }
        if (replaced != null) scheduleDelete(replaced.file);
        for (MethodChannel.Result waiter : waiters) waiter.error(code, message, null);
        if (warm) notifyIncoming();
    }

    private void notifyIncoming() {
        if (closed || channel == null) return;
        try {
            channel.invokeMethod("incoming", null);
        } catch (RuntimeException ignored) { /* The Flutter page will also query pending on startup. */ }
    }

    private void onPackageResult(Intent intent) {
        if (intent == null || closed) return;
        String action = intent.getAction();
        if (!ACTION_INSTALL_RESULT.equals(action) && !ACTION_UNINSTALL_RESULT.equals(action)) return;
        if (intent.getPackage() != null && !activity.getPackageName().equals(intent.getPackage())) return;
        Operation operation;
        synchronized (lock) {
            operation = activeOperation;
        }
        if (operation == null) return;
        if (!callbackUri(operation).equals(intent.getDataString())) return;
        if (ACTION_INSTALL_RESULT.equals(action)) {
            if (operation.kind != OperationKind.SYSTEM_INSTALL) return;
            int sessionId = intent.getIntExtra(PackageInstaller.EXTRA_SESSION_ID, -1);
            if (sessionId < 0 || sessionId != operation.sessionId) return;
            String packageExtra = intent.getStringExtra(PackageInstaller.EXTRA_PACKAGE_NAME);
            if (packageExtra != null && !packageExtra.equals(operation.snapshot.candidate.packageName)) return;
        } else {
            if (operation.kind != OperationKind.UNINSTALL) return;
            String packageExtra = intent.getStringExtra(PackageInstaller.EXTRA_PACKAGE_NAME);
            if (packageExtra != null && !packageExtra.equals(operation.packageName)) return;
        }
        int status = intent.getIntExtra(PackageInstaller.EXTRA_STATUS, PackageInstaller.STATUS_FAILURE);
        if (status == PackageInstaller.STATUS_PENDING_USER_ACTION) {
            Intent confirm = parcelableIntent(intent, Intent.EXTRA_INTENT);
            String code = operation.kind == OperationKind.SYSTEM_INSTALL ? "INSTALL_FAILED" : "UNINSTALL_FAILED";
            if (confirm == null) {
                if (operation.kind == OperationKind.SYSTEM_INSTALL && operation.sessionId >= 0)
                    abandonSession(operation.sessionId);
                finishOperation(operation, failure(code, "系统未返回应用确认界面，请重试"));
                return;
            }
            try {
                activity.startActivity(confirm);
            } catch (RuntimeException error) {
                if (operation.kind == OperationKind.SYSTEM_INSTALL && operation.sessionId >= 0)
                    abandonSession(operation.sessionId);
                finishOperation(operation, failure(code, "无法打开系统确认界面，请重试"));
            }
            return;
        }
        String detail = intent.getStringExtra(PackageInstaller.EXTRA_STATUS_MESSAGE);
        boolean installing = operation.kind == OperationKind.SYSTEM_INSTALL;
        if (!installing || status != PackageInstaller.STATUS_SUCCESS) {
            if (operation.kind == OperationKind.SYSTEM_INSTALL && operation.sessionId >= 0)
                abandonSession(operation.sessionId);
        }
        finishOperation(operation, statusResult(status, detail, installing));
    }

    @SuppressWarnings("deprecation")
    private static Intent parcelableIntent(Intent source, String key) {
        if (Build.VERSION.SDK_INT >= 33) return source.getParcelableExtra(key, Intent.class);
        return source.getParcelableExtra(key);
    }

    private void runSystemInstall(Operation operation) {
        Snapshot selected = operation.snapshot;
        if (!AppManagerPolicy.validApkSize(selected.size) || !selected.file.isFile()
                || selected.file.length() != selected.size) {
            postFinish(operation, failure("TOKEN_EXPIRED", "APK 预览文件已不可用，请重新选择 APK"));
            return;
        }
        PackageInstaller installer = null;
        int sessionId = -1;
        boolean committed = false;
        try {
            requireInstallStagingSpace(selected);
            installer = activity.getPackageManager().getPackageInstaller();
            PackageInstaller.SessionParams params = new PackageInstaller.SessionParams(
                    PackageInstaller.SessionParams.MODE_FULL_INSTALL);
            params.setSize(selected.size);
            sessionId = installer.createSession(params);
            operation.sessionId = sessionId;
            synchronized (lock) {
                if (closed) throw new Failure("CANCELLED", "应用管理已关闭");
            }
            PackageInstaller.Session session = installer.openSession(sessionId);
            try {
                MessageDigest digest = MessageDigest.getInstance("SHA-256");
                long copied = 0;
                try (InputStream input = new FileInputStream(selected.file);
                     OutputStream output = session.openWrite("base.apk", 0, selected.size)) {
                    if (output == null) throw new IOException("Cannot open installer session output");
                    byte[] buffer = new byte[64 * 1024];
                    int count;
                    while ((count = input.read(buffer)) != -1) {
                        if (count == 0) continue;
                        if (count > selected.size - copied)
                            throw new Failure("TOKEN_EXPIRED", "APK 预览快照已变化，请重新选择 APK");
                        copied += count;
                        digest.update(buffer, 0, count);
                        output.write(buffer, 0, count);
                    }
                    output.flush();
                    session.fsync(output);
                }
                if (copied != selected.size || !MessageDigest.isEqual(digest.digest(), selected.digest))
                    throw new Failure("TOKEN_EXPIRED", "APK 预览快照已变化，请重新选择 APK");
                synchronized (lock) {
                    if (closed) throw new Failure("CANCELLED", "应用管理已关闭");
                }
                PendingIntent callback = broadcastPendingIntent(ACTION_INSTALL_RESULT, operation);
                session.commit(callback.getIntentSender());
                committed = true;
            } finally {
                try { session.close(); } catch (Exception ignored) { }
                if (!committed) abandonSession(sessionId);
            }
        } catch (Failure failure) {
            if (sessionId >= 0 && !committed) abandonSession(sessionId);
            postFinish(operation, failure(failure.code, failure.getMessage()));
        } catch (FileNotFoundException missing) {
            if (sessionId >= 0 && !committed) abandonSession(sessionId);
            postFinish(operation, failure("TOKEN_EXPIRED", "APK 预览文件已不可用，请重新选择 APK"));
        } catch (Exception | Error error) {
            if (sessionId >= 0 && !committed) abandonSession(sessionId);
            postFinish(operation, failure("INSTALL_FAILED", "系统安装请求失败，请检查存储空间和系统安装权限后重试"));
        }
    }

    private void runRootInstall(Operation operation) {
        Snapshot selected = operation.snapshot;
        if (!AppManagerPolicy.validApkSize(selected.size) || !selected.file.isFile()
                || selected.file.length() != selected.size) {
            postFinish(operation, failure("TOKEN_EXPIRED", "APK 预览文件已不可用，请重新选择 APK"));
            return;
        }
        try {
            requireInstallStagingSpace(selected);
            ownedSnapshotPath(activity, selected.file);
            if (!snapshotIntegrityMatches(selected))
                throw new Failure("TOKEN_EXPIRED", "APK 预览快照已变化，请重新选择 APK");
            int userId = android.os.Process.myUid() / 100000;
            RootCommandResult result = rootAccess.installApk(selected.file, selected.size, userId);
            if (result == null) {
                postFinish(operation, failure("ROOT_FAILED", "Root 安装未返回结果"));
            } else if (result.timedOut) {
                postFinish(operation, failure("ROOT_TIMEOUT", "Root 安装超时，结果未知；请稍后核对应用状态，不要重复安装"));
            } else if (result.exit == 0 && result.output.contains("Success")) {
                postFinish(operation, success("Root 安装成功", "OK"));
            } else {
                postFinish(operation, rootFailure(result.output));
            }
        } catch (Failure failure) {
            postFinish(operation, failure(failure.code, failure.getMessage()));
        } catch (FileNotFoundException missing) {
            postFinish(operation, failure("TOKEN_EXPIRED", "APK 预览文件已不可用，请重新选择 APK"));
        } catch (SecurityException invalidPath) {
            postFinish(operation, failure("TOKEN_EXPIRED", "APK 预览快照无效，请重新选择 APK"));
        } catch (Exception error) {
            postFinish(operation, failure("ROOT_FAILED", "Root 安装失败，请确认 Root 授权有效后重试"));
        }
    }

    private void requireInstallStagingSpace(Snapshot selected) throws Failure {
        File stagingDirectory = selected.file.getParentFile();
        long available;
        try {
            if (stagingDirectory == null || !stagingDirectory.isDirectory())
                throw new SecurityException("APK staging directory is unavailable");
            available = availableBytes(stagingDirectory);
        } catch (RuntimeException unavailable) {
            throw new Failure("STORAGE", "无法检查安装暂存空间，请稍后重试");
        }
        if (!AppManagerPolicy.hasInstallStagingSpace(available, selected.size))
            throw new Failure("STORAGE", "安装暂存空间不足，请清理空间后重试");
    }

    private static boolean snapshotIntegrityMatches(Snapshot selected) throws Exception {
        if (!AppManagerPolicy.validApkSize(selected.size) || !selected.file.isFile()) return false;
        MessageDigest digest = MessageDigest.getInstance("SHA-256");
        long count = 0;
        try (InputStream input = new FileInputStream(selected.file)) {
            byte[] buffer = new byte[64 * 1024];
            int read;
            while ((read = input.read(buffer)) != -1) {
                if (read == 0) continue;
                if (read > selected.size - count) return false;
                count += read;
                digest.update(buffer, 0, read);
            }
        }
        return count == selected.size && MessageDigest.isEqual(digest.digest(), selected.digest);
    }

    private void runUninstall(Operation operation) {
        try {
            PackageManager manager = activity.getPackageManager();
            try {
                installedPackageInfo(manager, operation.packageName, 0);
            } catch (PackageManager.NameNotFoundException absent) {
                postFinish(operation, failure("NOT_FOUND", "应用未安装或当前用户不可见"));
                return;
            }
            PackageInstaller installer = manager.getPackageInstaller();
            PendingIntent callback = broadcastPendingIntent(ACTION_UNINSTALL_RESULT, operation);
            installer.uninstall(operation.packageName, callback.getIntentSender());
        } catch (RuntimeException error) {
            postFinish(operation, failure("UNINSTALL_FAILED", "无法发起系统卸载，请重试"));
        }
    }

    private PendingIntent broadcastPendingIntent(String action, Operation operation) {
        Intent intent = new Intent(action)
                .setPackage(activity.getPackageName())
                .setData(Uri.parse(callbackUri(operation)));
        int flags = PendingIntent.FLAG_UPDATE_CURRENT;
        if (Build.VERSION.SDK_INT >= 31) flags |= PendingIntent.FLAG_MUTABLE;
        int requestCode = pendingRequestCode.incrementAndGet();
        if (requestCode <= 0) requestCode = 1;
        return PendingIntent.getBroadcast(activity, requestCode, intent, flags);
    }

    private static String callbackUri(Operation operation) {
        return "ctos://apps/result/" + operation.callbackNonce;
    }

    private void abandonSession(int sessionId) {
        if (sessionId < 0) return;
        try { activity.getPackageManager().getPackageInstaller().abandonSession(sessionId); }
        catch (RuntimeException ignored) { /* Already committed, abandoned or expired sessions are harmless. */ }
    }

    private void postFinish(Operation operation, Map<String, Object> outcome) {
        main.post(() -> finishOperation(operation, outcome));
    }

    private void finishOperation(Operation operation, Map<String, Object> outcome) {
        synchronized (lock) {
            if (activeOperation != operation) return;
            activeOperation = null;
        }
        if (!closed && operation.result != null) operation.result.success(outcome);
    }

    private static Map<String, Object> statusResult(int status, String detail, boolean installing) {
        String rawDetail = detail == null ? "" : detail;
        String suffix = rawDetail.trim();
        if (!suffix.isEmpty()) {
            suffix = sanitizeText(suffix, 160);
            suffix = suffix.isEmpty() ? "" : "（" + suffix + "）";
        }
        if (installing && status != PackageInstaller.STATUS_SUCCESS) {
            if (rawDetail.contains("VERSION_DOWNGRADE"))
                return failure("VERSION_DOWNGRADE", "系统拒绝版本降级，请使用已授权 Root 安装或选择更高版本" + suffix);
            if (rawDetail.contains("UPDATE_INCOMPATIBLE") || rawDetail.contains("SHARED_USER_INCOMPATIBLE"))
                return failure("SIGNATURE_MISMATCH", "签名或已安装版本不兼容，不能覆盖安装" + suffix);
        }
        switch (status) {
            case PackageInstaller.STATUS_SUCCESS:
                return success(installing ? "安装成功" : "卸载成功", "OK");
            case PackageInstaller.STATUS_FAILURE_ABORTED:
                return failure("CANCELLED", (installing ? "已取消安装" : "已取消卸载") + suffix);
            case PackageInstaller.STATUS_FAILURE_BLOCKED:
                return failure("BLOCKED", (installing
                        ? "系统阻止了安装，请检查安装未知应用授权后重试"
                        : "系统阻止了卸载") + suffix);
            case PackageInstaller.STATUS_FAILURE_INVALID:
                return failure("INVALID_APK", (installing ? "APK 文件无效或已损坏" : "卸载请求无效") + suffix);
            case PackageInstaller.STATUS_FAILURE_CONFLICT:
                return failure("CONFLICT", (installing
                        ? "安装冲突：包名或签名与已安装应用不一致"
                        : "卸载冲突") + suffix);
            case PackageInstaller.STATUS_FAILURE_STORAGE:
                return failure("STORAGE", "存储空间不足，无法完成操作" + suffix);
            case PackageInstaller.STATUS_FAILURE_INCOMPATIBLE:
                return failure("INCOMPATIBLE", "应用与当前系统不兼容" + suffix);
            case PackageInstaller.STATUS_FAILURE:
            default:
                return failure("FAILED", (installing ? "安装失败" : "卸载失败") + suffix);
        }
    }

    private static Map<String, Object> rootFailure(String output) {
        String text = output == null ? "" : output;
        Matcher matcher = PM_FAILURE.matcher(text);
        String code = matcher.find() ? matcher.group(1) : null;
        if (code != null) {
            if (code.contains("UPDATE_INCOMPATIBLE") || code.contains("SHARED_USER_INCOMPATIBLE"))
                return failure("SIGNATURE_MISMATCH", "Root 安装失败：签名或共享用户与已安装应用不兼容");
            if (code.contains("VERSION_DOWNGRADE"))
                return failure("VERSION_DOWNGRADE", "Root 安装失败：系统拒绝了版本降级");
            if (code.contains("INSUFFICIENT_STORAGE"))
                return failure("STORAGE", "Root 安装失败：存储空间不足");
            if (code.contains("INVALID_APK") || code.contains("PARSE_FAILED") || code.contains("INVALID"))
                return failure("INVALID_APK", "Root 安装失败：APK 无效或已损坏");
            if (code.contains("USER_RESTRICTED") || code.contains("BLOCKED") || code.contains("VERIFICATION"))
                return failure("BLOCKED", "Root 安装失败：系统阻止了安装");
            return failure("ROOT_FAILED", "Root 安装失败（" + code + "）");
        }
        return failure("ROOT_FAILED", "Root 安装失败，请确认 Root 授权和系统状态后重试");
    }

    private Map<String, Object> previewMap(Snapshot selected) {
        Map<String, Object> map = selected.candidate.toMap();
        map.put("token", selected.token);
        map.put("installed", selected.installed == null ? null : selected.installed.toMap());
        map.put("signature", selected.signature);
        map.put("compatibility", selected.compatibility);
        map.put("signatureValid", selected.signatureValid);
        map.put("signatureCompatible", selected.signatureCompatible);
        map.put("compatible", selected.compatible);
        map.put("rootAvailable", rootAccess.isAuthorized());
        map.put("minSdk", selected.minSdk);
        map.put("abis", new ArrayList<>(selected.abis));
        map.put("size", selected.size);
        return map;
    }

    private static Map<String, Object> success(String message, String code) {
        return outcome(true, message, code);
    }

    private static Map<String, Object> failure(String code, String message) {
        return outcome(false, message, code);
    }

    private static Map<String, Object> outcome(boolean ok, String message, String code) {
        Map<String, Object> map = new LinkedHashMap<>();
        map.put("ok", ok);
        map.put("message", sanitizeText(message, 512));
        map.put("code", sanitizeText(code, 128));
        return map;
    }

    private static Map<String, Object> permissionOutcome(boolean ok, String code, String message,
            Boolean granted) {
        Map<String, Object> map = new LinkedHashMap<>();
        map.put("ok", ok);
        map.put("code", sanitizeText(code, 128));
        map.put("message", sanitizeText(message, 512));
        if (granted != null) map.put("granted", granted);
        return map;
    }

    private String newToken() {
        return UUID.randomUUID().toString().replace("-", "");
    }

    private void scheduleDelete(File file) {
        if (file == null) return;
        try {
            CLEANUP.execute(() -> deleteQuietly(file));
        } catch (RejectedExecutionException ignored) {
            deleteQuietly(file);
        }
    }

    private static void deleteQuietly(File file) {
        if (file == null) return;
        try { if (file.exists()) file.delete(); } catch (RuntimeException ignored) { }
    }

    private static ThreadFactory daemonThreadFactory(String name) {
        AtomicInteger sequence = new AtomicInteger();
        return task -> {
            Thread thread = new Thread(task, name + "-" + sequence.incrementAndGet());
            thread.setDaemon(true);
            return thread;
        };
    }

    private void cleanupOrphans() {
        try {
            if (!cacheDir.isDirectory()) {
                cacheDir.mkdirs();
                return;
            }
            File[] children = cacheDir.listFiles();
            if (children == null) return;
            for (File child : children) {
                String name = child.getName();
                if (child.isFile() && (AppManagerPolicy.validSnapshotName(name) || name.matches("[a-f0-9]{32}\\.partial")))
                    deleteQuietly(child);
            }
        } catch (RuntimeException ignored) { }
    }

    private Snapshot importUri(Uri uri, String declaredMime, boolean requireMime, ImportRequest request)
            throws Failure {
        if (requireMime) {
            if (declaredMime != null && !declaredMime.isEmpty()) {
                if (!APK_MIME.equals(declaredMime))
                    throw new Failure("UNSUPPORTED_TYPE", "所选文件不是 APK 安装包");
            } else {
                String resolved;
                try { resolved = resolver.getType(uri); }
                catch (SecurityException error) {
                    throw new Failure("PERMISSION_DENIED", "没有读取所选 APK 的权限，请重新选择文件");
                } catch (RuntimeException error) {
                    throw new Failure("UNSUPPORTED_URI", "无法识别所选文件类型");
                }
                if (!APK_MIME.equals(resolved))
                    throw new Failure("UNSUPPORTED_TYPE", "所选文件不是 APK 安装包");
            }
        }
        try {
            cacheCleanupFinished.await();
        } catch (InterruptedException interrupted) {
            Thread.currentThread().interrupt();
            throw new Failure("CANCELLED", "APK 读取已取消，请重新选择文件");
        }
        File root;
        try {
            root = cacheDir.getCanonicalFile();
            if (!root.isDirectory() && !root.mkdirs()) throw new IOException("Cannot create cache directory");
        } catch (IOException | SecurityException error) {
            throw new Failure("STORAGE", "无法创建 APK 临时缓存目录，请检查存储空间和写入权限");
        }
        File temporary = new File(root, request.token + ".partial");
        File target = new File(root, request.token + ".apk");
        MessageDigest digest;
        long total = 0;
        try {
            digest = MessageDigest.getInstance("SHA-256");
            long reserve;
            long initialAvailable;
            try {
                reserve = AppManagerPolicy.snapshotSpaceReserve(root.getTotalSpace());
                initialAvailable = availableBytes(root);
            } catch (RuntimeException unavailable) {
                throw new Failure("STORAGE", "无法检查 APK 临时缓存空间，请检查存储后重试");
            }
            if (initialAvailable < reserve)
                throw new Failure("STORAGE", "可用空间不足以保留系统安全余量，请清理空间后重试");
            long initialNetSpace = initialAvailable - reserve;
            long reportedSize = reportedSize(uri, request.cancellationSignal);
            request.setReportedSize(reportedSize);
            if (AppManagerPolicy.importSizeExceedsNetSpace(reportedSize, initialNetSpace))
                throw new Failure("STORAGE", "APK 声明大小超过当前可用暂存空间，请清理空间后重试");
            if (!importIsCurrent(request))
                throw new Failure("CANCELLED", "APK 读取已取消，请重新选择文件");

            InputStream opened = openUri(uri, request.cancellationSignal);
            request.attachInput(opened);
            try (InputStream input = opened) {
                total = AppManagerPolicy.copySnapshot(input, temporary, digest, () -> availableBytes(root),
                        reserve, new AppManagerPolicy.SnapshotCopyControl() {
                            @Override public boolean isCurrent() { return importIsCurrent(request); }

                            @Override public void beforeWrite(long nextBytes)
                                    throws AppManagerPolicy.SnapshotCopyException {
                                if (reportedSize <= 0 || nextBytes > reportedSize)
                                    request.markReportedSizeUnknown();
                                if (AppManagerPolicy.needsImportSizeConfirmation(reportedSize, nextBytes,
                                        initialNetSpace, request.isSizeMismatchConfirmed())) {
                                    request.awaitConfirmation();
                                    request.confirmSizeMismatch();
                                }
                            }

                            @Override public void onProgress(long copiedBytes) {
                                request.recordProgress(copiedBytes);
                            }

                            @Override public void outputOpened(OutputStream output) {
                                request.attachOutput(output);
                            }

                            @Override public void outputClosed(OutputStream output) {
                                request.detachOutput(output);
                            }
                        });
            } catch (AppManagerPolicy.SnapshotCopyException error) {
                throw new Failure(error.code, error.getMessage());
            } catch (SecurityException error) {
                deleteQuietly(temporary);
                throw new Failure("PERMISSION_DENIED", "没有读取所选 APK 的权限，请重新选择文件");
            } catch (IOException error) {
                deleteQuietly(temporary);
                throw new Failure("IO", "读取或关闭 APK 文件失败，请重新选择文件后重试");
            } finally {
                request.detachInput(opened);
            }
            if (!importIsCurrent(request)) {
                deleteQuietly(temporary);
                throw new Failure("CANCELLED", "APK 读取已取消，请重新选择文件");
            }
            if (total <= 0) {
                deleteQuietly(temporary);
                throw new Failure("INVALID_APK", "APK 文件为空或已损坏");
            }
            if (!target.getParentFile().equals(root)) {
                deleteQuietly(temporary);
                throw new Failure("IO", "APK 临时缓存路径无效");
            }
            try {
                Files.move(temporary.toPath(), target.toPath(), StandardCopyOption.REPLACE_EXISTING);
            } catch (IOException | SecurityException error) {
                deleteQuietly(temporary);
                throw new Failure("STORAGE", "保存 APK 临时副本失败，请检查存储空间和写入权限后重试");
            }
            if (!importIsCurrent(request)) {
                deleteQuietly(target);
                throw new Failure("CANCELLED", "APK 读取已取消，请重新选择文件");
            }
            request.beginCheck(total);
            boolean parsed = false;
            try {
                Snapshot result = parseSnapshot(activity, target, request.token, total, digest.digest());
                parsed = true;
                return result;
            } catch (RuntimeException error) {
                throw new Failure("INVALID_APK", "APK 文件损坏或不是有效的 Android 安装包");
            } finally {
                if (!parsed) deleteQuietly(target);
            }
        } catch (java.security.NoSuchAlgorithmException impossible) {
            deleteQuietly(temporary);
            deleteQuietly(target);
            throw new Failure("IO", "无法校验 APK 文件");
        }
    }

    private long reportedSize(Uri uri, CancellationSignal cancellationSignal) {
        Cursor cursor = null;
        try {
            cursor = resolver.query(uri, new String[] {OpenableColumns.SIZE}, null, null, null,
                    cancellationSignal);
            if (cursor == null || !cursor.moveToFirst()) return -1;
            int column = cursor.getColumnIndex(OpenableColumns.SIZE);
            if (column < 0 || cursor.isNull(column)) return -1;
            long value = cursor.getLong(column);
            return value > 0 ? value : -1;
        } catch (RuntimeException unavailable) {
            return -1;
        } finally {
            if (cursor != null) {
                try { cursor.close(); } catch (RuntimeException ignored) { }
            }
        }
    }

    private static long availableBytes(File directory) {
        return new StatFs(directory.getAbsolutePath()).getAvailableBytes();
    }

    private boolean importIsCurrent(ImportRequest request) {
        synchronized (lock) {
            return !closed && importRequest == request && !request.cancelled;
        }
    }

    private InputStream openUri(Uri uri, CancellationSignal cancellationSignal) throws Failure {
        AssetFileDescriptor descriptor = null;
        try {
            descriptor = resolver.openAssetFileDescriptor(uri, "r", cancellationSignal);
            if (descriptor == null) throw new Failure("FILE_UNAVAILABLE", "无法读取所选 APK 文件");
            InputStream input = descriptor.createInputStream();
            descriptor = null;
            return input;
        } catch (SecurityException error) {
            throw new Failure("PERMISSION_DENIED", "没有读取所选 APK 的权限，请重新选择文件");
        } catch (FileNotFoundException error) {
            String message = error.getMessage();
            String lower = message == null ? "" : message.toLowerCase(Locale.ROOT);
            if (lower.contains("permission") || lower.contains("denied") || lower.contains("grant"))
                throw new Failure("PERMISSION_DENIED", "没有读取所选 APK 的权限，请重新选择文件");
            throw new Failure("FILE_UNAVAILABLE", "无法读取所选 APK，文件可能已被移动或删除");
        } catch (IOException error) {
            throw new Failure("FILE_UNAVAILABLE", "无法读取所选 APK 文件");
        } catch (RuntimeException error) {
            throw new Failure("FILE_UNAVAILABLE", "无法读取所选 APK 文件");
        } finally {
            if (descriptor != null) {
                try { descriptor.close(); } catch (IOException | RuntimeException ignored) { }
            }
        }
    }

    static String ownedSnapshotPath(Context context, File file) throws Exception {
        if (context == null || file == null) throw new SecurityException("Invalid APK snapshot");
        File root = new File(context.getCacheDir(), "app-manager").getCanonicalFile();
        File candidate = file.getCanonicalFile();
        if (!candidate.getParentFile().equals(root) || !AppManagerPolicy.validSnapshotName(candidate.getName()))
            throw new SecurityException("Invalid APK snapshot");
        if (!candidate.isFile() || !candidate.canRead())
            throw new FileNotFoundException("APK snapshot is unavailable");
        return candidate.getAbsolutePath();
    }

    static List<Map<String, Object>> collectInstalledApps(Context context) {
        PackageManager manager = context.getPackageManager();
        List<PackageInfo> packages = installedPackages(manager, PACKAGE_FLAGS);
        Map<String, AppInfo> byPackage = new LinkedHashMap<>();
        if (packages != null) {
            for (PackageInfo info : packages) {
                if (info == null || info.applicationInfo == null || info.packageName == null) continue;
                try {
                    AppInfo app = installedAppInfo(manager, info);
                    if (app != null) byPackage.put(app.packageName, app);
                } catch (RuntimeException ignored) { /* One malformed package must not hide the rest. */ }
            }
        }
        List<AppInfo> apps = new ArrayList<>(byPackage.values());
        apps.sort((left, right) -> {
            int compared = left.label.compareToIgnoreCase(right.label);
            return compared != 0 ? compared : left.packageName.compareToIgnoreCase(right.packageName);
        });
        List<Map<String, Object>> rows = new ArrayList<>(apps.size());
        for (AppInfo app : apps) rows.add(app.toMap());
        return rows;
    }

    private List<Map<String, Object>> collectPermissionRows(Context context) {
        PackageManager manager = context.getPackageManager();
        List<PackageInfo> packages = installedPackages(manager, PERMISSION_QUERY_FLAGS);
        if (packages == null) throw new IllegalStateException("PackageManager returned no package inventory");
        int currentUserId = AppManagerPolicy.userIdForUid(context.getApplicationInfo().uid);
        if (currentUserId < 0) throw new IllegalStateException("Current Android user is unavailable");

        List<Map<String, Object>> rows = new ArrayList<>();
        for (PackageInfo info : packages) {
            if (info == null || info.applicationInfo == null || !AppManagerPolicy.validPackage(info.packageName))
                continue;
            ApplicationInfo application = info.applicationInfo;
            int uid = application.uid;
            int userId = AppManagerPolicy.userIdForUid(uid);
            if (userId < 0 || userId != currentUserId) continue;

            String label;
            try {
                CharSequence value = manager.getApplicationLabel(application);
                label = sanitizeText(value == null ? "" : value.toString(), 512);
            } catch (RuntimeException error) {
                label = "";
            }
            if (label.isEmpty()) label = info.packageName;
            boolean system = (application.flags
                    & (ApplicationInfo.FLAG_SYSTEM | ApplicationInfo.FLAG_UPDATED_SYSTEM_APP)) != 0;
            Boolean sharedUid = sharedUidState(manager, info);
            List<String> declared = declaredPermissions(info);
            long versionCode = AppManagerPolicy.versionCode(info.getLongVersionCode());
            long lastUpdateTime = info.lastUpdateTime;
            for (String permission : declared) {
                PermissionMetadata metadata = permissionMetadata(manager, permission);
                Boolean granted = packagePermissionGranted(manager, info, permission);
                Boolean policyRevoked = permissionPolicyRevoked(manager, info.packageName,
                        permission, metadata);
                String blockedReason = AppManagerPolicy.permissionBlockedReason(info.packageName,
                        context.getPackageName(), system, sharedUid, application.targetSdkVersion,
                        metadata.kind, granted, policyRevoked);
                if (blockedReason == null && !rootAuthorized())
                    blockedReason = "需要 Root 授权才能修改";
                Map<String, Object> row = new LinkedHashMap<>();
                row.put("package", info.packageName);
                row.put("label", label);
                row.put("permission", permission);
                row.put("title", metadata.title);
                row.put("kind", metadata.kind);
                // PackageManager grant state does not reveal effective AppOps or special access.
                row.put("granted", granted);
                row.put("blockedReason", blockedReason);
                row.put("system", system);
                row.put("uid", uid);
                row.put("userId", userId);
                row.put("versionCode", versionCode);
                row.put("lastUpdateTime", lastUpdateTime);
                rows.add(row);
            }
        }
        rows.sort((left, right) -> {
            int compared = String.CASE_INSENSITIVE_ORDER.compare(
                    (String) left.get("label"), (String) right.get("label"));
            if (compared != 0) return compared;
            compared = String.CASE_INSENSITIVE_ORDER.compare(
                    (String) left.get("package"), (String) right.get("package"));
            if (compared != 0) return compared;
            compared = String.CASE_INSENSITIVE_ORDER.compare(
                    (String) left.get("title"), (String) right.get("title"));
            return compared != 0 ? compared : ((String) left.get("permission")).compareTo(
                    (String) right.get("permission"));
        });
        return rows;
    }

    private static final class PermissionMetadata {
        final String title;
        final String kind;

        PermissionMetadata(String title, String kind) {
            this.title = title;
            this.kind = kind;
        }
    }

    private static final class PermissionTarget {
        final Boolean granted;
        final String blockedReason;

        PermissionTarget(Boolean granted, String blockedReason) {
            this.granted = granted;
            this.blockedReason = blockedReason;
        }
    }

    private PermissionTarget permissionTarget(Context context, PermissionChangeRequest request)
            throws Failure {
        PackageManager manager = context.getPackageManager();
        int currentUserId = AppManagerPolicy.userIdForUid(context.getApplicationInfo().uid);
        if (currentUserId < 0 || request.userId != currentUserId
                || AppManagerPolicy.userIdForUid(request.uid) != currentUserId)
            throw new Failure("WRONG_USER", "仅允许操作当前 Android 用户的应用权限");

        PackageInfo info;
        try {
            info = installedPackageInfo(manager, request.packageName, PERMISSION_QUERY_FLAGS);
        } catch (PackageManager.NameNotFoundException absent) {
            throw new Failure("NOT_FOUND", "应用未安装或当前用户不可见");
        }
        if (info == null || info.applicationInfo == null || !request.packageName.equals(info.packageName))
            throw new Failure("NOT_FOUND", "应用未安装或当前用户不可见");
        ApplicationInfo application = info.applicationInfo;
        if (application.uid != request.uid
                || AppManagerPolicy.userIdForUid(application.uid) != currentUserId
                || info.getLongVersionCode() != request.versionCode
                || info.lastUpdateTime != request.lastUpdateTime)
            throw new Failure("STALE_TARGET", "应用身份或版本已变化，请刷新后重新确认");
        if (!declaredPermissions(info).contains(request.permission))
            throw new Failure("NOT_DECLARED", "应用已不再声明此权限，请刷新权限列表");

        Boolean granted = packagePermissionGranted(manager, info, request.permission);
        PermissionMetadata metadata = permissionMetadata(manager, request.permission);
        boolean system = (application.flags
                & (ApplicationInfo.FLAG_SYSTEM | ApplicationInfo.FLAG_UPDATED_SYSTEM_APP)) != 0;
        String blockedReason = AppManagerPolicy.permissionBlockedReason(info.packageName,
                context.getPackageName(), system, sharedUidState(manager, info),
                application.targetSdkVersion, metadata.kind, granted,
                permissionPolicyRevoked(manager, info.packageName, request.permission, metadata));
        return new PermissionTarget(granted, blockedReason);
    }

    @SuppressWarnings("deprecation")
    private static Boolean sharedUidState(PackageManager manager, PackageInfo info) {
        if (info.sharedUserId != null && !info.sharedUserId.isEmpty()) return true;
        if (info.applicationInfo == null || !AppManagerPolicy.validPackage(info.packageName)) return null;
        String[] packages;
        try {
            packages = manager.getPackagesForUid(info.applicationInfo.uid);
        } catch (RuntimeException error) {
            return null;
        }
        if (packages == null || packages.length == 0) return null;
        boolean foundTarget = false;
        for (String packageName : packages) {
            if (packageName == null) return null;
            if (info.packageName.equals(packageName)) foundTarget = true;
            else return true;
        }
        return foundTarget ? false : null;
    }

    private static Boolean permissionPolicyRevoked(PackageManager manager, String packageName,
            String permission, PermissionMetadata metadata) {
        if (!"runtime".equals(metadata.kind)) return null;
        try {
            return manager.isPermissionRevokedByPolicy(permission, packageName);
        } catch (RuntimeException error) {
            return null;
        }
    }

    private PermissionMetadata permissionMetadata(PackageManager manager, String permission) {
        synchronized (permissionMetadataLock) {
            PermissionMetadata cached = permissionMetadataCache.get(permission);
            if (cached != null) return cached;
        }

        PermissionInfo info = null;
        try {
            info = manager.getPermissionInfo(permission, 0);
        } catch (PackageManager.NameNotFoundException | RuntimeException ignored) { }
        boolean appOp = false;
        try {
            String op = AppOpsManager.permissionToOp(permission);
            appOp = op != null && !op.isEmpty();
        } catch (RuntimeException ignored) { }
        boolean specialAccess = AppManagerPolicy.isSpecialAccessPermission(permission);
        boolean dangerous = info != null
                && (info.protectionLevel & PermissionInfo.PROTECTION_MASK_BASE)
                        == PermissionInfo.PROTECTION_DANGEROUS;
        String title = permission;
        if (info != null) {
            try {
                CharSequence value = info.loadLabel(manager);
                String loaded = sanitizeText(value == null ? "" : value.toString(), 512);
                if (!loaded.isEmpty()) title = loaded;
            } catch (RuntimeException ignored) { }
        }
        PermissionMetadata resolved = new PermissionMetadata(title,
                AppManagerPolicy.permissionKind(info != null, dangerous, appOp, specialAccess));
        synchronized (permissionMetadataLock) {
            PermissionMetadata cached = permissionMetadataCache.get(permission);
            if (cached != null) return cached;
            if (permissionMetadataCache.size() >= PERMISSION_METADATA_CACHE_LIMIT) {
                String eldest = permissionMetadataCache.keySet().iterator().next();
                permissionMetadataCache.remove(eldest);
            }
            permissionMetadataCache.put(permission, resolved);
        }
        return resolved;
    }

    private static Boolean packagePermissionGranted(PackageManager manager, PackageInfo info,
            String permission) {
        String[] requested = info.requestedPermissions;
        int[] flags = info.requestedPermissionsFlags;
        if (requested != null) {
            for (int index = 0; index < requested.length; index++) {
                if (!permission.equals(requested[index])) continue;
                if (flags != null && index < flags.length)
                    return (flags[index] & PackageInfo.REQUESTED_PERMISSION_GRANTED) != 0;
                break;
            }
        }
        try {
            return manager.checkPermission(permission, info.packageName) == PackageManager.PERMISSION_GRANTED;
        } catch (RuntimeException ignored) {
            return null;
        }
    }

    static Map<String, Object> collectInstalledApp(Context context, String packageName) throws Failure {
        PackageManager manager = context.getPackageManager();
        PackageInfo info;
        try {
            info = installedPackageInfo(manager, packageName, PACKAGE_FLAGS);
        } catch (PackageManager.NameNotFoundException absent) {
            throw new Failure("NOT_FOUND", "应用未安装或当前用户不可见");
        }
        if (info == null || info.applicationInfo == null)
            throw new Failure("NOT_FOUND", "应用未安装或当前用户不可见");
        try {
            return installedAppInfo(manager, info).toMap();
        } catch (RuntimeException error) {
            throw new Failure("APPS", "读取应用信息失败，请重试");
        }
    }

    static Snapshot parseSnapshot(Context context, File file, String token, long size, byte[] digest) throws Failure {
        if (file == null || !file.isFile()) throw new Failure("INVALID_APK", "APK 文件不可用或已损坏");
        PackageManager manager = context.getPackageManager();
        PackageInfo info;
        try {
            info = archivePackageInfo(manager, file.getAbsolutePath(), PACKAGE_FLAGS);
        } catch (RuntimeException error) {
            throw new Failure("INVALID_APK", "APK 文件损坏或不是有效的 Android 安装包");
        }
        if (info == null || info.applicationInfo == null || !AppManagerPolicy.validPackage(info.packageName))
            throw new Failure("INVALID_APK", "APK 文件损坏或不是有效的 Android 安装包");
        info.applicationInfo.sourceDir = file.getAbsolutePath();
        info.applicationInfo.publicSourceDir = file.getAbsolutePath();
        List<String> abis;
        try {
            abis = apkAbis(file);
        } catch (Exception error) {
            throw new Failure("INVALID_APK", "APK 文件损坏或无法读取");
        }
        SignatureFactsHolder candidateSigning = signingFacts(info);
        if (candidateSigning.facts == null)
            throw new Failure("INVALID_APK", "APK 签名信息无法读取");
        int minSdk = Math.max(1, info.applicationInfo.minSdkVersion);
        AppInfo installed = null;
        SignatureFactsHolder installedSigning = null;
        try {
            PackageInfo installedInfo = installedPackageInfo(manager, info.packageName, PACKAGE_FLAGS);
            if (installedInfo != null && installedInfo.applicationInfo != null) {
                installed = installedAppInfo(manager, installedInfo);
                if (installed != null) installedSigning = signingFacts(installedInfo);
            }
        } catch (PackageManager.NameNotFoundException absent) {
            installed = null;
        } catch (RuntimeException error) {
            throw new Failure("APPS", "读取已安装应用信息失败，请重试");
        }
        AppManagerPolicy.SignatureResult signature = AppManagerPolicy.compareSignatures(
                installedSigning == null ? null : installedSigning.facts, candidateSigning.facts);
        AppManagerPolicy.CompatibilityResult compatibility = AppManagerPolicy.compatibility(
                minSdk, abis, Build.VERSION.SDK_INT, Arrays.asList(Build.SUPPORTED_ABIS));
        List<String> declared = declaredPermissions(info);
        AppInfo candidate = new AppInfo(
                info.packageName,
                archiveLabel(manager, info.applicationInfo, info.packageName, file.getAbsolutePath()),
                sanitizeText(info.versionName, 256),
                AppManagerPolicy.versionCode(info.getLongVersionCode()),
                installed == null ? 0 : installed.uid,
                installed != null && installed.system,
                "本地 APK",
                candidateSigning.facts.current,
                pastCerts(candidateSigning.facts),
                declared,
                Collections.emptyList());
        return new Snapshot(token, file, size, digest == null ? new byte[0] : digest,
                SystemClock.elapsedRealtime(), candidate, installed, signature.description,
                candidateSigning.facts.valid, signature.compatible, compatibility.text,
                compatibility.compatible, minSdk, abis);
    }

    private static final class SignatureFactsHolder {
        final AppManagerPolicy.SignatureFacts facts;
        SignatureFactsHolder(AppManagerPolicy.SignatureFacts facts) { this.facts = facts; }
    }

    private static AppInfo installedAppInfo(PackageManager manager, PackageInfo info) {
        if (info == null || info.applicationInfo == null || !AppManagerPolicy.validPackage(info.packageName))
            return null;
        ApplicationInfo application = info.applicationInfo;
        CharSequence labelText;
        try { labelText = manager.getApplicationLabel(application); }
        catch (RuntimeException error) { labelText = null; }
        String label = sanitizeText(labelText == null ? "" : labelText.toString(), 512);
        if (label.isEmpty()) label = info.packageName;
        boolean system = (application.flags
                & (ApplicationInfo.FLAG_SYSTEM | ApplicationInfo.FLAG_UPDATED_SYSTEM_APP)) != 0;
        SignatureFactsHolder signing = signingFacts(info);
        List<String> certs = signing.facts == null ? Collections.emptyList() : signing.facts.current;
        List<String> past = pastCerts(signing.facts);
        List<String> declared = declaredPermissions(info);
        List<String> granted = grantedPermissions(info, declared, manager);
        return new AppInfo(info.packageName, label, sanitizeText(info.versionName, 256),
                AppManagerPolicy.versionCode(info.getLongVersionCode()), Math.max(0, application.uid),
                system, installSource(manager, info.packageName, system), certs, past, declared, granted);
    }

    private static List<String> pastCerts(AppManagerPolicy.SignatureFacts facts) {
        if (facts == null || facts.multiple || !facts.hasPast) return Collections.emptyList();
        TreeSet<String> past = new TreeSet<>(facts.history);
        past.removeAll(facts.current);
        return new ArrayList<>(past);
    }

    private static String archiveLabel(PackageManager manager, ApplicationInfo application,
            String packageName, String path) {
        try {
            application.sourceDir = path;
            application.publicSourceDir = path;
            CharSequence text = manager.getApplicationLabel(application);
            String label = sanitizeText(text == null ? "" : text.toString(), 512);
            return label.isEmpty() ? packageName : label;
        } catch (RuntimeException error) {
            return packageName;
        }
    }

    @SuppressWarnings("deprecation")
    private static String installSource(PackageManager manager, String packageName, boolean system) {
        String source = null;
        try {
            if (Build.VERSION.SDK_INT >= 30) {
                InstallSourceInfo info = manager.getInstallSourceInfo(packageName);
                source = firstNonEmpty(info.getInstallingPackageName(), info.getInitiatingPackageName(),
                        info.getOriginatingPackageName());
            } else {
                source = manager.getInstallerPackageName(packageName);
            }
        } catch (Exception ignored) { }
        if (source == null || source.isEmpty()) source = system ? "系统预装" : "未知来源";
        return sanitizeText(source, 256);
    }

    private static String firstNonEmpty(String... values) {
        for (String value : values) if (value != null && !value.isEmpty()) return value;
        return null;
    }

    private static List<String> declaredPermissions(PackageInfo info) {
        LinkedHashSet<String> result = new LinkedHashSet<>();
        String[] requested = info.requestedPermissions;
        if (requested == null) return Collections.emptyList();
        for (int index = 0; index < requested.length && result.size() < 4096; index++) {
            String permission = requested[index];
            if (!validPermission(permission)) continue;
            result.add(permission);
        }
        List<String> permissions = new ArrayList<>(result);
        Collections.sort(permissions);
        return permissions;
    }

    private static List<String> grantedPermissions(PackageInfo info, List<String> declared, PackageManager manager) {
        if (declared.isEmpty()) return Collections.emptyList();
        List<String> granted = new ArrayList<>();
        String[] requested = info.requestedPermissions;
        int[] flags = info.requestedPermissionsFlags;
        Map<String, Integer> indexes = new HashMap<>();
        if (requested != null) for (int index = 0; index < requested.length; index++)
            if (requested[index] != null && !indexes.containsKey(requested[index])) indexes.put(requested[index], index);
        for (String permission : declared) {
            Integer index = indexes.get(permission);
            boolean yes;
            if (index != null && flags != null && index < flags.length) {
                yes = (flags[index] & PackageInfo.REQUESTED_PERMISSION_GRANTED) != 0;
            } else {
                try { yes = manager.checkPermission(permission, info.packageName) == PackageManager.PERMISSION_GRANTED; }
                catch (RuntimeException error) { yes = false; }
            }
            if (yes) granted.add(permission);
        }
        return granted;
    }

    private static boolean validPermission(String permission) {
        return permission != null && !permission.isEmpty() && permission.length() <= 512
                && permission.indexOf('\0') < 0;
    }

    @SuppressWarnings("deprecation")
    private static SignatureFactsHolder signingFacts(PackageInfo info) {
        SigningInfo signing = info.signingInfo;
        List<String> current;
        Set<String> history = new LinkedHashSet<>();
        boolean multiple = false, hasPast = false;
        if (signing != null) {
            Signature[] apk = signing.getApkContentsSigners();
            Signature[] past = signing.getSigningCertificateHistory();
            if (apk == null || apk.length == 0) apk = past;
            current = fingerprints(apk);
            history.addAll(fingerprints(past));
            history.addAll(current);
            multiple = signing.hasMultipleSigners() || current.size() > 1;
            hasPast = signing.hasPastSigningCertificates();
        } else {
            current = fingerprints(info.signatures);
            history.addAll(current);
            multiple = current.size() > 1;
        }
        return new SignatureFactsHolder(new AppManagerPolicy.SignatureFacts(current, history, multiple, hasPast));
    }

    private static List<String> fingerprints(Signature[] signatures) {
        TreeSet<String> values = new TreeSet<>();
        if (signatures == null) return Collections.emptyList();
        try {
            MessageDigest digest = MessageDigest.getInstance("SHA-256");
            for (Signature signature : signatures) {
                if (signature == null) continue;
                byte[] raw = signature.toByteArray();
                if (raw == null || raw.length == 0) continue;
                byte[] hash = digest.digest(raw);
                StringBuilder text = new StringBuilder(hash.length * 3);
                for (int index = 0; index < hash.length; index++) {
                    if (index > 0) text.append(':');
                    int value = hash[index] & 0xff;
                    text.append(Character.toUpperCase(Character.forDigit(value >>> 4, 16)));
                    text.append(Character.toUpperCase(Character.forDigit(value & 0xf, 16)));
                }
                values.add(text.toString());
                if (values.size() >= 4096) break;
            }
        } catch (java.security.NoSuchAlgorithmException ignored) { }
        return new ArrayList<>(values);
    }

    private static List<String> apkAbis(File file) throws Exception {
        TreeSet<String> abis = new TreeSet<>();
        try (ZipFile zip = new ZipFile(file)) {
            java.util.Enumeration<? extends ZipEntry> entries = zip.entries();
            int count = 0;
            while (entries.hasMoreElements()) {
                if (++count > 200000) throw new IOException("Too many APK entries");
                String name = entries.nextElement().getName();
                if (name == null || !name.startsWith("lib/")) continue;
                String[] parts = name.split("/");
                if (parts.length < 3 || parts[2].isEmpty()) continue;
                String abi = parts[1];
                if (abi.matches("[A-Za-z0-9_-]{1,32}")) {
                    abis.add(abi);
                    if (abis.size() > 64) throw new IOException("Too many APK ABIs");
                }
            }
        }
        return new ArrayList<>(abis);
    }

    private static PackageInfo installedPackageInfo(PackageManager manager, String packageName, int flags)
            throws PackageManager.NameNotFoundException {
        if (Build.VERSION.SDK_INT >= 33)
            return manager.getPackageInfo(packageName, PackageManager.PackageInfoFlags.of(flags));
        return manager.getPackageInfo(packageName, flags);
    }

    private static List<PackageInfo> installedPackages(PackageManager manager, int flags) {
        if (Build.VERSION.SDK_INT >= 33)
            return manager.getInstalledPackages(PackageManager.PackageInfoFlags.of(flags));
        return manager.getInstalledPackages(flags);
    }

    private static PackageInfo archivePackageInfo(PackageManager manager, String path, int flags) {
        if (Build.VERSION.SDK_INT >= 33)
            return manager.getPackageArchiveInfo(path, PackageManager.PackageInfoFlags.of(flags));
        return manager.getPackageArchiveInfo(path, flags);
    }

    private static String sanitizeText(String value, int limit) {
        if (value == null) return "";
        StringBuilder result = new StringBuilder(Math.min(value.length(), limit));
        for (int index = 0; index < value.length() && result.length() < limit; index++) {
            char character = value.charAt(index);
            if (character == '\0') continue;
            result.append(character);
        }
        return result.toString();
    }

    @Override public void close() {
        Snapshot toDelete;
        Operation active;
        ImportRequest importing;
        MethodChannel.Result openingPicker;
        List<MethodChannel.Result> waiters;
        synchronized (lock) {
            if (closed) return;
            closed = true;
            importSeq++;
            importing = importRequest;
            importRequest = null;
            waiters = new ArrayList<>(pendingWaiters);
            pendingWaiters.clear();
            pendingErrorCode = null;
            pendingErrorMessage = null;
            pickerOpen = false;
            openingPicker = pickerResult;
            pickerResult = null;
            toDelete = snapshot;
            snapshot = null;
            active = activeOperation;
            activeOperation = null;
        }
        if (receiverRegistered) {
            try { activity.unregisterReceiver(packageReceiver); }
            catch (IllegalArgumentException ignored) { }
            receiverRegistered = false;
        }
        if (channel != null) {
            try { channel.setMethodCallHandler(null); } catch (RuntimeException ignored) { }
        }
        if (openingPicker != null) openingPicker.success(null);
        if (importing != null) {
            importing.cancel();
            scheduleDelete(new File(cacheDir, importing.token + ".partial"));
            scheduleDelete(new File(cacheDir, importing.token + ".apk"));
            scheduleCloseResources(importing);
            if (importing.pick && importing.pickerResult != null)
                importing.pickerResult.success(null);
        }
        for (MethodChannel.Result waiter : waiters) waiter.success(null);
        if (toDelete != null) scheduleDelete(toDelete.file);
        if (active != null && active.kind == OperationKind.SYSTEM_INSTALL && active.sessionId >= 0) {
            final int sessionId = active.sessionId;
            try { worker.execute(() -> abandonSession(sessionId)); }
            catch (RejectedExecutionException ignored) { abandonSession(sessionId); }
        }
        try { CLEANUP.execute(this::cleanupOrphans); }
        catch (RejectedExecutionException ignored) { /* Process shutdown owns final cache cleanup. */ }
        importWorker.shutdownNow();
        importWatchdog.shutdownNow();
        worker.shutdown();
        rootWorker.shutdown();
    }
}
