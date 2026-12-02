# Disposable camera identity comparison fixture

These opt-in sources support an Android 15 experiment against the fixed package
`im.majo.thanoxbridge.test.rootcamera20261202`. They are **not** a Bridge feature,
do not request Root themselves, and do not install or run on a device during the
build. The fixture opens and immediately closes a camera without creating a
capture session, requesting a frame, or writing any image or video. An `onOpened`
callback is evidence of a camera connection only; it does not demonstrate that
streaming, capture, or all AppOps checks would succeed. The Android 15 AOSP
boundary and device-specific limitations are in `../root-camera-platform-research.md`.

`CameraProbeActivity` runs as the ordinary target app, starts only once it is
resumed and its window gains focus, and remains visible. It rechecks those
conditions immediately before opening and records any foreground loss it
observes after starting; this check is not atomic with the camera call. Its explicit exported entry requires
`android.permission.DUMP`; this permits shell and other DUMP holders, not an
arbitrary ordinary caller. The separate canary has neither CAMERA nor DUMP and
attempts to launch that entry; it passes an invalid target token so that a
misconfigured boundary cannot trigger a camera operation. Its own exported
entry is DUMP-protected so shell can initiate the check. The operator must also
verify the compiled manifest and a separate UID on the device.

Both APKs are intentionally debuggable disposable fixtures, with backup
disabled and no launcher entry. They must not replace existing packages. Results
are app-private files readable by the shell with `run-as` for the debuggable
fixture. Root or another sufficiently privileged caller can also access them;
they are not a secure channel against privileged software. `RootCameraProbe`
is a fixed-target `app_process` entry, accepting a validated run token and a
camera ID only. It creates no shell commands and reports an error if it cannot
construct and validate a context for the one fixed package and matching UID.
Neither matching package text nor UID proves the caller's Binder/service-side
attribution, process ownership, SELinux domain, or full app equivalence.

## Offline build

Use the project's existing Android SDK 35 and JDK through `hako`. The output
directory must not already exist; its parent must exist. The build generates
two separate temporary signing keys and deletes them with its temporary
workspace after signing. Keep the hashes and signer fingerprints that it
prints; rebuilding makes different signatures.

```sh
HAKO_NETWORK=none ./hako sh \
  .trellis/tasks/11-20-verify-thanox-pro-api/research/root-camera-probe/build.sh \
  /app/build/root-camera-probe-output
```

The outputs are `camera-fixture.apk`, `camera-canary.apk`, and
`root-camera-probe.jar` (the same fixture classes in a dex jar for app_process).
The script compiles against platform 35 with build-tools 35.0.0, checks both
signatures, prints each declared permission set, and prints all artifact hashes.
No device or privileged operation is performed. Preserve the APKs only as long
as needed for the task; no signing key is retained in the output.

## Controlled device operation

This is a procedure for an already authorized, explicitly selected device, not
an automatic install script. Before any install, independently check exact
package absence including retained package records; record device/API/product,
camera availability and privacy state without changing global settings. Install
the fixture and separately signed canary, verify installed APK hashes, their
distinct UIDs, fixed target/user 0, target SDK 35, no shared UID, and each UID's
package membership. Verify the compiled activity's DUMP restriction. Start the
canary from shell with a unique token; read `result-TOKEN.json` through
`run-as im.majo.thanoxbridge.test.rootcamera20261202.canary cat files/result-TOKEN.json`.
Its `security_exception` demonstrates that the unrelated caller was refused;
`start_returned_check_target_independently` is **not** proof of refusal.

For the foreground app arm, start its exact activity with validated extras
`--es token TOKEN` and optionally `--es cameraId CAMERA_ID`. Tokens contain only
`[a-z0-9-]` and are 1–40 characters; camera IDs contain only
`[A-Za-z0-9._-]` and are 1–80 characters. Without an ID, the first sorted ID
reported by CameraManager is chosen. Read the resulting
`files/result-TOKEN.json` via `run-as`; use a new token for every attempt. A
successful foreground baseline needs actual focus/resume observations, no
observed foreground loss during the attempt, and an `on_opened` followed by
`on_closed`; package permission or launch success is not enough. Independently
confirm resumed activity and Android permission/AppOps before each attempt.

