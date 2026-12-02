# Android capability contracts

## Lifecycle and boundaries

The requested client works on demand while open; do not introduce a persistent app service, background keepalive or automatic app-install monitor as a prerequisite. Model Flutter-facing commands and results separately from Kotlin's Android, Thanox and optional Root interactions. Use a small extension seam justified by the requested future capabilities; plugin packaging and dynamic loading are not yet decided.

Treat direct Android APIs, Thanox Binder and Root as different authorities. Report which one performed an operation. A missing service, unsupported method, denied Root request, incompatible interface, partial batch or dead Binder is an explicit outcome; do not conceal it behind a success-shaped default or an unannounced privileged fallback. Do not expose an unrestricted Root or privileged Binder passthrough to other applications.

The first permission bridge checks the Android and Thanox versions and Binder descriptors before accessing `IOps`. A source declaration or successful component change does not establish permission-write behavior. Keep each operation/state pair disabled in both the UI and native bridge until the designated device has demonstrated a reversible write and independent readback for that pair; retain the evidence with the task. On failed writes or mismatched readback, report the observed result rather than a success-shaped default.

## Identity and permissions

Identify an app by package and Android user/profile, not package name alone; retain UID and effective identity where relevant. Permission enumeration and changes must distinguish Android-reported requested permissions and grant flags, AppOps and other platform controls rather than treating their state names as interchangeable. Determine actual availability per Android/ROM/Thanox version; list unsupported operations separately.

Root does not by itself prove that a probe has the target app's UID, SELinux domain, process context, attribution or effective permission. For each supported access test, establish the actual execution identity and observable action, compare expected and observed outcomes, and report unsupported, denied or inconclusive conditions. Do not equate a successful Root action, permission flag, mock or `checkSelfPermission` result with proof that the target application can exercise the underlying capability.

For the bounded CAMERA identity investigation and its callback/cleanup rules, see [Root identity and camera feasibility](root-identity-tests.md).

## Groups, templates and changes

Permission profiles describe selected apps and desired allow/deny states. Preserve the distinction between these user-requested batch presets and Thanox's event-driven Profile engine until an implementation is actually verified. Capture selected targets and prior states before mutation where the backend supports it; return per-app/per-permission success, failure and skipped results, including rollback failures. Do not claim atomicity or full reversibility without evidence.

One-click new-app templates are explicitly invoked; investigate Thanox's existing template APIs before duplicating behavior, and document version/capability gaps. Future extension features must state their authority, inputs, per-user targeting and failure semantics rather than gaining arbitrary ambient Root access.

## Observed baseline

`.trellis/tasks/11-20-verify-thanox-pro-api/research/device-proof.md` demonstrates read and reversible cross-app component changes from a separate ordinary UID on Android 16 with Thanox Pro 9.1-row and Xposed. This observation does not guarantee a stable SDK, full permissions coverage, other devices, Root identity simulation or native plugin loading. The local `archive/thanox-repo` is a reference checkout, not a tracked product dependency.

On the previously designated phone, an additional user-facing app-list prompt appeared even though Android's `QUERY_ALL_PACKAGES` check reported granted. One disposable caller without a recorded choice saw one entry; after reinstall under a different UID and a user-selected Allow, it saw 567 and the dedicated test target. The comparison did not isolate the control as the sole cause or prove complete coverage. The prompt's owner is unknown. See `.trellis/tasks/11-20-verify-thanox-pro-api/research/app-list-access-controls.md`.

## Scenario: first permission bridge

### 1. Scope / Trigger

This cross-layer contract applies to the Flutter permission view and Kotlin channel implementation. The observed operation and device limits are recorded in `.trellis/tasks/11-20-verify-thanox-pro-api/research/permission-device.md`.

### 2. Signatures

The `im.majo.thanox_bridge/permissions` method channel accepts `listApps()`, `findApp(packageName)`, `getAppDetails(packageName, userId, uid)` and `setOpMode(packageName, userId, uid, identityToken, code, mode)`.

