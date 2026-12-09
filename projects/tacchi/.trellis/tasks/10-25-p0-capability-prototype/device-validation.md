# P0 device validation record

Status: **partial device checks passed on 2026-10-26**. After initially reporting successful installation and a scope-selection issue, the user explicitly authorized installation and P0 controlled tests on the connected AIO_3568J. Native UI and selected caller-rejection checks below now have Android execution evidence. Vector injection, authorized host IPC, biometric hardware and TalkBack acceptance remain open; build, widget and JVM results cannot satisfy them.

## Environment to record at execution

Device model, ROM build, Android API/security patch, active Android user, root/Zygisk/Vector versions, installed manager and fixture APK hashes, signing-certificate digests and source revision. Use only the controlled `dev.tacchi.probe` fixture, with no payment-app scope or actual payment data.

Current manager is `im.majo.tacchi`; the former `dev.tacchi.app` can coexist as a separate installation. Disable the old module in Vector before testing the new matched manager/fixture pair, then restart the fixture. Verify editable scope appears for the new module; selecting another app must not imply an implemented adapter. The initial build session found no connected devices; the continuation below used the subsequently connected, explicitly authorized board.

## Required observations

| Scenario | Required observation |
| --- | --- |
| Manager without framework | Manager opens; framework unavailable and host unconfirmed remain distinct; no crash from compile-only module classes. |
| Framework connected, fixture stopped | Connection/API is visible; host is not inferred loaded. |
| Scope and restart | With only the fixture in scope, restart fixture and obtain fresh module acknowledgement. Unscoped package/process receives no probe. |
| Authorized transport | Manager and fixture resolve the expected package, current user and signing identity; valid bounded requests work. |
| Wrong identity | Other package, same-name wrong signature, wrong Android user and ambiguous shared UID are denied. Do not replace user applications to perform this test. |
| Protocol abuse | Wrong target/revision, expired request, duplicate completion and request replay cannot publish success or start another operation. |
| Process restart | Restart either side; prior in-memory authorization is invalid and status becomes unconfirmed/stale until a new exchange. |
| Hardware round trip | Actual key information proves hardware protection and per-operation biometric policy. Two cipher-bound operations complete using host-local synthetic bytes; only non-sensitive outcome reaches manager. |
| Unsupported authentication | No enrolled/available strong biometric or software-only key protection produces unsupported/failure, with no device-credential or software-key fallback. |
| Cancellation/lifecycle | Cancel each prompt, background/rotate/destroy the fixture, expire/revise a request, and deliver a late callback. No successful result survives cancellation or stale state. |
| Cleanup | Only this probe's candidate alias is removed; test buffers are cleared on terminal paths. No stored payment data is touched. |
| UI/accessibility | Small portrait, landscape, large text, dark/light theme and TalkBack retain readable status and reachable controls; errors do not rely on color. |
| Offline/privacy | Inspect packaged manifest and runtime module behavior, including in the injected process; no module-originated networking, raw IPC payload, secret or host-page text appears in diagnostics. |

Record command/action, expected and actual outcome for each scenario. Keep logs bounded to package/version/state/error codes; omit credentials, biometric data, full view trees and unrelated device logs. A skipped scenario stays unverified. P0 remains open until its host/hardware acceptance is demonstrated.

## Executed continuation — 2026-10-26

Authorization: the user selected “使用 AIO_3568J，授权安装并执行 P0 受控测试”. Source baseline is imported commit `8ec6606` on `antitrust`, plus this continuation's corrected instrumentation test. The old task branch `main` is historical and no longer exists locally.

Environment: ADB serial `192.168.9.14:5555`, model `AIO-3568J`, Android11/API30, security patch `2021-10-01`, build `rk3568_firefly_aioj-userdebug 11 RD2A.211001.002 eng.lwy.20230721.161140 release-keys`, Android user0. ADB executes as shell UID2000. Physical display1920×1080, density280, font scale1.0, night mode `no`. Magisk manager30.7/build30700 is installed; root runtime/Zygisk/Vector versions were not established. Task-scoped package listing found no Vector/LSPosed manager; the application itself reports no framework connection. PackageManager advertises no fingerprint/face/biometric/StrongBox feature. These observations do not prove that every hardware or root component is absent.

Installed matching development-signed packages with `adb -s 192.168.9.14:5555 install -r <APK>`: manager debug, fixture debug and instrumentation APK. All three returned `Success`; none was previously found in the scoped package listing. After tests, replaced the manager with the optimized release APK using the same command. The final device retains release manager, fixture and instrumentation packages. No framework installation, scope changes, root modifications or payment-app actions were performed.

| Executed check | Result and limit |
| --- | --- |
| Full runner at original display settings | `OK (3 tests)`: UI status views/scroll/48dp refresh and pause/resume; malformed manager request denied; protocol-valid manager `loaded` request denied without ticket. Identity tests run in the manager process. |
| Narrow portrait720×1280/density320, font1.5, night=yes | UI runner `OK (1 test)`; screenshot reviewed for readable wrapped framework/host evidence. |
| Landscape1280×720/density320, font1.5, night=yes | UI runner `OK (1 test)`; scroll test reaches the refresh control despite limited height. Screenshot reviewed. |
| Optimized release without framework | Explicit Activity launch returned `Status: ok`; screenshot shows framework unavailable, host unconfirmed and probe unverified separately. Release has no `DEBUGGABLE` package flag. |
| Real release refresh | Scrolled to visible control and tapped it. Snapshot time advanced from09:45:05 to09:45:44; unavailable/unknown states remained distinct. |
| Cross-process shell-UID `loaded` and `begin` | Each returned `Result: Bundle[{ok=false}]`, with no ticket fields. This proves denial of this shell caller, not valid fixture IPC or all hostile identities. |
| Display restoration | `wm size reset`, `wm density reset`, font scale1.0 and night=no completed; readback confirms original values and no display overrides. |

Runner commands, after installing the matching debug packages:

```sh
adb -s 192.168.9.14:5555 shell am instrument -w -r im.majo.tacchi.test/androidx.test.runner.AndroidJUnitRunner
adb -s 192.168.9.14:5555 shell am instrument -w -r -e class im.majo.tacchi.DiagnosticsActivityDeviceTest im.majo.tacchi.test/androidx.test.runner.AndroidJUnitRunner
```

The second command ran once per temporary narrow portrait/landscape configuration. Run instrumentation against the debug manager; the final installed non-debuggable release is for the separate release checks. Shell denial commands used `adb -s 192.168.9.14:5555 shell content call --uri content://im.majo.tacchi.probe --method loaded` and the same command with `--method begin`.

Evidence logs: `/tmp/tacchi-p0-device-{baseline,portrait,landscape}.log`, `/tmp/tacchi-p0-device-shell-{loaded,begin}.log`. Screenshots: `/tmp/tacchi-p0-ui-{portrait,landscape,release,release-refresh-before,release-refreshed}.png`. These temporary files were absent when checked on 2026-12-09, so the historical results above cannot be rechecked against the original evidence at those paths. The attempted `dumpsys window windows` focus filter returned no matching rows; the first display-matrix sequence stopped and restored all settings, then resumed successfully. This was a collection-command limitation, not a failed application test.

Remaining: real Vector scope/loading and fresh host acknowledgement; authorized fixture Binder transport; wrong-signature/user/shared-UID callers; live replay/expiry/restart; hardware-backed per-operation round trip and cancellation/cleanup; TalkBack. No biometric prompt or hardware probe was executed because host integration is unavailable. P0 stays `in_progress` with `human-required` review; these prerequisites require a suitable configured device before closure.
