package im.majo.ctos;

import android.os.Build;
import java.io.ByteArrayOutputStream;
import java.io.IOException;
import java.io.InputStream;
import java.nio.charset.StandardCharsets;
import java.util.concurrent.TimeUnit;

/** The explicitly requested, device-specific ColorOS installer configuration. */
final class ApkEnhancement {
    private static final String MODEL = "PLR110";
    private static final String BUILD = "PLR110_16.0.1.306(CN01M001)";
    private static final int UID_PER_USER = 100_000;
    private static final long ROOT_TIMEOUT_SECONDS = 20;
    private static final int OUTPUT_LIMIT = 4096;
    private static final String ROOT_MARKER = "CTOS_APK_ROOT";
    private static final String STATE_MARKER = "CTOS_APK_STATE=";

    // The production path and owner are literals. No caller-controlled value is
    // inserted into the shell; the operation is selected from three literals.
    private static final String ROOT_SETUP = """
            PATH=/system/bin:/system/xbin
            export PATH
            if [ "$(id -u 2>/dev/null)" != 0 ]; then
              printf '%s\\n' 'CTOS_APK_STATE=denied'
              exit 0
            fi
            printf '%s\\n' 'CTOS_APK_ROOT'
            dir='/data/oplus/os/safecenter'
            owner='1000:1000'
            for parent in /data /data/oplus /data/oplus/os "$dir"; do
              if [ ! -d "$parent" ] || [ -L "$parent" ]; then
                printf '%s\\n' 'CTOS_APK_STATE=error'
                exit 0
              fi
            done
            """;

