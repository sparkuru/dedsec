package im.majo.ctos;

import android.os.Handler;
import android.os.Looper;
import android.os.SystemClock;
import io.flutter.plugin.common.BinaryMessenger;
import io.flutter.plugin.common.EventChannel;
import io.flutter.plugin.common.MethodCall;
import io.flutter.plugin.common.MethodChannel;
import java.nio.charset.StandardCharsets;
import java.util.Arrays;
import java.util.HashSet;
import java.util.Map;
import java.util.Set;
import java.util.concurrent.ScheduledExecutorService;
import java.util.concurrent.TimeUnit;
import java.util.concurrent.Executors;
import java.util.concurrent.atomic.AtomicBoolean;

/** Strict public foreground form bridge; the actual terminal owner performs all connection I/O. */
final class SshPasswordConnectBridge implements AutoCloseable {
    interface Attacher {
        java.util.concurrent.CompletableFuture<String> attach(MainActivity.AuthenticatedSshFactory factory,
                String mode, int columns, int rows);
    }
    interface CompletionDispatcher { boolean post(Runnable action); }
    private final AppSecretsBridge secrets;
    private final AppSecrets vault;
    private final SshProfilesBridge profiles;
    private final Attacher attacher;
    private final Handler main = new Handler(Looper.getMainLooper());
    private final CompletionDispatcher completionDispatcher;
    private final java.util.function.Predicate<SshPasswordConnector> publicationLive;
    private final ScheduledExecutorService defaultsWorker = Executors.newSingleThreadScheduledExecutor();
    private final java.util.concurrent.ExecutorService forwardWorker = Executors.newSingleThreadExecutor(
            task -> { Thread thread = new Thread(task, "ctos-ssh-forward-start"); thread.setDaemon(true); return thread; });
    private boolean cleanupQueued;
    private final EventChannel channel;
    private EventChannel.EventSink sink;
    private volatile boolean closed;
    private volatile Defaults idle;
    private Attempt active;
    private Attempt handedOff;
    private Defaults mutating;
    private final Set<String> requests = new HashSet<>();

    private static final class Defaults {
        final String id;
        final long epoch, revision, deadline;
        final AtomicBoolean cancelled = new AtomicBoolean();
        volatile boolean loading = true;
        AppSecrets.SshEntryMutationContext mutation;
        Defaults(String id, AppSecrets vault) {
            this.id = id; epoch = vault.session.epoch(); revision = vault.contentRevision;
            deadline = SystemClock.elapsedRealtime() + 60_000;
        }
    }
    private static final class Attempt {
        final String id;
        final SshPasswordConnector connector;
        final SshForwardSessions forwardSessions;
        final MethodChannel.Result result;
        final AtomicBoolean completing = new AtomicBoolean();
        final AtomicBoolean resultAdmitted = new AtomicBoolean();
        Attempt(String id, SshPasswordConnector connector, SshForwardSessions forwardSessions,
                MethodChannel.Result result) {
            this.id = id; this.connector = connector; this.forwardSessions = forwardSessions;
            this.result = result;
        }
    }

    SshPasswordConnectBridge(android.app.Activity activity, AppSecretsBridge secrets, BinaryMessenger messenger, Attacher attacher) {
        this.secrets = secrets; vault = secrets.sshVault(); this.attacher = attacher;
        completionDispatcher = main::post;
        publicationLive = SshPasswordConnector::handoffLive;
        profiles = new SshProfilesBridge(activity, secrets, () -> active != null || mutating != null, this::emit, this::admit);
        channel = new EventChannel(messenger, "ctos/ssh");
        channel.setStreamHandler(new EventChannel.StreamHandler() {
            @Override public void onListen(Object arguments, EventChannel.EventSink events) { sink = events; }
            @Override public void onCancel(Object arguments) {
                sink = null; retireIdle(); profiles.cancelPending();
                if (active != null) active.connector.cancel();
            }
        });
    }

    boolean handle(MethodCall call, MethodChannel.Result result) {
        if (!call.method.startsWith("ssh.")) return false;
        if (profiles.handle(call, result)) return true;
        try {
            if (closed) throw failure("SSH_CANCELLED");
            switch (call.method) {
                case "ssh.defaults": defaults(call, result); break;
                case "ssh.passwordStatus": passwordStatus(call, result); break;
                case "ssh.forgetPassword": forgetPassword(call, result); break;
                case "ssh.forgetKeyPassphrase": forgetKeyPassphrase(call, result); break;
                case "ssh.passwordConnect": connect(call, result, false); break;
                case "ssh.configPasswordConnect": connect(call, result, true); break;
                case "ssh.keyConnect": connectKey(call, result, false); break;
                case "ssh.configConnect": connectKey(call, result, true); break;
                case "ssh.keyboardConnect": connectKeyboard(call, result, false); break;
                case "ssh.configKeyboardConnect": connectKeyboard(call, result, true); break;
                case "ssh.autoConnect": connectAutomatic(call, result, false); break;
                case "ssh.configAutoConnect": connectAutomatic(call, result, true); break;
                case "ssh.passwordResponse": {
                    Object value = call.argument("password");
                    if (!(value instanceof byte[])) throw parameters();
                    byte[] password = (byte[])value;
                    try {
                        SshPasswordMailbox.Choice choice = passwordResponseChoice(call, password);
                        String id = id(call), ticket = text(call, "ticketId"), binding = text(call, "binding");
                        if (!ticket.matches("[A-Za-z0-9_-]{1,128}") || !binding.matches("[0-9a-f]{64}"))
                            throw parameters();
                        boolean accepted = false;
                        if (active != null && active.id.equals(id)) {
                            secrets.requireSshConsumer();
                            accepted = active.connector.respondPassword(ticket, binding, password, choice);
                        }
                        result.success(VaultCollections.map("accepted", accepted));
                    } finally { VaultCodec.wipe(password); }
                    break;
                }
                case "ssh.keyboardResponse": {
                    exact(call, "requestId", "ticketId", "binding", "answers");
                    String id = id(call), ticket = text(call, "ticketId"), binding = text(call, "binding");
                    Object value = call.argument("answers");
                    if (!ticket.matches("[A-Za-z0-9_-]{1,128}") || !binding.matches("[0-9a-f]{64}")
                            || !(value instanceof java.util.List) || ((java.util.List<?>)value).size() > SshKeyboardChallenge.MAX_PROMPTS)
                        throw parameters();
                    for (Object answer : (java.util.List<?>)value)
                        if (!(answer instanceof String) || ((String)answer).length() > SshKeyboardChallenge.MAX_FIELD_BYTES)
                            throw parameters();
                    boolean accepted = false;
                    if (active != null && active.id.equals(id)) {
                        secrets.requireSshConsumer();
                        accepted = active.connector.respondKeyboard(ticket, binding, (java.util.List<?>)value);
                    }
                    result.success(VaultCollections.map("accepted", accepted)); break;
                }
                case "ssh.cancel": {
                    exact(call, "requestId"); String id = id(call);
                    boolean cancelled = profiles.cancel(id);
                    if (idle != null && idle.id.equals(id)) { retireIdle(); cancelled = true; }
                    if (active != null && active.id.equals(id)) { active.connector.cancel(); cancelled = true; }
                    if (handedOff != null && handedOff.id.equals(id)) {
                        Attempt exact = handedOff; handedOff = null;
                        exact.connector.cancel(); cancelled = true;
                    }
                    result.success(VaultCollections.map("cancelled", cancelled)); break;
                }
                case "ssh.hostKeyDecision": {
                    exact(call, "requestId", "ticketId", "binding", "accept");
                    String id = id(call), ticket = text(call, "ticketId"), binding = text(call, "binding");
                    Object accept = call.argument("accept");
                    if (!ticket.matches("[A-Za-z0-9_-]{1,128}") || !binding.matches("[0-9a-f]{64}")
                            || !(accept instanceof Boolean)) throw parameters();
                    boolean accepted = false;
                    if (active != null && active.id.equals(id)) {
                        secrets.requireSshConsumer();
                        accepted = active.connector.decide(ticket, binding, (Boolean)accept);
                    }
                    result.success(VaultCollections.map("accepted", accepted)); break;
                }
                default: throw parameters();
            }
        } catch (VaultException error) { error(result, error.code); }
        catch (RuntimeException | LinkageError error) { error(result, "SSH_FAILED"); }
        return true;
    }

