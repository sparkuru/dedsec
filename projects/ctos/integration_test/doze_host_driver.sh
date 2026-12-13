#!/bin/sh
# Drives Android device idle for integration_test/doze_device_test.dart.
#
# The test cannot enter device idle itself: the app is a normal application and
# must not be granted root. The privileged half (dumpsys deviceidle) is driven
# here through adb, which runs as root on the test board.
#
# The two sides meet on handshake files in the app's files directory:
#   test  -> doze-ready, doze-idle-sent, doze-after-sent
#   driver-> doze-idle-entered, doze-unforce-entered
#
# Run this in one shell while the integration test runs in another:
#
#   ./integration_test/doze_host_driver.sh &
#   flutter test integration_test/doze_device_test.dart -d <device> --no-pub \
#     --dart-define=VAULT_PASSWORD=... --dart-define=SSH_PASSWORD=... \
#     --dart-define=DOZE_SIGNAL_DIR=/data/user/0/im.majo.ctos/files
#
# A zero exit status only means the handshake completed; the test decides
# pass/fail from the terminal output it copies.
set -eu

DEVICE=${DEVICE:-192.168.9.14:5555}
PACKAGE=${PACKAGE:-im.majo.ctos}
ADB=${ADB:-adb}
WAIT_SECONDS=${WAIT_SECONDS:-300}
STATE_SECONDS=${STATE_SECONDS:-90}

log() {
	printf '%s %s\n' "$(date +%H:%M:%S)" "$*"
}

device_shell() {
	"$ADB" -s "$DEVICE" shell "$@"
}

data_dir() {
	device_shell "dumpsys package $PACKAGE | sed -n 's/.*dataDir=\\([^ ]*\\).*/\\1/p' | head -n 1" |
		tr -d '\r'
}

data_dir=$(data_dir)
if [ -z "$data_dir" ]; then
	log "cannot resolve the data directory of $PACKAGE"
	exit 1
fi
signal_dir="${SIGNAL_DIR:-$data_dir/files}"
log "signal directory: $signal_dir"

app_uid=$(device_shell "stat -c %u '$signal_dir'" | tr -d '\r')

write_signal() {
	name=$1
	device_shell "echo 1 > '$signal_dir/$name'" >/dev/null
	device_shell "chown '$app_uid' '$signal_dir/$name'" >/dev/null
	log "wrote $name"
}

wait_signal() {
	name=$1
	deadline=$(($(date +%s) + WAIT_SECONDS))
	while ! device_shell "test -f '$signal_dir/$name'" >/dev/null 2>&1; do
		if [ "$(date +%s)" -ge "$deadline" ]; then
			log "timeout after ${WAIT_SECONDS}s waiting for $name"
			exit 1
		fi
		sleep 2
	done
	log "saw $name"
}

wait_state() {
	wanted=$1
	deadline=$(($(date +%s) + STATE_SECONDS))
	while :; do
		state=$(device_shell 'dumpsys deviceidle | grep -m 1 mState=' | tr -d '\r' || true)
		log "deviceidle: $state"
		case $state in
		*"$wanted"*) return 0 ;;
		esac
		if [ "$(date +%s)" -ge "$deadline" ]; then
			log "timeout after ${STATE_SECONDS}s waiting for state $wanted"
			return 1
		fi
		sleep 2
	done
}

log "waiting for the test to reach the session"
wait_signal doze-ready

log "force-idle"
device_shell 'dumpsys deviceidle force-idle' >/dev/null
wait_state IDLE
write_signal doze-idle-entered

wait_signal doze-idle-sent

log "unforce"
device_shell 'dumpsys deviceidle unforce' >/dev/null
wait_state ACTIVE
write_signal doze-unforce-entered

wait_signal doze-after-sent
log "handshake complete"
