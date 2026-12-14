package im.majo.ctos;

import android.os.SystemClock;
import im.majo.ctos.host.HostLinux;
import java.io.ByteArrayOutputStream;
import java.io.DataInputStream;
import java.io.IOException;
import java.io.InputStream;
import java.io.OutputStream;
import java.net.InetAddress;
import java.net.ServerSocket;
import java.net.Socket;
import java.lang.reflect.Field;
import java.lang.reflect.Method;
import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.nio.file.NoSuchFileException;
import java.nio.file.Path;
import java.security.MessageDigest;
import java.util.ArrayList;
import java.util.Arrays;
import java.util.Base64;
import java.util.HashMap;
import java.util.List;
import java.util.Map;
import java.util.UUID;
import java.util.concurrent.TimeUnit;
import java.util.concurrent.atomic.AtomicReference;
import java.util.stream.Stream;

/** Real connector/vault/JNI against loopback sshd; the host Android APIs are fixture shims. */
public final class SshProductDockerTest {
    private static final String ADDRESS = "127.0.0.1";
    private static volatile String privateKeyBinding;
    private static volatile String targetKeyBinding;
    private static volatile String otherKeyBinding;
    private static volatile String jumpKeyPath;
    private static final int JUMP_PORT = 22221, OTHER_PORT = 22223, TARGET_PORT = 22222;
    private static final int CONFIG_FORWARD_PORT = 15080, CONFIG_DYNAMIC_PORT = 15081;
    private static final int CONFIG_FORWARD_IPV6_PORT = 15082;
    private static final int CONFIG_FORWARD_CONFLICT_PORT = 15083;
    private static final int CONFIG_FORWARD_DENIED_PORT = 15084;
    private static final int CONFIG_FORWARD_UNREACHABLE_PORT = 15085;
    private static final int CONFIG_REMOTE_FORWARD_PORT = 15086;
    private static final int CONFIG_REMOTE_FORWARD_DENIED_PORT = 15087;
    private static final String JUMP_USER = "ctosjump", OTHER_USER = "ctosother", TARGET_USER = "ctostarget";
    private static final String OTHER_KBI_USER = "ctosotherkbi",
            OTHER_KBI_MULTI_USER = "ctosothermultikbi", OTHER_KBI_PARTIAL_USER = "ctosotherpartial";
    private static final String MULTI_KBI_USER = "ctosmulti", PARTIAL_KBI_USER = "ctospartial";
    private static final String TARGET_KBI_USER = "ctoskbiuser", TARGET_KBI_MULTI_USER = "ctoskbimulti",
            TARGET_KBI_PARTIAL_USER = "ctoskbipartial";
    private static final String MULTI_KBI_NEW_PASSWORD = "ctos-fixture-multi-new-secret";
    private static final long[] CONFIRM_DELAYS_MS = {3500, 1200, 800};
    private static final String JUMP_KEY_PASSPHRASE = "fixture-jump-passphrase";
    private static final String TARGET_KEY_PASSPHRASE = "fixture-target-passphrase";
    private static final String OTHER_KEY_PASSPHRASE = "fixture-other-passphrase";
    private static final char[] VAULT_PASSWORD = "disposable local fixture vault".toCharArray();

    private static boolean kbiMode(String mode) {
        return "jump-kbi".equals(mode) || "jump-kbi-cancel".equals(mode)
                || "jump-kbi-multi".equals(mode) || "jump-kbi-partial".equals(mode)
                || "jump-kbi-wrong".equals(mode) || "jump-kbi-timeout".equals(mode);
    }

    private static String jumpUser(String mode) {
        return "jump-kbi-multi".equals(mode) ? MULTI_KBI_USER
                : "jump-kbi-partial".equals(mode) ? PARTIAL_KBI_USER : JUMP_USER;
    }

    private static String otherUser(String mode) {
        return middleKbiMode(mode) && !"multi-jump-middle-kbi-multi".equals(mode)
                && !"multi-jump-middle-kbi-partial".equals(mode) ? OTHER_KBI_USER
                : "multi-jump-middle-kbi-multi".equals(mode) ? OTHER_KBI_MULTI_USER
                : "multi-jump-middle-kbi-partial".equals(mode) ? OTHER_KBI_PARTIAL_USER : OTHER_USER;
    }

    private static boolean middleRouteMode(String mode) {
        return middleKbiMode(mode) || "multi-jump-middle-key".equals(mode)
                || "multi-jump-middle-encrypted-key".equals(mode)
                || "multi-jump-middle-saved-passphrase".equals(mode)
                || "multi-jump-middle-key-prompt".equals(mode);
    }

    private static boolean middleKbiMode(String mode) {
        return "multi-jump-middle-kbi".equals(mode) || "multi-jump-middle-kbi-multi".equals(mode)
                || "multi-jump-middle-kbi-partial".equals(mode)
                || "multi-jump-middle-kbi-cancel".equals(mode)
                || "multi-jump-middle-kbi-wrong".equals(mode)
                || "multi-jump-middle-kbi-timeout".equals(mode);
    }

    private static String targetUser(String mode) {
        return "jump-password-target-kbi".equals(mode) || "jump-password-target-kbi-cancel".equals(mode)
                ? TARGET_KBI_USER
                : "jump-password-target-kbi-multi".equals(mode) ? TARGET_KBI_MULTI_USER
                : "jump-password-target-kbi-partial".equals(mode) ? TARGET_KBI_PARTIAL_USER : TARGET_USER;
    }

    private static boolean targetKbiMode(String mode) {
        return "jump-password-target-kbi".equals(mode) || "jump-password-target-kbi-multi".equals(mode)
                || "jump-password-target-kbi-partial".equals(mode)
                || "jump-password-target-kbi-cancel".equals(mode);
    }

    private static final class Store implements AppSecrets.Store {
        byte[] encrypted, quick = new byte[0];
        final boolean allowCommit;
        boolean committing;
        SshPasswordConnector revokeConnector;
        boolean revoked;

        void revokeView() {
            try {
                Field field = SshPasswordConnector.class.getDeclaredField("sharedView");
                field.setAccessible(true);
                SshSharedPublicView view = (SshSharedPublicView) field.get(revokeConnector);
                require(view != null && !revoked, "missing view or repeated write");
                require(!revokeConnector.trustCancellation().stopRequested(), "unexpected prior Stop");
                view.cancel();
                revoked = true;
            } catch (ReflectiveOperationException failure) { throw new AssertionError(failure); }
        }
        int commits;
        Store(byte[] encrypted, boolean allowCommit) {
            this.encrypted = encrypted;
            this.allowCommit = allowCommit;
        }
        @Override public byte[] read() {
            if (committing) throw new AssertionError("read during commit");
            return encrypted.clone();
        }
        @Override public byte[] quickMaterial() {
            if (committing) throw new AssertionError("quick read during commit");
            return quick.clone();
        }
        @Override public void commit(byte[] bytes, byte[] wrapper, AppSecrets.EffectGuard guard)
                throws IOException, VaultException {
            if (!allowCommit) throw new AssertionError("unexpected vault commit");
            committing = true;
            try {
                if (revokeConnector != null && "before".equals(System.getenv("CTOS_REVOKE_AT"))) revokeView();
                guard.beforeCommit();
                encrypted = bytes.clone();
                quick = wrapper == null ? new byte[0] : wrapper.clone();
                commits++;
                if (revokeConnector != null && "after".equals(System.getenv("CTOS_REVOKE_AT"))) revokeView();
            } finally { committing = false; }
        }
    }

    // Preserve the actual hop objects and observe the production close loop on its owner thread.
    private static final class OwnerProbe implements SshSessionOwner.Lifecycle {
        final java.util.concurrent.CountDownLatch released = new java.util.concurrent.CountDownLatch(1);
        final List<Integer> order = new ArrayList<>();
        final SshPasswordConnector connector;
        final SshSessionOwner owner;
        List<?> original;
        int releases;
        Throwable releaseFailure;
        final String fault = System.getenv("CTOS_OWNER_REVOKE_FAULT");
        final java.util.concurrent.CountDownLatch injected = new java.util.concurrent.CountDownLatch(1);
        volatile int attempts;
        SshSharedPublicView originalView;
        Thread creationThread;

        void installFault() throws ReflectiveOperationException {
            Field shared = SshPasswordConnector.class.getDeclaredField("sharedView");
            shared.setAccessible(true);
            originalView = (SshSharedPublicView) shared.get(connector);
            Field revoke = SshSharedPublicView.class.getDeclaredField("revoke");
            revoke.setAccessible(true);
            Runnable realRevoke = (Runnable) revoke.get(originalView);
            Field lease = SshSharedPublicView.class.getDeclaredField("managedLease");
            lease.setAccessible(true);
            Object realLease = lease.get(originalView);
            creationThread = Thread.currentThread();
            revoke.set(originalView, (Runnable) () -> {
                require(Thread.currentThread() == creationThread, "revocation migrated");
                attempts++;
                if ("not-started".equals(fault) && attempts == 1)
                    throw new SshCleanupNotStartedRuntime(realLease, "SSH_FILE_VIEW", "fixture pre-revoke");
                realRevoke.run();
                if ("unknown".equals(fault)) {
                    injected.countDown();
                    throw new IllegalStateException("fixture lost revoke acknowledgement");
                }
            });
        }

        void requireUnknown() throws Exception {
            require(injected.await(5, TimeUnit.SECONDS), "missing injected revoke");
            Field executor = SshSessionOwner.class.getDeclaredField("executor");
            executor.setAccessible(true);
            java.util.concurrent.ScheduledExecutorService queue =
                    (java.util.concurrent.ScheduledExecutorService) executor.get(owner);
            queue.schedule(() -> {
                Field shared = SshPasswordConnector.class.getDeclaredField("sharedView");
                shared.setAccessible(true);
                require(Thread.currentThread() == creationThread && shared.get(connector) == originalView,
                        "unknown cleanup lost owner");
                require(attempts == 1 && releases == 0 && order.isEmpty(), "unknown revoke repeated or released");
                try { originalView.cancel(); throw new AssertionError("unknown revoke falsely confirmed"); }
                catch (IllegalStateException expected) {
                    require(expected.getCause() != null && attempts == 1, "unknown revoke retried");
                }
                return null;
            }, 350, TimeUnit.MILLISECONDS).get(5, TimeUnit.SECONDS);
        }

        OwnerProbe(SshPasswordConnector connector) {
            this.connector = connector;
            owner = new SshSessionOwner(connector, "ssh", 80, 24, new SshTerminalState(),
                    Runnable::run, this, true);
        }

        void observe() throws ReflectiveOperationException {
            if (fault != null) installFault();
            Field hops = SshPasswordConnector.class.getDeclaredField("jumpHops");
            hops.setAccessible(true);
            original = (List<?>) hops.get(connector);
            require(original.size() == 3, "expected three live hops");
            hops.set(connector, new java.util.AbstractList<Object>() {
                @Override public int size() { return original.size(); }
                @Override public Object get(int index) {
                    if (StackWalker.getInstance().walk(frames -> frames.anyMatch(frame ->
                            frame.getClassName().equals(SshPasswordConnector.class.getName())
                                    && frame.getMethodName().equals("closeJumpConnection")))
                            && order.size() < 3) {
                        require(connector.trustCancellation().stopRequested(), "cleanup before Stop");
                        if (!order.isEmpty()) requireCleared(original.get(order.get(order.size() - 1)));
                        require(index == 2 - order.size(), "hop close order");
                        order.add(index);
                    }
                    return original.get(index);
                }
            });
        }

        static void requireCleared(Object hop) {
            try {
                for (String name : List.of("session", "childOwner", "callback", "handoff", "trust",
                        "source", "issued", "pending")) {
                    Field field = hop.getClass().getDeclaredField(name);
                    field.setAccessible(true);
                    require(field.get(hop) == null, "uncleared hop resource: " + name);
                }
            } catch (ReflectiveOperationException failure) { throw new AssertionError(failure); }
        }

        @Override public void state(String state) { }
        @Override public void released() {
            try {
                releases++;
                require(order.equals(List.of(2, 1, 0)), "release before all hops");
                for (Object hop : original) requireCleared(hop);
                int fd = HostLinux.transferredSocket();
                require(fd >= 0 && HostLinux.descriptorClosed(fd), "owner released with a live socket");
            } catch (Throwable failure) { releaseFailure = failure; }
            finally { released.countDown(); }
        }

        VaultException run() throws Exception {
            owner.startPublished(owner::begin);
            try {
                owner.connected.get(45, TimeUnit.SECONDS);
                throw new AssertionError("unexpected target connection");
            } catch (java.util.concurrent.ExecutionException failure) {
                if ("unknown".equals(fault)) {
                    requireUnknown();
                    if (!(failure.getCause() instanceof VaultException)) throw failure;
                    return (VaultException) failure.getCause();
                }
                require(released.await(10, TimeUnit.SECONDS), "owner release missing");
                if ("not-started".equals(fault)) {
                    require(attempts == 2, "exact pre-revoke retry missing");
                    System.out.println("OWNER_REVOKE fault=not-started attempts=2 actual=1");
                }
                if (releaseFailure != null) throw new AssertionError("early release", releaseFailure);
                require(releases == 1, "owner released more than once");
                System.out.println("OWNER_STOP closed=2,1,0 released=1");
                if (!(failure.getCause() instanceof VaultException)) throw failure;
                return (VaultException) failure.getCause();
            }
        }
    }

    private static final class Events implements SshPasswordConnector.Events {
        final String mode;
        final List<Thread> workers = new ArrayList<>();
        final AtomicReference<Throwable> workerFailure = new AtomicReference<>();
        final boolean[] confirmed = new boolean[3];
        final long[] elapsed = new long[3];
        volatile SshPasswordConnector connector;
        volatile boolean targetCancelled;
        volatile OwnerProbe probe;
        volatile byte[] keyboardSecret, targetKeyboardSecret;
        final boolean[] keyboardSeen = new boolean[2];
        int passwordPrompts, keyPhrasePrompts, keyboardPrompts, keyboardRoundsWithPrompts, keyboardNewPasswordPrompts, hostReviews;

        Events(String mode) { this.mode = mode; }