    private void defaults(MethodCall call, MethodChannel.Result result) throws VaultException {
        exact(call, "requestId"); String id = id(call);
        secrets.requireSshConsumer();
        if (active != null || mutating != null || profiles.busy() || idle != null && idle.loading) throw failure("BUSY");
        admit(id);
        retireIdle();
        Defaults request = new Defaults(id, vault); idle = request;
        AppSecrets.BundleContext context = vault.newBundleContext(request.deadline, () -> checkIdle(request, true));
        defaultsWorker.execute(() -> {
            SshPasswordProfile profile = null;
            boolean saved = false;
            String code = null;
            try {
                Object[] metadata = SshPasswordManifestValidator.within(request.deadline, () -> {
                    try (SshPasswordProfile.Snapshot snapshot = vault.passwordProfile(context)) {
                        return new Object[] { snapshot.profile, snapshot.profile != null
                                && new SshSavedPassword(snapshot.profile).present(snapshot.accounts) };
                    }
                });
                profile = (SshPasswordProfile)metadata[0]; saved = (Boolean)metadata[1];
            } catch (Throwable failure) { code = code(failure); }
            finally { vault.cancelBundleContext(context); }
            SshPasswordProfile value = profile; String failed = code; boolean savedPassword = saved;
            main.post(() -> {
                request.loading = false;
                if (failed != null) {
                    if (idle == request) retireIdle(); error(result, failed); return;
                }
                try {
                    checkIdle(request, true);
                    result.success(VaultCollections.map("host", value == null ? "" : value.host,
                            "port", value == null ? 22 : value.port, "username", value == null ? "" : value.username,
                            "savedPassword", savedPassword));
                    main.postDelayed(() -> monitor(request), 100);
                } catch (VaultException failure) {
                    if (idle == request) retireIdle(); error(result, failure.code);
                }
            });
            finishDefaultsCleanup();
        });
    }

    private void passwordStatus(MethodCall call, MethodChannel.Result result) throws VaultException {
        exact(call, "requestId", "host", "port", "username");
        String id = id(call);
        SshSavedPassword selected = new SshSavedPassword(profile(call));
        secrets.requireSshConsumer();
        if (active != null || mutating != null || profiles.busy()) throw failure("BUSY");
        admit(id); retireIdle();
        Defaults request = new Defaults(id, vault); idle = request;
        AppSecrets.BundleContext context = vault.newBundleContext(request.deadline, () -> checkIdle(request, true));
        defaultsWorker.execute(() -> {
            boolean saved = false; String failed = null;
            try {
                saved = SshPasswordManifestValidator.within(request.deadline, () -> {
                    try (SshPasswordProfile.Snapshot snapshot = vault.passwordProfile(context)) {
                        return selected.present(snapshot.accounts);
                    }
                });
            } catch (Throwable failure) { failed = code(failure); }
            finally { vault.cancelBundleContext(context); }
            boolean found = saved; String code = failed;
            main.post(() -> {
                request.loading = false;
                if (code != null) { if (idle == request) retireIdle(); error(result, code); return; }
                try {
                    checkIdle(request, true);
                    result.success(VaultCollections.map("saved", found));
                    main.postDelayed(() -> monitor(request), 100);
                } catch (VaultException failure) { if (idle == request) retireIdle(); error(result, failure.code); }
            });
            finishDefaultsCleanup();
        });
    }

    private void forgetPassword(MethodCall call, MethodChannel.Result result) throws VaultException {
        exact(call, "requestId", "host", "port", "username", "all");
        String id = id(call); boolean all = bool(call, "all");
        SshPasswordProfile profile = null;
        if (all) {
            text(call, "host"); text(call, "username"); integer(call, "port", 1, 65535);
        } else profile = profile(call);
        secrets.requireSshConsumer();
        if (active != null || mutating != null || profiles.busy()) throw failure("BUSY");
        admit(id); retireIdle();
        Defaults request = new Defaults(id, vault); idle = request;
        AppSecrets.SshEntryMutationContext context = all
                ? vault.newPasswordForgetAllContext(request.epoch, request.deadline, () -> checkIdle(request, true))
                : vault.newPasswordMutationContext(request.epoch, request.deadline, () -> checkIdle(request, true), profile, false);
        request.mutation = context;
        mutating = request;
        defaultsWorker.execute(() -> {
            String failed = null; boolean committed = false;
            VaultOperation operation = null;
            try {
                operation = SshPasswordManifestValidator.within(request.deadline,
                        () -> vault.beginPasswordMutation(context, "", false));
                VaultOperation exact = operation;
                SshPasswordManifestValidator.within(request.deadline, () -> {
                    vault.forgetPassword(exact, () -> checkIdle(request, true)); return null;
                });
                committed = true;
            } catch (Throwable failure) { failed = code(failure); }
            finally { vault.cancelOperation(operation); context.cancel(); }
            boolean wrote = committed; String code = failed;
            main.post(() -> {
                request.loading = false;
                if (mutating == request) mutating = null;
                String reason = code;
                if (reason == null) {
                    try {
                        if (closed || idle != request || request.cancelled.get()) throw failure("SSH_CANCELLED");
                        secrets.requireSshConsumer();
                        if (SystemClock.elapsedRealtime() >= request.deadline) throw failure("SSH_TIMED_OUT");
                        vault.session.assertEpoch(request.epoch + 1);
                        if (vault.contentRevision != request.revision + 1) throw failure("VAULT_CHANGED");
                    } catch (VaultException invalidated) { reason = invalidated.code; }
                }
                if (idle == request) retireIdle();
                if (reason == null) result.success(VaultCollections.map("forgotten", true));
                else {
                    if (wrote) reason = uncertainAfterWrite(vault);
                    error(result, reason);
                }
            });
            finishDefaultsCleanup();
        });
    }

