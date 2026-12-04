# Root identity and CAMERA feasibility

## Scenario: target-app identity and camera-open comparison

### 1. Scope / Trigger

This contract applies to the opt-in, task-owned fixture under `.trellis/tasks/11-20-verify-thanox-pro-api/research/root-camera-probe/`. It compares a foreground app's camera connection with a separate process launched after a Root UID switch. It is research code, not a product Root API or proof that arbitrary applications can be impersonated. Device-specific observations and incomplete arms are in `research/root-camera-device-20261202.md`.

### 2. Signatures

The fixed `CameraProbeActivity` accepts a `token` matching `[a-z0-9-]{1,40}` and an optional camera ID matching `[A-Za-z0-9._-]{1,80}`. Its exported entry requires `android.permission.DUMP`; results are task-app-private `files/result-TOKEN.json` and, where applicable, `files/late-TOKEN.json`. A separate no-DUMP fixture checks the entry restriction. The fixed-package `RootCameraProbe TOKEN CAMERA_ID` is a dex `app_process` entry; it accepts no shell command or arbitrary package. Structured Root output reports `camera_attempt_started`: false only before this fixture enters `CameraAttempt.run()`, true immediately before entry and for any later result; an absent field is unknown. This flag does not establish global camera state or settle an entered request. The same `CameraAttempt` opens and closes only, without a capture session or frames.

### 3. Contracts

Observe actual UID/GID and supplementary groups, capabilities, SELinux context, PID/process, application context, permission and operation state, plus foreground continuity. Binder service-side caller and attribution remain unknown unless independently observed. A process with the same UID or a supplied package string is not automatically the target's ActivityManager-owned process. `ActivityManager.getMyMemoryState` output counts as observed only when its returned PID and UID match the querying process; otherwise report importance unknown. A separate process may benefit from the target UID being active while its own PID is not a foreground app process.

Require a callback and closure for a successful open: `onOpened`, `onClosed` and settled request. Opening is not proof of streaming or frame capture, which is not attempted. The foreground fixture records any observed focus/resume loss and checks again immediately before entry; this does not make the check atomic with Android's service call. A device/API/permission flag, `checkSelfPermission`, Root exit code or SDK-source declaration alone is not proof of actual access or equivalent identity.

Serialize the coordinator's timeout or interrupted-wait decision with admission of a camera open. If the decision wins while the worker is still in preflight, no later camera open may be admitted. Set `open_invoked=true` conservatively at admission immediately before the platform call; the call may not yet have begun. A request already admitted when the wait ends may still start or finish, so it remains unconfirmed until its actual settlement and late callbacks must still be handled.

The inspected AOSP 15 camera service can return the same permission-denied error either before creating a client or after a client initialization attempt and synchronous disconnect. The fixture records the Java exception class, which does not distinguish these service paths; a disconnect return alone does not establish that a vendor HAL released its resources. This source observation does not prove the installed OEM behavior. Before an actual denied-open experiment, establish a device-specific settlement and cleanup method for an absent callback; otherwise defer the open and report the denied behavior unverified. A permission check is only a precondition, not a substitute for the open. See `.trellis/tasks/11-20-verify-thanox-pro-api/research/camera-denial-settlement.md`.

### 4. Validation & Error Matrix

| Condition | Required result |
| --- | --- |
| Invalid token, camera ID, package/user, target UID or environment | Reject without a camera-open request |
| Root bootstrap fails before the attempt | Report `camera_attempt_started=false` if structured output is available; make no claim about other camera clients or earlier requests |
| Root output is absent or a failure occurs after entering the attempt | Treat a missing flag or unresolved camera result as unknown; never infer settlement from the attempt flag |
| Camera service or requested camera unavailable before open | Report that condition, not a permission result |
| ActivityManager response lacks matching PID/UID | Report process importance unknown |
| Foreground lost or precondition fails before open | Do not start; a loss during a run prevents claiming continuous foreground |
| Timeout or interrupted wait wins before open admission | Do not admit a later open; if preflight eventually returns, report its no-device settlement as a late result |
| Open admitted before timeout or interruption | Treat as potentially submitted, retain late-callback handling, and do not infer cancellation from the wait ending |
| `openCamera` throws after entry | Record the exception but do not treat it alone as a settled request; wait for a terminal callback and close |
| Open times out or no closing callback arrives | Report resource/request status unconfirmed; retain late-callback handling. Elapsed time or local client exit alone is not proof of remote cancellation |
| Late `onOpened`, `onError` or `onDisconnected` | Close the supplied camera device, wait for `onClosed` and report any subsequent settlement |

### 5. Good / Base / Bad Cases

On xagapro, the foreground fixture opened and closed camera `0` while CAMERA was granted. A separate `su`-switched `id` process shared its UID but had a different group list and SELinux domain. The Root process did not attempt camera access before the phone became busy. This demonstrates a concrete identity difference, not general impossibility or an equivalent-identity result.

### 6. Tests Required

Run the documented offline JVM callback regressions against the actual `CameraAttempt` and PID/UID validation. Cover success/close, an exception before entry, foreground precondition failure, blocked preflight followed by timeout or interruption, an exception after entry with no callback, callback-before-exception and late error/open callbacks. Compile and verify both disposable APKs and their distinct signers; test a separate ordinary UID's inability to enter the DUMP-protected fixture. On an available, user-authorized device, compare allowed and denied states in both arms, independently read Android permission/flags and AppOps, record device and process evidence, restore the fixture's effective initial state, and verify cleanup only after all requests are known settled. Hardware, privacy, lifecycle, root-context and service failures remain explicit unknowns.

### 7. Wrong vs Correct

Wrong: report target-app CAMERA use because `su` changed the UID, an ActivityManager default says foreground, or `openCamera` returned. Correct: report measured identity dimensions and the actual callback/close result, explicitly mark unknown attribution and unresolved requests, and never promote a comparison to equivalent target identity without evidence for its stated scope.