        @Override public void present(SshHostKeyReviewMailbox.Ticket ticket) {
            if ("jump-unknown-root".equals(mode)) {
                try { connector.decide(ticket.id, ticket.binding, false); }
                catch (Throwable failure) { workerFailure.compareAndSet(null, failure); }
                return;
            }
            if ("jump-changed".equals(mode)) {
                int order = hostReviews++;
                require(order == 0 && ticket.hop == 1 && ticket.changed
                                && ADDRESS.equals(ticket.host) && ticket.port == TARGET_PORT,
                        "wrong changed target host-key endpoint: order=" + order + " hop=" + ticket.hop
                                + " host=" + ticket.host + " port=" + ticket.port);
                Thread worker = new Thread(() -> {
                    try { require(connector.decide(ticket.id, ticket.binding, true),
                            "changed target host-key approval was rejected"); }
                    catch (Throwable failure) { workerFailure.compareAndSet(null, failure); }
                }, "fixture-target-changed-approval-" + order);
                worker.setDaemon(true);
                workers.add(worker);
                worker.start();
                return;
            }
            if ("jump-unknown".equals(mode)) {
                int order = hostReviews++;
                require(order == 0 && ticket.hop == 1 && !ticket.changed
                                && ADDRESS.equals(ticket.host) && ticket.port == TARGET_PORT,
                        "wrong rejected target host-key endpoint: order=" + order + " hop=" + ticket.hop
                                + " host=" + ticket.host + " port=" + ticket.port);
                Thread worker = new Thread(() -> {
                    try { connector.decide(ticket.id, ticket.binding, false); }
                    catch (Throwable failure) { workerFailure.compareAndSet(null, failure); }
                }, "fixture-target-host-rejection-" + order);
                worker.setDaemon(true);
                workers.add(worker);
                worker.start();
                return;
            }
            if ("jump-target-first-trust".equals(mode)) {
                int order = hostReviews++;
                require(order == 0 && ticket.hop == 1 && !ticket.changed
                                && ADDRESS.equals(ticket.host) && ticket.port == TARGET_PORT,
                        "wrong target host-key review endpoint: order=" + order + " hop=" + ticket.hop
                                + " host=" + ticket.host + " port=" + ticket.port);
                Thread worker = new Thread(() -> {
                    try { require(connector.decide(ticket.id, ticket.binding, true),
                            "target host-key approval was rejected"); }
                    catch (Throwable failure) { workerFailure.compareAndSet(null, failure); }
                }, "fixture-target-host-approval-" + order);
                worker.setDaemon(true);
                workers.add(worker);
                worker.start();
                return;
            }
            if ("direct-first-trust-save".equals(mode)) {
                int order = hostReviews++;
                require(order == 0 && ticket.hop == 0 && !ticket.changed
                                && ADDRESS.equals(ticket.host) && ticket.port == TARGET_PORT,
                        "wrong direct host-key review endpoint: order=" + order + " hop=" + ticket.hop
                                + " host=" + ticket.host + " port=" + ticket.port);
                Thread worker = new Thread(() -> {
                    try { require(connector.decide(ticket.id, ticket.binding, true),
                            "direct host-key approval was rejected"); }
                    catch (Throwable failure) { workerFailure.compareAndSet(null, failure); }
                }, "fixture-direct-host-approval-" + order);
                worker.setDaemon(true);
                workers.add(worker);
                worker.start();
                return;
            }
            if ("jump-first-trust".equals(mode)) {
                int order = hostReviews++;
                require(order == 0 && ticket.hop == 0 && !ticket.changed
                                && ADDRESS.equals(ticket.host) && ticket.port == JUMP_PORT,
                        "wrong host-key review endpoint: order=" + order + " hop=" + ticket.hop
                                + " host=" + ticket.host + " port=" + ticket.port);
                Thread worker = new Thread(() -> {
                    try { require(connector.decide(ticket.id, ticket.binding, true),
                            "host-key approval was rejected"); }
                    catch (Throwable failure) { workerFailure.compareAndSet(null, failure); }
                }, "fixture-host-approval-" + order);
                worker.setDaemon(true);
                workers.add(worker);
                worker.start();
                return;
            }
            if ("multi-jump-middle-cancel".equals(mode)) {
                int order = hostReviews++;
                require(order == 0 && ticket.hop == 1 && !ticket.changed
                                && ADDRESS.equals(ticket.host) && ticket.port == OTHER_PORT,
                        "wrong middle-hop cancellation endpoint: order=" + order + " hop=" + ticket.hop
                                + " host=" + ticket.host + " port=" + ticket.port);
                Thread worker = new Thread(() -> {
                    try { connector.cancel(); }
                    catch (Throwable failure) { workerFailure.compareAndSet(null, failure); }
                }, "fixture-middle-host-cancel-" + order);
                worker.setDaemon(true);
                workers.add(worker);
                worker.start();
                return;
            }
            if ("multi-jump-middle-trust".equals(mode) || "multi-jump-middle-changed".equals(mode)) {
                boolean changed = "multi-jump-middle-changed".equals(mode);
                int order = hostReviews++;
                require(order == 0 && ticket.hop == 1 && ticket.changed == changed
                                && ADDRESS.equals(ticket.host) && ticket.port == OTHER_PORT,
                        "wrong middle-hop host-key review endpoint: order=" + order + " hop=" + ticket.hop
                                + " changed=" + ticket.changed + " host=" + ticket.host
                                + " port=" + ticket.port);
                Thread worker = new Thread(() -> {
                    try { require(connector.decide(ticket.id, ticket.binding, true),
                            "middle-hop host-key approval was rejected"); }
                    catch (Throwable failure) { workerFailure.compareAndSet(null, failure); }
                }, "fixture-middle-host-approval-" + order);
                worker.setDaemon(true);
                workers.add(worker);
                worker.start();
                return;
            }
            throw new AssertionError("unexpected host-key approval request");
        }
        @Override public void dismiss(SshHostKeyReviewMailbox.Ticket ticket) { }
        @Override public void present(SshKeyboardMailbox.Ticket ticket) {
            boolean targetKbi = targetKbiMode(mode);
            boolean middleKbi = middleKbiMode(mode);
            if (!kbiMode(mode) && !targetKbi && !middleKbi)
                throw new AssertionError("unexpected keyboard prompt");
            int sequence = keyboardPrompts++;
            int hop = ticket.hop;
            require(sequence < 8 && ADDRESS.equals(ticket.host)
                    && (targetKbi
                            ? hop == 1 && ticket.port == TARGET_PORT && targetUser(mode).equals(ticket.username)
                            : middleKbi
                                    ? hop == 1 && ticket.port == OTHER_PORT && otherUser(mode).equals(ticket.username)
                                    : hop == 0 && ticket.port == JUMP_PORT && jumpUser(mode).equals(ticket.username)),
                    "wrong keyboard prompt: sequence=" + sequence + " hop=" + ticket.hop
                            + " host=" + ticket.host + " port=" + ticket.port + " user=" + ticket.username);
            keyboardSeen[hop] = true;
            if (!ticket.challenge.prompts.isEmpty()) keyboardRoundsWithPrompts++;
            if ("jump-kbi-cancel".equals(mode) || "jump-password-target-kbi-cancel".equals(mode)
                    || "multi-jump-middle-kbi-cancel".equals(mode)) {
                Thread worker = new Thread(() -> {
                    try { connector.cancel(); }
                    catch (Throwable failure) { workerFailure.compareAndSet(null, failure); }
                }, "fixture-keyboard-cancel-0");
                worker.setDaemon(true);
                workers.add(worker);
                worker.start();
                return;
            }
            // Leave the round unanswered; the owner deadline must end the attempt.
            if ("jump-kbi-timeout".equals(mode) || "multi-jump-middle-kbi-timeout".equals(mode)) return;
            final boolean multiRound = "jump-kbi-multi".equals(mode)
                    || "jump-password-target-kbi-multi".equals(mode)
                    || "multi-jump-middle-kbi-multi".equals(mode);
            final boolean wrongAnswer = "jump-kbi-wrong".equals(mode)
                    || "multi-jump-middle-kbi-wrong".equals(mode);
            Thread worker = new Thread(() -> {
                try {
                    byte[] secret = hop == 0 || middleKbi ? keyboardSecret : targetKeyboardSecret;
                    java.util.List<String> answers = new java.util.ArrayList<>();
                    for (SshKeyboardChallenge.Prompt prompt : ticket.challenge.prompts) {
                        String lower = prompt.text.toLowerCase(java.util.Locale.ROOT);
                        if (multiRound && (lower.contains("new password") || lower.contains("retype"))) {
                            answers.add(MULTI_KBI_NEW_PASSWORD);
                            keyboardNewPasswordPrompts++;
                        } else if (wrongAnswer) answers.add("fixture-wrong-kbi-answer");
                        else answers.add(new String(secret, StandardCharsets.UTF_8));
                    }
                    require(connector.respondKeyboard(ticket.id, ticket.binding, answers),
                            "keyboard response was rejected");
                } catch (Throwable failure) { workerFailure.compareAndSet(null, failure); }
            }, "fixture-keyboard-confirmation-0");
            worker.setDaemon(true);
            workers.add(worker);
            worker.start();
        }
        @Override public void dismiss(SshKeyboardMailbox.Ticket ticket) { }
        @Override public void present(SshPasswordMailbox.Ticket ticket) {
            if (ticket.purpose == SshPasswordMailbox.Purpose.KEY_PASSPHRASE) {
                boolean middle = "multi-jump-middle-key-prompt".equals(mode);
                require(middle || "jump-password-target-key-prompt".equals(mode),
                        "unexpected key passphrase prompt");
                int sequence = keyPhrasePrompts++;
                require(sequence == 0 && ticket.hop == 1 && ADDRESS.equals(ticket.host)
                                && ticket.port == (middle ? OTHER_PORT : TARGET_PORT)
                                && (middle ? OTHER_USER : TARGET_USER).equals(ticket.username),
                        "wrong key passphrase prompt: hop=" + ticket.hop + " host=" + ticket.host
                                + " port=" + ticket.port + " user=" + ticket.username);
                Thread worker = new Thread(() -> {
                    try {
                        byte[] phrase = (middle ? OTHER_KEY_PASSPHRASE : TARGET_KEY_PASSPHRASE)
                                .getBytes(StandardCharsets.UTF_8);
                        require(connector.respondPassword(ticket.id, ticket.binding, phrase,
                                SshPasswordMailbox.Choice.ONCE), "key passphrase response was rejected");
                    } catch (Throwable failure) { workerFailure.compareAndSet(null, failure); }
                }, "fixture-key-phrase-0");
                worker.setDaemon(true);
                workers.add(worker);
                worker.start();
                return;
            }
            require(mode.startsWith("jump") || "multi-jump-target-cancel".equals(mode),
                    "unexpected password prompt");
            int hop = ticket.hop;
            int sequence = passwordPrompts++;
            boolean targetCancel = "multi-jump-target-cancel".equals(mode);
            if (targetCancel && probe != null) {
                try { probe.observe(); }
                catch (ReflectiveOperationException failure) { throw new AssertionError(failure); }
            }
            boolean threeHop = mode.startsWith("multi-jump");
            require(hop < 3 && ticket.savedOnly && ticket.savedAvailable
                    && ticket.purpose == SshPasswordMailbox.Purpose.PASSWORD
                    && ADDRESS.equals(ticket.host)
                    && ticket.port == (hop == 0 ? JUMP_PORT
                            : threeHop && hop == 1 ? OTHER_PORT : TARGET_PORT)
                    && (hop == 0 ? JUMP_USER
                            : threeHop && hop == 1 ? OTHER_USER : TARGET_USER).equals(ticket.username)
                    && (targetCancel ? sequence == 0 && hop == 2 : hop == sequence),
                    "wrong saved-password prompt or hop order");
            Thread worker = new Thread(() -> {
                try {
                    long start = System.nanoTime();
                    long until = start + TimeUnit.MILLISECONDS.toNanos(CONFIRM_DELAYS_MS[hop]);
                    for (;;) {
                        long remaining = until - System.nanoTime();
                        if (remaining <= 0) break;
                        TimeUnit.NANOSECONDS.sleep(remaining);
                    }
                    elapsed[hop] = System.nanoTime() - start;
                    if (targetCancel || ("jump-cancel".equals(mode) && hop == 1)) {
                        if (probe == null) connector.cancel();
                        else probe.owner.stop(probe.owner.generation).get(5, TimeUnit.SECONDS);
                        targetCancelled = true;
                    } else {
                        confirmed[hop] = connector.respondPassword(ticket.id, ticket.binding,
                                new byte[0], SshPasswordMailbox.Choice.SAVED);
                        require(confirmed[hop], "saved-password confirmation was rejected");
                    }
                } catch (Throwable failure) { workerFailure.compareAndSet(null, failure); }
            }, "fixture-saved-confirmation-" + hop);
            worker.setDaemon(true);
            workers.add(worker);
            worker.start();
        }

        void awaitWorkers() throws Exception {
            for (Thread worker : workers) {
                worker.join(10_000);
                require(!worker.isAlive(), "saved-password confirmation did not finish");
            }
            Throwable failure = workerFailure.get();
            if (failure != null) throw new AssertionError("saved-password confirmation failed", failure);
        }

        void requirePrompts(int count, boolean cancelledTarget) {
            require(passwordPrompts == count, "wrong number of saved-password prompts");
            for (int hop = 0; hop < count; hop++) {
                require(elapsed[hop] >= TimeUnit.MILLISECONDS.toNanos(CONFIRM_DELAYS_MS[hop]),
                        "saved-password confirmation was not delayed long enough");
                require(confirmed[hop] == !(cancelledTarget && hop == 1), "wrong confirmation result");
            }
            require(targetCancelled == cancelledTarget, "wrong target cancellation result");
        }

        void requireTargetCancel() {
            require(passwordPrompts == 1, "wrong number of saved-password prompts at the target");
            require(elapsed[2] >= TimeUnit.MILLISECONDS.toNanos(CONFIRM_DELAYS_MS[2]),
                    "target cancellation was not delayed long enough");
            require(!confirmed[2] && targetCancelled, "target saved-password prompt was not cancelled");
        }
    }

    private static void require(boolean condition, String message) {
        if (!condition) throw new AssertionError(message);
    }

    private static void requireForwardBanner(Socket socket, String label) throws Exception {
        try (Socket current = socket) {
            current.setSoTimeout(8000);
            byte[] banner = new byte[256];
            int count = current.getInputStream().read(banner);
            if (count <= 4 || !new String(banner, 0, count, StandardCharsets.US_ASCII).startsWith("SSH-"))
                throw new AssertionError(label + " banner was not observed");
        }
    }

