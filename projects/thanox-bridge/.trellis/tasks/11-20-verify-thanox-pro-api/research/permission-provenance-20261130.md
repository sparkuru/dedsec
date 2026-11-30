# Android permission-list provenance and board verification

## Evidence and change

The previous board investigation found that a signed, target-SDK-35 manifest requesting only `ACCESS_FINE_LOCATION` was reported by Android with both fine and coarse requested permissions. The product reads `PackageInfo.requestedPermissions` and the matching `REQUESTED_PERMISSION_GRANTED` flags; it does not parse the target's signed manifest. Its former heading and empty message described those results as manifest declarations. See `location-device-20261127.md` for the earlier controlled experiment and limits.

The Android section now identifies the list as Android-reported, explains that the system may add compatibility permissions and that other controls such as AppOps may affect actual use, and uses a neutral empty state. The native error for a permission missing from the Android-reported set uses the same provenance. Channel fields, permission membership checks, target identity checks, Thanox behavior and writable allowlists are unchanged. The existing membership guard cannot prove that a permission was explicit in the manifest; the previously tested CAMERA, RECORD_AUDIO and VIBRATE fixtures explicitly declared those permissions, and system-added cases for them were not separately verified.

## Development-board read-only check

On 2026-11-30 the designated `rk3568_firefly_aioj` board reported API 30, user 0, Thanox `9.6-prc` (`versionCode=3404474`) and a registered `tv_input` service. Before installation, the product package and the new fixture prefix were absent even when retained uninstalled packages were queried.

A code-free fixture, `im.majo.thanoxbridge.test.ui20261130.fine`, was generated from the existing fine-location fixture with only the package name changed. `aapt dump permissions` showed only `ACCESS_FINE_LOCATION` in the signed APK. The fixture's SHA-256 was `30729bbabe36455211f4a282b87bf5dd67f9967e96e1716c99da09527e0a7bbd` and its signer SHA-256 was `8b0e4acf9cd90f63e86663ed51c4acf3ce43241a3ddf1e18fada6d0cb47c2abe`; its installed base APK matched. Android assigned it UID 10256. It was installed without an explicit grant command; the package dump reported both fine and coarse granted, with `REVOKE_WHEN_REQUESTED` on coarse. This observation does not identify why those grants were present.

The debug product APK had SHA-256 `678b1b912d14c4f81958edab0ea61164b624a5e0d3f10f42eeb65098cd7fa52c`; its installed base APK matched, its signer differed from the fixture, and it ran as UID 10257. Using the product's exact-package lookup, the detail view displayed the Android-reported-permissions heading and explanation, followed by both fine and coarse location entries. The Thanox section showed both `COARSE_LOCATION` and `FINE_LOCATION` as `仅查看`. No write control was used.

Before and after viewing the detail page, the independent package dump reported the same two grants and flags. The named `COARSE_LOCATION` AppOps query reported UID mode `foreground` both times; `FINE_LOCATION` reported `No operations. Default mode: allow` both times. This is a read-only UI and state check, not a location-use test or a conclusion about effective access from one AppOps result.

## Validation and cleanup

Flutter analysis passed and 38 widget tests passed, including populated and empty results, unavailable Thanox, and a 375-wide viewport with two-times text scaling in light and dark themes. Android unit tests passed 49 cases and Android lint reported 0 errors and 4 existing warnings. The debug APK built offline. Independent agent review found no code blocker and verified that the requested-set membership checks and write allowlists were unchanged; it was not a human review.

The task-installed product and fixture were uninstalled; package queries including retained uninstalled entries returned no matches. The temporary signing key, fixture APK and screenshots were removed, and `tv_input` remained registered. The physical device check used its existing screen and theme; alternate-size and dark-theme coverage came from widget tests.
