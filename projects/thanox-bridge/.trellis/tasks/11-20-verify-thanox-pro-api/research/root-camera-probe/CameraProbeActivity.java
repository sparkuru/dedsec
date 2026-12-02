package im.majo.thanoxbridge.test.rootcamera20261202;

import android.app.Activity;
import android.os.Build;
import android.os.Bundle;
import android.os.Process;
import android.widget.TextView;

import org.json.JSONObject;

import java.io.File;
import java.io.FileOutputStream;
import java.nio.charset.StandardCharsets;
import java.util.concurrent.atomic.AtomicBoolean;

/** Shell-triggered disposable foreground camera-open probe. */
public final class CameraProbeActivity extends Activity {
    private final AtomicBoolean started = new AtomicBoolean();
    private TextView status;
    private String token;
    private String cameraId;
    private volatile boolean resumed;
    private volatile boolean focused;
    private volatile boolean lostForegroundSinceStart;

    @Override
    public void onCreate(Bundle state) {
        super.onCreate(state);
        status = new TextView(this);
        status.setText("Camera open fixture: waiting for foreground window");
        setContentView(status);
        token = getIntent().getStringExtra("token");
        cameraId = getIntent().getStringExtra("cameraId");
        if (token == null || !token.matches("[a-z0-9-]{1,40}")
                || (cameraId != null && !cameraId.matches("[A-Za-z0-9._-]{1,80}"))
                || Build.VERSION.SDK_INT != 35 || Process.myUid() / 100000 != 0
                || !ProbeIdentity.TARGET.equals(getPackageName())) {
            status.setText("Invalid probe token, target or environment; nothing started");
            started.set(true);
        }
    }

    @Override
    protected void onResume() {
        super.onResume();
        resumed = true;
        maybeStart();
    }

    @Override
    protected void onPause() {
        if (started.get()) lostForegroundSinceStart = true;
        resumed = false;
        super.onPause();
    }

    @Override
    public void onWindowFocusChanged(boolean hasFocus) {
        super.onWindowFocusChanged(hasFocus);
        focused = hasFocus;
        if (!hasFocus && started.get()) lostForegroundSinceStart = true;
        maybeStart();
    }

    private void maybeStart() {
        if (!resumed || !focused || !started.compareAndSet(false, true)) return;
        final boolean focusedAtStart = hasWindowFocus();
        status.setText("Camera open fixture: running " + token);
        new Thread(() -> runProbe(focusedAtStart), "CameraProbeCoordinator").start();
    }

    private void runProbe(boolean focusedAtStart) {
        try {
            ProbeIdentity.validateTarget(this);
            JSONObject identity = ProbeIdentity.collect(this, "foreground_activity");
            identity.put("token", token);
            identity.put("window_focused_at_start", focusedAtStart);
            identity.put("activity_resumed_at_start", resumed);
            final String identitySnapshot = identity.toString();
            CameraAttempt attempt = new CameraAttempt(this, cameraId, result -> {
                try {
                    JSONObject late = new JSONObject(identitySnapshot);
                    late.put("camera", result);
                    late.put("phase", "late_settlement");
                    late.put("window_focused_at_result", focused);
                    late.put("activity_resumed_at_result", resumed);
                    late.put("activity_lost_foreground_since_start", lostForegroundSinceStart);
                    writeResult("late-" + token + ".json", late);
                } catch (Exception ignored) {
                    // A missing late result must be treated as unresolved by the operator.
                }
            }, () -> resumed && focused && !lostForegroundSinceStart);
            identity.put("camera", attempt.run());
            identity.put("phase", "initial");
            identity.put("window_focused_at_result", focused);
            identity.put("activity_resumed_at_result", resumed);
            identity.put("activity_lost_foreground_since_start", lostForegroundSinceStart);
            writeResult("result-" + token + ".json", identity);
            runOnUiThread(() -> status.setText("Camera open fixture: result written for " + token));
        } catch (Exception error) {
            try {
                JSONObject failure = new JSONObject();
                failure.put("token", token);
                failure.put("outcome", "fixture_error");
                failure.put("error_class", error.getClass().getName());
                writeResult("result-" + token + ".json", failure);
            } catch (Exception ignored) {
                // Absence of the file is an inconclusive fixture failure.
            }
        }
    }

    private void writeResult(String name, JSONObject value) throws Exception {
        File target = new File(getFilesDir(), name);
        File temporary = new File(getFilesDir(), name + ".tmp");
        try (FileOutputStream out = new FileOutputStream(temporary)) {
            out.write(value.toString().getBytes(StandardCharsets.UTF_8));
            out.getFD().sync();
        }
        if (!temporary.renameTo(target)) throw new IllegalStateException("result rename failed");
    }
}