    private static void requireForwardRejected(String host, int port, String label,
            SshForwardManager manager, long deadline) throws Exception {
        try (Socket socket = new Socket()) {
            socket.connect(new java.net.InetSocketAddress(InetAddress.getByName(host), port), 800);
            socket.setSoTimeout(10_000);
            byte[] buffer = new byte[256];
            int count;
            try { count = socket.getInputStream().read(buffer); }
            catch (java.net.SocketTimeoutException stalled) {
                throw new AssertionError(label + " listener did not close the failed connection");
            }
            if (count > 0)
                throw new AssertionError(label + " produced data: "
                        + new String(buffer, 0, count, StandardCharsets.US_ASCII));
        }
        long until = Math.min(deadline, SystemClock.elapsedRealtime() + 10_000);
        while (SystemClock.elapsedRealtime() < until) {
            String detail = manager.failureDetail();
            if (detail.contains("SSH_FORWARD_OPEN")) return;
            Thread.sleep(10);
        }
        throw new AssertionError(label + " failure was not recorded: " + manager.failureDetail());
    }

    private static String forwardExposureDigest(AppSecrets vault, long deadline, String alias)
            throws Exception {
        AppSecrets.BundleContext context = vault.newBundleContext(deadline, () -> { });
        try (SshConnectionMaterial.Snapshot snapshot = vault.sshLibrarySnapshot(context)) {
            SshConfigEvaluator.ProfilePlan plan = SshConnectionMaterial.profilePlan(snapshot.manifest,
                    SshConnectionMaterial.ROOT, alias, "", deadline, () -> { });
            return SshForwardPlan.digest(SshForwardPlan.from(plan));
        } finally { vault.cancelBundleContext(context); }
    }

    private static void requireRefusedEventually(String host, int port, String label, long deadline)
            throws Exception {
        long until = Math.min(deadline, SystemClock.elapsedRealtime() + 5_000);
        while (SystemClock.elapsedRealtime() < until) {
            try (Socket socket = new Socket()) {
                socket.connect(new java.net.InetSocketAddress(InetAddress.getByName(host), port), 400);
            } catch (IOException refused) { return; }
            Thread.sleep(50);
        }
        throw new AssertionError(label + " still accepts connections");
    }

    private static void requireRefused(String host, int port, String label) throws Exception {
        try (Socket socket = new Socket()) {
            socket.connect(new java.net.InetSocketAddress(InetAddress.getByName(host), port), 800);
            throw new AssertionError(label + " still accepts connections");
        } catch (IOException expected) { }
    }

    private static String publicKey(Path path) throws Exception {
        String[] fields = Files.readString(path, StandardCharsets.US_ASCII).trim().split("\\s+");
        require(fields.length >= 2 && "ssh-ed25519".equals(fields[0]) && fields[1].matches("[A-Za-z0-9+/=]+"),
                "unexpected fixture public key");
        return fields[0] + " " + fields[1];
    }

    private static Store encryptedStore(String mode, byte[] jumpSecret, byte[] targetSecret,
            String jumpKey, String targetKey) throws Exception {
        SshSavedPassword jumpPassword = new SshSavedPassword(new SshPasswordProfile(ADDRESS, JUMP_PORT, jumpUser(mode)));
        SshSavedPassword targetPassword = new SshSavedPassword(new SshPasswordProfile(ADDRESS, TARGET_PORT, TARGET_USER));
        String config = "Host jump\n HostName " + ADDRESS + "\n Port " + JUMP_PORT + "\n User " + jumpUser(mode)
                + "\n PreferredAuthentications publickey,password,keyboard-interactive\n"
                + "\n UserKnownHostsFile ~/.ssh/known_hosts\n"
                + ("jump-unknown-root".equals(mode) || "jump-first-trust".equals(mode)
                        ? " StrictHostKeyChecking ask\n" : " StrictHostKeyChecking yes\n")
                + ("multi-jump".equals(mode) || "multi-jump-middle-trust".equals(mode)
                        || "multi-jump-middle-changed".equals(mode)
                        || "multi-jump-middle-cancel".equals(mode)
                        || "multi-jump-target-cancel".equals(mode) || middleKbiMode(mode)
                        || middleRouteMode(mode)
                        ? "Host other\n HostName " + ADDRESS
                        + "\n Port 22223\n User " + otherUser(mode) + "\n UserKnownHostsFile ~/.ssh/known_hosts\n"
                        + ("multi-jump-middle-trust".equals(mode) || "multi-jump-middle-changed".equals(mode)
                                || "multi-jump-middle-cancel".equals(mode)
                                ? " StrictHostKeyChecking ask\n" : "")
                        : "")
                + "Host target\n HostName " + ADDRESS + "\n Port " + TARGET_PORT + "\n User " + targetUser(mode)
                + "\n UserKnownHostsFile ~/.ssh/known_hosts\n"
                + ("config-forward".equals(mode) || "direct-first-trust-save".equals(mode)
                        ? " LocalForward 127.0.0.1:" + CONFIG_FORWARD_PORT + " 127.0.0.1:" + TARGET_PORT
                          + "\n DynamicForward 127.0.0.1:" + CONFIG_DYNAMIC_PORT + "\n"
                        : "config-forward-duplicate".equals(mode)
                                ? " LocalForward 127.0.0.1:" + CONFIG_FORWARD_PORT + " 127.0.0.1:" + TARGET_PORT
                                  + "\n LocalForward 127.0.0.1:" + CONFIG_FORWARD_PORT + " 127.0.0.1:" + TARGET_PORT
                                  + "\n LocalForward [::1]:" + CONFIG_FORWARD_IPV6_PORT + " 127.0.0.1:" + TARGET_PORT
                                  + "\n LocalForward 127.0.0.1:" + CONFIG_FORWARD_CONFLICT_PORT + " 127.0.0.1:" + TARGET_PORT + "\n"
                        : "config-forward-failures".equals(mode)
                                ? " LocalForward 127.0.0.1:" + CONFIG_FORWARD_DENIED_PORT + " 127.0.0.1:22227"
                                  + "\n LocalForward 127.0.0.1:" + CONFIG_FORWARD_UNREACHABLE_PORT + " 127.0.0.1:22228\n"
                        : "config-remote-forward".equals(mode)
                                ? " RemoteForward 127.0.0.1:" + CONFIG_REMOTE_FORWARD_PORT + " 127.0.0.1:" + TARGET_PORT
                                  + "\n RemoteForward 127.0.0.1:" + CONFIG_REMOTE_FORWARD_DENIED_PORT + " 127.0.0.1:" + TARGET_PORT + "\n"
                                : "")
                + ("jump-unknown".equals(mode) || "jump-target-first-trust".equals(mode)
                        || "jump-changed".equals(mode) || "direct-first-trust-save".equals(mode)
                        ? " StrictHostKeyChecking ask\n" : " StrictHostKeyChecking yes\n")
                + ("gate".equals(mode) ? " ProxyJump jump\n"
                        : "direct-none".equals(mode) ? " ProxyJump none\n"
                        : "multi-jump".equals(mode) || "multi-jump-middle-trust".equals(mode)
                                || "multi-jump-middle-changed".equals(mode)
                                || "multi-jump-middle-cancel".equals(mode)
                                || "multi-jump-target-cancel".equals(mode) || middleKbiMode(mode)
                                || middleRouteMode(mode)
                                ? " ProxyJump jump,other\n"
                        : mode.startsWith("jump") ? " ProxyJump jump\n ConnectTimeout 2\n" : "");
        byte[] configBytes = config.getBytes(StandardCharsets.US_ASCII);
        String otherKey = publicKey(Path.of(jumpKeyPath).resolveSibling("other_host.pub"));
        String rogueKey = publicKey(Path.of(jumpKeyPath).resolveSibling("rogue_host.pub"));
        byte[] hosts = (("jump-unknown-root".equals(mode) || "jump-first-trust".equals(mode) ? ""
                : "[" + ADDRESS + "]:" + JUMP_PORT + " " + jumpKey + "\n")
                + ("multi-jump".equals(mode) || "multi-jump-target-cancel".equals(mode)
                        || middleRouteMode(mode)
                        ? "[" + ADDRESS + "]:" + OTHER_PORT + " " + otherKey + "\n"
                        : "multi-jump-middle-changed".equals(mode)
                                ? "[" + ADDRESS + "]:" + OTHER_PORT + " " + rogueKey + "\n"
                                : "")
                + ("jump-unknown".equals(mode) || "jump-target-first-trust".equals(mode)
                        || "direct-first-trust-save".equals(mode) ? ""
                        : "[" + ADDRESS + "]:" + TARGET_PORT + " " + targetKey + "\n"))
                .getBytes(StandardCharsets.US_ASCII);
        boolean encryptedJumpClient = "jump-save-passphrase".equals(mode);
        String jumpClientName = encryptedJumpClient ? "jump_client_enc" : "jump_client";
        Path clientKey = Path.of(jumpKeyPath).resolveSibling(jumpClientName);
        Path clientPublic = Path.of(jumpKeyPath).resolveSibling(jumpClientName + ".pub");
        byte[] privateBody = Files.readAllBytes(clientKey);
        String[] publicFields = Files.readString(clientPublic, StandardCharsets.US_ASCII).trim().split("\\s+");
        String publicLine = publicFields[0] + " " + publicFields[1] + "\n";
        byte[] publicBlob = Base64.getDecoder().decode(publicFields[1]);
        String identity = "ctos-key-" + SshConnectionMaterial.hex(VaultCodec.digest(publicBlob));
        String keyPath = ".ssh/" + jumpClientName;
        String binding = SshConnectionMaterial.bindingId(keyPath, identity);
        privateKeyBinding = binding;
        String targetClientName = "jump-password-target-encrypted-key".equals(mode)
                || "jump-password-target-key-prompt".equals(mode) ? "target_client_enc" : "target_client";
        Path targetClientKey = Path.of(jumpKeyPath).resolveSibling(targetClientName);
        Path targetClientPublic = Path.of(jumpKeyPath).resolveSibling(targetClientName + ".pub");
        byte[] targetPrivateBody = Files.readAllBytes(targetClientKey);
        String[] targetPublicFields = Files.readString(targetClientPublic, StandardCharsets.US_ASCII)
                .trim().split("\\s+");
        String targetPublicLine = targetPublicFields[0] + " " + targetPublicFields[1] + "\n";
        byte[] targetPublicBlob = Base64.getDecoder().decode(targetPublicFields[1]);
        String targetIdentityValue = "ctos-key-" + SshConnectionMaterial.hex(VaultCodec.digest(targetPublicBlob));
        String targetKeyPath = ".ssh/" + targetClientName;
        String targetBinding = SshConnectionMaterial.bindingId(targetKeyPath, targetIdentityValue);
        targetKeyBinding = targetBinding;
        String otherClientName = "multi-jump-middle-encrypted-key".equals(mode)
                || "multi-jump-middle-saved-passphrase".equals(mode)
                || "multi-jump-middle-key-prompt".equals(mode) ? "other_client_enc" : "other_client";
        Path otherClientKey = Path.of(jumpKeyPath).resolveSibling(otherClientName);
        Path otherClientPublic = Path.of(jumpKeyPath).resolveSibling(otherClientName + ".pub");
        byte[] otherPrivateBody = Files.readAllBytes(otherClientKey);
        String[] otherPublicFields = Files.readString(otherClientPublic, StandardCharsets.US_ASCII)
                .trim().split("\\s+");
        String otherPublicLine = otherPublicFields[0] + " " + otherPublicFields[1] + "\n";
        byte[] otherPublicBlob = Base64.getDecoder().decode(otherPublicFields[1]);
        String otherIdentityValue = "ctos-key-" + SshConnectionMaterial.hex(VaultCodec.digest(otherPublicBlob));
        String otherKeyPath = ".ssh/" + otherClientName;
        String otherBinding = SshConnectionMaterial.bindingId(otherKeyPath, otherIdentityValue);
        otherKeyBinding = otherBinding;
        String savedOtherPhraseId = "multi-jump-middle-saved-passphrase".equals(mode)
                ? "ctos-key-phrase-" + SshConnectionMaterial.hex(VaultCodec.digest(
                        otherBinding.getBytes(StandardCharsets.US_ASCII))) : null;
        byte[] salt = new byte[16], key = null, plain = null;
        Arrays.fill(salt, (byte)7);
        java.util.List<VaultManifest.FileObject> files = new java.util.ArrayList<>();
        files.add(new VaultManifest.FileObject(VaultManifest.FileType.CONFIG,
                SshConnectionMaterial.id("config", SshConnectionMaterial.ROOT), SshConnectionMaterial.ROOT,
                SshConnectionMaterial.id("config-owner", SshConnectionMaterial.ROOT), configBytes,
                List.of(SshConnectionMaterial.HOSTS)));
        files.add(new VaultManifest.FileObject(VaultManifest.FileType.KNOWN_HOSTS,
                SshConnectionMaterial.id("hosts", SshConnectionMaterial.HOSTS), SshConnectionMaterial.HOSTS,
                SshConnectionMaterial.id("hosts-owner", SshConnectionMaterial.HOSTS), hosts, List.of()));
        files.add(new VaultManifest.FileObject(VaultManifest.FileType.PRIVATE_KEY,
                SshConnectionMaterial.id("private", keyPath), keyPath, identity, privateBody, List.of()));
        files.add(new VaultManifest.FileObject(VaultManifest.FileType.PUBLIC_KEY,
                SshConnectionMaterial.id("public", keyPath), keyPath + ".pub", identity,
                publicLine.getBytes(StandardCharsets.US_ASCII), List.of()));
        VaultSshMetadata.KeyBinding keyBinding = new VaultSshMetadata.KeyBinding(binding,
                SshConnectionMaterial.id("private", keyPath), SshConnectionMaterial.id("public", keyPath),
                List.of(), null);
        SshConnectionMaterial.Key materialKey = new SshConnectionMaterial.Key(
                new VaultManifest(List.of(), files, List.of(keyBinding), List.of()), keyBinding);
        VaultSshMetadata.Account keyAccount = new SshConnectionMaterial.KeyAccount(
                new SshPasswordProfile(ADDRESS, JUMP_PORT, JUMP_USER), materialKey).declaration();
        files.add(new VaultManifest.FileObject(VaultManifest.FileType.PRIVATE_KEY,
                SshConnectionMaterial.id("private", targetKeyPath), targetKeyPath, targetIdentityValue,
                targetPrivateBody, List.of()));
        files.add(new VaultManifest.FileObject(VaultManifest.FileType.PUBLIC_KEY,
                SshConnectionMaterial.id("public", targetKeyPath), targetKeyPath + ".pub", targetIdentityValue,
                targetPublicLine.getBytes(StandardCharsets.US_ASCII), List.of()));
        VaultSshMetadata.KeyBinding targetKeyBindingValue = new VaultSshMetadata.KeyBinding(targetBinding,
                SshConnectionMaterial.id("private", targetKeyPath),
                SshConnectionMaterial.id("public", targetKeyPath), List.of(), null);
        SshConnectionMaterial.Key targetMaterialKey = new SshConnectionMaterial.Key(
                new VaultManifest(List.of(), files, List.of(targetKeyBindingValue), List.of()),
                targetKeyBindingValue);
        VaultSshMetadata.Account targetKeyAccount = new SshConnectionMaterial.KeyAccount(
                new SshPasswordProfile(ADDRESS, TARGET_PORT, TARGET_USER), targetMaterialKey).declaration();
        files.add(new VaultManifest.FileObject(VaultManifest.FileType.PRIVATE_KEY,
                SshConnectionMaterial.id("private", otherKeyPath), otherKeyPath, otherIdentityValue,
                otherPrivateBody, List.of()));
        files.add(new VaultManifest.FileObject(VaultManifest.FileType.PUBLIC_KEY,
                SshConnectionMaterial.id("public", otherKeyPath), otherKeyPath + ".pub", otherIdentityValue,
                otherPublicLine.getBytes(StandardCharsets.US_ASCII), List.of()));
        VaultSshMetadata.KeyBinding otherKeyBindingValue = new VaultSshMetadata.KeyBinding(otherBinding,
                SshConnectionMaterial.id("private", otherKeyPath),
                SshConnectionMaterial.id("public", otherKeyPath), List.of(), savedOtherPhraseId);
        VaultManifest.Entry savedOtherPhrase = savedOtherPhraseId == null ? null
                : new VaultManifest.Entry(VaultManifest.EntryType.SSH_KEY_PASSPHRASE,
                        savedOtherPhraseId, "key:" + otherIdentityValue, "Other key", "", 0, 0,
                        OTHER_KEY_PASSPHRASE.getBytes(StandardCharsets.UTF_8));
        SshConnectionMaterial.Key otherMaterialKey = new SshConnectionMaterial.Key(
                new VaultManifest(savedOtherPhrase == null ? List.of() : List.of(savedOtherPhrase),
                        files, List.of(otherKeyBindingValue), List.of()),
                otherKeyBindingValue);
        VaultSshMetadata.Account otherKeyAccount = new SshConnectionMaterial.KeyAccount(
                new SshPasswordProfile(ADDRESS, OTHER_PORT, OTHER_USER), otherMaterialKey).declaration();
        java.util.List<VaultManifest.Entry> entries = new java.util.ArrayList<>();
        if (savedOtherPhrase != null) entries.add(savedOtherPhrase);
        java.util.List<VaultSshMetadata.Account> accounts = new java.util.ArrayList<>();
        if (!"jump-save-password".equals(mode))
            entries.add(new VaultManifest.Entry(VaultManifest.EntryType.SSH_PASSWORD, jumpPassword.entryId,
                    jumpPassword.target, "Jump", "", 0, 0, jumpSecret));
        if (!"direct-first-trust-save".equals(mode))
            entries.add(new VaultManifest.Entry(VaultManifest.EntryType.SSH_PASSWORD, targetPassword.entryId,
                    targetPassword.target, "Target", "", 0, 0, targetSecret));
        if (!"jump-save-password".equals(mode)) accounts.add(jumpPassword.account());
        if (!"direct-first-trust-save".equals(mode)) accounts.add(targetPassword.account());
        accounts.add(keyAccount);
        accounts.add(targetKeyAccount);
        accounts.add(otherKeyAccount);
        try (VaultManifest manifest = new VaultManifest(entries, files,
                List.of(keyBinding, targetKeyBindingValue, otherKeyBindingValue), accounts)) {
            key = VaultEnvelope.derive(VAULT_PASSWORD, salt);
            plain = manifest.encode();
            return new Store(VaultEnvelope.encrypt(UUID.randomUUID(), 7, salt, key, plain).encode(),
                    "jump-first-trust".equals(mode) || "jump-save-password".equals(mode)
                            || "jump-save-passphrase".equals(mode)
                            || "multi-jump-middle-trust".equals(mode)
                            || "multi-jump-middle-changed".equals(mode)
                            || "jump-target-first-trust".equals(mode) || "jump-changed".equals(mode)
                            || "direct-first-trust-save".equals(mode));
        } finally {
            VaultCodec.wipe(configBytes); VaultCodec.wipe(hosts); VaultCodec.wipe(salt);
            VaultCodec.wipe(key); VaultCodec.wipe(plain);
        }
    }

