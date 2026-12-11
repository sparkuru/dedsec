#!/bin/sh
set -eu
umask 077

usage() {
	cat <<'EOF'
Usage: root.sh VERSION

Install the pinned Magisk and Vector releases on a stopped Android AVD under
/opt. Android 8.0 receives Magisk only because Vector requires Android 8.1.
The existing AVD is backed up first. The AVD is stopped after validation.
The original system image is never overwritten. Existing Magisk installations
or patched ramdisks require manual inspection and are not replaced.
The isolated ADB shell is granted Magisk su; other apps need their own grants.
EOF
}

die() {
	printf 'Error: %s\n' "$*" >&2
	exit 1
}

require_command() {
	command -v "$1" >/dev/null 2>&1 || die "required command not found: $1"
}

cleanup() {
	result=$?
	trap - EXIT HUP INT TERM
	if [ -n "${owned_pid:-}" ] && [ -r "$control_dir/pid" ]; then
		IFS= read -r current_pid <"$control_dir/pid" || current_pid=
		if [ "$current_pid" = "$owned_pid" ]; then
			"$lab" adb "$version" shell sync >/dev/null 2>&1 || :
			if ! "$lab" stop "$version"; then
				printf 'Could not stop Android %s; inspect %s\n' "$version" "$control_dir" >&2
			fi
		fi
	fi
	if [ -n "${work_dir:-}" ] && [ -d "$work_dir" ]; then
		rm -rf -- "$work_dir"
	fi
	exit "$result"
}

verify_file() {
	actual=$(sha256sum "$1")
	actual=${actual%% *}
	[ "$actual" = "$2" ] || die "SHA-256 mismatch: $1"
}

get_file() {
	name=$1
	expected=$2
	url=$3
	if [ ! -f "$cache_dir/$name" ]; then
		[ ! -e "$cache_dir/$name" ] || die "unexpected download path: $cache_dir/$name"
		curl -fLsS --connect-timeout 15 --retry 2 --output "$work_dir/$name" "$url"
		verify_file "$work_dir/$name" "$expected"
		cp -n -- "$work_dir/$name" "$cache_dir/$name"
	fi
	verify_file "$cache_dir/$name" "$expected"
}

start_owned() {
	"$lab" start "$version"
	IFS= read -r owned_pid <"$control_dir/pid"
	tries=0
	while [ ! -f "$control_dir/ready" ]; do
		[ -r "$control_dir/pid" ] || die "Android $version exited during boot"
		IFS= read -r current_pid <"$control_dir/pid"
		[ "$current_pid" = "$owned_pid" ] || die "Android $version changed during boot"
		[ "$tries" -lt 150 ] || die "Android $version did not finish booting"
		tries=$((tries + 1))
		sleep 2
	done
}

stop_owned() {
	[ -n "$owned_pid" ] || die 'no owned AVD to stop'
	[ -r "$control_dir/pid" ] || die 'AVD stopped unexpectedly'
	IFS= read -r current_pid <"$control_dir/pid"
	[ "$current_pid" = "$owned_pid" ] || die 'AVD was replaced by another process'
	"$lab" adb "$version" shell sync
	"$lab" stop "$version"
	owned_pid=
}

wait_for_adb_uid() {
	expected_uid=$1
	tries=0
	while :; do
		identity=$(timeout 8 "$lab" adb "$version" shell id 2>/dev/null || :)
		case "$identity" in
		"uid=$expected_uid("*) return ;;
		esac
		if [ -z "$identity" ]; then
			timeout 8 "$lab" adb "$version" disconnect 127.0.0.1:5581 >/dev/null 2>&1 || :
		fi
		[ "$tries" -lt 20 ] || die "ADB did not switch to uid $expected_uid"
		tries=$((tries + 1))
		sleep 1
	done
}

prepare_api28_preinit() {
	cache_mounted=false
	[ "$version" = 9 ] || return
	"$lab" adb "$version" shell chmod 755 "$guest_dir/magisk"
	preinit=$("$lab" adb "$version" shell "$guest_dir/magisk" --preinit-device | tr -d '\r')
	[ -z "$preinit" ] || return

	if command -v blkid >/dev/null 2>&1; then
		blkid_command=$(command -v blkid)
	elif [ -x /usr/sbin/blkid ]; then
		blkid_command=/usr/sbin/blkid
	else
		die 'blkid is required to identify the Android 9 cache image'
	fi
	[ -f "$avd_dir/cache.img" ] || die 'Android 9 cache image is missing'
	cache_uuid=$("$blkid_command" -p -s UUID -o value "$avd_dir/cache.img") || die 'cannot identify the Android 9 cache image'
	guest_uuid=$("$lab" adb "$version" shell toybox blkid /dev/block/vdb | tr -d '\r' |
		sed -n 's/^.*UUID="\([^"]*\)".*TYPE="ext4".*$/\1/p')
	[ -n "$cache_uuid" ] || die 'Android 9 cache image has no UUID'
	[ "$cache_uuid" = "$guest_uuid" ] || die 'Android 9 cache image does not match /dev/block/vdb'
	# shellcheck disable=SC2016  # The command substitution runs inside the guest.
	"$lab" adb "$version" shell 'test -b /dev/block/vdb && test -d /cache && test -z "$(ls -A /cache)" && ! grep -q " /cache " /proc/mounts && ! grep -q "^/dev/block/vdb " /proc/mounts && mount -t ext4 /dev/block/vdb /cache' || die 'cannot safely mount the Android 9 cache image'
	cache_mounted=true
}