The service connection resolves a verified compatibility profile. The Android 16 phone profile requires API 36, product `PLR110`, service `9.1`, and installed `github.tornaco.android.thanos.pro` version name `9.1-row` and version code `3380725`. The development-board profile requires API 30, product `rk3568_firefly_aioj`, service `9.6`, and installed `github.tornaco.android.thanos` version name `9.6-prc` and version code `3404474`. The xagapro profile requires API 35, product `xagapro`, service `9.4`, and the Pro package version `9.4-row` and version code `3395991`. Missing or mismatched package metadata fails closed. Explicitly declare both known Thanox packages in Android `<queries>` so checking their versions does not depend on reading the installed-app list. The tightened Android 16 phone profile is supported by earlier device observations but has not itself been retested on that phone.

### 3. Contracts

Package names, modes and identity tokens are nonempty strings; user ID, UID and operation code are integers. `listApps` returns an `apps` array and coverage `notice` using only Android's current-user package enumeration; each app carries `label`, `packageName`, `uid`, `userId` and `sources`. Do not automatically supplement an empty, filtered or failed Android list using a privileged Thanox catalog: the user may have made a separate app-list access decision that the Android permission check cannot reveal. Do not infer such a decision or list completeness from the count. The notice can explain that device-specific access settings affect coverage. `findApp` performs an explicit exact Android package lookup and returns one current-user app or null. `getAppDetails` returns the identity token, Android-reported requested permissions and grant flags, Thanox operations, and any service error or coverage note. Each operation includes its name, code, permission, observed state, runtime flag and allowed states. A write returns the requested state, observed state and whether they match; a returned match is based on Thanox readback, not a separate capability-use test.

The `permissions` names come from `PackageInfo.requestedPermissions`, and each `granted` Boolean comes from the corresponding `requestedPermissionsFlags` `REQUESTED_PERMISSION_GRANTED` bit. Android can add compatibility permissions to that returned set; it is not an independently parsed copy of the signed manifest. The UI and empty state identify it as Android-reported, explain possible compatibility additions and do not present a grant flag as proof of actual access. The existing write guard checks membership in this Android-reported set; it does not independently prove an explicit manifest declaration. Keep that membership check and the separately verified operation allowlists, and describe a missing member as not reported by Android. See `.trellis/tasks/11-20-verify-thanox-pro-api/research/permission-provenance-20261130.md`.

The UI keeps exact lookup available when the list fails or when a different listed package only partially matches the entered package name. Display the list failure separately, and discard lookup results for superseded search text. The detail heading uses the latest successfully loaded app label, with the selected list label as a fallback when details are unavailable. After a write, defer the success notice until a fresh detail read confirms the same identity and immediate readback; a changed or missing token, missing operation, failed read, or differing state produces an uncertain outcome instead. A manual refresh clears stale success messages while retaining failure or uncertainty messages.

On first entry to the app-list screen, explain that reading the list can trigger a device access prompt and wait for the user's read-list action or explicit refresh before invoking `listApps`. Keep explicit exact-package lookup available before the list is loaded. Starting the read is not proof that the device prompt was allowed.

The Android manifest declares `QUERY_ALL_PACKAGES` because the feature lets the user choose among arbitrary installed apps; a fixed package `<queries>` declaration cannot represent that selection. Keep any `QueryAllPackagesPermission` lint exception scoped to this declaration and explain the product need in the manifest. Such a lint exception does not establish eligibility for a particular distribution channel's policy.

