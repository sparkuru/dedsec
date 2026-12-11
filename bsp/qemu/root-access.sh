#!/bin/sh
set -eu

usage() {
	cat <<'EOF'
Usage: root-access.sh grant|revoke VERSION PACKAGE

Grant or revoke Magisk su for one installed Android application on a running
AVD. Only user 0 application UIDs are accepted; shared UIDs are refused.
An explicit grant persists until revoked. Other applications are unchanged.
EOF
}

die() {
	printf 'Error: %s\n' "$*" >&2
	exit 1
}

main() {
	if [ "$#" -eq 1 ] && { [ "$1" = --help ] || [ "$1" = -h ]; }; then
		usage
		return
	fi
	[ "$#" -eq 3 ] || {
		usage >&2
		exit 1
	}
	action=$1
	version=$2
	package=$3
	case "$action" in grant | revoke) ;; *) die 'action must be grant or revoke' ;; esac
	case "$version" in 8.0 | 8.1 | 9 | 10 | 11 | 12 | 13 | 14 | 15 | 16) ;; *) die 'unsupported Android version' ;; esac
	case "$package" in '' | *[!A-Za-z0-9_.]* | .* | *.) die 'invalid package name' ;; esac
	case "$package" in *.*) ;; *) die 'package name must contain a dot' ;; esac

	root_dir=$(CDPATH='' cd -- "$(dirname -- "$0")" && pwd -P)
	case "$root_dir" in /opt/*) ;; *) die 'run this script on the remote host under /opt' ;; esac
	lab="$root_dir/lab.sh"
	[ -x "$lab" ] || die 'AVD control script is missing'
	"$lab" status "$version" >/dev/null || die 'AVD must be running'

	record=$("$lab" adb "$version" shell pm list packages -U --user 0 "$package" | tr -d '\r' |
		awk -v package="package:$package" '$1 == package {print $2}')
	case "$record" in uid:*) uid=${record#uid:} ;; *) die "package is not installed for user 0: $package" ;; esac
	case "$uid" in '' | *[!0-9]*) die 'could not determine a unique application UID' ;; esac
	if [ "$uid" -lt 10000 ] || [ "$uid" -ge 100000 ]; then
		die 'only user 0 application UIDs are supported'
	fi
	owners=$("$lab" adb "$version" shell pm list packages -U --user 0 --uid "$uid" | tr -d '\r')
	[ "$owners" = "package:$package uid:$uid" ] || die "UID $uid is shared or package ownership changed"

	magisk=$("$lab" adb "$version" shell 'if [ -x /sbin/magisk ]; then printf /sbin/magisk; elif [ -x /debug_ramdisk/magisk ]; then printf /debug_ramdisk/magisk; fi' | tr -d '\r')
	[ -n "$magisk" ] || die 'Magisk is not running'
	if [ "$action" = grant ]; then
		sql="REPLACE INTO policies (uid,policy,until,logging,notification) VALUES($uid,2,0,1,1)"
	else
		sql="DELETE FROM policies WHERE uid=$uid"
	fi
	"$lab" adb "$version" shell "su -c '$magisk --sqlite \"$sql\"'"
	result=$("$lab" adb "$version" shell "su -c '$magisk --sqlite \"SELECT policy FROM policies WHERE uid=$uid\"'" | tr -d '\r')
	if [ "$action" = grant ]; then
		[ "$result" = policy=2 ] || die 'Magisk did not record the grant'
	else
		[ -z "$result" ] || die 'Magisk did not remove the grant'
	fi
	"$lab" adb "$version" shell sync
	printf 'Android %s: %s root for %s (UID %s).\n' "$version" "$action" "$package" "$uid"
}

main "$@"
