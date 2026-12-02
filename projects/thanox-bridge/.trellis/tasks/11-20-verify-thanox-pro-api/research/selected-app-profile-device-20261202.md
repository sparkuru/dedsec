# Selected-app profile on Android 15

## Scope and fixtures

On 2026-12-02 the user selected applying an existing local permission configuration to a newly selected app and had authorized independent testing on the `xagapro` phone. The Android 11 board remained in use and was not operated. The phone reported Android 15/API 35, Thanox Pro `9.4-row`/3395991 and the `tv_input` service. The product package and dedicated fixture prefix were absent before installation, including retained package records.

Two code-free SDK-35 fixtures were independently signed. Fixture A declared CAMERA and VIBRATE; fixture B declared only CAMERA and was installed only after a configuration containing A had been saved. They had distinct UIDs and Android's UID package query returned only the named fixture for each UID. The installed APK hashes were checked against the generated artifacts, and checked again before removal:

| Package | UID | APK SHA-256 | Signer SHA-256 |
| --- | --- | --- | --- |
| `im.majo.thanoxbridge.test.profile20261202.a` | 10245 | `389e2ea8a57e73863213b6d773ff200513fa95f072a1c1d8f65e52e52decc4a5` | `8cbab6b34485312ded07aadb3ad337885df205131078254d78fb382b342585fa` |
| `im.majo.thanoxbridge.test.profile20261202.b` | 10247 | `f1af8c86580c0548bf0da5d49ff77d15d29b5754d8c2be892c6dd486daa2a0d1` | `b0b5077f1423a79b2e5cbd756f01ab614e71a3de997ac5cb85029a0d941f6caa` |
| `im.majo.thanox_bridge` | not recorded | `3d1e99a27d9051867fd7d91f4b6b9d559ee1eb9a2eade233b47fc69c0c4a0ae0` | debug build |

Initially Android reported CAMERA denied with UID AppOps `ignore` on both apps. A's VIBRATE permission was granted and its AppOps query had no entry with default `allow`; B did not declare VIBRATE and its query also had no entry with default `allow`. Both CAMERA permission flags initially contained `USER_SENSITIVE_WHEN_GRANTED|USER_SENSITIVE_WHEN_DENIED`.

## Product flow and independent readback

In the product UI, a local configuration named `TargetTest` was saved with A as its sole target and rules CAMERA `ALLOW_FOREGROUND_ONLY` and VIBRATE `IGNORE`. Independent AppOps reads confirmed that saving had not changed A. Only then was B installed and selected via exact-package search. Its detail screen opened the new saved-configuration chooser, which identified B and stated that the saved group would not change. The preview listed B's current identity, CAMERA as available and VIBRATE as unsupported and to be skipped. Before applying, independent CAMERA AppOps reads still reported `ignore` for both A and B.

After explicit application, the product reported B/CAMERA confirmed in its final read and B/VIBRATE not executed. Android independently reported B/CAMERA granted, UID AppOps `foreground` and package AppOps `allow`; B/VIBRATE remained no entry/default `allow`. A's CAMERA remained denied/UID `ignore`, and A/VIBRATE remained no entry/default `allow`. Reopening the configuration editor showed A as the only saved target, with both original rules unchanged.

The product's single-operation control then returned B/CAMERA to `DENY`. Its refreshed UI reported denial; Android independently reported the grant false and UID AppOps `ignore`. Restoration was effective but not representation-exact: B's permission flags additionally contained `USER_SET|USER_FIXED`, and the package-level CAMERA `allow` entry remained. A's recorded grant states were unchanged.

## Review, cleanup and limits

An independent `trellis-check` agent reviewed identity, target scoping, persistence, concurrency and failure behavior. It reproduced and fixed an async navigation race in which a popped chooser could still open a preview during its exit animation, and added controlled regressions for that race, replacement after preview, and all-unsupported rules. The complete Flutter suite passed 124/124, Flutter analysis passed and the offline debug build completed. Tests use a 1.5 text scale; an actual screen-reader session was not performed.

After the product reported completed results and restoration, all three task-installed packages were removed; exact-package checks including retained records showed none remaining and `tv_input` remained present. The B signing key and task-local generated fixture directory were removed. The original A temporary directory was no longer present after the tool runtime restarted; no claim of secure erasure is made.

This verifies the normal selected-app path only on this phone/version and the stated fixtures. It does not establish native Thanox template compatibility, physical permission use, atomic identity checking, a real hung write or interruption during a real write. The separate Android 11 board batch remains unverified.
