# SSH Session Policy

Consolidated server-alive, RequestTTY and early channel-output contracts. Shared invariants are in [ssh-guide.md](./ssh-guide.md).

## 目录

- [Server alive](#server-alive)
- [RequestTTY](#requesttty)
- [Early channel output](#early-channel-output)

## Server alive

### 1. Scope / Trigger

`ServerAliveInterval` and `ServerAliveCountMax` are consumed from the actual selected
OpenSSH config for password, private-key and standalone keyboard-interactive connections.
They extend the protected direct plan and the existing established SSH owner; they do
not implement TCPKeepAlive, ProxyJump, forwarding, automatic authentication discovery,
or a promise that Android will run while its UID is frozen. Device evidence is separate.

### 2. Signatures

```text
ctos_ssh_native_client_configure_server_alive(client, uint interval_seconds, uint count_max) -> 0 | -1
SshNativeSession.configureServerAlive(int interval, int countMax) -> void
CSCPv4 / CSPPv4 -> effective interval and count, alongside existing direct-plan fields
```

The setter is owner-bound, once per authenticated pre-shell session. It does not release
credentials or start a socket. JNI exposes only nonnegative signed-int values; native also
rejects values greater than `INT_MAX`.

### 3. Contracts

The pinned Options parser owns Host/Include precedence, time units and defaults: interval
0, count 3. The v4 direct/profile header preserves v3's KBI and chain flags and inserts
two big-endian u32 values, interval seconds then count, before connect timeout. v1–v3
decode to 0/3; v4 rejects negative signed values, truncated or trailing frames. The
configured direct plan comes from the original current vault/config binding and is compared
across preparation passes. A new connection reevaluates config; no per-session policy is
persisted in reconnect hints. Manual and effective interval-zero connections send no probe.

After actual authentication SUCCESS and before shell promotion, the Java owner configures
the same native session when interval is nonzero. The normal bounded shell pump sends an
encrypted `keepalive@openssh.com` global request with want-reply set after the configured
interval without server input. Incoming socket data restarts the interval. Each matching
REQUEST_SUCCESS or REQUEST_FAILURE consumes one pending reply and clears the consecutive
unanswered count. A success payload is bounded and discarded; failure must have no payload.
If the next interval expires when the unanswered count already equals countMax, terminate
with `ETIMEDOUT`; countMax 0 therefore times out at the first idle interval. The current
public established-session failure path reports `SSH_SESSION_STEP`. A configured policy
cannot bypass existing host/KEX/auth proof, cancellation, lock, Stop or close ownership.

No other client-originated reply-requiring global request currently exists. A reply without
an outstanding probe is a protocol error; future forwarding must introduce one ordered,
shared global-request confirmation queue and must not attribute unrelated replies to
keepalive. Requests and replies do not become terminal output or credential material.

### 4. Validation & Error Matrix

| Condition | Required behavior |
| --- | --- |
| Missing option, old v1–v3 plan, or interval 0 | No probe; count defaults to 3 when omitted. |
| Valid Host/Include options | Actual first effective values reach the original session. |
| Invalid syntax, negative/overflow config or wire | Reject without silently changing the value. |
| Snapshot changes the policy between protected passes | `VAULT_CHANGED`; do not connect with a mixed plan. |
| Setter before authentication, duplicate, wrong owner, or after shell | Refuse without granting authentication or another setter. |
| Matching success/failure reply | Consume one reply and reset missed count, retain session. |
| No reply beyond configured count | `ETIMEDOUT`, terminal failure and existing cleanup. |
| Unsolicited/malformed reply | `EPROTO`, terminal failure and existing cleanup. |
| Cancel/Stop/lock | Existing cancellation and cleanup take precedence; no later probe. |

### 5. Good / Base / Bad Cases

Good: actual config says interval 15/count 3; the selected session sends a genuine
encrypted request only after 15 seconds without server input and accepts a real reply.
Base: manual and old plans stay disabled and existing KBI/MFA policies remain unchanged.
Bad: merely accept and ignore the config option, use TCP keepalive as a substitute,
reconstruct config in Flutter, or classify any unsolicited reply as a successful probe.

### 6. Tests Required

Exercise real pinned config evaluation and direct/profile v4 encoding with defaults,
zero, bounds, bad syntax, Host/Include precedence, and old frame compatibility. Test
policy freezing/mismatch, password/key/KBI auth gates, owner/lifecycle and JNI mapping.
Run an encrypted synthetic peer through both global reply types, delayed replies,
unsolicited replies, input-based postponement, count boundaries and cancellation;
retain broader native/JVM/Flutter regressions. JNI-on-Android, actual application
integration and user/device behavior require their own current evidence.

### 7. Wrong vs Correct

Wrong: accept `ServerAliveInterval` in the config gate without making the established
session send and account for the actual protocol request.

Correct: bind the parsed value to the current owner, use the encrypted session pump,
match ordered replies and close through the existing lifecycle on timeout.

## RequestTTY

### Scope and boundary

The pinned OpenSSH parser owns the actual `RequestTTY` value and Host/Include
precedence. Its values are auto=0, no/false=1, yes/true=2 and force=3. Direct and
profile plans carry the existing field in CSCP/CSPP versions 1–4; reject all
other values without changing the wire format. Continue rejecting unconsumed
configuration, including ProxyJump, RemoteCommand, forwarding and HostKeyAlias.

The connector must freeze the exact effective value across every protected config
snapshot, for password, key and standalone keyboard-interactive paths. A changed
value fails the connection. Manual connections and values auto/yes/force retain
the established application PTY behavior; no/false opt out. Reconnection must
evaluate the current configuration, not reuse an old policy from a session hint.

### Ownership and protocol

After full authentication SUCCESS, the original Java owner can call
`SshNativeSession.configureNoPty()` once on the same native client before shell
promotion; JNI calls `ctos_ssh_native_client_configure_no_pty(client)`. The setter
requires live callback/authentication/selection proof, refuses duplicates and
later promotion, and must not release or acquire credentials. All other sessions
default to PTY. A setter error or cancellation prevents session promotion.

On session channel confirmation, no-PTY requests `shell` directly, with reply;
all other sessions request and confirm `pty-req` before `shell` as before. Real
shell SUCCESS still gates input and publishing buffered early output; rejection,
early close and cancellation preserve the existing bounded buffer and cleanup
rules. A valid resize on a running no-PTY channel succeeds as a no-op and sends
no window-change; invalid dimensions and non-running channels still fail. The
remote may not echo input, display a prompt, process control bytes as terminal
signals, or provide terminal dimensions without a PTY.

### Verification

Test pinned real-Options parsing, supported aliases, invalid values, Host/Include
first-value precedence and both plan kinds; strict legacy/new wire decoding and
snapshot mismatch; authenticated owner, error/cancel and KBI gate; and encrypted
synthetic peers for shell request order, success, rejection, early output, close,
ordinary bytes, EOF and no resize request. Preserve PTY and keepalive regressions.
Compilation, QEMU synthetic execution, Android JNI/device and real server behavior
are separate evidence; never label one as another.

## Early channel output

### 1. Scope / Trigger

An authenticated server can send session-channel output after channel open confirmation
while a PTY or shell request is still awaiting its reply. The client must handle this
ordering without treating output as proof that the requested shell started. This contract
does not change host-key, authentication, KEX, owner, lock, or cancellation authority.

### 2. Signatures

```text
ctos_ssh_native_client_shell_status(client, status) -> phase, buffered_bytes
ctos_ssh_native_client_shell_read(client, bytes, capacity, length) -> 0 | -1 / errno
```

The existing session owner and packet pump receive channel data. There is no new public
wire format, callback, credential source, or session capability.

### 3. Contracts

After the session channel is confirmed, normal data and supported stderr extended data
may be accepted during `PTY_PENDING`, `SHELL_PENDING`, and `RUNNING`. Apply the same
packet, window, and bounded buffer limits in each state and preserve arrival order.
Before the actual shell request succeeds, buffer bytes only: `shell_read` must fail
with `EACCES`, zero its returned length and caller buffer, and publish nothing to the
terminal. Do not treat PTY success or server data as shell success.

On real shell success, the owner may read the buffered bytes once, in order, using the
existing window-credit accounting. On request failure, peer channel close, or terminal
error before shell success, wipe and discard pending output. After a started shell closes,
the existing bounded drain remains available. Invalid packets, unsupported extended-data
types, window overrun, data after EOF, and existing proof or owner failures remain errors.

RFC 4254 sections 5.2 and 5.4 define channel flow control and channel requests/replies;
allowing this ordering is a compatibility interpretation of those rules, not a claim
that the RFC requires a server to send early output.

### 4. Validation & Error Matrix

| Condition | Required behavior |
| --- | --- |
| Data before PTY reply or shell reply | Bounded, ordered internal buffer; no terminal publication. |
| Read before actual shell success | `EACCES`, zero length and cleared output buffer. |
| Shell success after early data | Deliver exact buffered bytes once, in arrival order. |
| PTY/shell rejection or early channel close | Wipe and discard early bytes; no output publication. |
| Malformed, over-window, after-EOF or unsupported data | Fail through the existing protocol and lifecycle gates. |
| Cancel, lock, owner/proof failure | Preserve existing cancellation and cleanup precedence. |

### 5. Good / Base / Bad Cases

Good: stderr and stdout precede a real success; the terminal receives them only after it.
Base: a server sends data after shell success and the existing running/close drain works.
Bad: disconnect solely because data preceded the request reply, or publish it before
the shell actually succeeds.

### 6. Tests Required

Use an encrypted synthetic peer to send normal and extended data before both PTY and shell
replies. Cover success, explicit rejection, and peer close at both stages; prove pre-success
read denial and output clearing, exact ordered successful delivery, and discarded failure
buffers. Retain shell backpressure, malformed packets, existing authentication/proof,
session lifecycle and server-alive regression suites. Android/JNI and real servers need
separate evidence; a synthetic protocol pass is not a device acceptance result.

### 7. Wrong vs Correct

Wrong: infer shell readiness from data, or require the peer to delay channel data until
after a reply despite an open channel.

Correct: accept bounded channel data once the channel opens, independently require actual
shell success before publication, and clear unconfirmed output on every failure path.

