#!/bin/sh
set -eu

readonly FIXTURE_DIR=/tmp/ctos-jump
sshd_jump_pid=''
sshd_other_pid=''
sshd_target_pid=''

die() {
	printf 'Error: %s\n' "$*" >&2
	exit 1
}

cleanup() {
	status=$?
	if [ "$status" -ne 0 ]; then
		for log in "$FIXTURE_DIR/jump.log" "$FIXTURE_DIR/other.log" "$FIXTURE_DIR/target.log" "$FIXTURE_DIR/negative.log" \
			"$FIXTURE_DIR/product-profiles.log" "$FIXTURE_DIR/product-reference.log" \
			"$FIXTURE_DIR/product-gate.log" "$FIXTURE_DIR/product-direct.log" \
			"$FIXTURE_DIR/product-direct-none.log" "$FIXTURE_DIR/product-direct-first-trust-save.log" \
			"$FIXTURE_DIR/product-config-forward-duplicate.log" \
			"$FIXTURE_DIR/product-config-forward-failures.log" \
			"$FIXTURE_DIR/product-config-remote-forward.log" \
			"$FIXTURE_DIR/product-multi-jump.log" \
			"$FIXTURE_DIR/product-multi-jump-middle-trust.log" \
			"$FIXTURE_DIR/product-multi-jump-middle-changed.log" \
			"$FIXTURE_DIR/product-multi-jump-middle-cancel.log" \
			"$FIXTURE_DIR/product-multi-jump-target-cancel.log" \
			"$FIXTURE_DIR/product-multi-jump-middle-kbi.log" \
			"$FIXTURE_DIR/product-multi-jump-middle-kbi-multi.log" \
			"$FIXTURE_DIR/product-multi-jump-middle-kbi-partial.log" \
			"$FIXTURE_DIR/product-multi-jump-middle-kbi-cancel.log" \
			"$FIXTURE_DIR/product-multi-jump-middle-kbi-wrong.log" \
			"$FIXTURE_DIR/product-multi-jump-middle-kbi-timeout.log" \
			"$FIXTURE_DIR/product-multi-jump-middle-key.log" \
			"$FIXTURE_DIR/product-multi-jump-middle-encrypted-key.log" \
			"$FIXTURE_DIR/product-multi-jump-middle-saved-passphrase.log" \
			"$FIXTURE_DIR/product-multi-jump-middle-key-prompt.log" \
			"$FIXTURE_DIR/product-jump.log" "$FIXTURE_DIR/product-jump-changed.log" "$FIXTURE_DIR/product-jump-unknown.log" \
			"$FIXTURE_DIR/product-jump-target-first-trust.log" "$FIXTURE_DIR/product-jump-save-password.log" \
			"$FIXTURE_DIR/product-jump-save-passphrase.log" \
			"$FIXTURE_DIR/product-jump-transient-password.log" "$FIXTURE_DIR/product-jump-private-key.log" \
			"$FIXTURE_DIR/product-jump-kbi.log" \
			"$FIXTURE_DIR/product-jump-kbi-cancel.log" \
			"$FIXTURE_DIR/product-jump-kbi-multi.log" \
			"$FIXTURE_DIR/product-jump-kbi-partial.log" \
			"$FIXTURE_DIR/product-jump-kbi-wrong.log" \
			"$FIXTURE_DIR/product-jump-kbi-timeout.log" \
			"$FIXTURE_DIR/product-jump-password-target-kbi.log" \
			"$FIXTURE_DIR/product-jump-password-target-kbi-multi.log" \
			"$FIXTURE_DIR/product-jump-password-target-kbi-partial.log" \
			"$FIXTURE_DIR/product-jump-password-target-kbi-cancel.log" \
			"$FIXTURE_DIR/product-jump-password-target-key.log" \
			"$FIXTURE_DIR/product-jump-password-target-encrypted-key.log" \
			"$FIXTURE_DIR/product-jump-password-target-key-prompt.log" \
			"$FIXTURE_DIR/product-jump-unknown-root.log" \
			"$FIXTURE_DIR/product-jump-cancel.log"; do
			if [ -f "$log" ]; then
				printf 'FIXTURE failure-log=%s\n' "${log##*/}" >&2
				tail -n 24 "$log" >&2
			fi
		done
	fi
	if [ -n "$sshd_jump_pid" ]; then
		kill "$sshd_jump_pid" 2>/dev/null || :
		wait "$sshd_jump_pid" 2>/dev/null || :
	fi
	if [ -n "$sshd_other_pid" ]; then
		kill "$sshd_other_pid" 2>/dev/null || :
		wait "$sshd_other_pid" 2>/dev/null || :
	fi
	if [ -n "$sshd_target_pid" ]; then
		kill "$sshd_target_pid" 2>/dev/null || :
		wait "$sshd_target_pid" 2>/dev/null || :
	fi
}

write_server_config() {
	name=$1
	port=$2
	forwarding=$3
	fixture_account=$4
	kbd=${5:-no}
	permit_open=127.0.0.1:22222
	[ "$name" = jump ] && permit_open='127.0.0.1:22222 127.0.0.1:22223'
	[ "$name" = target ] && permit_open='127.0.0.1:22222 127.0.0.1:22228'
	cat >"$FIXTURE_DIR/$name.config" <<CONFIG
Port $port
ListenAddress 127.0.0.1
HostKey $FIXTURE_DIR/${name}_host
PidFile /run/sshd-$name.pid
UsePAM yes
KbdInteractiveAuthentication $kbd
PasswordAuthentication yes
PubkeyAuthentication yes
AuthorizedKeysFile .ssh/authorized_keys
PermitRootLogin no
AllowUsers $fixture_account
AllowTcpForwarding $forwarding
PermitOpen $permit_open
UseDNS no
PrintMotd no
LogLevel DEBUG1
CONFIG
}

write_client_config() {
	config=$1
	known_hosts=$2
	cat >"$config" <<CONFIG
Host jump
    HostName 127.0.0.1
    Port 22221
    User ctosjump
    HostKeyAlias jump.fixture
    IdentityFile $FIXTURE_DIR/jump_client
Host target
    HostName 127.0.0.1
    Port 22222
    User ctostarget
    HostKeyAlias target.fixture
    IdentityFile $FIXTURE_DIR/target_client
    ProxyJump jump
Host *
    IdentitiesOnly yes
    BatchMode yes
    StrictHostKeyChecking yes
    UserKnownHostsFile $known_hosts
    GlobalKnownHostsFile /dev/null
    ConnectTimeout 10
    LogLevel ERROR
CONFIG
}

wait_for_server() {
	name=$1
	port=$2
	pid=$3
	attempt=0
	while [ "$attempt" -lt 10 ]; do
		if grep -q "Server listening on 127.0.0.1 port $port" "$FIXTURE_DIR/$name.log"; then return 0; fi
		kill -0 "$pid" 2>/dev/null || die "$name sshd exited"
		attempt=$((attempt + 1))
		sleep 1
	done
	die "$name sshd did not start"
}

run_product_jump_case() {
	product_case=$1
	product_log="$FIXTURE_DIR/product-$product_case.log"
	if [ "$product_case" = jump-changed ]; then
		timeout 180 /test/jdk/bin/java -Xcheck:jni -Djava.library.path=/test/native \
			-cp /test/classes:/test/factory:/test/release:/test/bcprov.jar:/test/android.jar:/test/flutter.jar \
			im.majo.ctos.SshProductDockerTest "$product_case" "$FIXTURE_DIR/jump_host.pub" \
			"$FIXTURE_DIR/target_host.pub" "$FIXTURE_DIR/rogue_host.pub" <"$FIXTURE_DIR/passwords" >"$product_log" 2>&1
	else
		timeout 180 /test/jdk/bin/java -Xcheck:jni -Djava.library.path=/test/native \
			-cp /test/classes:/test/factory:/test/release:/test/bcprov.jar:/test/android.jar:/test/flutter.jar \
			im.majo.ctos.SshProductDockerTest "$product_case" "$FIXTURE_DIR/jump_host.pub" \
			"$FIXTURE_DIR/target_host.pub" <"$FIXTURE_DIR/passwords" >"$product_log" 2>&1
	fi
}

check_target_cancel() {
	jump_start=$(($(wc -l <"$FIXTURE_DIR/jump.log") + 1))
	other_start=$(($(wc -l <"$FIXTURE_DIR/other.log") + 1))
	target_start=$(($(wc -l <"$FIXTURE_DIR/target.log") + 1))
	if ! run_product_jump_case multi-jump-target-cancel; then
		cat "$FIXTURE_DIR/product-multi-jump-target-cancel.log" >&2 || true
		die 'multi-jump-target-cancel Java fixture failed'
	fi
	grep -Fxq 'PRODUCT_DOCKER mode=multi-jump-target-cancel outcome=multi-jump-target-cancel-reverse-cleanup cleanup=pass commits=0 peer=real-sshd platform=host-jni' \
		"$FIXTURE_DIR/product-multi-jump-target-cancel.log" || die 'target cancellation result missing'
	cat "$FIXTURE_DIR/product-multi-jump-target-cancel.log"
	tail -n "+$jump_start" "$FIXTURE_DIR/jump.log" | grep -q 'Accepted password for ctosjump' ||
		die 'target cancellation did not establish the first hop'
	tail -n "+$other_start" "$FIXTURE_DIR/other.log" | grep -q 'Accepted password for ctosother' ||
		die 'target cancellation did not establish the second hop'
	tail -n "+$target_start" "$FIXTURE_DIR/target.log" | grep -q 'Connection from 127.0.0.1' ||
		die 'target cancellation did not reach the target server'
	if tail -n "+$target_start" "$FIXTURE_DIR/target.log" |
		grep -Eq 'Accepted password for ctostarget|Starting session'; then
		die 'cancelled target prompt still authenticated or started a session'
	fi
	tail -n "+$jump_start" "$FIXTURE_DIR/jump.log" | grep -Eq 'Disconnected from|Connection closed' ||
		die 'target cancellation left the first hop connection open'
	tail -n "+$other_start" "$FIXTURE_DIR/other.log" | grep -Eq 'Disconnected from|Connection closed' ||
		die 'target cancellation left the second hop connection open'
	tail -n "+$target_start" "$FIXTURE_DIR/target.log" | grep -Eq 'Disconnected from|Connection closed' ||
		die 'target cancellation left the target connection open'
}

