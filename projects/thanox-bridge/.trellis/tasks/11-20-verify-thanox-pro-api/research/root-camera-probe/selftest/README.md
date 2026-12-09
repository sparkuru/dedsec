# Synthetic diagnostic instrumentation

This separate target-SDK-35, debuggable package declares no permissions or exported app components. It constructs a synthetic service-specific exception from a local `Parcel`, wraps it in a `SecurityException`, and invokes the actual `CameraAttempt` diagnostic extractor. It does not call `CameraAttempt.run()`, any camera API or a Thanox/Root remote operation; instrumentation startup and result delivery do use Android system services. It reports only the synthetic class, fixed marker, integer code, process identity and reflection status; it does not emit raw messages. A fixed Parcel exception code models the inspected AOSP format, so a different implementation may make the self-test inconclusive.

The test reads private members of its own `CameraAttempt` class to invoke and observe the extractor. It requests no hidden-API exemption itself. AOSP Android 15 instrumentation defaults can permit test API access, so invoke it with `--no-test-api-access` and without `--no-hidden-api-checks`; the copied phone DEX marks the inspected field as a test API. The phone's actual policy and option implementation must still be verified rather than inferred from AOSP. Its instrumentation process and class loader may differ from the real fixture's ordinary or Root-launched processes. A passing synthetic result neither verifies a camera exception nor proves a request's origin or settlement.

Build in the offline container with a previously absent output directory:

```sh
HAKO_NETWORK=none ./hako sh \
  .trellis/tasks/11-20-verify-thanox-pro-api/research/root-camera-probe/selftest/build.sh \
  /app/build/diagnostic-selftest-output
```

Before a device run, explicitly select the authorized xagapro, verify that the exact package is absent for all users including retained package records, inspect the compiled manifest and signer, and ensure there is no existing package to replace. Install the APK for user 0; verify the installed APK hash, the package's user-0 UID and that it is the UID's only package. Invoke its fixed instrumentation with `am instrument -w --user 0 --no-test-api-access` without `--no-hidden-api-checks`. Avoid logcat capture when the command supports `--no-logcat`. Record the actual output and environment. Remove only that task-installed package once instrumentation has ended, then verify its package record and process are gone. A failed, pending or missing result is inconclusive; this test supplies no reason to perform a denied camera open.

The instrumentation result code reports whether the harness completed its reporting path; it does not assert that reflection or diagnostic extraction succeeded. Inspect `direct_reflection`, `diagnostic`, `cause_code` and `marker` individually. `completed_or_skipped` cannot distinguish an extraction that completed with defaults from one that could not start.
