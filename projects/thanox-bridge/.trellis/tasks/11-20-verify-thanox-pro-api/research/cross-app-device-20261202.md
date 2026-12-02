# Cross-application configurations on Android 15

## Scope and preparation

On 2026-12-02 the user selected cross-application permission configurations and authorized independent use of the `xagapro` phone while the development board remained in use. The phone reported Android 15/API 35, user 0, Thanox Pro `9.4-row`/3395991 and the `tv_input` service. The user reports Pro activation; this was not independently verified. Before installation, the product and the dedicated fixture prefix were absent, including retained package records.

Two separately signed, code-free SDK-35 fixtures and the debug product were installed. Their installed APK hashes matched the local artifacts, and Android's UID package lookup returned only the named fixture for each target UID:

| Package | UID | Declared permissions | APK SHA-256 | Signer SHA-256 |
| --- | --- | --- | --- | --- |
| `im.majo.thanoxbridge.test.multi20261202.a` | 10242 | CAMERA, VIBRATE | `5c6ca6c29da1155efcd694a7d5366506dbe37db9b472b951d17a92eded7f6266` | `9b4449976c92c8ae8b44b0aa0b150da1d509ba90b84e855e5382cd5c1cea078d` |
| `im.majo.thanoxbridge.test.multi20261202.b` | 10243 | CAMERA | `a502cfbe08ad6268d7ffc83f16e9f7b30e3885b48ca62ab85a13b91859551649` | `dd0c76954e2e1e0a6e35251f58015dd32df632c840894524af0ce1f89323cb1c` |
| `im.majo.thanox_bridge` | 10244 | Product | `63bb9aba63096dfecb1c60022b8a02c4bb09eacd21aaddc1e7ed817b69380522` | `18ada7daad59c2ffa155147636bb89d7e00d6a60d7b5b94f958cdd17361d878b` |

Initially Android reported CAMERA denied on both targets, with UID AppOps `ignore` and `USER_SENSITIVE_WHEN_GRANTED|USER_SENSITIVE_WHEN_DENIED` flags. A's VIBRATE permission was granted; both named VIBRATE AppOps queries showed no entry and default `allow`.

## Configuration and observed changes

The product selected both targets by exact package name without loading the app catalog. A named configuration containing CAMERA `ALLOW_FOREGROUND_ONLY` and VIBRATE `IGNORE` was saved; independent AppOps reads showed no change from saving. After force-stopping and relaunching the product, the configuration still showed two applications and two operations. The preview identified the current package, user and UID, showed A/CAMERA, A/VIBRATE and B/CAMERA as available, and showed B/VIBRATE as unsupported and to be skipped.

After the explicit apply, the product displayed final-read confirmation for A/CAMERA, A/VIBRATE and B/CAMERA, and an unexecuted unsupported result for B/VIBRATE. Independent Android reads showed CAMERA granted on both targets with UID AppOps `foreground` and package AppOps `allow`. A/VIBRATE remained granted with `REVOKED_COMPAT` and UID/package AppOps `ignore`; B/VIBRATE remained no entry/default `allow`.

An edited recovery configuration requested CAMERA `DENY` on both and A/VIBRATE `ALLOW_ALWAYS`. All three supported items received final-read confirmations; B/VIBRATE remained skipped. Android independently reported both CAMERA grants denied with UID AppOps `ignore` and A/VIBRATE granted/allow. Effective initial states were restored, but representation was not exact: both CAMERA permissions gained `USER_SET|USER_FIXED` and explicit package AppOps `allow` entries, and A/VIBRATE gained a package `allow` entry.

The product then exercised a deny-only configuration: CAMERA `DENY` for both and VIBRATE `IGNORE` for A. The two already-denied CAMERA selections were reported unchanged and verified; A/VIBRATE was confirmed, and B/VIBRATE was skipped. Independent reads showed A/VIBRATE UID/package AppOps `ignore` with `REVOKED_COMPAT`, both CAMERA UID modes still `ignore`, and B/VIBRATE still no entry/default `allow`. A final configuration restored A/VIBRATE to `ALLOW_ALWAYS`, with product confirmation and independent Android readback; both CAMERA grants remained denied. The test configuration was deleted through its confirmation dialog.

## Review, cleanup and limits

The implementation agent identified and fixed a saved-rule metadata conflict that could be displayed as no change while still being saved. Independent agent review then found and fixed a stale in-memory profile list after an uncertain save and an invalid storage response missing its document field. A process-scoped persistence-uncertainty signal now survives page recreation; same-process rereading is not treated as proof of disk persistence. Tests cover these paths, pre-apply read failures, cross-target failures, timeouts and lifecycle interruptions with controlled callbacks. The full Flutter suite passed 112/112 before two additional storage-boundary tests were added; the final focused profile suite passed 14/14 and Flutter analyze passed. Android unit tests passed 54/54, lint reported 0 errors and 5 warnings, and the offline debug build passed. The new lint warning is the optional `UseKtx` suggestion; no additional dependency was added.

All four product batches returned completed per-item results before recovery or removal. Immediately before uninstall, the three installed APK hashes were checked again. Both fixtures and the debug product were then uninstalled and confirmed absent including retained entries; `tv_input` remained present. Temporary signing keys were deleted after APK creation. These results cover this phone/version and these specific fixtures, not physical hardware use, atomic cross-app changes, exact rollback, a real hung Thanox call, or a lifecycle interruption during a real write. The separate Android 11 board batch remains unverified.