    private static SshPasswordProfile profile(MethodCall call) throws VaultException {
        return new SshPasswordProfile(text(call, "host"), integer(call, "port", 1, 65535), text(call, "username"));
    }

    private void forgetKeyPassphrase(MethodCall call, MethodChannel.Result result) throws VaultException {
        exact(call, "requestId", "keyId", "all");
        String id = id(call), keyId = text(call, "keyId"); boolean all = bool(call, "all");
        if (all ? !keyId.isEmpty() : keyId.isEmpty()) throw parameters();
        if (!all) VaultManifest.identifier(keyId);
        secrets.requireSshConsumer();
        if (active != null || mutating != null || profiles.busy()) throw failure("BUSY");
        admit(id); retireIdle(); profiles.cancelReads();
        Defaults request = new Defaults(id, vault); idle = mutating = request;
        AppSecrets.BundleContext source = vault.newBundleContext(request.deadline, () -> checkIdle(request, true));
        defaultsWorker.execute(() -> {
            String failed = null; boolean committed = false; VaultOperation operation = null;
            try {
                SshPasswordManifestValidator.within(request.deadline, () -> {
                    checkIdle(request, true);
                    try (SshConnectionMaterial.Snapshot snapshot = vault.sshLibrarySnapshot(source)) {
                        SshConnectionMaterial.Key key = all ? null : SshConnectionMaterial.key(snapshot.manifest, keyId);
                        request.mutation = vault.newKeyPassphraseMutationContext(request.epoch, request.deadline,
                                () -> checkIdle(request, true), key, all);
                    }
                    return null;
                });
                operation = SshPasswordManifestValidator.within(request.deadline,
                        () -> vault.beginKeyPassphraseMutation(request.mutation, "", false));
                VaultOperation exact = operation;
                SshPasswordManifestValidator.within(request.deadline, () -> {
                    vault.forgetKeyPassphrase(exact, () -> checkIdle(request, true)); return null;
                });
                committed = true;
            } catch (Throwable failure) { failed = code(failure); }
            finally {
                vault.cancelOperation(operation); vault.cancelBundleContext(source);
                if (request.mutation != null) request.mutation.cancel();
            }
            boolean wrote = committed; String code = failed;
            main.post(() -> {
                request.loading = false; if (mutating == request) mutating = null;
                String reason = code;
                if (reason == null) {
                    try {
                        if (closed || idle != request || request.cancelled.get()) throw failure("SSH_CANCELLED");
                        secrets.requireSshConsumer();
                        if (SystemClock.elapsedRealtime() >= request.deadline) throw failure("SSH_TIMED_OUT");
                        vault.session.assertEpoch(request.epoch + 1);
                        if (vault.contentRevision != request.revision + 1) throw failure("VAULT_CHANGED");
                    } catch (VaultException invalidated) { reason = invalidated.code; }
                }
                if (idle == request) retireIdle();
                if (reason == null) result.success(VaultCollections.map("forgotten", true));
                else { if (wrote) reason = uncertainAfterWrite(vault); error(result, reason); }
            });
            finishDefaultsCleanup();
        });
    }

    private void connect(MethodCall call, MethodChannel.Result result, boolean configured) throws VaultException {
        boolean extended = call.arguments instanceof Map && ((Map<?, ?>)call.arguments).containsKey("useSavedPassword");
        SshPasswordConnector.ContinuationMode continuation = authenticationContinuationMode(call);
        boolean useSaved = extended && bool(call, "useSavedPassword"), save = extended && bool(call, "savePassword");
        String id = id(call);
        secrets.requireSshConsumer();
        if (active != null || mutating != null || profiles.busy() || idle != null && idle.loading) throw failure("BUSY");
        if (idle != null && idle.id.equals(id)) throw parameters();
        if (sink == null) throw failure("SSH_CANCELLED");
        String username = text(call, "username");
        String alias = configured ? text(call, "alias") : "";
        String binding = configured ? text(call, "binding") : "";
        if (configured && (alias.isEmpty() || alias.length() > 255 || !binding.matches("[0-9a-f]{64}"))) throw parameters();
        if (configured && !username.isEmpty()) VaultCodec.wipe(VaultCodec.sshText(username, 255));
        SshPasswordProfile profile = configured ? null : new SshPasswordProfile(text(call, "host"),
                integer(call, "port", 1, 65535), username);
        int columns = integer(call, "columns", 1, 4096), rows = integer(call, "rows", 1, 4096);
        String supplied = text(call, "password");
        if (useSaved ? !supplied.isEmpty() || save : supplied.isEmpty() || supplied.length() > 8192) throw parameters();
        for (int index = 0; index < supplied.length(); index++) {
            char value = supplied.charAt(index);
            if (Character.isHighSurrogate(value)) {
                if (++index >= supplied.length() || !Character.isLowSurrogate(supplied.charAt(index))) throw parameters();
            } else if (Character.isLowSurrogate(value)) throw parameters();
        }
        byte[] password = supplied.getBytes(StandardCharsets.UTF_8);
        java.util.List<SshPasswordConnector.JumpCredential> jumps = null;
        SshForwardSessions forwardSessions = null;
        SshPasswordConnector connector;
        try {
            if (configured) {
                jumps = jumpPlan(call);
                if (jumps != null && save) throw jumpSaveUnsupported();
            }
            admit(id);
            retireIdle();
            profiles.cancelReads();
            AppSecrets.EffectGuard guard = () -> { if (closed) throw failure("SSH_CANCELLED"); secrets.requireSshConsumer(); };
            connector = configured ? new SshPasswordConnector(vault, alias, binding, username, password, useSaved, save,
                    SystemClock.elapsedRealtime() + 60_000, guard, events(id))
                    : new SshPasswordConnector(vault, profile, password, useSaved, save, SystemClock.elapsedRealtime() + 60_000,
                    () -> { if (closed) throw failure("SSH_CANCELLED"); secrets.requireSshConsumer(); },
                    events(id));
            try {
                connector.setContinuationMode(continuation);
                if (jumps != null) {
                    jumps.add(useSaved ? SshPasswordConnector.JumpCredential.savedPassword()
                            : SshPasswordConnector.JumpCredential.temporaryPassword(password, save));
                    connector.setJumpCredentials(jumps);
                }
                if (configured && (useSaved || save))
                    forwardSessions = SshForwardSessions.password(vault, alias, binding, username, jumps);
                jumps = null;
            } catch (VaultException | RuntimeException | Error failure) {
                connector.retireIfUnstarted();
                throw failure;
            }
        } finally {
            VaultCodec.wipe(password);
            wipeJumpPlan(jumps);
        }
        if (configured) connector.setForwardExposure(optionalText(call, "forwardExposure"));
        attach(id, connector, forwardSessions, columns, rows, result);
    }

