# Verify Thanox Pro API on device

## Goal

Validate the previously identified Thanox Pro service and determine whether an independent Android application can use its API on the designated test device.

## Known facts

- The user designated the connected `product:PLR110` Android device and authorized connecting to it for this investigation.
- The device runs Android 16 and has Thanox Pro `9.1-row` (`versionCode=3380725`) installed.
- The local official source checkout is `archive/thanox-repo`, at commit `053888f56b8d07b964e848ce1ccb5f2b979bc969`.
- Android's service registry exposes `tv_input` with the `github.tornaco.android.thanos.core.IThanos` descriptor. ADB shell calls returned `9.1`, `I am Thanox!!!`, and a package-manager Binder.
- ADB shell uses UID 2000, so its access does not establish access from an ordinary third-party app UID.
- A target-SDK-35 ordinary app obtained the Binder and queried package, activity, and profile interfaces. Its direct Android cross-app component-setting call was denied, while the Thanox interface changed and restored a separately signed temporary target's component state.

## Requirements

- Investigate the actual service discovery and calling path using the designated device and the local source.
- Distinguish source definitions, observed shell behavior, ordinary-app behavior, and capabilities or versions that remain unverified.
- Prefer read-only calls and limit any temporary probe to a dedicated test application and clearly reversible operations.
- Record concrete evidence and limitations without exposing unrelated device data.

## Acceptance criteria

- [x] Identify the installed version, activation/service state, and the relevant API entry point.
- [x] Demonstrate at least one read-only API operation with clearly identified caller identity.
- [x] Test independent ordinary-app access where feasible, or provide the exact observed blocker without extrapolating shell privileges to an app.
- [x] Explain which parts of the prior assessment are confirmed, corrected, or still unknown.
- [x] Remove any temporary device-side probe artifacts created by this investigation and report the cleanup result.

The observations, limitations, cleanup checks, and probe source are retained in `research/`.

## Development-container initialization

The user requested reusing this task to initialize `dev-it-in-docker`. The product stack is Flutter and Kotlin for Android, but this repository does not yet contain a product manifest, build command, or development service. The locally available `ghcr.io/cirruslabs/flutter:3.35.7` image supplies a concrete initial Flutter and Android toolchain; it is a development baseline, not a product compatibility decision.

- [x] Provide an executable, ephemeral `hako` wrapper that runs commands as the host UID/GID with a project-local, ignored HOME and writable Flutter and Android SDK copies.
- [x] Verify the actual container toolchain and UID behavior, including repeated execution, and record any Android SDK or device-access limitations.
- [x] Do not invent a product command, server, port, or `dev.sh` before such a service exists.
- [x] Preserve the existing Codex sandbox and approval policy, and document the established toolchain in the development-environment specification.

## First product feature: app permissions

The user selected application permission viewing and individual operations as the first product work after initialization. Build the required Flutter Android and Kotlin foundation and provide an on-demand flow for choosing an installed app, inspecting its requested Android permissions and applicable AppOps separately, and changing one supported control through the verified Thanox interface. The initial scope is the current Android user; package and user identity must remain explicit.

- [x] Show installed apps and their Android-reported requested permissions and grant flags, including readable labels or names and explicit unavailable or immutable states. Use the Android-visible app list rather than silently substituting a Thanox catalog when an independently controlled app-list prompt may have been declined. Explain that device-specific app-list access may affect coverage, without inferring a grant or denial from the returned count. Keep explicit Android exact-package lookup and validate a selected target's identity before operations.
- [x] On first opening the app-list screen, let the user explicitly start the initial list read after a brief explanation that the device may ask for access. The tested device's startup-triggered prompt disappeared before the user could choose; the list must not be queried merely by constructing the screen. Keep exact-package search available without first reading the full list. The user successfully chose Allow after the explicit read action on the designated device.
- [x] Show applicable AppOps separately, including their observed Thanox state and whether an operation is associated with a runtime permission.
- [x] Offer individual changes only for verified supported operations; display errors or unsupported states explicitly and read the resulting state back instead of assuming success.
- [x] Report a missing, incompatible, or disconnected Thanox service without pretending that Android, Thanox, and Root have equivalent authority. Connected-service behavior was tested on the phone; unavailable-service presentation was tested with a controlled channel response.
- [x] Validate the interface and changes on `product:PLR110` using a dedicated disposable application and independent state checks. Effective states were restored where possible and fixture cleanup was verified; exact initial flags/default AppOps entries were not reconstructed.
- [x] Establish Flutter analysis, tests, Android build, and native-device validation; document failures and unverified capabilities.

