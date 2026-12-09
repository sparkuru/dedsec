# SSH Config Import, Audit and Identity

Consolidated contracts for detached config sources, managed import, audit, resource references and identity selection. Shared invariants are in [ssh-guide.md](./ssh-guide.md).

## 目录

- [Detached config source](#detached-config-source)
- [Managed detached config](#managed-detached-config)
- [Config audit](#config-audit)
- [Config resources](#config-resources)
- [Config identity selection](#config-identity-selection)

## Detached config source

The later [managed detached extension](ssh-config-import.md) adds two-phase Java/JNI actual-manifest inspection and aggregate budgets; C-only statements below describe the original prerequisite. Direct native constructors retain this contract.

### 1. Scope / Trigger

Use [the focused contract](../../../design/ssh-detached-config.md) for offline configuration
work on actual supplied manifest files. This native prerequisite does not expose Java/JNI
input, register SshContentValidator, open SSH restore or certify whole-manifest semantics.

### 2. Signatures

```c
struct ctos_ssh_config_file {
    unsigned int type;
    struct ctos_ssh_slice path, body;
};
int ctos_ssh_config_eval_open_detached(const struct ctos_ssh_config_file *files,
    unsigned int count, unsigned int root, uint64_t deadline,
    const struct ctos_ssh_config_request *request, struct ctos_ssh_config_eval **out);
int ctos_ssh_config_eval_open_catalog_detached(const struct ctos_ssh_config_file *files,
    unsigned int count, unsigned int root, uint64_t deadline,
    struct ctos_ssh_config_eval **out);
```

Reuse run/summary/options/catalog/cancel/close/destroy. Native IO's internal
`ctos_ssh_io_init_source(io, files, count, source_live, source, close_stream)` borrows a trusted
native lifetime context; no foreign callback is exposed to Java or configuration text.
`testSshConfigDetachedHost` builds dynamic ARM; `testSshConfigDetachedStaticHost` builds a
standalone static ARM regression. These Gradle tasks compile; QEMU execution is separate.

### 3. Contracts

Complete ordered file metadata, zero-based selected CONFIG root. CONFIG bodies only;
non-CONFIG body is `{NULL,0}`. Input arrays are exclusive for the constructor call and stay
caller-owned. Successful open owns copied paths/CONFIG bytes, independent of caller wiping.
No UUID/epoch/connection/role/session/view token or synthetic CSPV is constructed. Native
diagnostic object retains original 1-based input ordinal, including non-CONFIG records.

Original absolute BOOTTIME deadline is future and at most60s at admission; every stage uses
it without renewal. Cancel is cross-thread atomic; other operations keep pthread/PID/UID
ownership. Keep existing parser trylock, all lexer/evaluator policies, per-evaluation IO/line
budgets and mode guards. Ordinary evaluation requires an actual Request, with no inferred
remote username. Live constructors retain exact original borrow liveness/release semantics.

Owned configuration storage is locked/DONTDUMP before copying and wiped on close. If an
open fails and cleanup cannot finish, `*out` is a CLOSING owner even though return is -1;
caller must retry close and then destroy. Never drop this owner, run it, or read results.
Destroy requires completed close. No JNI wrapper currently hides this C ownership rule.
The8MiB format-body cap does not include metadata/paths or reader mappings. Insufficient
OS lock quota returns a resource error and cleanup, never an unlocked fallback. Current
host8192KiB quota permits real6MiB source+reader validation; exact8MiB shape is tested through
an injected protection failure, not claimed as successful full-size locking.

### 4. Validation & Error Matrix

| Condition | Required behavior |
| --- | --- |
| Null source/out, count0/>128, bad type/root, non-CONFIG body | Reject; no parsing or caller wiping |
| Invalid/duplicate path or file/directory prefix collision | Reject; no host path fallback |
| CONFIG >1MiB or total >8MiB | Reject, no truncation |
| Expired or >60s admission deadline | Reject; do not create a fresh budget |
| Cancel/expiry/wrong owner/parser busy | Preserve lifecycle diagnostics; no valid result |
| Retained cleanup resource after failed open/close | Keep exact cleanup owner for retry |
| Dynamic Include in catalog | Located deferred site, declaration-only result |
| Parse success with references not authenticated | Still no whole-manifest admission proof |

### 5. Good / Base / Bad Cases

Good: independently evaluate supplied candidate B while live A remains untouched. Base:
scan an explicitly selected orphan CONFIG and retain its true ordinal. Bad: invent an alias
to evaluate all Host/Match contexts or treat same-input Include presence as an authenticated
parent-to-child reference edge.

### 6. Tests Required

Use actual pinned parser and observed effects0. Cover independent inputs, caller mutation,
nondefault/orphan roots, ordinals, static/glob/deferred Include, source/type/path/count/size
bounds, actual Request/raw Options, cancel/deadline/owner/reentry/parser busy, wiped storage
and retryable cleanup including failed construction. Rerun existing evaluator/catalog/handle
and file-view/IO matrices. Keep compiler and runtime checks distinct; Android execution is
separate. Normal APK excludes test observers/fixture peer and keeps original JNI exports.
Fault/wipe wrappers must track managed DONTDUMP mappings only: libc also calls madvise with
MADV_DONTNEED and may unmap unrelated allocator memory. Forward those unchanged. Retain
ENOENT for absent private paths, EACCES for existing private paths, and validate absent/bad-port
Requests before borrowing as in the legacy constructor. See [actual evidence](../../../design/verification.md#20261023-detached-config).

### 7. Wrong vs Correct

Wrong: manufacture live vault metadata or attach a detached source to the singleton registry
so it can enter the old parser. Correct: a native owned file collection with original
lifetime, adapted IO, same parser and explicit historical-only results. Whole-manifest
orchestration still needs all CONFIG roots, aggregate work limits, exact Include references,
all-branch policy, keys/certificates/credentials/trust and actual Request enforcement before
provider registration or restore admission.

## Managed detached config

2026-10-23: the later [CONFIG audit spec](ssh-config-import.md) adds explicit AUDIT/CSCA, finite all-branch policy and actual static Include direct-reference checks. Original effective/catalog/input contracts below remain; audit is partial-only and does not open semantic provider/restore. [Evidence](../../../design/verification.md#20261023-config-audit).

### 1. Scope / Trigger

Use [the managed contract](../../../design/ssh-detached-config-managed.md) for actual supplied
VaultManifest CONFIG inspection. This extends [native detached input](ssh-config-import.md)
through Java/JNI, while retaining declaration-only results. It does not register a production
validator/reviewer, certify Include references or identity/credential/trust semantics, open
SSH restore, or generate final connection plans.

### 2. Signatures

```java
SshConfigEvaluator.prepareDetached(DetachedGuard guard, boolean catalogMode);
evaluator.loadDetached(byte[] source, int root, long deadline, Request request);
evaluator.usage(); // immutable opens/readBytes/lines
evaluator.catalog(int maxBytes, int maxRows); // remaining retention budget
inspector.inspect(VaultManifest manifest, long deadline, Cancellation cancellation);
inspector.close(); // retry while hasPendingCleanup()
```

The caller retains an owner-thread, one-shot SshManifestConfigInspector before inspect.
Native `reserveDetached(boolean):long`, `loadDetached(long,byte[],int,long,byte[]):void` and
`usage(long):int[3]` add three JNI methods; existing eight config methods remain. Native C
reserve/load use the existing 64-slot registry. The synchronous trusted C copy function is
internal to JNI, not an arbitrary Java/configuration callback.

### 3. Contracts

Reserve owns only a slot; preallocated Java facade saves the positive token without a
post-reserve failure fence that could lose it. Load pins before attaching eval, releases
registry lock before allocation/copy/parse, records mapping ownership before DONTDUMP/mlock
and GetArrayRegion. One exact-length native CSDI mapping is adopted in place. The actual-count
file table contains only public type/length/pointer metadata; allocate it separately after
strict bounded header validation, as with live-view metadata. All path/CONFIG bytes stay only
inside the DONTDUMP+locked source mapping. Never lock a maximum128-file prefix for a tiny
source: Android apps may have a64KiB hard MEMLOCK limit. No whole-source unowned malloc
scratch, fake vault tuple/view, raised system limits or unlocked plaintext fallback.

CSDI v1 big-endian header is six u32: magic0x43534449, version1, fileCount, remaining opens,
readBytes, lines. Each original-order record is type/pathLength/path/bodyLength/CONFIG-only
body. Count1..128, type1..5, strict UTF8 relative managed paths1..512bytes without ISO
controls/duplicates/prefix collision, body<=1MiB each/8MiB total, nonCONFIG body0. Wire cap
8455704bytes. Root zero-based and CONFIG. Catalog request is null; effective mode needs
actual CSEQ. Absent request with nonzero length is invalid even in the C seam.

One exclusive synchronous manifest loan; caller retains its ownership. Copy only paths,
types and CONFIG bodies into cleanup slots established before copying. No entries/passwords/
passphrases/TOTP or nonCONFIG bodies in CSDI. Preflight CONFIGcount*totalCONFIGbytes<=64MiB.
Every CONFIG, including orphan, is a root in original order; zero CONFIG yields explicit
zero-root partial report without JNI. No synthetic alias/user/Request/super-root.

One original future BOOTTIME deadline<=60s and one Cancellation per job, including retained
cleanup. Before each root pass remaining1024opens/64MiBreads/16384lines; native checks before
the extra open/read/line. Strict READY/owner/lifetime usage and JNI postwrite fence. Aggregate
retained CSCD<=1MiB, aliases+deferred<=4096; check header quotas before list/string decoding.
Catalog source object must index an actual CONFIG and scannedFiles<=CONFIGcount. Immutable
roots retain original file metadata/ordinal; declarationsOnly=true/admissionComplete=false.

Cancel sets its bit before reading active facade, attach/postcheck closes reserve race.
No monitor across native. IOException forwarding failure poisons only the exact still-active
owner; RuntimeException/Error propagate. Cleanup remains on worker, never races array wipe.
Close/destroy failure retains exact facade; retry close on inspector. Final publication occurs
only after native cleanup, Java copy wipe and original lifetime check, including zero CONFIG.

### 4. Validation & Error Matrix

| Condition | Required behavior |
| --- | --- |
| Run before load, duplicate load, concurrent load/run/close/destroy | Reject with no result |
| JNI copy exception/partial-copy abort, malformed CSDI/CSEQ, protection failure | Retain issued owner; preserve pending JNI exception; close/destroy retry |
| Cancel before attachment or during copy/parser/getter/cleanup | Inherit cancellation, deny report; worker owns cleanup |
| Deadline, remaining IO/line or aggregate retention exhausted | Fail whole job without truncation or deadline renewal |
| Wrong thread/PID/UID, reentry, invalid catalog source | Reject; no semantic/admission capability |
| Cleanup throws IOException/RuntimeException/Error | Keep owner reachable and wipe Java copies; no report |
| No CONFIG | Zero roots, no native reservation, same final cancellation/deadline fence |

### 5. Good / Base / Bad Cases

Good: inspect candidate B while live A remains untouched, scanning two roots with the second
receiving the first's actual remaining budget. Base: an orphan CONFIG at original ordinal3
is explicitly reported. Bad: multiply1024 opens by128 roots or decode an extra root after
aggregate retention is exhausted. Bare `Include child` still resolves `.ssh/child` under
the existing user Include anchor; a fixture must supply that exact managed path.

### 6. Tests Required

Run actual parser ARM staged and old eval/catalog/handle/direct-detached/host IO matrices.
Assert single protected copy adoption, no view capabilities/host effects, reserve/load busy,
cancel attachment, mode/wire/size limits, sequential remaining budgets, actual usage and
retryable partial-copy/close/destroy failures.
Run a real child with64KiB RLIMIT_MEMLOCK: minimal key-only/manual CONFIG resource audit and
direct plan succeed, genuinely oversized source fails before copying and retains cleanup;
parent resource limit remains unchanged. Public metadata must be released after IO destruction
and before protected source wipe/unlock/unmap, including failed-load/retry paths.
JVM tests cover actual loan/copy exclusivity, all/orphan/noCONFIG roots, source ordinals,
preflight/retention quotas before decoding,
path/UTF8/C1 limits, reserve cancellation race, paused load/run, reentry/Throwable cleanup,
stale cancellation forwarding and final publication fences. Compile isolated JNI fixture;
Android execution is a separate currently unrun gate. Full JVM/lint/normal and fixture APK
builds, three APK signature/isolation/export/production archive audits and source hashes.
See [actual results](../../../design/verification.md#20261023-detached-managed).

### 7. Wrong vs Correct

Wrong: copy JNI source before a reachable token owns its cleanup, or auto-close once and
drop a facade when close fails. Correct: caller retains inspector, reserve returns facade,
load attaches protected storage, failure keeps the exact owner for explicit retry close.
Wrong: require every supplied config path to start `ssh/`. Correct: reuse managed relative
path policy plus strict UTF8/ISO checks, preserving existing Include anchoring semantics.

## Config audit

2026-10-23: [explicit resource auditing](ssh-config-import.md) adds fourth-mode CSCR with typed literal-base/direct-parent references and explicit context/cwd/key-resolution deferrals. Existing modes below stay unchanged; no material/math/trust/admission proof. [Evidence](../../../design/verification.md#20261023-config-resources).

### 1. Scope / Trigger

Use [the frozen contract](../../../design/ssh-config-audit.md) when checking actual supplied
CONFIG static Include references and the finite local-effects/host-trust policy. AUDIT is a
third explicit mode, separate from EFFECTIVE and CATALOG. This is still a partial inspection,
not complete config values/typed key/trust/reference semantics or production admission.
Keep provider/reviewer registration, restore and connector gates closed.

### 2. Signatures

```java
static native long reserveAudit() throws IOException;
static native byte[] audit(long token) throws IOException;
static SshConfigEvaluator prepareDetachedAudit(DetachedGuard guard) throws IOException;
static SshConfigEvaluator prepareDetachedAudit(DetachedGuard guard, NativeBinding binding)
    throws IOException;
evaluator.loadDetached(sourceCSDI, root, originalDeadline, null);
evaluator.run();
evaluator.audit(remainingBytes, remainingRows);
inspector.inspectAudit(actualExclusiveManifestLoan, originalDeadline, cancellation);
inspector.close(); // retry if cleanup remains pending
```

Native audit reservation uses the same 64-slot registry and staged load/run/usage/cancel/
close/destroy lifecycle as [managed detached input](ssh-config-import.md). Existing
boolean reserveDetached accepts only0/1; never smuggle AUDIT through a JNI boolean. Audit
getter rejects other modes; summary/Options/catalog getters reject AUDIT. Native array output
needs a READY/owner/original-lifetime recheck after JNI allocation/write.

### 3. Contracts

Use the sole pinned readconf keyword/argv lexer. Audit checks each physical directive before
Host/Match filtering and first-value behavior, then reuses static managed Include recursion.
Never pass a fake Request/passwd/host/user to the normal matcher or parse all directives into
active scratch Options. Match syntax-only must consume all original argv, including the pinned all/empty-lookahead
case; keep old matcher/all rules. Its handling must precede context preparation and skip
every predicate, expansion, NSS/env/interface/DNS effect. Preserve pinned Match grammar,
including actual all combinations and separated-only sessiontype.

Finite policy is versioned by CSCA v1 and the linked contract: raw command families accept
only the exact raw none form, not quoted/escaped/commented lookalikes; provider/path families
use upstream argv none semantics. Reuse upstream multistate tables for flag/strict/CNAME
policy, with ControlPersist's original lowercase no/false exception. Strict YES/ASK includes
true. Match exec is COMMAND; localnetwork and active canonicalization/CNAME maps UNSUPPORTED.
Invalid pure multistate values/scalar arity reject INPUT. Complex enabled ForwardAgent paths,
all AddKeys forms except missing first value or a single explicit no/false, and non-disabled
ControlPersist may reject EXTERNAL without
claiming full value syntax; raw command multi-token rejects COMMAND.
Compile-disabled oUnsupported rejects even disabled-looking values. Unknown/ignored-unknown
reject; oIgnore/oDeprecated preserve pinned no-effect behavior. This is not every directive's
value validator; RemoteCommand/ProxyJump/TCP forwards are not new blanket prohibitions.

Record actual `(parentObject, sourceLine, childObject)` at typed child entry before stack
push, after path/type/depth/cycle checks. Root emits no edge. Deduplicate exact triples,
preserve first DFS/glob order, cap1024; repeated reads still charge actual IO/line budgets.
Static missing/type/path/cycle behavior and virtual `.ssh/` Include anchor stay unchanged.
Dynamic %/$ paths remain deferred; do not expand or invent edges/context.

CSCA v1 big-endian: five u32 `magic0x43534341, version1, flags1, catalogLength, edgeCount`,
then exact original CSCD bytes followed by edge triples (three u32 each). catalogLength
24..70424; edgeCount0..1024; max82732bytes. Checked exact length is20+catalogLength+12*edgeCount.
Validate header, byte quota and aliases+deferred+edges<=remainingRows before object/string
allocation; subtract edgeCount before nested Catalog decoding. Reuse original strict CSCD
codec, exact nested consumption; wipe outer wire and any temporary nested copy in finally.
Edges parent/child1..128, distinct, line1..16384, unique triples, no trailing bytes.

Shared inspector loops every original CONFIG, including orphan, with one original<=60s
BOOTTIME/cancellation/owner. Same CONFIG-only input copy/protected native storage, retryable
cleanup and final Java wipe+lifetime fence. Remaining1024opens/64MiBreads/16384lines and
64MiB copy-amplification preflight stay; retained CSCA<=1MiB and aliases+deferred+edges<=4096
for the whole job. Count embedded CSCD only once. Zero CONFIG performs no JNI, same fence.

For every returned edge, both endpoints must be actual CONFIG ordinals; require child.path
in that actual parent's direct references. Root reachability, another parent's references,
same identity/name are insufficient. Do not require equality with all references: key/trust
and dynamic/non-Include semantics remain pending. Missing direct reference throws fixed
ReferenceException with parent/line/child integers only; no path/raw body/secret diagnostic.
Native policy failures preserve EvaluationException/Diagnostic. Failed root denies whole
report; completed cleanup destroys normally, failed cleanup keeps exact owner for retry.

Root.catalog remains available from audit's embedded frame; Root.audit is audit metadata.
Report staticIncludeReferencesVerified/localEffectsPolicyChecked are true only for successful
explicit inspectAudit (empty CONFIG set is vacuous), false for original inspect. Always
declarationsOnly=true/admissionComplete=false. Deferred sites remain visibly unresolved.

### 4. Validation & Error Matrix

| Condition | Required behavior |
| --- | --- |
| Inactive/shadowed forbidden directive | Same finite policy rejection with actual source location |
| Match keyword as criterion value vs execution attribute | Preserve safe value; reject execution attribute after grammar/arity check |
| Quoted/commented raw command none vs provider quoted none | Respect distinct upstream raw/argv meanings |
| Unknown/unsupported, malformed audited scalar/Match | Reject; no IgnoreUnknown or disabled-spelling fallback |
| Unbound actual Include edge | ReferenceException with bounded original numeric provenance |
| Invalid nested CSCD, edge source/type/self/duplicate/length, exhausted quotas | Reject before excess decoded retention; no prefix report |
| Cancel/expiry/wrong owner/parser busy/getter after close | No result; original lifetime and cleanup rules |
| Close/destroy throws | Wipe Java copies and retain exact cleanup owner until retry succeeds |

### 5. Good / Base / Bad Cases

Good: actual root at ordinal2 includes CONFIG3 at line4, and that exact parent's references
contains child.path; another non-Include key reference is allowed to remain unclassified.
Base: no Include edges, or dynamic-only sites, preserves explicit partial coverage. Bad:
root references leaf while intermediate parent does not, or synthesize aliases to sample
branches and claim all-branch policy coverage.

### 6. Tests Required

Real ARM shared audit reserve/load/run/getter/usage tests: safe same-source nested CSCD equals
old CATALOG, mode isolation, all policy families and disabled spellings, raw-none distinction,
Match grammar/values/attribute position, inactive and first-value-shadowed forbidden branches,
actual edge ordinals/lines/DFS/glob/dedup, static/dynamic mixed Include, bounds, cancellation/
expiry/busy/fault/cleanup/effects0/capabilities0. Rerun old effective/catalog/handle/direct/
staged/IO matrices. Keep invalid nonpolicy value acceptance explicitly partial-only.

JVM strict CSCA malformed/quota/immutable/wipe tests and actual manifest parent-specific
reference tests, including nonCONFIG/malicious source, all/orphan/zero CONFIG, old inspect
flags/mode compatibility, original cumulative budgets, cancellation/Error/cleanup retry/final
publication fence. Main owns serialized builds/runtime, full JVM/lint/normal+fixture compile,
APK signatures/isolation/JNI13/session19/material1/archive83 and source/artifact correlation.
Platform fixture compilation does not establish Android/JNI execution.
[Actual local results and limits](../../../design/verification.md#20261023-config-audit).

### 7. Wrong vs Correct

Wrong: search argv for the word exec, or treat argv[0]==none as a disabled raw ProxyCommand.
Correct: consume Match grammar in attribute positions without predicates; match raw commands
against the exact original stored remainder. Wrong: a successful native audit means references
were authenticated. Correct: CSDI carries no references; Java must compare each observed edge
to the supplied parent's direct references, and still preserve admissionComplete=false.

## Config resources

The separate [product identity-hint policy](ssh-config-import.md) adds CSCRv2/flags3
for imported profiles. This document still defines generic CSCRv1/flags1: its closed states and
strict path semantics are unchanged. Never accept a profile frame through a generic decoder.

### 1. Scope / Trigger

Use [the resource contract](../../../design/ssh-config-resources.md) for explicit IdentityFile,
CertificateFile, user/global known-host and RevokedHostKeys declaration metadata. RESOURCE_AUDIT
is an opt-in fourth mode, preserving existing EFFECTIVE/CATALOG/AUDIT bytes and behavior.
Static base/type/direct-reference evidence never proves suffix loading, key association,
materials, trust or full admission. No production provider/reviewer/restore/connector opening.

### 2. Signatures

```java
static native long reserveResourceAudit() throws IOException;
static native byte[] resourceAudit(long token) throws IOException;
SshConfigEvaluator.prepareDetachedResourceAudit(guard, binding);
evaluator.loadDetached(sourceCSDI, root, originalDeadline, null);
evaluator.run();
evaluator.resourceAudit(remainingBytes, remainingRows);
inspector.inspectResourceAudit(manifest, originalDeadline, cancellation);
inspector.close(); // retry while cleanup remains pending
```

Reuse the original 64-slot/staged protected input owner, load/run/usage/cancel/close/destroy.
Only resourceAudit getter accepts RESOURCE_AUDIT; old getters reject it and vice versa. New
JNI methods add two exports (config15/session19/material1); source CSDI v1 is unchanged.

### 3. Contracts

Use the same pinned keyword/argv lexer, before Host/Match/first-value selection, with shared
finite policy/Match syntax-only/Include traversal. Collect explicit physical declarations,
including inactive/shadowed/orphan; no scratch Options/defaults/Java lexer/fake Request.
Never open/copy nonCONFIG resource bodies or query host paths, user, cwd, environment or glob.

Kinds1..5 are identity/certificate/user-known/global-known/revoked. Identity/certificate need
one nonempty argv; Known lists1..32, Revoked1..256. Exclusive none disables kinds1/3/4/5;
Certificate none is a literal relative filename. Preserve distinct argument positions and
declarations; repeated traversal deduplicates locator(kind,parent,line,argument), not whole
row or target. Conflicting duplicate state/target rejects. Locator argument256 needs9bits.

States STATIC1/DEFERRED_CONTEXT2/DEFERRED_CWD3/DISABLED4/DEFERRED_KEY_RESOLUTION5 are closed.
NonGlobal paths containing percent or `${` conservatively defer; bare `$name` remains literal.
Global performs no such expansion, including literal `${...}`; dollar paths can bind, percent
cannot be represented by managed path policy. Reject bare~/other-user home and outside-virtual
absolute paths, never consult NSS. Relative paths stay CWD even when same-named metadata exists.
Only ~/ and /ctos-vault/ map to the established virtual home; no Include .ssh/config-parent
anchor. Strict nonpattern suffix validation must reject ISO C1 in addition to C0/DEL, before
missing-key deferral. No wildcard expansion, traversal cleanup or unlocked host fallback.

STATIC target types: identity PRIVATE/PUBLIC/CERT, certificate CERT, known-hosts KNOWN_HOSTS,
revoked PUBLIC_KEY-only representable text subset. Missing exact static identity/cert base
defers KEY_RESOLUTION (only those kinds, target0); wrong existing type rejects PATH. Missing
Known/Revoked rejects PATH. Never probe/authorize .pub/-cert or infer mathematical association.
KRL/multi-key revocation and final reader behavior remain pending. Defaults are not declarations.

CSCRv1: big-endian magic0x43534352/version1/flags1/auditLength/resourceCount, exact original
CSCAv1, then six-u32 rows(kind,parent,line,argument,state,target). Length64..107328, nested
audit44..82732, count0..1024, exact20+auditLength+24*count with checked arithmetic/no trailing.
parent/STATIC target1..128 and distinct, line1..16384, argument1..256 (kind1/2 exactly1,
kind3/4<=32). NonSTATIC target0; DISABLED only1/3/4/5 argument1; state5 only1/2; Global no
state2. Check remaining bytes/rows before allocations, reserve resource rows before nested
Audit then edge rows before Catalog. Nested copies and outer wire always wiped in finally.

Inspector reuses original CONFIG-only deep copies, all-root loop, original<=60s BOOTTIME and
Cancellation/owner/cleanup/final Java wipe+lifetime fence. Aggregate1MiB wholeCSCR counted once,
4096 aliases+Include-deferred+Include-edges+resources,1024opens/64MiBreads/16384lines and64MiB
copy amplification. Metadata lookup adds zero IO; check cancellation during bounded scans.

Validate actual parent CONFIG, static target type and target.path in that parent's direct
references. Generic root/sibling references, identity/name/suffix are insufficient. Missing
reference throws ResourceReferenceException with fixed message and five numbers only.
References can include other obligations; do not enforce exact equality with resource rows.
Root.resourceAudit contains inner Audit, resources and hasDeferred(states2/3/5); share inner
objects with Root.audit/catalog. Report staticResourceReferencesVerified only new mode true,
resourcesIncomplete separate from Include incomplete; always declarationsOnly=true/admissionComplete=false.
Zero CONFIG has no JNI and the same final fence. Failed root denies whole report; failed
cleanup retains exact owner for explicit retry, successful cleanup destroys normally.

### 4. Validation & Error Matrix

| Condition | Required behavior |
| --- | --- |
| Bad targeted arity/empty/mixed none list | INPUT, no successful partial rows |
| Known>32, generic argv/row/work/output exhausted | LIMIT, no truncation or budget renewal |
| Invalid static path/type or missing Known/Revoked | PATH, no host lookup/body access |
| Valid static key base absent | Explicit state5 after path checks, no guessed suffix target |
| Relative/dynamic resource | Visible unresolved state, no invented cwd/context/permission |
| Bad CSCR/nested frame/locator/state/source/type/quota | Reject; wipe temporary outputs and preserve cleanup |
| Cancel/expiry/wrong owner/busy/cleanup failure | Original lifecycle diagnostics and retryable owner, no report |

### 5. Good / Base / Bad Cases

Good: CertificateFile ~/cert points to actual CERT metadata directly referenced by that
CONFIG; mathematical private linkage remains pending. Base: CertificateFile none is CWD,
IdentityFile none disables that entry. Bad: use another CONFIG's reference, interpret relative
key as ~/.ssh/key, treat Global dollar as expansion, or silently approve base.pub siblings.

### 6. Tests Required

Real parser/handle matrix: five-family argv/none/limits, allowed/wrong types and missing-base,
bare dollar/percent/${/Global literal, original ordinals/line/arg256/locator repeats, inactive/
orphan/all roots, nested exact old CSCA, old mode compatibility, no resource body read, owner/
cancel/busy/getter/cleanup and effects0/capabilities0. Rerun old audit/effective/catalog/handle/
direct/staged/host IO. JVM strict three-layer decoder/preallocation quotas/wipe/state/locator,
actual parent/type/direct-reference/no fabricated target, partial flags, cumulative quotas,
cancel/Error/retry/final fence. Full JVM/lint/normal+fixture/APK signature/isolation/export/
archive/source correlation. Platform compile is not Android execution.
[Actual local results](../../../design/verification.md#20261023-config-resources).

### 7. Wrong vs Correct

Wrong: generic none handling for all paths or generic percent/dollar expansion for Global.
Correct: exact directive semantics and explicit unresolved states. Wrong: STATIC cert/resource
metadata means ready for authentication/trust. Correct: typed literal-base reference only,
with independent material/mathematical/final-consumption obligations and admission always false.

## Config identity selection

### 1. Scope / Trigger

Use the [approved product contract](../../../design/ssh-config-identity-selection.md) when
importing/evaluating `.ssh/` user CONFIG. IdentityFile is a bounded public hint; the actual
credential is explicitly selected by managed keyId for this connection. No source rewrite,
directory scanning, path migration, basename/default-key guess or password fallback.

### 2. Signatures

`SshConfigEvaluator.prepareProfileDirectDetached(guard)` / `profileDirectPlan()` return
`ProfilePlan` with separate `identityHints`; its inherited managed `identityFiles` is empty.
Native reserve/getter names are `reserveProfileDirect` / `profileDirectPlan`.
`prepareDetachedProfileResourceAudit(guard)` / `profileResourceAudit()` use native
`reserveProfileResourceAudit` / `profileResourceAudit` and the separate native
`CTOS_CONFIG_PROFILE_RESOURCE_AUDIT` policy. Old direct/resource prepare/getters remain strict.

Profile plan CSPP: magic0x43535050/version2; same ordered scalar header, tuple and hostfile
strings as strict CSCP, with hint_count in the identity_count slot. Max149437 bytes,
hint_count<=256, each hint<=512 UTF8 bytes; hostfile strings remain managed paths.
The [KBI extension](ssh-keyboard-interactive.md) adds one u32 keyboardInteractiveAuthentication
after passwordAuthentication in both CSCP/CSPPv2. Java accepts oldv1 as KBI=false; missing
policy never grants KBI. Strict/profile distinction remains the magic and selected getter.
Profile resource CSCR: magic0x43534352/version2/flags3, original nested CSCA and six-u32
resource rows/caps107328 unchanged. New state6 IDENTITY_HINT only kind1/target0. Original
CSCRv1/flags1 and CSCP reject profile modes/frames; profile getters reject generic frames.

Public `ssh.library` host adds optional `identityHints:List<String>` default empty. Keep existing
alias/binding/host/port/username/keyIds fields; configConnect binds exact alias/binding/
keyId/username/size/phrase fields. Its optional automatic-continuation intent cannot override
effective config policy; see [the continuation contract](ssh-mfa-authentication.md).
The protected library selection distinguishes a host choice from an explicit key choice;
choosing a host returns its target data without requiring a premature authentication choice.

### 3. Contracts

Profile resource policy applies only to user `.ssh/` CONFIG roots, excluding generated
`.ssh/ctos-manual`; legacy password and generated manual keep generic strict checks. Preserve
provable STATIC identity targets/direct edges for old source-graph compatibility; unavailable,
external, relative or context-dependent IdentityFile arguments yield non-authoritative hints,
never foreign FileObject paths, fake reference targets or IO. Other resources and Includes
remain strict. Do not call a failing old resolver then swallow its already-latched diagnostic.

Profile direct preserves native effective Host/Match/first-value/list semantics and every other
consumed/refused option. Only actual explicit effective IdentityFile origins become hint text;
defaults cannot masquerade as explicit source declarations, and none is not a key file. Hint
text is never expanded into a file lookup. Keep actual known-host resolution and trust policy.
PubkeyAuthentication no still prevents key auth; independent selection cannot override it.

Import/edit, stored source/candidate validator and reference refresh after key add/replace/delete
must agree on this product policy under original budgets/cancel/owner/effect. Never disable
whole-manifest/reference validation or migrate CONFIG bytes. State6 is a completed classification
as non-resource hint metadata, not a pending path-resolution obligation: hasDeferred and report
resourcesIncomplete keep their state2/3/5 meaning. Profile policy/state6/target0 explicitly mark
non-authority; the inspector remains declarationsOnly=true/admissionComplete=false. Neither a
classified hint nor preserved STATIC proof authorizes a private-key release.

Library lists current supported managed keys for a valid pubkey profile; config-first with no
keys remains listable and is not a config import error. Hints<=256/host, <=512 UTF8 bytes each,
no controls, aggregate<=4096 entries/1MiB. Reject excess; never truncate. Treat desktop paths as
protected public text, not `_sshManagedPath`, logging content or a read capability.

Both connector pre-phrase-save and pre-TCP preparation re-evaluate the current profile, key,
configBinding/epoch/revision/pubkey/target/trust. Remove only IdentityFile membership authority.
Existing Account ownership, actual key/public match, CSAS/host/KEX and final typed release remain.
Wrong selected key fails auth without trying another key/password. No new saved default-key table.
The explicit standalone KBI route has no keyId/phrase and instead rechecks the current native
KBI flag; it does not weaken any key-route eligibility or use hints as identity authority.
Choose authentication and, if applicable, the managed private key on the connection form after
selecting the config target. Do not select the first key automatically. Revalidate a retained
key against the current host binding, target, metadata and key membership; clear a stale key
and ask for a fresh choice. Cancelling the key picker keeps the selected target and previous
authentication choice without restoring cleared password or passphrase text.

### 4. Validation & Error Matrix

| Condition | Required outcome |
| --- | --- |
| No keys / desktop IdentityFile | Preserve config bytes and list profile/hints; require explicit imported-key selection only for private-key authentication |
| Config host chosen or key picker cancelled | Keep target and form authentication choice; never silently choose a key or switch to a manual target |
| Current selected key has different managed basename | Use exactly that key after normal proof; no config rewrite |
| Wrong wire/mode/state-kind-target/UTF8/control/limit | Reject entire result and wipe temporary buffers |
| Missing/wrong Include or trust resource / unsafe config | Existing strict refusal, no hint exception |
| Pubkey disabled / stale binding / missing or replaced key | Refuse before phrase save/TCP/secret release |
| Cancel/expiry/lock/late durable outcome | Original lifetime/cleanup/uncertain receipt rules |

### 5. Good / Base / Bad Cases

Good: import six synthetic Hosts with two quoted `/home/source/...` key hints before any key,
then select an actual unrelated-path managed key for one alias. Base: old portable STATIC edges,
generated manual and legacy password remain valid. Bad: coerce the foreign hint into a managed
path, choose the first key, drop other options or trust an imported known_hosts silently.

### 6. Tests Required

Actual native strict/profile mode separation, tuple/hints/explicit origins and zero effects;
foreign/relative/dynamic/none/duplicates/control/oversize values; wrong-mode getters; negative
Include/trust/unsafe/Pubkey cases. JVM typed frame and owner cleanup, old source compatibility,
config-first/key addition/deletion, both pre-save/pre-TCP guards and exact CSAS key selection.
Flutter host-only profile choice, no-key profile list, explicit singleton/two-key choice, original
hints, cancelled key picker retaining target, stale metadata/binding, cancel/background/
stale response, no auto fallback and accessible narrow/large-font dialogs. Real synthetic auth,
Android JNI/SAF and human experience are distinct gates; report only checks actually run.

### 7. Wrong vs Correct

Wrong: relax generic VaultManifest.path, skip all resource audits, or remove all old identity
edges and make old vaults fail validation. Correct: explicit profile policy and typed hint result,
preserve existing provable STATIC metadata and all nonIdentityFile/credential proof boundaries.