    private void connectKey(MethodCall call, MethodChannel.Result result, boolean configured) throws VaultException {
        boolean extended = call.arguments instanceof Map && ((Map<?, ?>)call.arguments).containsKey("passphrase");
        SshPasswordConnector.ContinuationMode continuation = authenticationContinuationMode(call);
        boolean useSaved = extended && bool(call, "useSavedPassphrase"), save = extended && bool(call, "savePassphrase");
        byte[] phrase = SshKeyPassphrase.bytes(extended ? text(call, "passphrase") : "", true);
        java.util.List<SshPasswordConnector.JumpCredential> jumps = null;
        SshForwardSessions forwardSessions = null;
        try {
        if (useSaved && (save || phrase.length != 0)) throw parameters();
        String id = id(call), keyId = text(call, "keyId"); VaultManifest.identifier(keyId);
        secrets.requireSshConsumer();
        if (active != null || mutating != null || profiles.busy() || idle != null && idle.loading) throw failure("BUSY");
        if (sink == null) throw failure("SSH_CANCELLED");
        String alias = configured ? text(call, "alias") : "";
        String binding = configured ? text(call, "binding") : "";
        String username = text(call, "username");
        if (configured && (alias.isEmpty() || alias.length() > 255 || !binding.matches("[0-9a-f]{64}"))) throw parameters();
        if (!username.isEmpty()) VaultCodec.wipe(VaultCodec.sshText(username, 255));
        SshPasswordProfile manual = configured ? null : new SshPasswordProfile(text(call, "host"),
                integer(call, "port", 1, 65535), username);
        int columns = integer(call, "columns", 1, 4096), rows = integer(call, "rows", 1, 4096);
        if (configured) {
            jumps = jumpPlan(call);
            if (jumps != null && save) throw jumpSaveUnsupported();
        }
        admit(id); retireIdle(); profiles.cancelReads();
        SshPasswordConnector connector = new SshPasswordConnector(vault, manual, keyId, alias, binding, username, phrase, useSaved, save,
                SystemClock.elapsedRealtime() + 60_000,
                () -> { if (closed) throw failure("SSH_CANCELLED"); secrets.requireSshConsumer(); }, events(id));
        try {
            connector.setContinuationMode(continuation);
            if (jumps != null) {
                jumps.add(SshPasswordConnector.JumpCredential.privateKey(keyId,
                        useSaved ? new byte[0] : phrase, useSaved));
                connector.setJumpCredentials(jumps);
            }
            if (configured && (useSaved || save || phrase.length == 0))
                forwardSessions = SshForwardSessions.key(vault, alias, binding, username, keyId,
                        useSaved || save, jumps);
            jumps = null;
        }
        catch (VaultException | RuntimeException | Error failure) {
            connector.retireIfUnstarted();
            throw failure;
        }
        if (configured) connector.setForwardExposure(optionalText(call, "forwardExposure"));
        attach(id, connector, forwardSessions, columns, rows, result);
        } finally { VaultCodec.wipe(phrase); wipeJumpPlan(jumps); }
    }

    private void connectKeyboard(MethodCall call, MethodChannel.Result result, boolean configured) throws VaultException {
        authenticationContinuation(call);
        String id = id(call);
        secrets.requireSshConsumer();
        if (active != null || mutating != null || profiles.busy() || idle != null && idle.loading) throw failure("BUSY");
        if (sink == null) throw failure("SSH_CANCELLED");
        String alias = configured ? text(call, "alias") : "";
        String binding = configured ? text(call, "binding") : "";
        String username = text(call, "username");
        if (configured && (alias.isEmpty() || alias.length() > 255 || !binding.matches("[0-9a-f]{64}"))) throw parameters();
        if (!username.isEmpty()) VaultCodec.wipe(VaultCodec.sshText(username, 255));
        SshPasswordProfile manual = configured ? null : new SshPasswordProfile(text(call, "host"),
                integer(call, "port", 1, 65535), username);
        int columns = integer(call, "columns", 1, 4096), rows = integer(call, "rows", 1, 4096);
        admit(id); retireIdle(); profiles.cancelReads();
        SshPasswordConnector connector = new SshPasswordConnector(vault, manual, alias, binding, username,
                SystemClock.elapsedRealtime() + 60_000,
                () -> { if (closed) throw failure("SSH_CANCELLED"); secrets.requireSshConsumer(); }, events(id));
        java.util.List<SshPasswordConnector.JumpCredential> jumps = null;
        try {
            if (configured) {
                jumps = jumpPlan(call);
                if (jumps != null) {
                    jumps.add(SshPasswordConnector.JumpCredential.keyboardInteractive());
                    connector.setJumpCredentials(jumps);
                    jumps = null;
                }
            }
        } catch (VaultException | RuntimeException | Error failure) {
            connector.retireIfUnstarted();
            wipeJumpPlan(jumps);
            throw failure;
        }
        if (configured) connector.setForwardExposure(optionalText(call, "forwardExposure"));
        attach(id, connector, null, columns, rows, result);
    }

    /** Strict per-hop credential plan from the product form; absent means saved-password routing. */
    static java.util.List<SshPasswordConnector.JumpCredential> jumpPlan(MethodCall call) throws VaultException {
        if (!(call.arguments instanceof Map) || !((Map<?, ?>)call.arguments).containsKey("jumps")) return null;
        Object raw = call.argument("jumps");
        if (!(raw instanceof java.util.List) || ((java.util.List<?>)raw).size() > 8) throw parameters();
        java.util.List<SshPasswordConnector.JumpCredential> plan = new java.util.ArrayList<>();
        try {
        for (Object item : (java.util.List<?>)raw) {
            if (!(item instanceof Map)) throw parameters();
            Map<?, ?> row = (Map<?, ?>)item;
            Object value = row.get("method");
            if (!(value instanceof String)) throw parameters();
            switch ((String)value) {
                case "saved":
                    exactFields(row, "method");
                    plan.add(SshPasswordConnector.JumpCredential.savedPassword());
                    break;
                case "password": {
                    Set<?> fields = row.keySet();
                    if (!fields.equals(Set.of("method", "password"))
                            && !fields.equals(Set.of("method", "password", "save")))
                        throw parameters();
                    Object secret = row.get("password"), save = row.get("save");
                    if (!(secret instanceof String) || save != null && !(save instanceof Boolean))
                        throw parameters();
                    byte[] bytes = ((String)secret).getBytes(StandardCharsets.UTF_8);
                    try {
                        SshSavedPassword.validateSecret(bytes);
                        plan.add(SshPasswordConnector.JumpCredential.temporaryPassword(
                                bytes, save != null && (Boolean)save));
                    } finally { VaultCodec.wipe(bytes); }
                    break;
                }
                case "key": {
                    Set<?> fields = row.keySet();
                    if (!fields.equals(Set.of("method", "keyId", "passphrase", "useSavedPassphrase"))
                            && !fields.equals(Set.of("method", "keyId", "passphrase", "useSavedPassphrase", "save")))
                        throw parameters();
                    Object id = row.get("keyId"), phrase = row.get("passphrase"),
                            saved = row.get("useSavedPassphrase"), keep = row.get("save");
                    if (!(id instanceof String) || !(phrase instanceof String) || !(saved instanceof Boolean)
                            || keep != null && !(keep instanceof Boolean))
                        throw parameters();
                    try { VaultManifest.identifier((String)id); }
                    catch (VaultException invalid) { throw parameters(); }
                    byte[] bytes = SshKeyPassphrase.bytes((String)phrase, true);
                    try {
                        boolean useSaved = (Boolean)saved, saveKey = keep != null && (Boolean)keep;
                        if (useSaved && bytes.length != 0) throw parameters();
                        if (saveKey && (useSaved || bytes.length == 0)) throw parameters();
                        plan.add(SshPasswordConnector.JumpCredential.privateKey(
                                (String)id, bytes, useSaved, saveKey));
                    } finally { VaultCodec.wipe(bytes); }
                    break;
                }
                case "keyboard":
                    exactFields(row, "method");
                    plan.add(SshPasswordConnector.JumpCredential.keyboardInteractive());
                    break;
                default: throw parameters();
            }
        }
        return plan;
        } catch (VaultException | RuntimeException | Error failure) {
            wipeJumpPlan(plan);
            throw failure;
        }
    }

