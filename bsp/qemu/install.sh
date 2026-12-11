#!/bin/sh
set -eu

usage() {
	cat <<'EOF'
Usage: install.sh [all|8.0|8.1|9|10|11|12|13|14|15|16]

Download and verify the pinned Google Android Emulator, platform-tools and
AOSP x86_64 system images. The default is all ten Android versions.
Already installed packages are left unchanged.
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
	if [ -n "${tmp_dir:-}" ] && [ -d "$tmp_dir" ]; then
		rm -rf -- "$tmp_dir"
	fi
}

install_package() {
	url=$1
	checksum=$2
	archive_root=$3
	destination=$4
	expected_file=$5

	if [ -e "$destination" ] || [ -L "$destination" ]; then
		[ -f "$destination/$expected_file" ] || die "incomplete destination: $destination"
		printf 'Already installed: %s\n' "$destination"
		return
	fi

	printf 'Downloading: %s\n' "$url"
	curl --fail --location --retry 3 --output "$tmp_dir/package.zip" "$url"
	printf '%s  %s\n' "$checksum" "$tmp_dir/package.zip" | sha1sum --check
	unzip -q "$tmp_dir/package.zip" -d "$tmp_dir/unpacked"
	[ -f "$tmp_dir/unpacked/$archive_root/$expected_file" ] || die "unexpected archive contents: $url"
	if [ -e "$destination" ] || [ -L "$destination" ]; then
		die "destination appeared during installation: $destination"
	fi
	mkdir -p -- "$(dirname -- "$destination")"
	mv -- "$tmp_dir/unpacked/$archive_root" "$destination"
	rm -- "$tmp_dir/package.zip"
	printf 'Installed: %s\n' "$destination"
}

install_image() {
	version=$1
	case "$version" in
	8.0)
		archive=x86_64-26_r01.zip
		checksum=432f149c048bffce7f9de526ec65b336daf7a0a3
		;;
	8.1)
		archive=x86_64-27_r01.zip
		checksum=2878261011a59ca3de29dc5b457a495fdb268d60
		;;
	9)
		archive=x86_64-28_r04.zip
		checksum=d47a85c8f4e9fd57df97814ad8884eeb0f3a0ef0
		;;
	10)
		archive=x86_64-29_r08-linux.zip
		checksum=e4b798d6fcddff90d528d74ef22ce3dd4a2ca798
		;;
	11)
		archive=x86_64-30_r11.zip
		checksum=5e4de3946d46f88856c35efcc4d797b381456347
		;;
	12)
		archive=x86_64-31_r05.zip
		checksum=58bff3cb182c79bbfe3980fe77b87b51b9f7ad71
		;;
	13)
		archive=x86_64-33_r02.zip
		checksum=d4698590184a21fe1e8754284130ad3006b5fc79
		;;
	14)
		archive=x86_64-34_r04.zip
		checksum=5f6a249f9bc3b1b4c459b13ce2eb646c9680bed1
		;;
	15)
		archive=x86_64-35_r02.zip
		checksum=2d857d170c0d1b827149565da34b3383e5306f7f
		;;
	16)
		archive=x86_64-36_r02.zip
		checksum=829c076e8ff448a336097ae25a355b495ba36e2c
		;;
	*) die "unsupported Android version: $version" ;;
	esac

	install_package "https://dl.google.com/android/repository/sys-img/android/$archive" \
		"$checksum" x86_64 "$root_dir/android-$version/image" system.img
}

main() {
	[ "$#" -le 1 ] || {
		usage >&2
		exit 1
	}
	selection=${1:-all}
	case "$selection" in
	--help | -h)
		usage
		return 0
		;;
	all | 8.0 | 8.1 | 9 | 10 | 11 | 12 | 13 | 14 | 15 | 16) ;;
	*)
		usage >&2
		die "unsupported selection: $selection"
		;;
	esac

	require_command curl
	require_command sha1sum
	require_command unzip
	require_command mktemp

	root_dir=$(CDPATH='' cd -- "$(dirname -- "$0")" && pwd -P)
	tmp_dir=$(mktemp -d "${TMPDIR:-/tmp}/dedsec-android-install.XXXXXXXXXX")
	trap cleanup EXIT
	trap 'exit 130' HUP INT TERM
	mkdir -p -- "$tmp_dir/unpacked"

	install_package 'https://dl.google.com/android/repository/emulator-linux_x64-16970787.zip' \
		5f7314368fc6c05c937f6991bb4106214dc389e7 emulator "$root_dir/_sdk/emulator" emulator
	install_package 'https://dl.google.com/android/repository/platform-tools_r37.0.3-linux.zip' \
		e1579b288a7ae4e9bc28dedec6a154d78b3c04ed platform-tools "$root_dir/_sdk/platform-tools" adb

	if [ "$selection" = all ]; then
		for version in 8.0 8.1 9 10 11 12 13 14 15 16; do
			install_image "$version"
		done
	else
		install_image "$selection"
	fi
}

main "$@"
