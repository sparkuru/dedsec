# SSH Authentication and Credentials

Consolidated authentication, key-material and method-order contracts. Shared invariants are in [ssh-guide.md](./ssh-guide.md).

## 目录

- [Password connection](#password-connection)
- [Config and private-key connection](#config-and-private-key-connection)
- [Encrypted private-key connection](#encrypted-private-key-connection)
- [Explicit key associations](#explicit-key-associations)
- [All private material](#all-private-material)
- [Certificate facts](#certificate-facts)
- [Keyboard-interactive authentication](#keyboard-interactive-authentication)
- [MFA continuation](#mfa-continuation)
- [Authentication discovery](#authentication-discovery)
- [Authentication order](#authentication-order)

## Password connection

### 1. Scope / Trigger

Follow [the contract](../../../design/ssh-password-connect.md) for the first operable password
connection on the single formal mainline. Reuse the pinned client, actual managed host-key/CAS
proofs, shared vault, sensitive-route protection and existing typed terminal. No fake vault,
fixture transport, blanket validator/approval, guessed PINNED key or second client implementation.

### 2. Signatures

`ssh.defaults`, `ssh.passwordConnect`, `ssh.cancel`, `ssh.hostKeyDecision` on ctos/native;
independent ctos/ssh public attempt/review stream, unchanged ctos/terminal data/state contract.
`openManaged(callback, lease, SshSocketOwnership, candidateId, budget)` is the production FD
handoff. Actual platform identity comes from `SshNativeRoleBootstrap.systemIdentity()`.

### 3. Contracts

The default form saves public recent endpoint configuration and confirmed host keys in the
actual encrypted shared vault; password is default one-use, never a temporary saved entry.
Explicit persistent password choices follow the saved-password scenario below.
Fixed generated CONFIG ssh/config and KNOWN_HOSTS ssh/known_hosts, IDs/identity/alias and
reversible quoting are frozen in the contract. Validate the entire supplied manifest against
the supported subset, pinned parse/actual tuple, trust material/types/references/bounds;
reject every unsupported SSH object. Preserve all unrelated TOTP and existing known_hosts.
Only the precise generated proposal is approved by its original actual submit context.
Known-host lookup and candidate serialization use the actual role port: raw host at 22,
OpenSSH `[host]:port` otherwise (also IPv6). Keep evidence/role host raw and port separately
bound. A trusted record for another port must not transfer trust to this endpoint.

Transient selected-password authority binds actual request, role/selection identity, username,
target/connection, host/KEX proof, shared foreground/unlock, original deadline and final guarded
copy. One attempt/copy, no legacy kind-only fallback. Exact own-profile/NEW-CAS continuation
must keep this attempt alive; foreign writes/lock/cancel revoke. Wipe owned arrays on Throwable.

Nonblocking public Os socket/connect/poll/getpeername confirms actual selected peer; no hidden
getsockoptInt/reflection and no POLLOUT-only success. DNS worker/queue is bounded and late
results cannot publish. Dup/detach gives an owned FD wrapper; original fd closes without shutdown.
Mark native adoption immediately after positive handle and before Java finish/postguards.
Keep prepared native session for retryable cleanup; never raw-close an adopted/reused fd.
JNI publication cannot fail after C ownership success; failures before transfer remain caller-owned.
API28 uses the established Linux atomic socket flag values rather than newer Java fields.
PFD dup shares NONBLOCK but clears CLOEXEC; while PFD still owns it, own JNI
`SshNativeSession.prepareTcpDescriptor(int) throws IOException` validates STREAM/RDWR/NONBLOCK
and sets CLOEXEC before detach. It never closes/consumes the descriptor or grants authority.
No hidden Os.fcntlInt, broad suppression or minimum-SDK increase.

Only fresh real selected SUCCESS at beginShell promotes that exact client to shell-only authority.
It may outlive auth/view time budgets, retains owner/transport/KEX identity and explicit revocation/
cancel checks, and grants no credential/file/trust/new-auth/rekey privileges. Old auth<=60s stays.
The [background session extension](ssh-background-session.md) retires the auth lease after real
SUCCESS and moves the original owner into a service. Jump/forward/rekey remain separate.

### 4. Validation & Error Matrix

Source/candidate/proposal mismatch, changed/revoked/unsupported host, stale ticket/request,
cancel/lock/expiry/context change and malformed payload fail closed before effect/secret copy.
UI decision and cancel bypass blocked terminal owner, resolve exact original ticket and cannot
approve by Boolean alone. RUNNING comes only after SUCCESS+PTY+shell, never RPC/socket completion.
Error text is bounded and practical, with no passwords/raw exception payloads. Pending attempt
cleanup retains resources until confirmed; a completed trust CAS is never falsely rolled back.

### 5. Good / Base / Bad Cases

Good: actual NEW key appears with host/port/algorithm/fingerprint, user chooses trust-and-save,
the exact CAS succeeds, then one transient password reaches real authenticated channel.
Base: a known matching key reconnects without asking, while password is still only this attempt.
Bad: another epoch is accepted as own-CAS, password is briefly stored then deleted, a 60s auth
budget is globally extended, or a failed open double-closes a reused descriptor.

### 6. Tests Required

Actual orchestration sequencing with injected boundaries, canonical profile/whole-subset/no-effect
failures, ephemeral replay/mismatch/preproof/lock/cancel/own-CAS, DNS/connect/peer/FD transfer and
retryable cleanup. NEW/KNOWN/changed/revoked, exact decisions/dismissal/stale events and cancel while
awaiting approval. Native encrypted tests prove post-auth deadline crossing only for bound shell;
credentials/files/new-auth expire, owner/revoke/changed KEX/rekey still fail. Preserve old matrices.
Flutter protected-before-form, masking/clear/lifecycle, pending cancel/stream failure, successful
handoff, narrow keyboard/large text and App/Root regressions. Main serializes hako and raw APK checks.
Independent local sshd and authorized Android runtime are distinct from injected/same-library tests.
The opt-in Android UI fixture must operate actual advertised Flutter controls without channel
calls, reflection, sink replacement or clipboard. Require the isolated target/UID, fresh owned
fixture data and an owner-only request; compare the complete actual endpoint and fingerprint
before clicking trust-and-save. Verify native sensitive-window protection, actual command
submission and a split marker in the rendered output snapshot, then return and close normally.
Flutter static labels can use contentDescription; read-only selection can report editable, so
exclude writable ACTION_SET_TEXT nodes while requiring the actual snapshot route. UiAutomation
command arguments do not use shell unquoting; keep the safe stat format unquoted. Use the
advertised AppBar Back action when hardware injection is rejected; never directly pop routes.
Require method status 0 and the expected OK test count without failures/skips: adb process
exit 0 and instrumentation final code -1 alone do not prove a passing test. Cleanup only the
packages/data/requests/reverse/server created in the authorized session.

### 7. Wrong vs Correct

Wrong: expose a test picker, autoapprove trust, ignore unsupported config or infer FD consumption
from an exception. Correct: one real production path with explicit public-state effects, exact
authority, narrow post-auth session capability and evidence scoped to what actually ran.

### Scenario: Optional saved password

#### 1. Scope / Trigger

The selected R10 increment extends this same production path; follow
[saved-password contract](../../../design/ssh-saved-password.md). The original transient default,
real host trust/KEX, original deadlines and foreground-only connection behavior remain required.

#### 2. Signatures

`ssh.defaults(requestId)` adds `savedPassword: bool` to the public tuple.
`ssh.passwordStatus(requestId, host, port, username)` returns `{saved: bool}`.
`ssh.passwordConnect` adds strict `useSavedPassword` and `savePassword` booleans;
`ssh.forgetPassword(requestId, host, port, username, all)` returns `{forgotten: bool}`.
No payload accepts a caller-selected entry ID/target or returns password bytes.
For `all=true`, send empty host/username and port22; no valid current tuple is required.
The host owns a distinct all-password mutation context rather than an invented account.

#### 3. Contracts

Canonical Account/SSH_PASSWORD records bind exact host/port/username via domain-separated,
length-framed UTF8 tuple digest, stable IDs and matching target; metadata is validated against
every actual record. Reject orphan credentials, noncanonical IDs/targets, unsupported account
kinds, changed usernames and secret length/NUL/encoding violations. Preserve TOTP, generated
config/known_hosts and unrelated saved tuples. Save/delete account and credential atomically in
the existing original-context entry mutation pipeline, with independent owned candidates and
the same effect/uncertain handling. No second crypto/storage implementation.

Default transient does not modify persisted passwords. Explicit save can commit before network
connect; connection failure does not imply rollback. Complete exact own profile/password writes
before creating the public view; never accept arbitrary epoch advances or extend the budget.
Saved selection uses proof-bound typed reads and validates actual Account host/port/username,
entry and target both on admission and release. Foreground, unlocked vault, original deadline,
validator registration, exact role/selection/KEX, cancellation and final guarded copy all apply.

Status replaces only its exact prior idle guard; cancelled older IDs cannot retire newer work.
Forget uses its own request/guard and cannot be overtaken by connect. A late cancellation after a
durable mutation reports uncertain and locks as required by the shared pipeline, except for the
narrow retryable case: a confirmed explicit password save, no host-trust write at all, and an
ordinary cancel/timeout. That case leaves the vault fully known and keeps its original
`SSH_CANCELLED`/`SSH_SESSION_CANCELLED`/`SSH_TIMED_OUT` code without locking, so a slow host-key
review can be retried; screen/service stops and any trust receipt still remain uncertain. Complex SSH
restore metadata review remains closed; adding accounts grants no restore approval.
Pin the original immutable validator registration before queueing and retain its cancellation/
deadline checks across exact own writes; this metadata-only guard does not grant old-epoch bundle
admission. The bridge retains one successful request/connector solely for exact late cancellation;
replace it on successful handoff, not an attempted BUSY connection. Factory identity prevents
an old cancellation affecting a newer terminal. Ordinary event-stream disposal does not cancel
the retained successful connector.

Before accepting a live session for handoff, `SshPasswordConnector.handoffLive()` checks the original session and then takes a local admission against its shared owner Stop. A preceding Stop rejects the handoff; an admitted handoff may physically finish later. This is not a native drain or an atomic MethodChannel delivery guarantee. If subsequent connector cancellation or vault locking throws during an unconfirmed native invalidation, the current bridge can fail to deliver a result or finish wiping secrets; that failure path remains open and must not be described as a completed lock.

#### 4. Validation & Error Matrix

Bad booleans, saved+nonempty password, saved+save, malformed tuple/password -> PARAMETERS.
Absent saved account -> SSH_PASSWORD_MISSING; mismatched account -> fail before credential copy,
never fall back to another entry.
Foreign content -> SSH_PROFILE_UNSUPPORTED; changed vault/epoch -> VAULT_CHANGED.
Cancel/lock/expiry preserve the original typed errors; durable-but-unconfirmed writes ->
VAULT_COMMIT_UNCERTAIN. Return only fixed bounded error text, no raw secrets/exceptions.

#### 5. Good / Base / Bad Cases

Good: explicitly save tuple A, reconnect A with an empty frontend password and exact native
account selection, then forget A while tuple B/TOTP/trust remain. Base: old generated profile
and pureTOTP continue; default supplied password never becomes a persistent entry.
Bad: select by username alone, concatenate ambiguous tuple fields, silently use a saved password
after target editing, or serialize password bytes into defaults/events.

#### 6. Tests Required

Actual encrypted store round trips for create/update/one/all delete and mixed preservation;
tuple boundary/Unicode/cross-port/cross-user/cross-host mismatch and metadata tampering;
current typed read Account checks, preproof rejection and original lock/cancel/epoch/expiry cases;
commit claim/uncertain and validator loan mutation. Flutter exact payloads/stale status/forget
confirmations and layout remain separate; Android runtime requires current explicit authorization.

#### 7. Wrong vs Correct

Wrong: read a saved password into Flutter and reuse it after editing the host.
Correct: publish only saved availability; native resolves the exact Account and performs the
existing proof-bound selected read at authentication time.

## Config and private-key connection

2026-11-16: [ordered authentication options](ssh-authentication.md) extend
CSCP/CSPP to v5 for the planned server-driven flow. Existing explicit paths and
legacy v1–v4 decode remain; a missing order is unknown, never guessed.

2026-11-16: [RequestTTY](ssh-session-policy.md) consumes the existing direct-plan field;
`no`/`false` bind a no-PTY shell to the authenticated owner. Manual/default behavior,
other unconsumed-option refusals and config/credential guards remain unchanged.

2026-11-02: [standalone KBI](ssh-authentication.md) extends CSCP/CSPP to v2 with an
actual keyboardInteractiveAuthentication flag. Explicit config KBI has no selected key,
retains current source/effective target/trust checks and never falls back to key/password.
Existing private-key authentication and its key/public ownership proofs remain required.

2026-11-02: the later [explicit config identity selection](ssh-config-import.md)
supersedes product IdentityFile path eligibility below: user CONFIG imports before keys, original
paths are hints, and the user explicitly chooses a managed key at connection. Generic native
strict modes remain unchanged; do not remove other config/trust or secret-release checks.

[Private-key deletion](ssh-key-deletion.md) extends this contract: safe absent static
IdentityFile declarations are representable in stored CONFIG after metadata refresh. Imported
profiles keep identity hints independently; the actually selected key must still be current.

The original clear-key product contract below is extended by
[encrypted private keys](ssh-authentication.md). Use that contract for phrase-aware
public extraction, encrypted import/unlock, optional persistence and selected CSKB delivery;
do not apply the earlier encrypted refusal to that approved production path.

### 1. Scope / Trigger

2026-11-02 user scope: one config file imports multiple concrete Host connections; private
keys are imported independently. Directory scanning/batch import and desktop path adaptation
are withdrawn. Preserve existing imported vault objects and the protected editor/paste flow.

Extend the same production model/connector described in
[the current contract](../../../design/ssh-key-config-connect.md). The selected user case uses
an ordinary OpenSSH private key without a passphrase and a password-disabled endpoint.
Do not infer delivery from the pre-existing parser/private USERAUTH APIs or old password tests.

### 2. Signatures

`SshKeyMaterial.inspect(byte[], long)` returns public-only Status/kind/algorithm/fingerprint and
owned publicBlob/publicLine copies. It uses `ctos_ssh_material_export_public(...)` through JNI.
`SshConfigEvaluator.prepareDirectDetached(guard)` and `directPlan()` return an immutable direct
plan from the actual pinned Options, via the existing owned opaque registry.

Host UI methods: `ssh.library`, `ssh.importFile`, `ssh.importCommit`, `ssh.importCancel`,
`ssh.configRead`, `ssh.configPreview`, `ssh.keyConnect`, `ssh.configConnect`; preserve the prior
password API and ctos/ssh review/state events. Exact metadata payloads belong to the current
domain contract and typed Dart boundary; no method returns private key/credential bytes.
`ssh.importFile(requestId,kind,path)` uses `kind=config` with default `.ssh/config`, or
`kind=privateKey` with the explicit path/source-name fallback. There are no `ssh.directory*`
methods or directory preview payloads in the current product contract.

### 3. Contracts

Public extraction parses the supplied actual private container, applies existing software key
policy and a fixed-domain local signing/verification proof, then returns the real raw public
blob. Digest/fingerprint/test peer are not replacements. CSKE v1 header56 binds status/kind/
flags/blob length/public SHA256 to the full blob. Input<=1MiB, original BOOTTIME deadline<=60s;
unsupported and malformed outcomes carry no key/proof fields. The no-phrase NEEDS outcome has
no public proof; phrase-aware extraction and retry follow the extension. No returned signature
or arbitrary signing payload. Wipe all private and JNI scratch on every exit.

Generic Direct mode adds strict active-declaration policy to the same lexer; old effective/catalog/
audit/resource modes remain unchanged. Keep actual Host/Match/Include/first-value/identity-list
semantics. Final plan includes real tuple, ordered expanded managed IdentityFile/known_hosts,
auth enabled flags, identitiesOnly, timeout, PTY and strict host policy. Resolve identity paths
using identity semantics, not Include's relative base. Diagnose unsupported/CWD/external paths
with actual object/line. The consumed [server-alive settings](ssh-session-policy.md) travel in
the v4 plan; never silently drop jump/forward/RemoteCommand/HostKeyAlias, other unconsumed
keepalive settings, algorithm overrides or any other unconsumed declaration. Strict YES rejects unknown trust;
ASK requires the existing actual fingerprint approval. Multiple actual trust sources must be
consumed or visibly refused, never silently truncated to the first one.

Use the existing guarded bundle transaction for files plus explicit immutable metadata changes.
Bind original source/proposal/candidate, preserve unrelated entries/files/relations, and check
actual private/public material and role/selection/account at final typed release. No secret
reads based solely on a claimed KeyBinding/KEY Account. A supported-graph validator is not a
blank or partial-only inspector; complex metadata restore approval remains closed.

SAF input reads bounded streams into host-owned arrays; no plaintext ToolFiles stage, external
write, persistent grant or URI reread after review. Picker, preview, confirm and final receipt
retain original epoch/revision/registration/deadline/cancel. Replacement is exact and explicit.
ConfigRead returns CONFIG only; source known_hosts never automatically becomes trusted.
Mixed key material must survive old password defaults/status/save and forget-all operations.
One CONFIG may contain multiple concrete Host aliases. Catalog supplies aliases and real direct
evaluation supplies each effective tuple/binding; Host patterns remain rules, not synthetic rows.
CONFIG bytes are not rewritten for desktop absolute paths. A renamed source `config.bin` can
still be imported to explicit `.ssh/config`; an empty private destination preserves its actual
source basename. Never strip suffixes or assign identities based solely on matching names.

Library key IDs bind managed path AND actual public identity. Host rows carry an authenticated
source/epoch/revision/alias binding; configConnect must require/recheck that exact binding before
mutation/TCP. Replacing a key invalidates old IDs and only its dependent runtime KEY Accounts.
Typed private release resource is exactly `path + '\0' + keyIdentity`, checked at both admission
and delivery; path-only comparison rejects the valid selected request or loses identity binding.
Synthetic KEX fixtures need a nonzero session binding; never relax production proof validation.
Generated config must quote/escape actual accepted key paths, covered by the real pinned lexer.
SAF provider query/open/read is synchronous: bounds and original cancel/deadline are checked
after return, not a guarantee of hard wall-clock interruption inside an external provider.

Session startup must consume the exact selected view root and trust path. Legacy password
defaults `ssh/config` / `ssh/known_hosts` are compatibility defaults, never authority for a
key/config view rooted at `.ssh/ctos-manual` or `.ssh/config`. Java passes actual knownHostsPath
through managed socket open; C derives the root from the validated view and requires a real
CONFIG entry with the selected KNOWN_HOSTS direct reference. Never synthesize aliases or skip
these gates to make paths agree. Cover all three roots at real native startup, the Java path
handoff, and independent key-only interoperability using the actual `.ssh/` product paths.
The offered-host issuer must apply the same actual-root/exact-trust-reference rule at KEX;
successful open/banner alone does not exercise that later consumer. Regress actual host
NEW/KNOWN/changed/revoked classification and Android import->approval->authentication->PTY.

### 4. Validation & Error Matrix

Malformed/unsupported key -> explicit fixed refusal before import or authentication; encrypted
key without a phrase -> original-ticket protected unlock per the extension.
Missing Include/identity -> supplement/edit/cancel, no half graph commit. Changed source/role/
selected identity or lost protection -> fail before secret copy. Late write cancellation ->
shared uncertain result and lock, not a false no-effect receipt. Config auth disabled/unsupported
direct plan -> fail before TCP/credential use; no password or direct-connect fallback.
Diagnostics expose bounded source/path/line/codes, never raw key bodies or exception payloads.
External absolute or unresolved CWD identity references remain strict in generic modes; imported
profile mode projects them as hints and requires explicit managed-key selection. Nonidentity
dependency/policy failures remain refusals, with no automatic identity or password fallback.

### 5. Good / Base / Bad Cases

Good: native derives public key, exact key/config import commits atomically, Host alias evaluates
to the shown tuple/key, real KEX and publickey SUCCESS precede PTY. Base: previous password and
TOTP data remain usable. Bad: use a canned fixture public blob, parse config in Dart/Java,
persist files before their bindings, auto-trust imported records, or keep a successful old key
selection after source replacement.
Good: one supplied CONFIG yields two concrete Host rows with distinct effective targets and
bindings. Bad: interpret “multiple connections” as permission to scan a filesystem tree.

### 6. Tests Required

Real C public export/proof software matrix and old material cases; strict native plan and old
parser mode matrices; Java malformed wire/owner/deadline/cleanup, actual encrypted graph
transactions, source replacement/role/key binding and mixed preservation. Flutter protected
imports/editor, preview/replace/cancel/uncertain, key-only empty password, real-metadata Host
selection, stale/lifecycle and narrow/landscape/large-text paths. Independent sshd must disable
password and prove non-echo PTY output; Android import/JNI/UI and actual server require distinct
current authorization/evidence. Main serializes all builds; record only actual results.
Multi-host coverage keeps native catalog/effective parsing separate from Flutter: the latter
tests one config import/commit, both resulting rows, each exact selected tuple/alias/binding and
no password fallback; mock metadata is not proof of native config parsing. Removing directory
code must preserve normal/fixture compilation and retain existing imported file objects.

### 7. Wrong vs Correct

Wrong: the key parser passed, therefore the installed APK supports private-key login.
Correct: separately verify user-selected import, stored identity, actual selection/KEX/key-only
authentication and terminal handoff; keep engine-only evidence explicitly scoped.

Wrong: silently relocate desktop IdentityFile paths or drop other unsupported declarations to
make an import look successful. Correct: preserve CONFIG bytes, project original identity hints,
and require explicit managed-key choice while retaining nonidentity dependency/policy refusals.

## Encrypted private-key connection

### 1. Scope / Trigger

Extend the single production direct/config connector per
[the selected contract](../../../design/ssh-encrypted-key-connect.md). This supersedes the
earlier product refusal of encrypted private keys; historic context-free inspector/pair proof
contracts stay strict. No additional SSH engine, plaintext staging, generic secret API or
automatic format migration. Preserve password, TOTP, trust and screen-lock disconnection.

### 2. Signatures

- `SshKeyMaterial.inspect(body, phrase, deadline)` returns public-only CSKEv1 metadata;
  existing no-phrase Java overload and strict old C export remain available. Product C export:
  `ctos_ssh_material_export_public_with_passphrase(body,len,phrase,phrase_len,deadline,out,len)`.
- `ssh.importUnlock(requestId,ticketId,binding,passphrase) -> SshImportPreview`;
  previews add `needsPassphrase:bool`, library keys add `encrypted:bool,hasSavedPassphrase:bool`.
- `ssh.keyConnect` / `ssh.configConnect` add `passphrase:string,useSavedPassphrase:bool,
  savePassphrase:bool`. Missing trio retains old clear-key behavior; partial trio rejects.
- `ssh.forgetKeyPassphrase(requestId,keyId,all) -> {forgotten:true}`; `all=true` requires
  empty keyId. It does not change the existing password-only forget API.
- `AppSecrets.newKeyPassphraseMutationContext`, `beginKeyPassphraseMutation`,
  `saveKeyPassphrase`, `forgetKeyPassphrase` reuse the guarded shared entry mutation pipeline.

### 3. Contracts

Private bytes <=1MiB; phrase <=8192 UTF-8 bytes, no NUL/unpaired surrogate. Native original
BOOTTIME deadline <=60s, all owned input/phrase/wire arrays wipe on every exit. CSKE parsed
flags1(clear)/3(encrypted), failure flags0/2 with no public blob/digest/kind; append
BAD_PASSPHRASE status4 without renumbering old outcomes. Product export enforces current
encryption policy, actual decrypt, complete eligible legacy PEM DER consumption, actual public
derivation and fixed-domain local sign/verify. Encrypted PKCS8 or excessive KDF remain unsupported.

Import retains exact bounded encrypted bytes in a host ticket under original request epoch,
revision, validator registration, deadline and cancel guard. Unlock uses fresh request ID and
exact original ticket/binding, does not reread URI or renew budget. Wrong phrase permits retry;
lock/cancel/expiry/source change closes owned input. Only verified public review becomes
committable. Store the original encrypted container and its proved PUBLIC/KeyBinding atomically;
never persist the import phrase or silently remove the file's own encryption.

Ordinary source admission of an unsaved encrypted key verifies the native bounded envelope
policy plus exact allowed PUBLIC/PRIVATE/KeyBinding paths, IDs, public blob/algorithm/identity,
unique explicit phrase ownership, Accounts and CONFIG references. It is not a decrypted pair
proof. Each actual import and selected use requires actual decrypt/public equality. A stored
phrase is additionally checked against its exact binding. Unrelated operations must not ask for
all unsaved phrases. Historic generic inspector ambiguity must not substitute for explicit
production binding. Complex metadata restore remains closed.

Canonical `SshKeyPassphrase` owns one SSH_KEY_PASSPHRASE Entry per exact KeyBinding; identity
is `key:` + private identity, stable entry ID includes the key locator. Save/update and link,
single/all forget and unlink are one guarded candidate transaction, preserving unrelated data.
Any private container replacement removes the old phrase link/entry, even for the same public
identity. No two-step durable entry/link write and no fallback to a phrase at another path.

Connector checks original source/config/key selection and local decrypt/public equality before
TCP or explicit save. Default transient phrase uses `SshTransientKey`, a fresh once ID, exact
role object/selection/public key/container digest/Account/target/owner thread/original deadline.
It keeps the actual CSASv2 selection. Only that opaque host source can issue its bound typed
PRIVATE read; after actual host/KEX proof and final guarded read it creates one CSKBv1 bundle,
then wipes source/copies. A synthetic entry ID must never authorize a persistent bundle read.
Saved PRIVATE_BUNDLE validates exact `path + NUL + identity + NUL + entryId`, matching binding,
Entry type/identity, Account, role/target and public blob at admission and delivery.

Successful authentication retires phrase material. Lock, foreign mutation, cancel, expiry or
old callbacks revoke pending work; shell service lifecycle stays unchanged. Explicit save can
precede TCP after local proof; do not promise rollback if remote login subsequently fails.
Late ambiguous durable effects lock and return existing uncertain status. Reconnect hints hold
public selection only, never a phrase or prior receipt.

### 4. Validation & Error Matrix

Missing phrase -> SSH_KEY_PASSPHRASE_REQUIRED and input action; incorrect phrase ->
SSH_KEY_BAD_PASSPHRASE and explicit retry; unsupported container/KDF -> SSH_KEY_UNSUPPORTED.
Missing saved phrase -> SSH_KEY_PASSPHRASE_MISSING; stale ticket/key/source -> existing expired /
changed failure. Contradictory phrase modes or oversized/NUL text reject before TCP. Unknown
host still requires actual fingerprint approval; no publickey/password fallback. Mutation
uncertainty remains VAULT_COMMIT_UNCERTAIN, never a fabricated successful deletion/no-effect.

### 5. Good / Base / Bad Cases

Good: unlock original imported ciphertext, compare actual public subject, later type a fresh
one-use phrase or explicitly reuse the saved bound phrase. Base: clear-key and password payloads
still work; forgetting key phrases preserves files and TOTP. Bad: accept NEEDS as full pair
proof, save import input by default, rewrap clear private bytes, or reuse by public identity alone.

### 6. Tests Required

Real ARM material/proof matrix: all software algorithms, approved encrypted OpenSSH/PEM,
wrong/missing/correct phrases, KDF bounds, complete DER, policy refusal, deadline and wiping.
JVM: malformed wire; actual core/store entry+binding atomicity; wrong key/account/selection;
transient once/host-KEX/final copy, saved bundle, same-public replacement, orphan/cross-key
ownership and single/all preservation/cancel. Injected native validators do not prove native
decryption. Flutter: original-ticket retries, late/background cancellation, modes and resets,
confirm/uncertain forget, narrow/landscape/2x layout. Real SSH interop and Android product paths
are separate evidence; build success is not device execution.

### 7. Wrong vs Correct

Wrong: an SSH_KEY_PASSPHRASE entry is written first, and a second write links the key later.
Correct: produce one owned source-bound candidate containing both Entry and KeyBinding change,
validate it outside the core lock and commit with the existing unique effect claim.

Wrong: turn a transient CSASv2 selection into an unguarded no-phrase selection to read the key.
Correct: retain the exact selection and require its opaque transient source at the typed read
context, then bind final bundle publication to the actual host/KEX proof and original request.

## Explicit key associations

### 1. Scope / Trigger

Use [the contract](../../../design/ssh-key-association.md) when proving a caller-selected
private/public or private/certificate-subject pair from an actual exclusive VaultManifest
loan. This is a fixed local signing proof, not whole-manifest association discovery,
certificate trust, password-target validation or semantic admission. No provider/reviewer
registration, production restore or connector opening follows from MATCH.

### 2. Signatures

```java
new SshManifestKeyAssociationInspector().inspect(manifest,
    pairs, originalDeadline, cancellation);
new Association(privateFileId, peerFileId, passphraseEntryIdOrNull);
```

```c
ctos_ssh_material_verify_pair(peer_type, private_body, private_length,
    phrase, phrase_length, peer_body, peer_length, original_deadline, output60);
```

New JNI `SshManifestKeyAssociationInspector.Native.verify` adds one export; old material1,
config15/session19 and CSMIv1 remain unchanged. Native slices are synchronously borrowed,
with no registry, mapping, handle or live auth capability.

### 3. Contracts

Creator-thread, one attempted job; ThreadLocal rejects same/cross-instance reentry.
Snapshot 1..128 immutable exact-ID tuples; reject duplicates. Resolve PRIVATE then PUBLIC
or CERTIFICATE in the supplied manifest, independently of labels/paths/suffixes. A selected
phrase must be the exact SSH_KEY_PASSPHRASE entry and its identity must equal `key:` plus
selected private identity. Other same-identity entries do not make this selection ambiguous.
Omitted phrase stays null; never guess, copy unrelated secrets or retry alternate phrases.

Establish all cleanup slots before sensitive copies; clone each selected file/phrase once.
Per-body<=1MiB, all manifest files<=8MiB, phrase1..8192/noNUL; sum private+peer bytes for
every tuple including repeats<=64MiB. No closure of caller loan or erasure of its arrays.
Reuse one <=60s original BOOTTIME deadline through preflight/copy/native/result/cleanup and
final publication. Atomic cancellation returns promptly, but a synchronous KDF/crypto call
is not preemptible; do not start extra workers to conceal this boundary.

Refactor shared owned-key private/public parsers in ssh_material_inspect.c, preserving old
CSMI results. Strict pair rejects traditional encrypted PEM before parser/KDF; clear key
with a nonempty supplied phrase is UNSUPPORTED, not MATCH with an ignored credential.
Supported encrypted OpenSSH retains shared aes256-ctr/bcrypt/salt1..64/rounds1..64 policy.
Plain PEM retains the existing complete top-level DER SEQUENCE check, not a new proof of
arbitrary DER canonicality. Existing material/auth format compatibility is unchanged.

Demote a copied certificate subject before shared software-key policy/digest/equality.
New pair only: all present RSA n/e/d/p/q/dmp1/dmq1/iqmp<=16384bits and no multiprime.
This check occurs after parser return; PEM RSA_blinding_on and other existing parser work
remain nonpreemptible. Do not tighten shared auth/key policy as a side effect.
Equal public fields are necessary; then sign fixed `ctOS SSH key association proof v1`
domain (including its NUL) plus canonical plain subject SHA256. RSA uses rsa-sha2-256;
other software keys use their plain SSH name. Bound signature to16KiB, check sigtype and
verify using the peer plain subject. Never accept caller signing data or return signature.
Embedded certificate signature parsing does not establish trusted CA/time/principal/use.

CSKAv1 exactly60 bytes: big-endian u32 magic0x43534b41/version1/status/kind/flags/stage/peerType,
then32-byte plain subject SHA256. Status0 MATCH,1 MISMATCH,2 MALFORMED,3 UNSUPPORTED,4 NEEDS,
5 BAD. Stage0 COMPLETE,1 PRIVATE,2 PEER,3 RELATION,4 SIGNER. Only MATCH/0, MISMATCH/3|4,
MALFORMED|UNSUPPORTED/1|2 and NEEDS|BAD/1 are valid. Allowed flags ENCRYPTED1/PAIR_ONLY4/
PUBLIC_EQUAL8/SIGNER_VERIFIED16;4 required. Only MATCH carries both8+16, kind1..5 and nonzero
digest. All failure kind/digest/proofbits zero; NEEDS/BAD encrypted. PeerType3|4 must match
actual selected file. Java independently enforces all closure and immutable metadata.
Report explicitPairsOnly=true/admissionComplete=false/trustChecked=false/
credentialTargetsChecked=false. allRequestedPairsMatch quantifies only this nonempty list.

### 4. Validation & Error Matrix

Wrong ID/type/phrase metadata, bounds, duplicate tuples, wire/lifetime/owner faults reject
the whole job with fixed IOException and no prefix report. Ordinary material results remain
per-entry; public inequality is MISMATCH/RELATION and failed signing proof MISMATCH/SIGNER.
SSH_ERR_ALLOC_FAIL maps ENOMEM; SYSTEM/LIBCRYPTO map EIO and whole-job failure, never material
mismatch. All native output is zero on system/lifetime failure. Preserve pending JNI
exceptions. All owned keys/buffers/signature/phrase/wire copies clean up on Error as well
as normal exits. JNI bounded heap scratch is not a claim that all OpenSSL heaps are locked.

### 5. Good / Base / Bad Cases

Good: exact selected phrase decrypts an OpenSSH private key, plain peer subject matches and
real sign+verify yields MATCH. Base: omitted phrase on encrypted input yields NEEDS with
no proof fields. Bad: identical serialized public fields with a different Ed25519 seed
yields MISMATCH/SIGNER, not MATCH; caller arrays survive and all owned copies are wiped.

### 6. Tests

Use testSshKeyAssociationHost/StaticHost for strict NDK builds; execute the static ARM
binary under QEMU separately. New C matrix includes the old material baseline, actual
five software kinds, cert subject, inconsistent Ed25519 seed, RSA component/multiprime
limits, pre-KDF refusals, system/signature faults and deadline/output cleanup. Run original
material standalone to preserve its independent7784-check evidence. JVM injected binding
proves exact IDs, ownership, wire closure, lifecycle and64MiB/128pair budgets, not crypto.
Platform fixture is opt-in and separately scoped; compilation is not Android runtime.
Normal/fixture lint, package isolation, signer, JNI exports and shared library bytes also
need verification. Actual results belong in [verification](../../../design/verification.md).

### 7. Wrong vs Correct

Wrong: `if (sshkey_equal_public(private, peer)) return MATCH;` accepts a serialized public
field without proving usable secret material. Correct: require public equality, fixed
domain sign, checked signature type and successful verify with the demoted peer subject.
Whole-certificate digest equality, label/suffix pairing, automatic phrase selection,
caller payload signing and promoting MATCH to trust are also forbidden.

Check actual supplied loan, exact phrase IDs, omitted phrase, cleanup ownership before
copy, repeated-work budget, plain subject, proof failure/system separation, RSA components,
old CSMI compatibility, original deadline and zero failure fields. Keep association
authority/coverage, password account/target, full format validity, certificate trust and
final Request/provider/restore/connector obligations explicit.

## All private material

### 1. Scope / Trigger

Use [the contract](../../../design/ssh-private-material-ownership.md) to visit every supplied
PRIVATE_KEY and every nonTOTP entry without a live vault/view/role. This complements explicit
pair proof; it does not supply a persisted private-peer graph, password account model,
certificate trust or complete admission. Keep v1, providers and restore/connector unchanged.

### 2. Signatures

```java
new SshManifestPrivateMaterialInspector().inspect(manifest, originalDeadline, cancellation);
static native byte[] verifyPrivate(byte[] body, byte[] phrase, long originalDeadline);
```

```c
ctos_ssh_material_verify_private(body, length, phrase, phrase_length, deadline, output60);
```

One new private-material JNI; original config15/session19/material1/pair1 remain. No handle,
registry, mapping, socket or caller signing payload. Body slices borrowed synchronously.

### 3. Contracts

Interpret existing v1 phrase `key:`+private.identity exactly. A phrase with zero private
candidates is ORPHAN, multiple private candidates AMBIGUOUS_PRIVATE; one private candidate
but multiple phrases AMBIGUOUS_PASSPHRASE; only both unique OWNER_RESOLVED. Invalid typed
namespace INVALID_NAMESPACE. Preserve unique private locator even for duplicate phrases;
multiple/zero owner, invalid namespace and password have null/-1 locator. Never compare
secret bytes to resolve duplicates or select the first phrase. Legal v1 already rejects
orphans/invalid phrase namespace; retain its structure checks.

Each private with no phrase is verified with null, including repeated identities with zero
phrases. A unique private+phrase selects that exact entry; ambiguous private ownership yields
OWNER_AMBIGUOUS, null phrase/-1 and null verification, no copying/JNI for that private.
Password target: namespace is TARGET_DEFERRED, other namespace INVALID_NAMESPACE. Suffix
stays opaque; never parse usernames from examples, clone passwords/TOTP or unrelated bodies.

Reuse shared strict owned-private parser, software policy, all RSA component16384bit/no
multiprime policy, digest and signing helper. Clone public fields from parsed private as
plain subject; fixed domain `ctOS SSH private material proof v1` including NUL plus canonical
plain subject SHA256 is signed and verified with that subject. RSA rsa-sha2-256, sig<=16KiB,
checked sigtype, no signature returned. No fabricated external peer or public-pair guarantee.
Legacy encrypted PEM refused before parser/KDF; clear private+phrase unsupported, bounded
OpenSSH encryption unchanged. Existing parser nonpreemptibility/cost precedes RSA bounds.

CSKPv1 exact60 bytes: u32 magic0x43534b50/version1/status/kind/flags/stage/materialType2 then
32-byte public subject SHA256. Status MATCH0/MISMATCH1/MALFORMED2/UNSUPPORTED3/NEEDS4/BAD5;
only MATCH/COMPLETE0, MISMATCH/SIGNER4 and other/PRIVATE1. Allowed flags ENCRYPTED1/
PRIVATE_ONLY4/DERIVED_SUBJECT8/SIGNER_VERIFIED16;4 required,8+16 together only on MATCH.
Only MATCH has kind1..5/nonzero digest; failure kind/proofbits/digest0, NEEDS/BAD encrypted.
Java rejects other lengths/magic/version/type/enum/combination. CSKA/CSMI not reinterpreted.

Creator-thread, oneattempt, cross-instance ThreadLocal guard, same<=60s BOOTTIME deadline
through preflight/copy/per-key/native/cleanup/final publication, atomic cancellation. Up to
128files/1024entries, body1MiB/allmanifest8MiB, selectedphrase1..8192/noNUL. Establish cleanup
slots before copies, each private/selectedphrase copied once, private bytes processed<=8MiB.
No closing/erasing caller loan. Native/JNI bounded heap scratch is not all-heap locked memory.

Immutable private and nonTOTP lists preserve actual ordinals. Report allPrivateDeclarationsVisited
and allNonTotpCredentialsVisited=true even if visited material/owner fails; allPrivateMaterialsVerified
only every nonambiguous private MATCH, allPassphraseOwnersResolved only every phrase OWNER_RESOLVED
(both allow empty set). Always admissionComplete/keyAssociationsChecked/passwordTargetsChecked/
trustChecked=false; TARGET_DEFERRED must remain visible, not swallowed by other aggregate booleans.
Material verification quantifies this strict supported subset and signing consistency, not
general DER canonicality or complete consumption of every private-key format.

### 4. Validation & Error Matrix

Material failures and ownership defects stay explicit per-entry; malformed API, wire, bounds,
cancel, expiry, owner/reentry or JNI failures reject entire job, no prefix. ALLOC→ENOMEM,
SYSTEM/LIBCRYPTO→EIO/-1/output0, never MISMATCH; signature material failure→MISMATCH/SIGNER.
Finally wipe every exclusive body/phrase/wire on IOException/Runtime/Linkage/Error and normal
return, then original lifetime fence. Cancellation does not erase a still-borrowed input or
create another worker to hide nonpreemptible KDF/crypto.

### 5. Good / Base / Bad Cases

Good: unique phrase owner and correct bounded OpenSSH phrase yield OWNER_RESOLVED+MATCH.
Base: two same-identity clear private files and zero phrases each get actual self-proof.
Bad: two same-identity private files plus one phrase cause AMBIGUOUS_PRIVATE and no native
attempt/ambiguous secret copy; two same-owner phrases remain ambiguous even if bytes equal.

### 6. Tests Required

Strict testSshPrivateMaterialHost/StaticHost builds and separate real ARM runtime exercise all
five software kinds, inconsistent Ed secret, phrase modes, RSA, KDF/refusal, system/signature
faults and every publication deadline/effects0. Preserve independent original pair/material
matrices. JVM uses independent CSKP vectors, actual supplied candidate bytes, all-private and
credential coverage, unique/duplicate identity and phrase handling, no unrelated copies,
immutable partial reports, whole-job failure/wiping, creator/oneattempt/reentry and original
deadline/final fence. Do not weaken v1 to test impossible orphan/namespace loans. Opt-in
platform fixture compilation is not Android runtime; normal/fixture lint/APK isolation and
native bytes/exports need actual verification in [results](../../../design/verification.md).

### 7. Wrong vs Correct

Wrong: treat duplicate private identity as unconditional invalidity, auto-select a phrase,
call PARSED a signing proof or turn target:test@example:22 into an invented account record.
Correct: audit exact existing metadata and actual private bytes; keep ambiguity, deferred
target, nonpreemptible parser costs and missing graph/trust/full admission explicit.

## Certificate facts

### 1. Scope / Trigger

Use [the contract](../../../design/ssh-certificate-facts.md) to inspect every supplied
CERTIFICATE without a live vault/view or fabricated host/user/purpose/approved CA/time.
Embedded-signature consistency and algorithm policy are facts, not trusted CA, current
validity, principal applicability, revocation or complete admission. Preserve v1, old
material/pair/private APIs and production certificate/provider/restore/connector gates.

### 2. Signatures

```java
new SshManifestCertificateInspector().inspect(manifest, originalDeadline, cancellation);
static native byte[] inspectCertificate(byte[] body, long originalDeadline);
```

```c
ctos_ssh_material_inspect_certificate(body, length, deadline, output168);
```

One new certificate JNI; old config15/session19/material1/pair1/private1 unchanged. Native
borrowed slices are synchronous, with no registry/handle/mapping/signing callback.

### 3. Contracts

Reuse text_bounds and parse_public(CERTIFICATE), not a second cert/parser or custom crypto.
Upstream cert_parse verifies embedded CA signature before app policy. Copy/demote subject;
subject and embedded CA must meet shared software policy and pair RSA component16384bit/
no-multiprime bounds. CA signature allowlist exactly ssh-ed25519, ecdsa-sha2-nistp256/384/521,
rsa-sha2-256/512; call sshkey_check_cert_sigtype and map actual signature_type. New operation
rejects parsed legacy ssh-rsa/SHA1 as UNSUPPORTED; old operations keep their policies.

Preserve actual USER1/HOST2, serial/valid_after/valid_before, principals count and raw
critical/extensions section byte lengths. Hash three distinct roles with separate results:
retained whole certblob, canonical plain subject, canonical embedded CA public serialization.
Hashes need not be unequal (subject and CA can be the same key). Snapshot parsed physical
record line before key_result resets result.line. No keyID/principal/option strings returned.
Empty/duplicate/nonUTF8/trailing-NUL-normalized principals and unknown options/time intervals
remain parsed facts, not raw canonicality/semantics claims; do not read wall clock or call
contextual cert_check_authority with a fake/null target to imply generic trust validation.

CSCFv1 exact168bytes: u32 magic0x43534346/version1/status/flags/type/subjectKind/caKind/
signatureAlgorithm/principalCount/criticalBytes/extensionBytes/sourceLine (offset0..44),
u64 serial48/after56/before64, SHA256 cert72/subject104/CA136. FACTS0/MALFORMED1/UNSUPPORTED2;
flags precisely7 for FACTS,1 otherwise. FACTS type1|2, kinds1..5, sigEnum1Ed/2EC256/3EC384/
4EC521/5RSA256/6RSA512; CA kinds1..4 require same enum,5 requires5|6. Principals0..256,
section bytes0..1MiB, physical line1..16384, each digest nonzero. All failure facts/u64/digests
zero except sourceLine0..16384. Unsigned u64 values retain every bit in Java serialBits/
validAfterBits/validBeforeBits, including high-bit/MAX; never signed-reject/compare time.
Strict decoder rejects any other length/header/enum/combination/trailing bytes or protocol.

Creator-thread, oneattempt, cross-instance ThreadLocal, original<=60s BOOTTIME through
preflight/copy/parse/hash/cleanup/output/JNI write/Java final wipe fence; cancellation atomic,
not preemptive parser/crypto and no extra worker. All128file/1024entry counts and1MiBbody/
8MiBmanifest totals preflight before copy. Only CERT bodies copied, once each, with cleanup
slots established first; no private/phrase/password/TOTP/unrelated bodies. Output<=21504bytes.
Zero certificates no JNI but same final fence. No close/erase of caller's exclusive loan.

Immutable entries preserve actual file ID/path/identity/ordinal/status/sourceLine and nullable
Facts. Facts contain only numeric/public data above. Report allCertificateFilesInspected=
factsOnly=true; admissionComplete/trustChecked/timeValidityChecked/principalApplicabilityChecked/
revocationChecked=false. allCertificateFactsAvailable quantifies allCERT statusFACTS, empty true.

### 4. Validation & Error Matrix

Malformed material or parsed-but-policy-unsupported cert is a per-file result, not FACTS;
input bounds/API/lifetime/wire/JNI failures deny whole job, no prefix. ALLOC→ENOMEM and
SYSTEM/LIBCRYPTO→EIO/-1/output0 when these errors reach wrapper; upstream masks some deep
getter/CA errors as format errors, which cannot be reconstructed here. Postparse policy
does not gate earlier embedded verification costs. Preserve pending JNI exceptions, bounded
heap scratch and wipes; no claim all parser/OpenSSL heaps are locked. Every normal/IOException/
Linkage/Runtime/Error/cancel/expiry exit wipes exclusive bodies/wire and fences publication.

### 5. Good / Base / Bad Cases

Good: valid modern embedded signature yields exact three public digests and numeric facts.
Base: expired host certificate with uint64MAX serial remains FACTS and timeValidityChecked=false.
Bad: forged signature→MALFORMED, parsed RSA SHA1→UNSUPPORTED, zeroed success digest or facts on
failure→whole-job wire rejection. Neither valid embedded CA nor facts-only success approves KEX.

### 6. Tests Required

Strict testSshCertificateFactsHost/StaticHost and separate ARM runtime cover real subject/CA
kinds, type, u64 bits, sourceLine, independent digests, SHA1 rejection/SHA2 success, retained
time/principal/options facts, malformed input/signature/framing/bounds, system/deadline/output
cleanup/effects0. Preserve old material/pair/private matrices; generated PEM truncation-case
CHECK counts can vary, so use actual logs/source hashes/exit codes. JVM independent CSCF vectors,
allCERT supplied input/copy/ownership, no unrelated secrets, immutable limited booleans,
unsigned extremes, lifecycle/Error/reentry/final wipe and budgets. Platform fixture uses a
public synthetic cert and exact opt-in; compilation is not Android runtime. Normal/fixture
lint/packaging/signature/exports/library sections need actual [results](../../../design/verification.md).

### 7. Wrong vs Correct

Wrong: equate embedded signature with approved CA, use signed comparisons for SSH u64, hash
the whole cert as its subject, discard physical sourceLine during hashing, or call contextual
authority checks with invented input. Correct: retain exact typed public facts, explicit
modern signature policy and all missing trust/time/principal/revocation obligations.

## Keyboard-interactive authentication

### 1. Scope / Trigger

Apply to the explicit standalone KBI method in native transport, selected authentication,
JNI/Java session/connector/mailbox/bridge, config plan and typed Flutter input. Product scope
and exact wire live in [the contract](../../../design/ssh-keyboard-interactive.md).
Local source/tests/build audit and authorized isolated Android runtime passed; human acceptance
remains pending. Android RAM reconnect metadata is not an actual Flutter reconnect-click test.
This spec is not a device acceptance receipt; dated evidence lives in design/verification.md.
Do not confuse KBI's multiple prompt rounds with chained publickey/password→KBI MFA.
The [MFA continuation contract](ssh-authentication.md) also permits automatic intent
for immutable two-stage plans when the actual configuration permits it. Standalone kind3 and legacy plans keep the
single-method rules here; no global relaxation of selected credentials or partial success.

### 2. Signatures

```text
SshNativeSession.Native.beginKeyboardInteractiveAuth(handle)
SshNativeSession.Native.keyboardInteractiveAuthResult(handle) -> int
SshNativeSession.Native.keyboardInteractiveChallenge(handle) -> byte[] CSKIv1
SshNativeSession.Native.respondKeyboardInteractive(handle, byte[] CSKRv1)
ssh.keyboardConnect(requestId,host,port,username,columns,rows)
ssh.configKeyboardConnect(requestId,alias,binding,username,columns,rows)
ssh.keyboardResponse(requestId,ticketId,binding,answers:[string]) -> {accepted:bool}
```

Challenge event type is `keyboardChallenge`; fields are requestId, ticketId, binding, round,
name, instruction, prompts[{text,echo}], remainingMillis, host, port, username and hop.
The endpoint comes from the exact callback-registered selection and its role; hop is in 0–8.
All endpoint fields and hop are required and validated by the Dart parser. Dismissal is
`keyboardChallengeDismissed` with requestId/ticketId. Use the original connection result,
one current attempt and the existing sensitive consumer, not another global listener.

### 3. Contracts

Only actual verified host/KEX and current owner/role/view plus selected CSASkind3 authorize
the KBI method. CSASv1kind3 has username and empty entry/path/identity/public-key fields.
Never route it through generic kind3's stored SSH_PASSWORD lookup. No saved answer or TOTP
read, automatic credential reuse, prompt guessing or fallback to another method is permitted.

Interpret packet60 by the active method: KBI INFO_REQUEST vs password change-required.
KBI sends the fixed keyboard-interactive request with empty language/submethods. Keep at
most one unanswered round. Native owns and validates the current round and consumes its
complete equal-count response exactly once; a Flutter ticket is not native protocol authority.
Only actual USERAUTH_SUCCESS grants authentication; PARTIAL grants no shell or service handoff.
An external SSH boolean follows RFC4251: zero=false and every nonzero value=true. Normalize
echo to canonical0/1 when emitting CSKI; internal CSKI/JVM/Dart validation stays strict0/1.
Do not reject a protocol-valid noncanonical true byte merely because our internal wire is strict.

Strict owned CSKI/CSKR BEv1 framing is in the contract. Limits:16 rounds,0–16 prompts per
round,4096 UTF8bytes per text/answer field,32768 total bytes per wire. Name/instruction may
be empty, prompts may not; empty answers are valid. Reject malformed Unicode/tail/length/
flags/count/echo rather than normalize it into another input. Preserve response order.
Native/JNI/Java temporary byte copies are owned and wiped on all exits. Dart/Java strings
cannot promise in-place erasure; clear references/controllers and prohibit persistence/logging.
Response UTF8 encoding/validation uses explicit bounded byte/char scratch and CoderResult
checks with finally wiping. Convenience encode/decode allocators can hide partial temporary
output when malformed input follows a secret prefix. Do not construct answer Strings while
validating CSKR or rely only on wiping success-path buffers.

Keep the original60s authentication deadline, role/KEX/view/epoch/source/consumer guards;
neither posting a challenge nor answering renews it. Owner publishes a public challenge
snapshot and waits through a bounded mailbox. UI-thread responses only validate and place
owned bounded bytes for the original owner to consume; native session entry stays on owner.
Bind opaque ticket/binding to attempt, method, role/KEX and round. Replays, cross-attempt
answers and delayed delivery cannot release a secret or revive a retired round.
Do not display the original connection form as the prompt's endpoint: preserve the bound
endpoint through deferred and subsequent rounds. Track rounds per hop, reject events from
an earlier hop, and never identify a hop only by endpoint, which can repeat in a route.

Back/cancel/background/lock/stream loss/route destruction retire pending prompts, clear
answers and await original terminal cleanup. Sensitive protection outlives an in-flight
connection response; successful handoff and failed/cancelled cleanup keep their prior rules.
Render a real current challenge as a protected dialog; show all prompts without requiring a
pre-connection option and support successive rounds without extending the original deadline.
Untrusted remote name/instruction/prompt content is body text. Filter control characters
while preserving useful newlines; it cannot become a lifecycle event, local command or URL.

CSCP/CSPPv2 add the KBI flag immediately after passwordAuthentication; oldv1 means no KBI
authority. The flag comes from actual fixed Options, including KbdInteractiveAuthentication
and allowed PreferredAuthentications membership. Explicit selection does not try methods in
sequence. Non-consumed submethod policy and unrelated options remain explicitly unsupported.
Config mode uses current source binding and actual effective host/user/port/trust path both
before admission and final preparation, without requiring an unrelated private key.

RAM-only reconnect modes keyboard/configKeyboard retain public target/alias, never old
binding/ticket/challenge/answer. Reconnect resolves current config and performs fresh host
and authentication checks. It never submits old answers or silently changes authentication.

### 4. Validation & Error Matrix

| Condition | Required behavior |
| --- | --- |
| Zero prompts | Display name/instruction, explicit continue sends count0 |
| Empty answer | Send empty string at its original position |
| Multiple rounds | Fresh round/ticket; old answer has no effect |
| Malformed/oversized/duplicate outstanding request | Fail and clean up, no partial answer |
| Host negative classification | Preserve refusal, publish/send no KBI answer |
| Disabled/missing effective KBI policy | Refuse without changing method/target |
| Partial or authentication rejection | No PTY/shell authority; fixed recoverable error |
| Lock/background/expiry/cancel/old source | Original typed guard error, no renewed deadline |
| Submitted answer after cancellation/replay | accepted=false or existing typed guard failure, no send |

### 5. Good / Base / Bad Cases

Good: actual trusted server asks visible username then masked OTP; user submits both,
responds to a second round, and only actual SUCCESS+PTY yields the existing terminal.
Base: a zero-prompt explanatory round requires explicit continue; an empty answer remains
empty. Bad: parse prompt text to auto-send saved passwords, treat PARTIAL as SUCCESS, or
reuse a previous attempt's response after reconnect.

### 6. Required Tests

Actual encrypted native peer verifies method/request and complete response bytes, multiple
rounds/zero/empty/echo, malformed/count/limit/state/duplicate/owner/role/view failures,
negative-host zero-answer and SUCCESS-only shell. Config tests use actual Options/wire policy,
not invented Java flags. Java tests cover strict wire/ownership/mailbox and original request
cleanup, stale/cross-attempt/replay/timeout/epoch/stream failure plus password/privatekey
regression. Flutter tests cover strict events/answers, both entry paths, protected multi-field
form and late/back/background/forced disposal. Actual-font layout, builds/lint/signing, Android
JNI/protocol and human feedback remain separately labeled gates.

### 7. Wrong vs Correct

Wrong: adding kind3 to generic credential release and using a stored password for any prompt;
or treating everypacket60 as a challenge and handing PARTIAL to a shell.

Correct: bind explicit kind3 to the exact live method/KEX, present its real bounded current
challenge, collect an explicit equal-count response once and wait for true SUCCESS.

## MFA continuation

### 1. Scope / Trigger

Apply to password/publickey PARTIAL→KBI chains for manual/config targets. The connection
form now requests automatic continuation; the older strict opt-in remains a supported wire
contract for existing callers. This does not discover a KBI-only first method.
Product scope and interface freeze live in [the contract](../../../design/ssh-mfa-authentication.md).
Local implementation, protocol/JVM/Flutter checks and normal/isolated APK closure passed;
dated results live in design/verification.md#20261104-ssh-mfa-local, not this contract.
Separately authorized AIO-3568J/API30 actual bridge/JNI/MFA/PTY and cleanup passed;
dated runtime evidence lives in design/verification.md#20261104-ssh-mfa-device.
Do not infer full parent1008, arbitrary MFA, other Android targets or human acceptance from it.

### 2. Signatures

```text
ssh.passwordConnect(..., continueKeyboardInteractive?: bool, autoKeyboardInteractive?: bool)
ssh.keyConnect(..., continueKeyboardInteractive?: bool, autoKeyboardInteractive?: bool)
ssh.configConnect(..., continueKeyboardInteractive?: bool, autoKeyboardInteractive?: bool)
ssh.configPasswordConnect(requestId,alias,binding,username,password,
    useSavedPassword,savePassword,continueKeyboardInteractive?,autoKeyboardInteractive?,columns,rows)
SshNativeSession.continueKeyboardInteractiveAuth()
NativeBinding.continueKeyboardInteractiveAuth(handle,byte[] planReceipt) -> byte[] CSAPv1
ctos_ssh_native_client_continue_keyboard_interactive_auth(client,
    expected_plan_receipt[32],out_stage_receipt[92])
```

For those four methods the two optional fields are mutually exclusive by presence, even
when false; each must be a bool. With both absent or the chosen field false, continuation
is disabled. Standalone keyboard/configKeyboard operations accept neither field. Existing
challenge/response APIs and CSKI/CSKR remain unchanged. RAM reconnect retains optional
strict or automatic intent, never both; omitted means false.

### 3. Contracts

Freeze the original target/user/identity/continuation plan before native open. Preserve the
same selection object/hash, owner/role/view/host/KEX/transport and original60s total deadline.
Runtime active method/stage is separate from immutable first-method selection. Selected
secret release remains once throughout the chain; stage2 has no stored-credential read.

CSASv1/v2 retain their original framing. Opted-in chains use CSASv3: original five
length-prefixed fields followed by BEu32 continuationKind3; flags0, original kind1 or4.
The plan digest includes the suffix. A v3 key with nonempty entry still uses its exact
phrase bundle; version2 alone cannot be the encrypted-key discriminator. Legacy versions
have no continuation authority. Reject unknown versions, kinds, suffixes and trailing bytes.

Only exact current stage1 PARTIAL plus frozen permission and current actual server list
containing the exact KBI token authorizes the single transition. Keep the first secret's
consumed marker set. A malformed/alien transition cannot acquire another owner's rights;
owner-authorized failures after mutation are terminal. Never rewind to SERVICE_READY,
rewrite callback selection, reconstruct TCP/KEX, or retry a partially mutated transition.

CSAPv1 is exactly92bytes BE: u32magic0x43534150, u16version1, u16flags0, u32stage2,
u32originalKind(1|4), u32activeKind3, 32byte planSHA256, u64originalKexCompletionCycle,
32byte originalSessionIdSHA256. Java compares every field against internally captured
proofs, seals a private local stage marker and wipes the temporary receipt bytes. No caller-supplied UI stage or server prompt text
is authority. Bind the mailbox guard to the validated stage plus original plan/host/KEX.

Retain only the current FAILURE's bounded1024byte valid method list; match exact tokens,
not substrings, and clear owned storage on consumption/close. Network partial boolean
follows nonzero=true. Packet60 dispatch uses the active method: password change-required
does not become KBI, and only active KBI may publish questions. KBI retains original prompt,
answer, round, UTF8 and owned-buffer limits from the standalone spec.

First-method complete SUCCESS follows the existing success path. First REJECTED, absent
server KBI, stage2 REJECTED/PARTIAL or requests for another method fail with no fallback,
loop or partial shell authority. Final USERAUTH_SUCCESS plus PTY/shell success is still the
only service handoff boundary; retire all original authentication material there.

CSCP/CSPPv3 add two BEu32 strict bools immediately after the KBI flag:
passwordThenKeyboardAllowed and publickeyThenKeyboardAllowed. Compute from actual Options:
both methods enabled/members and explicit first-method ordinal before KBI; absent preference
allows the explicitly selected chain. These are consumed relative-order predicates, not
claims about arbitrary negotiation. v1/v2 decode both false. Reject inconsistent true when
either base method is disabled. Check initial admission and final preparation before writes
or sockets; unsupported options remain refused rather than ignored. The historical strict
`continueKeyboardInteractive=true` rejects a disabled/reversed chain at preparation with
`SSH_MFA_POLICY`. For `autoKeyboardInteractive=true`, evaluate and freeze the actual
password/key-to-KBI capability from the protected config, compare the two relevant config
preparations, and include continuation authority only if that capability allows it. An
ineligible continuation must not stop a complete first-method success. If the first method
returns PARTIAL with no continuation authority, report neutral `SSH_AUTH_PARTIAL`; it is not
known which further method the server offered. Reconnect reevaluates the current config rather
than retaining the previous connection's effective capability.

configPassword uses actual source binding/effective target/user/trust and password policy.
It cannot reuse the generated manual CONFIG writer or switch trust collections. Saved
password stays exact actual host/port/user-bound; preserve imported CONFIG/key graph bytes
and existing guarded own-write/NEW-CAS behavior. Reconnect resolves new binding and current
target, beginning stage1 again; RAM hints never carry secret, receipt, answer or progress.

CSCP/CSPPv4 retains both v3 chain predicates and adds the separately consumed
[server-alive policy](ssh-session-policy.md); it does not change MFA authorization.

KBI-capable UI attempts use common-vault current challenge guards, protected route lifetime
and original cleanup receipts, including password-save variants. For automatic continuation,
an ordinary first-method success must not depend on receiving a new KBI stream event; admit
a real challenge only after the vault stream is ready under the original request and deadline.
Back/cancel/background/lock/stream loss/disposal cancels the entire pending chain. Late
success after route removal must close the exact newly handed-off session before releasing
protection. No stage or round renews the original deadline.

### 4. Validation & Error Matrix

| Condition | Required behavior |
| --- | --- |
| Missing continuation bool | Existing single-method behavior |
| Both continuation fields present, non-bool/unknown key, or standalone permission | Strict request rejection before effects |
| Strict continuation and disabled/reversed config chain | SSH_MFA_POLICY, no persistence/socket |
| Automatic continuation and disabled/reversed config chain | Complete first method can succeed; PARTIAL reports `SSH_AUTH_PARTIAL` without a shell |
| Stage1 complete SUCCESS | Normal final promotion, no claim of second-factor completion |
| Stage1 PARTIAL + approved chain + server KBI | One same-owner stage2 transition |
| Stage1 PARTIAL with continuation disabled | `SSH_AUTH_PARTIAL`, no second method or shell; do not assume the server offered KBI |
| Stage1 rejection | `SSH_AUTHENTICATION`, no alternative credential |
| Stage1 PARTIAL with permission but unavailable continuation | Existing fixed continuation failure, no alternative credential |
| Wrong hash/cycle/session/stage/owner or repeat transition | Refuse, no renewed or cross-owner authority |
| Stage2 rejection/PARTIAL | SSH_MFA_AUTH; no shell, no third method |
| Lock/expiry/cancel/source change | Original typed guard failure and original cleanup |
| Old/duplicate/cross-attempt answer | No response transmission or secret read |

### 5. Good / Base / Bad Cases

Good: select a config private key; automatic continuation handles an actual partial result,
then shows the actual server question before authentication and PTY complete.
Base: absent wire option retains key-only behavior; a server that accepts the first
method completely still opens normally even if the config disallows KBI. Bad: copy config host fields to the manual route,
rewrite selected credential kind after KEX, or treat PARTIAL as permission to start a shell.

### 6. Tests Required

- Actual encrypted native peers cover both chains, one transport/session identity, complete
  SUCCESS, server method lists, active-method packet60, zero/multi rounds, malformed frames,
  duplicate/wrong receipts, owner/view/expiry/cancel and no second selected-secret read.
- Actual Options/config framing covers absent/matching/reversed/missing/disabled methods,
  Include precedence, legacy false defaults and malformed/inconsistent v3 wire.
- Java fake-binding tests independently cover CSASv3 and exact CSAP, phase progression,
  mailbox current-stage checks, no callback rewrite, bridge strict parameters and config
  password preservation/target/own-write/cancellation plus current reconnect resolution.
- Flutter tests cover all entry variants/automatic intent/method switching/config retention,
  continued question lifecycle and late success cleanup including password save, strict
  reconnect and legacy flows; actual-font captures cover narrow/keyboard/landscape/large text.
- Build/lint/APK provenance, Android synthetic service and human review are separate gates.
  Compilation and mocks do not establish Android protocol/runtime acceptance.

### 7. Wrong vs Correct

Wrong: change `authenticationSelection` from key to KBI and clear the consumed marker so
the old owner can begin another method; or treat a UI option as phase authority. Simply
setting the old strict field true also breaks single-factor servers when config forbids KBI.

Correct: freeze a two-stage plan before open, preserve the original selection and consumed
secret, and consume one native proof-bound transition only after the actual server PARTIAL.

## Authentication discovery

### Scope

The automatic connector sends one `none` USERAUTH request on a same-owner
session after actual host proof, KEX completion and userauth service acceptance.
The user supplies only target and an optional selected key before connecting.
The [design](../../../design/ssh-server-driven-authentication.md) separates the
local implementation from Android/real-server evidence and remaining work.

### Contracts

`ctos_ssh_native_client_begin_auth_discovery(client)` starts once;
`ctos_ssh_native_client_auth_discovery_result(client, result, methods)` reports
NOT_STARTED=0, PENDING=1, METHODS=2, NONE_SUCCESS=3 or PARTIAL=4. The bounded
method mask is publickey=1, keyboard-interactive=2, password=4 and other=8.
Only exact server name tokens are matched; empty lists are allowed; malformed,
oversized, unexpected or trailing protocol data fail the session. A nonzero
SSH partial boolean remains partial, never final success.

Discovery uses the immutable connection plan's actual username, original
role/view/deadline, callback owner, host proof, KEX cycle and session digest.
It sends no password or signature and cannot invoke a selected credential
callback. During discovery and after NONE_SUCCESS, credential-result getters
and selected credential reads are denied. CSASv4 holds an explicit optional key
and an allowed-method mask, never a login password. After METHODS/PARTIAL, an
allowed method can begin only if the server actually listed it; direct selected
credential reads are denied outside the admitted method start. A real NONE_SUCCESS
may promote that same session without calling a credential callback; it must
never be reported as password, key or KBI success. Repeated discovery, wrong
owner, cancellation, expiration and revoked views cannot create new authority.
Callers that never start discovery retain existing behavior.

JNI exposes `beginAuthDiscovery(long)` and `authDiscoveryResult(long)->int[2]`.
Java strictly checks tags, mask bounds, state transitions and result stability;
NONE_SUCCESS is separately tracked when authorizing shell start. On an actual
PARTIAL or ordinary method rejection, `authContinuationMethods` exposes only
the latest bounded server list; the next method must also be in the frozen
configured order and not attempted. Rejection is never counted as a completed
factor, and a failed credential is never automatically replayed. If the
selected key is rejected but password or KBI is still offered and permitted,
the same session can ask for that alternative; key-only rejection remains a
clear failure. Legacy explicit modes retain their existing rejection behavior.
CSAPv2 receipts bind each transition to the original selection, KEX cycle and
digest. At most the three supported methods are attempted, with at most four
native stages because a changed first method occupies stage 2.

Password and key-passphrase prompts are separate from KBI and use a random,
one-shot ticket tied to the same role, phase, host/KEX proofs, foreground guard,
and original deadline. Only the native owner consumes the response. Clear all
owned copies on handoff, cancellation, timeout and failure; reject stale tickets.
An encrypted selected key receives a deferred transient phrase only if the
server actually asks for publickey. Never fill a KBI answer from a stored secret.
An idle, rejected or PARTIAL authentication owner deliberately rejects ordinary `step()`;
while waiting for a local prompt use the bounded same-owner prompt poll instead.
It revalidates the original plan and currently offered method, handles banners,
disconnect/EOF and unexpected packets, and never starts or retries a credential.
Revalidate on return from the prompt before submitting its one-use input.
Keep standalone KBI until automatic product and real-environment acceptance is
complete.

### Saved credentials in automatic prompts

#### Scope

Use the shared encrypted vault for an automatic password or selected encrypted
key prompt. A KBI challenge collects only the answers the user enters for that
challenge.

#### Signatures

- `passwordRequest` and `keyPassphraseRequest` events carry the required `host`, `port`,
  `username` and `hop` of the exact callback-registered authentication selection and
  role, alongside `requestId`, `ticketId`, `binding` and `remainingMillis`. Missing,
  partial or malformed endpoint/hop data is rejected; hop is 0–8. `savedAvailable` is
  optional for wire compatibility and defaults to unavailable. The optional
  `savedOnly` flag defaults to false; it can be true only for a password request
  with `savedAvailable: true`. A saved-only ticket permits exactly the explicit
  `useSaved: true`, `save: false`, empty-byte response. The mailbox enforces this
  independently of the Flutter parser and never accepts typed or save responses
  for that ticket. The flag alone does not authorize a vault read or open the
  product ProxyJump gate.
- `ssh.passwordResponse` accepts the original fields and optionally the pair
  `useSaved: bool` and `save: bool`. The original four fields select one-use input.
  The saved choice uses `useSaved: true`, `save: false`, and empty `password` bytes.
  Typed UTF-8 input uses `useSaved: false` and an explicit save choice.

#### Contracts

The native owner checks host proof, KEX, the admitted method and the original
prompt stage before querying availability and again before consuming a saved
choice. Passwords use the canonical resolved host, port and username, and key
passphrases use the exact selected managed binding and account. Publish only
availability. The shared vault validates the original view, current ciphertext
and guard before the owner copies secret bytes. The existing prompt response and
owner cleanup contracts apply to transient bytes.

An explicit save candidate qualifies after its own SUCCESS or PARTIAL and is
committed only after final authentication and confirmed shell RUNNING, before
terminal publication. Use the canonical shared-vault entry mutations with the
original request and deadline. If both factors qualify, verify each exact own
write before proceeding to the next mutation. Wipe pending input on terminal
rejection, stop, lock, or any failure.

#### Validation and errors

Malformed flags or a saved selection carrying typed bytes produce PARAMETERS.
An unavailable, answered or stale ticket cannot authorize a saved read. Report
the fixed missing-credential error when an advertised entry is unavailable at
the guarded read. Deliver a tracked write with an invalidated receipt through
the existing VAULT_COMMIT_UNCERTAIN outcome.

#### Representative cases

- A saved password for an exact tuple is offered as an explicit choice after the
  server offers password and after host verification.
- Typed input with the unchecked save control lives only for that attempt.
- A rejected credential loses its save candidate even if a later method opens a
  shell. An abandoned or rejected shell cannot trigger the save.

#### Verification

Check exact tuple and key, wrong proof, original view, lock, reply validation,
accepted and rejected factors, deferred write and terminal publication timing.
Flutter checks should exercise choice, dismissal and small-screen layout.

#### Enforcement

Require an active prompt ticket for reuse and keep all durable credential
effects on the confirmed owner path. A successful fallback authorizes only the
factors that actually passed.

### Required verification

#### 1. Scope / Trigger

Use the isolated OpenSSH/PAM interoperability fixture for actual server-method discovery, KBI-first or password PARTIAL → KBI. Explicit config KBI can select KBI ahead of a configured password preference; do not remove that entry as redundant without a deliberate product decision or an equivalent bounded method-selection flow.

#### 2. Signatures

`android-password-client-build.sh --output <new-build-dir> --auto-interop` builds the ARM64/Bionic driver. In a disposable container, `openssh-auto-interop-fixture.sh [test|serve]` runs the native cases or starts the two loopback listeners. `openssh-auto-loopback-relay.py <22222|22223>` forwards one stdio stream to the corresponding listener.

#### 3. Contracts

Require a Docker container with only loopback, a fresh test account and temporary keys. The native test mode requires read-only QEMU and driver mounts; serve mode stops after 900 seconds. Transfer generated credentials through protected stdin/files, never logs or process arguments. Each live-device request uses the explicitly authorized target, exact package ownership checks and task-owned ADB reverse mappings.

#### 4. Validation & Error Matrix

Non-container execution, a non-loopback interface, invalid mode, missing driver or preexisting fixture account must abort. A rejected KBI answer must not open a shell. A password PARTIAL must not open a shell until actual KBI success; cleanup acts only on resources proven to belong to the test.

#### 5. Good / Base / Bad Cases

Good: KBI-first and password→KBI each finish through one real session and PTY. Base: a real PAM exchange can include a zero-prompt round requiring explicit UI continuation. Bad: interpreting a compiled driver, a mock UI or a native-only pass as an Android end-to-end result.

#### 6. Tests Required

Assert the actual advertised method, prompt text/echo, successive rounds, PARTIAL and final result, server-side connection identity, shell output, rejection and cleanup. Report native/QEMU separately from the [Android UI/JNI result](../../../design/verification.md#20261118-ssh-openssh-android-ui).

#### 7. Wrong vs Correct

Wrong: expose sshd on a LAN address or assume an empty denied socket listing proves cleanup. Correct: use loopback-only isolation, verify owned resources and distinguish no listener from transient TCP state.

Use an encrypted synthetic peer for empty, exact and unknown methods, malformed
lists/trailing bytes, partial and actual none SUCCESS, selected-password/key/KBI
continuation, rejected key followed by password/KBI or key-only rejection,
no credential replay or premature reads, cancellation, invalid view and wrong owner.
Retain full native/JVM regressions and strictly separate JNI symbol compilation
from actual Android runtime, real server and UI evidence.

## Authentication order

### Scope and boundary

CSCP/CSPP v5 records the ordered subset of supported, enabled methods from the
actual pinned OpenSSH Options. It is a prerequisite for the planned server-driven
connection flow; it does not discover server methods, select a credential, grant
secret access, or change the existing explicit authentication paths.

The preferred list is the first effective `PreferredAuthentications` value under
the pinned Host/Include parser. Preserve the first occurrence of each supported
method, remove disabled methods, and refuse unsupported active declarations as
before. Without a preference, use the pinned client's supported order:
publickey, keyboard-interactive, password. Repeated names do not introduce extra
credential attempts. A real subsequent PARTIAL is a separate protocol stage.

### Wire and ownership

In the v4 header insert a big-endian u32 immediately after server-alive count.
Its high byte is zero; its next three bytes are ordered method codes: publickey=1,
keyboard-interactive=2, password=3, followed by zero bytes. The Java decoder
strictly rejects nonzero high byte, unknown values, gaps, duplicates, and any
sequence that does not exactly match the enabled method flags. Empty order is
valid only if all three methods are disabled. v1–v4 have unknown order, represented
by `authenticationOrderKnown=false` and an empty immutable list; never infer
their missing preference for a future automatic authentication choice.

The connector freezes both known/unknown status and the entire decoded order
across every password, key and KBI protected configuration snapshot. An effective
change fails `VAULT_CHANGED`. Manual connections have no config order. This field
does not itself invoke any authentication, alter credentials, or approve fallback.

### Required verification

Use real pinned Options for default, explicit reorder, duplicate, disabled,
malformed and Host/Include first-value cases in both direct/profile modes. Test
v1–v4 compatibility, all v5 method permutations, invalid encodings, immutable
projection, snapshot mismatch and existing RequestTTY/keepalive flags. JVM mocks,
ARM64 synthetic config runtime, actual Android JNI and server-driven end-to-end
behavior are separate evidence.