    private static void exactFields(Map<?, ?> row, String... fields) throws VaultException {
        Set<String> expected = new HashSet<>(Arrays.asList(fields));
        if (!row.keySet().equals(expected)) throw parameters();
    }

    private static void wipeJumpPlan(java.util.List<SshPasswordConnector.JumpCredential> plan) {
        if (plan == null) return;
        for (SshPasswordConnector.JumpCredential credential : plan) {
            VaultCodec.wipe(credential.password);
            VaultCodec.wipe(credential.passphrase);
        }
    }

    private static VaultException jumpSaveUnsupported() {
        return new VaultException("SSH_JUMP_AUTH_UNSUPPORTED",
                "Per-hop credentials cannot be saved in this version");
    }

    static void automaticArguments(MethodCall call, boolean configured) throws VaultException {
        if (configured) exactWithJumps(call, true, "requestId", "alias", "binding", "username", "keyId", "columns", "rows");
        else exact(call, "requestId", "host", "port", "username", "keyId", "columns", "rows");
        String keyId = text(call, "keyId");
        if (!keyId.isEmpty()) VaultManifest.identifier(keyId);
    }

    private void connectAutomatic(MethodCall call, MethodChannel.Result result, boolean configured) throws VaultException {
        automaticArguments(call, configured);
        String id = id(call), keyId = text(call, "keyId"), username = text(call, "username");
        secrets.requireSshConsumer();
        if (active != null || mutating != null || profiles.busy() || idle != null && idle.loading) throw failure("BUSY");
        if (sink == null) throw failure("SSH_CANCELLED");
        String alias = configured ? text(call, "alias") : "";
        String binding = configured ? text(call, "binding") : "";
        if (configured && (alias.isEmpty() || alias.length() > 255 || !binding.matches("[0-9a-f]{64}"))) throw parameters();
        if (!username.isEmpty()) VaultCodec.wipe(VaultCodec.sshText(username, 255));
        SshPasswordProfile manual = configured ? null : new SshPasswordProfile(text(call, "host"),
                integer(call, "port", 1, 65535), username);
        int columns = integer(call, "columns", 1, 4096), rows = integer(call, "rows", 1, 4096);
        admit(id); retireIdle(); profiles.cancelReads();
        AppSecrets.EffectGuard guard = () -> { if (closed) throw failure("SSH_CANCELLED"); secrets.requireSshConsumer(); };
        long deadline = SystemClock.elapsedRealtime() + 60_000;
        java.util.List<SshPasswordConnector.JumpCredential> jumps = configured ? jumpPlan(call) : null;
        SshForwardSessions forwardSessions = null;
        SshPasswordConnector connector;
        try {
            connector = keyId.isEmpty()
                    ? new SshPasswordConnector(vault, manual, alias, binding, username, deadline, guard, events(id))
                    : new SshPasswordConnector(vault, manual, keyId, alias, binding, username, deadline, guard, events(id));
            try {
                connector.useServerDrivenAuthentication();
                if (jumps != null) {
                    jumps.add(keyId.isEmpty() ? SshPasswordConnector.JumpCredential.savedPassword()
                            : SshPasswordConnector.JumpCredential.privateKey(keyId, new byte[0], true));
                    connector.setJumpCredentials(jumps);
                }
                if (configured) forwardSessions = keyId.isEmpty()
                        ? SshForwardSessions.password(vault, alias, binding, username, jumps)
                        : SshForwardSessions.key(vault, alias, binding, username, keyId, true, jumps);
                jumps = null;
            } catch (VaultException | RuntimeException | Error failure) {
                connector.retireIfUnstarted();
                throw failure;
            }
        } finally { wipeJumpPlan(jumps); }
        if (configured) connector.setForwardExposure(optionalText(call, "forwardExposure"));
        attach(id, connector, forwardSessions, columns, rows, result);
    }

    boolean onActivityResult(int requestCode, int resultCode, android.content.Intent data) {
        return profiles.onActivityResult(requestCode, resultCode, data);
    }

    /** Compatibility overload for fixtures that do not start forwarding. */
    private void attach(String id, SshPasswordConnector connector, int columns, int rows,
            MethodChannel.Result result) {
        attach(id, connector, null, columns, rows, result);
    }

    private void attach(String id, SshPasswordConnector connector, SshForwardSessions forwardSessions,
            int columns, int rows, MethodChannel.Result result) {
        Attempt attempt = new Attempt(id, connector, forwardSessions, result); active = attempt;
        safeState(id, "connecting", null);
        try {
            attacher.attach(connector, "ssh", columns, rows).whenComplete((mode, failure) -> {
                if (failure != null) {
                    Runnable completion = () -> finishAttach(attempt, failure, true);
                    boolean posted = false;
                    try { posted = completionDispatcher.post(completion); }
                    catch (RuntimeException | Error ignored) { }
                    if (!posted) finishAttach(attempt, failure, false);
                    return;
                }
                startForwards(attempt);
            });
        } catch (RuntimeException | Error failure) {
            if (connector.retireIfUnstarted()) finishAttach(attempt, failure, true);
            else {
                // An entered factory may still own an in-flight trust write. Its owner
                // must return its completion future; do not guess that receipt here.
                try { connector.cancel(); } catch (RuntimeException | Error ignored) { }
            }
        }
    }