The initial phone profile's writable slice is limited to verified CAMERA, RECORD_AUDIO and VIBRATE modes for user-0, target-SDK-35 non-system apps on Android 16 with Thanox 9.1. After security review, its compatibility check also requires the recorded `PLR110` product and `github.tornaco.android.thanos.pro` version `9.1-row` (`3380725`); the tighter check has not been physically retested on the phone. Android-only details remain available for other current users when readable. On 2026-11-25 the user explicitly requested an independent sub-agent security review in place of human review for this task and delegated handling its results. The agent review and residual limits are recorded in `research/security-review-agent-20261125.md`; it was not a human review.

The subsequent shared-UID investigation observed that a CAMERA write aimed at one disposable target also changed the permission and UID AppOps mode of a second target sharing its UID. Until shared-UID effects are designed and verified explicitly, packages declaring a shared user ID must remain readable but must not expose or accept permission writes. See `research/shared-uid-proof.md`.

On 2026-11-23 a task-owned probe reproduced a separate phone prompt asking whether the app could read the installed-app list; the user provided a screenshot and then chose Allow for a reinstalled probe. The initial unselected probe saw one entry; after reinstall and Allow, a different UID saw 567 and the dedicated target. This supports the user's hypothesis, but reinstall and UID changes prevent isolating the prompt choice as the sole cause. Do not infer denial from list size or use a privileged list to work around a device access choice. Product access remains a separate user choice from the temporary probe.

The user selected `im.majo.thanox_bridge` as the Android application ID after confirming that the originally requested `im.majo.thanox-bridge` is not valid for Android packages. Historical device probes retain their original package names in the evidence.

On 2026-11-30 the user selected single-application batch permission changes, and on 2026-12-02 selected cross-application configurations. Thanox template integration, Root impersonation and polished visual design remain future product work. An Android permission without a verified corresponding Thanox operation must remain visible without presenting a fabricated write capability.

## Development-board continuation

The user subsequently designated the non-production `product:rk3568_firefly_aioj` development board and authorized independent testing. The board reports Android 11 / API 30 and Thanox `9.6-prc` (`versionCode=3404474`); the earlier Android 16 / Thanox 9.1 bridge initially rejected this combination. Separately signed ordinary-app probes verified specific CAMERA, RECORD_AUDIO and VIBRATE states for target SDK 30 and 35. A narrowly matched board profile now enables only those modes, preserves the previously demonstrated phone modes and shared-UID restriction, and has been exercised through the product on the board with independent readback and verified cleanup. The evidence and limits are in `research/board-compatibility.md`.

## Unresponsive service continuation

The security review identified an untimed wait in an inspected Thanox write path and an application worker that can consequently remain occupied. A live hang has not been observed. Continuing this task should make a prolonged request visible and keep later requests from silently accumulating or running after the first request has timed out.

- [x] Report a timed-out write as uncertain and explain that it may still complete; never claim that a client timeout canceled the service operation.
- [x] Preserve serialized execution while requests respond normally. If a running request times out, fail requests still waiting to start and reject new ones until the original request actually returns; do not allow an activity recreation to bypass that restriction within the same process.
- [x] If an unrecoverable execution error occurs, preserve uncertainty for a write, reject unstarted work, and keep the process from accepting new requests rather than treating the error as a normal failure.
- [x] Verify normal execution, timeout/completion races, queued-write rejection, late completion, lifecycle handling, and recovery with controlled tests. Validate the ordinary product flow on the designated board without inducing a real Thanox hang.
- [x] Record the limits of cross-process recovery and service-side effects; no timeout or local readback proves that a previously sent Binder mutation has been canceled.

## Android runtime validation of prolonged requests

- [x] Exercise the request coordinator on the designated board with an Android main looper, real worker thread and deliberately blocked in-process test action. Verify the timeout, at-most-once reply, rejection and non-execution of queued writes, late completion and subsequent recovery.
- [x] Check that closing a request owner prevents its queued write from starting while an already running action remains tracked. The fixture must not call Thanox, alter another app, or change Android permissions.
- [x] Keep this instrumentation explicitly opt-in and preserve both the default Android test runner and the existing opt-in shared-UID runner. Record the device evidence and verify cleanup of task-installed packages.

## Development-board location permission investigation

- [x] Investigate coarse, fine and background location on the designated Android 11 / Thanox 9.6 board using separately signed, task-owned applications only. Distinguish source declarations from observed Binder behavior and independently read Android location permissions, flags and AppOps. A second set of fixtures supplied separate COARSE_LOCATION and FINE_LOCATION queries before, after and following restoration.
- [x] Protect the temporary probe's exported entry against ordinary callers, independently verify that a separate ordinary fixture is denied while ADB shell can invoke it, and document remaining privileged-caller access.
- [x] Establish whether a single requested operation changes other location permissions or operations, including differences for coarse-only, fine-only, foreground-pair and background-declaring targets. Restore effective initial states where possible and verify removal of every task-created package and key; exact flags and AppOps restoration was not achieved.
- [x] Retain location as read-only because of observed linked effects and incomplete restoration. Record the evidence without changing the existing shared-UID, identity, user, device, version or target-SDK guards.
- [x] Add a focused policy regression covering the real location operation metadata and rejection by direct policy-mode validation in all profiles. No location mode was enabled, so no location write through the product UI is claimed.

