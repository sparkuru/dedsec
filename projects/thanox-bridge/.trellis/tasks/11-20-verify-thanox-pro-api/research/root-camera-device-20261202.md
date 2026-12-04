# Root CAMERA identity comparison on xagapro

## Preparation (in progress)

The user selected the minimal Root/target identity CAMERA investigation on 2026-12-02. The Android 11 board remains in concurrent use and was not touched. Read-only checks found the Android 15/API 35 `xagapro` phone connected, with launcher in the foreground, SELinux enforcing, hardware CAMERA features and `/system/bin/app_process` and `/system/bin/run-as` present. Before installation, the dedicated `im.majo.thanoxbridge.test.rootcamera20261202` fixture prefix and `/data/local/tmp/root-camera-bridge-*` task paths were absent.

The phone's `/product/bin/su --help` identified MagiskSU. An explicitly authorized read-only ADB shell invocation of `su -c "id; cat /proc/self/attr/current"` reported UID/GID 0, group 0 and `u:r:magisk:s0`. This establishes only that ADB shell obtained Root for that invocation; it does not establish that the product app has a Root grant, that a UID switch reproduces an app's context, or that camera access is possible. An initial `su 0 id -Z` attempt was parsed as a MagiskSU option and did not measure the intended identity.

The device reported raw sensor-privacy data for sensor 2 with toggle type 1 and state type 2. Its interpretation has not yet been independently established. A read-only camera-service dump reported five camera devices, an empty active-client list and allowed user 0 at that moment; this does not prove the sensor can be opened or that conditions remain unchanged. At that preflight checkpoint no fixture, permission change, camera open or device-side experiment had occurred in this slice.

## Disposable fixtures

After independent security review and offline callback regressions, the task installed two separately signed, debuggable SDK-35 fixtures. Their packages were absent before installation and their installed hashes matched the reviewed builds. UID package enumeration showed only the named package for each UID:

| Package | UID | Installed APK SHA-256 | Signer SHA-256 |
| --- | --- | --- | --- |
| `im.majo.thanoxbridge.test.rootcamera20261202` | 10248 | `96c13b7e46fae9b37ff7bce89c575a81f8f55c1493661a7187581408957c8082` | `a6395c92083a884058b6722004cdeecd165042d4d7040112d9cea5332b372cef` |
| `im.majo.thanoxbridge.test.rootcamera20261202.canary` | 10249 | `1794863d74c3dd67c39ad6e900ef65f74268f0c2173cb5a0070f0f5a12f8c50c` | `9c7bcb4e43aef05881e69fa9aa5d0031b67568c8d7fb2c84f655ad272d0450d8` |

The target initially reported CAMERA denied, flags `USER_SENSITIVE_WHEN_GRANTED|USER_SENSITIVE_WHEN_DENIED`, and UID AppOps CAMERA `ignore`. At this checkpoint no permission was changed and no camera request was submitted.

The independent canary (UID 10249, without DUMP) attempted to start the target's DUMP-protected Activity with an invalid camera token and recorded `java.lang.SecurityException`; the target camera was not started by the canary. The operator then used `pm grant` on the disposable target only. Android independently reported CAMERA granted and UID CAMERA AppOps `foreground`. At that checkpoint its initial effective denial still needed restoration before cleanup.

## Allowed-state foreground baseline

The ordinary fixture Activity was observed resumed and focused. For token `allowed-app-01`, its PID 11527 reported UID/GID 10248, supplemental groups `9997 20248 50248`, zero effective/permitted capabilities, seccomp mode 2, and SELinux `u:r:untrusted_app:s0:c248,c256,c512,c768`. ActivityManager returned the same PID/UID with importance 100; the package and operation-package context both named the fixture. Camera ID `0` returned `onOpened` followed by `onClosed`, the open call returned and the fixture marked the request settled. It reported no loss of foreground during the attempt. No capture session or image frames were requested. This is an actual successful camera connection/close in this fixture, not proof of streaming or all target applications' behavior.