    /** Start listeners after the terminal session exists; failure follows ExitOnForwardFailure. */
    private void startForwards(Attempt attempt) {
        if (attempt.forwardSessions == null || attempt.connector.forwardPlans().isEmpty()) {
            Runnable completion = () -> finishAttach(attempt, null, true);
            boolean posted = false;
            try { posted = completionDispatcher.post(completion); }
            catch (RuntimeException | Error ignored) { }
            if (!posted) finishAttach(attempt, null, false);
            return;
        }
        forwardWorker.execute(() -> {
            // The terminal's saved credential may still be committing; its epoch
            // advance would make the first forward connector see VAULT_CHANGED.
            long saveDeadline = SystemClock.elapsedRealtime() + 10_000;
            while (attempt.connector.automaticSavePending()
                    && SystemClock.elapsedRealtime() < saveDeadline) {
                try { Thread.sleep(50); }
                catch (InterruptedException interrupted) { Thread.currentThread().interrupt(); break; }
            }
            SshForwardManager manager = new SshForwardManager(attempt.connector.forwardPlans(),
                    attempt.forwardSessions, attempt.connector.forwardExitOnFailure(),
                    attempt.connector.forwardExposureConfirmed(), attempt.connector.forwardGatewayPorts());
            Throwable failure = null;
            try { manager.start(); }
            catch (Throwable error) {
                failure = error;
            }
            if (failure != null && attempt.connector.forwardExitOnFailure()) {
                manager.close();
                final Throwable reported = failure;
                int generation = SshSessionService.generation();
                SshSessionService.stop(generation).whenComplete((ignored, stopFailure) -> {
                    Runnable completion = () -> finishAttach(attempt, reported, true);
                    boolean posted = false;
                    try { posted = completionDispatcher.post(completion); }
                    catch (RuntimeException | Error ignoredError) { }
                    if (!posted) finishAttach(attempt, reported, false);
                });
                return;
            }
            SshSessionService.installForwards(manager);
            Runnable completion = () -> finishAttach(attempt, null, true);
            boolean posted = false;
            try { posted = completionDispatcher.post(completion); }
            catch (RuntimeException | Error ignored) { }
            if (!posted) finishAttach(attempt, null, false);
        });
    }

    private void finishAttach(Attempt attempt, Throwable failure, boolean onMain) {
        if (!attempt.completing.compareAndSet(false, true)) return;
        SshPasswordConnector connector = attempt.connector;
        String reason = failure == null ? null : code(failure);
        if (!onMain && reason == null) {
            String stopped = connector.trustCancellation().stopCode();
            reason = stopped == null ? "SSH_FAILED" : stopped;
            try { if (!connector.retireIfUnstarted()) connector.cancel(); }
            catch (RuntimeException | Error ignored) { }
        }
        if (reason == null) {
            try {
                if (closed || !publicationLive.test(connector)) {
                    String stopped = connector.trustCancellation().stopCode();
                    throw failure(stopped == null ? "SSH_CANCELLED" : stopped);
                }
                secrets.requireSshConsumer();
            } catch (VaultException invalidated) {
                reason = invalidated.code;
                try { if (!connector.retireIfUnstarted()) connector.cancel(); }
                catch (RuntimeException | Error ignored) { /* Retain the original result. */ }
            } catch (RuntimeException | Error invalidated) {
                reason = "SSH_FAILED";
                try { if (!connector.retireIfUnstarted()) connector.cancel(); }
                catch (RuntimeException | Error ignored) { }
            }
        }
        if (reason != null) {
            try { connector.retireIfUnstarted(); } catch (RuntimeException | Error ignored) { }
            boolean automaticWritten = connector.automaticCredentialWritten();
            if (automaticWritten) reason = "VAULT_COMMIT_UNCERTAIN";
            reason = completionFailure(vault, reason, connector.trustPublicationUncertain(),
                    automaticWritten || connector.durableWrite(), connector.trustWritten());
        }
        if (onMain) {
            if (active == attempt) active = null;
            if (reason == null) {
                // Preserve the exact receipt for a late cancellation of a live shell.
                handedOff = attempt;
                safeState(attempt.id, "connected", null);
            } else safeState(attempt.id, isCancelled(reason) ? "cancelled" : "failed", reason);
        }
        if (!attempt.resultAdmitted.compareAndSet(false, true)) return;
        try {
            if (reason == null) attempt.result.success(VaultCollections.map("requestId", attempt.id, "status", "connected"));
            else error(attempt.result, reason);
        } catch (RuntimeException | Error ignored) {
            // A channel reply can throw after delivery; it must never be repeated.
        }
    }

    private void safeState(String id, String value, String reason) {
        try { state(id, value, reason); }
        catch (RuntimeException | Error ignored) { /* State listeners cannot own the connection result. */ }
    }

    /** Interpret the actual connection completion before publishing it to MethodChannel. */
    static String completionFailure(AppSecrets vault, String failure, boolean trustUncertain,
            boolean credentialWritten) {
        return completionFailure(vault, failure, trustUncertain, credentialWritten, true);
    }

    /**
     * A confirmed credential save that is followed only by an ordinary connection
     * cancel/timeout, before any host-trust write, leaves the vault fully known.
     * Reporting that as an uncertain commit would lock the vault for a retryable
     * host-review timeout. Screen/service stops and any trust receipt still keep
     * the conservative uncertain result.
     */
    static String completionFailure(AppSecrets vault, String failure, boolean trustUncertain,
            boolean credentialWritten, boolean trustWritten) {
        if (failure == null) return null;
        boolean retryableBeforeTrust = credentialWritten && !trustWritten
                && (isCancelled(failure) || "SSH_TIMED_OUT".equals(failure));
        if (!retryableBeforeTrust && (trustUncertain || credentialWritten && (isCancelled(failure)
                || failure.startsWith("VAULT_") || failure.equals("SSH_TIMED_OUT")
                || failure.equals("SSH_SCREEN_LOCKED") || failure.equals("SSH_SERVICE_START")))) {
            return uncertainAfterWrite(vault);
        }
        return failure;
    }

    private static String uncertainAfterWrite(AppSecrets vault) {
        try { vault.lockForUncertainSshResult(); }
        catch (RuntimeException | Error ignored) { /* Keep the uncertain receipt and its original owner. */ }
        return "VAULT_COMMIT_UNCERTAIN";
    }


    static Map<String, Object> hostReviewEvent(String id, SshHostKeyReviewMailbox.Ticket ticket, long remaining) {
        if (ticket.changed) {
            java.util.List<Map<String, Object>> oldKeys = new java.util.ArrayList<>();
            for (SshHostTrustMaterial.Record row : ticket.oldRecords)
                oldKeys.add(VaultCollections.map("keyType", row.algorithm, "fingerprint", row.fingerprint));
            return VaultCollections.map("type", "hostKeyChanged", "requestId", id, "ticketId", ticket.id,
                    "binding", ticket.binding, "host", ticket.host, "port", ticket.port, "hop", ticket.hop,
                    "source", ticket.source, "keyType", ticket.keyType, "fingerprint", ticket.fingerprint,
                    "oldKeys", oldKeys, "remainingMillis", Math.min(30_000L, remaining));
        }
        return VaultCollections.map("type", "hostKey", "requestId", id, "ticketId", ticket.id,
                "binding", ticket.binding, "host", ticket.host, "port", ticket.port, "hop", ticket.hop,
                "keyType", ticket.keyType, "fingerprint", ticket.fingerprint,
                "remainingMillis", Math.min(30_000L, remaining));
    }

