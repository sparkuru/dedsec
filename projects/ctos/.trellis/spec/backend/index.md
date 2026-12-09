# Runtime and Android Host Guidelines

ctOS is an Android application with a Flutter UI, a Java host, a small JNI/C
layer, and an APK-bundled Python runtime. There is no off-device backend or
general database. Use these guides for work below the Flutter presentation layer.

Start SSH work at [SSH Guide](./ssh-guide.md): it owns the contract map, the
shared invariants stated once, and the verification budget. The files below are
the detailed contracts; do not restate the shared invariants in them.

## Core runtime

| Guide | Scope |
| --- | --- |
| [Directory Structure](./directory-structure.md) | Ownership of Dart, Java, C, Python, and tests |
| [Host Bridge](./host-bridge.md) | MethodChannel, capability declarations, workers, and native ownership |
| [Persistence](./persistence.md) | Current preferences/files and limits on adding durable state |
| [Error Handling](./error-handling.md) | Typed snapshot states, channel errors, and runtime failures |
| [Logging](./logging-guidelines.md) | Protocol stdout, bounded HFTP diagnostics, and secret-safe logs |
| [Quality](./quality-guidelines.md) | Layer-specific checks and tests |

## Shared vault and authenticator

| Guide | Scope |
| --- | --- |
| [App Secrets](./app-secrets.md) | Shared vault, detached preview/bundle/TOTP/public/typed SSH reads and SSH entry mutation/trust CAS/TOTP mutation, original contexts/owned candidates, final guarded copy, metadata-only AtomicFile guards and atomic/uncertain effects |
| [Authenticator](./authenticator.md) | Strict TOTP input, host-only add tickets with original-budget handoff, scoped image/camera, read admission and guarded publication |

## SSH

### Entry and workflow

| Guide | Scope |
| --- | --- |
| [SSH Guide](./ssh-guide.md) | Contract map, shared invariants, verification budget and writing rules |
| [SSH Development Workflow](./ssh-development-workflow.md) | Implementation first, minimal necessary tests, and independent test handoff |
| [SSH Native Gates](./ssh-native.md) | Supplied-manifest inspection/CSMI, shared key policy, CSCD/readconf, opaque registry, offered-host/NEW review, JNI session, SUCCESS-only PTY/shell/auth |

### Config import, audit and identity

| Guide | Scope |
| --- | --- |
| [Detached SSH Config](./ssh-detached-config.md) | Native supplied file collection, owned CONFIG copies and selected roots; original lifetime and partial-only semantic scope |
| [Managed Detached Config](./ssh-detached-config-managed.md) | Two-phase Java/JNI owner, CSDI single protected source, all actual CONFIG roots and aggregate budgets |
| [CONFIG Audit](./ssh-config-audit.md) | Explicit AUDIT mode, finite all-branch policy, static Include edges/CSCA and direct-reference checks |
| [CONFIG Resource References](./ssh-config-resources.md) | Explicit resource declarations/CSCR, static typed parent references and unresolved obligations |
| [Config Identity Selection](./ssh-config-identity-selection.md) | Config-first profiles, explicit managed-key choice and typed IdentityFile hints |

### Credentials and authentication

| Guide | Scope |
| --- | --- |
| [Password SSH Connection](./ssh-password-connect.md) | Managed trust, transient/explicit saved password, atomic save/forget, proof-bound read and TCP/FD handoff |
| [Config and Private-key Connection](./ssh-key-config-connect.md) | Public derivation, strict native direct plan, SAF memory import, atomic file/identity metadata and key-only connection |
| [Encrypted Private-key Connection](./ssh-encrypted-key-connect.md) | Original encrypted import, phrase/public proof, one-use or saved key phrase, CSASv2/CSKB release and forget |
| [Private-key Deletion](./ssh-key-deletion.md) | Exact reviewed bundle removal, retained CONFIG bytes and atomic reimport repair |
| [Explicit Key Associations](./ssh-key-association.md) | Exact supplied-pair IDs, local sign/verify, certificate subject and strict CSKA |
| [All Private Material](./ssh-private-material.md) | PRIVATE/nonTOTP visits, private self-signing proof, phrase-owner ambiguity and opaque password targets |
| [Certificate Facts](./ssh-certificate-facts.md) | AllCERT numeric/public facts, embedded-signature policy and strict CSCF |
| [Keyboard-interactive Authentication](./ssh-keyboard-interactive.md) | Explicit standalone KBI, challenge/response, one-round ownership and transient answers |
| [MFA Continuation](./ssh-mfa-authentication.md) | Immutable CSASv3, same-owner PARTIAL→KBI/CSAP, config order predicates and genuine config password |
| [SSH Authentication Discovery](./ssh-auth-discovery.md) | Same-session none discovery, server-driven order and bounded PARTIAL stages |
| [SSH Authentication Order](./ssh-authentication-order.md) | Effective enabled method order in v5 plans and protected snapshot binding |
| [SSH Manifest](./ssh-manifest.md) | One latest model/writer, explicit key/account metadata and content-based restore review |