A separate read-only UID-switch check using `su 10248 -c id` reported UID/GID 10248 but only group 10248 and SELinux `u:r:magisk:s0`. Thus this process already differs from the foreground fixture in groups and SELinux domain, even before the camera comparison. An initial attempted argument order `su -c "id; cat /proc/self/attr/current" 10248` ran the ID command as UID 0 and treated `10248` as a `cat` argument; no camera was invoked. The tested `su 10248 -c id` order must be checked in the actual comparison's own output as well. At that checkpoint the target Activity remained foreground, its CAMERA permission was granted, and its initial effective denial still needed restoration.

The task staged its fixed-purpose dex JAR as `/data/local/tmp/root-camera-bridge-20261202-01/probe.jar`; its device SHA-256 `61cf6e86fed8f9c1724eb935870cbf357e320126c2645b8bc4c79dbdfb70f68c` matched the reviewed artifact. This dedicated directory also needed cleanup once no request remained unresolved.

Before the Root camera arm began, the phone's foreground changed to another project's application. The operator stopped foreground-changing work and requested the user's availability; the user confirmed it was still in use. The ordinary-app camera request had reported `onClosed` and settled, and a camera-service dump showed no active clients before that foreground change. No Root camera request had been launched.

## Restoration, cleanup and remaining work

Without switching the current foreground, the operator revoked CAMERA only from the task fixture. Android again reported the grant false, UID AppOps `ignore`, and the original `USER_SENSITIVE_WHEN_GRANTED|USER_SENSITIVE_WHEN_DENIED` flags; this matches the recorded grant, UID mode and flags, but is not a proof about every possible internal state. The two installed APK hashes and staged JAR hash still matched. Both task packages were uninstalled and the exact staged JAR and its now-empty directory were removed. A package listing including retained records and an exact directory check confirmed absence. The other application remained in the foreground after cleanup.

The Root-launched process was only tested with `id`; it was not used to open a camera. Neither the denied-state actual-app arm nor the allowed/denied Root camera arms were run. The user asked to work on other things while the phone is in use. Do not claim the four-arm comparison or a Bridge Root capability is complete; rebuild/reinstall fresh dedicated fixtures and re-establish the device state when an authorized device becomes available.

## Continuation, 2026-12-04

The phone reappeared with a different ADB endpoint and its foreground remained another application. Read-only checks found no task fixture packages; the user confirmed that the phone was still in use and selected other work. No package install, permission change, Root invocation or camera open was performed on this continuation.

A separate AOSP 15 source investigation found that a synchronous permission denial does not identify whether the camera service rejected a request before creating a client or after initialization and a disconnect attempt. The latter call's return alone does not prove vendor HAL release. The actual phone implementation remains unverified. No device-specific method for settling a denied request without a callback was established; complete the granted comparison first when the phone is available, and defer denied live opens until a defensible device-specific settlement and cleanup plan exists. See `camera-denial-settlement.md`.

The Root entry now reports whether this fixture entered its camera attempt. The open-admission gate also prevents a preflight that outlives a timeout or interrupted wait from subsequently admitting an open when that decision won the lock; a request admitted first remains potentially outstanding. Independent agent review and offline JVM tests covered these paths, late callbacks and the distinction between callback and call completion. These tests do not establish Android Binder or vendor HAL behavior.

An offline Android 35 build produced the following task-local, ignored artifacts. They were not installed on any device; the signed APKs have distinct disposable signers and no signing keys were retained. The fixture APK and Root JAR contain identical `classes.dex` with SHA-256 `aa1e320c389abfc58670533107271337157ad75aa97c9f01029c550d54d54436`. Artifact hashes are:

| Artifact | SHA-256 |
| --- | --- |
| `build/root-camera-probe-offline-20261204/camera-fixture.apk` | `054c62d1585cb46db1472e2365a6438c41063397ec536bd4935d638854078fde` |
| `build/root-camera-probe-offline-20261204/camera-canary.apk` | `6c0b8ea6b7a95674a2a55a29bfd67e5cbc073cd0eb94906a1881ea5c55c93132` |
| `build/root-camera-probe-offline-20261204/root-camera-probe.jar` | `f481b8800fd583f1b0f456abe3d4be3b284808457c82a0840545c30e6da07ca8` |

These temporary outputs can be rebuilt; a rebuild produces new disposable signatures and hashes. The prior local stage from before the admission fix was removed to avoid confusing it with this build. The 2026-12-02 installed fixture and JAR were earlier artifacts whose observations remain limited to the foreground and `id` arms above.
