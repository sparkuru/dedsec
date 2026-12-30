# Android Host Bridge

Use the Android host as the sole owner of Android APIs, Root operations,
foreground services, URI grants, subprocess lifetime, and JNI handles. Flutter
requests named operations through `ctos/native`; it does not call platform
APIs directly.

## MethodChannel boundary

- `MainActivity.call` routes service operations to `HftpBridge`, file
  operations to `ToolFiles`, short Python jobs to `PythonRunner`, and snapshot
  or PTY methods to explicit cases. Add new methods at this boundary and their
  typed Dart wrapper in `lib/workbench/api.dart` or the corresponding domain
  API.
- Validate arguments and state at the host boundary. Use stable error codes
  (`PARAMETERS`, `BUSY`, `PYTHON`, `FILES`, `CTOS`) for rejected calls; do not
  convert invalid input into a successful empty value.
- Run blocking work on its owning executor. Complete Flutter
  `MethodChannel.Result` callbacks on the main thread. Do not block the UI
  thread with process, file, network, or Root work.
- Keep the JSON strings used by the Python workbench protocol distinct from
  maps used by ordinary MethodChannel methods; update both sides and tests when
  changing a wire shape.

## Capability and lifetime ownership

- On `ctos/apps`, keep APK import I/O separate from app inventory and the
  watchdog. An external provider can block while querying, opening or reading.
  End the matching request before asynchronously closing its resources. Ignore
  late results and clean only the files owned by that request. Pass a snapshot
  token, never a caller-supplied installation path, to the install methods.
- Treat provider length as an estimate. Check actual bytes and available space
  during the copy. Test unknown length, stalls, cancellation and replacement
  through both picker and external intent paths.
- Declare a fixed operation and requirement with `ToolExecutionContext` before
  using privileged behavior. A declaration is not authorization. The HFTP
  Root adapter is limited to `hftp.networkRelay`; never pass Python a generic
  Root handle, shell, or filesystem access.
- `PythonRunner` owns one short job, its task ID, cancellation, output bounds,
  and process cleanup. Persistent HFTP is owned by `HftpService`, not by a
  Python workbench job.
- `HftpService` owns only the process, relay, network callback, locks, and
  notifications it created. Stop and failure paths must release/reap those
  resources; do not kill by port or process name.
- PTY is a separate user-started App or Root session. `Pty` owns the JNI
  descriptors/process pair; preserve serialization and close/reap behavior.
  In `pty.c`, prepare child inputs before `fork` and do not call back into the
  Java VM from the child.
- `HftpTreeBroker` and `HftpDocuments` use system-issued SAF grants. Do not
  infer filesystem paths from a URI or elevate file operations through Root.

Reference files: `MainActivity.java`, `ToolExecutionContext.java`,
`RootOperationAdapter.java`, `PythonRunner.java`, `HftpService.java`,
`Pty.java`, and `pty.c`.

## Application management

- MainActivity binds AppManagerBridge to the dedicated `ctos/apps` channel.
  Keep the StandardMessageCodec fields aligned with `lib/app_manager/api.dart`.
  Version codes are 64-bit integers. A missing permission grant is distinct
  from a removed declaration.
- Treat VIEW, INSTALL_PACKAGE and picker URIs as untrusted. Keep both intent
  actions on the same preview path. Ignore caller-supplied installer identity
  and automatic-install extras. Import a bounded private snapshot.
  Never accept a path or install command from a caller. Only explicit confirmation
  may submit its current token. Preserve nonce and session checks on callbacks
  and match the callback URI scheme in the registered filter.
- The `apps.install` Root operation checks the host-owned session and streams
  the verified snapshot to the current user. It must never escalate a picker,
  query, or external intent on its own. Test doubles cannot certify real Root.
- Probe VIEW and INSTALL_PACKAGE independently without launching either. Match the resolved component against
  current-user candidates, distinguish known choosers from unknown proxies, and
  report install permission separately. A match cannot prove a saved preference.
- Keep `apps.permission` separate from installation. Recheck current user, UID,
  package version and update time, declaration, eligibility and expected grant
  before each change. Read the grant back. Test shell adapters must constrain
  the target to the test fixture and restore its state.

### APK routing and ColorOS configuration

- Scope. Use the current Android user and the same example content URI and APK MIME for both actions.
- Methods. `apkHandlerStatus` returns the existing VIEW fields and an `installRequest` map. `apkEnhancement` accepts `inspect`, `enable`, `restore` or `restoreLegacy`.
- Payload. Each probe carries `state`, nullable `candidate` and nullable `label`. Keep `canInstall` and `enabled` separate at the top level.
- Failure handling. Missing install data maps to unknown. Preserve the other result on probe failure. Cleanup-only builds reject enable.
- Cases. Exact new and old bytes with safe metadata yield `owned` and `legacy` respectively. Foreign content, unexpected metadata and links yield conflict. Never normalize XML before matching.
- Assertions. Pin both sample digests, reject cross-version restore, recheck the staged file and exercise split routing and old replies. See design/verification.md#via-xml1230.
- Pitfall. A matching file cannot prove effective routing. Recheck both actions after first unlock and verify the source application separately.
