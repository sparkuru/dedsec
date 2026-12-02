package im.majo.thanoxbridge.test.rootcamera20261202.canary;

import android.app.Activity;
import android.content.Intent;
import android.os.Bundle;
import android.os.Process;
import android.widget.TextView;

import org.json.JSONObject;

import java.io.File;
import java.io.FileOutputStream;
import java.nio.charset.StandardCharsets;

/** A separate ordinary UID attempts to start the DUMP-protected fixture. */
public final class CameraCanaryActivity extends Activity {
    @Override
    public void onCreate(Bundle state) {
        super.onCreate(state);
        TextView label = new TextView(this);
        setContentView(label);
        String token = getIntent().getStringExtra("token");
        if (token == null || !token.matches("[a-z0-9-]{1,40}")) {
            label.setText("Invalid token");
            return;
        }
        try {
            JSONObject result = new JSONObject();
            result.put("token", token);
            result.put("caller_uid", Process.myUid());
            Intent intent = new Intent();
            intent.setClassName("im.majo.thanoxbridge.test.rootcamera20261202",
                    "im.majo.thanoxbridge.test.rootcamera20261202.CameraProbeActivity");
            // If the boundary is broken, this invalid token prevents a camera open.
            intent.putExtra("token", "!");
            try {
                startActivity(intent);
                result.put("outcome", "start_returned_check_target_independently");
            } catch (SecurityException error) {
                result.put("outcome", "security_exception");
                result.put("error_class", error.getClass().getName());
            }
            File target = new File(getFilesDir(), "result-" + token + ".json");
            try (FileOutputStream out = new FileOutputStream(target)) {
                out.write(result.toString().getBytes(StandardCharsets.UTF_8));
                out.getFD().sync();
            }
            label.setText("Canary result written for " + token);
        } catch (Exception error) {
            label.setText("Canary failed: " + error.getClass().getName());
        }
    }
}
