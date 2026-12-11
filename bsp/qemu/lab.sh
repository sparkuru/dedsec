#!/bin/sh
set -eu
umask 077

usage() {
	cat <<'EOF'
Usage: lab.sh start|status|stop|logs VERSION
       lab.sh stop VERSION --force
       lab.sh adb VERSION ADB_ARGUMENTS...

Run an Android AVD in an isolated network namespace and control it over SSH.
VERSION is one of 8.0, 8.1, 9, 10, 11, 12, 13, 14, 15, or 16. The guest has
no external network access. ADB commands run inside the emulator's namespace.
Stopping a booted guest syncs its files first; --force skips that check.
EOF
}

die() {
	printf 'Error: %s\n' "$*" >&2
	exit 1
}

require_command() {
	command -v "$1" >/dev/null 2>&1 || die "required command not found: $1"
}

worker_running() {
	[ -r "$control_dir/pid" ] || return 1
	IFS= read -r worker_pid <"$control_dir/pid" || return 1
	case "$worker_pid" in
	'' | *[!0-9]*) return 1 ;;
	esac
	[ -r "/proc/$worker_pid/cmdline" ] || return 1
	worker_cmd=$(tr '\000' ' ' <"/proc/$worker_pid/cmdline")
	case "$worker_cmd" in
	*"$root_dir/lab.sh _worker $version "*) return 0 ;;
	*) return 1 ;;
	esac
}

start_vm() {
	require_command nohup
	require_command unshare
	require_command nsenter
	require_command ip
	require_command ss
	if [ ! -r /dev/kvm ] || [ ! -w /dev/kvm ]; then
		die 'KVM is unavailable or inaccessible'
	fi
	mkdir -p -- "$runtime_dir"
	if ! mkdir -- "$control_dir" 2>/dev/null; then
		if worker_running; then
			die "Android $version is already running or starting"
		fi
		die "control directory already exists; inspect it before removal: $control_dir"
	fi
	if ! readlink /proc/self/ns/net >"$control_dir/host-netns"; then
		rm -f -- "$control_dir/host-netns"
		rmdir -- "$control_dir"
		die 'cannot determine the host network namespace'
	fi

	nohup unshare --user --map-root-user --net "$root_dir/lab.sh" _worker "$version" \
		</dev/null >>"$runtime_dir/emulator.log" 2>&1 &
	launch_pid=$!
	tries=0
	while [ "$tries" -lt 15 ]; do
		if worker_running; then
			printf 'Android %s is starting (PID %s). Use status to check its boot.\n' "$version" "$worker_pid"
			return
		fi
		if ! kill -0 "$launch_pid" 2>/dev/null; then
			rm -f -- "$control_dir/host-netns"
			rmdir -- "$control_dir" 2>/dev/null || :
			die "Android $version failed to start; see $runtime_dir/emulator.log"
		fi
		tries=$((tries + 1))
		sleep 1
	done
	die "Android $version did not initialize; see $runtime_dir/emulator.log"
}

status_vm() {
	if ! worker_running; then
		printf 'Android %s is stopped.\n' "$version"
		return 1
	fi
	if [ -f "$control_dir/ready" ]; then
		printf 'Android %s is running (PID %s).\n' "$version" "$worker_pid"
	else
		printf 'Android %s is starting (PID %s).\n' "$version" "$worker_pid"
	fi
}

stop_vm() {
	worker_running || die "Android $version is not running"
	stop_pid=$worker_pid
	if [ "$force" = false ] && [ -f "$control_dir/ready" ]; then
		require_command timeout
		if ! timeout 15 "$root_dir/lab.sh" adb "$version" shell sync >/dev/null 2>&1; then
			die "Android $version could not sync its data; use stop $version --force only if necessary"
		fi
		if ! worker_running || [ "$worker_pid" != "$stop_pid" ]; then
			die "Android $version changed while syncing"
		fi
	fi
	kill "$stop_pid"
	tries=0
	while worker_running; do
		[ "$tries" -lt 60 ] || die "Android $version did not stop; inspect $runtime_dir/emulator.log"
		tries=$((tries + 1))
		sleep 1
	done
	printf 'Android %s stopped.\n' "$version"
}

adb_vm() {
	worker_running || die "Android $version is not running"
	[ -f "$control_dir/ready" ] || die "Android $version has not finished booting"
	adb="$root_dir/_sdk/platform-tools/adb"
	nsenter --target "$worker_pid" --user --net --preserve-credentials \
		env ANDROID_ADB_SERVER_PORT=15037 ANDROID_USER_HOME="$runtime_dir/adb-user" \
		ADB_MDNS=0 ADB_USB=0 ADB_EMU=0 \
		"$adb" -P 15037 connect 127.0.0.1:5581 >/dev/null
	if [ "$#" -eq 1 ] && { [ "$1" = root ] || [ "$1" = unroot ]; }; then
		nsenter --target "$worker_pid" --user --net --preserve-credentials \
			env ANDROID_ADB_SERVER_PORT=15037 ANDROID_USER_HOME="$runtime_dir/adb-user" \
			ADB_MDNS=0 ADB_USB=0 ADB_EMU=0 \
			"$adb" -P 15037 -s 127.0.0.1:5581 "$@"
		# adbd restarts can leave a transport that reports ready but cannot open a shell.
		nsenter --target "$worker_pid" --user --net --preserve-credentials \
			env ANDROID_ADB_SERVER_PORT=15037 ANDROID_USER_HOME="$runtime_dir/adb-user" \
			ADB_MDNS=0 ADB_USB=0 ADB_EMU=0 \
			"$adb" -P 15037 disconnect 127.0.0.1:5581 >/dev/null || :
		return
	fi
	exec nsenter --target "$worker_pid" --user --net --preserve-credentials \
		env ANDROID_ADB_SERVER_PORT=15037 ANDROID_USER_HOME="$runtime_dir/adb-user" \
		ADB_MDNS=0 ADB_USB=0 ADB_EMU=0 \
		"$adb" -P 15037 -s 127.0.0.1:5581 "$@"
}