    private static String configBinding(AppSecrets vault, long deadline, String alias) throws Exception {
        AppSecrets.BundleContext context = vault.newBundleContext(deadline, () -> { });
        try (SshConnectionMaterial.Snapshot snapshot = vault.sshLibrarySnapshot(context)) {
            return SshConnectionMaterial.configBinding(snapshot, alias);
        } finally { vault.cancelBundleContext(context); }
    }

    private static String selectionBinding(AppSecrets vault, long deadline, boolean checkList) throws Exception {
        AppSecrets.BundleContext context = vault.newBundleContext(deadline, () -> { });
        try (SshConnectionMaterial.Snapshot snapshot = vault.sshLibrarySnapshot(context)) {
            String binding = SshConnectionMaterial.configBinding(snapshot, "target");
            if (!checkList) return binding;
            VaultManifest.FileObject config = SshConnectionMaterial.file(snapshot.manifest, SshConnectionMaterial.ROOT);
            require(config != null && new String(config.content, StandardCharsets.US_ASCII)
                    .contains("\n ProxyJump none\n"), "explicit ProxyJump none is missing");
            SshConnectionMaterial.CatalogScan scan = SshConnectionMaterial.catalog(snapshot.manifest,
                    SshConnectionMaterial.ROOT, deadline, () -> { });
            require(scan.catalog.entries.stream().anyMatch(entry -> "target".equals(entry.alias)),
                    "target alias is missing from the production catalog");
            int count = Math.max(1, scan.catalog.entries.size());
            SshConnectionMaterial.Limits share = new SshConnectionMaterial.Limits(
                    (SshConfigEvaluator.MAX_OPENS - scan.usage.opens) / count,
                    (SshConfigEvaluator.MAX_READ_BYTES - scan.usage.readBytes) / count,
                    (SshConfigEvaluator.MAX_LINES - scan.usage.lines) / count);
            SshConfigEvaluator.ProfilePlan plan = SshConnectionMaterial.profilePlan(snapshot.manifest,
                    SshConnectionMaterial.ROOT, "target", "", deadline, () -> { }, share);
            Method rowFactory = Class.forName("im.majo.ctos.SshProfilesBridge").getDeclaredMethod(
                    "profileHostRow", String.class, String.class, SshConfigEvaluator.ProfilePlan.class, List.class, List.class);
            rowFactory.setAccessible(true);
            Object result = rowFactory.invoke(null, "target", binding, plan, List.of(), List.of());
            require(result instanceof Map<?, ?>, "production host row is unavailable");
            Map<?, ?> row = (Map<?, ?>)result;
            require("target".equals(row.get("alias")) && ADDRESS.equals(row.get("host"))
                    && Integer.valueOf(TARGET_PORT).equals(row.get("port"))
                    && TARGET_USER.equals(row.get("username")) && binding.equals(row.get("binding"))
                    && !row.containsKey("error"), "ProxyJump none did not produce a selectable target row");
            System.out.println("PRODUCT_DOCKER list=production-catalog-plan-row bridge-lifecycle=not-run");
            return binding;
        } finally { vault.cancelBundleContext(context); }
    }

    private static void verifyJumpTargetConfig(AppSecrets vault, long deadline, String expectedJumpUser,
            String expectedTargetUser) throws Exception {
        AppSecrets.BundleContext context = vault.newBundleContext(deadline, () -> { });
        try (SshConnectionMaterial.Snapshot snapshot = vault.sshLibrarySnapshot(context)) {
            SshConfigEvaluator.ProfileRoute route = SshConnectionMaterial.profileRoute(snapshot.manifest,
                    SshConnectionMaterial.ROOT, "target", "", deadline, () -> { });
            require(route.entries.size() == 2, "expected one jump and a target");
            SshConfigEvaluator.ProfilePlan jump = route.entries.get(0), target = route.entries.get(1);
            require(ADDRESS.equals(jump.hostname) && jump.port == JUMP_PORT && expectedJumpUser.equals(jump.user)
                    && ADDRESS.equals(target.hostname) && target.port == TARGET_PORT
                    && expectedTargetUser.equals(target.user)
                    && target.connectTimeoutMillis == 2000, "wrong per-hop endpoint or target ConnectTimeout");
        } finally { vault.cancelBundleContext(context); }
    }

    private static void verifyMultiJumpConfig(AppSecrets vault, long deadline, String expectedOtherUser)
            throws Exception {
        AppSecrets.BundleContext context = vault.newBundleContext(deadline, () -> { });
        try (SshConnectionMaterial.Snapshot snapshot = vault.sshLibrarySnapshot(context)) {
            SshConfigEvaluator.ProfileRoute route = SshConnectionMaterial.profileRoute(snapshot.manifest,
                    SshConnectionMaterial.ROOT, "target", "", deadline, () -> { });
            require(route.entries.size() == 3, "expected two jumps and a target");
            SshConfigEvaluator.ProfilePlan jump = route.entries.get(0), other = route.entries.get(1),
                    target = route.entries.get(2);
            require(ADDRESS.equals(jump.hostname) && jump.port == JUMP_PORT && JUMP_USER.equals(jump.user)
                    && ADDRESS.equals(other.hostname) && other.port == OTHER_PORT && expectedOtherUser.equals(other.user)
                    && ADDRESS.equals(target.hostname) && target.port == TARGET_PORT && TARGET_USER.equals(target.user),
                    "wrong multi-hop endpoint or user");
        } finally { vault.cancelBundleContext(context); }
    }

    private static void verifyViewReopens(AppSecrets vault, long deadline) throws Exception {
        SshVaultAdapter files = new SshVaultAdapter(vault, (connection, target) -> { });
        AppSecrets.SshPublicReadContext context = files.fileContext(deadline, () -> { });
        VaultOperation read = files.fileRequest(SshConnectionMaterial.ROOT, "fixture-cleanup", context);
        SshPublicFileLease view;
        try { view = files.openPublicFiles(read, SshConnectionMaterial.ROOT, "fixture-cleanup"); }
        catch (Exception | Error failure) { files.cancel(read); throw failure; }
        try { require(view.active() && view.nativeToken() > 0, "public view did not reopen"); }
        finally { view.close(); }
    }

    private static Map<String, Integer> nativeDescriptors() throws IOException {
        Map<String, Integer> result = new HashMap<>();
        try (Stream<Path> entries = Files.list(Path.of("/proc/self/fd"))) {
            for (Path entry : (Iterable<Path>)entries::iterator) {
                try {
                    String target = Files.readSymbolicLink(entry).toString();
                    if (target.startsWith("socket:[") || target.contains("memfd:ctos-ssh-public"))
                        result.merge(target, 1, Integer::sum);
                } catch (NoSuchFileException disappeared) { /* A concurrent JVM descriptor closed. */ }
            }
        }
        return result;
    }

    private static void requireDescriptorsReleased(Map<String, Integer> original) throws IOException {
        for (Map.Entry<String, Integer> entry : nativeDescriptors().entrySet())
            require(entry.getValue() <= original.getOrDefault(entry.getKey(), 0),
                    "a socket or managed native view remains open after cleanup");
    }

    private static String fingerprint(String publicKey) throws Exception {
        byte[] blob = Base64.getDecoder().decode(publicKey.split(" ")[1]);
        byte[] digest = MessageDigest.getInstance("SHA-256").digest(blob);
        return "SHA256:" + Base64.getEncoder().withoutPadding().encodeToString(digest);
    }

    private static void requireTrustEvidence(SshPasswordConnector connector, String actualTargetKey,
            SshHostKeyAuthority.Classification classification)
            throws Exception {
        Field hopsField = SshPasswordConnector.class.getDeclaredField("jumpHops");
        hopsField.setAccessible(true);
        Object value = hopsField.get(connector);
        require(value instanceof List<?> && ((List<?>)value).size() == 2, "target hop was not constructed");
        Object child = ((List<?>)value).get(1);
        Field callbackField = child.getClass().getDeclaredField("callback");
        callbackField.setAccessible(true);
        SshNativeCallbackAdapter callback = (SshNativeCallbackAdapter)callbackField.get(child);
        require(callback != null, "target callback is missing");
        Field evidenceField = SshNativeCallbackAdapter.class.getDeclaredField("childTrustEvidence");
        evidenceField.setAccessible(true);
        SshHostKeyAuthority.Evidence evidence = (SshHostKeyAuthority.Evidence)evidenceField.get(callback);
        require(evidence != null && evidence.classification == classification
                && evidence.role.hop == 1 && ADDRESS.equals(evidence.role.host) && evidence.role.port == TARGET_PORT
                && "ssh-ed25519".equals(evidence.keyType) && fingerprint(actualTargetKey).equals(evidence.fingerprint),
                "actual target host-key classification was not observed");
    }

    private static void runCommand(SshNativeSession session, SshNativeSession.TerminalChain chain,
            long deadline, boolean requirePty) throws Exception {
        runCommand(session, chain, deadline, requirePty, TARGET_USER);
    }

