# Compatibility-added permissions on the Android 11 board

## Question and scope

The permission bridge permits certain CAMERA, RECORD_AUDIO and VIBRATE writes when Android reports the corresponding permission in the target's requested set. The existing positive write tests used manifests that explicitly requested those permissions. This investigation checks a bounded set of compatibility additions; it does not establish the result of writing a system-added permission or prove that every reported permission was declared explicitly.

## Device and system configuration

On 2026-11-30 the designated `product:rk3568_firefly_aioj` board reported Android 11 / API 30, user 0, fingerprint `Firefly/rk356x/rk356x:11/RD2A.211001.002/lwy07211608:userdebug/release-keys`, Thanox package `github.tornaco.android.thanos` `9.6-prc` (`versionCode=3404474`), and a registered `tv_input` service. The installed `/system/etc/permissions/platform.xml` had SHA-256 `8ff52d39a889ed14fe903459597858c487c9c52178dc4951c41bcd399c48db35`.

The readable permission and sysconfig directories under `/system`, `/system_ext`, `/product`, `/vendor`, `/odm` and mounted APEX packages were searched for `<split-permission>` elements. The matches were in `platform.xml`: fine location adds coarse location; write external storage adds read external storage; and privileged phone state adds phone state. Other entries concerned contacts/call log, background location and media location for older target SDKs. None of these matched entries named CAMERA, RECORD_AUDIO or VIBRATE as a new permission. This file scan does not establish that every possible ROM or framework mechanism for adding permissions has been enumerated.

## Code-free fixture observations

Four new code-free fixture APKs were installed one at a time for user 0. The two `empty` manifests requested no permissions. The two `roots` manifests requested exactly `ACCESS_FINE_LOCATION`, `WRITE_EXTERNAL_STORAGE`, `READ_PRIVILEGED_PHONE_STATE`, `READ_CONTACTS` and `WRITE_CONTACTS`; none explicitly requested CAMERA, RECORD_AUDIO or VIBRATE. Each APK's manifest permissions were checked with `aapt dump permissions`, its signature was verified, and its installed base APK SHA-256 was checked against the generated APK. No explicit permission grant, revoke, AppOps or Thanox write was made.

| Fixture suffix | Target SDK | User-0 UID | APK SHA-256 | Android `dumpsys package` requested permissions |
| --- | --- | --- | --- | --- |
| `empty30` | 30 | 10258 | `0272ac47f57fdc537dd6744455f00546fb77e0f4ef93b3a293475fc17e2d2eb0` | None reported |
| `roots30` | 30 | 10259 | `1f0b94a6cf42c02eb3090317dd4b1f55fb5c29bd1cb3f3b934e591f7ccf858e7` | The five requested entries plus `ACCESS_COARSE_LOCATION`, `READ_EXTERNAL_STORAGE` and `READ_PHONE_STATE` |
| `empty35` | 35 | 10260 | `f18ab35a6e1d7346b8279fbd91918dc6836bab59e2497d9149f843403384fa8b` | None reported |
| `roots35` | 35 | 10261 | `845d07b842aad4c9c1d415d3f2567c2ae37ced56d9fca7c7c102a98bd80f2431` | The five requested entries plus `ACCESS_COARSE_LOCATION`, `READ_EXTERNAL_STORAGE` and `READ_PHONE_STATE` |

All permission names in the table are in the `android.permission` namespace. The packages were named `im.majo.thanoxbridge.test.compat20261130.<suffix>` and shared the temporary fixture signer SHA-256 `3332b0ea52b02fa1dfc968a07595b857f718f9bcb8dec3adb1e5a56c0c6bb455`. The added coarse, read-storage and phone-state entries provide positive controls for the tested permission set. Neither roots fixture's reported set contained CAMERA, RECORD_AUDIO or VIBRATE. This observation is from the shell's package dump; this experiment did not independently query `PackageInfo.requestedPermissions` from an ordinary app or exercise the product UI.

## Cleanup and limits

Before installation, package-manager queries including retained uninstalled entries found none of the four exact package names. Each installed APK was hash-matched before uninstalling; exact package queries and a final prefix query including retained entries found none afterward. The temporary build workspace, APKs and signing key were removed. `tv_input` remained registered.

These observations cover this board image, the tested target SDKs and the two manifest shapes only. They do not cover every manifest, app update, split APK, permission-addition mechanism, Android version, ROM or the historical Android 16 phone. They do not verify permission flags, effective hardware access, or writes involving a system-added CAMERA, RECORD_AUDIO or VIBRATE permission. The existing writable allowlists and identity checks are unchanged; no location write is enabled.