    // Shared with a test-only launcher whose directory is passed as an argv
    // element, never interpolated into shell source. New files originate in the
    // target directory to preserve its normal SELinux creation context. A
    // private same-filesystem directory protects staging and restore checks.
    private static final String SCRIPT = """
            file="$dir/safe_default_app_list.xml"
            temp=''
            temp_id=''
            stage=''
            stage_id=''
            candidate_id=''
            candidate_owned=no
            emit() { printf 'CTOS_APK_STATE=%s\\n' "$1"; exit 0; }
            content() {
              printf '%s\\n' '<?xml version="1.0" encoding="utf-8"?>' '<default-app>' '    <item name="im.majo.ctos" role="installer" category="force" />' '</default-app>'
            }
            legacy_content() {
              printf '%s\\n' '<!-- ctOS apk-enhancement v1 -->' '<default-app><item name="im.majo.ctos" role="installer" category="force" /></default-app>'
            }
            inspect() {
              if [ -L "$1" ]; then state=conflict; return; fi
              if [ ! -e "$1" ]; then state=absent; return; fi
              if [ ! -f "$1" ]; then state=conflict; return; fi
              meta=$(stat -c '%u:%g:%a:%h %d:%i' "$1" 2>/dev/null) || { state=error; return; }
              if [ "${meta%% *}" != "$owner:600:1" ]; then state=conflict; return; fi
              inspected_id=${meta#* }
              if content | cmp -s "$1" -; then state=owned
              elif legacy_content | cmp -s "$1" -; then state=legacy
              else state=conflict; fi
            }
            cleanup_temp() {
              [ -n "$temp" ] || return 0
              [ -n "$temp_id" ] && [ ! -L "$temp" ] && [ -f "$temp" ] || return 1
              [ "$(readlink "/proc/$$/fd/3" 2>/dev/null)" = "$temp" ] || return 1
              [ "$(stat -c '%d:%i' "$temp" 2>/dev/null)" = "$temp_id" ] || return 1
              [ "$(stat -c '%u:%a:%h' "$temp" 2>/dev/null)" = "$creator_uid:600:1" ] || return 1
              rm -- "$temp" 2>/dev/null || return 1
              temp=''
            }
            cleanup_candidate() {
              [ "$candidate_owned" = yes ] || return 0
              if [ ! -e ./candidate ] && [ ! -L ./candidate ]; then candidate_owned=no; return 0; fi
              [ ! -L ./candidate ] && [ -f ./candidate ] || return 1
              [ "$(stat -c '%d:%i' ./candidate 2>/dev/null)" = "$candidate_id" ] || return 1
              rm -- ./candidate 2>/dev/null || return 1
              candidate_owned=no
            }
            cleanup_stage() {
              [ -n "$stage" ] || return 0
              [ -n "$stage_id" ] && [ ! -L "$stage" ] && [ -d "$stage" ] || return 1
              [ "$(stat -c '%d:%i' "$stage" 2>/dev/null)" = "$stage_id" ] || return 1
              cd "$dir" || return 1
              rmdir -- "$stage" 2>/dev/null || return 1
              stage=''
            }
            make_stage() {
              creator_uid=$(id -u) || return 1
              umask 077
              stage=$(mktemp -d "$dir/.ctos-apk-enhancement.XXXXXXXXXX") || return 1
              [ ! -L "$stage" ] && [ -d "$stage" ] || return 1
              stage_id=$(stat -c '%d:%i' "$stage" 2>/dev/null) || return 1
              [ "$(stat -c '%u:%a' "$stage" 2>/dev/null)" = "$creator_uid:700" ] || return 1
              cd "$stage" || return 1
              [ "$(stat -c '%d:%i:%u:%a' . 2>/dev/null)" = "$stage_id:$creator_uid:700" ]
            }
            restore_candidate() {
              mv -nT -- ./candidate "$1" 2>/dev/null || return 1
              [ ! -e ./candidate ] && [ ! -L ./candidate ]
            }
            trap 'cleanup_candidate >/dev/null 2>&1 || :; cleanup_temp >/dev/null 2>&1 || :; cleanup_stage >/dev/null 2>&1 || :' 0
            trap 'exit 1' 1 2 15
            [ -d "$dir" ] && [ ! -L "$dir" ] || emit error
            inspect "$file"
            case "$action" in
              inspect) emit "$state" ;;
              enable)
                [ "$state" = absent ] || emit "$state"
                make_stage || emit error
                temp="$dir/.ctos-apk-enhancement.$$"
                set -C
                { exec 3>"$temp"; } 2>/dev/null || emit error
                set +C
                if ! temp_id=$(stat -L -c '%d:%i' "/proc/$$/fd/3" 2>/dev/null); then
                  if [ "$(readlink "/proc/$$/fd/3" 2>/dev/null)" = "$temp" ]; then
                    temp_id=$(stat -c '%d:%i' "$temp" 2>/dev/null) || temp_id=''
                    [ "$(readlink "/proc/$$/fd/3" 2>/dev/null)" = "$temp" ] || temp_id=''
                  fi
                  emit error
                fi
                [ ! -L "$temp" ] && [ -f "$temp" ] || emit conflict
                [ "$(stat -c '%d:%i' "$temp" 2>/dev/null)" = "$temp_id" ] || emit conflict
                [ "$(stat -c '%u:%a:%h' "$temp" 2>/dev/null)" = "$creator_uid:600:1" ] || emit conflict
                candidate_id="$temp_id"
                candidate_owned=yes
                mv -T -- "$temp" ./candidate 2>/dev/null || emit error
                temp=''
                if [ -L ./candidate ] || [ ! -f ./candidate ] ||
                    [ "$(stat -c '%d:%i' ./candidate 2>/dev/null)" != "$candidate_id" ]; then
                  candidate_owned=no
                  restore_candidate "$dir/.ctos-apk-enhancement.$$" || emit error
                  cleanup_stage || emit error
                  emit conflict
                fi
                content >&3 || emit error
                chmod 600 ./candidate 2>/dev/null || emit error
                chown "$owner" ./candidate 2>/dev/null || emit error
                [ "$(stat -c '%u:%g:%a:%h' ./candidate 2>/dev/null)" = "$owner:600:1" ] || emit error
                content | cmp -s ./candidate - || emit error
                if ! ln -T -- ./candidate "$file" 2>/dev/null; then
                  cleanup_candidate || emit error
                  cleanup_stage || emit error
                  inspect "$file"
                  [ "$state" != absent ] || emit error
                  emit "$state"
                fi
                [ ! -L "$file" ] && [ -f "$file" ] || emit conflict
                [ "$(stat -c '%d:%i' "$file" 2>/dev/null)" = "$candidate_id" ] || emit conflict
                cleanup_candidate || emit error
                cleanup_stage || emit error
                inspect "$file"
                emit "$state" ;;
              restore)
                [ "$state" = "$expected" ] || emit "$state"
                identity="$inspected_id"
                make_stage || emit error
                mv -T -- "$file" ./candidate 2>/dev/null || emit error
                inspect ./candidate
                moved_state="$state"
                candidate_id=$(stat -c '%d:%i' ./candidate 2>/dev/null) || candidate_id=''
                if [ "$moved_state" = "$expected" ] && [ "$candidate_id" = "$identity" ]; then
                  candidate_owned=yes
                  cleanup_candidate || emit error
                  cleanup_stage || emit error
                  inspect "$file"
                  emit "$state"
                fi
                restore_candidate "$file" || emit error
                cleanup_stage || emit error
                [ "$moved_state" != error ] || emit error
                emit conflict ;;
              *) emit error ;;
            esac
            """;

    interface RootRunner {
        String run(String script);
    }

    private ApkEnhancement() { }

    static boolean isSupported() {
        return isSupported(Build.MODEL, Build.DISPLAY, android.os.Process.myUid());
    }

    static boolean cleanupOnly() {
        return cleanupOnly(Build.MODEL, Build.DISPLAY, android.os.Process.myUid());
    }

    static boolean isSupported(String model, String build, int uid) {
        return sameDeviceAndOwner(model, uid) && BUILD.equals(build);
    }