main() {
	mode=${1:-stock}
	[ "$#" -le 1 ] || die 'expected no arguments, --driver, --product-java, or --product-open'
	case "$mode" in
	stock) ;;
	--driver)
		[ -x /test/qemu ] || die 'mount QEMU read-only'
		[ -x /test/driver ] || die 'mount the driver read-only'
		;;
	--product-java | --product-open)
		[ -x /test/jdk/bin/java ] || die 'mount the Java runtime read-only'
		[ -f /test/native/libctos_ssh_files.so ] || die 'mount the product JNI library read-only'
		[ -f /test/native/libctos_host_compat.so ] || die 'mount the host compatibility library read-only'
		if [ ! -d /test/classes ] || [ ! -d /test/factory ] || [ ! -d /test/release ]; then
			die 'mount compiled classes read-only'
		fi
		[ -f /test/bcprov.jar ] || die 'mount BouncyCastle read-only'
		[ -f /test/android.jar ] || die 'mount Android API signatures read-only'
		[ -f /test/flutter.jar ] || die 'mount Flutter embedding signatures read-only'
		;;
	*) die 'expected no arguments, --driver, --product-java, or --product-open' ;;
	esac
	[ -f /.dockerenv ] || die 'run only inside a disposable Docker container'
	[ "$(id -u)" -eq 0 ] || die 'the isolated sshd fixture requires container root'
	for interface in /sys/class/net/*; do
		[ "$interface" = /sys/class/net/lo ] || die 'the fixture requires a network-none container'
	done
	for tool in awk cat chmod chown chpasswd cmp getent grep id mkdir openssl sleep ssh ssh-keygen tail timeout tr useradd wc; do
		command -v "$tool" >/dev/null 2>&1 || die "required command not found: $tool"
	done
	[ -x /usr/sbin/sshd ] || die 'missing sshd'
	for fixture_account in ctosjump ctosother ctostarget ctosmulti ctospartial ctoskbiuser ctoskbimulti ctoskbipartial ctosotherkbi ctosothermultikbi ctosotherpartial; do
		if getent passwd "$fixture_account" >/dev/null; then die 'fixture account already exists'; fi
	done
	trap cleanup EXIT
	trap 'exit 1' HUP INT TERM
	export LANG=C
	umask 077
	mkdir -p "$FIXTURE_DIR" /run/sshd
	for fixture_account in ctosjump ctosother ctostarget; do
		useradd --create-home --shell /bin/sh "$fixture_account"
		openssl rand -hex 24 | tr -d '\n' >"$FIXTURE_DIR/$fixture_account.password"
		[ "$(wc -c <"$FIXTURE_DIR/$fixture_account.password")" -eq 48 ] || die 'could not generate a test password'
		printf '%s:%s\n' "$fixture_account" "$(cat "$FIXTURE_DIR/$fixture_account.password")" | chpasswd
	done
	if cmp -s "$FIXTURE_DIR/ctosjump.password" "$FIXTURE_DIR/ctostarget.password"; then
		die 'jump and target passwords must differ'
	fi
	cp "$FIXTURE_DIR/ctosjump.password" "$FIXTURE_DIR/ctosother.password"
	printf '%s:%s\n' ctosother "$(cat "$FIXTURE_DIR/ctosother.password")" | chpasswd
	# Keyboard-interactive probes: ctosmulti starts with an expired password so
	# pam_unix drives a real multi-round change conversation; ctospartial is
	# restricted to KBI followed by publickey so KBI ends in an actual PARTIAL.
	for fixture_account in ctosmulti ctospartial; do
		useradd --create-home --shell /bin/sh "$fixture_account"
		printf '%s:%s\n' "$fixture_account" "$(cat "$FIXTURE_DIR/ctosjump.password")" | chpasswd
	done
	chage -d 0 ctosmulti
	for fixture_account in ctoskbiuser ctoskbimulti ctoskbipartial; do
		useradd --create-home --shell /bin/sh "$fixture_account"
		printf '%s:%s\n' "$fixture_account" "$(cat "$FIXTURE_DIR/ctostarget.password")" | chpasswd
	done
	chage -d 0 ctoskbimulti
	for fixture_account in ctosotherkbi ctosothermultikbi ctosotherpartial; do
		useradd --create-home --shell /bin/sh "$fixture_account"
		printf '%s:%s\n' "$fixture_account" "$(cat "$FIXTURE_DIR/ctosother.password")" | chpasswd
	done
	chage -d 0 ctosothermultikbi
	cat "$FIXTURE_DIR/ctosjump.password" "$FIXTURE_DIR/ctostarget.password" >"$FIXTURE_DIR/passwords"
	[ "$(wc -c <"$FIXTURE_DIR/passwords")" -eq 96 ] || die 'invalid combined password input'
	for name in jump other target rogue; do
		ssh-keygen -q -t ed25519 -N '' -f "$FIXTURE_DIR/${name}_host"
	done
	for name in jump other target; do
		fixture_account="ctos$name"
		ssh-keygen -q -t ed25519 -N '' -f "$FIXTURE_DIR/${name}_client"
		mkdir -p "/home/$fixture_account/.ssh"
		cat "$FIXTURE_DIR/${name}_client.pub" >"/home/$fixture_account/.ssh/authorized_keys"
		chown -R "$fixture_account:$fixture_account" "/home/$fixture_account/.ssh"
		chmod 700 "/home/$fixture_account/.ssh"
		chmod 600 "/home/$fixture_account/.ssh/authorized_keys"
	done
	ssh-keygen -q -t ed25519 -N 'fixture-jump-passphrase' -f "$FIXTURE_DIR/jump_client_enc"
	cat "$FIXTURE_DIR/jump_client_enc.pub" >>"/home/ctosjump/.ssh/authorized_keys"
	ssh-keygen -q -t ed25519 -N 'fixture-target-passphrase' -f "$FIXTURE_DIR/target_client_enc"
	cat "$FIXTURE_DIR/target_client_enc.pub" >>"/home/ctostarget/.ssh/authorized_keys"
	ssh-keygen -q -t ed25519 -N 'fixture-other-passphrase' -f "$FIXTURE_DIR/other_client_enc"
	cat "$FIXTURE_DIR/other_client_enc.pub" >>"/home/ctosother/.ssh/authorized_keys"
	awk '{print $1, $2}' "$FIXTURE_DIR/jump_host.pub" >"$FIXTURE_DIR/jump.public"
	awk '{print $1, $2}' "$FIXTURE_DIR/target_host.pub" >"$FIXTURE_DIR/target.public"
	if cmp -s "$FIXTURE_DIR/jump.public" "$FIXTURE_DIR/target.public"; then die 'host keys must differ'; fi
	awk '{print "jump.fixture", $1, $2}' "$FIXTURE_DIR/jump_host.pub" >"$FIXTURE_DIR/known_hosts"
	awk '{print "[127.0.0.1]:22223", $1, $2}' "$FIXTURE_DIR/other_host.pub" >>"$FIXTURE_DIR/known_hosts"
	awk '{print "target.fixture", $1, $2}' "$FIXTURE_DIR/target_host.pub" >>"$FIXTURE_DIR/known_hosts"
	awk '{print "jump.fixture", $1, $2}' "$FIXTURE_DIR/jump_host.pub" >"$FIXTURE_DIR/wrong_hosts"
	awk '{print "target.fixture", $1, $2}' "$FIXTURE_DIR/rogue_host.pub" >>"$FIXTURE_DIR/wrong_hosts"
	write_server_config jump 22221 all "ctosjump ctosmulti ctospartial" yes
	cat >>"$FIXTURE_DIR/jump.config" <<'CONFIG'

Match User ctospartial
    AuthenticationMethods keyboard-interactive:pam,publickey
CONFIG
	write_server_config other 22223 all "ctosother ctosotherkbi ctosothermultikbi ctosotherpartial" no
	cat >>"$FIXTURE_DIR/other.config" <<'CONFIG'

Match User ctosotherkbi,ctosothermultikbi
    KbdInteractiveAuthentication yes

Match User ctosotherpartial
    KbdInteractiveAuthentication yes
    AuthenticationMethods keyboard-interactive:pam,publickey
CONFIG
	write_server_config target 22222 all "ctostarget ctoskbiuser ctoskbimulti ctoskbipartial" no
	cat >>"$FIXTURE_DIR/target.config" <<'CONFIG'

Match User ctoskbiuser,ctoskbimulti
    KbdInteractiveAuthentication yes

Match User ctoskbipartial
    KbdInteractiveAuthentication yes
    AuthenticationMethods keyboard-interactive:pam,publickey
CONFIG
	write_client_config "$FIXTURE_DIR/client.config" "$FIXTURE_DIR/known_hosts"
	write_client_config "$FIXTURE_DIR/wrong.config" "$FIXTURE_DIR/wrong_hosts"
	/usr/sbin/sshd -t -f "$FIXTURE_DIR/jump.config"
	/usr/sbin/sshd -t -f "$FIXTURE_DIR/other.config"
	/usr/sbin/sshd -t -f "$FIXTURE_DIR/target.config"
	/usr/sbin/sshd -D -e -f "$FIXTURE_DIR/jump.config" >"$FIXTURE_DIR/jump.log" 2>&1 &
	sshd_jump_pid=$!
	/usr/sbin/sshd -D -e -f "$FIXTURE_DIR/other.config" >"$FIXTURE_DIR/other.log" 2>&1 &
	sshd_other_pid=$!
	/usr/sbin/sshd -D -e -f "$FIXTURE_DIR/target.config" >"$FIXTURE_DIR/target.log" 2>&1 &
	sshd_target_pid=$!
	wait_for_server jump 22221 "$sshd_jump_pid"
	wait_for_server other 22223 "$sshd_other_pid"
	wait_for_server target 22222 "$sshd_target_pid"
	result=$(timeout 60 ssh -F "$FIXTURE_DIR/client.config" target 'printf "%s\n" CTOS_JUMP_TARGET_OK')
	[ "$result" = CTOS_JUMP_TARGET_OK ] || die 'target command returned unexpected output'
	grep -q 'ctype direct-tcpip' "$FIXTURE_DIR/jump.log" || die 'jump server did not report a direct-tcpip channel'
	grep -q 'Accepted publickey for ctosjump' "$FIXTURE_DIR/jump.log" || die 'jump authentication was not observed'
	grep -q 'Accepted publickey for ctostarget' "$FIXTURE_DIR/target.log" || die 'target authentication was not observed'
	printf 'FIXTURE stock-proxyjump=pass jump-forward=direct-tcpip distinct-host-keys=pass\n'
	negative_status=0
	timeout 60 ssh -F "$FIXTURE_DIR/wrong.config" target 'printf "%s\n" SHOULD_NOT_EXECUTE' \
		>"$FIXTURE_DIR/negative.out" 2>"$FIXTURE_DIR/negative.log" || negative_status=$?
	[ "$negative_status" -eq 255 ] || die "wrong-host-key ssh returned unexpected status: $negative_status"
	[ ! -s "$FIXTURE_DIR/negative.out" ] || die 'wrong-host-key test produced target output'
	grep -q 'Host key verification failed' "$FIXTURE_DIR/negative.log" || die 'negative test failed for an unexpected reason'
	printf 'FIXTURE wrong-target-host-key=rejected\n'
	if [ "$mode" = --driver ]; then
		jump_start=$(($(wc -l <"$FIXTURE_DIR/jump.log") + 1))
		target_start=$(($(wc -l <"$FIXTURE_DIR/target.log") + 1))
		timeout 300 /test/qemu /test/driver 127.0.0.1 22221 22222 ctosjump ctostarget \
			"$FIXTURE_DIR/jump_host.pub" "$FIXTURE_DIR/target_host.pub" <"$FIXTURE_DIR/passwords"
		tail -n "+$jump_start" "$FIXTURE_DIR/jump.log" | grep -q 'ctype direct-tcpip' ||
			die 'driver did not open a new direct-tcpip channel'
		tail -n "+$jump_start" "$FIXTURE_DIR/jump.log" | grep -q 'Accepted password for ctosjump' ||
			die 'driver jump password authentication was not observed'
		tail -n "+$jump_start" "$FIXTURE_DIR/jump.log" | grep -q 'userauth-request for user ctosjump service ssh-connection method password' ||
			die 'driver jump password request was not logged'
		tail -n "+$target_start" "$FIXTURE_DIR/target.log" | grep -q 'Accepted password for ctostarget' ||
			die 'driver target password authentication was not observed'
		tail -n "+$target_start" "$FIXTURE_DIR/target.log" | grep -q 'userauth-request for user ctostarget service ssh-connection method password' ||
			die 'driver target password request was not logged'
		printf 'FIXTURE external-driver=pass new-jump-forward=direct-tcpip distinct-credentials=pass\n'
		jump_start=$(($(wc -l <"$FIXTURE_DIR/jump.log") + 1))
		target_start=$(($(wc -l <"$FIXTURE_DIR/target.log") + 1))
		driver_status=0
		timeout 300 /test/qemu /test/driver 127.0.0.1 22221 22222 ctosjump ctostarget \
			"$FIXTURE_DIR/jump_host.pub" "$FIXTURE_DIR/rogue_host.pub" \
			<"$FIXTURE_DIR/passwords" >"$FIXTURE_DIR/driver-negative.log" 2>&1 || driver_status=$?
		cat "$FIXTURE_DIR/driver-negative.log"
		[ "$driver_status" -eq 1 ] || die "wrong-host-key driver returned unexpected status: $driver_status"
		grep -q 'SSH_JUMP_INTEROP phase=target-auth status=fail' "$FIXTURE_DIR/driver-negative.log" ||
			die 'wrong-host-key driver did not fail during target authentication'
		grep -Fxq 'SSH_JUMP_INTEROP target-host-key=changed credential-release=none' "$FIXTURE_DIR/driver-negative.log" ||
			die 'driver did not prove the changed key was rejected before credential release'
		if grep -q 'SSH_JUMP_INTEROP cleanup=failed' "$FIXTURE_DIR/driver-negative.log"; then
			die 'wrong-host-key driver failed to clean up'
		fi
		if grep -q 'SSH_JUMP_INTEROP phase=target-pty-command status=pass' "$FIXTURE_DIR/driver-negative.log"; then
			die 'wrong-host-key driver reported a target command'
		fi
		tail -n "+$jump_start" "$FIXTURE_DIR/jump.log" | grep -q 'ctype direct-tcpip' ||
			die 'wrong-host-key driver did not open a new direct-tcpip channel'
		tail -n "+$jump_start" "$FIXTURE_DIR/jump.log" | grep -q 'Accepted password for ctosjump' ||
			die 'wrong-host-key driver did not authenticate the jump account'
		tail -n "+$jump_start" "$FIXTURE_DIR/jump.log" | grep -q 'userauth-request for user ctosjump service ssh-connection method password' ||
			die 'wrong-host-key driver did not request the jump password'
		if tail -n "+$target_start" "$FIXTURE_DIR/target.log" |
			grep -Eq 'userauth-request.*method password|Accepted password|Starting session'; then
			die 'wrong-host-key driver reached a target password request, authentication, or session'
		fi
		printf 'FIXTURE driver-wrong-target-host-key=rejected target-password-and-session=absent target-password-request=absent\n'
		jump_start=$(($(wc -l <"$FIXTURE_DIR/jump.log") + 1))
		target_start=$(($(wc -l <"$FIXTURE_DIR/target.log") + 1))
		timeout 300 /test/qemu /test/driver 127.0.0.1 22221 22222 ctosjump ctostarget \
			"$FIXTURE_DIR/jump_host.pub" "$FIXTURE_DIR/target_host.pub" --stale-reject \
			<"$FIXTURE_DIR/passwords" >"$FIXTURE_DIR/driver-stale.log" 2>&1
		cat "$FIXTURE_DIR/driver-stale.log"
		grep -Fxq 'SSH_JUMP_INTEROP stale-target-host=unknown credential-release=none' \
			"$FIXTURE_DIR/driver-stale.log" || die 'old view did not classify the target as unknown'
		tail -n "+$jump_start" "$FIXTURE_DIR/jump.log" | grep -q 'ctype direct-tcpip' ||
			die 'stale-view driver did not open a new direct-tcpip channel'
		if tail -n "+$target_start" "$FIXTURE_DIR/target.log" |
			grep -Eq 'userauth-request.*method password|Accepted password|Starting session'; then
			die 'stale-view driver reached target password authentication or a session'
		fi
		jump_start=$(($(wc -l <"$FIXTURE_DIR/jump.log") + 1))
		target_start=$(($(wc -l <"$FIXTURE_DIR/target.log") + 1))
		timeout 300 /test/qemu /test/driver 127.0.0.1 22221 22222 ctosjump ctostarget \
			"$FIXTURE_DIR/jump_host.pub" "$FIXTURE_DIR/target_host.pub" --fresh-known \
			<"$FIXTURE_DIR/passwords" >"$FIXTURE_DIR/driver-fresh.log" 2>&1
		cat "$FIXTURE_DIR/driver-fresh.log"
		grep -Fxq 'SSH_JUMP_INTEROP fresh-target-host=known previous-view=unknown' \
			"$FIXTURE_DIR/driver-fresh.log" || die 'fresh view did not classify the target as known'
		tail -n "+$jump_start" "$FIXTURE_DIR/jump.log" | grep -q 'ctype direct-tcpip' ||
			die 'fresh-view driver did not open a new direct-tcpip channel'
		tail -n "+$target_start" "$FIXTURE_DIR/target.log" | grep -q 'Accepted password for ctostarget' ||
			die 'fresh-view driver did not authenticate the target account'
		target_start=$(($(wc -l <"$FIXTURE_DIR/target.log") + 1))
		driver_status=0
		timeout 300 /test/qemu /test/driver 127.0.0.1 22221 22222 ctosjump ctostarget \
			"$FIXTURE_DIR/jump_host.pub" "$FIXTURE_DIR/rogue_host.pub" --fresh-known \
			<"$FIXTURE_DIR/passwords" >"$FIXTURE_DIR/driver-fresh-negative.log" 2>&1 || driver_status=$?
		cat "$FIXTURE_DIR/driver-fresh-negative.log"
		[ "$driver_status" -eq 1 ] || die "wrong fresh host key returned unexpected status: $driver_status"
		grep -Fxq 'SSH_JUMP_INTEROP target-host-key=changed credential-release=none' \
			"$FIXTURE_DIR/driver-fresh-negative.log" || die 'fresh-view wrong key was not rejected before credentials'
		if grep -q 'SSH_JUMP_INTEROP cleanup=failed' "$FIXTURE_DIR/driver-fresh-negative.log"; then
			die 'wrong fresh host key failed to clean up'
		fi
		if tail -n "+$target_start" "$FIXTURE_DIR/target.log" |
			grep -Eq 'userauth-request.*method password|Accepted password|Starting session'; then
			die 'wrong fresh host key reached target password authentication or a session'
		fi
		printf 'FIXTURE stale-unknown=rejected fresh-known=accepted fresh-wrong-key=rejected target-password-before-trust=absent\n'
	fi
	if [ "$mode" = --product-java ] || [ "$mode" = --product-open ]; then
		if [ "$mode" = --product-open ] && [ "${CTOS_OWNER_STOP_ONLY:-0}" = 1 ]; then
			check_target_cancel
			grep -Fxq 'OWNER_STOP closed=2,1,0 released=1' "$FIXTURE_DIR/product-multi-jump-target-cancel.log" ||
				die 'owner close evidence missing'
			if grep -Eqi 'WARNING in native method|WARNING.*JNI|FATAL ERROR in native method|JNI DETECTED ERROR' \
				"$FIXTURE_DIR/product-multi-jump-target-cancel.log"; then die 'owner JNI warning'; fi
			CTOS_OWNER_REVOKE_FAULT=not-started check_target_cancel
			grep -Fxq 'OWNER_REVOKE fault=not-started attempts=2 actual=1' "$FIXTURE_DIR/product-multi-jump-target-cancel.log" ||
				die 'pre-revoke retry missing'
			if ! CTOS_OWNER_REVOKE_FAULT=unknown run_product_jump_case multi-jump-target-cancel; then
				cat "$FIXTURE_DIR/product-multi-jump-target-cancel.log" >&2
				die 'unknown revoke probe failed'
			fi
			grep -Fx 'OWNER_REVOKE fault=unknown attempts=1 released=0 commits=0' "$FIXTURE_DIR/product-multi-jump-target-cancel.log" ||
				die 'unknown revoke evidence missing'
			for stage in before after; do
				target_start=$(($(wc -l <"$FIXTURE_DIR/target.log") + 1))
				if ! CTOS_REVOKE_AT="$stage" run_product_jump_case jump-target-first-trust; then
					cat "$FIXTURE_DIR/product-jump-target-first-trust.log" >&2
					die "independent revoke $stage failed"
				fi
				grep "^OWNER_REVOKE stage=$stage " "$FIXTURE_DIR/product-jump-target-first-trust.log" ||
					die "independent revoke $stage missing"
				if tail -n "+$target_start" "$FIXTURE_DIR/target.log" | grep -Eq 'Accepted |Starting session'; then
					die 'revoked target authenticated'
				fi
			done
			printf 'FIXTURE owner-stop=pass network=none temporary-account=container-only\n'
			return 0
		fi
		timeout 180 /test/jdk/bin/java -Xcheck:jni -Djava.library.path=/test/native \
			-cp /test/classes:/test/factory:/test/release:/test/bcprov.jar:/test/android.jar:/test/flutter.jar \
			im.majo.ctos.SshProductProfilesRouteTest >"$FIXTURE_DIR/product-profiles.log" 2>&1
		grep -Fxq 'PRODUCT_PROFILES direct=pass none=pass single=pass multi=pass bad-hop=rejected cycle=rejected over-limit=closed sockets=0' \
			"$FIXTURE_DIR/product-profiles.log" || die 'product profile route results missing'
		if grep -Eqi 'WARNING in native method|WARNING.*JNI|FATAL ERROR in native method|JNI DETECTED ERROR' \
			"$FIXTURE_DIR/product-profiles.log"; then die 'product profile JNI checks reported a warning or error'; fi
		cat "$FIXTURE_DIR/product-profiles.log"
		cat >"$FIXTURE_DIR/reference.config" <<'REFERENCE'
Include reference.inc

Host direct
 HostName direct.example
 Port 2101
 User directuser
 ConnectTimeout 7

Host jump
 HostName jump.example
 Port 2103
 User jumpuser
 IdentityFile ~/.ssh/custom_a
 IdentityFile ~/.ssh/custom_b

Host second
 HostName second.example
 Port 2104
 User seconduser

Host single
 HostName single.example
 Port 2105
 User singleuser
 ProxyJump jump
 ConnectTimeout 5
 LocalForward 127.0.0.1:15080 127.0.0.1:22
 DynamicForward 127.0.0.1:1080
 RemoteForward 127.0.0.1:15086 127.0.0.1:22
 ExitOnForwardFailure yes
 RequestTTY no
 ServerAliveInterval 17
 ServerAliveCountMax 4

Host force-tty
 HostName tty.example
 User ttyuser
 RequestTTY force
 ServerAliveInterval 23

Host multi
 HostName multi.example
 Port 2106
 User multiuser
 ProxyJump jump,second

Host wildcard
 HostName wild.example

Host *
 User fallbackuser
 ConnectTimeout 9
REFERENCE
		cat >"$FIXTURE_DIR/reference.inc" <<'REFERENCE_INC'
Host included
 HostName included.example
 Port 2108
 User includeduser
 ConnectTimeout 11
REFERENCE_INC
		# The reference client resolves a relative Include against ~/.ssh, while the
		# product resolves it inside the managed config graph; give both the same file.
		mkdir -p "${HOME:-/root}/.ssh"
		cp "$FIXTURE_DIR/reference.inc" "${HOME:-/root}/.ssh/reference.inc"
		timeout 180 /test/jdk/bin/java -Xcheck:jni -Djava.library.path=/test/native \
			-cp /test/classes:/test/factory:/test/release:/test/bcprov.jar:/test/android.jar:/test/flutter.jar \
			im.majo.ctos.SshProductReferenceTest "$FIXTURE_DIR/reference.config" \
			direct jump second single multi wildcard force-tty included >"$FIXTURE_DIR/product-reference.log" 2>&1
		grep -Eq '^REFERENCE_COMPARE comparisons=[1-9][0-9]* differences=0$' \
			"$FIXTURE_DIR/product-reference.log" || die 'OpenSSH reference comparison results missing'
		if grep -Eqi 'WARNING in native method|WARNING.*JNI|FATAL ERROR in native method|JNI DETECTED ERROR' \
			"$FIXTURE_DIR/product-reference.log"; then die 'reference comparison JNI checks reported a warning or error'; fi
		tail -n 1 "$FIXTURE_DIR/product-reference.log"
		if [ "$mode" = --product-java ]; then
			jump_start=$(($(wc -l <"$FIXTURE_DIR/jump.log") + 1))
			target_start=$(($(wc -l <"$FIXTURE_DIR/target.log") + 1))
			timeout 180 /test/jdk/bin/java -Xcheck:jni -Djava.library.path=/test/native \
				-cp /test/classes:/test/factory:/test/release:/test/bcprov.jar \
				im.majo.ctos.SshProductDockerTest gate "$FIXTURE_DIR/jump_host.pub" "$FIXTURE_DIR/target_host.pub" \
				<"$FIXTURE_DIR/passwords" >"$FIXTURE_DIR/product-gate.log" 2>&1
			grep -Fxq 'PRODUCT_DOCKER mode=gate outcome=jump-gate-rejected-before-socket cleanup=pass commits=0 peer=real-sshd platform=host-jni' \
				"$FIXTURE_DIR/product-gate.log" || die 'product jump gate result missing'
			if tail -n "+$jump_start" "$FIXTURE_DIR/jump.log" | grep -Eq 'Connection from|userauth-request|Accepted '; then
				die 'closed product jump gate reached the jump server'
			fi
			if tail -n "+$target_start" "$FIXTURE_DIR/target.log" | grep -Eq 'Connection from|userauth-request|Accepted '; then
				die 'closed product jump gate reached the target server'
			fi
		fi
		jump_start=$(($(wc -l <"$FIXTURE_DIR/jump.log") + 1))
		target_start=$(($(wc -l <"$FIXTURE_DIR/target.log") + 1))
		timeout 180 /test/jdk/bin/java -Xcheck:jni -Djava.library.path=/test/native \
			-cp /test/classes:/test/factory:/test/release:/test/bcprov.jar \
			im.majo.ctos.SshProductDockerTest direct "$FIXTURE_DIR/jump_host.pub" "$FIXTURE_DIR/target_host.pub" \
			<"$FIXTURE_DIR/passwords" >"$FIXTURE_DIR/product-direct.log" 2>&1
		grep -Fxq 'PRODUCT_DOCKER mode=direct outcome=direct-target-command cleanup=pass commits=0 peer=real-sshd platform=host-jni' \
			"$FIXTURE_DIR/product-direct.log" || die 'product direct command result missing'
		tail -n "+$target_start" "$FIXTURE_DIR/target.log" | grep -q 'Accepted password for ctostarget' ||
			die 'product direct target password was not accepted'
		tail -n "+$target_start" "$FIXTURE_DIR/target.log" | grep -q 'Starting session' ||
			die 'product direct target session was not observed'
		if tail -n "+$jump_start" "$FIXTURE_DIR/jump.log" | grep -Eq 'Connection from|userauth-request|Accepted '; then
			die 'direct test unexpectedly contacted the jump server'
		fi
		jump_start=$(($(wc -l <"$FIXTURE_DIR/jump.log") + 1))
		target_start=$(($(wc -l <"$FIXTURE_DIR/target.log") + 1))
		timeout 180 /test/jdk/bin/java -Xcheck:jni -Djava.library.path=/test/native \
			-cp /test/classes:/test/factory:/test/release:/test/bcprov.jar:/test/android.jar:/test/flutter.jar \
			im.majo.ctos.SshProductDockerTest direct-none "$FIXTURE_DIR/jump_host.pub" "$FIXTURE_DIR/target_host.pub" \
			<"$FIXTURE_DIR/passwords" >"$FIXTURE_DIR/product-direct-none.log" 2>&1
		grep -Fxq 'PRODUCT_DOCKER list=production-catalog-plan-row bridge-lifecycle=not-run' \
			"$FIXTURE_DIR/product-direct-none.log" || die 'ProxyJump none target row result missing'
		grep -Fxq 'PRODUCT_DOCKER mode=direct-none outcome=direct-target-command cleanup=pass commits=0 peer=real-sshd platform=host-jni' \
			"$FIXTURE_DIR/product-direct-none.log" || die 'ProxyJump none product command result missing'
		tail -n "+$target_start" "$FIXTURE_DIR/target.log" | grep -q 'Accepted password for ctostarget' ||
			die 'ProxyJump none target password was not accepted'
		tail -n "+$target_start" "$FIXTURE_DIR/target.log" | grep -q 'Starting session' ||
			die 'ProxyJump none target session was not observed'
		if tail -n "+$jump_start" "$FIXTURE_DIR/jump.log" | grep -Eq 'Connection from|userauth-request|Accepted '; then
			die 'ProxyJump none unexpectedly contacted the jump server'
		fi
		jump_start=$(($(wc -l <"$FIXTURE_DIR/jump.log") + 1))
		target_start=$(($(wc -l <"$FIXTURE_DIR/target.log") + 1))
		if ! run_product_jump_case direct-first-trust-save; then
			cat "$FIXTURE_DIR/product-direct-first-trust-save.log" >&2 || true
			die 'direct first-trust save-password Java fixture failed'
		fi
		cat "$FIXTURE_DIR/product-direct-first-trust-save.log"
		grep -Fxq 'PRODUCT_DOCKER mode=direct-first-trust-save outcome=direct-first-trust-save-target-pty-command cleanup=pass commits=0 peer=real-sshd platform=host-jni' \
			"$FIXTURE_DIR/product-direct-first-trust-save.log" ||
			die 'direct first-trust save-password result missing'
		tail -n "+$target_start" "$FIXTURE_DIR/target.log" | grep -q 'Accepted password for ctostarget' ||
			die 'direct first-trust save-password target password was not accepted'
		tail -n "+$target_start" "$FIXTURE_DIR/target.log" | grep -q 'Starting session' ||
			die 'direct first-trust save-password target session was not observed'
		if tail -n "+$jump_start" "$FIXTURE_DIR/jump.log" | grep -Eq 'Connection from|userauth-request|Accepted '; then
			die 'direct first-trust save-password unexpectedly contacted the jump server'
		fi
		jump_start=$(($(wc -l <"$FIXTURE_DIR/jump.log") + 1))
		if ! run_product_jump_case local-forward; then
			cat "$FIXTURE_DIR/product-local-forward.log" >&2 || true
			die 'local-forward Java fixture failed'
		fi
		cat "$FIXTURE_DIR/product-local-forward.log"
		grep -Fxq 'PRODUCT_DOCKER mode=local-forward outcome=local-forward-direct-tcpip-banner cleanup=pass commits=0 peer=real-sshd platform=host-jni' \
			"$FIXTURE_DIR/product-local-forward.log" || die 'local-forward direct-tcpip banner result missing'
		tail -n "+$jump_start" "$FIXTURE_DIR/jump.log" | grep -q 'ctype direct-tcpip' ||
			die 'local-forward did not open direct-tcpip on the jump host'
		tail -n "+$jump_start" "$FIXTURE_DIR/jump.log" | grep -q 'connected to 127.0.0.1 port 22222' ||
			die 'local-forward did not connect to the target port'
		jump_start=$(($(wc -l <"$FIXTURE_DIR/jump.log") + 1))
		if ! run_product_jump_case dynamic-forward; then
			cat "$FIXTURE_DIR/product-dynamic-forward.log" >&2 || true
			die 'dynamic-forward Java fixture failed'
		fi
		cat "$FIXTURE_DIR/product-dynamic-forward.log"
		grep -Fxq 'PRODUCT_DOCKER mode=dynamic-forward outcome=dynamic-forward-socks-banner cleanup=pass commits=0 peer=real-sshd platform=host-jni' \
			"$FIXTURE_DIR/product-dynamic-forward.log" || die 'dynamic-forward SOCKS banner result missing'
		tail -n "+$jump_start" "$FIXTURE_DIR/jump.log" | grep -q 'ctype direct-tcpip' ||
			die 'dynamic-forward did not open direct-tcpip on the jump host'
		tail -n "+$jump_start" "$FIXTURE_DIR/jump.log" | grep -q 'connected to 127.0.0.1 port 22222' ||
			die 'dynamic-forward did not connect to the target port'
		if ! run_product_jump_case remote-forward; then
			cat "$FIXTURE_DIR/product-remote-forward.log" >&2 || true
			die 'remote-forward Java fixture failed'
		fi
		cat "$FIXTURE_DIR/product-remote-forward.log"
		grep -Fxq 'PRODUCT_DOCKER mode=remote-forward outcome=remote-forward-tcpip-banner cleanup=pass commits=0 peer=real-sshd platform=host-jni' \
			"$FIXTURE_DIR/product-remote-forward.log" || die 'remote-forward banner result missing'
		target_start=$(($(wc -l <"$FIXTURE_DIR/target.log") + 1))
		if ! run_product_jump_case config-forward; then
			cat "$FIXTURE_DIR/product-config-forward.log" >&2 || true
			die 'config-forward Java fixture failed'
		fi
		cat "$FIXTURE_DIR/product-config-forward.log"
		grep -Fxq 'PRODUCT_DOCKER mode=config-forward outcome=config-forward-local-dynamic-banner cleanup=pass commits=0 peer=real-sshd platform=host-jni' \
			"$FIXTURE_DIR/product-config-forward.log" || die 'config-driven forward result missing'
		tail -n "+$target_start" "$FIXTURE_DIR/target.log" | grep -q 'ctype direct-tcpip' ||
			die 'config-forward did not open direct-tcpip on the target'
		tail -n "+$target_start" "$FIXTURE_DIR/target.log" | grep -q 'connected to 127.0.0.1 port 22222' ||
			die 'config-forward did not connect to the target port'
		target_start=$(($(wc -l <"$FIXTURE_DIR/target.log") + 1))
		if ! run_product_jump_case config-forward-duplicate; then
			cat "$FIXTURE_DIR/product-config-forward-duplicate.log" >&2 || true
			die 'config-forward-duplicate Java fixture failed'
		fi
		cat "$FIXTURE_DIR/product-config-forward-duplicate.log"
		grep -Fxq 'PRODUCT_DOCKER mode=config-forward-duplicate outcome=config-forward-duplicate-ipv6-stop cleanup=pass commits=0 peer=real-sshd platform=host-jni' \
			"$FIXTURE_DIR/product-config-forward-duplicate.log" || die 'duplicate/IPv6 forward result missing'
		[ "$(tail -n "+$target_start" "$FIXTURE_DIR/target.log" | grep -c 'connected to 127.0.0.1 port 22222')" -ge 2 ] ||
			die 'config-forward-duplicate did not open both surviving local forwards'
		target_start=$(($(wc -l <"$FIXTURE_DIR/target.log") + 1))
		if ! run_product_jump_case config-forward-failures; then
			cat "$FIXTURE_DIR/product-config-forward-failures.log" >&2 || true
			die 'config-forward-failures Java fixture failed'
		fi
		cat "$FIXTURE_DIR/product-config-forward-failures.log"
		grep -Fxq 'PRODUCT_DOCKER mode=config-forward-failures outcome=config-forward-denied-unreachable-stop cleanup=pass commits=0 peer=real-sshd platform=host-jni' \
			"$FIXTURE_DIR/product-config-forward-failures.log" || die 'denied/unreachable forward result missing'
		tail -n "+$target_start" "$FIXTURE_DIR/target.log" | grep -q 'but the request was denied' ||
			die 'target sshd did not refuse the out-of-policy forward'
		tail -n "+$target_start" "$FIXTURE_DIR/target.log" | grep -qE 'connect_to 127.0.0.1 port 22228.*failed|connect failed' ||
			die 'target sshd did not report the unreachable destination'
		target_start=$(($(wc -l <"$FIXTURE_DIR/target.log") + 1))
		if ! run_product_jump_case config-remote-forward; then
			cat "$FIXTURE_DIR/product-config-remote-forward.log" >&2 || true
			die 'config-remote-forward Java fixture failed'
		fi
		cat "$FIXTURE_DIR/product-config-remote-forward.log"
		grep -Fxq 'PRODUCT_DOCKER mode=config-remote-forward outcome=config-remote-forward-banner-failure-stop cleanup=pass commits=0 peer=real-sshd platform=host-jni' \
			"$FIXTURE_DIR/product-config-remote-forward.log" || die 'config-driven RemoteForward result missing'
		tail -n "+$target_start" "$FIXTURE_DIR/target.log" | grep -q 'tcpip-forward listen 127.0.0.1 port 15086' ||
			die 'target sshd did not receive the tcpip-forward request'
		if [ "$mode" = --product-open ]; then
			jump_start=$(($(wc -l <"$FIXTURE_DIR/jump.log") + 1))
			other_start=$(($(wc -l <"$FIXTURE_DIR/other.log") + 1))
			target_start=$(($(wc -l <"$FIXTURE_DIR/target.log") + 1))
			if ! run_product_jump_case multi-jump; then
				cat "$FIXTURE_DIR/product-multi-jump.log" >&2 || true
				die 'multi-jump Java fixture failed'
			fi
			grep -Fxq 'PRODUCT_DOCKER mode=multi-jump outcome=multi-jump-target-pty-command cleanup=pass commits=0 peer=real-sshd platform=host-jni' \
				"$FIXTURE_DIR/product-multi-jump.log" || die 'multi-hop target PTY result missing'
			cat "$FIXTURE_DIR/product-multi-jump.log"
			tail -n "+$jump_start" "$FIXTURE_DIR/jump.log" | grep -q 'Accepted password for ctosjump' ||
				die 'multi-hop jump password was not accepted'
			tail -n "+$jump_start" "$FIXTURE_DIR/jump.log" | grep -q 'ctype direct-tcpip' ||
				die 'multi-hop jump did not open direct-tcpip'
			tail -n "+$other_start" "$FIXTURE_DIR/other.log" | grep -q 'Accepted password for ctosother' ||
				die 'multi-hop other password was not accepted'
			tail -n "+$other_start" "$FIXTURE_DIR/other.log" | grep -q 'ctype direct-tcpip' ||
				die 'multi-hop other did not open direct-tcpip'
			tail -n "+$target_start" "$FIXTURE_DIR/target.log" | grep -q 'Accepted password for ctostarget' ||
				die 'multi-hop target password was not accepted'
			tail -n "+$target_start" "$FIXTURE_DIR/target.log" | grep -q 'Starting session: shell on ' ||
				die 'multi-hop target PTY shell was not observed'
			jump_start=$(($(wc -l <"$FIXTURE_DIR/jump.log") + 1))
			other_start=$(($(wc -l <"$FIXTURE_DIR/other.log") + 1))
			target_start=$(($(wc -l <"$FIXTURE_DIR/target.log") + 1))
			if ! run_product_jump_case multi-jump-middle-trust; then
				cat "$FIXTURE_DIR/product-multi-jump-middle-trust.log" >&2 || true
				die 'multi-jump-middle-trust Java fixture failed'
			fi
			grep -Fxq 'PRODUCT_DOCKER mode=multi-jump-middle-trust outcome=multi-jump-middle-trust-saved-reconnect-target-pty cleanup=pass commits=0 peer=real-sshd platform=host-jni' \
				"$FIXTURE_DIR/product-multi-jump-middle-trust.log" || die 'middle-hop trust reconnect result missing'
			cat "$FIXTURE_DIR/product-multi-jump-middle-trust.log"
			tail -n "+$jump_start" "$FIXTURE_DIR/jump.log" | grep -q 'Accepted password for ctosjump' ||
				die 'middle-hop trust jump password was not accepted'
			tail -n "+$other_start" "$FIXTURE_DIR/other.log" | grep -q 'Accepted password for ctosother' ||
				die 'middle-hop trust other password was not accepted'
			tail -n "+$other_start" "$FIXTURE_DIR/other.log" | grep -q 'ctype direct-tcpip' ||
				die 'middle-hop trust other did not open direct-tcpip'
			tail -n "+$target_start" "$FIXTURE_DIR/target.log" | grep -q 'Accepted password for ctostarget' ||
				die 'middle-hop trust target password was not accepted'
			tail -n "+$target_start" "$FIXTURE_DIR/target.log" | grep -q 'Starting session: shell on ' ||
				die 'middle-hop trust target PTY shell was not observed'
			jump_start=$(($(wc -l <"$FIXTURE_DIR/jump.log") + 1))
			other_start=$(($(wc -l <"$FIXTURE_DIR/other.log") + 1))
			target_start=$(($(wc -l <"$FIXTURE_DIR/target.log") + 1))
			if ! run_product_jump_case multi-jump-middle-changed; then
				cat "$FIXTURE_DIR/product-multi-jump-middle-changed.log" >&2 || true
				die 'multi-jump-middle-changed Java fixture failed'
			fi
			grep -Fxq 'PRODUCT_DOCKER mode=multi-jump-middle-changed outcome=multi-jump-middle-changed-saved-reconnect-target-pty cleanup=pass commits=0 peer=real-sshd platform=host-jni' \
				"$FIXTURE_DIR/product-multi-jump-middle-changed.log" || die 'middle-hop changed trust reconnect result missing'
			cat "$FIXTURE_DIR/product-multi-jump-middle-changed.log"
			tail -n "+$jump_start" "$FIXTURE_DIR/jump.log" | grep -q 'Accepted password for ctosjump' ||
				die 'middle-hop changed jump password was not accepted'
			tail -n "+$other_start" "$FIXTURE_DIR/other.log" | grep -q 'Accepted password for ctosother' ||
				die 'middle-hop changed other password was not accepted'
			tail -n "+$other_start" "$FIXTURE_DIR/other.log" | grep -q 'ctype direct-tcpip' ||
				die 'middle-hop changed other did not open direct-tcpip'
			tail -n "+$target_start" "$FIXTURE_DIR/target.log" | grep -q 'Accepted password for ctostarget' ||
				die 'middle-hop changed target password was not accepted'
			tail -n "+$target_start" "$FIXTURE_DIR/target.log" | grep -q 'Starting session: shell on ' ||
				die 'middle-hop changed target PTY shell was not observed'
			jump_start=$(($(wc -l <"$FIXTURE_DIR/jump.log") + 1))
			other_start=$(($(wc -l <"$FIXTURE_DIR/other.log") + 1))
			target_start=$(($(wc -l <"$FIXTURE_DIR/target.log") + 1))
			if ! run_product_jump_case multi-jump-middle-cancel; then
				cat "$FIXTURE_DIR/product-multi-jump-middle-cancel.log" >&2 || true
				die 'multi-jump-middle-cancel Java fixture failed'
			fi
			grep -Fxq 'PRODUCT_DOCKER mode=multi-jump-middle-cancel outcome=multi-jump-middle-cancel-cleared cleanup=pass commits=0 peer=real-sshd platform=host-jni' \
				"$FIXTURE_DIR/product-multi-jump-middle-cancel.log" || die 'middle-hop cancellation result missing'
			cat "$FIXTURE_DIR/product-multi-jump-middle-cancel.log"
			tail -n "+$jump_start" "$FIXTURE_DIR/jump.log" | grep -q 'Accepted password for ctosjump' ||
				die 'middle-hop cancellation jump password was not accepted'
			if tail -n "+$other_start" "$FIXTURE_DIR/other.log" | grep -q 'Accepted password for ctosother'; then
				die 'cancelled middle hop still authenticated'
			fi
			if tail -n "+$target_start" "$FIXTURE_DIR/target.log" | grep -q 'Accepted password for ctostarget'; then
				die 'cancelled middle hop still reached the target'
			fi
			check_target_cancel
			jump_start=$(($(wc -l <"$FIXTURE_DIR/jump.log") + 1))
			other_start=$(($(wc -l <"$FIXTURE_DIR/other.log") + 1))
			target_start=$(($(wc -l <"$FIXTURE_DIR/target.log") + 1))
			if ! run_product_jump_case multi-jump-middle-kbi; then
				cat "$FIXTURE_DIR/product-multi-jump-middle-kbi.log" >&2 || true
				die 'multi-jump-middle-kbi Java fixture failed'
			fi
			grep -Fxq 'PRODUCT_DOCKER mode=multi-jump-middle-kbi outcome=multi-jump-middle-kbi-target-pty-command cleanup=pass commits=0 peer=real-sshd platform=host-jni' \
				"$FIXTURE_DIR/product-multi-jump-middle-kbi.log" || die 'middle-hop KBI result missing'
			cat "$FIXTURE_DIR/product-multi-jump-middle-kbi.log"
			tail -n "+$jump_start" "$FIXTURE_DIR/jump.log" | grep -q 'Accepted password for ctosjump' ||
				die 'middle-hop KBI jump password was not accepted'
			tail -n "+$other_start" "$FIXTURE_DIR/other.log" | grep -q 'Accepted keyboard-interactive/pam for ctosotherkbi' ||
				die 'middle-hop KBI other authentication was not accepted'
			tail -n "+$other_start" "$FIXTURE_DIR/other.log" | grep -q 'ctype direct-tcpip' ||
				die 'middle-hop KBI other did not open direct-tcpip'
			tail -n "+$target_start" "$FIXTURE_DIR/target.log" | grep -q 'Accepted password for ctostarget' ||
				die 'middle-hop KBI target password was not accepted'
			tail -n "+$target_start" "$FIXTURE_DIR/target.log" | grep -q 'Starting session: shell on ' ||
				die 'middle-hop KBI target PTY shell was not observed'
			jump_start=$(($(wc -l <"$FIXTURE_DIR/jump.log") + 1))
			other_start=$(($(wc -l <"$FIXTURE_DIR/other.log") + 1))
			target_start=$(($(wc -l <"$FIXTURE_DIR/target.log") + 1))
			if ! run_product_jump_case multi-jump-middle-kbi-multi; then
				cat "$FIXTURE_DIR/product-multi-jump-middle-kbi-multi.log" >&2 || true
				die 'multi-jump-middle-kbi-multi Java fixture failed'
			fi
			grep -Fxq 'PRODUCT_DOCKER mode=multi-jump-middle-kbi-multi outcome=multi-jump-middle-kbi-multi-round-target-pty-command cleanup=pass commits=0 peer=real-sshd platform=host-jni' \
				"$FIXTURE_DIR/product-multi-jump-middle-kbi-multi.log" || die 'middle-hop multi-round KBI result missing'
			cat "$FIXTURE_DIR/product-multi-jump-middle-kbi-multi.log"
			tail -n "+$jump_start" "$FIXTURE_DIR/jump.log" | grep -q 'Accepted password for ctosjump' ||
				die 'middle-hop multi-round KBI jump password was not accepted'
			tail -n "+$other_start" "$FIXTURE_DIR/other.log" | grep -q 'Accepted keyboard-interactive/pam for ctosothermultikbi' ||
				die 'middle-hop multi-round KBI other authentication was not accepted'
			tail -n "+$other_start" "$FIXTURE_DIR/other.log" | grep -q 'ctype direct-tcpip' ||
				die 'middle-hop multi-round KBI other did not open direct-tcpip'
			tail -n "+$target_start" "$FIXTURE_DIR/target.log" | grep -q 'Accepted password for ctostarget' ||
				die 'middle-hop multi-round KBI target password was not accepted'
			tail -n "+$target_start" "$FIXTURE_DIR/target.log" | grep -q 'Starting session: shell on ' ||
				die 'middle-hop multi-round KBI target PTY shell was not observed'
			jump_start=$(($(wc -l <"$FIXTURE_DIR/jump.log") + 1))
			other_start=$(($(wc -l <"$FIXTURE_DIR/other.log") + 1))
			target_start=$(($(wc -l <"$FIXTURE_DIR/target.log") + 1))
			if ! run_product_jump_case multi-jump-middle-kbi-partial; then
				cat "$FIXTURE_DIR/product-multi-jump-middle-kbi-partial.log" >&2 || true
				die 'multi-jump-middle-kbi-partial Java fixture failed'
			fi
			grep -Fxq 'PRODUCT_DOCKER mode=multi-jump-middle-kbi-partial outcome=multi-jump-middle-kbi-partial-failed-closed cleanup=pass commits=0 peer=real-sshd platform=host-jni' \
				"$FIXTURE_DIR/product-multi-jump-middle-kbi-partial.log" || die 'middle-hop KBI PARTIAL result missing'
			cat "$FIXTURE_DIR/product-multi-jump-middle-kbi-partial.log"
			tail -n "+$other_start" "$FIXTURE_DIR/other.log" |
				grep -q 'userauth-request for user ctosotherpartial service ssh-connection method keyboard-interactive' ||
				die 'middle-hop KBI PARTIAL did not reach a keyboard request'
			if tail -n "+$other_start" "$FIXTURE_DIR/other.log" |
				grep -q 'Accepted keyboard-interactive/pam for ctosotherpartial'; then
				die 'middle-hop KBI PARTIAL was accepted as a full authentication'
			fi
			if tail -n "+$target_start" "$FIXTURE_DIR/target.log" |
				grep -Eq 'Connection from|userauth-request|Accepted '; then
				die 'middle-hop KBI PARTIAL reached the target server'
			fi
			jump_start=$(($(wc -l <"$FIXTURE_DIR/jump.log") + 1))
			other_start=$(($(wc -l <"$FIXTURE_DIR/other.log") + 1))
			target_start=$(($(wc -l <"$FIXTURE_DIR/target.log") + 1))
			if ! run_product_jump_case multi-jump-middle-kbi-cancel; then
				cat "$FIXTURE_DIR/product-multi-jump-middle-kbi-cancel.log" >&2 || true
				die 'multi-jump-middle-kbi-cancel Java fixture failed'
			fi
			grep -Fxq 'PRODUCT_DOCKER mode=multi-jump-middle-kbi-cancel outcome=multi-jump-middle-kbi-cancelled cleanup=pass commits=0 peer=real-sshd platform=host-jni' \
				"$FIXTURE_DIR/product-multi-jump-middle-kbi-cancel.log" || die 'middle-hop KBI cancellation result missing'
			cat "$FIXTURE_DIR/product-multi-jump-middle-kbi-cancel.log"
			tail -n "+$other_start" "$FIXTURE_DIR/other.log" |
				grep -q 'userauth-request for user ctosotherkbi service ssh-connection method keyboard-interactive' ||
				die 'middle-hop KBI cancellation did not reach a keyboard request'
			if tail -n "+$other_start" "$FIXTURE_DIR/other.log" |
				grep -q 'Accepted keyboard-interactive/pam for ctosotherkbi'; then
				die 'cancelled middle-hop KBI was accepted'
			fi
			if tail -n "+$target_start" "$FIXTURE_DIR/target.log" |
				grep -Eq 'Connection from|userauth-request|Accepted '; then
				die 'cancelled middle-hop KBI reached the target server'
			fi
			jump_start=$(($(wc -l <"$FIXTURE_DIR/jump.log") + 1))
			other_start=$(($(wc -l <"$FIXTURE_DIR/other.log") + 1))
			target_start=$(($(wc -l <"$FIXTURE_DIR/target.log") + 1))
			if ! run_product_jump_case multi-jump-middle-kbi-wrong; then
				cat "$FIXTURE_DIR/product-multi-jump-middle-kbi-wrong.log" >&2 || true
				die 'multi-jump-middle-kbi-wrong Java fixture failed'
			fi
			grep -Fxq 'PRODUCT_DOCKER mode=multi-jump-middle-kbi-wrong outcome=multi-jump-middle-kbi-wrong-rejected cleanup=pass commits=0 peer=real-sshd platform=host-jni' \
				"$FIXTURE_DIR/product-multi-jump-middle-kbi-wrong.log" || die 'middle-hop KBI wrong-answer result missing'
			cat "$FIXTURE_DIR/product-multi-jump-middle-kbi-wrong.log"
			if tail -n "+$other_start" "$FIXTURE_DIR/other.log" |
				grep -q 'Accepted keyboard-interactive/pam for ctosotherkbi'; then
				die 'wrong middle-hop KBI answer was accepted'
			fi
			if tail -n "+$target_start" "$FIXTURE_DIR/target.log" |
				grep -Eq 'Connection from|userauth-request|Accepted '; then
				die 'wrong middle-hop KBI answer reached the target server'
			fi
			jump_start=$(($(wc -l <"$FIXTURE_DIR/jump.log") + 1))
			other_start=$(($(wc -l <"$FIXTURE_DIR/other.log") + 1))
			target_start=$(($(wc -l <"$FIXTURE_DIR/target.log") + 1))
			if ! run_product_jump_case multi-jump-middle-kbi-timeout; then
				cat "$FIXTURE_DIR/product-multi-jump-middle-kbi-timeout.log" >&2 || true
				die 'multi-jump-middle-kbi-timeout Java fixture failed'
			fi
			grep -Fxq 'PRODUCT_DOCKER mode=multi-jump-middle-kbi-timeout outcome=multi-jump-middle-kbi-deadline-expired cleanup=pass commits=0 peer=real-sshd platform=host-jni' \
				"$FIXTURE_DIR/product-multi-jump-middle-kbi-timeout.log" || die 'middle-hop KBI timeout result missing'
			cat "$FIXTURE_DIR/product-multi-jump-middle-kbi-timeout.log"
			if tail -n "+$other_start" "$FIXTURE_DIR/other.log" |
				grep -q 'Accepted keyboard-interactive/pam for ctosotherkbi'; then
				die 'timed-out middle-hop KBI was accepted'
			fi
			if tail -n "+$target_start" "$FIXTURE_DIR/target.log" |
				grep -Eq 'Connection from|userauth-request|Accepted '; then
				die 'timed-out middle-hop KBI reached the target server'
			fi
			jump_start=$(($(wc -l <"$FIXTURE_DIR/jump.log") + 1))
			other_start=$(($(wc -l <"$FIXTURE_DIR/other.log") + 1))
			target_start=$(($(wc -l <"$FIXTURE_DIR/target.log") + 1))
			if ! run_product_jump_case multi-jump-middle-key; then
				cat "$FIXTURE_DIR/product-multi-jump-middle-key.log" >&2 || true
				die 'multi-jump-middle-key Java fixture failed'
			fi
			grep -Fxq 'PRODUCT_DOCKER mode=multi-jump-middle-key outcome=multi-jump-middle-key-target-pty-command cleanup=pass commits=0 peer=real-sshd platform=host-jni' \
				"$FIXTURE_DIR/product-multi-jump-middle-key.log" || die 'middle-hop private-key result missing'
			cat "$FIXTURE_DIR/product-multi-jump-middle-key.log"
			tail -n "+$jump_start" "$FIXTURE_DIR/jump.log" | grep -q 'Accepted password for ctosjump' ||
				die 'middle-hop private-key jump password was not accepted'
			tail -n "+$other_start" "$FIXTURE_DIR/other.log" | grep -q 'Accepted publickey for ctosother' ||
				die 'middle-hop private-key other authentication was not accepted'
			tail -n "+$other_start" "$FIXTURE_DIR/other.log" | grep -q 'ctype direct-tcpip' ||
				die 'middle-hop private-key other did not open direct-tcpip'
			tail -n "+$target_start" "$FIXTURE_DIR/target.log" | grep -q 'Accepted password for ctostarget' ||
				die 'middle-hop private-key target password was not accepted'
			tail -n "+$target_start" "$FIXTURE_DIR/target.log" | grep -q 'Starting session: shell on ' ||
				die 'middle-hop private-key target PTY shell was not observed'
			jump_start=$(($(wc -l <"$FIXTURE_DIR/jump.log") + 1))
			other_start=$(($(wc -l <"$FIXTURE_DIR/other.log") + 1))
			target_start=$(($(wc -l <"$FIXTURE_DIR/target.log") + 1))
			if ! run_product_jump_case multi-jump-middle-encrypted-key; then
				cat "$FIXTURE_DIR/product-multi-jump-middle-encrypted-key.log" >&2 || true
				die 'multi-jump-middle-encrypted-key Java fixture failed'
			fi
			grep -Fxq 'PRODUCT_DOCKER mode=multi-jump-middle-encrypted-key outcome=multi-jump-middle-encrypted-key-target-pty-command cleanup=pass commits=0 peer=real-sshd platform=host-jni' \
				"$FIXTURE_DIR/product-multi-jump-middle-encrypted-key.log" || die 'middle-hop encrypted private-key result missing'
			cat "$FIXTURE_DIR/product-multi-jump-middle-encrypted-key.log"
			tail -n "+$other_start" "$FIXTURE_DIR/other.log" | grep -q 'Accepted publickey for ctosother' ||
				die 'middle-hop encrypted private-key other authentication was not accepted'
			tail -n "+$other_start" "$FIXTURE_DIR/other.log" | grep -q 'ctype direct-tcpip' ||
				die 'middle-hop encrypted private-key other did not open direct-tcpip'
			tail -n "+$target_start" "$FIXTURE_DIR/target.log" | grep -q 'Accepted password for ctostarget' ||
				die 'middle-hop encrypted private-key target password was not accepted'
			tail -n "+$target_start" "$FIXTURE_DIR/target.log" | grep -q 'Starting session: shell on ' ||
				die 'middle-hop encrypted private-key target PTY shell was not observed'
			jump_start=$(($(wc -l <"$FIXTURE_DIR/jump.log") + 1))
			other_start=$(($(wc -l <"$FIXTURE_DIR/other.log") + 1))
			target_start=$(($(wc -l <"$FIXTURE_DIR/target.log") + 1))
			if ! run_product_jump_case multi-jump-middle-saved-passphrase; then
				cat "$FIXTURE_DIR/product-multi-jump-middle-saved-passphrase.log" >&2 || true
				die 'multi-jump-middle-saved-passphrase Java fixture failed'
			fi
			grep -Fxq 'PRODUCT_DOCKER mode=multi-jump-middle-saved-passphrase outcome=multi-jump-middle-saved-passphrase-target-pty-command cleanup=pass commits=0 peer=real-sshd platform=host-jni' \
				"$FIXTURE_DIR/product-multi-jump-middle-saved-passphrase.log" || die 'middle-hop saved-passphrase result missing'
			cat "$FIXTURE_DIR/product-multi-jump-middle-saved-passphrase.log"
			tail -n "+$other_start" "$FIXTURE_DIR/other.log" | grep -q 'Accepted publickey for ctosother' ||
				die 'middle-hop saved-passphrase other authentication was not accepted'
			tail -n "+$other_start" "$FIXTURE_DIR/other.log" | grep -q 'ctype direct-tcpip' ||
				die 'middle-hop saved-passphrase other did not open direct-tcpip'
			tail -n "+$target_start" "$FIXTURE_DIR/target.log" | grep -q 'Accepted password for ctostarget' ||
				die 'middle-hop saved-passphrase target password was not accepted'
			tail -n "+$target_start" "$FIXTURE_DIR/target.log" | grep -q 'Starting session: shell on ' ||
				die 'middle-hop saved-passphrase target PTY shell was not observed'
			jump_start=$(($(wc -l <"$FIXTURE_DIR/jump.log") + 1))
			other_start=$(($(wc -l <"$FIXTURE_DIR/other.log") + 1))
			target_start=$(($(wc -l <"$FIXTURE_DIR/target.log") + 1))
			if ! run_product_jump_case multi-jump-middle-key-prompt; then
				cat "$FIXTURE_DIR/product-multi-jump-middle-key-prompt.log" >&2 || true
				die 'multi-jump-middle-key-prompt Java fixture failed'
			fi
			grep -Fxq 'PRODUCT_DOCKER mode=multi-jump-middle-key-prompt outcome=multi-jump-middle-key-prompt-target-pty-command cleanup=pass commits=0 peer=real-sshd platform=host-jni' \
				"$FIXTURE_DIR/product-multi-jump-middle-key-prompt.log" || die 'middle-hop prompted key phrase result missing'
			cat "$FIXTURE_DIR/product-multi-jump-middle-key-prompt.log"
			tail -n "+$other_start" "$FIXTURE_DIR/other.log" | grep -q 'Accepted publickey for ctosother' ||
				die 'middle-hop prompted key phrase other authentication was not accepted'
			tail -n "+$other_start" "$FIXTURE_DIR/other.log" | grep -q 'ctype direct-tcpip' ||
				die 'middle-hop prompted key phrase other did not open direct-tcpip'
			tail -n "+$target_start" "$FIXTURE_DIR/target.log" | grep -q 'Accepted password for ctostarget' ||
				die 'middle-hop prompted key phrase target password was not accepted'
			tail -n "+$target_start" "$FIXTURE_DIR/target.log" | grep -q 'Starting session: shell on ' ||
				die 'middle-hop prompted key phrase target PTY shell was not observed'
			jump_start=$(($(wc -l <"$FIXTURE_DIR/jump.log") + 1))
			target_start=$(($(wc -l <"$FIXTURE_DIR/target.log") + 1))
			if ! run_product_jump_case jump-first-trust; then
				cat "$FIXTURE_DIR/product-jump-first-trust.log" >&2 || true
				die 'jump-first-trust Java fixture failed'
			fi
			cat "$FIXTURE_DIR/product-jump-first-trust.log"
			grep -Fxq 'PRODUCT_DOCKER mode=jump-first-trust outcome=jump-first-trust-reconnect-target-pty cleanup=pass commits=0 peer=real-sshd platform=host-jni' \
				"$FIXTURE_DIR/product-jump-first-trust.log" || die 'per-hop first-trust reconnect result missing'
			cat "$FIXTURE_DIR/product-jump-first-trust.log"
			jump_start=$(($(wc -l <"$FIXTURE_DIR/jump.log") + 1))
			target_start=$(($(wc -l <"$FIXTURE_DIR/target.log") + 1))
			if ! run_product_jump_case jump-target-first-trust; then
				cat "$FIXTURE_DIR/product-jump-target-first-trust.log" >&2 || true
				die 'jump-target-first-trust Java fixture failed'
			fi
			grep -Fxq 'PRODUCT_DOCKER mode=jump-target-first-trust outcome=jump-target-first-trust-saved-reconnect-target-pty cleanup=pass commits=0 peer=real-sshd platform=host-jni' \
				"$FIXTURE_DIR/product-jump-target-first-trust.log" || die 'target first-trust reconnect result missing'
			cat "$FIXTURE_DIR/product-jump-target-first-trust.log"
			tail -n "+$jump_start" "$FIXTURE_DIR/jump.log" | grep -q 'Accepted password for ctosjump' ||
				die 'target first-trust jump password was not accepted'
			tail -n "+$target_start" "$FIXTURE_DIR/target.log" | grep -q 'Accepted password for ctostarget' ||
				die 'target first-trust reconnect target password was not accepted'
			jump_start=$(($(wc -l <"$FIXTURE_DIR/jump.log") + 1))
			target_start=$(($(wc -l <"$FIXTURE_DIR/target.log") + 1))
			if ! run_product_jump_case jump-save-password; then
				cat "$FIXTURE_DIR/product-jump-save-password.log" >&2 || true
				die 'jump-save-password Java fixture failed'
			fi
			grep -Fxq 'PRODUCT_DOCKER mode=jump-save-password outcome=jump-save-password-reconnect-target-pty cleanup=pass commits=0 peer=real-sshd platform=host-jni' \
				"$FIXTURE_DIR/product-jump-save-password.log" || die 'saved jump-password reconnect result missing'
			cat "$FIXTURE_DIR/product-jump-save-password.log"
			tail -n "+$jump_start" "$FIXTURE_DIR/jump.log" | grep -q 'Accepted password for ctosjump' ||
				die 'saved jump-password jump authentication was not accepted'
			tail -n "+$target_start" "$FIXTURE_DIR/target.log" | grep -q 'Accepted password for ctostarget' ||
				die 'saved jump-password target authentication was not accepted'
			jump_start=$(($(wc -l <"$FIXTURE_DIR/jump.log") + 1))
			target_start=$(($(wc -l <"$FIXTURE_DIR/target.log") + 1))
			if ! run_product_jump_case jump-save-passphrase; then
				cat "$FIXTURE_DIR/product-jump-save-passphrase.log" >&2 || true
				die 'jump-save-passphrase Java fixture failed'
			fi
			grep -Fxq 'PRODUCT_DOCKER mode=jump-save-passphrase outcome=jump-save-passphrase-reconnect-target-pty cleanup=pass commits=0 peer=real-sshd platform=host-jni' \
				"$FIXTURE_DIR/product-jump-save-passphrase.log" || die 'saved jump-passphrase reconnect result missing'
			cat "$FIXTURE_DIR/product-jump-save-passphrase.log"
			tail -n "+$jump_start" "$FIXTURE_DIR/jump.log" | grep -q 'Accepted publickey for ctosjump' ||
				die 'saved jump-passphrase jump authentication was not accepted'
			tail -n "+$target_start" "$FIXTURE_DIR/target.log" | grep -q 'Accepted password for ctostarget' ||
				die 'saved jump-passphrase target authentication was not accepted'
			jump_start=$(($(wc -l <"$FIXTURE_DIR/jump.log") + 1))
			target_start=$(($(wc -l <"$FIXTURE_DIR/target.log") + 1))
			if ! run_product_jump_case jump-transient-password; then
				cat "$FIXTURE_DIR/product-jump-transient-password.log" >&2 || true
				die 'jump-transient-password Java fixture failed'
			fi
			grep -Fxq 'PRODUCT_DOCKER mode=jump-transient-password outcome=jump-transient-password-target-pty-command cleanup=pass commits=0 peer=real-sshd platform=host-jni' \
				"$FIXTURE_DIR/product-jump-transient-password.log" || die 'per-hop transient password result missing'
			cat "$FIXTURE_DIR/product-jump-transient-password.log"
			tail -n "+$jump_start" "$FIXTURE_DIR/jump.log" | grep -q 'Accepted password for ctosjump' ||
				die 'per-hop transient jump password was not accepted'
			tail -n "+$target_start" "$FIXTURE_DIR/target.log" | grep -q 'Accepted password for ctostarget' ||
				die 'per-hop transient target password was not accepted'
			jump_start=$(($(wc -l <"$FIXTURE_DIR/jump.log") + 1))
			target_start=$(($(wc -l <"$FIXTURE_DIR/target.log") + 1))
			if ! run_product_jump_case jump-private-key; then
				cat "$FIXTURE_DIR/product-jump-private-key.log" >&2 || true
				die 'jump-private-key Java fixture failed'
			fi
			grep -Fxq 'PRODUCT_DOCKER mode=jump-private-key outcome=jump-private-key-target-pty-command cleanup=pass commits=0 peer=real-sshd platform=host-jni' \
				"$FIXTURE_DIR/product-jump-private-key.log" || die 'per-hop private-key result missing'
			cat "$FIXTURE_DIR/product-jump-private-key.log"
			tail -n "+$jump_start" "$FIXTURE_DIR/jump.log" | grep -q 'Accepted publickey for ctosjump' ||
				die 'per-hop private-key jump authentication was not accepted'
			tail -n "+$target_start" "$FIXTURE_DIR/target.log" | grep -q 'Accepted password for ctostarget' ||
				die 'per-hop private-key target password was not accepted'
			jump_start=$(($(wc -l <"$FIXTURE_DIR/jump.log") + 1))
			target_start=$(($(wc -l <"$FIXTURE_DIR/target.log") + 1))
			if ! run_product_jump_case jump-kbi; then
				cat "$FIXTURE_DIR/product-jump-kbi.log" >&2 || true
				die 'jump-kbi Java fixture failed'
			fi
			grep -Fxq 'PRODUCT_DOCKER mode=jump-kbi outcome=jump-kbi-target-pty-command cleanup=pass commits=0 peer=real-sshd platform=host-jni' \
				"$FIXTURE_DIR/product-jump-kbi.log" || die 'per-hop KBI result missing'
			cat "$FIXTURE_DIR/product-jump-kbi.log"
			tail -n "+$jump_start" "$FIXTURE_DIR/jump.log" | grep -q 'Accepted keyboard-interactive/pam for ctosjump' ||
				die 'per-hop KBI jump authentication was not accepted'
			tail -n "+$target_start" "$FIXTURE_DIR/target.log" | grep -q 'Accepted password for ctostarget' ||
				die 'per-hop KBI target password was not accepted'
			jump_start=$(($(wc -l <"$FIXTURE_DIR/jump.log") + 1))
			target_start=$(($(wc -l <"$FIXTURE_DIR/target.log") + 1))
			if ! run_product_jump_case jump-kbi-cancel; then
				cat "$FIXTURE_DIR/product-jump-kbi-cancel.log" >&2 || true
				die 'jump-kbi-cancel Java fixture failed'
			fi
			grep -Fxq 'PRODUCT_DOCKER mode=jump-kbi-cancel outcome=jump-kbi-cancelled cleanup=pass commits=0 peer=real-sshd platform=host-jni' \
				"$FIXTURE_DIR/product-jump-kbi-cancel.log" || die 'per-hop KBI cancellation result missing'
			cat "$FIXTURE_DIR/product-jump-kbi-cancel.log"
			tail -n "+$jump_start" "$FIXTURE_DIR/jump.log" |
				grep -q 'userauth-request for user ctosjump service ssh-connection method keyboard-interactive' ||
				die 'per-hop KBI cancellation did not reach a keyboard request'
			if tail -n "+$target_start" "$FIXTURE_DIR/target.log" |
				grep -Eq 'Connection from|userauth-request|Accepted '; then
				die 'cancelled jump KBI reached the target server'
			fi
			jump_start=$(($(wc -l <"$FIXTURE_DIR/jump.log") + 1))
			target_start=$(($(wc -l <"$FIXTURE_DIR/target.log") + 1))
			if ! run_product_jump_case jump-kbi-multi; then
				cat "$FIXTURE_DIR/product-jump-kbi-multi.log" >&2 || true
				die 'jump-kbi-multi Java fixture failed'
			fi
			grep -Fxq 'PRODUCT_DOCKER mode=jump-kbi-multi outcome=jump-kbi-multi-round-target-pty-command cleanup=pass commits=0 peer=real-sshd platform=host-jni' \
				"$FIXTURE_DIR/product-jump-kbi-multi.log" || die 'multi-round KBI result missing'
			cat "$FIXTURE_DIR/product-jump-kbi-multi.log"
			tail -n "+$jump_start" "$FIXTURE_DIR/jump.log" | grep -q 'Accepted keyboard-interactive/pam for ctosmulti' ||
				die 'multi-round KBI jump authentication was not accepted'
			tail -n "+$target_start" "$FIXTURE_DIR/target.log" | grep -q 'Accepted password for ctostarget' ||
				die 'multi-round KBI target password was not accepted'
			jump_start=$(($(wc -l <"$FIXTURE_DIR/jump.log") + 1))
			target_start=$(($(wc -l <"$FIXTURE_DIR/target.log") + 1))
			if ! run_product_jump_case jump-kbi-partial; then
				cat "$FIXTURE_DIR/product-jump-kbi-partial.log" >&2 || true
				die 'jump-kbi-partial Java fixture failed'
			fi
			grep -Fxq 'PRODUCT_DOCKER mode=jump-kbi-partial outcome=jump-kbi-partial-failed-closed cleanup=pass commits=0 peer=real-sshd platform=host-jni' \
				"$FIXTURE_DIR/product-jump-kbi-partial.log" || die 'KBI PARTIAL result missing'
			cat "$FIXTURE_DIR/product-jump-kbi-partial.log"
			tail -n "+$jump_start" "$FIXTURE_DIR/jump.log" |
				grep -q 'userauth-request for user ctospartial service ssh-connection method keyboard-interactive' ||
				die 'KBI PARTIAL did not reach a keyboard request'
			if tail -n "+$jump_start" "$FIXTURE_DIR/jump.log" |
				grep -q 'Accepted keyboard-interactive/pam for ctospartial'; then
				die 'KBI PARTIAL was accepted as a full authentication'
			fi
			if tail -n "+$target_start" "$FIXTURE_DIR/target.log" |
				grep -Eq 'Connection from|userauth-request|Accepted '; then
				die 'KBI PARTIAL reached the target server'
			fi
			jump_start=$(($(wc -l <"$FIXTURE_DIR/jump.log") + 1))
			target_start=$(($(wc -l <"$FIXTURE_DIR/target.log") + 1))
			if ! run_product_jump_case jump-kbi-wrong; then
				cat "$FIXTURE_DIR/product-jump-kbi-wrong.log" >&2 || true
				die 'jump-kbi-wrong Java fixture failed'
			fi
			grep -Fxq 'PRODUCT_DOCKER mode=jump-kbi-wrong outcome=jump-kbi-wrong-rejected cleanup=pass commits=0 peer=real-sshd platform=host-jni' \
				"$FIXTURE_DIR/product-jump-kbi-wrong.log" || die 'wrong KBI answer result missing'
			cat "$FIXTURE_DIR/product-jump-kbi-wrong.log"
			if tail -n "+$jump_start" "$FIXTURE_DIR/jump.log" |
				grep -q 'Accepted keyboard-interactive/pam for ctosjump'; then
				die 'wrong KBI answer was accepted'
			fi
			if tail -n "+$target_start" "$FIXTURE_DIR/target.log" |
				grep -Eq 'Connection from|userauth-request|Accepted '; then
				die 'wrong KBI answer reached the target server'
			fi
			jump_start=$(($(wc -l <"$FIXTURE_DIR/jump.log") + 1))
			target_start=$(($(wc -l <"$FIXTURE_DIR/target.log") + 1))
			if ! run_product_jump_case jump-kbi-timeout; then
				cat "$FIXTURE_DIR/product-jump-kbi-timeout.log" >&2 || true
				die 'jump-kbi-timeout Java fixture failed'
			fi
			grep -Fxq 'PRODUCT_DOCKER mode=jump-kbi-timeout outcome=jump-kbi-deadline-expired cleanup=pass commits=0 peer=real-sshd platform=host-jni' \
				"$FIXTURE_DIR/product-jump-kbi-timeout.log" || die 'KBI timeout result missing'
			cat "$FIXTURE_DIR/product-jump-kbi-timeout.log"
			if tail -n "+$jump_start" "$FIXTURE_DIR/jump.log" |
				grep -q 'Accepted keyboard-interactive/pam for ctosjump'; then
				die 'timed-out KBI was accepted'
			fi
			if tail -n "+$target_start" "$FIXTURE_DIR/target.log" |
				grep -Eq 'Connection from|userauth-request|Accepted '; then
				die 'timed-out KBI reached the target server'
			fi
			jump_start=$(($(wc -l <"$FIXTURE_DIR/jump.log") + 1))
			target_start=$(($(wc -l <"$FIXTURE_DIR/target.log") + 1))
			if ! run_product_jump_case jump-password-target-kbi; then
				cat "$FIXTURE_DIR/product-jump-password-target-kbi.log" >&2 || true
				die 'jump-password-target-kbi Java fixture failed'
			fi
			grep -Fxq 'PRODUCT_DOCKER mode=jump-password-target-kbi outcome=jump-password-target-kbi-target-pty-command cleanup=pass commits=0 peer=real-sshd platform=host-jni' \
				"$FIXTURE_DIR/product-jump-password-target-kbi.log" || die 'target-hop KBI result missing'
			cat "$FIXTURE_DIR/product-jump-password-target-kbi.log"
			tail -n "+$jump_start" "$FIXTURE_DIR/jump.log" | grep -q 'Accepted password for ctosjump' ||
				die 'target-hop KBI jump password was not accepted'
			tail -n "+$target_start" "$FIXTURE_DIR/target.log" | grep -q 'Accepted keyboard-interactive/pam for ctoskbiuser' ||
				die 'target-hop KBI target authentication was not accepted'
			tail -n "+$target_start" "$FIXTURE_DIR/target.log" | grep -q 'Starting session: shell on ' ||
				die 'target-hop KBI target PTY shell was not observed'
			jump_start=$(($(wc -l <"$FIXTURE_DIR/jump.log") + 1))
			target_start=$(($(wc -l <"$FIXTURE_DIR/target.log") + 1))
			if ! run_product_jump_case jump-password-target-kbi-multi; then
				cat "$FIXTURE_DIR/product-jump-password-target-kbi-multi.log" >&2 || true
				die 'jump-password-target-kbi-multi Java fixture failed'
			fi
			grep -Fxq 'PRODUCT_DOCKER mode=jump-password-target-kbi-multi outcome=jump-password-target-kbi-multi-round-target-pty-command cleanup=pass commits=0 peer=real-sshd platform=host-jni' \
				"$FIXTURE_DIR/product-jump-password-target-kbi-multi.log" || die 'target-hop multi-round KBI result missing'
			cat "$FIXTURE_DIR/product-jump-password-target-kbi-multi.log"
			tail -n "+$jump_start" "$FIXTURE_DIR/jump.log" | grep -q 'Accepted password for ctosjump' ||
				die 'target-hop multi-round KBI jump password was not accepted'
			tail -n "+$target_start" "$FIXTURE_DIR/target.log" | grep -q 'Accepted keyboard-interactive/pam for ctoskbimulti' ||
				die 'target-hop multi-round KBI target authentication was not accepted'
			tail -n "+$target_start" "$FIXTURE_DIR/target.log" | grep -q 'Starting session: shell on ' ||
				die 'target-hop multi-round KBI target PTY shell was not observed'
			jump_start=$(($(wc -l <"$FIXTURE_DIR/jump.log") + 1))
			target_start=$(($(wc -l <"$FIXTURE_DIR/target.log") + 1))
			if ! run_product_jump_case jump-password-target-kbi-partial; then
				cat "$FIXTURE_DIR/product-jump-password-target-kbi-partial.log" >&2 || true
				die 'jump-password-target-kbi-partial Java fixture failed'
			fi
			grep -Fxq 'PRODUCT_DOCKER mode=jump-password-target-kbi-partial outcome=jump-password-target-kbi-partial-failed-closed cleanup=pass commits=0 peer=real-sshd platform=host-jni' \
				"$FIXTURE_DIR/product-jump-password-target-kbi-partial.log" || die 'target-hop KBI PARTIAL result missing'
			cat "$FIXTURE_DIR/product-jump-password-target-kbi-partial.log"
			tail -n "+$target_start" "$FIXTURE_DIR/target.log" |
				grep -q 'userauth-request for user ctoskbipartial service ssh-connection method keyboard-interactive' ||
				die 'target-hop KBI PARTIAL did not reach a keyboard request'
			if tail -n "+$target_start" "$FIXTURE_DIR/target.log" |
				grep -q 'Accepted keyboard-interactive/pam for ctoskbipartial'; then
				die 'target-hop KBI PARTIAL was accepted as a full authentication'
			fi
			if tail -n "+$target_start" "$FIXTURE_DIR/target.log" | grep -q 'Starting session'; then
				die 'target-hop KBI PARTIAL started a session'
			fi
			jump_start=$(($(wc -l <"$FIXTURE_DIR/jump.log") + 1))
			target_start=$(($(wc -l <"$FIXTURE_DIR/target.log") + 1))
			if ! run_product_jump_case jump-password-target-kbi-cancel; then
				cat "$FIXTURE_DIR/product-jump-password-target-kbi-cancel.log" >&2 || true
				die 'jump-password-target-kbi-cancel Java fixture failed'
			fi
			grep -Fxq 'PRODUCT_DOCKER mode=jump-password-target-kbi-cancel outcome=jump-password-target-kbi-cancelled cleanup=pass commits=0 peer=real-sshd platform=host-jni' \
				"$FIXTURE_DIR/product-jump-password-target-kbi-cancel.log" || die 'target-hop KBI cancellation result missing'
			cat "$FIXTURE_DIR/product-jump-password-target-kbi-cancel.log"
			tail -n "+$target_start" "$FIXTURE_DIR/target.log" |
				grep -q 'userauth-request for user ctoskbiuser service ssh-connection method keyboard-interactive' ||
				die 'target-hop KBI cancellation did not reach a keyboard request'
			if tail -n "+$target_start" "$FIXTURE_DIR/target.log" | grep -q 'Accepted keyboard-interactive/pam for ctoskbiuser'; then
				die 'cancelled target-hop KBI was accepted'
			fi
			if tail -n "+$target_start" "$FIXTURE_DIR/target.log" | grep -q 'Starting session'; then
				die 'cancelled target-hop KBI started a session'
			fi
			jump_start=$(($(wc -l <"$FIXTURE_DIR/jump.log") + 1))
			target_start=$(($(wc -l <"$FIXTURE_DIR/target.log") + 1))
			if ! run_product_jump_case jump-password-target-key; then
				cat "$FIXTURE_DIR/product-jump-password-target-key.log" >&2 || true
				die 'jump-password-target-key Java fixture failed'
			fi
			grep -Fxq 'PRODUCT_DOCKER mode=jump-password-target-key outcome=jump-password-target-key-target-pty-command cleanup=pass commits=0 peer=real-sshd platform=host-jni' \
				"$FIXTURE_DIR/product-jump-password-target-key.log" || die 'target-hop private-key result missing'
			cat "$FIXTURE_DIR/product-jump-password-target-key.log"
			tail -n "+$jump_start" "$FIXTURE_DIR/jump.log" | grep -q 'Accepted password for ctosjump' ||
				die 'target-hop private-key jump password was not accepted'
			tail -n "+$target_start" "$FIXTURE_DIR/target.log" | grep -q 'Accepted publickey for ctostarget' ||
				die 'target-hop private-key target authentication was not accepted'
			tail -n "+$target_start" "$FIXTURE_DIR/target.log" | grep -q 'Starting session: shell on ' ||
				die 'target-hop private-key target PTY shell was not observed'
			jump_start=$(($(wc -l <"$FIXTURE_DIR/jump.log") + 1))
			target_start=$(($(wc -l <"$FIXTURE_DIR/target.log") + 1))
			if ! run_product_jump_case jump-password-target-encrypted-key; then
				cat "$FIXTURE_DIR/product-jump-password-target-encrypted-key.log" >&2 || true
				die 'jump-password-target-encrypted-key Java fixture failed'
			fi
			grep -Fxq 'PRODUCT_DOCKER mode=jump-password-target-encrypted-key outcome=jump-password-target-encrypted-key-target-pty-command cleanup=pass commits=0 peer=real-sshd platform=host-jni' \
				"$FIXTURE_DIR/product-jump-password-target-encrypted-key.log" || die 'target-hop encrypted private-key result missing'
			cat "$FIXTURE_DIR/product-jump-password-target-encrypted-key.log"
			tail -n "+$jump_start" "$FIXTURE_DIR/jump.log" | grep -q 'Accepted password for ctosjump' ||
				die 'target-hop encrypted private-key jump password was not accepted'
			tail -n "+$target_start" "$FIXTURE_DIR/target.log" | grep -q 'Accepted publickey for ctostarget' ||
				die 'target-hop encrypted private-key target authentication was not accepted'
			tail -n "+$target_start" "$FIXTURE_DIR/target.log" | grep -q 'Starting session: shell on ' ||
				die 'target-hop encrypted private-key target PTY shell was not observed'
			jump_start=$(($(wc -l <"$FIXTURE_DIR/jump.log") + 1))
			target_start=$(($(wc -l <"$FIXTURE_DIR/target.log") + 1))
			if ! run_product_jump_case jump-password-target-key-prompt; then
				cat "$FIXTURE_DIR/product-jump-password-target-key-prompt.log" >&2 || true
				die 'jump-password-target-key-prompt Java fixture failed'
			fi
			grep -Fxq 'PRODUCT_DOCKER mode=jump-password-target-key-prompt outcome=jump-password-target-key-prompt-target-pty-command cleanup=pass commits=0 peer=real-sshd platform=host-jni' \
				"$FIXTURE_DIR/product-jump-password-target-key-prompt.log" || die 'prompted target key phrase result missing'
			cat "$FIXTURE_DIR/product-jump-password-target-key-prompt.log"
			tail -n "+$jump_start" "$FIXTURE_DIR/jump.log" | grep -q 'Accepted password for ctosjump' ||
				die 'prompted target key phrase jump password was not accepted'
			tail -n "+$target_start" "$FIXTURE_DIR/target.log" | grep -q 'Accepted publickey for ctostarget' ||
				die 'prompted target key phrase target authentication was not accepted'
			tail -n "+$target_start" "$FIXTURE_DIR/target.log" | grep -q 'Starting session: shell on ' ||
				die 'prompted target key phrase target PTY shell was not observed'
			jump_start=$(($(wc -l <"$FIXTURE_DIR/jump.log") + 1))
			target_start=$(($(wc -l <"$FIXTURE_DIR/target.log") + 1))
			run_product_jump_case jump
			grep -Fxq 'PRODUCT_DOCKER mode=jump outcome=jump-target-pty-command cleanup=pass commits=0 peer=real-sshd platform=host-jni' \
				"$FIXTURE_DIR/product-jump.log" || die 'single-jump target PTY result missing'
			tail -n "+$jump_start" "$FIXTURE_DIR/jump.log" | grep -q 'Accepted password for ctosjump' ||
				die 'single-jump password was not accepted'
			tail -n "+$jump_start" "$FIXTURE_DIR/jump.log" | grep -q 'ctype direct-tcpip' ||
				die 'single-jump did not open direct-tcpip'
			tail -n "+$target_start" "$FIXTURE_DIR/target.log" | grep -q 'Accepted password for ctostarget' ||
				die 'single-jump target password was not accepted'
			tail -n "+$target_start" "$FIXTURE_DIR/target.log" | grep -q 'Starting session: shell on ' ||
				die 'single-jump target PTY shell was not observed'
			jump_start=$(($(wc -l <"$FIXTURE_DIR/jump.log") + 1))
			target_start=$(($(wc -l <"$FIXTURE_DIR/target.log") + 1))
			run_product_jump_case jump-changed
			grep -Fxq 'PRODUCT_DOCKER mode=jump-changed outcome=changed-target-first-trust-saved-reconnect cleanup=pass commits=0 peer=real-sshd platform=host-jni' \
				"$FIXTURE_DIR/product-jump-changed.log" || die 'changed target save/reconnect result missing'
			tail -n "+$jump_start" "$FIXTURE_DIR/jump.log" | grep -q 'Accepted password for ctosjump' ||
				die 'changed target case did not authenticate the jump'
			tail -n "+$jump_start" "$FIXTURE_DIR/jump.log" | grep -q 'ctype direct-tcpip' ||
				die 'changed target case did not open direct-tcpip'
			tail -n "+$target_start" "$FIXTURE_DIR/target.log" | grep -q 'Accepted password for ctostarget' ||
				die 'changed target reconnect did not authenticate the target'
			tail -n "+$target_start" "$FIXTURE_DIR/target.log" | grep -q 'Starting session: shell on ' ||
				die 'changed target reconnect did not start a shell'
			jump_start=$(($(wc -l <"$FIXTURE_DIR/jump.log") + 1))
			target_start=$(($(wc -l <"$FIXTURE_DIR/target.log") + 1))
			run_product_jump_case jump-unknown
			grep -Fxq 'PRODUCT_DOCKER mode=jump-unknown outcome=unknown-before-target-auth cleanup=pass commits=0 peer=real-sshd platform=host-jni' \
				"$FIXTURE_DIR/product-jump-unknown.log" || die 'unknown target rejection result missing'
			tail -n "+$jump_start" "$FIXTURE_DIR/jump.log" | grep -q 'Accepted password for ctosjump' ||
				die 'unknown target case did not authenticate the jump'
			tail -n "+$jump_start" "$FIXTURE_DIR/jump.log" | grep -q 'ctype direct-tcpip' ||
				die 'unknown target case did not open direct-tcpip'
			tail -n "+$target_start" "$FIXTURE_DIR/target.log" | grep -q 'Remote protocol version' ||
				die 'unknown target case did not reach the target SSH server'
			if tail -n "+$target_start" "$FIXTURE_DIR/target.log" | grep -Eq 'userauth-request|Accepted |Starting session'; then
				die 'unknown target case reached target authentication or a session'
			fi
			jump_start=$(($(wc -l <"$FIXTURE_DIR/jump.log") + 1))
			target_start=$(($(wc -l <"$FIXTURE_DIR/target.log") + 1))
			run_product_jump_case jump-unknown-root
			grep -Fxq 'PRODUCT_DOCKER mode=jump-unknown-root outcome=unknown-jump-before-auth cleanup=pass commits=0 peer=real-sshd platform=host-jni' \
				"$FIXTURE_DIR/product-jump-unknown-root.log" || die 'unknown jump rejection result missing'
			tail -n "+$jump_start" "$FIXTURE_DIR/jump.log" | grep -q 'Remote protocol version' ||
				die 'unknown jump case did not reach the jump SSH server'
			if tail -n "+$jump_start" "$FIXTURE_DIR/jump.log" | grep -Eq 'userauth-request|Accepted |ctype direct-tcpip'; then
				die 'unknown jump case reached jump authentication or opened a forward'
			fi
			if tail -n "+$target_start" "$FIXTURE_DIR/target.log" | grep -Eq 'Connection from|Remote protocol version|userauth-request|Accepted |Starting session'; then
				die 'unknown jump case reached the target SSH server'
			fi
			jump_start=$(($(wc -l <"$FIXTURE_DIR/jump.log") + 1))
			target_start=$(($(wc -l <"$FIXTURE_DIR/target.log") + 1))
			run_product_jump_case jump-cancel
			grep -Fxq 'PRODUCT_DOCKER mode=jump-cancel outcome=target-prompt-cancelled cleanup=pass commits=0 peer=real-sshd platform=host-jni' \
				"$FIXTURE_DIR/product-jump-cancel.log" || die 'target prompt cancellation result missing'
			tail -n "+$jump_start" "$FIXTURE_DIR/jump.log" | grep -q 'Accepted password for ctosjump' ||
				die 'target prompt cancellation did not authenticate the jump'
			tail -n "+$jump_start" "$FIXTURE_DIR/jump.log" | grep -q 'ctype direct-tcpip' ||
				die 'target prompt cancellation did not open direct-tcpip'
			tail -n "+$target_start" "$FIXTURE_DIR/target.log" | grep -q 'userauth-request for user ctostarget service ssh-connection method none' ||
				die 'target prompt cancellation did not reach authentication discovery'
			if tail -n "+$target_start" "$FIXTURE_DIR/target.log" | grep -Eq 'userauth-request.*method password|Accepted password|Starting session'; then
				die 'cancelled target received a password request or opened a session'
			fi
			if grep -Eqi 'WARNING in native method|WARNING.*JNI|FATAL ERROR in native method|JNI DETECTED ERROR' \
				"$FIXTURE_DIR/product-jump.log" \
				"$FIXTURE_DIR/product-jump-changed.log" "$FIXTURE_DIR/product-jump-unknown.log" "$FIXTURE_DIR/product-jump-unknown-root.log" \
				"$FIXTURE_DIR/product-jump-cancel.log"; then
				die 'JVM JNI checks reported a warning or error'
			fi
			cat "$FIXTURE_DIR/product-jump.log" \
				"$FIXTURE_DIR/product-jump-changed.log" "$FIXTURE_DIR/product-jump-unknown.log" "$FIXTURE_DIR/product-jump-unknown-root.log" \
				"$FIXTURE_DIR/product-jump-cancel.log"
		fi
		if grep -Eqi 'WARNING in native method|WARNING.*JNI|FATAL ERROR in native method|JNI DETECTED ERROR' \
			"$FIXTURE_DIR/product-direct.log" "$FIXTURE_DIR/product-direct-none.log"; then
			die 'JVM JNI checks reported a warning or error'
		fi
		if [ "$mode" = --product-java ]; then
			if grep -Eqi 'WARNING in native method|WARNING.*JNI|FATAL ERROR in native method|JNI DETECTED ERROR' \
				"$FIXTURE_DIR/product-gate.log"; then die 'JVM JNI checks reported a warning or error'; fi
			cat "$FIXTURE_DIR/product-gate.log"
			printf 'FIXTURE product-jump-gate=no-network\n'
		else
			printf 'FIXTURE product-jump=two-saved-confirmations target-pty=pass changed-unknown-cancel=no-target-password multi=no-network\n'
		fi
		cat "$FIXTURE_DIR/product-direct.log" "$FIXTURE_DIR/product-direct-none.log"
		if [ "$mode" = --product-java ]; then
			printf 'FIXTURE product-direct=password-authenticated target-command=pass first-trust-save=pass jump-gate=no-network proxyjump-none=direct\n'
		else
			printf 'FIXTURE product-direct=password-authenticated target-command=pass first-trust-save=pass proxyjump-none=direct\n'
		fi
	fi
	if [ "$mode" = --product-open ]; then
		printf 'FIXTURE checks=pass network=none temporary-account=container-only\n'
	else
		printf 'FIXTURE gate=pass network=none temporary-account=container-only\n'
	fi
}

main "$@"
