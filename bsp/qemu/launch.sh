#!/bin/sh
set -eu

usage() {
	cat <<'EOF'
Usage: android-VERSION/run.sh [--headless] [--software] [--stock] [-- EMULATOR_OPTIONS...]

Start the Android virtual device in this directory. By default, KVM is required
and the emulator window is shown. --headless disables the window and audio;
--software enables slow, unsupported software CPU emulation. Options following
-- are passed to the Android Emulator, for example: -- -port 5580. A patched
runtime/ramdisk-magisk.img is used when present; --stock uses the original.
EOF
}

die() {
	printf 'Error: %s\n' "$*" >&2
	exit 1
}

main() {
	version_dir=$(CDPATH='' cd -- "$(dirname -- "$0")" && pwd -P)
	root_dir=$(dirname -- "$version_dir")
	version_name=$(basename -- "$version_dir")

	case "$version_name" in
	android-8.0) api=26 ;;
	android-8.1) api=27 ;;
	android-9) api=28 ;;
	android-10) api=29 ;;
	android-11) api=30 ;;
	android-12) api=31 ;;
	android-13) api=33 ;;
	android-14) api=34 ;;
	android-15) api=35 ;;
	android-16) api=36 ;;
	*) die 'run this script through an android-VERSION/run.sh link' ;;
	esac

	headless=false
	software=false
	stock=false
	while [ "$#" -gt 0 ]; do
		case "$1" in
		--headless) headless=true ;;
		--software) software=true ;;
		--stock) stock=true ;;
		--help | -h)
			usage
			return 0
			;;
		--)
			shift
			break
			;;
		*)
			usage >&2
			die "unknown option: $1"
			;;
		esac
		shift
	done

	emulator="$root_dir/_sdk/emulator/emulator"
	image_dir="$version_dir/image"
	[ -x "$emulator" ] || die "Android Emulator not found: $emulator"
	[ -x "$root_dir/_sdk/platform-tools/adb" ] || die 'Android SDK platform-tools are missing'
	for image_file in system.img vendor.img ramdisk.img kernel-ranchu; do
		[ -f "$image_dir/$image_file" ] || die "system image file not found: $image_dir/$image_file"
	done
	if [ "$software" = false ] && { [ ! -r /dev/kvm ] || [ ! -w /dev/kvm ]; }; then
		die 'KVM is unavailable or inaccessible; use --software for slow software emulation'
	fi

	avd_name="dedsec_${version_name#android-}"
	user_dir="$version_dir/runtime/user"
	avd_home="$version_dir/runtime/avd"
	avd_dir="$avd_home/$avd_name.avd"
	sdk_image_dir="$root_dir/_sdk/system-images/android-$api/default"
	mkdir -p -- "$user_dir" "$avd_dir" "$sdk_image_dir"
	if [ -L "$sdk_image_dir/x86_64" ]; then
		[ "$(readlink -- "$sdk_image_dir/x86_64")" = "../../../../$version_name/image" ] || die "unexpected SDK image link: $sdk_image_dir/x86_64"
	elif [ -e "$sdk_image_dir/x86_64" ]; then
		die "SDK image path already exists: $sdk_image_dir/x86_64"
	else
		ln -s "../../../../$version_name/image" "$sdk_image_dir/x86_64"
	fi

	cat >"$avd_home/$avd_name.ini" <<EOF
avd.ini.encoding=UTF-8
path=$avd_dir
target=android-$api
EOF

	if [ ! -f "$avd_dir/config.ini" ]; then
		cat >"$avd_dir/config.ini" <<EOF
AvdId=$avd_name
abi.type=x86_64
avd.ini.displayname=Android ${version_name#android-}
disk.dataPartition.size=4G
hw.cpu.arch=x86_64
hw.cpu.ncore=2
hw.gpu.enabled=yes
hw.gpu.mode=auto
hw.keyboard=yes
hw.lcd.density=320
hw.lcd.height=1280
hw.lcd.width=720
hw.ramSize=2048
image.sysdir.1=system-images/android-$api/default/x86_64/
playStore.enabled=false
tag.display=Default
tag.id=default
target=android-$api
EOF
	fi

	if [ "$headless" = true ]; then
		set -- -no-window -no-audio -gpu swiftshader_indirect "$@"
	fi
	if [ "$software" = true ]; then
		ANDROID_I_WANT_MY_TCG=yes
		export ANDROID_I_WANT_MY_TCG
		set -- -accel off "$@"
	fi
	if [ "$stock" = false ] && [ -f "$version_dir/runtime/ramdisk-magisk.img" ]; then
		if [ "$version_name" = android-9 ]; then
			# The API 28 system-as-root image otherwise skips the patched ramdisk.
			set -- -feature -SystemAsRoot "$@"
		fi
		set -- -ramdisk "$version_dir/runtime/ramdisk-magisk.img" "$@"
	fi

	ANDROID_HOME="$root_dir/_sdk"
	ANDROID_USER_HOME="$user_dir"
	ANDROID_EMULATOR_HOME="$user_dir"
	ANDROID_AVD_HOME="$avd_home"
	export ANDROID_HOME ANDROID_USER_HOME ANDROID_EMULATOR_HOME ANDROID_AVD_HOME

	exec "$emulator" -avd "$avd_name" -no-snapshot -no-metrics "$@"
}

main "$@"