For the comparison arm, keep the fixture foreground, verify its target UID,
and stage the dex jar at a unique task-owned device path readable by that UID.
Confirm the staged hash. Invoke the device's measured `su` implementation to
launch `app_process` as that numeric UID, using
`im.majo.thanoxbridge.test.rootcamera20261202.RootCameraProbe TOKEN CAMERA_ID`
as its fixed class/arguments and the staged jar as `CLASSPATH`. Use the same
camera ID as the ordinary arm. The exact `su` flags must be verified against
the installed implementation, and any UID or path inserted into a shell command
must first be constrained to the intended numeric UID and task-owned fixed path.
The root-launched process prints `RESULT` followed by JSON. `LATE` and
`UNRESOLVED` lines are separate settlement evidence, not extra attempts.

Run both arms with the fixture CAMERA permission denied and again with it
granted, using independent Android grant, flag and AppOps reads for every step.
Do not infer that a switched process is foreground because the fixture shares
its active UID. The output records self `/proc` status and the ActivityManager
process importance only when the returned PID and UID match this process. AOSP's
default importance is foreground even when ActivityManager does not find the
calling PID, so an unmatched result is reported as unknown. Package/op-package/attribution values are
context observations, and the service-side caller is explicitly unknown.
Compare real/effective/saved UIDs and GIDs, supplementary groups, capabilities,
SELinux, PID, process name, foreground conditions and outcome independently.

`request_settled=false`, `outcome=timeout`, an absent result, a context failure,
an observed loss of foreground, contradictory callback/exception evidence, or
`UNRESOLVED` is inconclusive. Android can both throw synchronously from
`openCamera` and dispatch a subsequent error or disconnect callback. Any
exception after entering `openCamera`, including `SecurityException`, is
recorded but does not settle the request without a closing callback. An
exception before that entry can settle because no camera open was submitted.
The callback handler remains active after a
timeout and closes a late `onOpened` device; the Activity may additionally emit
`files/late-TOKEN.json`, and the standalone process may emit `LATE`. If no
terminal result and close can be established, do not assume a killed client
canceled service-side work or immediately uninstall/reuse its UID. Wait for
reliable external evidence that the request and camera client have ended. Once
no operation remains unresolved, restore the disposable fixture's effective
initial state, record any permission-flag/AppOps representation differences,
remove only the task-created packages and staged jar, and verify cleanup.

The fixture's timeout is 12 seconds. If a synchronous denial produces no callback,
the foreground process retains its callback thread after that timeout. The
standalone process additionally waits 30 seconds before reporting `UNRESOLVED`;
its callback thread still remains alive. A short quiet period or a client timeout
does not establish cancellation. An operator must obtain independent, specific
evidence that both the request and any camera client have ended before cleanup.

## Offline callback regression

The JVM test uses local Android stand-ins to drive the actual `CameraAttempt`
code through successful closure, foreground loss, exceptions before entry,
exceptions after entry with no callback, a callback before an exception, and
late error/open callbacks. It also checks the PID/UID matching needed before
accepting an ActivityManager importance value. It does not simulate a device,
Android Binder, camera hardware, app lifecycle or a real service hang.

```sh
HAKO_NETWORK=none ./hako sh -c '
  fixture=.trellis/tasks/11-20-verify-thanox-pro-api/research/root-camera-probe
  out=$(mktemp -d)
  trap '\''rm -rf -- "$out"'\'' EXIT
  javac --release 11 -d "$out" "$fixture"/tests/stubs/android/content/*.java \
    "$fixture"/tests/stubs/android/hardware/camera2/*.java \
    "$fixture"/tests/stubs/android/os/*.java "$fixture"/tests/stubs/org/json/*.java \
    "$fixture/ProcessImportance.java" "$fixture/CameraAttempt.java" \
    "$fixture/tests/CameraAttemptTest.java"
  java -cp "$out" im.majo.thanoxbridge.test.rootcamera20261202.CameraAttemptTest
'
```
