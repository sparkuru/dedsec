# SSH Stop, Cancellation and Ownership

Consolidated contracts for STOP admission, cancellation, owner retention and result delivery. Shared invariants are in [ssh-guide.md](./ssh-guide.md).

## 目录

- [Native STOP admission](#native-stop-admission)
- [Terminal stop intent](#terminal-stop-intent)
- [Session cancellation](#session-cancellation)
- [Shared-view cancellation](#shared-view-cancellation)
- [Vault and view revocation](#vault-and-view-revocation)
- [Connector unstarted retirement](#connector-unstarted-retirement)
- [Started material admission](#started-material-admission)
- [Connection result delivery](#connection-result-delivery)
- [Terminal output cancellation](#terminal-output-cancellation)
- [View-borrow ownership](#view-borrow-ownership)

## Native STOP admission

### 1. Scope / Trigger

A shared connection STOP can be published before native generation invalidation begins. An old native generation alone therefore cannot decide whether a later credential or wire effect is admissible. This contract orders the selected Java, JNI and native boundaries below against the original connection's STOP; it does not establish complete session, view, vault or trust-write revocation.

### 2. Signatures

Production `SshPasswordConnector` supplies its exact `SshSessionOwner.Cancellation` to each root and hop `SshNativeCallbackAdapter.bind(...)`. Its private `onNativeEffectAdmission()` performs only the same nonblocking `Cancellation.admitTerminalIo()` CAS used by STOP. `ctos_ssh_callback_client_claim_scoped_effect(...)` returns the claimed target's admission function and context to the owning native client; `ctos_ssh_native_client_admit_input_copy(...)` exposes an owner-thread admission for JNI credential input. `AppSecrets.SshStopCopyGuard` covers the selected Java copy; its child specialization `SshSecretCopyGuard` retains the existing native generation permit.

### 3. Contracts

The native client retains the exact callback target only while it owns the callback claim. Production JNI requires the Java admission method at callback creation. The admission method must never take application, callback, session or vault locks, invoke another JNI entry, or perform I/O. JNI invokes that method with the original attached environment and target; a false result or exception denies the effect. After native callback close succeeds the client clears its borrowed function and context before further cleanup.

For a guarded child or wire effect, acquire and check the existing native generation/deadline first, then perform the shared STOP CAS before the bounded effect. Denial releases the acquired native permit. For direct or otherwise unguarded wire operations, the same STOP CAS precedes the local effect without inventing a native-generation guarantee. A STOP that wins the CAS denies that effect; an effect admitted first may physically complete later. A single admission is not reusable for the next copy, packet or socket call.

The selected password/key paths admit the final Java credential copy, the JNI selected-byte copy and the native output copy. Explicit password and keyboard answers have separate Java and JNI input-copy admissions, and native password/KBI packet construction is admitted again. Native private-key passphrase copying, key-buffer creation, parsing, signing and packet construction also use separate STOP admissions. Wire sends, guarded relay transfers, selected authentication service/discovery, child keyboard-interactive service/discovery and answer sends, child private-key sends, and jump opening use their applicable original guards plus this STOP admission. Rejected owned buffers remain with their existing cleanup owners and are wiped by their original `finally` / cleanup paths.

Child keyboard-interactive and private-key authentication use the same guarded wire-effect admission as the selected password path: the Java owner captures the exact jump generation, native validates it against the pinned child/parent wire pair, acquires the process-wide permit around each protected send (service, discovery, KBI request/answer, private-key request), and releases it before returning. A deferred jump key phrase is presented through one KEY_PASSPHRASE mailbox bound to that hop; the answer is installed only for the exact role/host/KEX, the prompt stage is metadata-guarded, and the prompt cannot save a credential because the managed view is already open. A not-started marker is retried only by the resource that owns it. Continue/discovered keyboard transitions remain unavailable on jump hops because a per-hop plan carries one credential and no continuation.

Session liveness and changed-host diagnostic publication also consult the original shared STOP so an effect rejected by that STOP is not turned into an unrelated native I/O failure merely because independent session invalidation has not yet completed. Existing uncertain-commit precedence and independently admitted cleanup remain separate.

`Cancellation.liveForJumpEffect()` is a non-locking `AtomicInteger` STOP snapshot. `Cancellation.cancel()` publishes STOP before entering its monitor and waiting for native invalidation; once that publication has occurred, this snapshot must not wait for that monitor to be released. A true result is only a point-in-time observation, not a permit: later protected effects still need their own connection-specific STOP CAS and applicable native generation/deadline checks. The native generation is process-wide, not a per-connection identifier. This does not guarantee nonblocking execution of surrounding ledger, vault, view, callback, session or native operations, nor does it guarantee that `requestStop()` publishes STOP immediately before obtaining its owner monitor.

These admissions are specific to the shared product STOP; independent callback/session/vault cancellation, native unconfirmed cleanup, pre-admission temporary material, all persistent trust and credential writes, and creation-time/whole-chain cleanup remain separate obligations. The direct root path is not thereby covered by the child native generation fence. Native-only and old test-only JNI targets without an admission callback have no Java STOP owner; they are not evidence of product STOP protection. Standalone Java binding overloads create independent cancellation for isolated callers and must not substitute for the connector's shared instance.

### 4. Validation & Error Matrix

| Condition | Required behavior |
| --- | --- |
| STOP wins before an enumerated final admission | Deny that copy, packet, signature or wire effect; preserve exact cleanup owner |
| Effect wins before STOP | That one operation may finish later; later operations need fresh admission |
| Native generation permit acquired, then STOP wins | Deny and release that permit; do not infer callback or session destruction |
| STOP is already published while `Cancellation` monitor is held for native drain | `liveForJumpEffect()` reads the STOP snapshot without waiting for that monitor; subsequent effects still require their own admission |
| JNI method is missing in a production callback or admission throws | Fail closed; never use a generic receiver as a product grant |
| Callback close succeeds, later client cleanup fails | Forget the borrowed target; retain the original native client for its own cleanup retry |
| Independent view/session/vault invalidation or trust commit races | Use its own contract; shared STOP CAS is not a replacement |

### 5. Good / Base / Bad Cases

Good: STOP is visible while native invalidation is blocked; the real product callback denies a later child password or wire permit. Base: an admitted copy finishes and the next effect independently rechecks. Bad: equate a native generation snapshot or an earlier Java liveness check with final shared STOP admission.

### 6. Tests Required

Use the real production Java/JNI adapter and native clients with barriers immediately before the relevant root and child effects; exercise STOP before and after admission, in-flight generation drain, JNI reentry and error, close/retry with exact ownership, and real isolated encrypted peers. Verify the no-STOP direct, KBI and private-key paths and retain Android/device results separately. The user authorized local verification on 2026-11-27; distinguish checks actually run from the earlier unverified implementation.

The [2026-11-27 local verification](../../../design/verification.md#20261127-ssh-shared-stop-verification) covers the exact shared production callback for root discovery and three child credential/packet boundaries, callback target isolation and exceptions, independent cleanup fixtures, and no-STOP product direct and single-jump password paths. It does not establish every in-flight admission race or product JNI KBI/private-key combination; native-only synthetic coverage and Android/device behavior remain separate.

For the non-locking STOP snapshot, use a controlled monitor barrier: publish STOP while the `Cancellation` monitor remains held, then prove a concurrent `liveForJumpEffect()` reads false before the monitor is released. Also verify the no-STOP true case and that STOP after a true snapshot still denies a later final STOP admission. A monitor-only JVM fixture does not prove the complete JNI drain or whole jump route is nonblocking.

The host test fixture may use the existing post-admission `test_before_jump_send` point for a jump `CHANNEL_OPEN` barrier without adding a product admission hook. The 2026-11-30 mode 132 proves that an admitted send is blocked after admission, STOP is published, and the admitted send then safely fails while a later `beginJump` is denied; this covers only that jump-send path. The 2026-12-02 `CTOS_SSH_NATIVE_TEST_HOOKS` selected-credential and password-packet post-admission hooks extend this to root/child credential copy (modes 133/134); the password-packet path is implemented but not yet separately exercised as an admitted-before-STOP case. These are test-build hooks, not production admission behavior, and do not prove multi-hop mixture or Android lifecycle.

### 7. Wrong vs Correct

Wrong: acquire the old global native generation and assume Java STOP cannot already be published. Correct: under the original target lifetime, order each selected effect with the same connection-specific STOP CAS while preserving the separate native generation and cleanup contracts.

## Terminal stop intent

### 1. Scope / Trigger

A Stop, screen lock, connector cancellation or terminal failure can encounter a JNI effect-invalidation exception before the native invalidation is confirmed. This contract orders local terminal I/O, connection-result publication and unattached owner cleanup against the stop request. It does not establish safe cleanup inside a partially constructed native session, every per-hop owner or a shared view.

### 2. Signatures

`SshSessionOwner.Cancellation.stopRequested()` and `getAsBoolean()` report the monotonic local stop request; neither proves native invalidation or resource release. `externalStopRequested()` distinguishes a user/service/screen-lock cause from a factory-internal close stop; `stopCode()`/`stopReason()` report the first external cause, not an internal close. `admitOutput()`, `admitTerminalIo()` and `admitFactoryStart()` order local admissions against any stop request. `admitUnattachedCleanup()` separately orders outer owner cleanup against the same request and the confirmed end of its native invalidation. `SshTerminalSession.requestCancel()` signals the exact terminal port; `requestCancelInternal()` does the same for a factory close without claiming an external cause; `stop()` is the owner's cleanup turn and does not repeat an already requested cancellation. `Port.closeRetryable(Throwable)` is true only when that exact port reports either that the failed step performed no effect (`SshCleanupNotStarted`) or that the exact resource contract keeps the failed stage pending and permits same-owner retry (`SshCleanupRetryable`). Both markers carry the exact resource owner and are never generic retry permits.

### 3. Contracts

Publish the stop request atomically before attempting native invalidation. A new local terminal begin, status, write, resize, step, read, output event or replay snapshot must win an admission against that request. An action admitted first may physically finish later; do not hold the admission primitive across JNI, port callbacks, scheduling or listeners. Queued input not yet delivered is wiped by the original terminal owner.

A native begin or end exception leaves its outcome unknown. Retain that fact independently of the cancellation bit, do not repeat the uncertain begin/end, and deny new local admissions. A terminal close that observes its own shared invalidation or port cancellation as unconfirmed must retain the port and owner. The native port attempts initial cancellation once per terminal. A chain result containing only exact-session checked pre-begin refusals and optionally callback-only failures permits up to three failed retry rounds on the original owner after shared invalidation completes; each retry touches only sessions whose begin explicitly did not occur. An exact session whose independent cancellation or close is in progress is instead waited for at 100 ms intervals without consuming that budget. After exhaustion retain the owner and report cleanup pending; a later `requestCancel()` may start a new bounded round. The owner's queued `stop()` for an already cancelled terminal must not reset the budget. Any thrown or mixed unknown result remains unconfirmed and is never retried. The actual native port may continue with its independently retryable owner-thread close when every remaining cancellation failure is solely `SSH_CALLBACK_NATIVE` from callback cancellation, with no nested cause or other suppressed failure; that outcome is cleanup-only, not confirmed cancellation.

The terminal uses a short port-close lock and the same `Cancellation.admitTerminalIo()` CAS that is ordered with Stop publication. If close is admitted first, an arriving initial port cancellation is deferred without entering session JNI. A successfully returned whole `port.close()` including its resources settles that deferred cancellation and is never repeated. A failed close is unconfirmed if Stop won after that close was admitted and before its failure was settled; retain the terminal owner and do not retry the port or issue a session cancellation. A close admitted only after shared invalidation and port cancellation were confirmed retains the existing same-owner failure retry. Do not hold the port-close lock over JNI, factory cleanup or scheduler callbacks. After a successful close, a second shared CAS is the logical close-completion point if Stop has not won; if Stop wins first, wait for shared invalidation and port cancellation before publishing closure and release. Once close completion wins, its publication may physically follow a later Stop.

Production `factory.close()` publishes Stop as an internal close; that bit still fences all I/O, but is not an external cause. If the close then fails with an ordinary exception, the result remains conservatively unconfirmed even without a user-initiated Stop. A close may instead fail with `SshCleanupNotStarted`, which means that exact step checked its preconditions and performed no effect. After shared invalidation is complete, the original terminal owner may retry such a close at most three times; confirmed chain/resource stages are skipped, and unknown stages are never repeated. Exhaustion records unconfirmed cleanup and retains the owner. This does not prove a native leak, successful cleanup, or that other resource-specific unknown failures are recoverable.

An unattached cleanup admitted before Stop may finish; a later attempt must wait for confirmed invalidation and must retain the original session and factory on an unknown result. A pending cleanup state is published at most once per owner and is not replaced by a later failed/screen-lock state while cleanup is pending. A queued pending event that observes release is discarded; an event already admitted may finish afterwards. If shared cancellation throws, schedule the terminal's owner-thread cleanup check without repeating unknown JNI. Snapshot screen-lock/service-start result ordering before that call and retain a possible trust-write result until the factory returns.

The shared state records Stop itself plus whether it came from an external ordinary Stop, screen lock, service rejection or a factory-internal close. The first external cause is preserved even when its reason bits are ordinary; a later external screen/service event may set the external-cause bit but must not replace that first cause. An internal close STOP does not set the external bit and must not become a user cancel in the terminal; it still performs the same native invalidation and I/O fencing. If an external event arrives after the internal STOP, its reason must remain visible. A factory that never obtained admission can complete the connection result without waiting for unconfirmed cleanup.

A resource may declare a failed close stage same-owner retryable only when its own contract keeps that exact stage pending and skips already confirmed stages. Sticky unknown, invalidation uncertainty, link/callback uncertainty and failures whose prior effect is not tracked must remain ordinary unconfirmed failures. A marker never authorizes a different resource, another connection, a later generation or an unbounded retry loop. When synchronous shell confirmation returns a fixed credential-save failure, retain it separately from cleanup-pending UI; preserve an explicit `VAULT_COMMIT_UNCERTAIN` even without tracked automatic saving. A native invalidation still draining is not an unknown failure: wait or schedule an owner-thread recheck. If its outcome becomes unconfirmed and cleanup cannot safely continue, report the retained error or applicable stop reason while preserving the owner. A normally retryable close retains its existing result until that close finishes. Preserve the existing screen/service deferred-result contract, including its tracked-save ordering.

Before completing a running connection future and before the connector hands off a live shell, each path takes a fresh local admission against Stop. The connector also orders its own unstarted create against Stop and retirement; an already admitted outer owner remains separately responsible for cleanup. See [connector retirement](ssh-stop-ownership.md). An admission that wins may physically finish after Stop; these checks do not drain in-flight operations. Trust confirmation also rejects a preceding stop request; see the separate [trust acknowledgement contract](ssh-trust.md). The session's internal creation failure cleanup, independently invoked callback/lease cancellation, native effects already in flight and Android service lifecycle retain separate unresolved obligations. Vault invalidation failure now wipes its local key and retains unconfirmed ownership, but can still leave an independent native lease active; see [vault revocation](ssh-stop-ownership.md). The bridge catches its result-path cancellation and lock exceptions before a single reply attempt, whose delivery is not guaranteed; see [connection result delivery](ssh-stop-ownership.md). Do not use local admissions as trust-write or first-use authorization.

### 4. Validation & Error Matrix

| Condition | Required behavior |
| --- | --- |
| Stop wins before a terminal I/O or output admission | Deny that admission; wipe queued terminal input |
| Factory internal close publishes STOP | Fence I/O and invalidate as usual, but do not set the external-cause bit or publish a user cancel |
| External screen/service event arrives after an internal close STOP | External cause remains visible; first external reason is reported |
| First external cause is ordinary, then screen lock arrives | Keep `SSH_CANCELLED`; do not upgrade the first external cause |
| External service cause arrives before an internal close STOP | Keep `SSH_SERVICE_START`; internal bit does not replace it |
| I/O admission wins before Stop | That one call may finish; the next admission must be denied |
| Native begin or end throws before terminal close is admitted | Record unknown once; repeated cancel does not repeat JNI; terminal port and owner stay retained |
| Stop wins before unattached cleanup or connection/handoff admission | Retain an unconfirmed original owner; reject later connection success |
| Earlier unattached close wins before Stop | That close may finish; if it fails, its next attempt must respect the unconfirmed Stop |
| A cleanup-pending publication precedes screen lock or a late failure | Keep one pending event until a confirmed release; a queued event that observes release is discarded |
| Synchronous credential-save confirmation has exited with an error | Preserve its fixed error, including uncertain commit; finish only at confirmed cleanup or an unconfirmed failure boundary |
| Native port reports only callback-native cancellation failures | Permit the separate retryable native close; do not call cancellation confirmed |
| Native port reports only checked pre-begin refusals, optionally with callback-only failures | Retry the exact refused sessions on the owner; if a selected session has a later operation in flight, wait without spending budget |
| Initial cancellation reaches a port whose close is already admitted | Defer session JNI; settle only after the entire port and resources close or an unknown failure is recorded |
| Stop wins while the admitted port close subsequently fails with an ordinary exception | Retain the exact owner, report cleanup pending and do not repeat port close or enter session cancellation |
| Factory-internal Stop plus an exact `SshCleanupNotStarted` close result | Retry only that port and its still-unstarted stages on the original owner, at most three times; completed stages are not repeated |
| Factory-internal Stop plus an exact `SshCleanupRetryable` close result | Retry the declared failed stage on the same owner, at most three times; already confirmed stages are skipped |
| Persistent `SshCleanupNotStarted` or `SshCleanupRetryable` results exhaust the close budget | Record unconfirmed cleanup, retain the owner and stop retrying |
| A close failure is not an exact not-started result | Never convert an exception code or a timeout snapshot into retry authority |
| Stop and port cancellation were confirmed before close was admitted | Keep the previous same-owner retry for a close failure |
| Port close succeeds before completion is ordered against Stop | Never repeat the port close; either completion wins the shared CAS or a prior Stop must settle before release |
| Three retry rounds again report checked refusal | Keep the owner; a later external Stop can request a new bounded round |
| Owner's queued `stop()` follows the same external Stop | Continue cleanup without resetting that Stop's retry budget |
| Port cancellation has another or mixed failure | Do not release the terminal owner or repeat an uncertain cancellation |
| Stop and port cancellation succeed | Close on the original owner and release only after normal close/acknowledgement |
| No cancellation and normal remote close | Preserve the existing drain, close and release behavior |

### 5. Good / Base / Bad Cases

Good: a stop wins between an admitted write and the next step; the write may complete and the step is denied. Base: a normal stop cancels the port, then the owner closes and releases it. Bad: an exception in native begin leaves a queued write runnable or causes an unconfirmed port to be closed.

### 6. Tests Required

Use the actual terminal controller and shared cancellation state with a fake port and controlled scheduling. Cover queued input, resize, output/snapshot admission, start, running/future handoff on both sides of Stop, a write admitted before stop, cleanup, ordered screen-lock events and the no-stop path. Use the real host test JNI in isolated JVMs to inject legacy begin failure and begin/end uncertainty; assert no repeated uncertain JNI, no premature factory close or owner release, and no new fake-port effects. Exercise a returned real native session separately from the fake factory. These checks are not Android ART or remote-server evidence.

For checked pre-begin retry, cover the exact root/child session, three failed owner retry rounds, a subsequent external request, owner `stop()` following the same request, a separately in-flight cancellation, and multi-hop mixtures with unknown and callback-only outcomes. Assert the original owner and descriptors remain until confirmed reverse cleanup; a fault-injected `-1` or callback token is not evidence that production JNI generated it. The [local results](../../../design/verification.md#20261127-ssh-terminal-session-cancel-retry) distinguish the synthetic host fixture from Android Service and device execution.

For the later close/cancel increment, use deterministic barriers on both sides of port and session close: Stop first, close first with success, Stop during close before a close failure but before session cancellation enters, exceptions after native close, concurrent independent cancellation, and mixed unknown per-hop outcomes. Count JNI cancellation, port/resource close, output acknowledgements and release; cover factory-close same-thread Stop reentry, ordinary failure after confirmed Stop, exact not-started retry with completed-stage skipping, and close-budget exhaustion. Include shared invalidation begin/end unknown and completion-CAS-before/after-Stop order. These are required future checks; implementation and static review alone are not runtime evidence.

### 7. Wrong vs Correct

Wrong: set a local cancelled bit after the JNI call and treat an exception or a subsequent no-op as confirmed native cleanup. Correct: order local admission against a prior monotonic stop intent and retain the exact terminal owner whenever cancellation is unconfirmed.

## Session cancellation

### 1. Scope / Trigger

Each direct or jump SSH session owns its native client and callback. A cancellation JNI error, concurrent callback cancellation or already admitted close must not be mistaken for confirmed invalidation or permission to destroy that client. This contract concerns an existing Java session; it does not make the connector's partially constructed session or trust write atomic with its outer cancellation.

### 2. Signatures

`SshNativeSession.cancel()` is cross-thread. `close()`, internal child-owner close, and `TerminalChain.retryCancellationForTerminal()` remain on the original session owner. Checked native effect begin returns `-1` only when no invalidation began, `0` when no fence exists, and `1` when begin completed; an exception is unknown. The current production JNI implementation returns `1`; the explicit `-1` is exercised by test hooks and is not an observed production failure.

### 3. Contracts

Under the session state monitor, mark cancellation requested before starting native invalidation and reserve the cancellation attempt. Deny normal session I/O immediately through the existing cancellation checks. Run the native begin/end and callback cancellation without holding that monitor; another cancel or close must not enter the same unfinished attempt. A checked `-1` is retryable by the same session and blocks a fresh close until resolved. Its private typed failure identifies the exact session; the terminal chain may retry only the sessions captured by that checked outcome, after atomically reserving each attempt. The first terminal cancellation may also select the exact session whose independently admitted cancellation or close is still in progress; wait without consuming a failed-retry budget, then recheck that same session's actual result. A thrown begin/end, invalid status, or unconfirmed callback cleanup is sticky: do not repeat the uncertain operation, close the native client, release its callback/view/role, or report destruction.

When cancellation remains in progress, explicitly unstarted, unknown, or is cleanup-only after callback native failure, `step()` must return the fixed cancellation error before entering JNI: the native cancelled-step path can itself abort a handed-off candidate. After confirmed cancellation, the existing cancelled-step behavior remains available.

An isolated `SSH_CALLBACK_NATIVE` from the actual callback cancellation, without a cause or other suppressed errors, allows the independent owner-thread close path. It does not establish successful callback cancellation. A confirmed cancellation is idempotent.

Close must reserve its attempt under the same monitor before calling native or callback cleanup outside the monitor. If terminal cancellation observes that reservation, mark local cancellation and wait for the whole admitted close, including callback, role, view and tombstone, even when native close already succeeded. If that colliding close throws, record a sticky unconfirmed result before clearing its in-progress marker; do not retry cancellation or close, and do not use a child's `closed()` shortcut to release its jump owner. A close failure already settled before terminal cancellation registers a collision follows the existing non-colliding rules. Direct `cancel()` keeps its pending exception contract, including requiring cancellation to be resolved before retrying a failed prior close. Normal close failures without a terminal collision remain retryable on the same owner. Native close, callback/role release and view retirement remain ordered and independently tracked as before.

A close that is blocked by structural ownership (an unclosed jump child) or by an independent cancellation/close still in progress performs no effect and throws `SshCleanupNotStarted` bound to that exact session. A failed native client close or tombstone destroy that the same session keeps pending may instead throw `SshCleanupRetryable`; the session still skips any stage it already confirmed. Neither marker authorizes retry of callback release, role/view retirement or another resource whose prior result is unknown. A previously unconfirmed terminal collision, unknown cancellation and unknown callback cleanup remain ordinary `SSH_SESSION_CLEANUP` failures and are never converted to a retry permit.

This tracks callback cancellation invoked through this session; a separate direct callback cancellation is not atomically joined to the session close admission. The shared stop request is now locally visible before native begin, but that does not prove this session's own invalidation or release. This contract does not automatically revoke the shared public lease, drain an already admitted native effect, prove Android lifecycle, or authorize trust persistence. The chain owner must still preserve its own child/relay and parent ownership.

### 4. Validation & Error Matrix

| Condition | Required behavior |
| --- | --- |
| Cancel begins before session close | Mark local cancel; deny later session I/O and close until its attempt resolves |
| Checked begin returns `-1` | Retain the client and allow same-session cancellation retry |
| Terminal chain receives checked refusals for multiple sessions | Retry only those exact sessions on their owner; any mixed unknown failure prevents terminal retry and retains the chain |
| A separate cancellation is still running for a session already selected by checked `-1` | Wait for its result without consuming a failed-retry round or releasing the owner |
| Initial terminal cancellation encounters an admitted close or another cancellation | Wait for that exact session without spending checked-refusal budget; do not perform concurrent JNI cancellation |
| Terminal cancellation observes an admitted close that subsequently throws | Retain the session and jump owner as unconfirmed, including after native close or tombstone destruction; do not repeat the uncertain operation |
| Begin/end or callback cleanup is unknown | Retain the exact client, callback, role and view; never repeat the uncertain call |
| Only callback native cancellation reports failure | Permit separately retryable native close; do not claim cancellation succeeded |
| Close wins before cancel | Report pending cancellation; permit that admitted close to finish |
| Earlier close fails with native client still open and only direct `cancel()` collided | Require the pending cancellation before retrying close; a terminal collision uses the sticky rule above |
| No cancellation and ordinary close failure | Preserve original same-owner cleanup retry |
| Close blocked by an unclosed jump child or another in-progress cancellation/close | Throw the exact-owner not-started result; perform no native close, release or destroy |
| Native client close or tombstone destroy fails while its stage remains pending | Throw the exact-owner retryable result; skip already confirmed stages on retry |
| Prior collision, cancellation, callback cleanup or link-level failure is unconfirmed | Use the ordinary unconfirmed failure; never throw a retryable result |
| Prior terminal collision, cancellation or callback cleanup is unconfirmed | Keep the existing unconfirmed `SSH_SESSION_CLEANUP`; never report not-started |

### 5. Good / Base / Bad Cases

Good: an explicitly unstarted invalidation is retried by the same session, then the client closes. Base: callback-native cancellation failure keeps the ordinary close path. Bad: retry a native begin whose prior result is unknown and then free its client as if cancellation were confirmed.

### 6. Tests Required

Use controlled JVM barriers for callback cancel versus close and close versus cancel, including a failed earlier close and existing reverse cleanup. Inject checked pre-begin, unknown begin before/after, end before/after and callback invalidation faults through real host JNI with an actual session in isolated JVMs; assert local cancellation, no uncertain retry, exact descriptor/owner retention, and successful retry only for explicitly unstarted begin. Keep Android and real-server claims separate.

For terminal-mediated retry, cover the original owner, the three-round budget and later external Stop, a previously selected session whose independent cancellation is still draining, and mixed per-hop outcomes. A typed checked refusal must never turn an exception or another hop's unknown outcome into retry authority. The [local results](../../../design/verification.md#20261127-ssh-terminal-session-cancel-retry) describe which failures are test-injected and do not claim device execution.

### 7. Wrong vs Correct

Wrong: a thrown JNI invalidation means no native mutation, or an outer terminal flag proves each hop is safe to destroy. Correct: track each session's own attempt and close admission, distinguish callback-only failures from unknown native state, and retain its original owner until cleanup is safe.

## Shared-view cancellation

### 1. Scope / Trigger

An SSH jump chain shares one managed public-file lease across independently owned session bindings. Its Java shared owner must reject new use and retain the exact lease when its own cancellation, underlying revoke, or close cannot be confirmed. This contract does not itself resolve per-session cancellation or partially constructed native sessions.

### 2. Signatures

`SshSharedPublicView.cancel()` may be called across threads. `issue()`, `seal()` and `close()` retain their original owner-thread rules. The checked native invalidation begin returns `-1` for confirmed no begin, `0` for no active fence, and `1` for a begun invalidation; a thrown exception does not establish its native outcome.

### 3. Contracts

Before invoking native invalidation, mark the shared owner sealed and locally cancelled under its existing monitor. Existing bindings must then report inactive and new issuance must fail. Perform native begin/end and the following underlying lease revoke outside that monitor; the native begin can wait for already admitted effects, so holding the shared monitor while it drains can block their completion. Track these operations separately. A `-1` result is explicitly pre-begin and permits the same owner to retry cancellation. A thrown begin/end exception or invalid return is unknown: retain the original owner and never repeat that uncertain native operation. A revoke exception is independently unknown and must not be retried or treated as a completed revoke, except for the exact `SshCleanupNotStartedRuntime` from the underlying lease's own checked `-1`: that returns the shared owner to `CANCEL_RETRYABLE` with no confirmed revoke.

`close()` keeps the original pending-binding and owner checks, additionally rejecting while cancellation or revoke is pending, retryable or unknown. Mark close admission under the same monitor before calling the source outside the lock. A cancellation arriving after close admission may mark local cancellation and report the in-progress close; that earlier close may physically finish afterwards. If it fails with a typed `VaultException`, its existing same-owner retry remains available after any pending cancellation is resolved. An unchecked close failure has an unknown result and cannot be silently retried. Cancellation after a confirmed close is idempotent.

Binding retirement and failed unadopted-open abort remain independently possible after local cancellation; they do not prove that native borrow destruction or the shared lease has completed. The lock-order test concerns this shared monitor and a fake source; it does not prove that every lock inside the real lease or an independently invoked lease revocation is safe. Do not equate the local Java flag or this owner with a successful native revoke, an ancestor-chain effect fence or a trust-write authorization.

### 4. Validation & Error Matrix

| Condition | Required behavior |
| --- | --- |
| Cancellation begins | Existing bindings become locally inactive and new issuance is denied |
| Checked begin returns `-1` | Keep lease; permit cancellation retry; deny close until resolved |
| Begin/end throws or returns an invalid status | Keep original lease; do not retry the uncertain operation or close |
| Underlying revoke is in progress or throws | Reject close; do not invoke the same uncertain revoke twice |
| Underlying revoke reports its exact checked `-1` marker | Return to `CANCEL_RETRYABLE`; keep the lease active and allow the same owner to retry |
| Close was admitted before cancellation | Report cancellation as pending; let that admitted close finish without a concurrent revoke |
| Normal cancellation and all bindings retired | Revoke once, then permit exact owner close |
| Typed source-close failure with no unresolved cancellation | Preserve existing same-owner close retry |

### 5. Good / Base / Bad Cases

Good: a checked pre-begin failure fences local bindings, then the original owner retries and revokes the lease. Base: normal cancellation revokes once and waits for every binding to retire. Bad: an unknown JNI result is treated as no begin and a later close destroys the original lease.

### 6. Tests Required

Use controlled Java barriers for revoke/close and close/cancel ordering, local binding liveness, idempotence and typed close retry. With real host test JNI in isolated JVMs inject checked pre-begin failure, unknown begin before/after, end before/after and underlying revoke failure; check no duplicate unknown invalidator, no source close or release, and valid same-owner retry for the explicit pre-begin case. Existing terminal, known-host jump, full JVM and release checks remain separate from Android device validation.

### 7. Wrong vs Correct

Wrong: treat a thrown JNI call as proof no native effect occurred, or release a lease merely because its Java flag was cleared. Correct: fence local use first, distinguish explicitly retryable from unknown effects, and retain the exact shared owner until its operations are confirmed.

## Vault and view revocation

### 1. Scope / Trigger

A vault lock, background transition or trust epoch change can fail while the shared native effect guard or an attached SSH public-file view is being revoked. Preserve Java key/epoch invalidation and the exact original owner without treating an unknown JNI outcome as successful native cleanup. This contract does not establish full SSH chain cancellation or MethodChannel result delivery.

### 2. Signatures

`VaultSession.lock()`, `foreground(false)` and `advanceTrustEpoch(...)` use the checked effect begin. `VaultSession.Revocation.revocationConfirmed()` defaults to false; the real `SshPublicFileLease` returns true only after the native handle accepts revocation. `denyNewUseAfterFailure()` defaults to no-op; the real lease implements it as a nonblocking, one-way local gate. `SshPublicFileLease.revoke()` propagates unconfirmed cleanup; a checked `-1` uses `SshCleanupNotStartedRuntime` (`SSH_FILE_VIEW`) because `Revocation.revoke()` cannot declare a checked exception, while `close()` retains its typed checked `SshCleanupNotStarted`/`SSH_FILE_VIEW` result for that not-started case and `unavailable()` for an unconfirmed destroy or denied cleanup. `VaultOperation.cancel()` and `retire()` return whether the operation's own cleanup and exact lease revocation are confirmed; `cleanupUnconfirmed()` exposes a retained unknown.

### 3. Contracts

On the normal path, keep the existing session monitor and native effect ordering: a successful begin drains already admitted effects before the protected change; pair only a confirmed begin with one end. If begin, end, or the exact attached revocation fails, erase the session key and advance the epoch once for that failure, retain the original revocation, and deny unlocking or replacement while unresolved. An explicit checked outer `-1` means begin did not occur and permits retry by the same session. An exception or invalid status is unknown; do not repeat that begin/end or the unconfirmed owner revoke. A nested failure must still end any separately confirmed outer begin exactly once.

Background-transition failure also records the background state. Trust-epoch failure locks locally rather than leaving the old key usable. A native lease revokes Java use locally, retains its token on unconfirmed begin/end/destroy, and reports destroy failure to shared owners. Its own checked `-1` means native invalidation did not begin: keep the lease active and its token, do not set `cleanupFailed`, and allow the same owner to retry the exact revoke. `VaultSession.invalidate()` recognizes only this exact attached-owner marker as `unstarted`, keeps the revocation and `invalidationRetryable`, and permits a later `lock()` retry; other owner markers and begin/end exceptions remain unknown. `revocationConfirmed()` waits for a concurrent real lease revoke on the existing session-to-lease lock order. This wait distinguishes an in-flight revoke from a returned unknown result; do not infer a broader lock-order proof.

For an unknown outer begin/end or attached revoke result, the session publishes local denial on the exact retained lease. New checks by that real lease's `active()`, `nativeToken()` and `summary()` reject use; an unconfirmed lease's own subsequent `revoke()`/`close()` must stop before that lease enters native cleanup. If revocation was already confirmed, repeated lease cleanup may return without JNI. This gate is not set for the outer checked `-1`, whose original session retains its existing retry path. A failure in the local denial callback is suppressed behind the original failure, and an already begun outer invalidation is still ended once. The gate is not an acknowledgement of native revocation and does not clear its token.

Native destroy acceptance prevents new borrows but can leave existing borrows holding the backing. It is not proof of physical release. A call admitted before local denial can finish afterward; previously issued native tokens, existing native borrows and effects not ordered by this Java gate are not revoked by it.

`VaultOperation.cancel()` publishes its local cancellation before entering its own effect invalidation. A bound operation attempts the shared begin/end and the exact attached lease revoke at most once per operation. If any of those steps throws, the operation records an unconfirmed result, retains the exact lease and is never retried for that native step; the same applies to a failed `retire()` lease revoke. Its confirmed return permits registry removal, while an unconfirmed result keeps the entry through operation pruning, session lock and successful mutation cleanup. This gate does not revoke an effect already admitted, does not prove the global invalidation count was restored after an unknown begin, and does not protect independent role/view or full-chain cleanup.

If an actual store reports `VAULT_COMMIT_UNCERTAIN`, keep that result as the primary error even when session lock or independent preview cleanup throws. Retain the operation registry when lock is unconfirmed, and do not retry unknown native cleanup while preserving the receipt.

For an uncertain SSH result, `AppSecrets.lockForUncertainSshResult()` captures the exact published preview under the session monitor, calls the existing lock and marks that preview invalid even when lock throws. It releases the session monitor before acquiring the AppSecrets monitor and closes only that same preview. An import already using it retains cleanup ownership until its own `finally`; all preview-retirement entrances defer physical close while that import is in use. Synchronous nested preview or import of that in-use preview returns `BUSY`. Unpublished preview work retains and eventually clears its own verified material; a later replacement must not be retired by an earlier lock. Waiting for native drain or an in-use import can delay the result.

`cleanupInvalidatedContexts()` orders its epoch snapshot, unconfirmed invalidation check and stale-operation removal under the session monitor. Unknown invalidation and explicitly unstarted invalidation awaiting the original owner's retry both retain operations. The helper does not establish native release, and explicit `cancelOperation` or other registry-clearing paths remain separate obligations.

### 4. Validation & Error Matrix

| Condition | Required behavior |
| --- | --- |
| Outer checked begin returns `-1` | Erase key, retain owner and the real lease's prior local state, and permit same-session explicit retry |
| Begin/end throws or has invalid result | Erase key, retain owner, publish real lease's local gate and prohibit that owner's repeated uncertain JNI |
| Attached revoke throws or lacks confirmation | Preserve exact lease, publish its local gate and reject unlock/replacement |
| Attached lease begin returns checked `-1` | Keep lease active and token, throw the exact-owner not-started marker; a later same-owner revoke/lock may retry |
| Lease gate is published, no native acknowledgement | Later Java lease checks and its own cleanup reject; preserve the token and do not enter its cleanup JNI |
| Lease gate is published after confirmed revocation | Later lease cleanup may return idempotently without JNI; retain the distinct confirmation state |
| Lease revoke is still running | Order confirmation behind that revoke; do not infer unknown from its transient inactive state |
| Native handle destroy returns false or throws | Report failure to the shared owner, retain the token, and do not repeat the unknown destroy |
| Store reports uncertain while lock fails | Preserve uncertain receipt and its cleanup cause; retain registered operations |
| Operation cancel/retire cleanup throws or is unknown | Publish local cancellation, retain the exact lease, do not repeat its begin/end or revoke, and keep the operation registered |
| Revocation accepted with outstanding borrows | Do not claim physical backing is already released |

### 5. Good / Base / Bad Cases

Good: checked begin explicitly did not run, the original session retries, and the same lease confirms revocation. Base: a normal lock drains the admitted native effect and invalidates key and view. Bad: a JNI exception is assumed to mean no native mutation, so the caller retries it or discards its original owner.

### 6. Tests Required

Use controlled JVM barriers for a concurrent revoke versus lock and replacement, retryable outer begin and attached-lease begin, unknown begin/end, nested failures, foreground and trust-epoch failures, and retention of the exact lease and operation registry. Verify exception/suppressed ordering, gate publication, already-admitted calls and the checked `-1` retry for both the outer session and the attached lease. Run actual host JNI in isolated JVMs for begin/end before and after native mutation and for native destroy before/after failure; assert the original key is wiped, the real lease denies later Java admission and its own uncertain cleanup is not repeated, and an unconfirmed token/owner is retained. Shared cancellation must not report success; independent `VaultOperation` JNI needs its own evidence. Verify that an operation whose bound begin/end or lease revoke throws is locally cancelled before the call, is not re-entered by later cancel/retire calls, and remains in the registry until a confirmed cleanup. Include a native effect drain and a successful real lease reopen with no outstanding borrow. Exercise a real encrypted vault with an explicitly identified memory store for the uncertain receipt. Keep fake view/store, host JNI, Android lifecycle and real-server evidence separate.

### 7. Wrong vs Correct

Wrong: `active == false`, an idempotent destroy call, or a caught JNI error proves physical lease destruction. Correct: distinguish local denial, confirmed native revocation, outstanding borrows and unknown ownership; retain each exact owner until the relevant operation is confirmed.

## Connector unstarted retirement

### 1. Scope / Trigger

An SSH connector owns constructor-created password or passphrase material before `create()` enters. A bridge rejection, cancellation failure, or already-published STOP can race the service owner admitting that factory. Retire only material that the connector has not transferred to an entered creation; this contract does not complete started-connector cancellation or all bridge results.

### 2. Signatures

`SshPasswordConnector.retireIfUnstarted() -> boolean` and `create(BooleanSupplier)` share the connector monitor. `SshSessionOwner.Cancellation.admitFactoryStart()` orders actual connector creation against the same atomic STOP state used for terminal admission. The bridge uses retirement on a failed completion or synchronous attach failure without using a `started()` snapshot as ownership proof.

### 3. Contracts

The connector monitor orders retirement and creation. If retirement wins, mark the connector cancelled, erase its owned pending arrays and close its own transient password/key; future `create` fails before entering or consuming material. If create wins, retirement returns false, and only the original factory/session owner may finish its admitted work and cleanup. Constructor-check failure uses the unstarted retirement path without entering JNI, preserving the original exception.

Within that same connector admission, the non-blocking factory-start CAS orders against the shared STOP. STOP first denies entry and retires the unstarted material even when native invalidation is still draining. Connector admission first remains an entered creation and may later observe STOP through its existing guards. An already admitted outer `SshSessionOwner` still owns the factory in either case; local retirement never releases that owner or proves native cleanup.

If shared cancellation throws, try unstarted retirement and rethrow the original failure; if creation was already admitted, do not erase its in-flight material. Cancellation takes stable password/key references under the connector monitor and closes those references outside it, so concurrent unstarted retirement cannot turn a checked reference into null. Do not hold the connector monitor while invoking JNI, vault/session operations, mailbox callbacks or owner actions.

Selected transient password/key, deferred phrase and automatic-save installation sites now have their own [started-material admission contract](ssh-stop-ownership.md). Mailbox publication, other started materials and cleanup of already admitted material remain separate. A pending native cancellation may retain material until creation is denied or cancellation returns. The [connection result contract](ssh-stop-ownership.md) separately covers service owner publication and at-most-once bridge reply attempts; it does not prove delivery or other native cleanup.

### 4. Validation & Error Matrix

| Condition | Required behavior |
| --- | --- |
| Local retirement before connector create | Erase constructor-owned material and reject later create |
| Connector create admitted before retirement | Do not wipe material or release its owner from the retirement caller |
| Shared STOP wins before connector admission | Deny create and erase unstarted material without waiting for native drain |
| Outer owner admitted but connector create not entered | Retire only local material; keep the original owner until its cleanup is confirmed |
| Shared cancellation throws before create | Retire local material, preserve the thrown error and unknown native state |
| Synchronous bridge attach throws before create | Retire the same connector; no claim about Android service ownership |

### 5. Good / Base / Bad Cases

Good: an outer factory is admitted, STOP arrives while native effects drain, and the connector refuses its still-unentered create while the owner remains retained. Base: retirement wins before any owner starts and clears only its local material. Bad: `started() == false` is treated as proof that service ownership has not transferred, and the bridge closes or discards that owner.

### 6. Tests Required

Use the real connector with barriers on both sides of create/retire admission, and inspect original password/passphrase array references after retirement. Cover constructor failure without native cancellation, concurrent retirement versus cancel, and a real `SshSessionOwner` whose factory has been admitted but has not entered the connector. Verify STOP while the shared cancellation monitor is blocked without waiting on that monitor from factory admission. Use isolated host JNI to hold an actual effect during cancellation and inject native begin failure, checking material, result and exact owner retention separately. A host bridge object created without Android constructors may test its actual attach and completion branches with a fake attacher, dispatcher and result recorder; it is not Android Looper or guaranteed peer-delivery evidence.

### 7. Wrong vs Correct

Wrong: clear the current connector after a failed future merely because `started()` was false, or let a JNI error skip the unstarted password wipe. Correct: order local material retirement against actual connector entry and shared STOP, retain any independently adopted owner, and leave unknown native cleanup to its own owner.

## Started material admission

### 1. Scope / Trigger

After connector creation has entered, STOP can race the installation of transient credentials, password or keyboard responses, and selected credential-saving contexts. The installer and the shared STOP need one local ordering point even when native invalidation is still draining or has an unknown outcome.

### 2. Signatures

`SshPasswordConnector` installs automatic-save copies, transient passwords, transient keys, config-password/key-phrase mutation contexts and the automatic-save bundle context under its own monitor. A deferred `SshTransientKey.deferred(...)` and production `SshPasswordMailbox` / `SshKeyboardMailbox` receive the originating `SshSessionOwner.Cancellation`. Mailbox ticket installation, response installation and response transfer to the owner each admit under the mailbox monitor. The nonblocking admission uses `Cancellation.admitTerminalIo()` and does not call JNI.

### 3. Contracts

Construct or clone each candidate before taking the installation monitor. Check local cancellation and perform the shared STOP admission inside the same monitor immediately before transferring the candidate to the destination field. If STOP wins, reject and erase or close only that candidate on the installing thread, outside the monitor. If admission wins, the original connector/key owns the candidate and a previously admitted installation may physically finish after STOP.

Do not call native invalidation, vault/session methods, external guards or callbacks while holding the installation monitor. Do not infer that an already admitted secret or native resource has been erased, closed or released when a later STOP or JNI error occurs. The private-key deferred phrase must use the connector's original shared cancellation rather than a new independent cancellation.

The prompt owner takes an accepted answer out of the ticket, rechecks the original live and time guards, and admits its transfer separately. A denied transfer wipes that owner-local answer; a rejected response candidate is wiped by the responding thread. STOP prevents new pending results but does not retract an already admitted presentation or handoff. Standalone mailbox constructors create independent cancellation state for existing isolated callers; the product connector must pass its exact shared cancellation.

A newly created mutation or automatic-save context is either admitted under the connector monitor or cancelled by its installing thread outside that monitor. When cancellation reaches context cleanup, it takes a stable snapshot of installed contexts under the same monitor. Automatic-save bytes are taken by their owner only after another shared admission; STOP winning that handoff wipes the still-queued bytes, and an admitted owner wipes its detached bytes in `finally`. The bundle context is cleared only after its exact cancellation. If any connector cancellation step throws, attempt to cancel prompt mailboxes and erase still-queued connector-owned arrays; retain the original failure and keep any in-flight native or operation owners. If that local cleanup also throws, attach it to the original failure rather than claiming it completed. Never retry an unknown native invalidation.

This covers these specified local sites, not earlier temporary clones, every mutation/operation path, native credential copying, packet construction, socket output or complete owner cleanup. Host-review decision admission is described in [host-trust management](ssh-trust.md#scenario-order-local-host-review-against-stop). The [native permit counterexample](../../tasks/archive/2026-12/10-08-ssh-terminal/research/ssh-stop-native-permit-window-20261127.md) records why a native generation check alone does not establish the Java STOP ordering.

### 4. Validation & Error Matrix

| Condition | Required behavior |
| --- | --- |
| STOP wins before a specified installation | Reject; installing thread wipes or closes its candidate |
| Installation admission wins first | Preserve the transferred owner; the physical assignment may complete after STOP |
| Native invalidation is pending or unknown | Installation does not wait for that native drain and does not claim native cleanup |
| Deferred phrase races key close | The key monitor orders close and installation; rejected copies are wiped |
| Automatic-save field is already occupied | Preserve the existing owner, reject and wipe the new candidate |
| STOP wins a prompt response or owner handoff | Deny the transfer; the thread still holding the candidate wipes it |
| STOP wins mutation/context installation | Cancel the uninstalled candidate outside the connector monitor |
| STOP wins before automatic-save bytes are detached | Erase the queued connector-owned bytes; cancel the exact bundle context |
| A cancellation step throws | Preserve that failure and unconfirmed native ownership while attempting to cancel mailboxes and wipe only still-queued connector arrays |

### 5. Good / Base / Bad Cases

Good: STOP wins while native invalidation is pending and the installer independently wipes its rejected clone. Base: an admitted candidate transfers to its exact connector/key owner. Bad: a final pre-lock liveness check is treated as an atomic installation or a later cancellation thread wipes a copy already in use by another owner.

### 6. Tests Required

Use actual connector, mailbox and key methods with controlled STOP, install, handoff, close and guard barriers. Inspect exact candidate arrays and prior owners; cover normal, pending and unknown native invalidation and verify no external guard or JNI call under the relevant monitor. Host-only JNI scenarios can exercise the actual shared cancellation and installation helper without claiming a real SSH session or Android runtime. End-to-end native credential effects require separate evidence. The user authorized local verification on 2026-11-27; report only the checks actually run.

### 7. Wrong vs Correct

Wrong: clone after a live check and assign later without ordering the assignment against shared STOP. Correct: perform the nonblocking shared admission in the installation monitor and leave cleanup with the exact current owner.

## Connection result delivery

### Scope

The SSH service can adopt a connector before registration, startup, or a synchronous cancellation callback fails. The bridge must preserve that owner's actual connection result, including an uncertain durable write, without treating a completed future as proof that native cleanup finished. This is a local ownership and delivery contract; it does not establish complete Android lifecycle or started-connector cancellation behavior.

### Ownership and ordering

`SshSessionService.attach` publishes the new `SshSessionOwner` and binds its lifecycle to that exact owner before `startPublished` installs the connector's cancellation action. Binding may synchronously call back, throw, or encounter an unconfirmed native invalidation. Startup failures after publication must return the same `owner.connected` future, and cleanup stays with that owner. An unknown native invalidation is retained and is not repeated as if confirmed. Service startup and a Stop are ordered by the shared nonblocking admission; work admitted first may finish after Stop.

An admitted factory which may write trust remains in its creating/settlement state until either its terminal is installed under the owner monitor or the outcome accounting for its failure and applicable deferred-result rules is fixed on the connection future under that monitor. Screen lock or service rejection must not complete the future in between factory exit and settlement. Preserve an actual `VAULT_COMMIT_UNCERTAIN` outcome. Keep the first shared Stop reason and the first applicable deferred result as separate facts: tracked credential saving retains its existing exceptions, so the eventual result is not necessarily the first Stop code. A factory which never entered may settle a Stop result even if its cleanup is unconfirmed. The resulting future and owner release are separate events.

### Bridge completion

The actual `whenComplete` callback queues a completion through the main dispatcher. A per-attempt atomic guard admits completion once; a separate guard is set before invoking `MethodChannel.Result`, because a channel call can throw after delivery. Do not retry a possibly delivered reply. State-event, connector cancellation and vault-lock exceptions must not replace an already selected result or skip this reply attempt. If `Result` throws before sending, the peer may receive nothing; if the dispatcher accepts a task but its Looper exits, it may never execute. If the main dispatcher rejects a completion, the callback can attempt a failure on its own thread and retains its bridge attempt instead of mutating main-thread bridge state.

On unsuccessful completion, a reported uncertain trust receipt is preserved. If a credential write is known to have occurred and the subsequent outcome is cancellation, vault failure, timeout, screen lock or service-start rejection, report `VAULT_COMMIT_UNCERTAIN`, including if the subsequent vault lock throws. Do not infer a committed write from an attempted operation. Use the connector's unstarted retirement operation rather than a separate `started()` snapshot; it never releases a separately adopted service owner. If a nonconforming attacher throws after its factory entered and supplies no future, do not invent an in-flight receipt or claim cleanup; the production service must return its original future.

When a new admission sees the screen already locked and an older service owner exists, an exact shared invalidation failure during that owner's stop may be converted to the new request's `SSH_SCREEN_LOCKED` only after the old owner's cleanup-failure handling runs and no additional event or scheduling step failed. Preserve other errors, the original owner and any in-flight trust receipt. The ordinary owner stop entry retains its existing failure behavior.

### Checks and limits

Cover synchronous cancellation during binding, service failure before and after factory admission, successful terminal transfer, and the gap between factory exit and result settlement. Exercise first-stop state, tracked-save deferred outcomes and the uncertain outcome. A host fixture may pause a synthetic post-create handoff to test the same settlement state, but must not describe that as a real store write.

Exercise the actual bridge callback and a Result recorder with a controlled FIFO dispatcher: duplicate completions, exceptions before/after channel reply, failed events, cancellation, lock, first Stop reason, known write/no-write mappings, and a blocked factory's exact result. JNI fault hooks should run in the thread that performs the tested invalidation; thread-local probes do not prove another thread made no JNI call. Host tests bypassing Android construction or using fake factories do not prove Android Handler, receiver registration, a real trust store, or device lifecycle behavior.

The uncertain-result path now retires the exact published preview under the separate [vault contract](ssh-stop-ownership.md); an active import or native drain may delay physical cleanup. Selected started material installations follow their own [STOP admission contract](ssh-stop-ownership.md). Mailbox installation and native credential effects remain separate. A standalone host JNI permit probe shows a window after Java STOP publication but before native invalidation; it does not demonstrate an actual SSH packet. An independently active vault lease or native resource is not proven revoked merely by a bridge result or local Stop. First-use trust, reconnect and complete chain cleanup retain their separate gates.

## Terminal output cancellation

### 1. Scope / Trigger

An SSH owner can cancel while a previously read terminal chunk is queued for the main dispatcher, or while a new subscriber asks for its replay snapshot. A last liveness check followed by a separate state update leaves a cancellation window. This contract orders current-owner cancellation against Java output admission; it does not add ancestor-chain or independently revoked role/view authority.

**Known unresolved gap (2026-11-25):** if legacy native effect invalidation throws before begin, `Cancellation.getAsBoolean()` can still remain false. A separate [local stop-intent contract](ssh-stop-ownership.md) denies new terminal I/O and output admission in that case and retains an unconfirmed terminal owner. Individual [sessions](ssh-stop-ownership.md) and [shared views](ssh-stop-ownership.md) now track their own operations, but this does not establish safe pre-auth creation cleanup, trust-write cancellation, all independently invoked invalidations or Android lifecycle behavior; see the [original failure analysis](../../tasks/archive/2026-12/10-08-ssh-terminal/research/ssh-cancel-invalidation-failure-20261125.md).

### 2. Signatures

```java
SshSessionOwner.Cancellation.admitOutput() -> boolean
SshTerminalState.begin(int generation, String mode, Cancellation cancellation)
SshTerminalState.data(int generation, byte[] bytes)
SshTerminalState.snapshot() -> Map<String, Object>
SshTerminalSession.requestCancel()
```

The real service owner binds its exact shared `Cancellation` once when it begins a generation. Its connector and terminal controller use that same object. The two-argument `begin` remains available for standalone state tests that do not have an SSH owner.

### 3. Contracts

In the state monitor, after checking generation and running state, order each new data admission against owner cancellation with the shared atomic state before modifying the replay buffer or publishing the event. A snapshot containing bytes uses the same ordered admission before copying them. A cancelled generation's new subscriber can receive its real current state and generation with an empty byte array while the queued failure/closed state has not run; do not invent a completed close. The ordinary failed/closed transition still clears and wipes retained replay, and the terminal owner stays alive until an in-flight dispatch acknowledges and wipes its buffer.

Cancellation wins before admission: no new data event, replay addition, or nonempty replay snapshot is published. Admission wins first: that publication is logically before cancellation; its listener may physically begin or finish after cancellation returns. `requestCancel`, owner Stop/screen lock and the connector's cancellation use the same atomic state. A stale generation never admits data into a replacement generation.

The existing state monitor still calls listeners synchronously. Do not add an owner or cancellation lock around listener invocation; service and reentrant callbacks have their own lock order. This contract does not guarantee that already admitted deliveries physically finish before cancellation returns, or that role, public-view, native session or ancestor failure is atomic with Java admission.

### 4. Validation & Error Matrix

| Condition | Required behavior |
| --- | --- |
| Owner cancel wins after the early liveness check but before state admission | Drop the chunk; acknowledge and wipe its original in-flight buffer |
| Cancel wins before a subscription replay snapshot | Keep the actual state/generation, but return no replay bytes |
| Output or snapshot admission wins before cancel | Preserve its logical ordering; do not claim its listener has physically finished |
| Old generation or replaced owner | Do not append to or authorize the new generation's output |
| Terminal controller fails or stops internally | Cancel the same owner-bound admission state before further publication |
| Listener reenters state or requests cancel | Preserve existing state-monitor behavior without holding a new owner/fence lock around it |
| View, role or ancestor becomes invalid independently of owner cancellation | Existing checks still apply; this CAS alone is not a cross-hop proof |

### 5. Good / Base / Bad Cases

Good: a queued chunk passes the early check, then owner cancellation wins the state admission and the chunk is dropped and wiped. Base: a snapshot admitted before cancellation can complete and is treated as earlier. Bad: a subscriber receives old replay bytes after cancellation won merely because the failed state is still queued.

### 6. Tests Required

Drive the real owner, queued dispatcher, state and terminal controller with a clearly identified fake native session. Use barriers to force cancellation after the early check but before the state lock, and the opposite order while a listener is in flight; assert data event, replay bytes, snapshot state/generation, acknowledgment and original-buffer wipe. Cover old/new generations, existing replay before cancellation, listener reentry, internal terminal failure, original-owner cleanup and prior trust/cancellation regression tests. JVM fake bindings are not Android/JNI or real-server execution.

### 7. Wrong vs Correct

Wrong: treat an early `publicationLive()` check or a posted failure event as an atomic final-publication fence. Correct: bind the current generation to its real owner cancellation, order data and snapshot admission at the state boundary, and state precisely which already admitted deliveries may finish later.

## View-borrow ownership

### 1. Scope / Trigger

A live native client or live CONFIG evaluator consumes a `ctos_ssh_view_borrow` while reading a protected file view. These owners must not consume or release the same borrow concurrently, including across otherwise unrelated sessions. Detached CONFIG copies do not consume a live borrow. This is an internal linear-ownership contract, not a public generational handle API.

### 2. Signatures

```c
int ctos_ssh_view_borrow_claim(struct ctos_ssh_view_borrow *, const void *owner,
    struct ctos_ssh_view_borrow_claim **);
void ctos_ssh_view_borrow_claim_abort(struct ctos_ssh_view_borrow_claim *);
int ctos_ssh_view_borrow_claim_release(struct ctos_ssh_view_borrow_claim *, const void *owner);
int ctos_ssh_view_borrow_claim_release_live(struct ctos_ssh_view_borrow_claim *, const void *owner);
```

The claim token is private to its constructing owner. The existing live check is a short, registry-locked preflight; actual view acquisition and dereference by a consuming owner happen only after a successful claim.

### 3. Contracts

One registered borrow can have at most one client or live-evaluator claim. A second claim and ordinary release of a claimed borrow fail without consuming it. A route evaluator's children share and pin its root evaluator; they do not independently claim the root borrow. A constructor that fails before publishing its owner may abort its private claim and return the borrow to the caller. Abort is the constructor's last access to the borrow and cannot fail; the token must not escape, be transferred, or be reused. Once an owner is published, release only through its claim and the original owner, thread, PID and UID. Preserve the claim and owner if release fails so the same owner can retry; the underlying view can instead become poisoned after a real destroy failure, so retry is not guaranteed to succeed.

One live managed handle can issue distinct borrows to different consumers; each borrow still requires its own exclusive claim. Retiring one claimed borrow does not revoke the common handle or the others. Handle revocation fences every remaining borrow and may return successfully while those borrows still pin destruction. To establish complete release, prove a new handle can be created after all original owners have cleaned up; an idempotent destroy return alone is insufficient. Native sharing alone does not provide a product chain owner, fresh trust snapshot or cross-hop effect authority.

Promotion uses `claim_release_live`, which checks the exact claimed borrow's liveness and releases it under the same registry lock used by managed-view revocation. A prior live preflight followed by ordinary release has a revocation gap. If revocation or expiry wins the lock, promotion fails and the claim remains held for ordinary cleanup; if release wins, later revocation does not restore authentication authority. Ordinary cleanup still uses `claim_release`, which must remain possible after revocation. The caller-owned test-view form does not provide a synchronized external revocation primitive and retains its existing linear-lifetime restriction.

Caller ownership is linear: after transfer or successful release, the old pointer and claim must not be used. The registry does not provide generation protection if a freed address is later reused, nor does `borrow_view` independently authenticate a reader. A caller-owned view must outlive its borrow. No ownership claim grants an SSH host proof, authentication, or transport authority.

### 4. Validation & Error Matrix

| Condition | Required behavior |
| --- | --- |
| Same live borrow requested by a second consuming owner | Reject with `EBUSY`; original owner retains its resources |
| Separate borrows from the same live managed handle | Permit independent claims; retirement of one does not revoke the rest |
| Shared handle revoked with surviving borrows | Fence each borrow; keep cleanup owners until the last release permits handle destruction |
| Generic release while a claim exists | Reject with `EBUSY`; do not disturb the claim |
| Wrong owner, thread, PID or UID on claimed release | Reject without changing the original ownership |
| Constructor fails before publication | Abort its private claim, leaving the borrow with the caller |
| Release or view destruction fails | Retain cleanup state and report the error; do not claim recovery when the view is poisoned |
| Managed view revoked or expired before promotion's locked live release | Reject promotion, retain claim, and permit same-owner ordinary cleanup |
| Managed view revoked after successful locked live release | The view stays revoked; the retired borrow is gone and no new auth/file rights are created |
| Borrow expired or revoked before construction | Preserve existing live/error precedence over later alias and text validation |
| Allocation failure and malformed non-null view fields or paths occur together | Allocation may now fail first because the view must not be dereferenced before claim; do not promise the old OOM precedence |
| Released raw pointer, replayed claim or externally destroyed caller-owned view | Outside this internal contract; do not claim ABA or dangling-pointer protection |

### 5. Good / Base / Bad Cases

Good: a client claims its borrow, reads the view, and releases on its original owner; a separate evaluator uses a separate borrow. Base: a failed unpublished construction aborts the claim and the caller remains responsible for the borrow. Bad: pass a published owner's borrow to another client, release it behind the owner, or treat a raw address as a reusable capability.

### 6. Tests Required

Exercise real client and evaluator collision paths plus the common claim race, invalid-owner checks, unpublished abort, claimed-release failure and retry, revoked/expired preflight precedence, and real view-destruction failure injection. Verify both deterministic revoke/release orders and simultaneous races on an actual managed handle. Exercise three distinct borrows and verify their individual retirement, common revocation and creation of a new handle after cleanup. In the native promotion fixture, inject revocation after its preflight and before locked retirement; both a direct shell and a jump must fail cleanup-only. Test live and detached CONFIG paths and their side-effect/capability counters. Run actual fixed-parser binaries as well as compile tasks; distinguish host sanitizer, ARM64/QEMU, JNI and Android execution. A race without address reuse does not test ABA protection.

### 7. Wrong vs Correct

Wrong: assert that callbacks alone make every borrow exclusive, or claim a pointer registry safely accepts replayed stale addresses. Correct: reserve the live borrow once for each consuming native owner, keep its opaque claim private, and preserve the original ownership until cleanup actually succeeds.

### Java shared view owner

The shared owner's own cancellation and close uncertainty is specified separately in [shared-view cancellation](ssh-stop-ownership.md); its local flag alone does not prove native lease revocation or resolve independent lease operations.

#### 1. Scope / Trigger

Use when more than one Java native-session owner must retain the same `SshPublicFileLease`. The internal entry is not yet called by the product ProxyJump connector and does not own config evaluators or relay resources.

#### 2. Signatures

```java
SshSharedPublicView(SshPublicFileLease lease);
void seal() throws VaultException;
void cancel();
void close() throws VaultException;
SshNativeSession.openManaged(callback, sharedView, socket, knownHostsPath, candidateId, stepBudget);
```

#### 3. Contracts

The production session entry accepts only an owner constructed from an actual lease, and each callback must own that exact object as its role view. It issues at most one binding per callback and at most `SshRoleContext.MAX_HOPS` bindings. A binding tracks one session's lifecycle; closing the binding does not close the common lease. Target `beginShell` retires its binding only after native promotion succeeds; normal session cleanup retires it only after native close and role cleanup. The owner must be sealed before normal close, and every issued binding must be retired. Cancellation seals and requests revocation of the original lease even with pending bindings; `VaultSession.lock` and original-operation cancellation continue to revoke that same lease directly. A failed or unconfirmed invalidation must retain the owner and cannot be reported as a confirmed native revoke; see [vault and lease failure ordering](ssh-stop-ownership.md). Normal close, issuance and binding retirement are restricted to the creating owner thread; cancellation may come from another thread.

If open fails before a positive native handle, abort its unadopted binding and allow retry. Once socket adoption has also completed, a later failed session cleanup retains the original socket/session owner and the binding until that owner successfully retries. Source-close failure is retryable. This bookkeeping does not prove native claim release or cover independent native consumers: each owner must separately complete and verify its own cleanup. During future JNI child integration, preserve both session/binding and socket ownership on every exception after a positive handle, including any new reentrant or fallible adoption step.

#### 4. Validation & Error Matrix

| Condition | Required behavior |
| --- | --- |
| Production owner is not backed by the exact managed lease | Reject before native open |
| Callback belongs to another view, is duplicated, or owner is sealed | Reject issuance; existing owners remain intact |
| Normal close before seal or while any binding is pending | `SSH_SESSION_CLEANUP`; preserve the original lease |
| Cancel or vault lock with pending bindings | Request original lease revocation and keep cleanup owners; an unconfirmed failure is not a confirmed revoke |
| Failed pre-adoption open | Retire the unadopted binding and permit retry |
| Post-adoption cleanup or lease close failure | Preserve ownership and retry on the original owner thread |

#### 5. Good / Base / Bad Cases

Good: the target retires its binding while an ancestor still uses the lease, then the ancestor retires and the sealed owner closes it. Base: cancellation revokes the lease immediately and each native owner still closes independently. Bad: pass a different lease token under a role's view identity or close the shared lease when only the target has retired.

#### 6. Tests Required

Exercise `SshNativeSession` with two session owners and fake native bindings, wrong lease/callback, repeated or late issuance, cancellation, pre- and post-adoption failure, and retry after close failure. Separately exercise the real Java lease and native handle with actual independent borrows and actual `VaultSession.lock`; identify manually driven session-adoption and fake callbacks. Before product enablement test the real JNI parent/child chain, real claim retirement, reverse cleanup, Android, cross-hop effects and actual servers.

#### 7. Wrong vs Correct

Wrong: treat a Java binding count as proof every native claim has gone away. Correct: account for each confirmed session retirement and separately retain and clean up all other native owners.

