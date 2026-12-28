#!/usr/bin/env bash
# Preserve the frozen G1 inputs across flutter clean. Run from host or hako.
set -euo pipefail
export LC_ALL=C

root=$(cd -P -- "$(dirname -- "${BASH_SOURCE[0]}")/../.." && pwd -P)
readonly run=stock-run.lOHF9Oai
readonly live="$root/build/ssh-native-g1/$run"
readonly cache="$root/.devhome/ctos-baseline/$run"
readonly native=(openssh-build openssl-prefix sources/openssh-10.6p1 evidence/source-notices)

fail() {
	printf 'ctos-baseline: %s\n' "$*" >&2
	exit 1
}

# Match android-policy-build.sh's native tree digest. The second manifest
# pins the two upstream archives, the local patch and the original evidence.
manifest() {
	find -P "$@" -type f -print0 | sort -z | xargs -0 sha256sum | sha256sum
}

verify() (
	local path=$1 invalid digest
	[[ -d "$path" && $(realpath -e -- "$path") == "$path" ]] ||
		fail "missing or noncanonical baseline: $path"
	cd -- "$path"
	invalid=$(find -P . ! -type d ! -type f -print -quit)
	[[ -z "$invalid" ]] || fail "unsupported member in $path: $invalid"
	digest=$(manifest "${native[@]}")
	[[ ${digest%% *} == e3b0c5215b8050db328bd8773cc4ba00212eb9f8b21d924ed0ab207501ef0ed6 ]] ||
		fail "native tree mismatch: $path"
	digest=$(manifest inputs evidence)
	[[ ${digest%% *} == 045cc6fb917e1c21ee15ee716831fb3487d36d5e1cae26ec3cbf279556a913c9 ]] ||
		fail "input archives or evidence mismatch: $path"
)

publish() (
	local source=$1 destination=$2 parent=${2%/*} stage
	if [[ -e "$destination" || -L "$destination" ]]; then
		if [[ "$destination" == "$cache" ]]; then verify "$source"; fi
		verify "$destination"
		exit 0
	fi
	verify "$source"
	[[ $(realpath -m -- "$parent") == "$parent" ]] || fail "noncanonical parent: $parent"
	mkdir -p -- "$parent"
	stage=$(mktemp -d -- "$parent/.ctos-baseline.XXXXXXXX")
	trap 'rm -rf -- "$stage"' EXIT
	# Keep the original relative layout without copying the unused OpenSSL
	# build workspace, extracted OpenSSL source or historical build logs.
	(cd -- "$source" && cp -a --parents -- inputs evidence openssh-build openssl-prefix sources/openssh-10.6p1 "$stage/")
	verify "$stage"
	mv -nT -- "$stage" "$destination"
	if [[ -d "$stage" ]]; then
		# Another process won publication. Accept only a verified winner.
		verify "$destination"
	else
		trap - EXIT
	fi
)

[[ $# == 1 ]] || fail 'usage: ctos-baseline.sh save|restore|verify|archive'
case $1 in
	archive)
		# Host test runners verify the selected archive against their own pin.
		location=$live
		if [[ ! -e "$live" && ! -L "$live" ]]; then location=$cache; fi
		printf '%s/inputs/openssh-10.6p1.tar.gz\n' "$location"
		;;
	save) publish "$live" "$cache" ;;
	restore) publish "$cache" "$live" ;;
	verify) verify "$live" ;;
	*) fail 'usage: ctos-baseline.sh save|restore|verify|archive' ;;
esac
