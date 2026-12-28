# SSH TCP forwarding: LocalForward, DynamicForward, RemoteForward

## 1. Scope / Trigger

The connector opens exactly one channel mode per authenticated `SshNativeSession`:
`direct-tcpip` for LocalForward and SOCKS4/4a/5 DynamicForward, or a remote
`tcpip-forward` listener plus inbound `forwarded-tcpip` channels for
RemoteForward. `SshLocalForwardService` and `SshDynamicForwardService` bind only
to loopback; RemoteForward requests a listener on the remote side and pumps the
first accepted channel to one fixed local target. A channel mode is never mixed
with a shell or jump channel on the same native client.

## 2. Signatures

```c
int ctos_ssh_native_client_begin_forward(struct ctos_ssh_native_client *,
    const char *host, uint32_t port);
int ctos_ssh_native_client_begin_remote_forward(struct ctos_ssh_native_client *,
    const char *bind_host, uint32_t bind_port, uint32_t *assigned_port);
int ctos_ssh_native_client_remote_forward_status(struct ctos_ssh_native_client *,
    uint32_t *port);
```

```java
void SshNativeSession.beginForward(String host, int port);
void SshNativeSession.beginRemoteForward(String host, int port);
int[] SshNativeSession.remoteForwardStatus();
```

## 3. Contracts

- Forwarding requires an authenticated, completed client whose shell phase is
  `DISABLED` or `CLOSED`; the native call promotes the authenticated transport
  before sending the channel request.
- `begin_forward` sends `direct-tcpip` with the exact validated host/port and a
  fixed synthetic originator. Non-ASCII, whitespace, control or over-long hosts
  are rejected before any packet.
- RemoteForward sends `tcpip-forward` with `want_reply`; success accepts the
  assigned port, failure fails the session. Only one remote listener is active
  per native client.
- An inbound `forwarded-tcpip` open is accepted only when a remote listener is
  active and the shell phase is `DISABLED`, `OPENING` or `CLOSED`; every other
  channel-open type is refused.
- Local and dynamic listeners bind loopback by default. The service constructors
  still reject non-loopback unless the product passes an explicit
  `allowExternal` flag, which the connection bridge sets only after the exact
  declaration digest was shown and confirmed for this request. There is no
  remembered or cross-request exposure approval.
- STOP closes the listener, closes every active accepted socket, and shuts down
  workers; each worker then cancels its own channel on the thread that created
  the native session before termination waits. Cancelling a native channel from
  the STOP caller is not equivalent: the session rejects cross-thread I/O and can
  leave the transferred socket open. A single service can own several
  simultaneous connections, so tracking must not collapse them into one "last
  active" handle.
- `DynamicForward` uses one loopback listener that auto-detects SOCKS4, SOCKS4a
  or SOCKS5 from the first client byte, matching OpenSSH. SOCKS4 supports IPv4
  CONNECT and 4a domain names, discards the user identifier, rejects `BIND` with
  failure reply `0x5B`, and never opens a channel for a rejected request. The
  handshake has a bounded read timeout so a stalled client cannot pin a worker
  through STOP.
- A listener whose bind fails must close the not-yet-bound `ServerSocket` before
  reporting failure; otherwise a port conflict leaks a descriptor. OpenSSH
  coalesces identical duplicate declarations, so they do not create a second
  listener or a self-conflict.
- A refused forward channel open (server `PermitOpen`/policy denial or an
  unreachable destination) closes that accepted client socket without delivering
  bytes and does not kill the listener. The manager must retain a stable failure
  code; `failureDetail()` includes the `VaultException` code, not only its
  message.
- RemoteForward success handling follows RFC 4254: the server returns an assigned
  port only when the request used port 0. A fixed port succeeds with an empty
  success payload; the client must keep the requested port and must not require a
  port field.
- Static `LocalForward [bind:]port host:port` parsing is bounded to 32 entries,
  ports `1..65535`, and rejects quotes, `%`, `$`, NUL, extra tokens and
  ambiguous IPv6 forms.

## 4. Product wiring

`SshForwardManager` owns listeners for one live terminal session. Local/dynamic
listeners open a fresh authenticated session per accepted TCP connection through
`SshForwardSessions`; only saved passwords, saved key passphrases, or
unencrypted managed keys may authenticate those sessions. Host-key reviews and
secret prompts fail closed on the forwarding path. RemoteForward keeps one
dedicated authenticated session. The pump owns it and closes its Session wrapper
in a finally block on every exit, including normal Stop. The manager signals
the pump by interrupting it. The active relay loop must observe interruption.
Verify remote listener disappearance while the test process and an independent
control shell are still alive. Process exit can mask a leaked listener.
`SshSessionService` closes the
manager on Stop, screen lock, service release and destroy. The real
`config-forward` sshd fixture verifies a terminal plus LocalForward and
DynamicForward on one configured target.

## 5. Evaluated plan export

`DirectPlan`/`ProfilePlan` wire version 6 carries the final target's evaluated
forwards: type `LOCAL|DYNAMIC|REMOTE`, listen host (with `listen_host_set`), listen
port, connect host and connect port, plus `ExitOnForwardFailure`, `GatewayPorts`
and `ClearAllForwardings`. Versions 1–5 remain parseable with no forwards.
`ClearAllForwardings` exports zero forwards. Streamlocal forwards, remote dynamic
forwarding (single-argument `RemoteForward`) and any forward declared on a
ProxyJump intermediate hop are rejected instead of silently dropped. Host names
are bounded to 255 bytes and ports to `0..65535` (remote listen may be 0);
`LOCAL`/`DYNAMIC` listen ports are `1..65535`.

A missing listen host means the OpenSSH default (`localhost`/loopback unless
`GatewayPorts`); it is not the same as an explicit wildcard. Product exposure
classification and confirmation are separate from this metadata.

## 6. Verification

- JVM: `SshLocalForwardTest`, `SshLocalForwardServiceTest`,
  `SshDynamicForwardServiceTest` (SOCKS4 IPv4, SOCKS4a domain, BIND rejection,
  multiple simultaneous connections and STOP unblocking an incomplete handshake).
- Real Docker sshd: `local-forward`, `dynamic-forward` (SOCKS5 then SOCKS4 in the
  same listener), `remote-forward` modes read the target SSH banner and report
  `cleanup=pass`.
- Real Docker sshd `config-forward`: one configured target declares a
  `LocalForward` and a `DynamicForward`; the terminal session stays live, both
  local entries reach the target SSH banner, and `cleanup=pass`.
- Real Docker sshd `config-forward-duplicate`/`config-forward-failures`:
  coalesced duplicate declarations, IPv6 loopback, listener conflict with
  `ExitOnForwardFailure`, and per-connection policy denial/unreachable
  destination are distinguished from a successful transfer.
- Real Docker sshd `config-remote-forward`: a configured fixed-port
  `RemoteForward` is requested through the product manager after the exposure
  digest is approved; an absent or stale digest is refused before any listener,
  a second remote listener whose port is occupied fails without killing the
  first, and `ExitOnForwardFailure yes` stops and releases the whole set. The
  remote listener relays the target banner and Stop cancels it. The zero-port
  path remains covered by `remote-forward`.
- Host JVM: `SshForwardManagerTest` covers external-listener and remote-listener
  confirmation, `GatewayPorts` exposure classification and bind agreement,
  `ExitOnForwardFailure`, partial failure retention, remote start failure with a
  stable code/detail, and dynamic stop. The service tests also stop two
  simultaneous local/SOCKS connections.
