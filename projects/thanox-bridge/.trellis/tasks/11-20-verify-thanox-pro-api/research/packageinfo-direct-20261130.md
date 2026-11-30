# Ordinary-app PackageInfo comparison on Android 11

## Scope and method

The preceding [shell-only comparison](writable-permission-compatibility-20261130.md) did not independently query `PackageInfo.requestedPermissions` from an ordinary app. This follow-up compared the ordinary-app result and matching `requestedPermissionsFlags` against separately signed fixture manifests and shell package dumps. It used no product UI, explicit permission grant or revoke, AppOps mutation, Thanox operation or Root write.

The designated `rk3568_firefly_aioj` board reported Android 11 / API 30, user 0, fingerprint `Firefly/rk356x/rk356x:11/RD2A.211001.002/lwy07211608:userdebug/release-keys`, Thanox `github.tornaco.android.thanos` `9.6-prc` (`versionCode=3404474`) and a registered `tv_input` service. Five packages under `im.majo.thanoxbridge.test.direct20261130` and the absent control did not exist according to the pre-install package-manager query, including retained uninstalled entries.

The code-free `empty30` and `empty35` targets declared no permissions. `roots30` and `roots35` declared exactly `ACCESS_FINE_LOCATION`, `WRITE_EXTERNAL_STORAGE`, `READ_PRIVILEGED_PHONE_STATE`, `READ_CONTACTS` and `WRITE_CONTACTS`. `aapt dump permissions` verified each signed manifest. The ordinary-app [probe](packageinfo-probe/PackageInfoProbeActivity.java) queried its own identity, those four packages and the absent control, using explicit package visibility queries for the targets. It checked current-user UID, target SDK, non-system and code-free status, shared-UID absence, distinct UIDs and different probe/target signers before reporting the names and corresponding numeric flags. Its [manifest](packageinfo-probe/AndroidManifest.xml) declares an exported activity restricted by `android.permission.DUMP`; shell started it successfully, and other DUMP holders could also launch it. The compiled manifest was independently checked, but denial to an ordinary caller without DUMP was not exercised in this follow-up.

## Successful comparison

In the second run, the targets shared signer SHA-256 `63865546c771e5213835d4c0de4630bbd4b5ef0f11ae4cdf5d393168c5f30428`; the ordinary probe used distinct signer SHA-256 `3fba75ba5f585fe02c524ac8ba75a675057bd589dc8576edc1bbc7712928a954` and UID 10275. Each installed base APK's SHA-256 matched its generated, signature-verified APK before the probe ran.

| Package suffix | Target SDK | User-0 UID | Installed APK SHA-256 | Ordinary-app result |
| --- | --- | --- | --- | --- |
| `empty30` | 30 | 10270 | `4dc52e9be766bfcfb0c33ce70127baf43d59d219b25c899a3063cad6044b1c62` | Requested names and flags both `null` |
| `roots30` | 30 | 10271 | `6275ed83e6439c8198b43d273fd7e62acf1bce96d4da050f3bb50097405baa80` | Eight names and matching flags |
| `empty35` | 35 | 10273 | `736e6a9d61c0d2313059b268acbf4b6ef052228cbdd8598ea12ec3983468aea0` | Requested names and flags both `null` |
| `roots35` | 35 | 10274 | `13dd135078c95688b7491e22e88a9160681ae2b3282519ac981b8d400e849b19` | The same eight names and flags |
| `probe` | 35 | 10275 | `f5889edc649da4777a45ca21bcf263c512a2f1cefc0a0f3ecebe6bdfaed4a762` | Separate ordinary-app caller |

All four `PackageInfo` requested sets matched the corresponding shell package dumps. Each roots fixture returned the five declared permissions plus `ACCESS_COARSE_LOCATION`, `READ_EXTERNAL_STORAGE` and `READ_PHONE_STATE`. Neither returned CAMERA, RECORD_AUDIO or VIBRATE. The shell package query confirmed that the fixed `absent` package did not exist, and the ordinary probe received `NameNotFoundException` for it.

For each roots fixture, `PackageInfo` returned numeric flag 3 for each permission except `READ_PRIVILEGED_PHONE_STATE`, whose flag was 1. The `PackageInfo.REQUESTED_PERMISSION_GRANTED` bit is 2: for the other seven permissions in each fixture it was set, matching 14 independently reported `granted=true` shell states. The two `READ_PRIVILEGED_PHONE_STATE` entries had the grant bit unset; the captured shell package dumps did not contain a separate `granted` line for those entries, so those two states were not independently compared. No explicit grant command was made, and the test does not explain the initial states.

## Initial attempt and cleanup

The first run installed the same manifest shapes with newly generated, different signatures and UIDs. The host's `am start -W` invocation did not return an exit status within the 10-second command yield, so the harness treated the attempt as failed and cleaned up rather than running its automated comparison. A subsequent token-filtered log read showed that the ordinary probe had in fact reached `PASS` with the same permission names and flags. A fresh build and non-waiting start produced the separately verified second run above; the first wait is not counted as a successful harness run.

Both runs hash-matched installed APKs before removing them. Each task-created package was uninstalled, and exact-name and final prefix package queries including retained uninstalled entries were empty. Temporary APKs, build workspaces and signing material were removed; `tv_input` remained registered. The probe source and manifest remain in this task for review and reproduction.

These results cover only the board image, user, target SDKs and manifest shapes described above. They do not establish actual hardware access, all possible permission-addition mechanisms, app updates or split APK behavior, other Android/Thanox versions, or writes to a system-added CAMERA, RECORD_AUDIO or VIBRATE permission. The product's write allowlists and identity checks remain unchanged.
