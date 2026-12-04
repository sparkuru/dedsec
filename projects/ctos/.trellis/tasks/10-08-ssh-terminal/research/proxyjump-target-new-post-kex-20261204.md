# Research: target-hop NEW after signed KEX (post-KEX provisional)

- Date: 2026-12-04
- Status: design only for the full post-KEX hardened path. The product now uses the narrower reviewed save-then-stop flow documented in `design/verification.md#20261204-ssh-target-trust-save-reconnect`; this note remains the hardening target for atomic ordering and intermediate hops.
- Related: `design/verification.md#20261204-ssh-target-new-boundary`, `design/ssh-proxyjump.md`, `.trellis/spec/backend/ssh-proxyjump-child.md`

## Why the pre-KEX write cannot be used

The 2026-12-04 experiment allowed a reviewed target-child NEW write inside the
ordinary host-evidence callback. Persistence succeeded, but the write advanced the
vault epoch/revision and the child view/callback could no longer complete the
native `confirmNewNativeCompletion()` step. The connection ended as
`VAULT_COMMIT_UNCERTAIN`, not as a confirmed save. Therefore the write must happen
after the native signed KEX milestone, not before or during host key classification.

## Required states

1. `CHILD_NEW_CANDIDATE`: native child has issued a NEW candidate body for the
   exact target role/source; no credential, userauth or shell is permitted.
2. `CHILD_NEW_REVIEW`: the exact candidate and endpoint are presented to the user;
   the decision is a one-shot non-authorizing review, not an ordinary host proof.
3. `CHILD_NEW_SIGNED`: native completed same-key KEX/NEWKEYS for the target and
   reports the KEX cycle/session digest and outgoing drain state.
4. `CHILD_NEW_APPROVED_WRITE`: the owner has an exact, non-reusable authorization
   bound to the state-2 decision and state-3 signed milestone; the candidate body
   is consumed exactly once.
5. `CHILD_NEW_PERSISTED`: the trust CAS/update returned and the store commit is
   confirmed. This is the only success signal; a post-write native credential
   ack is not required because the connection is about to stop.
6. `CHILD_NEW_STOPPED`: close the whole chain (target to entry), release the
   service owner, then require a fresh request. The vault/config binding is stale
   and must be re-read; never reuse the old view, candidate or password receipts.

## Production changes required

### Native / JNI

- Register production provisional-NEW callbacks for the real JNI target:
  candidate, review and signed-KEX. The current implementations are gated by
  `CTOS_SSH_NATIVE_TEST_HOOKS` and a fixture flag.
- Keep the child in a non-authorizing pending state: no host proof usable for
  credentials, no userauth, no shell, and no ordinary `completed` result.
- Emit a bounded signed-KEX observation containing the exact cycle and session
  digest, only after inbound NEWKEYS and the existing upstream drain checks.
- Reject the flow for the root hop (direct NEW keeps its existing path) and for
  CHANGED until a separate signed authorization is designed.

### Java callback

- Add production equivalents of the fixture candidate/review/KEX methods. They
  must require the real child `JumpChildOwner`, exact `ChildTrustSnapshot`,
  provider/handoff, role/hop/endpoint, source receipt and native callback scope.
- The review must use `SshHostKeyReviewMailbox` for presentation only. Its
  approval must not mint `SshHostKeyAuthority.Proof`; ordinary NEW proof permits
  credentials.
- The candidate and signed milestone must be reserved/resolved exactly once.
  A stale, replayed or mismatched candidate must abort the pending state.

### Trust write

- Perform the write on the connector owner thread after the native step returns
  and before any userauth/shell attempt.
- Use a new signed-NEW authorization distinct from `SshHostKeyAuthority.Proof`
  and `ChangedAuthorization`, bound to the child role/source/evidence, the
  review decision, the KEX cycle/session digest and the original deadline.
- Before the durable write, check the exact child/ancestor chain, shared
  cancellation, source revision/view and pending-state identity. Do not take the
  native short permit across filesystem I/O or vault commit guards.
- A confirmed persistence may call the existing provider `newProofPublished`
  confirmation only through this new signed authorization. If persistence may
  have happened but cannot be confirmed, report `VAULT_COMMIT_UNCERTAIN` and lock
  the vault.
- After success, do not continue authentication or open a shell. Return a
  dedicated result such as `SSH_JUMP_TRUST_SAVED`, close the chain, and require a
  fresh UI request. The config binding is stale after the CAS.

### Product UI

- The target review endpoint/fingerprint must be shown as the actual target.
- On `SSH_JUMP_TRUST_SAVED`, invalidate the current form/config selection and
  tell the user to reconnect; do not auto-retry with old credentials or binding.
- CHANGED remains rejected with the existing trust-failure message.

## Mandatory ordering questions

- Where is the linearization point between the signed-KEX observation, the
  review decision, candidate consumption and durable write?
- What happens if the child, an ancestor, the relay, the view, the review, the
  deadline or the vault is revoked before or after that point?
- Can the existing `JumpChildOwner` chain checks and native ancestor-proof check
  be used as a point-in-time admission, and what residual window must be reported
  as uncertain?
- How is the target candidate body transferred without the provider closing it or
  the fixture reservation rejecting it?
- How is service-owner release confirmed before the UI allows a new request?

## Tests required before enabling

1. Real dual-sshd fixture: unknown target over a known jump, user approves,
   signed KEX completes, trust writes, connection stops, no target password or
   shell, then a fresh connector sees KNOWN and runs a command.
2. Reject without approval; cancel during review; cancel after approval before
   write; ancestor/child/relay close at each transition; deadline expiry.
3. Candidate replay/mismatch, wrong source/receipt/view, wrong role/hop, stale
   review and stale KEX cycle must not write.
4. Store failure before commit (no write), failure after possible commit
   (`VAULT_COMMIT_UNCERTAIN`), cancellation/stop ordering, no deadlock with
   vault/session/role/callback locks.
5. Cleanup failure retains the exact owner; service release is confirmed before
   the product offers reconnect; fresh config binding and fresh per-hop
   confirmations are required.
6. CHANGED remains rejected; direct NEW and jump-hop NEW regressions stay green.

## Not implemented

No production JNI registration, signed-NEW authorization, post-KEX write,
stop/reconnect result, UI handling or tests are added by this note. The product
continues to reject target-hop NEW/CHANGED.
