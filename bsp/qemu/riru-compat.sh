#!/system/bin/sh
set -eu

main() {
	magisk_tmp=$(/sbin/magisk --path)
	[ "$magisk_tmp" = /sbin ] || {
		printf 'Unexpected Magisk path: %s\n' "$magisk_tmp" >&2
		return 1
	}

	module=/data/adb/modules/riru-core
	target="$magisk_tmp/.magisk/modules/riru-core"
	[ -d "$module" ] || return 0
	[ -d "$target" ] || mkdir -p "$target"
	if grep -q ' /sbin/.magisk/modules/riru-core ' /proc/mounts; then
		return 0
	fi
	mount -o bind "$module" "$target"
}

main "$@"