### Trust

| Guide | Scope |
| --- | --- |
| [Host-trust Management](./ssh-host-trust-management.md) | Supplied-body real-parser query, exact endpoint row forgetting, source-bound tickets and proof-failure delivery |
| [SSH Trust Commit Acknowledgement](./ssh-trust-commit-ack.md) | NEW/CHANGED durable receipt, native confirmation and cancellation ordering |

### Stop, cancellation and ownership

| Guide | Scope |
| --- | --- |
| [SSH Native STOP Admission](./ssh-native-stop-admission.md) | Connection-specific STOP CAS at selected effects and non-locking liveness snapshot |
| [SSH Terminal Stop Intent](./ssh-terminal-stop-intent.md) | Local I/O and close-completion admission, deferred port cancellation and fail-closed ownership |
| [SSH Session Cancellation](./ssh-session-cancellation-ownership.md) | Per-session native cancellation, in-flight close joining and exact owner retention |
| [SSH Shared-view Cancellation](./ssh-shared-view-cancellation.md) | Shared lease cancellation, confirmed pre-begin retry and unknown invalidation |
| [Vault and SSH View Revocation](./ssh-vault-revocation-ownership.md) | Local key/epoch and lease admission denial, operation cancel/retire retention and uncertain receipts |
| [SSH Connector Unstarted Retirement](./ssh-connector-unstarted-retirement.md) | Atomic connector create/retire and shared STOP admission |
| [SSH Started Material Admission](./ssh-started-material-admission.md) | STOP ordering for selected connector/key material and saving contexts |
| [SSH Connection Result Delivery](./ssh-connection-result-delivery.md) | Published service owner, factory settlement and at-most-once bridge reply |
| [SSH Terminal Output Cancellation](./ssh-terminal-output-cancellation.md) | Owner/generation-bound data and replay-snapshot admission versus cancellation |
| [SSH View-borrow Ownership](./ssh-view-borrow-ownership.md) | Exclusive native claims and internal Java shared-lease owner |

### Forwarding and ProxyJump

| Guide | Scope |
| --- | --- |
| [SSH TCP Forwarding](./ssh-tcp-forwarding.md) | LocalForward/direct-tcpip, SOCKS4/4a/5 dynamic and remote tcpip-forward/forwarded-tcpip; loopback-only, STOP and fixture verification |
| [SSH ProxyJump Declaration](./ssh-proxyjump-declaration.md) | Ordered explicit hops, original evaluator lifetime and `none` disambiguation |
| [SSH ProxyJump Route](./ssh-proxyjump-route.md) | Same-snapshot effective jump configuration, aggregate budgets and all-or-nothing ownership |
| [SSH ProxyJump Channel](./ssh-proxyjump-channel.md) | Authenticated direct-tcpip channel, next-role binding and capacity |
| [SSH ProxyJump Relay](./ssh-proxyjump-relay.md) | Bounded local stream relay, single owner and close ordering |
| [SSH ProxyJump Child](./ssh-proxyjump-child.md) | Child ownership, checked cleanup, signed-NEW review and bounded extension input |
| [SSH ProxyJump Fixture Transfer](./ssh-proxyjump-fixture-transfer.md) | Test-only exact candidate ownership transfer and revocation |
| [SSH ProxyJump Retained Transport](./ssh-proxyjump-retained-transport.md) | Deepest-first promotion, retained descendant proofs and auth retirement |
| [SSH ProxyJump Callback Proof](./ssh-proxyjump-callback-proof.md) | Exact native child callback scope and receiver-bound sequential checks |

### Lifecycle and session behavior

| Guide | Scope |
| --- | --- |
| [SSH Background Session](./ssh-background-session.md) | Service owner, SUCCESS-only retirement, screen-lock cancellation, RAM reconnect hints, notification Stop and Activity reattachment |
| [SSH Server Alive](./ssh-server-alive.md) | Effective config v4, owner-bound keepalive, ordered replies and timeout |
| [SSH RequestTTY](./ssh-request-tty.md) | Effective config policy, authenticated no-PTY shell and resize behavior |
| [SSH Early Channel Output](./ssh-shell-early-output.md) | Bounded pre-confirmation data, shell-success publication gate and cleanup |

## Python workbench

| Guide | Scope |
| --- | --- |
| [Python Workbench](./python-workbench.md) | SDK, bundled tools, subprocess, file, and HFTP contracts |
