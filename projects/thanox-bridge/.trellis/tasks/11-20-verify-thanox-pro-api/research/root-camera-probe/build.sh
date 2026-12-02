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
    "${TMPDIR:-/tmp}"/camera-identity-build.*)
        [ ! -d "$WORK_DIR" ] || rm -rf -- "$WORK_DIR"
        ;;
    esac
}

build_one() {
    fixture=$1
    manifest=$2
    source_dir=$3
    mkdir -p "$WORK_DIR/$fixture/classes" "$WORK_DIR/$fixture/dex"
    javac --release 11 -cp "$ANDROID_JAR" -d "$WORK_DIR/$fixture/classes" "$source_dir"/*.java
    jar cf "$WORK_DIR/$fixture/classes.jar" -C "$WORK_DIR/$fixture/classes" .
    "$BUILD_TOOLS/d8" --min-api 28 --lib "$ANDROID_JAR" \
        --output "$WORK_DIR/$fixture/dex" "$WORK_DIR/$fixture/classes.jar"
    "$BUILD_TOOLS/aapt" package -f -M "$manifest" -I "$ANDROID_JAR" \
        -F "$WORK_DIR/$fixture/unsigned.apk"
    (cd "$WORK_DIR/$fixture/dex" && "$BUILD_TOOLS/aapt" add "$WORK_DIR/$fixture/unsigned.apk" classes.dex)
    "$BUILD_TOOLS/zipalign" -f 4 "$WORK_DIR/$fixture/unsigned.apk" "$WORK_DIR/$fixture/aligned.apk"
    keytool -genkeypair -keystore "$WORK_DIR/$fixture/key.jks" -storepass fixture \
        -keypass fixture -alias fixture -keyalg RSA -keysize 2048 -validity 30 \
        -dname "CN=Disposable $fixture" -noprompt >/dev/null
    "$BUILD_TOOLS/apksigner" sign --ks "$WORK_DIR/$fixture/key.jks" \
        --ks-pass pass:fixture --key-pass pass:fixture \
        --out "$WORK_DIR/$fixture/signed.apk" "$WORK_DIR/$fixture/aligned.apk"
    "$BUILD_TOOLS/apksigner" verify --print-certs "$WORK_DIR/$fixture/signed.apk"
    "$BUILD_TOOLS/aapt" dump permissions "$WORK_DIR/$fixture/signed.apk"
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
    [ ! -e "$output_dir" ] || die "output path already exists"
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
    WORK_DIR=$(mktemp -d "${TMPDIR:-/tmp}/camera-identity-build.XXXXXXXX")
    trap cleanup EXIT
    trap 'exit 1' HUP INT TERM
    build_one main "$SCRIPT_DIR/AndroidManifest.xml" "$SCRIPT_DIR"
    build_one canary "$SCRIPT_DIR/canary/AndroidManifest.xml" "$SCRIPT_DIR/canary"
    jar cf "$WORK_DIR/root-camera-probe.jar" -C "$WORK_DIR/main/dex" classes.dex
    mkdir -- "$output_dir"
    cp -- "$WORK_DIR/main/signed.apk" "$output_dir/camera-fixture.apk"
    cp -- "$WORK_DIR/canary/signed.apk" "$output_dir/camera-canary.apk"
    cp -- "$WORK_DIR/root-camera-probe.jar" "$output_dir/root-camera-probe.jar"
    sha256sum "$output_dir/camera-fixture.apk" "$output_dir/camera-canary.apk" \
        "$output_dir/root-camera-probe.jar"
}

main "$@"
