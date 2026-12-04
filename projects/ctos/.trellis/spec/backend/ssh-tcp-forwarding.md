# SSH TCP forwarding: LocalForward, DynamicForward, RemoteForward

## 1. Scope / Trigger

The connector opens exactly one channel mode per authenticated `SshNativeSession`:
`direct-tcpip` for LocalForward and SOCKS5 DynamicForward, or a remote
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
- Local and dynamic listeners must bind loopback. Non-loopback bind addresses
  are rejected in the service constructor; there is no external exposure
  confirmation path and no reuse of an older confirmation.
- STOP closes the listener, active socket and channel, shuts down workers and
  waits for termination; it never retries an already closed resource.
- Static `LocalForward [bind:]port host:port` parsing is bounded to 32 entries,
  ports `1..65535`, and rejects quotes, `%`, `$`, NUL, extra tokens and
  ambiguous IPv6 forms.

## 4. Verification

- JVM: `SshLocalForwardTest`, `SshLocalForwardServiceTest`,
  `SshDynamicForwardServiceTest`.
- Real Docker sshd: `local-forward`, `dynamic-forward`, `remote-forward` modes
  read the target SSH banner and report `cleanup=pass`.