main() {
	if [ "$#" -eq 1 ] && { [ "$1" = --help ] || [ "$1" = -h ]; }; then
		usage
		return
	fi
	[ "$#" -eq 1 ] || {
		usage >&2
		exit 1
	}
	version=$1
	case "$version" in
	8.0 | 8.1 | 9 | 10 | 11 | 12 | 13 | 14 | 15 | 16) ;;
	*) die "unsupported Android version: $version" ;;
	esac

	root_dir=$(CDPATH='' cd -- "$(dirname -- "$0")" && pwd -P)
	case "$root_dir" in /opt/*) ;; *) die 'run this script on the remote host under /opt' ;; esac
	for command in curl unzip sha256sum mktemp timeout; do require_command "$command"; done
	lab="$root_dir/lab.sh"
	version_dir="$root_dir/android-$version"
	runtime_dir="$version_dir/runtime"
	control_dir="$runtime_dir/control"
	cache_dir="$root_dir/_downloads/root-stack"
	[ -x "$lab" ] || die "missing AVD control script: $lab"
	[ -f "$version_dir/image/ramdisk.img" ] || die 'missing original ramdisk'
	[ ! -e "$runtime_dir/ramdisk-magisk.img" ] || die 'a patched ramdisk already exists'
	[ ! -e "$runtime_dir/ramdisk-magisk.img.pending" ] || die 'inspect the existing pending ramdisk first'
	if "$lab" status "$version" >/dev/null 2>&1; then
		die "Android $version must be stopped before installation"
	fi

	owned_pid=
	work_dir=$(mktemp -d "${TMPDIR:-/tmp}/android-root.XXXXXXXX")
	trap cleanup EXIT
	trap 'exit 130' HUP INT TERM
	mkdir -p -- "$cache_dir" "$root_dir/_backups"
	get_file Magisk-v31.1.apk 89cefac0a318afa39fb3880c45c87b036c05bc1ebf02a7a715b7f8d7c26ac6e7 \
		https://github.com/topjohnwu/Magisk/releases/download/v31.1/Magisk-v31.1.apk
	if [ "$version" != 8.0 ]; then
		get_file Vector-v2.2-3080-Release.zip 9ee8323575d615f7b3f1076ff60b2a63a49390ef11881b52632311a37f6f79cc \
			https://github.com/JingMatrix/Vector/releases/download/v2.2/Vector-v2.2-3080-Release.zip
	fi
	get_file avd_patch-v31.1.sh ded1e6c39c2061ba112f1cd24b6c50811a987063d809a7502171e4fc1c8e877e \
		https://raw.githubusercontent.com/topjohnwu/Magisk/v31.1/scripts/avd_patch.sh

	backup_dir=$(mktemp -d "$root_dir/_backups/root-android-$version.XXXXXXXX")
	avd_dir="$runtime_dir/avd/dedsec_$version.avd"
	if [ -d "$avd_dir" ]; then
		cp -a --reflink=auto --sparse=always -- "$avd_dir" "$backup_dir/avd"
	fi
	printf 'AVD backup: %s\n' "$backup_dir"

	mkdir "$work_dir/tools" "$work_dir/payload"
	for name in bootctl busybox init-ld magisk magiskboot magiskinit magiskpolicy; do
		unzip -p "$cache_dir/Magisk-v31.1.apk" "lib/x86_64/lib$name.so" >"$work_dir/tools/$name"
		cp -- "$work_dir/tools/$name" "$work_dir/payload/$name"
	done
	unzip -p "$cache_dir/Magisk-v31.1.apk" lib/x86/libmagisk.so >"$work_dir/payload/magisk32"
	unzip -j -q "$cache_dir/Magisk-v31.1.apk" 'assets/*.sh' -d "$work_dir/payload"
	guest_dir="/data/local/tmp/dedsec-$(basename -- "$work_dir")"
	grep -Fxq 'cd /data/local/tmp' "$cache_dir/avd_patch-v31.1.sh" || die 'unexpected Magisk patch script'
	sed "s@^cd /data/local/tmp\$@cd $guest_dir@" "$cache_dir/avd_patch-v31.1.sh" >"$work_dir/tools/avd_patch.sh"
	grep -Fxq "cd $guest_dir" "$work_dir/tools/avd_patch.sh" || die 'failed to isolate Magisk patch script'

	start_owned
	"$lab" adb "$version" root
	"$lab" adb "$version" shell 'test ! -e /data/adb/magisk.db && test ! -e /data/adb/modules && ! pm path com.topjohnwu.magisk >/dev/null' || die 'existing Magisk state found; inspect it before proceeding'
	"$lab" adb "$version" shell mkdir "$guest_dir"
	"$lab" adb "$version" push "$work_dir"/tools/* "$guest_dir/"
	"$lab" adb "$version" push "$version_dir/image/ramdisk.img" "$guest_dir/ramdisk.img"
	prepare_api28_preinit
	"$lab" adb "$version" shell sh "$guest_dir/avd_patch.sh" "$guest_dir/ramdisk.img"
	if [ "$cache_mounted" = true ]; then
		"$lab" adb "$version" shell umount /cache
	fi
	"$lab" adb "$version" pull "$guest_dir/ramdisk.img.magisk" "$runtime_dir/ramdisk-magisk.img.pending"
	[ -s "$runtime_dir/ramdisk-magisk.img.pending" ] || die 'patched ramdisk is empty'
	stop_owned
	mv -- "$runtime_dir/ramdisk-magisk.img.pending" "$runtime_dir/ramdisk-magisk.img"

	start_owned
	"$lab" adb "$version" root
	magisk=$("$lab" adb "$version" shell 'if [ -x /sbin/magisk ]; then printf /sbin/magisk; elif [ -x /debug_ramdisk/magisk ]; then printf /debug_ramdisk/magisk; fi' | tr -d '\r')
	[ -n "$magisk" ] || die 'Magisk did not start'
	[ "$("$lab" adb "$version" shell "$magisk" -V | tr -d '\r')" = 31100 ] || die 'unexpected Magisk version'
	"$lab" adb "$version" shell mkdir "$guest_dir/payload"
	"$lab" adb "$version" push "$work_dir"/payload/* "$guest_dir/payload/"
	"$lab" adb "$version" shell "cp -a $guest_dir/payload/. /data/adb/magisk/ && chmod 755 /data/adb/magisk/* && restorecon -R /data/adb/magisk"
	"$lab" adb "$version" install "$cache_dir/Magisk-v31.1.apk"
	"$lab" adb "$version" shell "$magisk --sqlite \"REPLACE INTO settings (key,value) VALUES(char(122,121,103,105,115,107),1)\""
	"$lab" adb "$version" shell "$magisk --sqlite \"INSERT INTO policies (uid,policy,until,logging,notification) VALUES(2000,2,0,1,1)\""
	if [ "$version" != 8.0 ]; then
		"$lab" adb "$version" push "$cache_dir/Vector-v2.2-3080-Release.zip" "$guest_dir/vector.zip"
		"$lab" adb "$version" shell "$magisk" --install-module "$guest_dir/vector.zip"
		"$lab" adb "$version" shell 'test -s /data/adb/modules_update/zygisk_vector/module.prop && test -s /data/adb/modules_update/zygisk_vector/zygisk/x86_64.so'
	fi
	stop_owned

	start_owned
	"$lab" adb "$version" root
	magisk_tmp=$("$lab" adb "$version" shell "$magisk" --path | tr -d '\r')
	case "$magisk_tmp" in /sbin | /debug_ramdisk) ;; *) die 'unexpected Magisk runtime path' ;; esac
	"$lab" adb "$version" shell "MAGISKBIN=/data/adb/magisk MAGISKTMP=$magisk_tmp sh -c '. /data/adb/magisk/app_functions.sh; env_check 31.1 31100'" || die 'Magisk manager environment is incomplete'
	if [ "$version" != 8.0 ]; then
		tries=0
		while ! status=$("$lab" adb "$version" shell /data/adb/lspd/cli --json status 2>/dev/null); do
			[ "$tries" -lt 30 ] || die 'Vector did not start; inspect its logs before retrying'
			tries=$((tries + 1))
			sleep 2
		done
		printf '%s\n' "$status"
		printf '%s\n' "$status" | grep -Fq '"Framework Version": "2.2"' || die 'unexpected Vector version'
		printf '%s\n' "$status" | grep -Fq '"success": true' || die 'Vector status check failed'
	fi
	[ "$("$lab" adb "$version" shell getenforce | tr -d '\r')" = Enforcing ] || die 'SELinux is not Enforcing'
	"$lab" adb "$version" unroot || :
	wait_for_adb_uid 2000
	[ "$("$lab" adb "$version" shell su -v | tr -d '\r')" = '31.1:MAGISKSU' ] || die 'Magisk su is not on PATH'
	su_identity=$(timeout 15 "$lab" adb "$version" shell su -c id | tr -d '\r')
	printf '%s\n' "$su_identity" | grep -Fq 'uid=0(root)' || die 'Magisk su did not grant root'
	printf '%s\n' "$su_identity" | grep -Fq 'context=u:r:magisk:s0' || die 'unexpected Magisk su context'
	"$lab" adb "$version" root || :
	wait_for_adb_uid 0
	"$lab" adb "$version" shell "rm -rf $guest_dir"
	stop_owned
	if [ "$version" = 8.0 ]; then
		printf 'Android %s: Magisk 31.1 installed; SELinux Enforcing. Vector requires Android 8.1.\n' "$version"
	else
		printf 'Android %s: Magisk 31.1 and Vector 2.2 installed; SELinux Enforcing.\n' "$version"
	fi
}

main "$@"