## Android permission-list provenance

- [x] Present the permissions and grant flags returned by Android without describing the list as the exact contents of the app's manifest. Explain that Android may add compatibility permissions and that the reported grant alone does not establish actual access.
- [x] Give the empty state and rejected-write message the same provenance: they describe what Android returned, not an independently inspected manifest. Preserve the existing Android/Thanox separation, method-channel data and writable allowlists.
- [x] Check nonempty and empty lists, unavailable Thanox, and readable text at a narrow viewport and increased text size. Verify the presentation on the designated board with a separately signed, read-only fine-location fixture and remove all task-installed packages afterward. See `research/permission-provenance-20261130.md`.

## Board compatibility-added permission check

- [x] Inspect the designated board's readable split-permission configuration and compare explicit manifest permissions with Android's package dump for code-free target-SDK-30 and 35 fixtures. Include positive controls for known additions and check whether CAMERA, RECORD_AUDIO or VIBRATE appear in the tested sets.
- [x] Preserve the current permission write policies, record that shell package dumps are not ordinary-app `PackageInfo` observations, and verify removal of the task-owned packages and temporary signing material. See `research/writable-permission-compatibility-20261130.md`.

## Ordinary-app permission-list comparison

- [x] On the designated board, compare a separate ordinary app's `PackageInfo.requestedPermissions` and grant flags with the signed manifests and shell package dumps of code-free, target-SDK-30/35 fixtures. Both empty and known compatibility-source sets were tested; 14 grant bits matched available shell states, while two lacked an independent shell line. See `research/packageinfo-direct-20261130.md`.
- [x] Restrict the probe to fixed task-owned packages, make no explicit permission, AppOps or Thanox writes, retain the existing product policies, and remove and independently verify all task-installed packages and signing material. The exported DUMP restriction was checked in the compiled manifest and shell launched it; denial to an ordinary app without DUMP was not tested. Record observations and limits without treating them as actual hardware access or proof about other manifests or devices.

## Permission detail accuracy

- [x] When Android returns a newer application label during the initial detail read or a later refresh, show that label in the detail heading instead of retaining the app-list snapshot. Keep a safe fallback when details are unavailable. Focused widget regressions and a same-signer label-update check on the xagapro phone passed.
- [x] Do not display a successful write confirmation until the follow-up detail read confirms the same target identity and observed state. While verification is pending, retain visible progress and disabled controls; show existing failure, mismatch or uncertain outcomes without claiming cancellation. Focused widget regressions cover delayed reads; a completed single-write flow and its feedback were checked on the xagapro phone.

## Single-application batch permission changes

- [x] Allow the user to choose supported operation/state pairs for one explicitly selected application and apply them in one requested batch, including different states for different operations. Keep unverified operations and states read-only and preserve Android-versus-Thanox distinctions. Local tests and a mixed batch on the xagapro phone passed.
- [x] Show an individual outcome for each selection. Stop submitting subsequent changes when an operation fails, becomes uncertain, returns a mismatched state, the target identity changes, or the app observes the workflow leaving the foreground. A previously submitted request, including one queued in the native coordinator, may still start or complete; never imply atomicity, automatic rollback, or cancellation. Local lifecycle and failure tests pass; the normal final-read results were verified on the phone without inducing a real service hang or lifecycle interruption.
- [x] Reuse and validate the existing target identity, user, shared-UID, Thanox profile, operation metadata, timeout and readback protections. Cover normal, partial failure, stale target and lifecycle paths with meaningful tests and demonstrate the normal flow on the user-authorized xagapro phone using a disposable target with independent state checks and verified cleanup. The separate board batch attempt remains unverified.

## Android 15 phone continuation

- [x] Accept only the observed xagapro / Android 15 / Thanox 9.4-row combination and expose only the independently verified CAMERA foreground/deny and VIBRATE allow/ignore modes for eligible SDK-35 targets. Keep RECORD_AUDIO and location read-only.
- [x] Independently review the probe and product profile, exercise a mixed product batch and restoration, document non-exact fixture flag/AppOps restoration, and remove the task-installed phone packages. See `research/xagapro-compatibility-20261202.md`.

## Cross-application permission configurations

On 2026-12-02 the user selected this product slice while the Android 11 board remained in concurrent use. A reusable local configuration combines a user-named selection of current-user applications with selected Thanox operation/state pairs. It supports a mixture of allowed and denied states and a configuration containing only denial or ignore states. No change happens merely by creating, saving, opening or editing a configuration.