run_worker() {
	current_netns=$(readlink /proc/self/ns/net)
	[ -r "$control_dir/host-netns" ] || die 'host network namespace marker is missing'
	IFS= read -r host_netns <"$control_dir/host-netns"
	[ "$current_netns" != "$host_netns" ] || die 'worker must run in an isolated network namespace'
	[ -d "$control_dir" ] || die 'control directory is missing'
	printf '%s\n' "$$" >"$control_dir/pid"
	emulator_pid=
	adb_pid=
	trap cleanup_worker EXIT
	trap 'exit 130' HUP INT TERM

	ip link set lo up
	mkdir -p -- "$runtime_dir/tmp" "$runtime_dir/adb-user"
	export TMPDIR="$runtime_dir/tmp" ANDROID_TMP="$runtime_dir/tmp"
	export ANDROID_USER_HOME="$runtime_dir/adb-user" ANDROID_ADB_SERVER_PORT=15037
	export ADB_MDNS=0 ADB_USB=0 ADB_EMU=0
	export NETSIM_GRPC_PORT=15556 NETSIM_HCI_PORT=15557
	adb="$root_dir/_sdk/platform-tools/adb"
	"$adb" -P 15037 server nodaemon &
	adb_pid=$!

	tries=0
	while ! ss -lnt | awk '{print $4}' | grep -qE ':15037$'; do
		if ! kill -0 "$adb_pid" 2>/dev/null || [ "$tries" -ge 15 ]; then
			die 'ADB server failed to start'
		fi
		tries=$((tries + 1))
		sleep 1
	done

	"$version_dir/run.sh" --headless -- -port 5580 -grpc 8554 -grpc-use-token \
		-modem-simulator-port 15555 \
		-netsim-args '--grpc-port=15556 --hci-port=15557 --no-web-ui --idle-shutdown-timeout=2000' &
	emulator_pid=$!
	tries=0
	while [ "$tries" -lt 120 ]; do
		kill -0 "$emulator_pid" 2>/dev/null || die 'emulator exited before boot completed'
		"$adb" -P 15037 connect 127.0.0.1:5581 >/dev/null 2>&1 || :
		booted=$(timeout 3 "$adb" -P 15037 -s 127.0.0.1:5581 shell getprop sys.boot_completed 2>/dev/null | tr -d '\r' || :)
		if [ "$booted" = 1 ]; then
			printf '%s\n' ready >"$control_dir/ready"
			printf 'Android %s boot completed.\n' "$version"
			wait "$emulator_pid" || :
			return
		fi
		tries=$((tries + 1))
		sleep 2
	done
	die 'emulator boot timed out'
}

cleanup_worker() {
	if [ -n "${emulator_pid:-}" ] && kill -0 "$emulator_pid" 2>/dev/null; then
		kill "$emulator_pid" 2>/dev/null || :
		wait "$emulator_pid" 2>/dev/null || :
	fi
	if [ -n "${adb_pid:-}" ] && kill -0 "$adb_pid" 2>/dev/null; then
		kill "$adb_pid" 2>/dev/null || :
		wait "$adb_pid" 2>/dev/null || :
	fi
	rm -f -- "$control_dir/pid" "$control_dir/ready" "$control_dir/host-netns"
	rmdir -- "$control_dir" 2>/dev/null || :
}

main() {
	[ "$#" -ge 1 ] || {
		usage >&2
		exit 1
	}
	action=$1
	shift
	case "$action" in
	--help | -h)
		usage
		return 0
		;;
	start | status | stop | logs | adb | _worker) ;;
	*)
		usage >&2
		die "unknown action: $action"
		;;
	esac
	[ "$#" -ge 1 ] || {
		usage >&2
		exit 1
	}
	version=$1
	shift
	case "$version" in
	8.0 | 8.1 | 9 | 10 | 11 | 12 | 13 | 14 | 15 | 16) ;;
	*) die "unsupported Android version: $version" ;;
	esac
	force=false
	if [ "$action" = stop ] && [ "$#" -eq 1 ] && [ "$1" = --force ]; then
		force=true
		shift
	fi
	if [ "$action" != adb ] && [ "$#" -ne 0 ]; then
		die "unexpected arguments for $action"
	fi
	if [ "$action" = adb ] && [ "$#" -eq 0 ]; then
		die 'provide an ADB command'
	fi

	root_dir=$(CDPATH='' cd -- "$(dirname -- "$0")" && pwd -P)
	version_dir="$root_dir/android-$version"
	runtime_dir="$version_dir/runtime"
	control_dir="$runtime_dir/control"

	case "$action" in
	start) start_vm ;;
	status) status_vm ;;
	stop) stop_vm ;;
	logs)
		[ -f "$runtime_dir/emulator.log" ] || die 'no emulator log exists'
		tail -n 50 "$runtime_dir/emulator.log"
		;;
	adb) adb_vm "$@" ;;
	_worker) run_worker ;;
	esac
}

main "$@"