    static Map<String, Object> hostReviewDismissal(String id, SshHostKeyReviewMailbox.Ticket ticket) {
        return VaultCollections.map("type", ticket.changed ? "hostKeyChangedDismissed" : "hostKeyDismissed",
                "requestId", id, "ticketId", ticket.id, "binding", ticket.binding, "hop", ticket.hop);
    }

    interface HostReviewPending {
        boolean test(SshHostKeyReviewMailbox.Ticket ticket) throws VaultException;
    }

    /** Admission is a point-in-time check; it does not serialize later cancellation with publication. */
    static boolean publishPendingHostReview(SshHostKeyReviewMailbox.Ticket ticket,
            AppSecrets.EffectGuard consumer, HostReviewPending pending, AppSecrets.EffectGuard publication)
            throws VaultException {
        consumer.check();
        if (!pending.test(ticket)) return false;
        publication.check();
        return true;
    }

    private SshPasswordConnector.Events events(String id) {
        return new SshPasswordConnector.Events() {
                        @Override public void present(SshHostKeyReviewMailbox.Ticket ticket) throws VaultException {
                            if (closed) throw failure("SSH_CANCELLED");
                            main.post(() -> {
                                if (active == null || !active.id.equals(id) || sink == null) return;
                                try {
                                    publishPendingHostReview(ticket, secrets::requireSshConsumer,
                                            active.connector::hostKeyPending, () -> {
                                                long remaining = ticket.deadline - SystemClock.elapsedRealtime();
                                                if (remaining <= 0) { active.connector.cancel(); return; }
                                                state(id, "reviewing", null);
                                                emit(hostReviewEvent(id, ticket, remaining));
                                            });
                                } catch (VaultException | RuntimeException failure) {
                                    active.connector.cancel();
                                }
                            });
                        }
                        @Override public void dismiss(SshHostKeyReviewMailbox.Ticket ticket) {
                            main.post(() -> emit(hostReviewDismissal(id, ticket)));
                        }
                        @Override public void present(SshKeyboardMailbox.Ticket ticket) throws VaultException {
                            if (closed) throw failure("SSH_CANCELLED");
                            main.post(() -> {
                                if (active == null || !active.id.equals(id) || sink == null) return;
                                try {
                                    secrets.requireSshConsumer();
                                    if (!active.connector.keyboardPending(ticket)) return;
                                    long remaining = ticket.deadline - SystemClock.elapsedRealtime();
                                    if (remaining <= 0) { active.connector.cancel(); return; }
                                    java.util.List<Map<String, Object>> prompts = new java.util.ArrayList<>();
                                    for (SshKeyboardChallenge.Prompt prompt : ticket.challenge.prompts)
                                        prompts.add(VaultCollections.map("text", prompt.text, "echo", prompt.echo));
                                    emit(VaultCollections.map("type", "keyboardChallenge", "requestId", id,
                                            "ticketId", ticket.id, "binding", ticket.binding, "round", ticket.challenge.round,
                                            "host", ticket.host, "port", ticket.port, "username", ticket.username, "hop", ticket.hop,
                                            "name", ticket.challenge.name, "instruction", ticket.challenge.instruction,
                                            "prompts", prompts, "remainingMillis", Math.min(60_000L, remaining)));
                                } catch (VaultException | RuntimeException failure) { active.connector.cancel(); }
                            });
                        }
                        @Override public void dismiss(SshKeyboardMailbox.Ticket ticket) {
                            main.post(() -> emit(VaultCollections.map("type", "keyboardChallengeDismissed", "requestId", id,
                                    "ticketId", ticket.id)));
                        }
                        @Override public void present(SshPasswordMailbox.Ticket ticket) throws VaultException {
                            if (closed) throw failure("SSH_CANCELLED");
                            main.post(() -> {
                                if (active == null || !active.id.equals(id) || sink == null) return;
                                try {
                                    secrets.requireSshConsumer();
                                    if (!active.connector.passwordPending(ticket)) return;
                                    long remaining = ticket.deadline - SystemClock.elapsedRealtime();
                                    if (remaining <= 0) { active.connector.cancel(); return; }
                                    emit(VaultCollections.map("type", ticket.purpose == SshPasswordMailbox.Purpose.PASSWORD
                                                    ? "passwordRequest" : "keyPassphraseRequest", "requestId", id,
                                            "ticketId", ticket.id, "binding", ticket.binding,
                                            "host", ticket.host, "port", ticket.port, "username", ticket.username, "hop", ticket.hop,
                                            "savedAvailable", ticket.savedAvailable, "savedOnly", ticket.savedOnly,
                                            "remainingMillis", Math.min(60_000L, remaining)));
                                } catch (VaultException | RuntimeException failure) { active.connector.cancel(); }
                            });
                        }
                        @Override public void dismiss(SshPasswordMailbox.Ticket ticket) {
                            main.post(() -> emit(VaultCollections.map("type", "passwordRequestDismissed", "requestId", id,
                                    "ticketId", ticket.id)));
                        }
                    };
    }

    static SshPasswordMailbox.Choice passwordResponseChoice(MethodCall call, byte[] secret) throws VaultException {
        boolean extended = call.arguments instanceof Map && (((Map<?, ?>)call.arguments).containsKey("useSaved")
                || ((Map<?, ?>)call.arguments).containsKey("save"));
        if (extended) exact(call, "requestId", "ticketId", "binding", "password", "useSaved", "save");
        else exact(call, "requestId", "ticketId", "binding", "password");
        boolean useSaved = extended && bool(call, "useSaved");
        boolean save = extended && bool(call, "save");
        if (useSaved) {
            if (save || secret.length != 0) throw parameters();
            return SshPasswordMailbox.Choice.SAVED;
        }
        SshSavedPassword.validateSecret(secret);
        return save ? SshPasswordMailbox.Choice.SAVE : SshPasswordMailbox.Choice.ONCE;
    }

