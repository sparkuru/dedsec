# ctOS Validation Profile

历史证据脱敏重放约定：执行命令前设置 `PROJECT_ROOT` 为项目绝对路径、`EVIDENCE_DIR` 为独立临时证据目录，并重建所列历史夹具；原始机器路径不保留。`PHONE_ADB_SERIAL` / `BOARD_ADB_SERIAL` 须设置为当前授权并确认的目标，`TARGET-PHONE`、`TARGET-BOARD` 与 PHONE / WINDOWS / TEST-CLIENT 地址占位符仅表示设备和 LAN 角色；历史具体标识有意省略，不是当前探测出的连接配置，不能直接用于访问。当前开发板入口见下节；完整历史约定见 [验证记录](../../../design/verification.md)。

- ownership: project-shared
- source: project-authored

## Current development board

User-corrected on 2026-10-13: `BOARD_ADB_SERIAL=192.168.9.14:5555`.
The former `192.168.9.13:5555` entry is obsolete. This current endpoint is
explicit project configuration; historical role placeholders below remain
historical and do not replace it or grant installation authorization.

```bash
BOARD_ADB_SERIAL=192.168.9.14:5555
adb connect "$BOARD_ADB_SERIAL"
adb -s "$BOARD_ADB_SERIAL" shell getprop ro.product.model
adb -s "$BOARD_ADB_SERIAL" shell getprop ro.build.version.sdk
```

Before authorized device work, verify transport and identity; unreachable,
offline, unauthorized or unexpected identity means stop the device action,
not fall back to another online target. Every subsequent command uses
`adb -s "$BOARD_ADB_SERIAL"`. Do not use bare `adb shell` or the obsolete
address. Current task authorization remains required for installation or
state changes; recording this address alone does not establish a device pass.

### Development board unlock credential (test only)

2026-12-09: the user supplied `0000` as the isolated AIO-3568J development
board's unlock credential for ctOS vault or device quick-unlock during
authorized device tests. Treat it as a synthetic test-board value only: never
reuse it for a real account, device, or server, and do not present it as a
product default. Recording it is not authorization for installation, vault
operations, or other device state changes; each still requires the current task
scope.

### Task-owned ADB cleanup

Use an initially unused task-owned server port and explicit `adb -P "$TASK_ADB_PORT"
-s "$BOARD_ADB_SERIAL"` for device commands; server start/stop are local operations.
Stop only that owned server, preserving any shared ADB server. After stop, distinguish
an absent listener from an immediately reusable TCP port:

```bash
ss -ltnp "sport = :$TASK_ADB_PORT"
ss -tan "sport = :$TASK_ADB_PORT"
```

