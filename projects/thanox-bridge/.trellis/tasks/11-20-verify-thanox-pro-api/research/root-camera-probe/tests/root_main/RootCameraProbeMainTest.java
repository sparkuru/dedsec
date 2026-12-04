package im.majo.thanoxbridge.test.rootcamera20261202;

import android.app.ActivityThread;
import android.content.Context;

import java.io.ByteArrayOutputStream;
import java.io.PrintStream;
import java.nio.charset.StandardCharsets;

/** Exercises the real entry point with isolated Android and camera stand-ins. */
public final class RootCameraProbeMainTest {
    private static void reset() {
        ActivityThread.failBootstrap = false;
        Context.wrongPackage = false;
        ProbeIdentity.packageUid = 10248;
        ProbeIdentity.failCollect = false;
        CameraAttempt.mode = "success";
        CameraAttempt.invoked = false;
        CameraAttempt.deferred = null;
    }

    private static String run(String token) throws Exception {
        ByteArrayOutputStream buffer = new ByteArrayOutputStream();
        PrintStream original = System.out;
        try (PrintStream capture = new PrintStream(buffer, true, StandardCharsets.UTF_8.name())) {
            System.setOut(capture);
            RootCameraProbe.main(new String[] {token, "0"});
            CameraAttempt.fireDeferred();
        } finally {
            System.setOut(original);
        }
        return buffer.toString(StandardCharsets.UTF_8.name());
    }

    private static String line(String output, String prefix) {
        for (String candidate : output.split("\\R")) {
            if (candidate.startsWith(prefix + " ")) return candidate;
        }
        throw new AssertionError("missing " + prefix + " in " + output);
    }

    private static void contains(String actual, String expected) {
        if (!actual.contains(expected)) throw new AssertionError(expected + " missing from " + actual);
    }

    private static void notContains(String actual, String unexpected) {
        if (actual.contains(unexpected)) throw new AssertionError(unexpected + " present in " + actual);
    }

    public static void main(String[] args) throws Exception {
        reset();
        ActivityThread.failBootstrap = true;
        String bootstrap = line(run("bootstrap"), "RESULT");
        contains(bootstrap, "\"outcome\":\"context_or_environment_error\"");
        contains(bootstrap, "\"camera_attempt_started\":false");
        if (CameraAttempt.invoked) throw new AssertionError("bootstrap unexpectedly invoked camera");

        reset();
        ProbeIdentity.packageUid = 10249;
        String mismatch = line(run("mismatch"), "RESULT");
        contains(mismatch, "\"outcome\":\"package_context_or_uid_mismatch\"");
        contains(mismatch, "\"camera_attempt_started\":false");
        if (CameraAttempt.invoked) throw new AssertionError("UID mismatch unexpectedly invoked camera");

        reset();
        Context.wrongPackage = true;
        String packageMismatch = line(run("package-mismatch"), "RESULT");
        contains(packageMismatch, "\"outcome\":\"package_context_or_uid_mismatch\"");
        contains(packageMismatch, "\"camera_attempt_started\":false");
        if (CameraAttempt.invoked) throw new AssertionError("package mismatch unexpectedly invoked camera");

        reset();
        CameraAttempt.mode = "throw";
        String startedFailure = line(run("started-failure"), "RESULT");
        contains(startedFailure, "\"outcome\":\"context_or_environment_error\"");
        contains(startedFailure, "\"camera_attempt_started\":true");
        notContains(startedFailure, "request_settled");
        if (!CameraAttempt.invoked) throw new AssertionError("camera attempt was not entered");

        reset();
        String success = line(run("success"), "RESULT");
        contains(success, "\"camera_attempt_started\":true");
        contains(success, "\"request_settled\":true");

        reset();
        CameraAttempt.mode = "late";
        String lateOutput = run("late");
        contains(line(lateOutput, "LATE"), "\"camera_attempt_started\":true");
        contains(line(lateOutput, "RESULT"), "\"camera_attempt_started\":true");

        reset();
        CameraAttempt.mode = "late-before-result";
        String earlyLateOutput = run("late-before-result");
        if (!earlyLateOutput.startsWith("LATE ")) throw new AssertionError(earlyLateOutput);
        contains(line(earlyLateOutput, "LATE"), "\"camera_attempt_started\":true");
        contains(line(earlyLateOutput, "RESULT"), "\"camera_attempt_started\":true");

        reset();
        CameraAttempt.mode = "late-throw";
        String lateThenFailure = run("late-then-failure");
        int resultCount = 0;
        for (String candidate : lateThenFailure.split("\\R")) {
            if (candidate.startsWith("RESULT ")) {
                contains(candidate, "\"camera_attempt_started\":true");
                resultCount++;
            }
        }
        if (resultCount != 2) throw new AssertionError(lateThenFailure);
        contains(line(lateThenFailure, "LATE"), "\"camera_attempt_started\":true");
        contains(lateThenFailure, "\"outcome\":\"context_or_environment_error\"");

        reset();
        CameraAttempt.mode = "late-after-throw";
        String lateAfterFailure = run("late-after-failure");
        contains(line(lateAfterFailure, "RESULT"), "\"camera_attempt_started\":true");
        contains(line(lateAfterFailure, "LATE"), "\"camera_attempt_started\":true");
        if (lateAfterFailure.indexOf("RESULT ") > lateAfterFailure.indexOf("LATE ")) {
            throw new AssertionError(lateAfterFailure);
        }

        reset();
        CameraAttempt.mode = "unresolved";
        String unresolved = run("unresolved");
        contains(line(unresolved, "RESULT"), "\"camera_attempt_started\":true");
        contains(line(unresolved, "RESULT"), "\"request_settled\":false");
        contains(line(unresolved, "UNRESOLVED"), "\"camera_attempt_started\":true");

        reset();
        CameraAttempt.mode = "late-after-unresolved";
        String lateAfterUnresolved = run("late-after-unresolved");
        contains(line(lateAfterUnresolved, "RESULT"), "\"camera_attempt_started\":true");
        contains(line(lateAfterUnresolved, "UNRESOLVED"), "\"camera_attempt_started\":true");
        contains(line(lateAfterUnresolved, "LATE"), "\"camera_attempt_started\":true");
        if (lateAfterUnresolved.indexOf("UNRESOLVED ") > lateAfterUnresolved.indexOf("LATE ")) {
            throw new AssertionError(lateAfterUnresolved);
        }

        reset();
        String invalid = line(run("!"), "RESULT");
        contains(invalid, "\"camera_attempt_started\":false");
        if (CameraAttempt.invoked) throw new AssertionError("invalid input invoked camera");

        reset();
        ProbeIdentity.failCollect = true;
        String fallback = line(run("fallback"), "RESULT");
        contains(fallback, "\"outcome\":\"unreportable_environment_error\"");
        notContains(fallback, "camera_attempt_started");

        reset();
        CameraAttempt.mode = "throw-unreportable";
        String startedFallback = line(run("started-fallback"), "RESULT");
        contains(startedFallback, "\"outcome\":\"unreportable_environment_error\"");
        notContains(startedFallback, "camera_attempt_started");
        if (!CameraAttempt.invoked) throw new AssertionError("camera attempt was not entered");

        System.out.println("RootCameraProbeMainTest passed");
    }
}