    private void monitor(Defaults request) {
        if (idle != request || closed) return;
        try { checkIdle(request, false); main.postDelayed(() -> monitor(request), 100); }
        catch (VaultException failure) {
            retireIdle(); state(request.id, "cancelled", failure.code);
        }
    }
    private void checkIdle(Defaults request, boolean bounded) throws VaultException {
        if (closed || idle != request || request.cancelled.get()) throw failure("SSH_CANCELLED");
        secrets.requireSshConsumer();
        vault.session.assertEpoch(request.epoch);
        if (vault.contentRevision != request.revision) throw failure("VAULT_CHANGED");
        if (bounded && SystemClock.elapsedRealtime() >= request.deadline) throw failure("SSH_TIMED_OUT");
    }
    private void retireIdle() {
        Defaults previous = idle; idle = null;
        if (previous != null) {
            previous.cancelled.set(true);
            if (previous.mutation != null) previous.mutation.cancel();
        }
    }
    private void finishDefaultsCleanup() {
        try {
            vault.retryPasswordValidationCleanup();
            if (closed) defaultsWorker.shutdown();
        } catch (VaultException failure) {
            if (!cleanupQueued) {
                cleanupQueued = true;
                defaultsWorker.schedule(() -> { cleanupQueued = false; finishDefaultsCleanup(); }, 100, TimeUnit.MILLISECONDS);
            }
        }
    }
    private void state(String id, String state, String reason) {
        emit(reason == null ? VaultCollections.map("type", "state", "requestId", id, "state", state)
                : VaultCollections.map("type", "state", "requestId", id, "state", state, "reason", reason));
    }
    private void emit(Map<String, Object> event) { if (!closed && sink != null) sink.success(event); }
    private static String code(Throwable failure) {
        Throwable current = failure;
        for (int i = 0; i < 4 && current != null; i++, current = current.getCause())
            if (current instanceof VaultException) return ((VaultException)current).code;
        return "SSH_FAILED";
    }
    private static boolean isCancelled(String code) { return code.contains("CANCELLED"); }
    private void admit(String id) throws VaultException {
        if (requests.size() >= 4096 || !requests.add(id)) throw parameters();
    }
    private static void error(MethodChannel.Result result, String code) {
        result.error(code, "The SSH connection could not continue", null);
    }
    private static void exact(MethodCall call, String... fields) throws VaultException {
        if (!(call.arguments instanceof Map)) throw parameters();
        Set<String> expected = new HashSet<>(Arrays.asList(fields));
        if (!((Map<?, ?>)call.arguments).keySet().equals(expected)) throw parameters();
    }
    /** Production dispatch grammar, kept Android-independent for strict MethodCall tests. */
    static boolean authenticationContinuation(MethodCall call) throws VaultException {
        return authenticationContinuationMode(call) != SshPasswordConnector.ContinuationMode.NONE;
    }

    static SshPasswordConnector.ContinuationMode authenticationContinuationMode(MethodCall call) throws VaultException {
        boolean passwordExtended = call.arguments instanceof Map && ((Map<?, ?>)call.arguments).containsKey("useSavedPassword");
        boolean keyExtended = call.arguments instanceof Map && ((Map<?, ?>)call.arguments).containsKey("passphrase");
        switch (call.method) {
            case "ssh.passwordConnect":
                if (passwordExtended) exactWithContinuation(call, false, "requestId","host","port","username","password","columns","rows",
                        "useSavedPassword","savePassword");
                else exactWithContinuation(call, false, "requestId","host","port","username","password","columns","rows");
                break;
            case "ssh.configPasswordConnect":
                exactWithContinuation(call, true, "requestId","alias","binding","username","password","columns","rows",
                        "useSavedPassword","savePassword");
                break;
            case "ssh.keyConnect":
                if (keyExtended) exactWithContinuation(call, false, "requestId","host","port","username","keyId","columns","rows",
                        "passphrase","useSavedPassphrase","savePassphrase");
                else exactWithContinuation(call, false, "requestId","host","port","username","keyId","columns","rows");
                break;
            case "ssh.configConnect":
                if (keyExtended) exactWithContinuation(call, true, "requestId","alias","binding","username","keyId","columns","rows",
                        "passphrase","useSavedPassphrase","savePassphrase");
                else exactWithContinuation(call, true, "requestId","alias","binding","username","keyId","columns","rows");
                break;
            case "ssh.keyboardConnect":
                exactWithJumps(call, false, "requestId","host","port","username","columns","rows"); return SshPasswordConnector.ContinuationMode.NONE;
            case "ssh.configKeyboardConnect":
                exactWithJumps(call, true, "requestId","alias","binding","username","columns","rows"); return SshPasswordConnector.ContinuationMode.NONE;
            default: throw parameters();
        }
        Map<?, ?> arguments = (Map<?, ?>)call.arguments;
        if (arguments.containsKey("autoKeyboardInteractive") && bool(call, "autoKeyboardInteractive"))
            return SshPasswordConnector.ContinuationMode.AUTOMATIC;
        if (arguments.containsKey("continueKeyboardInteractive") && bool(call, "continueKeyboardInteractive"))
            return SshPasswordConnector.ContinuationMode.STRICT;
        return SshPasswordConnector.ContinuationMode.NONE;
    }
    private static void exactWithContinuation(MethodCall call, boolean allowJumps, String... required) throws VaultException {
        if (!(call.arguments instanceof Map)) throw parameters();
        Set<String> expected = new HashSet<>(Arrays.asList(required));
        Map<?, ?> arguments = (Map<?, ?>)call.arguments;
        if (allowJumps && arguments.containsKey("jumps")) expected.add("jumps");
        if (arguments.containsKey("continueKeyboardInteractive") && arguments.containsKey("autoKeyboardInteractive"))
            throw parameters();
        if (arguments.containsKey("continueKeyboardInteractive")) {
            expected.add("continueKeyboardInteractive"); bool(call, "continueKeyboardInteractive");
        }
        if (arguments.containsKey("autoKeyboardInteractive")) {
            expected.add("autoKeyboardInteractive"); bool(call, "autoKeyboardInteractive");
        }
        if (!arguments.keySet().equals(expected)) throw parameters();
    }
    private static void exactWithJumps(MethodCall call, boolean allowJumps, String... fields) throws VaultException {
        if (!(call.arguments instanceof Map)) throw parameters();
        Set<String> expected = new HashSet<>(Arrays.asList(fields));
        if (allowJumps && ((Map<?, ?>)call.arguments).containsKey("jumps")) expected.add("jumps");
        if (!((Map<?, ?>)call.arguments).keySet().equals(expected)) throw parameters();
    }
    private static String id(MethodCall call) throws VaultException {
        String id = text(call, "requestId");
        if (!id.matches("[A-Za-z0-9_-]{1,128}")) throw parameters();
        return id;
    }
    private static String text(MethodCall call, String key) throws VaultException {
        Object value = call.argument(key); if (!(value instanceof String)) throw parameters(); return (String)value;
    }
    private static String optionalText(MethodCall call, String key) throws VaultException {
        Object value = call.argument(key);
        if (value == null) return "";
        if (!(value instanceof String)) throw parameters();
        return (String)value;
    }
    private static boolean bool(MethodCall call, String key) throws VaultException {
        Object value = call.argument(key); if (!(value instanceof Boolean)) throw parameters(); return (Boolean)value;
    }
    private static int integer(MethodCall call, String key, int minimum, int maximum) throws VaultException {
        Object value = call.argument(key);
        if (!(value instanceof Integer) || (Integer)value < minimum || (Integer)value > maximum) throw parameters();
        return (Integer)value;
    }
    private static VaultException parameters() { return failure("PARAMETERS"); }
    private static VaultException failure(String code) { return new VaultException(code, "The SSH request is unavailable"); }
    @Override public void close() {
        if (closed) return;
        closed = true; retireIdle(); profiles.close();
        if (active != null) active.connector.cancel();
        handedOff = null;
        channel.setStreamHandler(null); sink = null; defaultsWorker.execute(this::finishDefaultsCleanup);
        forwardWorker.shutdown();
    }
}
