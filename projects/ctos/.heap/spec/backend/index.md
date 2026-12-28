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
| [SSH Config Import, Audit and Identity](./ssh-config-import.md) | Detached/managed CONFIG sources, Include and branch audit, typed resource references and config-first identity selection |

### Credentials and authentication

| Guide | Scope |
| --- | --- |
| [SSH Authentication and Credentials](./ssh-authentication.md) | Password/config/private-key/encrypted-key connections, key associations, private material, certificate facts, KBI, MFA, discovery and method order |
| [Private-key Deletion](./ssh-key-deletion.md) | Exact reviewed bundle removal, retained CONFIG bytes and atomic reimport repair |
| [SSH Manifest](./ssh-manifest.md) | One latest model/writer, explicit key/account metadata and content-based restore review |

### Trust

| Guide | Scope |
| --- | --- |
| [SSH Host Trust](./ssh-trust.md) | Real-parser known_hosts query, exact endpoint row forgetting, source-bound tickets, NEW/CHANGED durable receipt and cancellation ordering |

### Stop, cancellation and ownership

| Guide | Scope |
| --- | --- |
| [SSH Stop, Cancellation and Ownership](./ssh-stop-ownership.md) | Native/terminal STOP admission, session/shared-view cancellation, vault revocation, connector retirement, material admission, result delivery, output cancellation and view-borrow ownership |

### Forwarding and ProxyJump

| Guide | Scope |
| --- | --- |
| [SSH TCP Forwarding](./ssh-tcp-forwarding.md) | LocalForward/direct-tcpip, SOCKS4/4a/5 dynamic and remote tcpip-forward/forwarded-tcpip; loopback-only, STOP and fixture verification |
| [SSH ProxyJump Contracts](./ssh-proxyjump.md) | Declaration, effective route, native channel/relay/child, fixture transfer, retained transport and callback-scoped checks |

### Lifecycle and session behavior

| Guide | Scope |
| --- | --- |
| [SSH Background Session](./ssh-background-session.md) | Service owner, SUCCESS-only retirement, screen-lock cancellation, RAM reconnect hints, notification Stop and Activity reattachment |
| [SSH Session Policy](./ssh-session-policy.md) | Server-alive keepalive, RequestTTY and early channel-output publication |

## Python workbench

| Guide | Scope |
| --- | --- |
| [Python Workbench](./python-workbench.md) | SDK, bundled tools, subprocess, file, and HFTP contracts |
