# Runtime and Android Host Guidelines

ctOS is an Android application with a Flutter UI, a Java host, a small JNI/C
layer, and an APK-bundled Python runtime. There is no off-device backend or
general database. Use these guides for work below the Flutter presentation layer.

| Guide | Scope |
| --- | --- |
| [Directory Structure](./directory-structure.md) | Ownership of Dart, Java, C, Python, and tests |
| [Host Bridge](./host-bridge.md) | MethodChannel, capability declarations, workers, and native ownership |
| [Persistence](./persistence.md) | Current preferences/files and limits on adding durable state |
| [App Secrets](./app-secrets.md) | Shared vault, detached preview/bundle/TOTP/public/typed SSH reads and SSH entry mutation/trust CAS/TOTP mutation, original contexts/owned candidates, final guarded copy, metadata-only AtomicFile guards and atomic/uncertain effects |
| [Authenticator](./authenticator.md) | Strict TOTP input, host-only add tickets with original-budget handoff, scoped image/camera, read admission and guarded publication |
| [SSH Development Workflow](./ssh-development-workflow.md) | Implementation first, minimal necessary tests delegated to user-arranged sessions, and independent Codex review |
| [SSH Native Gates](./ssh-native.md) | Actual supplied-manifest material inspection/CSMI and shared key policy, partial-only outcomes; declaration catalog/CSCD and separate effective readconf/Options; opaque registry; actual offered-host/NEW review and19sessionJNI; SUCCESS-only PTY/shell/auth, QEMU and separate Android evidence |
| [Detached SSH Config](./ssh-detached-config.md) | Native supplied file collection, owned CONFIG copies and selected roots; original lifetime, unchanged live adapter, partial-only semantic scope |
| [SSH ProxyJump Declaration](./ssh-proxyjump-declaration.md) | Native ordered explicit hops, original evaluator lifetime, `none` disambiguation and no connection grant |
| [SSH ProxyJump Route](./ssh-proxyjump-route.md) | Same-snapshot effective jump configuration, aggregate budgets and retryable all-or-nothing ownership; no transport grant |
| [SSH TCP Forwarding](./ssh-tcp-forwarding.md) | LocalForward/direct-tcpip, dynamic SOCKS5 and remote tcpip-forward/forwarded-tcpip channels; loopback-only services, STOP and fixture verification; product config wiring remains separate |
| [SSH ProxyJump Channel](./ssh-proxyjump-channel.md) | Authenticated direct-tcpip channel, next-role binding and nine-role capacity; explicit retention is separate and no product bridge exists |
| [SSH ProxyJump Relay](./ssh-proxyjump-relay.md) | Provisional bounded local stream relay, single owner and close ordering; no child or product authority |
| [SSH ProxyJump Child](./ssh-proxyjump-child.md) | Child ownership, checked cleanup, signed-NEW fixture review, idle snapshot and bounded extension input; product review, trust-write and credential authority remain separate |
| [SSH ProxyJump Fixture Transfer](./ssh-proxyjump-fixture-transfer.md) | Test-only exact candidate ownership transfer and revocation; no native-generation or trust-write authority |
| [SSH ProxyJump Retained Transport](./ssh-proxyjump-retained-transport.md) | Deepest-first native jump promotion, exact retained descendant proofs, auth retirement and shared-owner limits |
| [SSH View-borrow Ownership](./ssh-view-borrow-ownership.md) | Exclusive native claims and internal Java shared-lease owner; retryable release and linear-pointer limits |
| [SSH Shared-view Cancellation](./ssh-shared-view-cancellation.md) | Shared lease cancellation, confirmed pre-begin retry, unknown invalidation and close/revoke ownership |
| [Vault and SSH View Revocation](./ssh-vault-revocation-ownership.md) | Local key/epoch and real lease admission denial, checked native outcomes, operation cancel/retire retention, exact owner and uncertain store receipts |
| [SSH Session Cancellation](./ssh-session-cancellation-ownership.md) | Per-session native cancellation, in-flight close joining and exact owner retention |
| [SSH Trust Commit Acknowledgement](./ssh-trust-commit-ack.md) | NEW/CHANGED durable receipt, native confirmation, cancellation ordering and in-flight screen-lock result |
| [SSH Terminal Output Cancellation](./ssh-terminal-output-cancellation.md) | Owner/generation-bound data and replay-snapshot admission versus cancellation; listener completion limits |
| [SSH Terminal Stop Intent](./ssh-terminal-stop-intent.md) | Local I/O and close-completion admission against STOP, deferred port cancellation and fail-closed ownership; creation and independent cleanup remain separate |
| [SSH Native STOP Admission](./ssh-native-stop-admission.md) | Connection-specific STOP CAS at selected effects and non-locking STOP liveness snapshot; independent revocation remains separate |
| [SSH Connector Unstarted Retirement](./ssh-connector-unstarted-retirement.md) | Atomic connector create/retire and shared STOP admission, with exact outer-owner retention |
| [SSH Started Material Admission](./ssh-started-material-admission.md) | STOP ordering for selected connector/key material, credential prompts and saving-context ownership |
| [SSH Connection Result Delivery](./ssh-connection-result-delivery.md) | Published service owner, factory settlement, uncertain receipts and at-most-once bridge reply attempt |
| [SSH ProxyJump Callback Proof](./ssh-proxyjump-callback-proof.md) | Exact native child callback scope, receiver-bound JNI sequential checks and no effect grant |
| [Managed Detached Config](./ssh-detached-config-managed.md) | Two-phase Java/JNI owner, CSDI single protected source, all actual CONFIG roots and aggregate budgets; retryable cleanup and partial-only output |
| [CONFIG Audit](./ssh-config-audit.md) | Explicit AUDIT mode, finite all-branch policy, real static Include edges/CSCA and actual parent direct-reference checks; partial-only |
| [CONFIG Resource References](./ssh-config-resources.md) | Explicit resource declarations/CSCR, static typed parent references and unresolved context/cwd/key-loading obligations |
| [Explicit Key Associations](./ssh-key-association.md) | Exact supplied-pair IDs, fixed local sign/verify, certificate plain subject, strict CSKA and partial-only owner/lifetime |
| [All Private Material](./ssh-private-material.md) | Full PRIVATE/nonTOTP visits, private self-signing proof, v1 phrase-owner ambiguity and opaque password targets |
| [Certificate Facts](./ssh-certificate-facts.md) | AllCERT numeric/public facts, embedded-signature policy, strict CSCF/unsigned u64 and explicit trust/context limits |
| [SSH Manifest](./ssh-manifest.md) | One latest model/writer, explicit key/account metadata, protected TOTP input and content-based restore review |
| [Password SSH Connection](./ssh-password-connect.md) | Real managed trust, default transient/explicit saved Account password, atomic save/forget, proof-bound selected read, TCP/FD handoff and operable UI |
| [SSH Background Session](./ssh-background-session.md) | Service owner, SUCCESS-only retirement, screen-lock cancellation and cleanup finalization, RAM reconnect hints, manual fresh connection, exact notification Stop and Activity reattachment |
| [SSH Server Alive](./ssh-server-alive.md) | Effective config v4, owner-bound encrypted keepalive, ordered replies, timeout and lifecycle boundaries |
| [SSH RequestTTY](./ssh-request-tty.md) | Effective config policy, authenticated no-PTY shell, success gate and resize behavior |
| [SSH Authentication Order](./ssh-authentication-order.md) | Effective enabled method order in v5 plans, legacy unknown and protected snapshot binding |
| [SSH Authentication Discovery](./ssh-auth-discovery.md) | Same-session none discovery, server-driven method order, bounded PARTIAL stages and one-use credential prompts |
| [SSH Early Channel Output](./ssh-shell-early-output.md) | Bounded pre-confirmation data, shell-success publication gate and failure cleanup |
| [Config and Private-key Connection](./ssh-key-config-connect.md) | Real public derivation, strict native direct plan, SAF memory import, atomic file/identity metadata and actual key-only connection |
| [Config Identity Selection](./ssh-config-identity-selection.md) | Config-first profiles, explicit managed-key choice and typed IdentityFile hints; old strict modes and graph compatibility |
| [Encrypted Private-key Connection](./ssh-encrypted-key-connect.md) | Original encrypted import, actual phrase/public proof, one-use or atomic saved key phrase, exact CSASv2/CSKB release and forget |
| [Private-key Deletion](./ssh-key-deletion.md) | Exact reviewed bundle removal, retained CONFIG bytes, absent-identity refusal and atomic reimport reference repair |
| [Host-trust Management](./ssh-host-trust-management.md) | Supplied-body real-parser query, exact endpoint row forgetting, source-bound tickets, and KEX/first-factor proof-failure delivery |
| [Keyboard-interactive Authentication](./ssh-keyboard-interactive.md) | Explicit standalone KBI, method-aware challenge/response, original one-round ownership, transient answers and config policy; Android acceptance remains separate |
| [MFA continuation](./ssh-mfa-authentication.md) | Immutable CSASv3, same-owner PARTIAL→KBI/CSAP, config order predicates and genuine config-password; local APK closure and authorized board runtime passed, human/broader targets separate |
| [Error Handling](./error-handling.md) | Typed snapshot states, channel errors, and runtime failures |
| [Logging](./logging-guidelines.md) | Protocol stdout, bounded HFTP diagnostics, and secret-safe logs |
| [Quality](./quality-guidelines.md) | Layer-specific checks and tests |
| [Python Workbench](./python-workbench.md) | SDK, bundled tools, subprocess, file, and HFTP contracts |
