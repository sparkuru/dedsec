# Vault and SSH file-view revocation failures

## 1. Scope / Trigger

A vault lock, background transition or trust epoch change can fail while the shared native effect guard or an attached SSH public-file view is being revoked. Preserve Java key/epoch invalidation and the exact original owner without treating an unknown JNI outcome as successful native cleanup. This contract does not establish full SSH chain cancellation or MethodChannel result delivery.

## 2. Signatures

`VaultSession.lock()`, `foreground(false)` and `advanceTrustEpoch(...)` use the checked effect begin. `VaultSession.Revocation.revocationConfirmed()` defaults to false; the real `SshPublicFileLease` returns true only after the native handle accepts revocation. `denyNewUseAfterFailure()` defaults to no-op; the real lease implements it as a nonblocking, one-way local gate. `SshPublicFileLease.revoke()` propagates unconfirmed cleanup; a checked `-1` uses `SshCleanupNotStartedRuntime` (`SSH_FILE_VIEW`) because `Revocation.revoke()` cannot declare a checked exception, while `close()` retains its typed checked `SshCleanupNotStarted`/`SSH_FILE_VIEW` result for that not-started case and `unavailable()` for an unconfirmed destroy or denied cleanup. `VaultOperation.cancel()` and `retire()` return whether the operation's own cleanup and exact lease revocation are confirmed; `cleanupUnconfirmed()` exposes a retained unknown.

## 3. Contracts

On the normal path, keep the existing session monitor and native effect ordering: a successful begin drains already admitted effects before the protected change; pair only a confirmed begin with one end. If begin, end, or the exact attached revocation fails, erase the session key and advance the epoch once for that failure, retain the original revocation, and deny unlocking or replacement while unresolved. An explicit checked outer `-1` means begin did not occur and permits retry by the same session. An exception or invalid status is unknown; do not repeat that begin/end or the unconfirmed owner revoke. A nested failure must still end any separately confirmed outer begin exactly once.

Background-transition failure also records the background state. Trust-epoch failure locks locally rather than leaving the old key usable. A native lease revokes Java use locally, retains its token on unconfirmed begin/end/destroy, and reports destroy failure to shared owners. Its own checked `-1` means native invalidation did not begin: keep the lease active and its token, do not set `cleanupFailed`, and allow the same owner to retry the exact revoke. `VaultSession.invalidate()` recognizes only this exact attached-owner marker as `unstarted`, keeps the revocation and `invalidationRetryable`, and permits a later `lock()` retry; other owner markers and begin/end exceptions remain unknown. `revocationConfirmed()` waits for a concurrent real lease revoke on the existing session-to-lease lock order. This wait distinguishes an in-flight revoke from a returned unknown result; do not infer a broader lock-order proof.

For an unknown outer begin/end or attached revoke result, the session publishes local denial on the exact retained lease. New checks by that real lease's `active()`, `nativeToken()` and `summary()` reject use; an unconfirmed lease's own subsequent `revoke()`/`close()` must stop before that lease enters native cleanup. If revocation was already confirmed, repeated lease cleanup may return without JNI. This gate is not set for the outer checked `-1`, whose original session retains its existing retry path. A failure in the local denial callback is suppressed behind the original failure, and an already begun outer invalidation is still ended once. The gate is not an acknowledgement of native revocation and does not clear its token.

Native destroy acceptance prevents new borrows but can leave existing borrows holding the backing. It is not proof of physical release. A call admitted before local denial can finish afterward; previously issued native tokens, existing native borrows and effects not ordered by this Java gate are not revoked by it.

`VaultOperation.cancel()` publishes its local cancellation before entering its own effect invalidation. A bound operation attempts the shared begin/end and the exact attached lease revoke at most once per operation. If any of those steps throws, the operation records an unconfirmed result, retains the exact lease and is never retried for that native step; the same applies to a failed `retire()` lease revoke. Its confirmed return permits registry removal, while an unconfirmed result keeps the entry through operation pruning, session lock and successful mutation cleanup. This gate does not revoke an effect already admitted, does not prove the global invalidation count was restored after an unknown begin, and does not protect independent role/view or full-chain cleanup.

If an actual store reports `VAULT_COMMIT_UNCERTAIN`, keep that result as the primary error even when session lock or independent preview cleanup throws. Retain the operation registry when lock is unconfirmed, and do not retry unknown native cleanup while preserving the receipt.

For an uncertain SSH result, `AppSecrets.lockForUncertainSshResult()` captures the exact published preview under the session monitor, calls the existing lock and marks that preview invalid even when lock throws. It releases the session monitor before acquiring the AppSecrets monitor and closes only that same preview. An import already using it retains cleanup ownership until its own `finally`; all preview-retirement entrances defer physical close while that import is in use. Synchronous nested preview or import of that in-use preview returns `BUSY`. Unpublished preview work retains and eventually clears its own verified material; a later replacement must not be retired by an earlier lock. Waiting for native drain or an in-use import can delay the result.

`cleanupInvalidatedContexts()` orders its epoch snapshot, unconfirmed invalidation check and stale-operation removal under the session monitor. Unknown invalidation and explicitly unstarted invalidation awaiting the original owner's retry both retain operations. The helper does not establish native release, and explicit `cancelOperation` or other registry-clearing paths remain separate obligations.

## 4. Validation & Error Matrix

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

## 5. Good / Base / Bad Cases

Good: checked begin explicitly did not run, the original session retries, and the same lease confirms revocation. Base: a normal lock drains the admitted native effect and invalidates key and view. Bad: a JNI exception is assumed to mean no native mutation, so the caller retries it or discards its original owner.

## 6. Tests Required

Use controlled JVM barriers for a concurrent revoke versus lock and replacement, retryable outer begin and attached-lease begin, unknown begin/end, nested failures, foreground and trust-epoch failures, and retention of the exact lease and operation registry. Verify exception/suppressed ordering, gate publication, already-admitted calls and the checked `-1` retry for both the outer session and the attached lease. Run actual host JNI in isolated JVMs for begin/end before and after native mutation and for native destroy before/after failure; assert the original key is wiped, the real lease denies later Java admission and its own uncertain cleanup is not repeated, and an unconfirmed token/owner is retained. Shared cancellation must not report success; independent `VaultOperation` JNI needs its own evidence. Verify that an operation whose bound begin/end or lease revoke throws is locally cancelled before the call, is not re-entered by later cancel/retire calls, and remains in the registry until a confirmed cleanup. Include a native effect drain and a successful real lease reopen with no outstanding borrow. Exercise a real encrypted vault with an explicitly identified memory store for the uncertain receipt. Keep fake view/store, host JNI, Android lifecycle and real-server evidence separate.

## 7. Wrong vs Correct

Wrong: `active == false`, an idempotent destroy call, or a caught JNI error proves physical lease destruction. Correct: distinguish local denial, confirmed native revocation, outstanding borrows and unknown ownership; retain each exact owner until the relevant operation is confirmed.
