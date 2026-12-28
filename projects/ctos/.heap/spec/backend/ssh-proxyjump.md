# SSH ProxyJump Contracts

Layered contracts for declared hops, effective routes, native channels/relay/child, retained transports and callback-scoped checks. Shared invariants are in [ssh-guide.md](./ssh-guide.md).

## 目录

- [Declaration](#declaration)
- [Effective route](#effective-route)
- [Native channel](#native-channel)
- [Native byte relay](#native-byte-relay)
- [Native child ownership](#native-child-ownership)
- [Fixture candidate transfer](#fixture-candidate-transfer)
- [Retained native transport](#retained-native-transport)
- [Callback-scoped ancestor checks](#callback-scoped-ancestor-checks)

## Declaration

### 1. Scope / Trigger

Native effective-config inspection needs the explicitly declared `ProxyJump` components in source order. This internal getter is a declaration, not a route or permission to connect. Direct/profile evaluation accepts only the pinned parser's exact disabling `none` argument and continues to reject actual jump declarations.

### 2. Signatures

```c
struct ctos_ssh_config_jump_hop {
    char host[CTOS_SSH_CONFIG_NAME_BYTES + 1];
    char user[CTOS_SSH_CONFIG_NAME_BYTES + 1];
    unsigned int user_specified, port;
};
struct ctos_ssh_config_jump_declaration {
    unsigned int count;
    struct ctos_ssh_config_jump_hop hops[CTOS_SSH_CONFIG_JUMPS];
};
int ctos_ssh_config_eval_jump_declaration(struct ctos_ssh_config_eval *,
    struct ctos_ssh_config_jump_declaration *);
```

### 3. Contracts

Call only on a READY non-direct effective evaluator and on its owning PID/UID/thread. The caller owns the copied result. At most eight hops appear from first to last; host and optional user fit the existing 255-byte UTF-8 limit. `user_specified == 0` means no explicit user. Port 0 means omitted, distinct from explicitly supplied 22. No hop `Host` block, nested jump, default username/port, key, trust or transport is resolved here.

The pinned parser stores the final hop in `jump_host`/`jump_user`/`jump_port` and its prefix in `jump_extra`. Reparse prefixes using the same bounded parser and reverse the results. When a prefix consists only of `none`, use an equivalent URI because this spelling denotes a hostname inside a multi-hop list but denotes the disabling directive when parsed alone. OpenSSH represents the disabling directive with `jump_host="none"`, `jump_port=0`, and no `jump_user` before normalization; `user@none`, `none:22`, `ssh://none`, and `other,none` name actual hosts. Include's `%j` expansion retains the pinned readconf `option_clear_or_none` behavior; final `User` expansion and the defensive direct-plan gate must distinguish the actual host.

The direct keyword hook receives the exact raw argument supplied to the pinned `parse_jump`. It allows an active directive only when that raw argument equals `none`, ignoring case; it must not decide from tokenized or dequoted arguments. In particular `none # comment` is a real host according to the pinned parser. Independently retain the final `Options` `jump_configured` check, which refuses any real jump even if the keyword hook is bypassed. Continue checking every active directive, including Include, repeated entries and Match passes.

Use the existing parser trylock, original owner, deadline, cancellation, view validity and parser diagnostics. Validate liveness around processing and publication. Do not extend the deadline, access host files, environment, network or commands, or publish a partial result. Zero non-null output before validation and again on late invalidation. Preserve the parent evaluation and diagnostic state; wipe the temporary output arrays and owned prefix copies. The upstream parser's own intermediate allocations use its existing cleanup rules.

### 4. Validation & Error Matrix

| Condition | Required behavior |
| --- | --- |
| No jump or disabling `ProxyJump none` | Success, entire declaration zero |
| Host named `none` within an actual jump | Preserve as a hop, including prefix position |
| Missing user or port | Empty user with flag 0; port 0 |
| Null output, wrong mode, direct/profile plan | Reject; zero non-null output |
| Wrong owner, cancelled, expired, revoked or closed | Reject; zero non-null output |
| Parser lock busy, invalid component or allocation failure | Reject; zero non-null output; leave original owner usable |
| More than eight declared hops | Existing evaluator rejects; never truncate |

### 5. Good / Base / Bad Cases

Good: `none,bob@[2001:db8::1]:22,carol@none` yields three ordered declarations. Base: `ProxyJump none` yields zero declarations. Bad: treat `jump_host` alone as the complete route, infer a user's identity or port, or permit a connection from this getter.

### 6. Tests Required

Run the real pinned parser with side-effect wrappers. Assert single/multiple/eight hops, order, URI and IPv6 forms, omitted versus explicit user/port, the `none` ambiguities, and actual User/Include expansion. Assert zero output for null/NEW/wrong mode/owner/closed/cancelled/expired/revoked and parser-lock contention; the latter must leave the READY owner usable. Run the managed direct and profile rejection suite and the existing evaluator regression under ARM64/QEMU; distinguish compilation, QEMU execution, Android build, device execution and real network interop. Test cancellation during parsing explicitly if future code introduces callbacks or concurrent publication.

### 7. Wrong vs Correct

Wrong: switch off the direct gate because an ordered list exists. Correct: first add bounded per-hop effective configuration over the same protected snapshot, precedence/cycle handling, and separately authorized per-hop transport, trust, authentication and cleanup, then prove those through end-to-end tests before changing product behavior.

## Effective route

### 1. Scope / Trigger

The configuration inspector can resolve each declared or nested jump against the same protected CONFIG snapshot. A separate strict profile-route mode exports immutable per-hop connection metadata through native handles and JNI to Java. The product profile list evaluates and exposes the whole route, including ordered jump endpoints in each host row; the connect form collects one credential plan per jump and appends the target credential. The connector admits longer routes and reuses the per-hop role/child/relay loop. Its saved-password path accepts already-known host keys and a separately confirmed saved password for each hop. An optional `setJumpCredentials` plan supplies one exact credential per route entry: saved password, temporary password, selected private key/passphrase or keyboard-interactive. A transient jump password/key binds to its exact non-zero hop and endpoint target; a bound transient password reuses the selected-password wire and is accepted only for that exact role/selection. A transient password marked `save` is persisted for its exact parsed hop before the managed view opens, then the vault binding and route are re-read; it must not be saved after the view/session has become dependent on the old revision. An encrypted key retains its provided or resolved saved phrase only in the transient owner; if the plan supplies no phrase, the hop presents one KEY_PASSPHRASE prompt whose answer is installed only for the exact role/host/KEX, and the prompt cannot save because the managed view is already open. Per-hop NEW/CHANGED review and controlled trust writes are implemented. Real sshd evidence covers temporary password, vault-bound private key, PAM keyboard-interactive (single round, a genuine multi-round password-change exchange, cancellation, and a KBI-only PARTIAL that fails closed), a true three-server route (`jump,other,target`) and the product multi-hop route row. Nested guarded jump admission allows a parent with an upstream relay, nested wire-effect pairing allows a non-root parent, and only the newly connecting child promotes KEX. Target-hop NEW/CHANGED trust publication is supported only as a reviewed save-then-stop flow: NEW is persisted from the exact child candidate/review, CHANGED from the signed KEX authorization, and only a confirmed persistence returns a save result and stops before target authentication or shell. The new request must re-read the config/trust binding. Private-key/KBI credential saving, atomic ordering with ancestor revocation and cycle cleanup remain pending; reverse cleanup after two established hops and guarded child KBI have real-sshd evidence, but service-owner release and child multi-round/PARTIAL/cancel KBI are still open. Method selection respects the effective per-hop authentication order; do not silently skip a preferred offered method. Route metadata alone is not authority to open a socket or release a secret.

### 2. Signatures

```c
int ctos_ssh_config_eval_open_next_jump(struct ctos_ssh_config_eval *parent,
    struct ctos_ssh_config_eval **child);
int ctos_ssh_config_route_build(struct ctos_ssh_config_eval *root,
    struct ctos_ssh_config_route **route, struct ctos_ssh_config_error *error);
int ctos_ssh_config_route_count(const struct ctos_ssh_config_route *, unsigned int *);
int ctos_ssh_config_route_summary(const struct ctos_ssh_config_route *, unsigned int,
    struct ctos_ssh_config_summary *);
int ctos_ssh_config_route_options(const struct ctos_ssh_config_route *, unsigned int,
    const Options **);
int ctos_ssh_config_route_close(struct ctos_ssh_config_route *);
int ctos_ssh_config_route_destroy(struct ctos_ssh_config_route *);
```

`Options` is the internal pinned readconf type; the typed getter is declared only when its header is already included. A successful next-hop open with a null child means no jump. A route's indexes run from the first jump to the last, and exclude the final target.

`SshConnectionMaterial.profileRoute(manifest, root, alias, user, deadline, guard)` uses the same protected detached source and returns `SshConfigEvaluator.ProfileRoute`; its entries run from first jump through the final target. The handle also supports a live-view route. The Java route is copied immutable metadata; the factory must bind it to the exact current CONFIG source, vault revision/epoch, owner and per-hop native roles before effects.

### 3. Contracts

Only a READY ordinary effective evaluator or the explicitly selected strict profile-route evaluator may be a parent; existing direct and profile-direct evaluators still reject jumps. Child evaluators retain the original parent, PID/UID/thread, absolute deadline, cancellation and live-view or detached source. They borrow the same source metadata and CONFIG bytes; they neither copy the snapshot nor create new lifetime or IO budgets. The parent cannot close while a child or route owns it. A child that cannot be closed remains reachable and blocks its parent's close until retry succeeds. Destroy only after close. Cancelling the root invalidates all descendants; cancelling one child does not implicitly cancel its ancestors.

The root's opens, bytes and line counters include all descendant attempts, including failed ones; reopening a child never resets them. Each child inherits the remaining original maxima before parsing and returns actual consumption to the root before the attempt finishes. The source's lifetime and the owner's cancellation are checked during parsing and around publication.

The immediate upstream jump is evaluated first. Its explicit user and port override its own Host configuration only when present; target user, target fallback, target tag and target command are not inherited. An explicit preceding jump list is applied before the child's Host configuration, whereas an absent prefix leaves that Host's `ProxyJump` eligible. A bare `none` inside an explicit list denotes a host; represent this single-item prefix as `ssh://none` to avoid a silent downgrade to the pinned command-line parser's disabling `-J none` interpretation. This is an intentional fail-safe distinction from that literal upstream command-line spelling.

Before parsing a jump, model the pinned `-W` configuration context: the immediately following hop's effective hostname and port become the stdio-forward destination, and `RequestTTY no` and session type `none` override config. The pinned defaulting code then applies its `-W` defaults for clearing ordinary forwards and exit-on-forward-failure, subject to explicit config. These fields describe raw configuration only; no channel or transport is created. Other raw `Options` fields still require connection-specific validation and expansion.

Strict profile-route mode validates each hop's actual `-W` context and the final target under the existing supported connection-policy rules, permits the declared `ProxyJump` itself and rejects unsupported execution or forwarding options. It rejects a requested remote command, unsupported endpoint or an invalid member as a whole; there is no partial plan. Its bounded outer frame contains one current v5 `ProfilePlan` frame per entry. Java rejects earlier plan versions in a route, malformed framing and unrepresentable hosts rather than silently dropping authentication order, keepalive or other required policy.

An exact ancestor tuple of case-insensitive alias, explicit user and explicit port is rejected with `ELOOP`; unspecified and explicit values remain distinct. This is a conservative syntactic check and is not proof that differently spelled aliases or resolved endpoints are loop-free. More than eight total jumps, including nested declarations, is rejected with `E2BIG`. Do not infer real reachability or complete endpoint cycle detection from this configuration result.

`route_build` publishes no hop information until all nested evaluations succeed. On ordinary failure it cleans the children and returns a null route. If cleanup itself cannot finish, it returns failure and a non-null **cleanup-only** route, preserves the original error, and pins the root; getters reject this owner. Retry `route_close` until successful, then destroy it. An already successful route retains all child Options and pins the root until closed; borrowed Options pointers cannot outlive that route or be used after cancellation or source invalidation.

### 4. Validation & Error Matrix

| Condition | Required behavior |
| --- | --- |
| No jump / `ProxyJump none` | Completed route with zero jumps; root stays pinned until route close |
| Explicit multi-hop prefix and per-hop `ProxyJump` | Prefix wins; without it the child's configured jump is evaluated |
| Same alias with different explicit user or port | Do not reject solely for the repeated alias |
| Repeated ancestor tuple / ninth nested hop | Fail with `ELOOP` / `E2BIG`, no usable partial route |
| Original budget exhausted during any child | Fail the entire build; retain actual cumulative usage |
| Cancel, expiry, revoked source, wrong owner or unsupported directive | Fail without a usable route; do not reopen or extend the source lifetime |
| Cleanup fails on a child | Return a cleanup-only owner; keep all dependent parents alive for retry |
| Closed route, invalid index or null output | Reject and clear non-null getter output |

### 5. Good / Base / Bad Cases

Good: `ProxyJump alice@one:2201,two` uses `two`'s configured user and port, ignores `two`'s own jump in favor of `one`, then applies Alice and port 2201 to `one`. Base: a target without a jump returns an empty route. Bad: expose the first evaluated hop after a later nested hop fails, or reload the config with a fresh timeout or budget.

### 6. Tests Required

Exercise the pinned parser under ARM64/QEMU with side-effect observers. Check per-hop effective user, port, hostname, IPv6, URI, `none`, nested precedence, `-W` defaults, explicit overrides, eight-jump limit and exact tuple cycle; include the same alias at distinct explicit ports. Independently exhaust aggregate opens, bytes and lines, and prove retries cannot renew them. Test detached snapshot independence, cancellation, timeout, revocation, wrong owner, reentry, incomplete child cleanup, cleanup-only routes and root pinning, including a real 64 KiB memlock subprocess. Run the existing managed direct/profile rejection and native evaluator regressions. Android compilation, JNI runtime, device behavior and actual jump-server interop are separate evidence.

### 7. Wrong vs Correct

Wrong: consider a resolved Options object a connection grant or discard a cleanup owner when a later hop fails. Correct: retain the same protected owner, deny partial routes, finish retryable cleanup, and separately validate every transport, host trust, authentication and session effect. A multi-hop route row does not by itself authorize trust or credential effects. Target-hop NEW/CHANGED require the exact review/signed evidence and must stop after confirmed persistence; no authentication or shell may continue on the stale view.

## Native channel

### 1. Scope / Trigger

The internal native client can open one `direct-tcpip` channel after a jump host's own SSH authentication succeeds. It starts under the original lifetime; a separate primitive can retain an established descendant chain. Internal Java/JNI exposes begin and status, but no product connector or Flutter entry consumes them. Neither is a product ProxyJump connection or a general local/remote forwarding API.

### 2. Signatures

```c
int ctos_ssh_native_client_begin_jump(struct ctos_ssh_native_client *, ctos_ssh_role_token next_role);
int ctos_ssh_native_client_jump_status(const struct ctos_ssh_native_client *,
    struct ctos_ssh_native_jump_status *);
int ctos_ssh_native_client_jump_write(struct ctos_ssh_native_client *, const unsigned char *, size_t, size_t *);
int ctos_ssh_native_client_jump_read(struct ctos_ssh_native_client *, unsigned char *, size_t, size_t *);
int ctos_ssh_native_client_jump_eof(struct ctos_ssh_native_client *);
```

Status reports `OPENING`, `OPEN`, `CLOSED` or `REJECTED`, local/remote EOF and bounded buffered bytes. The destination comes from `next_role.host` and `.port`; the API does not take an arbitrary host or command.

### 3. Contracts

The current client must have the same owner thread/PID/UID, live original callback/view/deadline, completed host-key proof and actual `USERAUTH_SUCCESS`; rejected, partial, challenge and unstarted authentication grant no channel. Its role must be `JUMP`. The next live role must have the same owner PID/UID, connection ID, identity version, chain identity, connection binding and absolute deadline, with exactly the next hop index. In v1 the chain identity is the target identity, so the targets must still match. In v2 each role has the same explicit chain identity but its own credential target identity, allowing distinct accounts. Reject mixed v1/v2 roles even if the chain strings match. A common chain identity does not itself validate a route or grant access to any credential: the future connector must bind it to the frozen configuration and issue each target role through the native owner. Freeze full role metadata and recheck it together with the original authentication proof before stepping or publishing channel data. Closing or expiring either role, revoking the original view or cancelling the callback fences an unpromoted channel. `CLIENT` roles alone may start the final session shell; a `JUMP` role cannot start it.

Build a single client channel zero with the real pinned packet API: `direct-tcpip`, initial receive window 65536, max packet 32768, frozen next-role host and port, and synthetic origin `127.0.0.1:65535` matching the pinned client's unknown-origin convention. A real `CHANNEL_OPEN_CONFIRMATION` is required before reads or writes. An `OPEN_FAILURE` remains a rejection; it never triggers a direct connection. Do not create a PTY, shell request, local listener or endpoint socket in this API.

Channel traffic shares the existing nonblocking encrypted packet pump, bounded output and window accounting. Normal data is an opaque byte stream; `EXTENDED_DATA`, wrong recipients, out-of-window data, invalid window adjustment and data after EOF are protocol failures. Unknown channel requests are rejected if they request a reply. Backpressure returns zero accepted bytes without silently dropping data. Output buffers and returned lengths are cleared on failed reads, and terminal failure wipes pending jump bytes. Local EOF is one-shot; remote EOF and close can be drained using the same bounded rules. Existing owner and callback cleanup remain retryable.

Channel opening does not promote the jump: original authentication/view deadlines remain in force until the explicitly guarded [retained-transport promotion](ssh-proxyjump.md). The next role's existence and channel confirmation are not proof of that peer's host key or authentication. The caller must separately complete the next client's own KEX, trust and authentication.

The configuration limit of eight jumps excludes the final destination. Native bootstrap, KEX and callback tables and the Java role registry therefore allow at most nine simultaneous role positions, indexed 0 through 8. Their uniqueness, owner, deadline, nonce, connection and host-proof checks remain unchanged; a tenth role/index is refused. Role host validation currently remains the existing ASCII/253-byte policy, which is narrower than the raw configuration inspector and must be accounted for when integrating a route.

### 4. Validation & Error Matrix

| Condition | Required behavior |
| --- | --- |
| No authentication, `PARTIAL`, rejection, non-JUMP source | Reject before a channel packet or any credential retry |
| Wrong next hop, connection, identity version, chain identity, binding or deadline | Reject without opening a channel; leave the original authenticated owner usable. V1 additionally requires identical targets; v2 permits distinct per-hop targets |
| Next role closed, pre-promotion view revoked or cancellation during channel lifetime | Deny subsequent I/O and publication; clear pending output and retain cleanup owner |
| Peer rejects channel open | `REJECTED`; no downstream stream or direct fallback |
| Packet before confirmation, extended data, wrong recipient, invalid window, data after EOF | Fail the current native session without output publication |
| Channel window full / output queue full | Return zero accepted bytes; caller drives bounded steps and retries |
| Attempt shell operations on a jump channel | Reject and clear non-null output; never send PTY or shell requests |
| Eight jumps and final target | Nine distinct role/callback/KEX positions may coexist; preserve exact per-role binding |

### 5. Good / Base / Bad Cases

Good: a JUMP role authenticates, opens a channel to its exact live next role, and a separately verified next SSH client exchanges encrypted handshake bytes through it. Base: a rejected channel leaves no downstream authority. Bad: use a user-provided hostname as a generic forward destination, treat channel open as next-hop trust, or continue reading after the bound next role is revoked.

### 6. Tests Required

Use the actual pinned packet engine and an encrypted synthetic peer to cover SUCCESS-only admission for password, private key, KBI, password-PARTIAL-to-KBI and server `none` success, role type and exact next-role tuple, rejected and malformed opens, wrong owner, read clearing, window limits, ordered bytes, EOF/close, revocation/cancellation and retryable callback close. Cover nine simultaneous native/Java role positions and KEX/callback slots plus index 9 rejection. A two-layer socketpair fixture must verify independent host-key/KEX proof, target authentication and target PTY shell bytes over the jump channel; label its relay as test-owned. Re-run existing shell, auth and full native-client regressions under ARM64/QEMU, normal JVM tests, Android lint and APK build. Real JNI execution, physical devices and server interop require separate evidence.

### 7. Wrong vs Correct

Wrong: expose this primitive as a completed product ProxyJump feature or let a child keep using queued bytes after an upstream owner is cancelled. Correct: the [bounded byte relay](ssh-proxyjump.md), [child constructor](ssh-proxyjump.md) and retained promotion add native proofs and ownership; each product path also needs its own callback effects and whole-chain lifecycle, and background ownership remains separate.

## Native byte relay

### 1. Scope / Trigger

The native client's authenticated `direct-tcpip` channel can own a bounded relay to an already-connected local Unix stream. This relay alone is a transport primitive, not a child SSH connection, route orchestrator, trust/credential grant, background session or product ProxyJump feature. The separate [child constructor and internal JNI owner](ssh-proxyjump.md) create an exactly bound socketpair and provide recursive native checks; no product connector or Flutter caller uses the new entry points.

### 2. Signatures

```c
int ctos_ssh_native_jump_relay_open(struct ctos_ssh_native_client *, int fd,
    struct ctos_ssh_native_jump_relay **);
int ctos_ssh_native_jump_relay_pump(struct ctos_ssh_native_jump_relay *);
int ctos_ssh_native_jump_relay_close(struct ctos_ssh_native_jump_relay *);
int ctos_ssh_native_jump_relay_destroy(struct ctos_ssh_native_jump_relay *);
```

`fd` is a connected, `CLOEXEC`, nonblocking, read/write AF_UNIX stream. It is caller-owned on failure and relay-owned after a successful open. The relay never creates a listener, resolves a host or opens a remote socket. The downstream peer remains externally owned. `pump` does one bounded nonblocking transfer turn; the caller separately steps the authenticated parent SSH packet engine.

### 3. Contracts

Open only on the exact live, authenticated JUMP channel after `OPEN_CONFIRMATION`, while both roles and the original view, callback and deadline remain valid and neither end has ended. Reject the parent's own transport descriptor, including duplicates of the same socket. One relay may ever consume a jump channel: direct jump reads, writes and EOF remain blocked even after relay close. Parent close is blocked while a relay exists; close and destroy the relay first. Release is bound to its opening thread, PID and UID and remains possible after callback cancellation or view revocation.

Each direction retains at most 32768 bytes and respects the existing channel window, maximum packet and output limits. Zero-progress writes and nonblocking socket backpressure retain bytes in order. Local socket EOF sends one channel EOF after pending outgoing bytes. Remote EOF or channel close drains accepted incoming bytes before shutting down the socket write side. On remote close, an unsent buffered or already queued local message fails with `EPIPE`; otherwise the relay shuts down its socket read side so later peer writes fail. A terminal failure wipes both relay buffers, refuses later pumps and retains the owner for close. The owner gives up its descriptor on close; on Linux a reported close error still leaves a closed tombstone for destruction.

Recheck parent proof around relay transfers. Bytes already accepted into the kernel peer socket cannot be revoked by a later upstream failure; therefore do not wire an ordinary child client into the product using this relay alone. The separate child constructor checks native ancestor proofs and retains cleanup owners. Optional [retained promotion](ssh-proxyjump.md) checks the established descendant chain; Java callback effects, cancellation and background ownership still need end-to-end guards and lifecycle ownership. The syntactic route loop check is not actual endpoint-cycle detection.

### 4. Validation & Error Matrix

| Condition | Required behavior |
| --- | --- |
| No authentication or channel confirmation, wrong endpoint type or parent transport fd | Reject; leave fd and output owner untouched / null |
| Relay exists, wrong thread or repeated attachment | Preserve owners; reject close/pump, replacement and direct byte operations |
| Both socket and channel windows block | Retain bounded bytes and retry without loss or reordering |
| Peer EOF or remote EOF/close | Forward EOF only after pending data; fail unsent data on remote close |
| Role close, cancelled callback, or pre-promotion expired deadline/revoked view | Deny later pumps and clear relay-owned pending data; cleanup remains available |
| Parent close or callback release fails | Relay pins parent until relay close; existing callback release remains retryable |

### 5. Good / Base / Bad Cases

Good: an owner pumps a local stream through its role-bound channel and independently drives both packet engines. Base: backpressure accepts no more bytes until the receiver drains them. Bad: treat relay opening, buffered socket data or an adjacent role as proof that a child SSH host or credential is authorized.

### 6. Tests Required

Use actual encrypted synthetic SSH peers, the production relay and a test-owned downstream server forwarder. Exercise bounded traffic in both directions, channel and Unix-socket backpressure, pending-buffer cancellation, local and remote EOF, remote close with and without unsent data, descriptor rejection and ownership, wrong-thread attempts and callback-close retry. Separately test parent/next-role revocation and the [child constructor's](ssh-proxyjump.md) recursive proof and ownership. Run native client regression, Android build/lint and JVM checks; real JNI, Android execution, server interoperability and user experience are separate.

### 7. Wrong vs Correct

Wrong: use local relay success alone to claim ProxyJump support or let a child trust already queued bytes after an upstream cancellation. Correct: enable only routes for which the child and every ancestor share guarded proof, cancellation, owned cleanup and the established-session lifecycle.

## Native child ownership

### 1. Scope / Trigger

The internal native child constructor binds an authenticated JUMP channel, its local relay, and the immediately following SSH client. It begins under the original lifetime; the separate [retained-transport primitive](ssh-proxyjump.md) may later promote established jumps. The restricted single-jump product connector uses these Java/JNI APIs with an additional effect fence for saved-password delivery. Neither the constructor nor a sequential ancestor check alone makes callback-internal effects or asynchronous Java publication atomic with cancellation. Target-hop NEW/CHANGED are enabled only as a reviewed save-then-stop flow: confirmed persistence stops the chain and requires a fresh connection; no authentication or shell continues on the stale view. Intermediate jump-hop NEW/CHANGED remain fenced.

### 2. Signatures

```c
int ctos_ssh_native_client_open_jump_child(struct ctos_ssh_native_client *parent,
    const struct ctos_ssh_native_client_config *config,
    struct ctos_ssh_native_client **child,
    struct ctos_ssh_native_jump_relay **relay);
int ctos_ssh_callback_client_claim(ctos_ssh_callback_token, void *,
    ctos_ssh_role_token, const void *owner);
int ctos_ssh_callback_client_close(ctos_ssh_callback_token, void *, const void *owner);
```

The parent already owns an authenticated `direct-tcpip` channel bound to the exact next role. Child config requires `socket_fd == -1` and `owns_socket == 1`; the constructor creates its own nonblocking, close-on-exec Unix socketpair and supplies the corresponding ends to the child and relay. The ordinary native open accepts only hop zero; a nonzero hop must use the guarded constructor.

### 3. Contracts

All roles retain their original connection, identity, binding, deadline and owner. The child receives its own callback, view borrow and SSH proof; the callback must be live, belong to the exact child role, and be exclusively claimed by that client. A claimed callback can be closed only by its client, and a failed release retains the claim. The child cannot reuse any ancestor's exact borrow object. Native clients and live CONFIG evaluators also reserve each borrow exclusively across unrelated owners; its private claim and linear-pointer limits are specified in [view-borrow ownership](ssh-stop-ownership.md).

The child and every earlier relay/client remain linked until child close succeeds. Child KEX, host verification, selected credentials, authentication results, channel operations and output use native pre/post checks of the live ancestor chain. Before promotion each ancestor must retain its original authenticated role, KEX/session proof, callback and view. A successfully promoted ancestor instead keeps the exact retained transport and descendant proofs described in the retained-transport contract. Parent or relay invalidation fences later child use even when encrypted bytes are already queued on the child socket. Normal channel EOF and close are not themselves cancellation: while the proof and relay remain valid, previously accepted encrypted bytes may drain.

Constructor failure must be inspected through **both** output pointers. If child is returned, it is terminal and cleanup-only, and owns its callback, view and socket; if neither owner is returned those resources remain with the caller. A returned relay without a child is a cleanup tombstone. Do not retry a failed construction while discarding a returned owner. A child blocks relay close; a relay blocks parent close. Close children before their relays and ancestors, preserving every incomplete owner for retry on its opening thread/PID/UID.

Callback release, view release and descriptor close may complete on different attempts. On Linux/Android, mark an owned fd relinquished immediately when calling `close`, even if `close` reports an error; a subsequent retry must never close a reused descriptor number. Close and destroy validate the client's captured thread, PID and UID independently of whether its callback has already closed.

Pre/post checks cannot undo a host-trust CAS, secret read or other effect performed inside a synchronous callback. The saved-password product path uses separate effect permits and coordinated cancellation. Target-hop NEW/CHANGED use the reviewed save-then-stop exception: only confirmed persistence is reported, then the chain stops; it is not atomic with ancestor revocation and does not authorize continued authentication. Intermediate-hop trust effects and background ownership remain fenced. The original role lifetime is unchanged for all authentication and unpromoted hops.

The internal [callback-scoped ancestor check](ssh-proxyjump.md) permits the exact native-dispatched child callback to sample the original upstream proofs without reacquiring the session JNI table. It is sequential, does not imply a writable channel after EOF, and does not make a later effect atomic.

### 4. Validation & Error Matrix

| Condition | Required behavior |
| --- | --- |
| Wrong or already claimed callback, wrong next role, ancestor borrow alias | Reject without consuming the parent's relay/channel or another owner's callback/view |
| Relay setup fails after child construction | Return a terminal cleanup-only child; retain its claimed callback, view and fd until owner cleanup succeeds |
| Wrong thread, PID or UID, including after partial close | Reject without changing the original owner's resources |
| Ancestor cancel, pre-promotion expiry/view revocation, or transport proof mismatch | Fence child KEX, authentication and publication, clear returned buffers/lengths, retain cleanup owners |
| Ordinary upstream EOF/close with accepted buffered bytes | Retain valid proof and allow accepted bytes to drain; do not equate EOF with cancellation |
| Callback or view cleanup fails | Keep child and parent pinned for retry; do not close a callback belonging to another client |
| Owned fd close reports an error | Report the error, tombstone the fd, and let the same owner finish cleanup without closing a reused number |

### 5. Good / Base / Bad Cases

Good: the parent opens a child with an exact, distinct callback and borrow; the child independently verifies its own host, authenticates and exchanges bytes while every ancestor remains valid. Base: a failed open returns a cleanup-only owner that the same event loop releases before the parent. Bad: attach an already-running ordinary child to an arbitrary socket, reuse an ancestor borrow, or treat a parent proof as the child's own host proof.

### 6. Tests Required

Exercise real pinned SSH packet engines and synthetic peers for at least two encrypted layers and a three-layer ancestor cancellation. Assert independent host proofs and authentication, exact socket/role/callback binding, queued encrypted bytes on cancellation and normal EOF, zeroed output, wrong owner, invalid/reused callback, ancestor borrow alias, callback-release failure, fd close error and descriptor reuse, and cleanup-only child after relay failure. Preserve existing direct, authentication, callback and shell regressions under ARM64/QEMU; distinguish compile-only, JVM, Android/JNI and real-server results. Fault tests must identify the actual injected error: an `EBADF` test does not prove an injected `EINTR` or `EIO`.

For a real-server check, the project-owned [local Docker fixture](../../../design/ssh-proxyjump.md#本机隔离-openssh-跳板测试环境) runs a stock jump and target sshd on container loopback and can execute the ARM64 native driver under QEMU. Assert each driver's own `direct-tcpip` event and distinguish an actual changed-host rejection before credential release from an arbitrary connection failure. The test-owned public view and callbacks do not establish Java/JNI/vault, first-trust, product, device or background behavior. User authorization to create local task-scoped fixtures is recorded in the [project policy](../trellis-plus/index.md#docker-development-entry-point); Docker sandbox approvals still apply.

The `--client` static test runner alone defines `CTOS_SSH_NATIVE_TEST_HOOKS` for narrow KEX invalidation, release failure and promotion-revocation tests. Production builds and other fixture modes must not define the macro or expose these hooks; verify the release artifact separately. KEX revocation before and after shell promotion must change an initially true getter to false while the child's callback and ancestors remain valid.

### 7. Wrong vs Correct

Wrong: infer full ProxyJump support from a local relay and native ancestor checks, or say a native check made a Java CAS atomic. Correct: enable only paths backed by the required proof/effect and publication guards, chain ownership and applicable interoperability tests; treat trust changes, multi-hop and background behavior as separate work.

### Java / JNI child-session ownership

#### 1. Scope / Trigger

Use for the JNI-backed parent/child path. The product connector uses it for the restricted single-jump path; production Java/JNI, real vault effects, Android and real servers still need separately scoped evidence.

#### 2. Signatures

```java
// Fake-view, fake-native JVM fixture only:
SshNativeSession.JumpChildOwner prepareJumpChild(parent, callback, shared, path, candidateId, stepBudget, fixtureBinding);
SshNativeSession.JumpChildOwner prepareJumpChildFresh(parent, callback, shared, path, candidateId, stepBudget, source, childTrustState);
JumpAdmission issueJumpAdmission(previousIssued, nextIssued, shared, originalView);
void beginJump(JumpChildOwner next);
SshNativeSession JumpChildOwner.open();
JumpStatus jumpStatus();
void pumpJumpRelay();
void retainJumpTransport();
void JumpChildOwner.close();
```

The private JNI `Native` exposes `reserveJumpChild`, `openJumpChild`, `openJumpChildFresh`, `jumpChildState`, `abortJumpChild`, `beginJump`, `jumpStatus`, `pumpJumpRelay` and `retainJumpTransport`. Its status tuple is `[phase, remoteEof, localEof, bufferedBytes]`, with phases OPENING=1, OPEN=2, CLOSED=3, REJECTED=4 and booleans encoded as 0/1.

#### 3. Contracts

Create and retain the Java child owner before reserving a native token. The native reservation pins the exact parent and opening thread. Open uses the same view token and original deadline as that parent; it stores every returned client, relay or unclaimed borrow before reporting failure. State 0 is reserved/not attempted, 1 failed with no client, 2 failed with a cleanup-only client, 3 failed with a cleanup-only client and relay, and 4 is the open client and relay. State 0/1 is aborted; state 2/3/4 is closed then destroyed. A thrown open does not imply state 0/1: even state 4 must be retained and cleaned up if the Java call failed after native ownership transfer. If state query or cleanup fails, keep the same owner, callback claim, view binding and token for an owner-thread retry. Cleanup-only sessions cannot step or pump. Parents cannot close while a child owner or reservation remains.

The fresh constructor requires the child provider's exact `ChildTrustSnapshot`: its receipt and one-shot wire come from the same authenticated vault read. Bind its role, original view, exact known-hosts path, connection, deadline, epoch and revision before opening. The callback checks native host evidence against that receipt's base digest, including KNOWN, NEW and CHANGED candidate/review paths. Wipe the transferred Java wire on every exit and retain native snapshot ownership through cleanup. Fresh children reject intermediate-hop NEW/CHANGED trust effects and all authentication, selected-credential, KBI and discovered-password paths with `SSH_JUMP_EFFECT_GUARD`, after preserving applicable lifecycle failures. The exact target child may be marked writable by the connector: its reviewed NEW/CHANGED write is allowed, and a confirmed persistence stops the chain before authentication. KNOWN classification/KEX still works. The older source-free `prepareJumpChild` remains only as a fake-view, fake-native JVM fixture seam: it rejects a managed lease or the production JNI binding with `SSH_JUMP_EFFECT_GUARD`. It has no source-bound effect fence and must not be used to construct a product chain.

`JumpAdmission` is a one-shot Java assembly check issued by the exact parent session only after its current authentication result is SUCCESS, on its owner thread. It binds that issued parent and exact next issued role, shared view and original view; the role registry, v2 chain, owner, binding, deadline and adjacent hop must match. Nonzero-hop parents must be actual children of the same Java owner chain. Issuance and consumption walk that exact chain and sequentially check each ancestor's current liveness, without JNI reentry. A wrong object cannot consume another admission; a consumed admission cannot be reused. Per-hop trust-state construction consumes the admission outside its ledger lock and rechecks cancellation and pending writes. Production fresh child preparation requires that exact admission, the parent's actual callback/provider and its trust state, the child's exclusively bound state/provider and same-read snapshot, and the same `AppSecrets` owner. The provider must actually notify that exact state as its commit observer; passing an unrelated ledger to `bindProvider` does not bind it. A failed attempt before adoption leaves source and callback ownership with the caller; if a shared binding was issued, retire that unadopted binding, while the callback can remain bound to the original source and must be closed by its caller. Fake-view/fake-native fixture seams cannot take a managed lease or production JNI binding. Native `beginJump` independently checks actual USERAUTH_SUCCESS and ancestor transport. Neither Java admission nor sequential ancestor checks authorize a trust/credential effect or make cancellation atomic; same-vault identity and current revision alone do not prove all intervening vault changes came from this chain.

Destroy cleans the relay only after native child close. A relay `close(fd)` error may leave it logically closed; preserve the error and retry destruction without retrying that fd number. Only state 4 with post-open checks publishes the child session. A target shell can be RUNNING before its ancestors are retained; defer its confirmation action until every exact ancestor has been promoted, and do not hand the target to the product as connected until the chain is ready. Java ancestor liveness checks are sequential snapshots, not atomic effect or output admission. Do not call ordinary session JNI from a native callback while `sessions_lock` is held.

#### 4. Validation & Error Matrix

| Condition | Required behavior |
| --- | --- |
| Wrong parent, owner thread, view, original deadline or next role | Reject without leaking a reservation or borrow; preserve cleanup ownership |
| Parent still opening its jump channel | Reject child open without consuming the Java owner; retry when OPEN |
| Open fails after creating a child or relay, or returns an exception after state 4 | Fence use; retain and retry exact child then relay cleanup |
| JNI state query or child/relay cleanup fails | Preserve owner and token; allow the same thread to retry |
| Relay fd close reports an error and its number is reused | Never close that number on retry; finish destruction safely |
| Target runs before all ancestors are retained | Defer shell confirmation and connected publication |
| Ancestor cancels near final output or secret effect | Sequential Java checks alone do not provide atomic ordering; apply the separately bound output or effect admission and preserve cleanup owners |
| Intermediate-hop fresh source, NEW/CHANGED trust effect or authentication before a real chain guard | Reject with `SSH_JUMP_EFFECT_GUARD`; preserve prior lifecycle error and perform no trust write or credential handoff |
| Target-hop reviewed NEW/CHANGED | Allow only the exact writable target child; stop after confirmed persistence, return save result, require a fresh connection |
| Legacy source-free child with a managed lease or production JNI binding | Reject with `SSH_JUMP_EFFECT_GUARD` before claiming a child; leave existing owners available for cleanup |
| Wrong/reused admission, unconfirmed prior trust, wrong owner/role/view or cancelled ancestor | Do not issue the next-hop trust state; retain the exact original owners for cleanup |
| Parent provider's real observer is another ledger, or child provider uses a no-op/foreign observer | Reject the binding; do not consume a valid parent admission or claim that later trust writes are tracked |

#### 5. Good / Base / Bad Cases

Good: reserve, open the exact child, run it, retain parents from inside out, then close child/relay/parents in reverse. Base: a failed open yields state 2 and the same owner retries cleanup. Bad: discard an exception's native owner, or treat target RUNNING as proof the complete chain is ready.

#### 6. Tests Required

Run Java session state-machine tests with fake native bindings for early-open retry, states 1–4, query/close/destroy failure, cancellation, wrong binding, two-level ancestor confirmation and reverse cleanup. Separately use real encrypted synthetic peers and the production JNI session table to test reservation, child open/pump/retention, wrong thread/view/deadline/role, pending borrow release, cleanup-only states and relay fd reuse. Label any deliberately injected state-3 result; do not call it a measured concurrency race. Build the Android JNI artifact and distinguish host JNI from ART, product Java, real encrypted vault and actual servers.

#### 7. Wrong vs Correct

Wrong: interpret an exception as proof native construction produced no resources. Correct: inspect the reserved owner's state and retain every partial owner until its exact cleanup succeeds.

### Scenario: provisional NEW child key, native-only

#### 1. Scope / Trigger

Use for the native precondition to eventual first-use trust on one jump. This
is a signed-KEX milestone, not a product trust flow. Production JNI currently
does not register the optional hooks. The synchronous hooks cannot wait for UI
or publish a trust write: a remote FIN/CLOSE may remain unobserved until the
owner returns and pumps the parent.

#### 2. Signatures

```c
/* ctos_ssh_callback_target: all three optional hooks plus candidate abort. */
int (*provisional_new_candidate)(void *, void *, const struct ctos_ssh_known_hosts_candidate *);
int (*provisional_new_review)(void *, void *, const struct ctos_ssh_host_evidence *);
int (*provisional_new_kex)(void *, void *, uint64_t cycle, const unsigned char digest[32]);
int ctos_ssh_callback_provisional_new_candidate(ctos_ssh_callback_token, void *,
    const char *, const char *, const char *, const unsigned char[32],
    const unsigned char[32], unsigned char *, size_t, int *handoff_started);
int ctos_ssh_native_client_provisional_new_ready(struct ctos_ssh_native_client *, int *ready);
```

The review and KEX dispatch entry points are internal to native callback scope;
they are not production JNI entry points. A host JNI fixture registers the
three hooks and an exact receiver/stage checker only under
`CTOS_SSH_NATIVE_TEST_HOOKS`; production JNI registers none of them. The C
target structure has no size/version and must be fully initialized and rebuilt
together with its callers; it is not a cross-version binary ABI.

#### 3. Contracts

Only a real hop-1 child of a root parent may enter the provisional NEW path;
direct calls, another callback/role, a deeper chain or absent/partial hooks fail
closed. Bind the candidate ID, exact role/endpoint, key and source digests to
the one-shot candidate, review and KEX sequence. Once the real target hook is
about to run, `handoff_started` transfers possible candidate cleanup to the
native owner even if that hook or its first abort fails. Retain child, callback,
relay and parent until the same owner confirms abort and can close in order.

The test-only Java receiver binds its pending state to the exact callback,
child role, source receipt, candidate ID, private opaque candidate identity,
evidence and invocation serials. Recheck the candidate and source before the
review/KEX stages; the checks are point-in-time observations, not an atomic
admission against a concurrent consumer or revocation. A fixture-only native
receiver/stage check must fail closed when its JNI symbol is absent. Ordinary
or replayed callbacks are rejected while pending; their pending data may be
retired on subsequent owner close rather than synchronously on the bad call.
`SshKnownHostsCandidateHandoff` enters `closing` before attempting provider
abort: no new `accept` is permitted after that point, even if abort throws;
only successful abort sets `closed`, and a failed abort remains retryable.

The KEX hook records only the same-key signature milestone and can run before
upstream output drains. It is not a durable host proof, CAS permission or
credential selection. Keep `completed` false; reject ordinary host/KEX proof,
credential, userauth, shell and transport promotion. `ready` is an owner-thread
snapshot after signed KEX and direct parent/socketpair/relay output drain, not
an admission against future cancellation. Pending liveness, guarded deadline,
generation or observed parent EOF/close failure makes the child cleanup-only;
release any short wire permit before aborting a candidate or entering callback
locks. Invalid arguments, wrong thread and non-pending calls are non-destructive.

#### 4. Validation & Error Matrix

| Condition | Required behavior |
| --- | --- |
| No/partial hook set, direct/root/deeper child, forged or replayed dispatch | Deny provisional authority; never call a foreign target |
| Candidate hook begins then fails, abort fails | Preserve handoff and owner; retry exact abort before callback release |
| Wrong signature, rejection, cancellation, revoked view, timeout or observed EOF | No ready/proof/credential; retain cleanup ownership and wipe target-owned copies on successful abort |
| Signed KEX with relay/socketpair/parent output still buffered | `ready=0`; do not call this a trust-commit admission |
| Guarded hop deadline or generation expires before KEX | Deny and terminalize pending child; no later restored view can revive it |
| KNOWN, CHANGED, REVOKED with hooks configured | Preserve their ordinary classification and policy; do not treat them as provisional NEW |

#### 5. Good / Base / Bad Cases

Good: the actual child reviews an exact NEW candidate, verifies the signature,
drains its one-hop output and reports only a live milestone. Base: output is
still buffered, so `ready=0`. Bad: treat the hook or `ready` as `CAS_COMMITTED`,
an ordinary host proof, permission to release a password, or evidence that an
unpumped network connection has not closed.

#### 6. Tests Required

Exercise real encrypted child peers under ARM64/QEMU for valid/invalid
signatures, each callback failure, duplicate/forged scope, guarded deadline and
generation, buffered output, EOF/close, wrong thread, root/deeper chain, and
all authentication/transport APIs. Inject abort failure across close attempts
and verify exact-owner retry and candidate cleanup. Preserve KNOWN/CHANGED/
REVOKED and existing jump regressions. Test JNI receiver, real encrypted vault,
user review, CAS, restart and Android service lifecycle separately when added.

#### 7. Wrong vs Correct

Wrong: reuse `SshHostKeyAuthority.Proof` for a pending NEW key or hold a native
permit while writing the vault. Correct: keep the pending milestone distinct,
then design and verify separate one-shot trust-write admission and retry.

### Scenario: provisional NEW idle snapshot and review waiting

#### 1. Scope / Trigger

Apply to the internal hop-1 signed-NEW experiment and to an owner-driven review wait. Neither primitive connects the signed candidate to a product review or grants authority to write trust or release credentials.

#### 2. Signatures

```c
int ctos_ssh_native_client_provisional_new_poll_idle(
    struct ctos_ssh_native_client *client, int *idle);
```

```java
void SshHostKeyReviewMailbox.requireApproved(
    SshHostKeyAuthority.Review review, long transportDeadline, PendingPoll poll)
    throws VaultException;
```

#### 3. Contracts

The native snapshot is owner-thread-only and limited to the guarded one-child pending state, the original signed KEX cycle, role, view, parent, effect generation and deadlines. It checks the child OpenSSH input and partially decoded packet, inbound relay and parent channel buffers, plus the child and parent sockets. Observed child data or EOF fails closed; parent input awaiting dispatch or pending outbound drain returns `idle=0` so its owner can pump and retry. The function does not parse or write packets and releases the short wire permit before any failure cleanup or callback locks. It rejects even legitimate child `EXT_INFO` arriving during the wait; it is not a general SSH receive loop or a production JNI entry.

The observations are sequential snapshots. They cannot establish that a packet or close has not arrived immediately afterwards, that no event occurred before pending, or that a later write is authorized. In the pinned OpenSSH version `ssh_packet_next` can dispatch a rekey, and `ssh_packet_read_poll2` can change authentication state, initiate rekey, or block while handling malformed packets. Neither is an acceptable substitute for this primitive.

The mailbox's poll overload retains the minimum of the original role deadline, supplied transport deadline and 30-second ceiling, including its monotonic wall-clock budget. Only the owner calls `poll`, and all polling and sink calls occur outside the mailbox monitor; polling must be bounded and enforce its own effect guards. Check the live role and ticket before presenting, and again after polling and before returning an exact one-shot approval. Cancellation, expiration or poll failure retires the ticket. These checks do not atomically order a UI publication or a later effect with cancellation.

This overload accepts the ordinary `Review` type. Constructing that review through `SshHostKeyAuthority.requireVerified` yields an ordinary NEW `Proof` that can permit credentials; it must not be used to manufacture the signed-only candidate. The separate signed-review fixture described below connects its own native input poll, but independently ordered write admission remains future work. Existing direct NEW and CHANGED waits retain their own contracts.

#### 4. Validation & Error Matrix

| Condition | Required behavior |
| --- | --- |
| Wrong owner, wrong state, wrong role, expired deadline or revoked generation | No idle result or new authority; preserve the applicable cleanup ownership |
| Observed child bytes, incomplete buffered packet, child/parent EOF or socket error | Fail closed; no packet dispatch, trust write, authentication or shell |
| Parent traffic or outgoing KEX bytes still need a pump | `idle=0`; recheck after the exact owner advances the chain |
| Matching immediate approval or decision during poll | Poll and recheck role, exact ticket, deadline and cancellation before returning |
| Review expired, cancelled, refused or polling fails | Retire the ticket; an unpresented ticket has no dismissal event |

#### 5. Good / Base / Bad Cases

Good: an owner samples a signed, drained, otherwise idle child, waits outside JNI and treats the result only as a temporary observation. Base: a parent packet is waiting and the caller pumps before sampling again. Bad: decode arbitrary child packets during review, infer durable trust from `idle`, or use an ordinary NEW proof as a provisional review.

#### 6. Tests Required

Exercise encrypted child packets, fragmented input and partial cipher blocks, buffered relay and parent data, observed EOF, cancellation, role/view revocation, generation and both deadlines. Assert no credential, userauth, shell or trust effect and retryable owner cleanup. Separately test mailbox owner/monitor ordering, exact one-shot tickets, immediate approval, refusal, timeout and cancellation during polling. Distinguish local socket shutdown from remote FIN, JNI fixtures from the product entry, and synthetic peers from Android/device evidence.

#### 7. Wrong vs Correct

Wrong: `idle` or a UI decision is a host proof or atomic CAS permit. Correct: independently bind the signed candidate and decision, establish effect admission against cancellation and revocation, and report uncertain persistence honestly.

### Scenario: signed NEW fixture review and bounded extension input

#### 1. Scope / Trigger

Use for the test-only Java/JNI review of a real provisional child, joined to owner-driven bounded input and parent/relay progression. The JNI readiness query alone checks signed KEX and output drain; the later poll handles observed inbound child data. This is not connected to the product first-trust flow and cannot promise that a future EOF or packet will be observed. The temporary child is retired after review; no result authorizes credentials or a trust write.

#### 2. Signatures

```c
int ctos_ssh_native_client_provisional_new_poll_ext(
    struct ctos_ssh_native_client *client, int *idle);
```

```java
SshNativeCallbackAdapter.SignedNewFixtureReview SshNativeSession.signedNewFixtureReview();
int SshNativeSession.pollSignedNewFixture(SshNativeCallbackAdapter.SignedNewFixtureReview review);
SshManagedKnownHostsProvider.FixtureCandidateReservation
    SshHostKeyReviewMailbox.requireSignedNewFixtureApproved(
    SshNativeCallbackAdapter.SignedNewFixtureReview review, SshNativeSession child);
```

The packet helper and native poll have hidden visibility. The JNI readiness, fixture poll and read-only extension-observation entries, together with provisional callback registration, exist only under `CTOS_SSH_NATIVE_TEST_HOOKS`; a missing fixture JNI entry fails closed. The poll observation uses bit 0 for the current idle snapshot and bit 1 for an extension validated by the test hook. Preserve the ordinary OpenSSH packet reader's existing behavior and keep fixture symbols out of production exports.

#### 3. Contracts

After native `step()` returns, the exact child owner may issue a one-shot review tied to the real callback, pending candidate identity and ID, role/endpoint, source epoch/revision, first signed KEX cycle, session digest and original hop deadline. Query native readiness without holding a Java session, callback or vault monitor. Recheck the owner, parent, view, role, source and candidate after returning from JNI and around owner-side presentation, polling and approval. This is a sequence of observations, not atomic permission for a later effect.

The signed mailbox entry takes the exact child session, checks its identity before taking responsibility for review cleanup, and constructs its own real poll; callers cannot supply an idle result. Each owner turn pumps the child relay, steps its exact parent, pumps the relay again, and calls the child-specific fixture JNI poll outside the mailbox and Java lifecycle/vault monitors. A test-only hook may advance or observe a synthetic peer but cannot replace the native idle result. After approval, a non-idle observation means another bounded turn is required: wait at most the existing 50 ms slice, and recheck cancellation and the original deadline. The successful fixture wait now returns the non-authorizing candidate reservation described below. Refusal or a poll failure cannot authorize a later effect. The ordinary `Review` overload retains its existing polling contract.

The UI side touches only the mailbox and the ticket's bounded wall-clock deadline; it must not wait for session/vault locks, enter JNI or mutate the owner chain. A source or role may become stale between UI observations, so an apparent or recorded decision is not authority: the owner must reject it on recheck. Wrong-thread or wrong-role attempts must not consume another owner's ticket. The review contains no candidate bytes, ordinary host proof, credential, CAS receipt or trust-write authority.

`SshConnectionMaterial.hex(byte[])` wipes its input. When computing a review binding, pass disposable copies rather than the digest arrays retained for later matching; wipe the retained arrays when their review is retired. Fixture cleanup assertions must not mask an earlier exception or require a digest slot that was never populated.

The owner-thread native poll retains the original guarded role, view, effect generation, signature cycle, deadline and parent/relay checks. Each turn reads no more than 4096 bytes and its step budget, parses at most one packet, and limits buffered encrypted input and total packet size to 16 KiB including authentication overhead. Only an unauthenticated, uncompressed AEAD receive state is accepted. Exactly one valid `EXT_INFO` may be validated and discarded, and only if the actual initial client KEX proposal advertised the exact `ext-info-c` token and OpenSSH has not already processed it. Do not copy extension values to authentication state; do not dispatch messages, start rekey, write a disconnect, authenticate or open a shell. Unsupported modes, invalid messages, duplicate extension or observed EOF fail closed. Partial data and pending parent work require another bounded owner turn and parent/relay pumping.

The pinned OpenSSH normal handshake can process an extension before the child reaches provisional state 2; its normal `kex_input_ext_info` may update KEX extension state. The restricted poll's discard contract begins only after that state, and a subsequent extension is rejected if the normal path already processed one. Tests claiming the joined poll consumed an extension must arrange delivery after signed pending and observe the post-validation hook without another poll causing the result.

Release the short native wire permit before parsing failure cleanup or entering callback locks, and check the generation again after receiving and parsing. `idle` is only a snapshot; it cannot authorize publication, a later vault CAS, or claim the peer has stayed connected.

#### 4. Validation & Error Matrix

| Condition | Required behavior |
| --- | --- |
| Wrong owner, callback, role, candidate, source, cycle or deadline; absent fixture JNI | Reject the fixture review and preserve the correct owner's cleanup |
| Wrong child session attempts to claim the review | Reject before taking cleanup responsibility; the exact owner can still use its ticket |
| UI decision races source or role invalidation | Owner recheck rejects it; no trust write or credentials |
| Valid first advertised `EXT_INFO`, supported AEAD and bounded packet | Authenticate, validate and discard one packet; never copy it to auth state |
| Partial input or parent/relay work | Return non-idle and allow the exact owner to pump and retry within the original deadline |
| Approval arrives while input is non-idle | Do not complete the wait until a later real poll observes idle, cancellation occurs, or the original budget expires |
| Unsupported cipher/compression, malformed or repeated input, observed EOF or revoked generation | Fail closed, without dispatch or blocking disconnect; keep cleanup ownership |
| Cleanup throws while a fixture callback is active | End or fence that invocation consistently and preserve unconfirmed cleanup for the same owner |

#### 5. Good / Base / Bad Cases

Good: an owner obtains the exact signed fixture review after JNI returns and independently discards one valid advertised extension in bounded native turns. Base: input is fragmented and the poll reports non-idle. Bad: treat the UI decision, signed milestone or idle snapshot as an ordinary NEW proof or a trust CAS permit.

#### 6. Tests Required

Exercise the actual Java/JNI child and encrypted vault with exact-candidate/source, replay, deadline, wrong-owner, UI/owner ordering and checked versus unknown cleanup-failure cases. Separately use encrypted native peers for AES-GCM and ChaChaPoly fragmentation, duplicate and truncated packets, EOF, cancellation and generation invalidation. Add direct parser coverage for bad authenticated padding/tag, unknown message, oversized declaration, compression and absent or similar `ext-info-c` negotiation before treating those boundaries as dynamically verified. Regress ordinary connections and verify release symbol visibility. Distinguish host fixtures, QEMU and Android/device evidence.

#### 7. Wrong vs Correct

Wrong: combine point-in-time readiness and UI approval to infer atomic trust admission. Correct: preserve their non-authorizing scope, then separately design and verify effect ordering, uncertain persistence and cleanup before rebuilding a new connection.

### Scenario: approved fixture candidate reservation

#### 1. Scope / Trigger

Use only after the exact signed NEW fixture's mailbox has accepted the user's decision and its real child poll observed idle. This is a provider-owned candidate reservation for the existing temporary connection, not a product approval, durable trust receipt, detached capability or permission to write, authenticate or release credentials.

#### 2. Signatures

```java
SshManagedKnownHostsProvider.FixtureCandidateReservation
    SshHostKeyReviewMailbox.requireSignedNewFixtureApproved(
        SshNativeCallbackAdapter.SignedNewFixtureReview review, SshNativeSession child);
void FixtureCandidateReservation.requireHeldFor(SshNativeSession child) throws VaultException;
void FixtureCandidateReservation.close();
```

The mailbox mints a private `SignedFixtureApproval` only after the exact wait and sink dismissal return successfully. Its private one-shot `Claim` binds the exact review, child, source, evidence, candidate ID and opaque candidate identity; the provider requires that claim and atomically consumes it. Neither the approval nor the reservation exposes candidate bytes or creates an ordinary host proof or proposal.

#### 3. Contracts

Under the provider monitor, verify the exact current source and candidate, require the bound one-shot claim, and install the reservation on the candidate under its own monitor. Provider-mediated proposal creation and direct candidate `consume()` both reject while reserved, without consuming or wiping the held candidate. If consumption or close wins first, the attempted reservation fails. Candidate alias `close()`, review close and provider cleanup may revoke the reservation and wipe their own material; a revoked reservation stays cleanup-only and must not silently reopen the candidate for another proposal.

Keep the existing provider → candidate → snapshot ordering. Matching and consuming the claim while holding the provider monitor may read immutable identities and use its atomic flag, but must not acquire the mailbox, callback, session or vault monitor or enter JNI. Do not hold a native effect permit over any of those locks or storage I/O. Wrong owner/session and foreign identities cannot consume a valid claim or use the reservation. The reservation's owner-only `close()` retires it; lifecycle owners may revoke it from another thread, which only fails closed.

After installing the reservation, perform the original role/source/review/deadline checks outside the mailbox monitor. The mailbox then uses a short final lock to reject its own earlier cancellation, expired wall budget or an already-revoked reservation. This is the mailbox's local completion point, not an atomic order against all callback/session/view revocations, hop deadline passage, network events or a later CAS. A mailbox `close()` after that completed decision does not itself revoke the reservation; closing the review, candidate or provider does. Any failed post-check revokes the reservation and leaves existing owner/handoff cleanup in charge.

#### 4. Validation & Error Matrix

| Condition | Required behavior |
| --- | --- |
| No actual approval, wrong owner/session/source/candidate or consumed claim | Reject; do not change another candidate or issue a reservation |
| Ordinary provider proposal or candidate alias consume races reservation | Earlier successful consumption makes reservation fail; after reservation both consumption paths reject |
| Candidate or provider close wins, or mailbox cancellation occurs before its final completion point | Reject or revoke the reservation and preserve the normal cleanup owner |
| Mailbox closes after its completed decision | Do not infer connection cancellation; exact review/candidate/provider cleanup still revokes the reservation |
| Sink dismissal fails or review, source or deadline is stale | Do not deliver an approval/reservation; retire independent review material |
| Reservation is closed or later revoked | Reject its use; retain cleanup-only candidate state until its existing owner clears it |

#### 5. Good / Base / Bad Cases

Good: the exact owner approves the displayed signed review, obtains the exact candidate reservation and later closes the temporary connection. Base: the candidate was consumed before reservation and the attempt is rejected. Bad: infer that a claimed review, a reservation or an idle observation is permission to persist trust or hand out a password.

#### 6. Tests Required

Exercise a real signed child and encrypted fixture with actual approval, refusal, missing/throwing dismissal, foreign owner/session, replay and absent claim. Use deterministic barriers for provider proposal and candidate-alias consumption on both sides of reservation, close/revocation and cancellation before the mailbox completion point; verify candidate and digest ownership and zero trust/credential effects. Test ordinary provider and known-host regressions. State explicitly which races are only sequential observations and separate host JNI, Android and real-server results.

#### 7. Wrong vs Correct

Wrong: treat the provider marker or a native generation sample as an atomic admission for a future vault write. Correct: use this only to preserve the exact fixture candidate while the original owner remains live; the fixture transfer below also remains non-authorizing. Effect ordering, persistence uncertainty and fresh reconnection require separate work.

The separately maintained [fixture candidate transfer contract](ssh-proxyjump.md) describes the subsequent non-authorizing ownership move.

### Scenario: retryable child trust cleanup

#### 1. Scope / Trigger

Use when the managed child provider, source, receipt or native session is closed, including a failed close and a child already destroyed by the terminal chain. This contract covers these owners' cleanup invalidations; it does not extend the same exception guarantee to every legacy invalidation caller.

#### 2. Signatures

```java
int SshNativeCallbackAdapter.beginJumpCleanupInvalidation();
void SshKnownHostsCandidateHandoff.close();
void SshNativeSession.JumpChildOwner.close() throws VaultException;
```

The checked cleanup begin uses production JNI. Its `-1` result means it did not start, `0` means no jump fence was enabled, and `1` means the invalidation began and drained admitted effects. Test-only fault injection and registrations must not be exported in the release library.

#### 3. Contracts

Mark the provider/source/receipt and exact child owner closing before a fallible invalidation or native close. A closing child and its closing parent link reject ordinary effect, protocol and shell entry while allowing the same owner thread to retry cleanup. Mark the receipt closing while holding the source-to-receipt lock order; a closing flag alone does not prove earlier native effects have drained.

Each nested invalidation has its own state. Retry an explicitly unstarted begin; an exception during begin or end leaves that particular result unconfirmed, and neither begin nor end may be repeated on that assumption. Keep the exact owner, parent and effect-fence registration while cleanup is unconfirmed. The provider serializes its cleanup, does not hold its monitor across external cancel/close calls, attempts independent candidate/proposal and receipt cleanup even when an earlier cleanup fails, and preserves the original failure and unresolved ownership.

If callback cancellation's legacy invalidation begin or end throws with an unknown result, record that uncertainty, reject owner release, and do not repeat the uncertain operation. Candidate abort rechecks the latch after its handoff cleanup and refuses to return Java success if uncertainty is already recorded at that point. This is a Java completion point, not an atomic order with a later cancellation or the subsequent C-side abort flag update. Retire and wipe independently owned provisional review digests without entering the handoff or provider; do not infer that the underlying candidate has or has not already been cleaned. A fixture invocation must leave `inCallback` even if candidate cleanup throws, while preserving any unconfirmed cancellation state.

An unadopted owner closes its exact callback/handoff before releasing its source; an adopted child's logical callback `closed` state is separate from completed handoff cleanup and native claim release. Do not repeat native close when retrying callback cleanup. A destroyed child's next `close()` must reach its original owner's unfinished cleanup outside the child state lock. Role release requires completed callback cleanup.

#### 4. Validation & Error Matrix

| Condition | Required behavior |
| --- | --- |
| Checked begin explicitly reports it never started | Deny new use; preserve the owner and permit the same owner to retry |
| Begin or end throws with native result unknown | Preserve the unconfirmed state, owner and fence; never blindly repeat begin/end |
| Child native close fails before destruction | Deny subsequent parent/child effects; retry the exact close on the owner thread |
| Candidate or request cleanup fails | Try independent remaining sensitive cleanup; keep unresolved ownership and failure |
| Callback handoff cleanup fails after native close | Retain the native claim and role; retry callback cleanup without another native close |
| All required cleanup is confirmed | Release the child source and effect fence, then detach the exact parent |

#### 5. Good / Base / Bad Cases

Good: a confirmed pre-begin failure is retried by the original owner and all owners are closed in order. Base: a close is already complete and is idempotent. Bad: set `closed` before a fallible handoff and treat that flag as proof that cleanup or global invalidation finished.

#### 6. Tests Required

Use fake native close failures for both direct child and owner close before and after shell promotion; assert no later native entry and exact-owner retry. With real JNI and an encrypted fixture, exercise unadopted and adopted owners, source/receipt/provider begin/end faults, concurrent use, terminal-chain retry after native destruction, and independent sensitive-buffer wiping. Run unknown begin/end faults in separate processes and prove another active invalidator is not ended; test release JNI symbol isolation separately.

#### 7. Wrong vs Correct

Wrong: infer from a JNI exception whether a global invalidator count changed. Correct: retain an explicit unconfirmed state and its exact owner; retry only when the native interface explicitly confirms that begin never occurred.

## Fixture candidate transfer

### Scenario: fixture candidate transfer

#### 1. Scope / Trigger

Use only for a successfully approved and reserved signed-NEW fixture candidate. The transfer preserves exact candidate ownership for the temporary child; the product connector does not call it, and it does not authorize a trust write, credential use or reconnection.

#### 2. Signatures

```java
FixtureCandidateTransfer FixtureCandidateReservation.transferFor(SshNativeSession child) throws VaultException;
void FixtureCandidateTransfer.requireHeldFor(SshNativeSession child) throws VaultException;
void FixtureCandidateTransfer.close();
```

#### 3. Contracts

Only the original owner thread and exact child may transfer a live reservation. Under the provider, candidate and reservation monitors, move the exact candidate byte array into a new provider-owned transfer, clear the candidate's reference and mark it consumed. Do not clone, issue a normal proposal or restore the candidate on failure. The review, source, role and deadline are sampled again before return. A failed post-transfer check revokes and wipes the moved body; ordinary candidate consumption and proposal creation remain closed.

The candidate, signed review or provider may revoke the reservation from another thread; revocation wipes transferred content. Source, role or view invalidation makes subsequent live checks fail, but does not itself guarantee immediate wiping: the existing review, candidate or provider owner must still complete cleanup. Transfer closure belongs to its owner thread; invalid or repeated use fails without consuming another owner's material.

Neither `transferFor` nor `requireHeldFor` rechecks the original native effect generation. A separate short, generation- and deadline-bound admission must be designed before a trust write. Never recapture a newer generation to make an old child appear live, take Java lifecycle or vault monitors while holding that short native permit, or hold it over disk I/O.

#### 4. Validation & Error Matrix

| Condition | Required behavior |
| --- | --- |
| Wrong owner or child, revoked reservation, replay or prior close | Reject without delivering candidate content |
| Transfer wins before candidate, review or provider close | One owner holds the original body until revocation wipes it |
| Candidate closes or review revokes before transfer | Transfer fails; established cleanup retains ownership |
| Source, role or view becomes stale | Further live checks reject; independent owner cleanup remains responsible for wiping |
| Native generation changes without a corresponding Java state change | Transfer may still appear held; it must not authorize an effect |

#### 5. Good / Base / Bad Cases

Good: move the exact approved body once and wipe it on owner cleanup. Base: a previously closed candidate prevents transfer. Bad: treat a successful transfer or Java liveness sample as permission to persist or authenticate.

#### 6. Tests Required

Exercise actual Java/JNI synthetic children for approval, exact object identity, owner/session rejection, replay, closure and body wiping. Use deterministic barriers around transfer and lifecycle revocation, including failure after the body moves but before return. Separately demonstrate original native-generation invalidation and ensure no trust write, credential or shell follows. Keep host fixtures distinct from Android and real-server evidence.

#### 7. Wrong vs Correct

Wrong: pass the transfer straight into a durable writer using a fresh generation. Correct: preserve its non-authorizing ownership and build a separate admission ordered against the original chain, deadline, revocation and uncertain storage outcome.

## Retained native transport

### 1. Scope / Trigger

Use when changing native lifetime or proof traversal for a managed ProxyJump
chain. This primitive alone is not a Java chain owner, an atomic effect guard,
a complete product connection, or Android background-session integration.

### 2. Signature

```c
int ctos_ssh_native_client_retain_jump_transport(struct ctos_ssh_native_client *client);
```

### 3. Contract

Before explicit promotion, the original deadline, callback, role and view
proofs continue to apply. Only the original owner thread/PID/UID may promote.
The JUMP itself and its exact linked relay must be live; the exact next role
must already own a successfully authenticated, established, running child.
The whole descendant suffix must already be retained, valid, running and free
of EOF/close, and the original ancestor chain must still be valid. Promote from the target outwards,
while all original role deadlines are live. A missing child, an opening or
unauthenticated child, a parent-first attempt, EOF, or an unrelated owner must
not grant retained authority or consume the caller's existing borrow.

On success retain the JUMP callback/role/KEX/session and original owner, retire
its own view borrow and credential selection, and keep its channel and exact
child/relay linkage. Recheck after promotion before reporting success. A partial
failure terminalizes the affected client and preserves its existing cleanup
owner; retry close on the same thread rather than pretending rollback succeeded.
The final live-view decision and borrow retirement are one operation under the
managed handle's revocation lock; an earlier liveness preflight is not enough.
Recheck the original role deadline before publishing, even if the view has a
later deadline; expiry after retirement makes the client cleanup-only.
Never retain or renew config, credential, trust, or callback authority. Repeated
authentication API probes after promotion must be rejected without poisoning a
still-live established transport; a later I/O proof still detects cancellation.

Established proof validates both the recursive upstream chain and the exact
retained descendant suffix. The downward walk must use self-only proofs so it
cannot recurse child -> parent -> child. Exact retained role snapshots,
callback ownership/cancellation, KEX, SSH/session binding and live relay
ownership remain mandatory. Ordinary EOF/CLOSED remains distinct from
cancellation and accepted bytes may drain under valid proofs. Child/relay and
parent cleanup remains reverse-ordered and retryable.

The direct Java session closes its lease when the target shell is promoted;
the restricted product single-jump chain uses the shared-view and JNI child
owners. The ARM64 fixture uses
separate owned views; the host-JNI multi-hop fixture also exercises three real
borrows of one managed native handle. The latter uses synthetic Java callbacks
and a manually registered child, not the production shared Java lease. A trust update
changes the encrypted store while the original view is a snapshot. A basic
encrypted-vault fixture confirms a prior request is invalidated and a newly
issued request using the old digest fails CAS; it uses the legacy test seam and
an in-memory store, not a product shared-view chain. Do not reuse the old
snapshot for later hop CAS without an explicit design and real-chain tests.
The initial product path supports known keys and protected saved-password effects;
it does not authorize trust writes. Multiple jumps, NEW/CHANGED trust publication,
background service ownership and Android device interoperability remain open.

### 4. Validation & Error Matrix

| Condition | Required behavior |
| --- | --- |
| No child, descendant opening/unauthenticated/EOF, parent-first promotion | Reject without taking away the original view |
| Expiry or original view revocation before promotion | Reject under existing original-lifetime rules |
| Wrong thread/PID/UID | Reject without changing the original owner's session |
| Invalid child KEX/callback/role or unlinked relay | Reject promotion or fence retained chain I/O |
| View release fails after callback retention | Client becomes cleanup-only, claim remains owned for same-owner retry |
| Original deadline/view ends after full promotion | Established data can continue, while new auth and secrets remain denied |
| View revocation interleaves after preflight and before locked retirement | Reject and retain cleanup ownership; no established transport is published |
| Role expires during retirement while its view remains live | Reject as cleanup-only even if the borrow was already released |
| Any ancestor or descendant cancellation | Fence dependent output and relay use; never publish stale buffered data |
| Normal EOF/close | Permit already accepted data to drain while proofs remain live |

### 5. Good / Base / Bad Cases

Good: the target reaches a live shell, each exact parent is promoted in
deepest-first order, and data continues after the original deadline while new
authentication is denied. Base: the child is still opening and the parent's
promotion attempt leaves its original proof and cleanup owner intact. Bad:
promote a JUMP because its channel opened, or reuse the retained transport as
authority to access secrets or commit trust.

### 6. Tests Required

Use real pinned native packet engines and synthetic multi-layer peers. Exercise
deepest-first promotion, child not ready and wrong owner, actual deadline
expiry, post-promotion view revocation, both directions of data, auth-probe
rejection without transport failure, cancellation at every depth, child KEX
loss, release failure/cleanup, and ordinary closed-channel drain. Run the direct
shell expiry and existing pre-promotion/multi-hop regressions too. Distinguish
loop-inclusive assertion counts from test-case counts, and separately record
host JNI, Android, production Java, real store, device and real-server evidence.

### 7. Wrong vs Correct

Wrong: run the child's full recursive proof from the parent's downstream proof,
creating child-to-parent recursion. Correct: walk exact retained descendants
with self-only proofs, while independently checking the recursive upstream
chain and keeping all owners for reverse-order cleanup.

## Callback-scoped ancestor checks

### 1. Scope / Trigger

An internal native jump child can ask about its actual ancestor proofs from inside its own synchronous native-dispatched callback. Ordinary session JNI reentry during that callback would reacquire a non-recursive session-table mutex. A private, receiver-bound callback JNI entry now exposes the same sequential check; it is not a Java effect guard or product ProxyJump authorization.

### 2. Signatures

```c
int ctos_ssh_callback_client_claim_scoped(ctos_ssh_callback_token, void *,
    ctos_ssh_role_token, const void *owner, ctos_ssh_callback_scope_checker);
int ctos_ssh_callback_client_scope_check(ctos_ssh_callback_token, void *,
    ctos_ssh_callback_scope_checker);
int ctos_ssh_native_client_callback_ancestor_proofs_check(
    ctos_ssh_callback_token, void *environment);
int ctos_ssh_native_client_callback_ancestor_proofs_check_receiver(
    ctos_ssh_callback_token, void *environment, const void *receiver,
    ctos_ssh_callback_receiver_validator);
```

The ordinary callback claim has no scope checker. A successful generic scope check proves only the registered callback scope; only the native client's private checker evaluates its actual ancestor chain.

### 3. Contracts

Bind the scope checker to the original exclusive callback claim. Reject a different checker before it sees the private owner, and do not return an owner pointer or accept arbitrary caller context. The native private checker first compares the opaque owner against published clients in the current owner's thread-local registry, then dereferences the matching client and checks the exact callback, role, environment, PID, UID, thread, live view and upstream relay.

Require both the current callback target scope and the private native dispatch frame for that exact child. Direct calls to callback wrappers, unrelated tokens, nested target callbacks, recursive scope checks, root/direct clients and cleanup callbacks cannot obtain this proof. Host dispatch also requires the actual packet-engine step: the public PINNED `verify_host_key` accessor shares the routine but must not grant host callback scope. The selected-credential accessor is a separate, intentionally callable one-shot native-client operation after actual KEX, service readiness and exact selection proof; do not claim it runs only inside packet processing. Push and restore dispatch frames around actual hostfile/candidate, host evidence, changed review, KEX and selected-credential dispatches, including failure paths. Client publication and TLS registration are metadata-only after callback claim; destroy unregisters on the original owner, and a live child continues to pin its relay and ancestors.

Inspect callback metadata under its lock, release that lock before traversing ancestor callback/role/view proof, then recheck the original callback slot. Never call the child's normal `callback_check_live` from inside its active callback; that is forbidden reentry and poisons the slot. Each ancestor check is sampled in sequence: success is not an atomic snapshot of the entire chain, a promise that it stays valid after return, or ordering of cancellation against a subsequent trust write or secret copy.

The private instance JNI method `nativeCallbackAncestorProofsLive(long)` takes the callback token and compares its actual Java receiver with the registered target's global reference using `IsSameObject`. The receiver check runs only after the original active callback, exclusive checker, thread and environment checks; the registered validator must be the exact private JNI validator supplied by this entry. An absent or substituted validator, or a different receiver, fails closed without invoking a substituted function. JNI returns false on rejection and never enters the session registry. The receiver validator must not reenter the callback adapter, retain the supplied receiver, or perform blocking work while its metadata lock is held. The result does not bind the Java `Invocation` serial and cannot be saved or replayed as authority in a later callback. The product selected-child path uses this sequential proof as one prerequisite, followed by separate native generation and [shared STOP effect admission](ssh-stop-ownership.md); the proof itself is not that admission.

Existing EOF/close behavior allows already received bytes to drain while retained ancestor proof remains valid. A successful proof in that state does not establish that the forwarding channel is currently writable.

### 4. Validation & Error Matrix

| Condition | Required behavior |
| --- | --- |
| Actual child target callback within its own native dispatch, valid original ancestors | Check real registered child and the upstream proofs in sequence |
| Callback invoked directly despite a valid child claim, wrong checker/token/environment, or generic claim | Reject without treating another owner as a client or leaking its pointer |
| Root/direct client, nested target, recursive scope or callback outside target | Reject; no ancestor capability is produced |
| Wrong PID/UID/thread, expired or revoked role/view, cancelled ancestor | Reject under the existing owner and lifetime contracts |
| Missing or substituted receiver validator, wrong Java receiver, token or thread, nested or completed callback | Receiver-bound JNI check returns false without granting a scoped proof |
| Checker fails or callback cleanup must retry | Restore scope/dispatch frames; retain the correct cleanup owner |
| Parent EOF/closed with valid retained proof | Permit existing accepted-byte drain; never infer present channel writability |
| Cancellation after a successful check | Prior check supplies no effect atomicity; revalidation and future shared ordering remain necessary |

### 5. Good / Base / Bad Cases

Good: the exact child receives a callback from its own native packet engine, verifies its registered scope and checks the original parent and deeper ancestors. Base: a callback arrives after an ordinary EOF and the retained proof supports draining without granting a new write. Bad: call a callback wrapper manually, substitute a role/token, or treat one successful sequential check as a durable Java credential/trust grant.

### 6. Tests Required

Use real encrypted multi-layer native peers and actual child callback targets, including NEW candidate/evidence/KEX, CHANGED candidate/review/KEX and selected credentials, plus a deeper ancestor. Test caller-forged checker/owner, real-child wrapper invoked outside native dispatch, unrelated callback, original PID/UID/thread, expiry, role close, view revoke, callback cancellation, nested callbacks, cleanup retry and frame restoration after failure. The receiver-bound route also needs an actual JVM/JNI callback test with exact and wrong receivers, token/thread mismatch, nested scope and cancellation; identify any replacement ancestor checker as a fixture. Preserve normal EOF drain and state clearly when any EOF transition is driven by C test code inside a callback rather than real JNI reentry. Run host callback checks and ARM64/QEMU; separately identify compile-only tasks, synthetic peers, host JNI/Android and real-server evidence.

The host-only `android/ssh/host-jni-multihop-test.sh` combines the actual native child and production JNI callback/session code with an isolated JVM receiver and synthetic encrypted peers. It registers the child in the real JNI session table using a test fixture, then drives the actual session step and password-auth entry with the session mutex held. Check KNOWN host evidence, KEX and selected password callbacks for exact receiver, token, thread, live ancestor and non-reentrant lock behavior. Cover a direct parent and a deeper ancestor canceled synchronously from host-evidence and selected-credential callbacks; verify the returned Java password array is wiped on success and cancellation. These tests use a test-owned Java receiver and trust response, C-managed ancestors and host OpenSSL, not a product Java session, vault/CAS integration, concurrent revocation or Android runtime. A successful native/JNI recheck remains a sequential observation, not an effect permit.

### 7. Wrong vs Correct

Wrong: call the ordinary session registry from synchronous Java, or claim a point-in-time test makes an irreversible callback effect atomic. Correct: use the exact native-dispatched owner scope for sequential ancestor checks, retain all original owners, and build a separate revocation/commit ordering before exposing any product jump path.

