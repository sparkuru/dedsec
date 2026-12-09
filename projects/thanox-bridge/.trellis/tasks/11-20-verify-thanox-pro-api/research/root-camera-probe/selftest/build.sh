#!/bin/sh
set -eu

SCRIPT_DIR=$(CDPATH='' cd -- "$(dirname -- "$0")" && pwd -P)
readonly SCRIPT_DIR
WORK_DIR=

usage() {
    printf 'Usage: %s NEW_OUTPUT_DIRECTORY\n' "$0" >&2
}

die() {
    printf 'Error: %s\n' "$*" >&2
    exit 1
}

require_command() {
    command -v "$1" >/dev/null 2>&1 || die "required command not found: $1"
}

cleanup() {
    case "$WORK_DIR" in
    "${TMPDIR:-/tmp}"/camera-diagnostic-selftest.*)
        [ ! -d "$WORK_DIR" ] || rm -rf -- "$WORK_DIR"
        ;;
    esac
}

main() {
    [ "$#" -eq 1 ] || {
        usage
        exit 2
    }
    case "$1" in
    -h | --help)
        usage
        exit 0
        ;;
    esac
    output_dir=$1
    if [ -e "$output_dir" ] || [ -L "$output_dir" ]; then
        die "output path already exists"
    fi
    [ -d "$(dirname -- "$output_dir")" ] || die "output parent does not exist"
    [ -n "${ANDROID_HOME:-}" ] || die "ANDROID_HOME must point to Android SDK 35"
    ANDROID_JAR=$ANDROID_HOME/platforms/android-35/android.jar
    BUILD_TOOLS=$ANDROID_HOME/build-tools/35.0.0
    readonly ANDROID_JAR BUILD_TOOLS
    [ -f "$ANDROID_JAR" ] || die "Android 35 android.jar not found"
    for tool in javac jar java keytool mktemp cp mkdir rm sha256sum; do
        require_command "$tool"
    done
    for tool in aapt d8 zipalign apksigner; do
        [ -x "$BUILD_TOOLS/$tool" ] || die "missing build tool: $tool"
    done
    WORK_DIR=$(mktemp -d "${TMPDIR:-/tmp}/camera-diagnostic-selftest.XXXXXXXX")
    trap cleanup EXIT
    trap 'exit 1' HUP INT TERM
    mkdir -p "$WORK_DIR/classes" "$WORK_DIR/dex"
    javac --release 11 -cp "$ANDROID_JAR" -d "$WORK_DIR/classes" \
        "$SCRIPT_DIR/../CameraAttempt.java" "$SCRIPT_DIR/SyntheticDiagnosticInstrumentation.java"
    jar cf "$WORK_DIR/classes.jar" -C "$WORK_DIR/classes" .
    "$BUILD_TOOLS/d8" --min-api 28 --lib "$ANDROID_JAR" \
        --output "$WORK_DIR/dex" "$WORK_DIR/classes.jar"
    "$BUILD_TOOLS/aapt" package -f -M "$SCRIPT_DIR/AndroidManifest.xml" -I "$ANDROID_JAR" \
        -F "$WORK_DIR/unsigned.apk"
    (cd "$WORK_DIR/dex" && "$BUILD_TOOLS/aapt" add "$WORK_DIR/unsigned.apk" classes.dex)
    "$BUILD_TOOLS/zipalign" -f 4 "$WORK_DIR/unsigned.apk" "$WORK_DIR/aligned.apk"
    keytool -genkeypair -keystore "$WORK_DIR/key.jks" -storepass fixture \
        -keypass fixture -alias fixture -keyalg RSA -keysize 2048 -validity 30 \
        -dname 'CN=Disposable diagnostic self-test' -noprompt >/dev/null
    "$BUILD_TOOLS/apksigner" sign --ks "$WORK_DIR/key.jks" \
        --ks-pass pass:fixture --key-pass pass:fixture \
        --out "$WORK_DIR/signed.apk" "$WORK_DIR/aligned.apk"
    "$BUILD_TOOLS/apksigner" verify --print-certs "$WORK_DIR/signed.apk"
    "$BUILD_TOOLS/aapt" dump permissions "$WORK_DIR/signed.apk"
    mkdir -- "$output_dir"
    cp -- "$WORK_DIR/signed.apk" "$output_dir/diagnostic-selftest.apk"
    sha256sum "$output_dir/diagnostic-selftest.apk"
}

main "$@"