- [x] Let the user select and revise multiple applications and name, save, reopen, edit and delete local configurations. Preserve exact-package selection where the application catalog is filtered. Re-resolve stored packages and Android user/UID before each preview; a saved package name is not proof of the same installation.
- [x] Before applying, display each selected app's identity and each requested operation's current state, desired state and availability. Explicitly show absent, unsupported and unreadable items; never silently convert a requested state or enable an unverified operation. Require an explicit apply action after preview.
- [x] Apply the frozen preview sequentially using the existing guarded single-app batch path. Items already shown as missing, unsupported or unreadable during preview may be explicitly skipped when the user applies the available items. Validate every applicable app's fresh identity, current state, operation mapping and allowed modes immediately before its writes. Show a result for each selected app/operation; after application starts, stop all later submissions on failures, mismatches, uncertain or provisional results, target changes or observed interruption. Previously submitted work may still complete, and earlier changes are not automatically rolled back.
- [x] Cover persistence and malformed stored data, filtered catalogs, mixed and deny-only configurations, unsupported operations, stale target/state, partial failure, interruption and timeouts with meaningful tests. Verify the real flow against dedicated test packages on an authorized device with independent readback, effective restoration and cleanup when that device can be used without disrupting another operation. Record unverified paths and do not claim atomicity or remote cancellation. See `research/cross-app-device-20261202.md`.

Thanox's own templates, Root permission-use simulation, background monitoring and additional permission allowlist states remain outside this slice.

## Apply a saved configuration to a selected application

The user selected this next slice on 2026-12-02. From a selected app's detail screen, choose a previously saved local permission configuration and explicitly preview and apply its rules to that app, including an app not present in the saved target group. Creating a new installation is not required; no background detection or automatic application is introduced.

- [x] The preview identifies only the selected package, user and UID, shows current and requested states and unsupported items, and requires explicit application. Opening, selecting and previewing make no permission writes.
- [x] Re-resolve the package and obtain a fresh snapshot; require the same package, user, UID and installation identity as the selected detail snapshot. A replacement or changed identity requires refreshing and selecting again. Reuse the existing guarded, sequential batch runner and its per-item outcomes and interruption behavior.
- [x] Do not change the saved profile or its target group. Report loading, empty, storage errors and uncertain persistence; no save is performed by this path.
- [x] Test a configuration saved for other apps against a new target, stale identity, unavailable rules and invalid or empty storage. Exercise the path on the authorized test phone with disposable apps, independent readback, effective restoration and cleanup. See `research/selected-app-profile-device-20261202.md` for limits.

Source investigation and the unverified boundary of the separate Thanox template API are recorded in `research/thanox-templates-20261202.md`.

## Root and target identity: minimal CAMERA comparison

The user approved starting the proposed investigation and implementation on 2026-12-02. First establish whether an explicitly authorized Root-launched process can reproduce a disposable target application's identity and its actual CAMERA access, rather than assuming that changing a UID provides an equivalent execution context. Use the authorized Android 15 test phone only when it is available; do not disturb the concurrently used Android 11 board.

- [x] Research the Android camera access and identity boundaries using platform source and observed device characteristics. Distinguish the target app's foreground process from a Root-launched UID-switched process, including UID/GID/groups, SELinux domain, process and Binder identity, package/attribution and foreground status where observable. On xagapro, both processes opened and closed a granted camera in different contexts, and camera-service client fields differed; the raw Binder caller chain remains unobserved.
- [ ] Implement a narrow, disposable fixture with an actual foreground app comparison and an independently launched Root comparison. Use denied and granted CAMERA states, capture the result of opening and closing a camera without saving images or video, and independently record Android permission/AppOps state. The granted-state comparison has been observed on xagapro; denied live opens remain unverified pending a defensible settlement and cleanup plan. Structured Root output must identify whether this fixture entered the camera attempt, without treating the flag as a settlement guarantee. After a timeout or interrupted wait, do not admit an open that is still in preflight; any previously admitted open remains potentially outstanding. Treat missing hardware, privacy controls, security failures, ambiguous attribution and timeouts as inconclusive rather than permission success.
- [ ] Do not mutate unrelated apps, system settings or production permissions. Record initial fixture state and any non-exact restoration; release camera resources, remove task-created packages and temporary files only once outstanding operations have completed, and verify cleanup.
- [ ] Present a user-facing capability only if the actual experiment establishes a sufficiently faithful, reproducible target identity for its precisely described scope. Otherwise retain the fixture and evidence, state the differences and limits, and do not label UID-switched or Root-authorized access as target-app access.
- [ ] Add meaningful regression checks and independent security review appropriate to the observed result. Preserve existing permission-configuration behavior and keep native Thanox template integration and a general-purpose Root command interface out of this slice.

## Out of scope for the original device investigation

- Building the product wrapper or changing Thanox configuration and managed applications.
- Accessing other connected devices or unrelated device data.