    private static void runCommand(SshNativeSession session, SshNativeSession.TerminalChain chain,
            long deadline, boolean requirePty, String expectedUser) throws Exception {
        session.beginShell(80, 24);
        SshNativeSession.ShellStatus status;
        while ((status = chain.status()).phase != SshNativeSession.ShellPhase.RUNNING) {
            require(!status.phase.terminal() && SystemClock.elapsedRealtime() < deadline, "shell did not start");
            chain.step(); Thread.sleep(5);
        }
        String text = "printf '\\nCTOS_PRODUCT_TARGET_%s\\n' \"$(id -un)\"\n"
                + (requirePty ? "if [ -t 0 ]; then printf '\\nCTOS_PRODUCT_PTY_YES\\n'; fi\n" : "");
        byte[] command = text.getBytes(StandardCharsets.US_ASCII);
        int offset = 0;
        while (offset < command.length) {
            require(SystemClock.elapsedRealtime() < deadline, "shell input timed out");
            offset += session.writeShell(Arrays.copyOfRange(command, offset, command.length));
            chain.step(); Thread.sleep(5);
        }
        ByteArrayOutputStream output = new ByteArrayOutputStream();
        while (SystemClock.elapsedRealtime() < deadline && output.size() < 65536) {
            chain.step();
            status = chain.status();
            if (status.bufferedBytes > 0) output.write(session.readShell(Math.min(status.bufferedBytes, 32768)));
            String normalized = output.toString(StandardCharsets.UTF_8).replace("\r", "");
            List<String> lines = Arrays.asList(normalized.split("\n"));
            if (lines.contains("CTOS_PRODUCT_TARGET_" + expectedUser)
                    && (!requirePty || lines.contains("CTOS_PRODUCT_PTY_YES"))) return;
            require(!status.phase.terminal(), "target shell closed before command output");
            Thread.sleep(5);
        }
        throw new AssertionError("target shell command output was not observed");
    }