The identity token fingerprints package/user/UID, first-install and last-update times, version, source path and the set of current APK signing certificates. The fields are obtained with Android `PackageManager.GET_SIGNING_CERTIFICATES`; see the official [`PackageInfo`](https://developer.android.com/reference/android/content/pm/PackageInfo#signingInfo) and [`SigningInfo`](https://developer.android.com/reference/android/content/pm/SigningInfo#getApkContentsSigners()) contracts. Missing required metadata disables writes. The token is a stale-selection guard, not an independent authority or proof of atomicity.

A package declaring a shared user ID via `PackageInfo.sharedUserId` remains readable but has no writable Thanox modes. Native writes must reject that declaration before the Binder transaction and during identity rechecks; detail coverage text must identify the shared-UID restriction rather than mislabel it as missing signing metadata. Do not infer sole UID ownership from a potentially filtered package list. On the previously designated phone, changing CAMERA for one disposable package also changed another sharing its UID; see `.trellis/tasks/11-20-verify-thanox-pro-api/research/shared-uid-proof.md`.

For verified user 0, the native bridge also reads Thanox `IPkgManager.getUidForPkgName(Pkg)` using the checked descriptor and transaction 2; its reply after `readException` must contain exactly one integer. Compare this UID with Android before and after reading Thanox operations, and immediately before, after and following the readback of a write. Reject negative, wrong-user, mismatched, unavailable or malformed results. A failure after a write is attempted is uncertain. For other users, retain Android details but do not expose Thanox operations or writes.

Each logical details read or write uses one freshly verified Thanox root connection for both the IOps child and all its exact-UID queries. Do not substitute a separately connected root based only on a matching version/profile or cache a connection across independent requests. Check child descriptors as before. A child-interface or identity failure before a write prevents the mutation; after a write has been attempted, report uncertainty. The common root does not establish equivalent server-side resolvers, cryptographic service provenance or atomicity with Android package checks.

All four channel methods share a process-scoped serial coordinator. Normal overlapping requests wait in order, with at most 32 requests waiting behind the active one. The active request has a 60-second uptime deadline measured from worker execution, including any delay before the main thread handles its start notification. Main-thread blockage can delay delivery and device deep sleep pauses the uptime clock. On timeout, reply once with `operation_timeout`, reject waiting and new requests with `operation_busy`, and keep the active operation's gate closed until it actually returns. Waiting requests rejected this way must not run later. Discard late results. A write timeout must state that the outcome is uncertain, that the operation may still complete, and that restarting the client cannot prove cancellation; do not treat a subsequent read as proof that a delayed service-side mutation is impossible.

Destroying an Activity removes its unstarted work and its response references without claiming cancellation of a running call; recreating it in the same process must not bypass an active gate. An execution `Error` closes the coordinator for the remainder of the process, rejects unstarted and later requests, and reports a write as uncertain even if the `Error` arrives after the timeout. The recovery message must explain how to stop the application in system settings and must not imply that stopping it cancels a remote write. These are same-process protections; process termination does not establish the state of a service-side Binder call.

On the verified API 36 device and the API 35 xagapro phone, `PermInfo` is decoded as a 0/1 presence integer followed, when present, by a non-null state string, three 0/1 integer slots for capability flags, and a non-null access-summary string. Reject invalid markers, truncated or trailing data rather than enabling a mode from an incompatible reply. Individual unreadable operations remain unavailable; if all reads fail, report the service error.

### 4. Validation & Error Matrix

| Condition | Result |
| --- | --- |
| Other user, invalid UID, changed identity token, permission absent from Android's reported requested set, or unsupported state | Omit an invalid list entry or reject the write |
| Android/device/service/package combination outside a verified profile, incompatible descriptor, or failed Binder call | Report an error; retain separately readable Android permissions |
| Android list retrieval fails | Report the error; do not substitute another authority's list |
| Android returns an empty or filtered list | Show its result and coverage guidance; do not infer whether access was denied or silently fetch a privileged catalog |
| App-list screen has just opened | Show the read-list action; do not enumerate apps until the user starts it or refreshes |
| Thanox exact UID is missing, invalid, disagrees with Android, or applies to an unverified user | Keep Android details readable where possible; do not expose or write Thanox operations |
| Signing/install identity is missing | Keep details readable but expose no write modes |
| Package declares a shared user ID | Keep Android and Thanox details readable, identify the restriction, expose no write modes and reject a direct write |
| Identity changes after a Binder write is sent | Report an uncertain outcome and require a fresh state check |
| A required child interface or UID query fails before / after a write | Reject before mutation / report an uncertain outcome after an attempted mutation |
| Active read / write exceeds the response deadline | Return `operation_timeout`; for a write explicitly report an uncertain, potentially delayed result |
| Request waits behind a timed-out operation or the bounded queue is full | Return `operation_busy` and do not execute the rejected request |
| Activity is destroyed before its queued request starts | Return `operation_detached` where a reply remains available and do not execute it; a running request may continue |
| Active operation throws an execution `Error`, including after timeout | Return `operation_fatal` if a reply is still available; reject queued and later work for the rest of the process |
| Missing post-write state or mismatch | Report failure or the actual mismatch, not success |
| A later detail refresh changes the target identity, omits the operation, or disagrees with immediate write readback | Report the discrepancy or uncertain result, not stale success |
| List retrieval fails or only another package partially matches | Keep the error or partial matches visible and offer an independent exact lookup |
| Unverified operation, state, target SDK or system target | Show read-only; do not fall back to Root |

The bridge checks package/user/UID and the identity token before the write and again around readback. An update or replacement that reproduces every captured field may still evade the check; no check is atomic with the Binder transaction. Static inspection of the board's specific 9.6-prc APK found that its exact-UID interface and reached `IOps` AppOps paths call the same named cached resolver, with related initial service wiring. This does not prove the same object or cached value persists, that all permission helpers use it, or that the active Binder loaded this APK; it does not extend to other versions. Some runtime-permission actions precede the AppOps lookup. See `.trellis/tasks/11-20-verify-thanox-pro-api/research/uid-resolver-bytecode-20261125.md`.

### 5. Good / Base / Bad Cases

On the verified Android 16 / PLR110 profile for user 0, the current policy can expose the proven foreground, ask, ignore and deny states to a non-system target-SDK-35 app for which Android reports CAMERA or RECORD_AUDIO as requested, when operation, permission and capability fields match. VIBRATE may request allow or ignore. The fixtures underlying those observations explicitly declared the tested permissions; separate behavior for a system-added CAMERA, RECORD_AUDIO or VIBRATE request has not been established. Other operations remain visible where returned but read-only. CAMERA and RECORD_AUDIO `ALLOW_ALWAYS` requests are rejected: on the tested device Thanox returned foreground-only for those requests.

On the Android 11 board, the examined split-permission configuration and code-free target-SDK-30/35 fixtures did not show CAMERA, RECORD_AUDIO or VIBRATE as added permissions, while other additions were observed. That bounded shell package-dump comparison does not prove that the three permissions can never be added by another mechanism or that a write to a system-added permission has been verified. See `.trellis/tasks/11-20-verify-thanox-pro-api/research/writable-permission-compatibility-20261130.md`.

A separately signed ordinary-app probe reproduced the same requested sets for those board fixture shapes and compared 14 available grant states with shell; two additional grant bits had no corresponding shell line. Treat this as evidence for those particular fixtures, not proof of explicit manifest provenance, actual access or the safety of writes involving system-added permissions. See `.trellis/tasks/11-20-verify-thanox-pro-api/research/packageinfo-direct-20261130.md`.

The preceding writable cases apply only when the package does not declare a shared user ID. A shared-UID package is read-only even if Android currently reports only one visible member; a direct channel request must not bypass this restriction.

For the verified API 30 board profile, only target SDK 30 and 35 have been tested. CAMERA and RECORD_AUDIO with flags background=false, runtime=true and oneTime=true may request `ALLOW_ALWAYS`, `ASK`, `IGNORE` and `DENY`; `ALLOW_FOREGROUND_ONLY` remains unavailable. VIBRATE with all three flags false may request `ALLOW_ALWAYS` and `IGNORE`. These are state/readback observations on the stated development board, not proof of physical camera, microphone or vibrator use.

For the API 35 xagapro / Thanox 9.4 profile, only target SDK 35 has been tested. CAMERA with background=true, runtime=true and oneTime=true may request only `ALLOW_FOREGROUND_ONLY` and `DENY`; VIBRATE with all three flags false may request only `ALLOW_ALWAYS` and `IGNORE`. RECORD_AUDIO and location remain read-only, and the coverage note explicitly says the microphone is read-only. The probe and product UI exercised the recorded transitions against a code-free target; restoring effective state did not reconstruct every original flag or package-level AppOps entry. See `.trellis/tasks/11-20-verify-thanox-pro-api/research/xagapro-compatibility-20261202.md`.

For every profile, the operation code, reported operation name, permission and capability flags must all match the verified combination before exposing or accepting writes; a missing or mismatched name remains read-only. VIBRATE support is an explicit set of verified profiles rather than a default for future profiles. Other target SDK values, profiles or capability combinations remain read-only or unsupported.

Keep `COARSE_LOCATION` and `FINE_LOCATION` read-only in all profiles, including when their names, permissions and capability flags match what Thanox reports. On the API 30 board, a single op0 change altered both location operation readbacks; Android permission flags, `checkPermission` and AppOps also diverged in a tested combination. Returning the displayed states to their initial values did not reconstruct all flags or package-level AppOps entries. Before enabling any location mode, specify the user-visible effects on related foreground/background permissions and validate each proposed target and transition with independent before/after Android permission, flag and AppOps reads. Do not infer physical location access or exact rollback from a matching Thanox state. The device-specific fixtures and observations are in `.trellis/tasks/11-20-verify-thanox-pro-api/research/location-device-20261127.md`.

### 6. Tests Required

Test that opening the screen does not enumerate, that starting or refreshing it does, and that exact lookup remains usable beforehand. Test Android enumeration, empty results, invalid/other-user entries and failures without a Thanox list fallback; exact-lookup races and partial-match collisions; independent lookup when the list fails; channel errors; post-write identity or state discrepancies; loading/disabled states; strict `PermInfo` decoding; UID mismatch and failed-write sequencing. Test native allowlist and metadata guards. For newly enabled operation/state pairs, use a disposable target on a designated device compatible with the affected profile, independently read Android permission and AppOps effects, restore where possible, and verify cleanup. The currently designated board verifies its own profile; earlier phone results do not establish board behavior or vice versa. Mocks alone do not establish device behavior.

Test that a shared-user declaration removes write modes while preserving readable details, that a direct write is rejected before mutation, and that a changed declaration during a guard recheck cannot be reported as confirmed success. On the designated device, verify the read-only presentation with the task's disposable shared-UID targets and independently verify their cleanup.

Test profile selection for all accepted combinations and rejection of wrong product, service version, missing or mismatched Thanox package/version name or version code. Assert the profiles' different CAMERA/RECORD_AUDIO mode sets, permit only target SDK 30 and 35 for the board and SDK 35 for xagapro, and reject missing or mismatched operation names, capability flags and unverified SDK values. Verify product UI reads and individual writes against disposable targets with independent Android permission and AppOps readback; clean up the targets and probes. Unit selection tests do not establish that the tightened Android 16 phone path can retrieve its package metadata on that physical phone.

Assert that the actual location operation codes, names, permissions and observed capability fields expose no allowed states and that direct mode validation rejects every candidate state on all existing profiles. A later intentional enablement needs revised assertions and separate device evidence for companion permissions, Android flags and AppOps, not only the selected operation's readback.

For the Android permission section, test populated and empty reported sets, Thanox-unavailable presentation, and readable explanation at a narrow viewport with increased text size. On the board, a code-free fine-only manifest was returned with both fine and coarse requests; verify the product presents both as Android-reported and leaves both location operations read-only. Recheck fixture permission flags and named AppOps after the read and clean up the temporary apps. This does not establish actual location access or manifest provenance for arbitrary packages.

Test that one logical request derives IOps and UID checks from the same root connection and handles child/UID failures on both sides of a write without reporting stale success. Exercise the resulting product and shared-UID write rejection on the designated board with independently verified disposable targets; these tests cannot prove server resolver equivalence or atomicity.

Test normal queue ordering and capacity, an active timeout with queued writes, delayed or racing start/completion notifications, a late result, Activity destruction before and after execution begins, failures delivering replies, ordinary execution failures, and an `Error` both before and after a timeout. Check that each live caller receives at most one result, that rejected writes never start, that a late fatal error keeps the gate closed, and that the Flutter interface retains uncertainty without exposing stale write controls while the coordinator is busy. A controlled test of an unresponsive call does not prove that a live Thanox service can be canceled.

For Android runtime coverage, the opt-in `-PrequestCoordinatorTest=true` instrumentation runner exercises the coordinator with a real main-looper `Handler`, worker thread and uptime clock, using in-process blocked actions and a short test-only deadline. The default runner and `-PsharedUidSafetyTest=true` runner must remain selectable, and enabling both opt-in runners must fail configuration. Verify both PASS markers and the instrumentation result code; a successful ADB process exit alone is insufficient. Do not treat this fixture as proof of a real Binder hang, full Flutter channel behavior, actual Activity destruction or cross-process cancellation.

### 7. Wrong vs Correct

Wrong: treat a successful Binder transaction as proof that Android granted the requested capability. Correct: read and display the actual Thanox state, keep Android's grant state separate, and report differences.

Wrong: label every `requestedPermissions` entry as explicitly present in the signed manifest or treat its grant flag as proof of usable access. Correct: identify the list and flag as Android-reported, acknowledge possible compatibility additions, and retain separate AppOps and capability checks.

Wrong: when Android returns a small list, assume permission was denied and silently use Thanox to fill it. Correct: retain Android's visible result, give neutral coverage guidance, and leave any separate device access choice to the user.

Wrong: assume a package-specific request affects only the selected app because its UID was verified. Correct: reject writes for a declared shared UID until shared effects and a user-facing group operation are explicitly supported.

Wrong: acquire the IOps and UID-query interfaces from independently connected root services and treat matching version strings as proof of a common instance. Correct: derive both from the verified root held for the current logical request, without claiming that this verifies the child implementations.

Wrong: interpret a client timeout as cancellation and immediately run a queued permission write. Correct: report uncertainty, reject unstarted writes until the outstanding call returns, and preserve the service-side and cross-process limitations.

## Scenario: single-application batch changes

### 1. Scope / Trigger

This contract applies when a user selects multiple verified operation/state pairs for one application. Controlled tests and a mixed batch with restoration on the xagapro phone are recorded in `.trellis/tasks/11-20-verify-thanox-pro-api/research/xagapro-compatibility-20261202.md`; the separate Android 11 board batch attempt remains unverified.

### 2. Signatures

Reuse `getAppDetails(packageName, userId, uid)` and `setOpMode(packageName, userId, uid, identityToken, code, mode)` on `im.majo.thanox_bridge/permissions`; do not introduce a privileged bulk passthrough. The Dart `PermissionBatchRunner` in `lib/permission_batch.dart` accepts a frozen `BatchSnapshot`, read/write callbacks, an interruption check and a progress callback, and returns one `BatchItemResult` for each `BatchChoice`.

### 3. Contracts

Freeze target identity, operation metadata, initial states and requested modes. Before writing, verify a fresh snapshot and reject duplicate, unsupported or stale selections. Submit one existing single-operation write at a time; validate the response and independently refresh the target and operation after each write. Check earlier completed items for later state changes, then verify every selected item in a final full snapshot. An immediate readback remains provisional until the final snapshot confirms it.

Stop submitting later writes after a mismatch, malformed response, failure, timeout, changed identity or observed interruption. A request already submitted to the native coordinator may be queued or running and may still start or complete after backgrounding or exit. A client stop or timeout does not prove cancellation. Keep per-item results visible within the current detail session, identify them as historical snapshots after return, and do not claim atomicity, automatic rollback, or that unselected operations are unaffected.

### 4. Validation & Error Matrix

| Condition | Result |
| --- | --- |
| Missing identity, unavailable service, duplicate or unsupported selection | No batch write is submitted |
| Preflight target, operation mapping, allowed mode or prior state changed | Skip every unsubmitted item and require a fresh selection |
| Submitted write throws, times out, or returns contradictory fields | Mark that item uncertain and stop submitting later items |
| Immediate or refreshed state differs from the requested state | Report the observed mismatch and stop later submissions |
| A later write changes a previously read-back selection | Mark the changed item and do not report full success |
| Final snapshot fails or cannot confirm identity and state | Retain earlier readbacks as provisional or uncertain, never final success |
| User stops, leaves or the app observes backgrounding | Do not submit later writes; already-submitted work may still run |

### 5. Good / Base / Bad Cases

A batch can request different allowed states for CAMERA and VIBRATE and report each independently. An operation already in its requested state needs no write but still needs final verification. A location operation remains read-only until separately verified; batching must not bypass that policy.

### 6. Tests Required

Cover mixed-state sequencing, no-op items, stale preflight identity and state, duplicate selections, malformed replies, uncertain or timed-out writes, partial failure, subsequent changes to an earlier item, final-read failures, interruption while a write is pending, and duplicate submission. Check that no later write is submitted after each failure or interruption and that result text distinguishes provisional from final confirmation. Exercise the real product on a user-authorized device with a dedicated disposable target, independent before/after Android permission and AppOps reads, effective restoration where possible, and verified cleanup. The xagapro normal path has been checked; the board batch, real service hangs and lifecycle interruption during a real write were not.

### 7. Wrong vs Correct

Wrong: issue all writes at once and treat a client timeout or an immediate readback as proof of a completed batch. Correct: submit one guarded write at a time, stop on uncertainty, and report per-item outcomes from the final available snapshot without claiming cancellation or atomicity.
