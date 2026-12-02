# Cross-application permission configurations

## Scenario: cross-application permission configurations

### 1. Scope / Trigger

This contract covers locally saved application selections and operation rules, plus their explicit preview and sequential application. The xagapro mixed and deny-only flows and restoration limits are in `.trellis/tasks/11-20-verify-thanox-pro-api/research/cross-app-device-20261202.md`.

### 2. Signatures

The app-private method channel `im.majo.thanox_bridge/profiles` exposes `load()` returning `{document: String?, durabilityUncertain: bool}` and `save({data: String})` returning success or an error. The document is JSON `{version: 1, profiles: [...]}`; each profile contains `name`, `targets` (`package`, `user`) and `rules` (`code`, `name`, `permission`, `runtime`, `mode`). The native store limits the UTF-8 document to 262144 bytes; the Dart decoder limits each list to 200 entries and checks names, types and duplicates. `ProfileBatchRunner` in `lib/permission_profiles.dart` executes previewed targets using `PermissionBatchRunner` and the existing permissions channel. `prepareSelectedAppProfilePreview(profile, selected, resolve, read)` creates a transient one-target preview for an app selected in its detail view.

### 3. Contracts

Storage is app-private with Android backup disabled. A saved package/user pair and operation code are preferences, not authority or proof of installation identity. Re-resolve each package and take fresh identity and operation snapshots for every preview; display current package, user, UID, state, requested mode and availability. Match operation code, name, permission, runtime flag and currently allowed mode; native identity, shared-UID, profile and allowlist checks remain mandatory. Previewed missing, unsupported or unreadable items can be skipped only after being shown; saving and editing do not submit permission writes.

After explicit application, process targets sequentially and revalidate each frozen snapshot through the single-app runner. A new read/write failure, stale identity or state, mismatch, provisional or uncertain result, or observed interruption stops all later submissions. Show per-target/per-rule outcomes; a target's confirmed result is its final-read snapshot, not a global atomic guarantee. Already submitted work may still finish and prior changes are not automatically rolled back.

The detail-screen configuration chooser reads saved rules without saving or changing the persisted target group. Its transient profile contains exactly the selected package/user. Compare the fresh resolved package/user/UID and installation token with the detail snapshot before opening the preview; changed identity requires returning to refresh details. The existing batch runner rechecks the preview before writing, and native checks remain authoritative. If the chooser is no longer the current route when an asynchronous preview read finishes, do not open a new preview; a popped route may remain mounted during its exit animation. This protects navigation intent but cannot make identity verification atomic with a Binder write.

SharedPreferences `commit()` can fail after its process cache changes. A process-scoped serialized store reports `durabilityUncertain` until a later save succeeds or a new process reads persisted data. A failed save blocks actions using the old UI list until reread succeeds; a same-process reread does not prove disk persistence and must retain the warning. The user can retry saving the reread current configuration. A missing `document` field is invalid, while an explicit null means no document.

### 4. Validation & Error Matrix

| Condition | Result |
| --- | --- |
| Missing storage response fields, invalid JSON/version, duplicate entries or oversized document | Report a load error; do not replace the stored data with an empty list |
| Save fails after an attempted commit | Report uncertain storage; block stale-list actions until reread; retain the durability warning until successful save or fresh process |
| Saved package missing, read fails or requested operation/mode unavailable at preview | Show the affected item as unavailable/skipped; the user may explicitly apply other previewed items |
| Selected app's resolved package/user/UID or fresh installation token differs from the detail snapshot | Reject the selected-app preview and require a fresh detail view; do not save the transient target or submit a write |
| The user leaves the selected-app chooser while preview preparation is pending | Do not push the completed preview after the chooser ceases to be the current route |
| Operation metadata conflicts with an edited saved rule | Show the old rule and require removal or a replacement before saving |
| Target identity, state or allowed mode changes after preview | Existing preflight rejects the affected target and the cross-target runner stops later submissions |
| A submitted write or final read fails, times out, mismatches or remains provisional | Report the actual uncertainty/mismatch and stop later submissions; do not claim cancellation or rollback |

### 5. Good / Base / Bad Cases

A mixed configuration may select CAMERA foreground and VIBRATE ignore; a target without VIBRATE is explicitly skipped. A deny-only configuration may leave an already-denied CAMERA unchanged and verified. A stored rule cannot enable location or any other unverified mode merely because another target or an old version supported it.

### 6. Tests Required

Test storage round trips, bounds, missing fields, explicit null, invalid JSON/version, duplicates, uncertain commit with an already-updated cache, page recreation and successful retry. Test exact-package selection with a filtered catalog, metadata conflicts, previewed missing/unsupported/read-failed items, mixed and deny-only configurations, changed targets/states, partial success, timeout, duplicate submission and backgrounding during a pending write. For the detail-screen path, assert no storage save, no write before explicit apply, a single selected target even when absent from the saved group, stale UID/user/token rejection before and after preview, all-unsupported behavior, and no preview after navigating back. Device coverage must use dedicated fixtures, independent Android grant/flag and AppOps reads, effective restoration and verified cleanup. The xagapro normal paths were exercised; board cross-app behavior, a real hung write and a real lifecycle interruption remain unverified.

### 7. Wrong vs Correct

Wrong: treat a saved profile, successful same-process reread or a prior target's final read as proof that every selected application is current and durably configured. Correct: report persistence uncertainty, preview current installations and capabilities, revalidate before each write, and present each target's result as a time-bounded observation.