    private static void run(String mode, byte[] jumpSecret, byte[] targetSecret,
            String jumpKey, String targetKey, String trustedTargetKey) throws Exception {
        boolean gate = "gate".equals(mode);
        boolean directNone = "direct-none".equals(mode);
        boolean jump = "jump".equals(mode), changed = "jump-changed".equals(mode);
        boolean unknown = "jump-unknown".equals(mode), unknownRoot = "jump-unknown-root".equals(mode);
        boolean cancel = "jump-cancel".equals(mode);
        boolean multi = "multi-jump".equals(mode);
        boolean middleTrust = "multi-jump-middle-trust".equals(mode);
        boolean middleChanged = "multi-jump-middle-changed".equals(mode);
        boolean middleCancel = "multi-jump-middle-cancel".equals(mode);
        boolean targetCancel = "multi-jump-target-cancel".equals(mode);
        boolean localForward = "local-forward".equals(mode);
        boolean dynamicForward = "dynamic-forward".equals(mode);
        boolean remoteForward = "remote-forward".equals(mode);
        boolean configForward = "config-forward".equals(mode);
        boolean configForwardDuplicate = "config-forward-duplicate".equals(mode);
        boolean configForwardFailures = "config-forward-failures".equals(mode);
        boolean configRemoteForward = "config-remote-forward".equals(mode);
        boolean transientPassword = "jump-transient-password".equals(mode);
        boolean privateKey = "jump-private-key".equals(mode);
        boolean kbi = "jump-kbi".equals(mode);
        boolean kbiCancel = "jump-kbi-cancel".equals(mode);
        boolean kbiMulti = "jump-kbi-multi".equals(mode);
        boolean kbiPartial = "jump-kbi-partial".equals(mode);
        boolean kbiWrong = "jump-kbi-wrong".equals(mode);
        boolean kbiTimeout = "jump-kbi-timeout".equals(mode);
        boolean targetKbi = targetKbiMode(mode);
        boolean targetKeyAuth = "jump-password-target-key".equals(mode);
        boolean middleKbi = middleKbiMode(mode);
        boolean middleKey = "multi-jump-middle-key".equals(mode)
                || "multi-jump-middle-encrypted-key".equals(mode)
                || "multi-jump-middle-key-prompt".equals(mode);
        boolean middleEncryptedKey = "multi-jump-middle-encrypted-key".equals(mode);
        boolean middleSavedPassphrase = "multi-jump-middle-saved-passphrase".equals(mode);
        boolean middleKbiMulti = "multi-jump-middle-kbi-multi".equals(mode);
        boolean middleKbiPartial = "multi-jump-middle-kbi-partial".equals(mode);
        boolean middleKbiCancel = "multi-jump-middle-kbi-cancel".equals(mode);
        boolean middleKbiWrong = "multi-jump-middle-kbi-wrong".equals(mode);
        boolean middleKbiTimeout = "multi-jump-middle-kbi-timeout".equals(mode);
        boolean targetEncryptedKeyAuth = "jump-password-target-encrypted-key".equals(mode);
        boolean targetKeyPrompt = "jump-password-target-key-prompt".equals(mode);
        boolean targetKbiMulti = "jump-password-target-kbi-multi".equals(mode);
        boolean targetKbiPartial = "jump-password-target-kbi-partial".equals(mode);
        boolean targetKbiCancel = "jump-password-target-kbi-cancel".equals(mode);
        boolean firstTrust = "jump-first-trust".equals(mode);
        boolean saveJumpPassword = "jump-save-password".equals(mode);
        boolean saveJumpPassphrase = "jump-save-passphrase".equals(mode);
        boolean targetFirstTrust = "jump-target-first-trust".equals(mode);
        boolean directFirstTrustSave = "direct-first-trust-save".equals(mode);
        require(gate || "direct".equals(mode) || directNone || jump || changed || unknown || unknownRoot
                        || cancel || multi || middleTrust || middleChanged || middleCancel || targetCancel || middleKbi || middleKey || middleSavedPassphrase || localForward || dynamicForward
                        || remoteForward
                        || configForward || configForwardDuplicate || configForwardFailures || configRemoteForward || transientPassword || privateKey || kbi || kbiCancel || kbiMulti || kbiPartial || kbiWrong || kbiTimeout || targetKbi || targetKeyAuth || targetEncryptedKeyAuth || targetKeyPrompt || firstTrust
                        || saveJumpPassword
                        || saveJumpPassphrase || targetFirstTrust || directFirstTrustSave,
                "unsupported fixture mode");
        Store store = encryptedStore(mode, jumpSecret, targetSecret, jumpKey, trustedTargetKey);
        AppSecrets vault = new AppSecrets(store, SystemClock::elapsedRealtime);
        SshPasswordConnector connector = null;
        SshNativeSession.TerminalChain chain = null;
        Map<String, Integer> descriptors = null;
        Events events = null;
        boolean unlocked = false;
        try {
            vault.attachSshValidator(new SshPasswordManifestValidator());
            vault.session.foreground(true);
            vault.unlock(VAULT_PASSWORD, () -> { });
            unlocked = true;
            long deadline = SystemClock.elapsedRealtime()
                    + (kbiTimeout || middleKbiTimeout ? 20_000 : 55_000);
            String binding = selectionBinding(vault, deadline, directNone);
            if (multi || middleTrust || middleChanged || middleCancel || targetCancel || middleKbi || middleKey || middleSavedPassphrase)
                verifyMultiJumpConfig(vault, deadline, otherUser(mode));
            else if (jump || changed || unknown || unknownRoot || cancel || transientPassword || privateKey || kbi
                    || kbiCancel || kbiMulti || kbiPartial || kbiWrong || kbiTimeout || targetKbi || targetKeyAuth || targetEncryptedKeyAuth || targetKeyPrompt || firstTrust || saveJumpPassword || saveJumpPassphrase
                    || targetFirstTrust)
                verifyJumpTargetConfig(vault, deadline, jumpUser(mode), targetUser(mode));
            events = new Events(mode);
            events.keyboardSecret = jumpSecret;
            events.targetKeyboardSecret = targetSecret;
            HostLinux.resetSocketEvidence();
            nativeDescriptors();
            descriptors = nativeDescriptors();
            if (gate || multi || middleTrust || middleChanged || middleCancel || targetCancel || middleKbi || middleKey || middleSavedPassphrase || jump || changed || unknown || unknownRoot || cancel
                    || transientPassword || privateKey || kbi || kbiCancel || kbiMulti || kbiPartial || kbiWrong || kbiTimeout || targetKbi || targetKeyAuth || targetEncryptedKeyAuth || targetKeyPrompt || firstTrust
                    || saveJumpPassword || saveJumpPassphrase || targetFirstTrust) {
                connector = new SshPasswordConnector(vault, null, "target", binding, "", deadline, () -> { }, events);
                events.connector = connector;
                connector.useServerDrivenAuthentication();
                if (targetFirstTrust && System.getenv("CTOS_REVOKE_AT") != null) store.revokeConnector = connector;
                if (transientPassword) connector.setJumpCredentials(Arrays.asList(
                        SshPasswordConnector.JumpCredential.temporaryPassword(jumpSecret),
                        SshPasswordConnector.JumpCredential.temporaryPassword(targetSecret)));
                if (privateKey) connector.setJumpCredentials(Arrays.asList(
                        SshPasswordConnector.JumpCredential.privateKey(privateKeyBinding, null),
                        SshPasswordConnector.JumpCredential.temporaryPassword(targetSecret)));
                if (kbi || kbiCancel || kbiMulti || kbiPartial || kbiWrong || kbiTimeout || targetKbi) connector.setJumpCredentials(Arrays.asList(
                        SshPasswordConnector.JumpCredential.keyboardInteractive(),
                        SshPasswordConnector.JumpCredential.temporaryPassword(targetSecret)));
                if (targetKbi) connector.setJumpCredentials(Arrays.asList(
                        SshPasswordConnector.JumpCredential.temporaryPassword(jumpSecret),
                        SshPasswordConnector.JumpCredential.keyboardInteractive()));
                if (targetKeyAuth) connector.setJumpCredentials(Arrays.asList(
                        SshPasswordConnector.JumpCredential.temporaryPassword(jumpSecret),
                        SshPasswordConnector.JumpCredential.privateKey(targetKeyBinding, null)));
                if (targetEncryptedKeyAuth) connector.setJumpCredentials(Arrays.asList(
                        SshPasswordConnector.JumpCredential.temporaryPassword(jumpSecret),
                        SshPasswordConnector.JumpCredential.privateKey(targetKeyBinding,
                                TARGET_KEY_PASSPHRASE.getBytes(StandardCharsets.US_ASCII))));
                if (targetKeyPrompt) connector.setJumpCredentials(Arrays.asList(
                        SshPasswordConnector.JumpCredential.temporaryPassword(jumpSecret),
                        SshPasswordConnector.JumpCredential.privateKey(targetKeyBinding, null)));
                if (saveJumpPassword) connector.setJumpCredentials(Arrays.asList(
                        SshPasswordConnector.JumpCredential.temporaryPassword(jumpSecret, true),
                        SshPasswordConnector.JumpCredential.temporaryPassword(targetSecret)));
                if (saveJumpPassphrase) connector.setJumpCredentials(Arrays.asList(
                        SshPasswordConnector.JumpCredential.privateKey(privateKeyBinding,
                                JUMP_KEY_PASSPHRASE.getBytes(StandardCharsets.US_ASCII), false, true),
                        SshPasswordConnector.JumpCredential.temporaryPassword(targetSecret)));
                if (multi) connector.setJumpCredentials(Arrays.asList(
                        SshPasswordConnector.JumpCredential.temporaryPassword(jumpSecret),
                        SshPasswordConnector.JumpCredential.temporaryPassword(jumpSecret),
                        SshPasswordConnector.JumpCredential.temporaryPassword(targetSecret)));
                if (middleTrust || middleChanged || middleCancel) connector.setJumpCredentials(Arrays.asList(
                        SshPasswordConnector.JumpCredential.temporaryPassword(jumpSecret),
                        SshPasswordConnector.JumpCredential.temporaryPassword(jumpSecret),
                        SshPasswordConnector.JumpCredential.temporaryPassword(targetSecret)));
                if (targetCancel) connector.setJumpCredentials(Arrays.asList(
                        SshPasswordConnector.JumpCredential.temporaryPassword(jumpSecret),
                        SshPasswordConnector.JumpCredential.temporaryPassword(jumpSecret),
                        SshPasswordConnector.JumpCredential.savedPassword()));
                if (middleKbi) connector.setJumpCredentials(Arrays.asList(
                        SshPasswordConnector.JumpCredential.temporaryPassword(jumpSecret),
                        SshPasswordConnector.JumpCredential.keyboardInteractive(),
                        SshPasswordConnector.JumpCredential.temporaryPassword(targetSecret)));
                if ("multi-jump-middle-saved-passphrase".equals(mode))
                    connector.setJumpCredentials(Arrays.asList(
                            SshPasswordConnector.JumpCredential.temporaryPassword(jumpSecret),
                            SshPasswordConnector.JumpCredential.privateKey(otherKeyBinding, null, true),
                            SshPasswordConnector.JumpCredential.temporaryPassword(targetSecret)));
                if (middleEncryptedKey) connector.setJumpCredentials(Arrays.asList(
                        SshPasswordConnector.JumpCredential.temporaryPassword(jumpSecret),
                        SshPasswordConnector.JumpCredential.privateKey(otherKeyBinding,
                                OTHER_KEY_PASSPHRASE.getBytes(StandardCharsets.US_ASCII)),
                        SshPasswordConnector.JumpCredential.temporaryPassword(targetSecret)));
                else if (middleKey) connector.setJumpCredentials(Arrays.asList(
                        SshPasswordConnector.JumpCredential.temporaryPassword(jumpSecret),
                        SshPasswordConnector.JumpCredential.privateKey(otherKeyBinding, null),
                        SshPasswordConnector.JumpCredential.temporaryPassword(targetSecret)));
                SshNativeSession target = null;
                VaultException rejected = null;
                try {
                    if (targetCancel && "1".equals(System.getenv("CTOS_OWNER_STOP_ONLY"))) {
                        events.probe = new OwnerProbe(connector);
                        connector = null; // Only the owner thread may close this factory.
                        rejected = events.probe.run();
                    } else target = connector.create(() -> false);
                } catch (VaultException expected) { rejected = expected; }
                if (target != null) chain = SshNativeSession.terminalChain(target);
                events.awaitWorkers();
                if (gate) {
                    require(rejected != null && "SSH_JUMP_AUTH_UNSUPPORTED".equals(rejected.code),
                            "unexpected route refusal");
                    require(HostLinux.socketCount() == 0 && events.passwordPrompts == 0,
                            "unsupported route attempted network or a password prompt");
                } else if (firstTrust) {
                    require(rejected == null && target != null, "first-trust connection was not established: "
                            + (rejected == null ? "null" : rejected.code + " " + rejected.getMessage()));
                    events.awaitWorkers();
                    require(events.hostReviews == 1 && store.commits >= 1,
                            "jump first trust did not review and persist the jump host");
                    events.requirePrompts(2, false);
                    runCommand(target, chain, deadline, true);
                    connector.close();
                    vault.session.foreground(true);
                    vault.unlock(VAULT_PASSWORD, () -> { });
                    unlocked = true;
                    String reconnectBinding = configBinding(vault, deadline, "target");
                    Events reconnectEvents = new Events("jump");
                    connector = new SshPasswordConnector(vault, null, "target", reconnectBinding, "",
                            deadline, () -> { }, reconnectEvents);
                    reconnectEvents.connector = connector;
                    connector.useServerDrivenAuthentication();
                    SshNativeSession reconnect = connector.create(() -> false);
                    require(reconnect != null, "fresh reconnect did not establish");
                    reconnectEvents.awaitWorkers();
                    require(reconnectEvents.hostReviews == 0, "fresh reconnect requested another host review");
                    reconnectEvents.requirePrompts(2, false);
                    chain = SshNativeSession.terminalChain(reconnect);
                    runCommand(reconnect, chain, deadline, true);
                } else if (saveJumpPassword) {
                    require(rejected == null && target != null, "saved jump-password connection was not established: "
                            + (rejected == null ? "null" : rejected.code + " " + rejected.getMessage()));
                    require(events.passwordPrompts == 0, "transient saved jump password requested a prompt");
                    require(store.commits >= 1, "jump password was not saved");
                    runCommand(target, chain, deadline, true);
                    connector.close();
                    vault.session.foreground(true);
                    vault.unlock(VAULT_PASSWORD, () -> { });
                    unlocked = true;
                    String reconnectBinding = configBinding(vault, deadline, "target");
                    Events reconnectEvents = new Events("jump");
                    connector = new SshPasswordConnector(vault, null, "target", reconnectBinding, "",
                            deadline, () -> { }, reconnectEvents);
                    reconnectEvents.connector = connector;
                    connector.useServerDrivenAuthentication();
                    SshNativeSession reconnect = connector.create(() -> false);
                    require(reconnect != null, "saved jump-password reconnect did not establish: "
                            + (chain == null ? "no chain" : "created"));
                    reconnectEvents.awaitWorkers();
                    reconnectEvents.requirePrompts(2, false);
                    chain = SshNativeSession.terminalChain(reconnect);
                    runCommand(reconnect, chain, deadline, true);
                } else if (saveJumpPassphrase) {
                    require(rejected == null && target != null,
                            "saved jump-passphrase connection was not established: "
                                    + (rejected == null ? "null" : rejected.code + " " + rejected.getMessage()));
                    require(events.passwordPrompts == 0, "transient saved jump passphrase requested a prompt");
                    require(store.commits >= 1, "jump private-key passphrase was not saved");
                    runCommand(target, chain, deadline, true);
                    connector.close();
                    vault.session.foreground(true);
                    vault.unlock(VAULT_PASSWORD, () -> { });
                    unlocked = true;
                    String reconnectBinding = configBinding(vault, deadline, "target");
                    Events reconnectEvents = new Events("jump");
                    connector = new SshPasswordConnector(vault, null, "target", reconnectBinding, "",
                            deadline, () -> { }, reconnectEvents);
                    reconnectEvents.connector = connector;
                    connector.useServerDrivenAuthentication();
                    connector.setJumpCredentials(Arrays.asList(
                            SshPasswordConnector.JumpCredential.privateKey(privateKeyBinding, null, true, false),
                            SshPasswordConnector.JumpCredential.temporaryPassword(targetSecret)));
                    SshNativeSession reconnect = connector.create(() -> false);
                    require(reconnect != null, "saved jump-passphrase reconnect did not establish: "
                            + (chain == null ? "no chain" : "created"));
                    reconnectEvents.awaitWorkers();
                    reconnectEvents.requirePrompts(0, false);
                    chain = SshNativeSession.terminalChain(reconnect);
                    runCommand(reconnect, chain, deadline, true);
                } else if (store.revokeConnector != null) {
                    require(store.revoked && target == null && rejected != null, "missing independent revocation");
                    boolean before = "before".equals(System.getenv("CTOS_REVOKE_AT"));
                    System.out.println("OWNER_REVOKE stage=" + System.getenv("CTOS_REVOKE_AT")
                            + " commits=" + store.commits + " code=" + rejected.code
                            + " written=" + connector.trustWritten()
                            + " uncertain=" + connector.trustPublicationUncertain());
                    require(store.commits == (before ? 0 : 1) && connector.trustWritten() == !before
                            && connector.trustPublicationUncertain() == !before
                            && (before ? !"SSH_JUMP_TRUST_SAVED".equals(rejected.code)
                                    : "VAULT_COMMIT_UNCERTAIN".equals(rejected.code)),
                            "wrong independent revocation receipt");
                    return;
                } else if (targetFirstTrust) {
                    require(rejected != null && "SSH_JUMP_TRUST_SAVED".equals(rejected.code),
                            "target first trust did not stop with a saved receipt: "
                                    + (rejected == null ? "null" : rejected.code + " " + rejected.getMessage()));
                    events.awaitWorkers();
                    require(events.hostReviews == 1 && store.commits >= 1,
                            "target first trust did not review and persist the target host");
                    events.requirePrompts(1, false);
                    connector.close();
                    vault.session.foreground(true);
                    vault.unlock(VAULT_PASSWORD, () -> { });
                    unlocked = true;
                    String reconnectBinding = configBinding(vault, deadline, "target");
                    Events reconnectEvents = new Events("jump");
                    connector = new SshPasswordConnector(vault, null, "target", reconnectBinding, "",
                            deadline, () -> { }, reconnectEvents);
                    reconnectEvents.connector = connector;
                    connector.useServerDrivenAuthentication();
                    SshNativeSession reconnect = connector.create(() -> false);
                    require(reconnect != null, "target first-trust reconnect did not establish");
                    reconnectEvents.awaitWorkers();
                    require(reconnectEvents.hostReviews == 0,
                            "target first-trust reconnect requested another host review");
                    reconnectEvents.requirePrompts(2, false);
                    chain = SshNativeSession.terminalChain(reconnect);
                    runCommand(reconnect, chain, deadline, true);
                } else if (multi) {
                    require(rejected == null && target != null, "multi-hop connection was not established: "
                            + (rejected == null ? "null" : rejected.code + " " + rejected.getMessage()));
                    require(events.passwordPrompts == 0, "multi-hop transient credentials requested a prompt");
                    runCommand(target, chain, deadline, true);
                    require(HostLinux.socketCount() == 1, "multi-hop opened unexpected TCP sockets");
                } else if (middleTrust || middleChanged) {
                    String label = middleChanged ? "middle-hop changed trust" : "middle-hop trust";
                    require(rejected != null && "SSH_JUMP_TRUST_SAVED".equals(rejected.code),
                            label + " did not stop with a saved receipt: "
                                    + (rejected == null ? "null" : rejected.code + " " + rejected.getMessage()));
                    events.awaitWorkers();
                    require(events.hostReviews == 1 && store.commits >= 1,
                            label + " did not review and persist the host");
                    events.requirePrompts(0, false);
                    connector.close();
                    vault.session.foreground(true);
                    vault.unlock(VAULT_PASSWORD, () -> { });
                    unlocked = true;
                    String reconnectBinding = configBinding(vault, deadline, "target");
                    Events reconnectEvents = new Events("multi-jump-middle-trust");
                    connector = new SshPasswordConnector(vault, null, "target", reconnectBinding, "",
                            deadline, () -> { }, reconnectEvents);
                    reconnectEvents.connector = connector;
                    connector.useServerDrivenAuthentication();
                    connector.setJumpCredentials(Arrays.asList(
                            SshPasswordConnector.JumpCredential.temporaryPassword(jumpSecret),
                            SshPasswordConnector.JumpCredential.temporaryPassword(jumpSecret),
                            SshPasswordConnector.JumpCredential.temporaryPassword(targetSecret)));
                    SshNativeSession reconnect = connector.create(() -> false);
                    require(reconnect != null, label + " reconnect did not establish");
                    reconnectEvents.awaitWorkers();
                    require(reconnectEvents.hostReviews == 0,
                            label + " reconnect requested another host review");
                    reconnectEvents.requirePrompts(0, false);
                    chain = SshNativeSession.terminalChain(reconnect);
                    runCommand(reconnect, chain, deadline, true);
                } else if (unknownRoot) {
                    require(rejected != null && ("SSH_JUMP_HOST_TRUST_REQUIRED".equals(rejected.code)
                                    || "SSH_HOST_KEY_REVIEW".equals(rejected.code)
                                    || "SSH_HOSTKEY_UNKNOWN".equals(rejected.code)
                                    || "SSH_SESSION_CANCELLED".equals(rejected.code)
                                    || "SSH_CALLBACK_CANCELLED".equals(rejected.code)),
                            "untrusted jump did not report its host-trust failure: "
                                    + (rejected == null ? "null" : rejected.code));
                    require(events.passwordPrompts == 0 && HostLinux.socketCount() == 1,
                            "untrusted jump requested a password or used an unexpected socket");
                } else if (changed) {
                    require(rejected != null && "SSH_JUMP_TRUST_SAVED".equals(rejected.code),
                            "changed target did not stop with a saved receipt: "
                                    + (rejected == null ? "null" : rejected.code + " " + rejected.getMessage()));
                    events.awaitWorkers();
                    require(events.hostReviews == 1 && store.commits >= 1,
                            "changed target did not review and persist the target host");
                    events.requirePrompts(1, false);
                    connector.close();
                    vault.session.foreground(true);
                    vault.unlock(VAULT_PASSWORD, () -> { });
                    unlocked = true;
                    String reconnectBinding = configBinding(vault, deadline, "target");
                    Events reconnectEvents = new Events("jump");
                    connector = new SshPasswordConnector(vault, null, "target", reconnectBinding, "",
                            deadline, () -> { }, reconnectEvents);
                    reconnectEvents.connector = connector;
                    connector.useServerDrivenAuthentication();
                    SshNativeSession reconnect = connector.create(() -> false);
                    require(reconnect != null, "changed target reconnect did not establish");
                    reconnectEvents.awaitWorkers();
                    require(reconnectEvents.hostReviews == 0,
                            "changed target reconnect requested another host review");
                    reconnectEvents.requirePrompts(2, false);
                    chain = SshNativeSession.terminalChain(reconnect);
                    runCommand(reconnect, chain, deadline, true);
                } else if (unknown) {
                    require(rejected != null, "untrusted target did not report a host-trust failure");
                    require(java.util.Set.of("SSH_JUMP_HOST_TRUST_REQUIRED", "SSH_HOSTKEY_DENIED",
                                    "SSH_HOST_KEY_REVIEW", "SSH_HOST_KEY_REVIEW_CANCELLED",
                                    "SSH_CALLBACK_CANCELLED", "SSH_SESSION_CANCELLED").contains(rejected.code),
                            "rejected target NEW reported an unexpected code: " + rejected.code);
                    require(events.hostReviews == 1 && store.commits == 0,
                            "rejected target NEW did not stop before a trust write");
                    events.requirePrompts(1, false);
                    requireTrustEvidence(connector, targetKey, SshHostKeyAuthority.Classification.NEW);
                    require(HostLinux.socketCount() == 1, "untrusted target did not use the jump connection");
                } else if (cancel) {
                    require(rejected != null && "SSH_CANCELLED".equals(rejected.code),
                            "target prompt cancellation did not report SSH_CANCELLED");
                    events.requirePrompts(2, true);
                    require(HostLinux.socketCount() == 1, "cancelled target did not use the jump connection");
                } else if (middleCancel) {
                    require(rejected != null && "SSH_CANCELLED".equals(rejected.code),
                            "middle-hop cancellation did not report SSH_CANCELLED: "
                                    + (rejected == null ? "null" : rejected.code));
                    events.awaitWorkers();
                    require(events.hostReviews == 1,
                            "middle-hop cancellation did not reach the exact host review");
                    require(store.commits == 0, "a cancelled middle-hop review still wrote trust");
                    require(target == null, "a cancelled middle-hop review still returned a session");
                } else if (targetCancel) {
                    require(rejected != null && "SSH_CANCELLED".equals(rejected.code),
                            "target prompt cancellation did not report SSH_CANCELLED after two established hops: "
                                    + (rejected == null ? "null" : rejected.code));
                    events.awaitWorkers();
                    events.requireTargetCancel();
                    require(target == null && store.commits == 0,
                            "a cancelled target prompt still returned a session or wrote trust");
                    if (events.probe != null && "unknown".equals(events.probe.fault)) {
                        // The product must retain this owner. End only this isolated fixture JVM.
                        System.out.println("OWNER_REVOKE fault=unknown attempts=1 released=0 commits=0");
                        System.exit(0);
                    }
                } else if (kbiCancel) {
                    require(rejected != null && "SSH_CANCELLED".equals(rejected.code),
                            "jump KBI cancellation did not report SSH_CANCELLED: "
                                    + (rejected == null ? "null" : rejected.code));
                    events.awaitWorkers();
                    require(events.keyboardPrompts >= 1 && events.passwordPrompts == 0,
                            "jump KBI cancellation did not reach a bounded keyboard round");
                } else if (kbiWrong || kbiTimeout || middleKbiWrong || middleKbiTimeout) {
                    String expected = kbiWrong || middleKbiWrong ? "SSH_JUMP_KEYBOARD_INTERACTIVE" : "SSH_ROLE_EXPIRED";
                    require(rejected != null && expected.equals(rejected.code),
                            "jump KBI " + (kbiWrong ? "rejection" : "timeout") + " reported "
                                    + (rejected == null ? "null" : rejected.code));
                    events.awaitWorkers();
                    require(events.keyboardPrompts >= 1 && events.passwordPrompts == 0,
                            "jump KBI " + (kbiWrong ? "rejection" : "timeout")
                                    + " did not reach a bounded keyboard round");
                    require(target == null && store.commits == 0,
                            "jump KBI " + (kbiWrong ? "rejection" : "timeout")
                                    + " returned a session or wrote trust");
                } else if (kbiPartial) {
                    require(rejected != null && "SSH_JUMP_KEYBOARD_INTERACTIVE".equals(rejected.code),
                            "jump KBI PARTIAL did not fail closed: "
                                    + (rejected == null ? "null" : rejected.code + " " + rejected.getMessage()));
                    events.awaitWorkers();
                    require(events.keyboardPrompts >= 1 && events.keyboardRoundsWithPrompts >= 1
                                    && events.passwordPrompts == 0,
                            "jump KBI PARTIAL did not reach a bounded keyboard round");
                    require(target == null && store.commits == 0,
                            "jump KBI PARTIAL returned a session or wrote trust");
                } else if (targetKbiPartial) {
                    require(rejected != null && "SSH_JUMP_KEYBOARD_INTERACTIVE".equals(rejected.code),
                            "target-hop KBI PARTIAL did not fail closed: "
                                    + (rejected == null ? "null" : rejected.code + " " + rejected.getMessage()));
                    events.awaitWorkers();
                    require(events.keyboardPrompts >= 1 && events.passwordPrompts == 0,
                            "target-hop KBI PARTIAL did not reach a bounded keyboard round");
                    require(target == null && store.commits == 0,
                            "target-hop KBI PARTIAL returned a session or wrote trust");
                } else if (targetKbiCancel) {
                    require(rejected != null && "SSH_CANCELLED".equals(rejected.code),
                            "target-hop KBI cancellation did not report SSH_CANCELLED: "
                                    + (rejected == null ? "null" : rejected.code));
                    events.awaitWorkers();
                    require(events.keyboardPrompts >= 1 && events.passwordPrompts == 0,
                            "target-hop KBI cancellation did not reach a bounded keyboard round");
                    require(target == null, "target-hop KBI cancellation returned a session");
                } else if (middleKbiCancel) {
                    require(rejected != null && "SSH_CANCELLED".equals(rejected.code),
                            "middle-hop KBI cancellation did not report SSH_CANCELLED: "
                                    + (rejected == null ? "null" : rejected.code));
                    events.awaitWorkers();
                    require(events.keyboardPrompts >= 1 && events.passwordPrompts == 0,
                            "middle-hop KBI cancellation did not reach a bounded keyboard round");
                    require(target == null, "middle-hop KBI cancellation returned a session");
                } else if (middleKbiPartial) {
                    require(rejected != null && "SSH_JUMP_KEYBOARD_INTERACTIVE".equals(rejected.code),
                            "middle-hop KBI PARTIAL did not fail closed: "
                                    + (rejected == null ? "null" : rejected.code + " " + rejected.getMessage()));
                    events.awaitWorkers();
                    require(events.keyboardPrompts >= 1 && events.passwordPrompts == 0,
                            "middle-hop KBI PARTIAL did not reach a bounded keyboard round");
                    require(target == null && store.commits == 0,
                            "middle-hop KBI PARTIAL returned a session or wrote trust");
                } else {
                    if (rejected != null) rejected.printStackTrace();
                    require(rejected == null && target != null, "single-jump connection was not established: "
                            + (rejected == null ? "null" : rejected.code + " " + rejected.getMessage()));
                    if (transientPassword || privateKey || targetKeyAuth || targetEncryptedKeyAuth
                            || targetKeyPrompt || middleKey || middleSavedPassphrase) {
                        require(events.passwordPrompts == 0,
                                "per-hop explicit credentials still requested a prompt");
                        if (targetKeyPrompt) require(events.keyPhrasePrompts == 1,
                                "the deferred target key phrase was not requested exactly once");
                        if ("multi-jump-middle-key-prompt".equals(mode))
                            require(events.keyPhrasePrompts == 1,
                                    "the deferred middle key phrase was not requested exactly once");
                    } else if (kbi || kbiMulti || targetKbi || middleKbi) {
                        require(events.keyboardPrompts >= 1 && events.keyboardPrompts <= 8
                                        && events.passwordPrompts == 0,
                                "per-hop KBI did not request a bounded keyboard round");
                        if (kbiMulti || targetKbiMulti || middleKbiMulti) require(events.keyboardRoundsWithPrompts >= 2
                                        && events.keyboardNewPasswordPrompts >= 1,
                                "jump KBI did not complete a genuine multi-round password change");
                        events.awaitWorkers();
                    } else events.requirePrompts(2, false);
                    runCommand(target, chain, deadline, true, targetUser(mode));
                    require(HostLinux.socketCount() == 1, "jump connection opened unexpected TCP sockets");
                }
            } else if (localForward) {
                SshLocalForward spec = new SshLocalForward("127.0.0.1", 0, "127.0.0.1", TARGET_PORT);
                final Events forwardEvents = events;
                String jumpBinding = configBinding(vault, deadline, "jump");
                SshLocalForwardService service = new SshLocalForwardService(spec, (host, port) -> {
                    SshPasswordConnector per = new SshPasswordConnector(vault, "jump", jumpBinding, "",
                            jumpSecret, false, false, deadline, () -> { }, forwardEvents);
                    try {
                        SshNativeSession session = per.create(() -> false);
                        return new SshNativeForwardChannel(session, per, host, port);
                    } catch (Exception | Error failure) { per.close(); throw failure; }
                });
                try {
                    service.start();
                    try (Socket socket = new Socket(ADDRESS, service.localPort())) {
                        socket.setSoTimeout(8000);
                        InputStream input = socket.getInputStream();
                        byte[] banner = new byte[256];
                        int count = input.read(banner);
                        if (count <= 4 || !new String(banner, 0, count, StandardCharsets.US_ASCII).startsWith("SSH-")) {
                            if (service.lastFailure() != null) service.lastFailure().printStackTrace();
                            throw new AssertionError("direct-tcpip banner was not observed: " + service.lastFailure());
                        }
                    }
                } finally { service.close(); }
                require(events.passwordPrompts == 0, "direct forward requested an unexpected prompt");
            } else if (dynamicForward) {
                String jumpBinding = configBinding(vault, deadline, "jump");
                final Events forwardEvents = events;
                SshDynamicForwardService service = new SshDynamicForwardService("127.0.0.1", 0, (host, port) -> {
                    SshPasswordConnector per = new SshPasswordConnector(vault, "jump", jumpBinding, "",
                            jumpSecret, false, false, deadline, () -> { }, forwardEvents);
                    try {
                        SshNativeSession session = per.create(() -> false);
                        return new SshNativeForwardChannel(session, per, host, port);
                    } catch (Exception | Error failure) { per.close(); throw failure; }
                });
                try {
                    service.start();
                    try (Socket socket = new Socket(ADDRESS, service.localPort())) {
                        socket.setSoTimeout(8000);
                        OutputStream output = socket.getOutputStream();
                        DataInputStream input = new DataInputStream(socket.getInputStream());
                        output.write(new byte[] {5, 1, 0}); output.flush();
                        require(input.readUnsignedByte() == 5 && input.readUnsignedByte() == 0,
                                "SOCKS method negotiation failed");
                        byte[] request = {5, 1, 0, 1, 127, 0, 0, 1, (byte)(TARGET_PORT >> 8), (byte)TARGET_PORT};
                        output.write(request); output.flush();
                        for (int index = 0; index < 10; index++) input.readUnsignedByte();
                        byte[] banner = new byte[256];
                        int count = input.read(banner);
                        if (count <= 4 || !new String(banner, 0, count, StandardCharsets.US_ASCII).startsWith("SSH-")) {
                            if (service.lastFailure() != null) service.lastFailure().printStackTrace();
                            throw new AssertionError("dynamic-forward SOCKS5 banner was not observed: " + service.lastFailure());
                        }
                    }
                    try (Socket socket = new Socket(ADDRESS, service.localPort())) {
                        socket.setSoTimeout(8000);
                        OutputStream output = socket.getOutputStream();
                        DataInputStream input = new DataInputStream(socket.getInputStream());
                        output.write(new byte[] {4, 1, (byte)(TARGET_PORT >> 8), (byte)TARGET_PORT,
                                127, 0, 0, 1, 'c', 't', 'o', 's', 0}); output.flush();
                        require(input.readUnsignedByte() == 0 && input.readUnsignedByte() == 0x5a,
                                "SOCKS4 CONNECT was not accepted");
                        for (int index = 0; index < 6; index++) input.readUnsignedByte();
                        byte[] banner = new byte[256];
                        int count = input.read(banner);
                        if (count <= 4 || !new String(banner, 0, count, StandardCharsets.US_ASCII).startsWith("SSH-")) {
                            if (service.lastFailure() != null) service.lastFailure().printStackTrace();
                            throw new AssertionError("dynamic-forward SOCKS4 banner was not observed: " + service.lastFailure());
                        }
                    }
                } finally { service.close(); }
                require(events.passwordPrompts == 0, "dynamic forward requested an unexpected prompt");
            } else if (remoteForward) {
                String jumpBinding = configBinding(vault, deadline, "jump");
                connector = new SshPasswordConnector(vault, "jump", jumpBinding, "",
                        jumpSecret, false, false, deadline, () -> { }, events);
                SshNativeSession session = connector.create(() -> false);
                SshRemoteForwardService service = new SshRemoteForwardService(session,
                        "127.0.0.1", 0, "127.0.0.1", TARGET_PORT);
                try {
                    int remotePort = service.start();
                    require(remotePort > 0, "remote forward did not report a port");
                    try (Socket socket = new Socket(ADDRESS, remotePort)) {
                        socket.setSoTimeout(8000);
                        AtomicReference<byte[]> banner = new AtomicReference<>();
                        AtomicReference<Throwable> readFailure = new AtomicReference<>();
                        Thread reader = new Thread(() -> {
                            try {
                                byte[] bytes = new byte[256];
                                int count = socket.getInputStream().read(bytes);
                                banner.set(java.util.Arrays.copyOf(bytes, Math.max(0, count)));
                            } catch (Throwable failure) { readFailure.set(failure); }
                        }, "fixture-remote-banner");
                        reader.start();
                        service.pumpOnce(8000);
                        reader.join(8000);
                        require(!reader.isAlive() && readFailure.get() == null,
                                "remote banner reader failed: " + readFailure.get());
                        byte[] bytes = banner.get();
                        require(bytes != null && bytes.length > 4
                                        && new String(bytes, StandardCharsets.US_ASCII).startsWith("SSH-"),
                                "remote-forward banner was not observed");
                    }
                } finally { service.close(); }
            } else if (configForward) {
                String forwardBinding = configBinding(vault, deadline, "target");
                connector = new SshPasswordConnector(vault, "target", forwardBinding, "", new byte[0],
                        true, false, deadline, () -> { }, events);
                SshNativeSession terminal = connector.create(() -> false);
                terminal.beginShell(80, 24);
                require(connector.forwardPlans().size() == 2,
                        "config forward plan was not evaluated: " + connector.forwardPlans().size());
                SshForwardSessions sessions = SshForwardSessions.password(vault, "target", forwardBinding, "", null);
                SshForwardManager manager = new SshForwardManager(connector.forwardPlans(), sessions,
                        connector.forwardExitOnFailure(), connector.forwardExposureConfirmed(),
                        connector.forwardGatewayPorts());
                try {
                    manager.start();
                    try (Socket socket = new Socket(ADDRESS, CONFIG_FORWARD_PORT)) {
                        socket.setSoTimeout(8000);
                        byte[] banner = new byte[256];
                        int count = socket.getInputStream().read(banner);
                        require(count > 4 && new String(banner, 0, count, StandardCharsets.US_ASCII).startsWith("SSH-"),
                                "config local forward did not reach the target: " + manager.failureDetail()
                                        + " " + manager.failureCode());
                    }
                    try (Socket socket = new Socket(ADDRESS, CONFIG_DYNAMIC_PORT)) {
                        socket.setSoTimeout(8000);
                        OutputStream output = socket.getOutputStream();
                        DataInputStream input = new DataInputStream(socket.getInputStream());
                        output.write(new byte[] {5, 1, 0}); output.flush();
                        require(input.readUnsignedByte() == 5 && input.readUnsignedByte() == 0,
                                "config dynamic forward negotiation failed");
                        byte[] request = {5, 1, 0, 1, 127, 0, 0, 1, (byte)(TARGET_PORT >> 8), (byte)TARGET_PORT};
                        output.write(request); output.flush();
                        for (int index = 0; index < 10; index++) input.readUnsignedByte();
                        byte[] banner = new byte[256];
                        int count = input.read(banner);
                        require(count > 4 && new String(banner, 0, count, StandardCharsets.US_ASCII).startsWith("SSH-"),
                                "config dynamic forward did not reach the target");
                    }
                } finally { manager.close(); }
                chain = SshNativeSession.terminalChain(terminal);
            } else if (configForwardDuplicate) {
                String forwardBinding = configBinding(vault, deadline, "target");
                connector = new SshPasswordConnector(vault, "target", forwardBinding, "", new byte[0],
                        true, false, deadline, () -> { }, events);
                SshNativeSession terminal = connector.create(() -> false);
                terminal.beginShell(80, 24);
                // OpenSSH coalesces the identical duplicate declaration; the IPv6 loopback
                // and the pre-occupied port remain distinct plans.
                require(connector.forwardPlans().size() == 3,
                        "duplicate forward plan was not coalesced as expected: " + connector.forwardPlans().size());
                ServerSocket occupied = new ServerSocket();
                occupied.setReuseAddress(false);
                occupied.bind(new java.net.InetSocketAddress(
                        InetAddress.getByName(ADDRESS), CONFIG_FORWARD_CONFLICT_PORT));
                SshForwardSessions sessions = SshForwardSessions.password(vault, "target", forwardBinding, "", null);
                SshForwardManager manager = new SshForwardManager(connector.forwardPlans(), sessions,
                        false, connector.forwardExposureConfirmed(), connector.forwardGatewayPorts());
                try {
                    manager.start();
                    int listening = 0, failed = 0;
                    for (Map<String, Object> state : manager.status()) {
                        if ("listening".equals(state.get("state"))) listening++;
                        else if ("failed".equals(state.get("state"))) {
                            failed++;
                            require("SSH_FORWARD_FAILED".equals(state.get("error")),
                                    "conflicting forward failed for an unexpected reason: " + state.get("error"));
                        }
                    }
                    require(listening == 2 && failed == 1,
                            "conflicting forward expected 2 listeners and 1 failure: " + manager.status());
                    requireForwardBanner(new Socket(ADDRESS, CONFIG_FORWARD_PORT), "coalesced IPv4 forward");
                    requireForwardBanner(new Socket(InetAddress.getByName("::1"), CONFIG_FORWARD_IPV6_PORT),
                            "IPv6 loopback forward");
                } finally { manager.close(); }
                requireRefused(ADDRESS, CONFIG_FORWARD_PORT, "closed coalesced IPv4 forward");
                requireRefused("::1", CONFIG_FORWARD_IPV6_PORT, "closed IPv6 forward");
                SshForwardManager strict = new SshForwardManager(connector.forwardPlans(), sessions,
                        true, connector.forwardExposureConfirmed(), connector.forwardGatewayPorts());
                boolean stopped = false;
                try { strict.start(); }
                catch (Exception expected) { stopped = true; }
                finally { strict.close(); }
                require(stopped, "ExitOnForwardFailure did not stop the conflicting forward");
                requireRefused(ADDRESS, CONFIG_FORWARD_PORT, "strict-mode IPv4 forward");
                requireRefused("::1", CONFIG_FORWARD_IPV6_PORT, "strict-mode IPv6 forward");
                occupied.close();
                chain = SshNativeSession.terminalChain(terminal);
            } else if (configForwardFailures) {
                String forwardBinding = configBinding(vault, deadline, "target");
                connector = new SshPasswordConnector(vault, "target", forwardBinding, "", new byte[0],
                        true, false, deadline, () -> { }, events);
                SshNativeSession terminal = connector.create(() -> false);
                terminal.beginShell(80, 24);
                require(connector.forwardPlans().size() == 2,
                        "failure forward plan was not evaluated: " + connector.forwardPlans().size());
                SshForwardSessions sessions = SshForwardSessions.password(vault, "target", forwardBinding, "", null);
                SshForwardManager manager = new SshForwardManager(connector.forwardPlans(), sessions,
                        false, connector.forwardExposureConfirmed(), connector.forwardGatewayPorts());
                try {
                    manager.start();
                    requireForwardRejected(ADDRESS, CONFIG_FORWARD_DENIED_PORT,
                            "server-denied forward", manager, deadline);
                    requireForwardRejected(ADDRESS, CONFIG_FORWARD_UNREACHABLE_PORT,
                            "unreachable-destination forward", manager, deadline);
                } finally { manager.close(); }
                requireRefusedEventually(ADDRESS, CONFIG_FORWARD_DENIED_PORT,
                        "closed denied forward", deadline);
                requireRefusedEventually(ADDRESS, CONFIG_FORWARD_UNREACHABLE_PORT,
                        "closed unreachable forward", deadline);
                chain = SshNativeSession.terminalChain(terminal);
            } else if (configRemoteForward) {
                String forwardBinding = configBinding(vault, deadline, "target");
                String exposure = forwardExposureDigest(vault, deadline, "target");
                for (String stale : List.of("", "f".repeat(64))) {
                    SshPasswordConnector rejected = new SshPasswordConnector(vault, "target",
                            forwardBinding, "", new byte[0], true, false, deadline, () -> { }, events);
                    try {
                        if (!stale.isEmpty()) rejected.setForwardExposure(stale);
                        rejected.create(() -> false);
                        throw new AssertionError("stale forward exposure was accepted: " + stale);
                    } catch (VaultException expected) {
                        require("SSH_FORWARD_EXPOSURE".equals(expected.code),
                                "stale exposure failed with an unexpected code: " + expected.code);
                    } finally { rejected.close(); }
                }
                connector = new SshPasswordConnector(vault, "target", forwardBinding, "", new byte[0],
                        true, false, deadline, () -> { }, events);
                connector.setForwardExposure(exposure);
                SshNativeSession terminal = connector.create(() -> false);
                terminal.beginShell(80, 24);
                require(connector.forwardPlans().size() == 2,
                        "remote forward plans were not evaluated: " + connector.forwardPlans().size());
                for (SshForwardPlan remotePlan : connector.forwardPlans())
                    require(remotePlan.type == SshConfigEvaluator.Forward.REMOTE && remotePlan.serverDecided,
                            "remote forward was not classified as server-decided");
                require(connector.forwardExposureConfirmed(),
                        "remote forward exposure was not confirmed for this request");
                SshForwardSessions sessions = SshForwardSessions.password(vault, "target", forwardBinding, "", null);
                try (java.net.ServerSocket occupied = new java.net.ServerSocket()) {
                    occupied.setReuseAddress(false);
                    occupied.bind(new java.net.InetSocketAddress(
                            InetAddress.getByName(ADDRESS), CONFIG_REMOTE_FORWARD_DENIED_PORT));
                    SshForwardManager manager = new SshForwardManager(connector.forwardPlans(), sessions,
                            false, connector.forwardExposureConfirmed(), connector.forwardGatewayPorts());
                    try {
                        manager.start();
                        int listening = 0, failed = 0;
                        String failure = null;
                        for (Map<String, Object> state : manager.status()) {
                            if ("listening".equals(state.get("state"))) listening++;
                            else if ("failed".equals(state.get("state"))) {
                                failed++;
                                failure = (String) state.get("error");
                            }
                        }
                        require(listening == 1 && failed == 1,
                                "remote forward failure was not isolated: " + manager.status());
                        // A refused tcpip-forward may surface as the dedicated remote
                        // code or as a session-step failure after sshd tears the
                        // request down; both must remain visible with a stable code.
                        require("SSH_REMOTE_FORWARD".equals(failure) || "SSH_SESSION_STEP".equals(failure),
                                "remote forward failed without a stable code: " + failure
                                        + " " + manager.failureDetail());
                        require(!manager.failureDetail().isEmpty(),
                                "remote forward failure detail was lost");
                        requireForwardBanner(new Socket(ADDRESS, CONFIG_REMOTE_FORWARD_PORT),
                                "config-driven RemoteForward");
                    } finally { manager.close(); }
                    requireRefusedEventually(ADDRESS, CONFIG_REMOTE_FORWARD_PORT,
                            "closed remote forward", deadline);

                    SshForwardManager strict = new SshForwardManager(connector.forwardPlans(), sessions,
                            true, connector.forwardExposureConfirmed(), connector.forwardGatewayPorts());
                    boolean stopped = false;
                    try { strict.start(); }
                    catch (Exception expected) { stopped = true; }
                    finally { strict.close(); }
                    require(stopped, "ExitOnForwardFailure did not stop the remote forward set");
                    requireRefusedEventually(ADDRESS, CONFIG_REMOTE_FORWARD_PORT,
                            "strict remote forward", deadline);
                }
                chain = SshNativeSession.terminalChain(terminal);
            } else if (directFirstTrustSave) {
                connector = new SshPasswordConnector(vault, "target", binding, "", targetSecret,
                        false, true, deadline, () -> { }, events);
                events.connector = connector;
                SshNativeSession target = connector.create(() -> false);
                events.awaitWorkers();
                require(target != null, "first-trust save-password connection was not established");
                require(events.hostReviews == 1, "first-trust save-password did not review the host");
                require(store.commits >= 2, "first-trust save-password did not persist both writes: "
                        + store.commits);
                chain = SshNativeSession.terminalChain(target);
                runCommand(target, chain, deadline, false);
            } else {
                connector = new SshPasswordConnector(vault, "target", binding, "", targetSecret,
                        false, false, deadline, () -> { }, events);
                SshNativeSession target = connector.create(() -> false);
                chain = SshNativeSession.terminalChain(target);
                runCommand(target, chain, deadline, false);
                require(HostLinux.socketCount() == 1 && events.passwordPrompts == 0,
                        "unexpected direct socket or prompt count");
            }
            if (!"jump-first-trust".equals(mode) && !"jump-save-password".equals(mode)
                    && !"jump-save-passphrase".equals(mode) && !"multi-jump-middle-trust".equals(mode)
                    && !"multi-jump-middle-changed".equals(mode)
                    && !"jump-target-first-trust".equals(mode) && !"jump-changed".equals(mode)
                    && !"direct-first-trust-save".equals(mode))
                require(store.commits == 0, "unexpected vault write");
        } finally {
            try {
                try { if (events != null) events.awaitWorkers(); }
                finally {
                    if (chain != null) chain.close();
                    if (connector != null) connector.close();
                }
                int socket = HostLinux.transferredSocket();
                if (socket >= 0) require(HostLinux.descriptorClosed(socket), "transferred TCP socket remains open");
                if (descriptors != null) requireDescriptorsReleased(descriptors);
                // The first-trust flow unlocks a second time after closing the first
                // connector; the final close owns that session, so reopen is covered
                // by the successful fresh reconnect instead.
                if (unlocked && !"jump-first-trust".equals(mode)
                        && !"jump-target-first-trust".equals(mode) && !"jump-changed".equals(mode)
                        && !"direct-first-trust-save".equals(mode))
                    verifyViewReopens(vault, SystemClock.elapsedRealtime() + 20_000);
            } finally {
                vault.session.lock();
                VaultCodec.wipe(store.encrypted);
            }
        }
        System.out.println("PRODUCT_DOCKER mode=" + mode + " outcome="
                + (gate ? "jump-gate-rejected-before-socket" : multi ? "multi-jump-target-pty-command"
                        : middleTrust ? "multi-jump-middle-trust-saved-reconnect-target-pty"
                        : middleChanged ? "multi-jump-middle-changed-saved-reconnect-target-pty"
                        : middleCancel ? "multi-jump-middle-cancel-cleared"
                        : targetCancel ? "multi-jump-target-cancel-reverse-cleanup"
                        : changed ? "changed-target-first-trust-saved-reconnect" : unknown ? "unknown-before-target-auth"
                        : unknownRoot ? "unknown-jump-before-auth"
                        : cancel ? "target-prompt-cancelled"
                        : transientPassword ? "jump-transient-password-target-pty-command"
                        : privateKey ? "jump-private-key-target-pty-command"
                        : kbi ? "jump-kbi-target-pty-command"
                        : targetKbiMulti ? "jump-password-target-kbi-multi-round-target-pty-command"
                        : targetKbiPartial ? "jump-password-target-kbi-partial-failed-closed"
                        : targetKbiCancel ? "jump-password-target-kbi-cancelled"
                        : targetKeyAuth ? "jump-password-target-key-target-pty-command"
                        : middleKbiMulti ? "multi-jump-middle-kbi-multi-round-target-pty-command"
                        : middleKbiPartial ? "multi-jump-middle-kbi-partial-failed-closed"
                        : middleKbiCancel ? "multi-jump-middle-kbi-cancelled"
                        : middleKbiWrong ? "multi-jump-middle-kbi-wrong-rejected"
                        : middleKbiTimeout ? "multi-jump-middle-kbi-deadline-expired"
                        : middleEncryptedKey ? "multi-jump-middle-encrypted-key-target-pty-command"
                        : "multi-jump-middle-key-prompt".equals(mode) ? "multi-jump-middle-key-prompt-target-pty-command"
                        : "multi-jump-middle-saved-passphrase".equals(mode) ? "multi-jump-middle-saved-passphrase-target-pty-command"
                        : middleKey ? "multi-jump-middle-key-target-pty-command"
                        : middleKbi ? "multi-jump-middle-kbi-target-pty-command"
                        : targetEncryptedKeyAuth ? "jump-password-target-encrypted-key-target-pty-command"
                        : targetKeyPrompt ? "jump-password-target-key-prompt-target-pty-command"
                        : targetKbi ? "jump-password-target-kbi-target-pty-command"
                        : kbiMulti ? "jump-kbi-multi-round-target-pty-command"
                        : kbiPartial ? "jump-kbi-partial-failed-closed"
                        : kbiWrong ? "jump-kbi-wrong-rejected"
                        : kbiTimeout ? "jump-kbi-deadline-expired"
                        : kbiCancel ? "jump-kbi-cancelled"
                        : firstTrust ? "jump-first-trust-reconnect-target-pty"
                        : targetFirstTrust ? "jump-target-first-trust-saved-reconnect-target-pty"
                        : saveJumpPassword ? "jump-save-password-reconnect-target-pty"
                        : saveJumpPassphrase ? "jump-save-passphrase-reconnect-target-pty"
                        : localForward ? "local-forward-direct-tcpip-banner"
                        : dynamicForward ? "dynamic-forward-socks-banner"
                        : configForward ? "config-forward-local-dynamic-banner"
                        : configForwardDuplicate ? "config-forward-duplicate-ipv6-stop"
                        : configForwardFailures ? "config-forward-denied-unreachable-stop"
                        : configRemoteForward ? "config-remote-forward-banner-failure-stop"
                        : remoteForward ? "remote-forward-tcpip-banner"
                        : directFirstTrustSave ? "direct-first-trust-save-target-pty-command"
                        : jump ? "jump-target-pty-command" : "direct-target-command")
                + " cleanup=pass commits=0 peer=real-sshd platform=host-jni");
    }