No LISTEN with only transient TIME_WAIT means the daemon has exited, even if an
immediate bind probe fails. Retain the original failure/exit status and subsequent
listener/TCP receipts; do not relabel the first probe as passed. Report listener
absence separately, and claim an empty TCP state only when actually observed.
A remaining LISTEN requires ownership investigation. Never repeat a successful
installation solely because this cleanup probe failed, or kill a shared server
to make it pass. The 2026-11-02 host-trust formal installation records this case in
[verification](../../../design/verification.md#20261102-ssh-host-trust-formal-install).

Record task-owned cleanup intent before invoking a mutating external command: Docker network
creation or ADB reverse may take effect before its CLI times out. Pin the generated network
label and the reverse port's prior absence first. Cleanup is exact and absence-aware: if a
resource exists, require its ownership label; if it is absent, verify absence rather than
claiming any inspect/daemon failure means absent. Remove only the owned reverse and verify its
absence even when remove reports that the listener never existed. Never prune shared resources.

### Exact package absence and installation ownership

On the current Android11 board, `adb ... shell pm path <exact-package>` for an absent package
returns exit1 with **zero bytes**. Normalize only exit0/1 plus byte-empty output, with no timeout,
capture failure or truncation, as this specific command's absence result. A nonempty path requires
exit0 and strict path parsing; nonempty errors, newline-only output, other exit codes and failed
transport never become absence. Keep raw argv/status/output receipts and require current online
target identity first. Do not apply this rule to generic commands.

Record each exact isolated package's prior absence, install intent and reviewed APK identity
before installation. A timeout can follow a successful effect: inspect the installed public APK
hash/signer and distinct expected UID before classifying it owned for cleanup. Mismatch or
unprovable identity does not permit uninstall. Preserve the primary failure even if cleanup
succeeds. Formal before/after public APK/UID/dataDir/version/install-time equality establishes
only public identity; it does not claim a private-vault byte comparison.

## Checks by changed surface

| Surface | Focused check | Wider check when relevant |
| --- | --- | --- |
| Workflow or documentation only | Check links, command spelling, file ownership, and `git diff --check` | No app build or device action implied |
| Flutter or Dart | `./hako flutter analyze` and `./hako flutter test` | `./hako current` for an authorized APK release change |
| Android Java, JNI, Gradle, or manifest | Relevant Flutter checks and `./hako bash -lc 'cd android && ./gradlew :app:lintRelease --console=plain'` | Build/test APK and scoped instrumentation when behavior requires it |
| Native UI | Focused Flutter widget tests for changed screens and states | Manual or instrumented Android check for behavior tests cannot establish |

The source of these commands is `hako`, `README.md`, `pubspec.yaml`, `test/`,
and `design/verification.md`. `./hako current` replaces the ignored current
APK and its checksum; run it only when that output is in task scope. Record
the exact command, date, result, artifact, device environment, and gaps in
the task check evidence and `design/verification.md` when product validation
changes. Prior device results are historical evidence, not a current pass.

For device checks, use the currently authorized target only. Confirm its
identity and pass its serial with every `adb -s` command. Installing an APK,
changing Root or Vector state, and rebooting need authorization within that
task; earlier access does not grant it. Android 11 board and Android 16
phone conclusions remain separate. Native UI visual quality, permissions,
Root or Vector behavior, and hardware-dependent paths may require targeted
human review after automated checks.

Normal and opt-in secrets-fixture variants have different task names. With
`-PctosSecretsUiFixture=true`, use `:app:lintSecretsFixtureRelease`; run normal
`:app:lintRelease` separately with that property omitted. Adding `lintRelease`
to the fixture invocation is ambiguous, not a completed normal-variant check.

The Flutter application remains native, without a Flutter-web build or a
repository Playwright dependency. HFTP now exposes a small browser interface;
use the focused service profile below. Do not apply it to native Flutter UI.

## HFTP browser validation profile

- Mode: development service smoke test, loopback only. The confirmed source
  is `android/app/src/main/python/ctos_tools/hftp.py`; the temporary runner
  creates FileServer with an ephemeral port and a fresh ${EVIDENCE_DIR} share directory.
- Runner: isolated uv environment + Playwright 1.55.0 in
  `${EVIDENCE_DIR}/ctos-hftp-browser-20260927`, using `/opt/google/chrome/chrome`.
  `PYTHONPATH=${PROJECT_ROOT}/android/app/src/main/python PYTHONDONTWRITEBYTECODE=1
  uv run --cache-dir ${EVIDENCE_DIR}/ctos-feedback-uv-cache --offline --no-sync
  browser_check.py` from that directory. The task check
  record identifies the exact runner, hash and screenshot. Recreate temporary
  fixtures before replay if ${EVIDENCE_DIR} has been removed; this is not a persistent
  project CI suite or a production-server test.
- Use a disposable no-login App browser context; block requests outside the
  loopback origin. Verify the configured limit is displayed, upload, encoded
  directory names, nested upload, download, no overwrite, CSP-compatible
  execution, and 375 px layout. Keep optional authenticated CLI compatibility
  in separate Python regressions, including 401 without credentials. Never use
  an existing user directory or expose a real phone library for this smoke test.
- The runner shuts down its server and browser. Android foreground service,
  notification permission and background/stop behavior require separately
  authorized device validation; browser success does not establish those.