    static boolean cleanupOnly(String model, String build, int uid) {
        return sameDeviceAndOwner(model, uid) && !BUILD.equals(build);
    }

    private static boolean sameDeviceAndOwner(String model, int uid) {
        return MODEL.equals(model) && uid >= 0 && uid / UID_PER_USER == 0;
    }

    /** Must be called on a worker, and only following an explicit user action. */
    static synchronized String run(String operation) {
        return runForDevice(operation, Build.MODEL, Build.DISPLAY,
                android.os.Process.myUid(), ApkEnhancement::runRoot);
    }

    static String runForDevice(String operation, String model, String build, int uid,
            RootRunner runner) {
        String action = action(operation);
        if (action == null) return "error";
        if (!sameDeviceAndOwner(model, uid)) return "unsupported";
        // After an OTA, inspection and removal of the exact owned version are
        // still possible, but creating a new override requires the tested build.
        if ("enable".equals(operation) && !isSupported(model, build, uid)) return "unsupported";
        try {
            String result = runner.run(ROOT_SETUP + action + SCRIPT);
            return validResult(result) ? result : "error";
        } catch (RuntimeException failure) {
            return "error";
        }
    }

    private static String action(String operation) {
        if ("inspect".equals(operation)) return "action=inspect\n";
        if ("enable".equals(operation)) return "action=enable\n";
        if ("restore".equals(operation)) return "action=restore\nexpected=owned\n";
        if ("restoreLegacy".equals(operation)) return "action=restore\nexpected=legacy\n";
        return null;
    }

    private static boolean validResult(String result) {
        return "absent".equals(result) || "owned".equals(result) || "legacy".equals(result)
                || "conflict".equals(result)
                || "unsupported".equals(result) || "denied".equals(result) || "error".equals(result);
    }

    // Only the JVM fixture uses this entry: $1 is passed separately to sh and
    // its owner is the unprivileged test process, not the production system UID.
    static String fixtureScript(String operation) {
        String action = action(operation);
        if (action == null) throw new IllegalArgumentException("Invalid operation");
        return "dir=$1\nowner=\"$(id -u):$(id -g)\"\n" + action + SCRIPT;
    }

    private static String runRoot(String script) {
        try {
            // The inner watchdog remains effective if the su wrapper outlives
            // the Java wait. script consists exclusively of the literals above.
            String command = "PATH=/system/bin:/system/xbin; export PATH; "
                    + "[ \"$(id -u 2>/dev/null)\" = 0 ] || exit 1; "
                    + "printf '%s\\n' 'CTOS_APK_ROOT'; "
                    + "exec /system/bin/timeout -k 1 15 /system/bin/sh -c '"
                    + script.replace("'", "'\\''") + "'";
            Process process = new ProcessBuilder("su", "-c", command).redirectErrorStream(true).start();
            return awaitRoot(process, TimeUnit.SECONDS.toMillis(ROOT_TIMEOUT_SECONDS));
        } catch (IOException missingOrDenied) {
            return "denied";
        }
    }

    static String awaitRoot(Process process, long timeoutMillis) {
        try {
            if (timeoutMillis <= 0) return "error";
            process.getOutputStream().close();
            OutputCapture capture = new OutputCapture(process.getInputStream());
            Thread reader = new Thread(capture, "ctos-apk-enhancement-output");
            reader.setDaemon(true);
            reader.start();
            if (!process.waitFor(timeoutMillis, TimeUnit.MILLISECONDS)) return "error";
            reader.join(1000);
            if (reader.isAlive() || capture.failed || capture.overflow) return "error";
            String output = new String(capture.bytes.toByteArray(), StandardCharsets.UTF_8);
            boolean root = false;
            String state = null;
            for (String line : output.split("\\r?\\n")) {
                if (ROOT_MARKER.equals(line)) root = true;
                if (line.startsWith(STATE_MARKER)) {
                    if (state != null) return "error";
                    state = line.substring(STATE_MARKER.length());
                }
            }
            if (!root) return "denied";
            if (process.exitValue() != 0 || !validResult(state)) return "error";
            return state;
        } catch (IOException missingOrDenied) {
            return "denied";
        } catch (InterruptedException interrupted) {
            Thread.currentThread().interrupt();
            return "error";
        } finally {
            process.destroyForcibly();
        }
    }

    private static final class OutputCapture implements Runnable {
        final InputStream input;
        final ByteArrayOutputStream bytes = new ByteArrayOutputStream();
        boolean failed;
        boolean overflow;

        OutputCapture(InputStream input) { this.input = input; }

        @Override public void run() {
            try (InputStream stream = input) {
                byte[] buffer = new byte[512];
                int count;
                while ((count = stream.read(buffer)) != -1) {
                    int available = OUTPUT_LIMIT - bytes.size();
                    if (count > available) overflow = true;
                    if (available > 0) bytes.write(buffer, 0, Math.min(count, available));
                }
            } catch (IOException failure) {
                failed = true;
            }
        }
    }
}