    public static void main(String[] args) throws Exception {
        require(args.length == 3 || args.length == 4, "expected mode and public-key paths");
        require("jump-changed".equals(args[0]) == (args.length == 4), "wrong host-key fixture arguments");
        byte[] secrets = System.in.readNBytes(97);
        require(secrets.length == 96, "expected two fixture secrets on stdin");
        byte[] jumpSecret = Arrays.copyOfRange(secrets, 0, 48);
        byte[] targetSecret = Arrays.copyOfRange(secrets, 48, 96);
        try {
            require(!MessageDigest.isEqual(jumpSecret, targetSecret), "fixture passwords must differ");
            jumpKeyPath = args[1];
            String jumpKey = publicKey(Path.of(args[1])), targetKey = publicKey(Path.of(args[2]));
            require(!jumpKey.equals(targetKey), "fixture host keys must differ");
            String trustedTargetKey = args.length == 4 ? publicKey(Path.of(args[3])) : targetKey;
            require(args.length != 4 || !trustedTargetKey.equals(targetKey), "wrong target key is not distinct");
            run(args[0], jumpSecret, targetSecret, jumpKey, targetKey, trustedTargetKey);
        } finally {
            VaultCodec.wipe(secrets); VaultCodec.wipe(jumpSecret); VaultCodec.wipe(targetSecret);
            Arrays.fill(VAULT_PASSWORD, '\0');
        }
    }
}
