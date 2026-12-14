# 转发子任务设计边界

本文件记录任务边界；产品需求以 [父 PRD](../10-08-ssh-terminal/prd.md) 为准，现有实现及合同以 [转发规范](../../spec/backend/ssh-tcp-forwarding.md) 与 [研究](../10-08-ssh-terminal/research/forwarding-product-wiring-20261206.md) 为准。此拆分不批准新的产品决策。

- 数据流：有效 config → 转发计划与暴露摘要 → 本次确认 → 连接／服务 owner → listener 与受限转发 session → Stop 及回收。
- 真实远端监听范围由服务器决定；新会话或配置变化不得沿用旧确认。新增 SOCKS4 须遵循既有受管 SSH 通道和失败关闭规则。
- 并发资源须以实际 owner 追踪，包含握手尚未结束、连接正在建立及已有活动通道；待验证的单 socket 引用疑点不视为已证实。
- 转发连接使用现有明确选择的可复用凭据，并与公共库锁定、逐跳身份、host key 及 Stop 语义协作；不得将一次性秘密延长到监听周期。
- 修改前记录行为基线；不满足已确认合同则失败关闭，并保留可回退到已知版本的源码与证据，不改用户已有配置或信任数据。

## 2026-12-09 进展：配置驱动 RemoteForward 固定端口

- 真实 sshd `config-remote-forward`：目标 config 声明固定端口 `RemoteForward 127.0.0.1:15086`，曝光摘要确认后 manager 启动服务器监听，客户端读取目标 banner；Stop 后端口拒绝连接。
- 发现并修复 native 固定端口缺陷：RFC 4254 只在请求端口为 0 时返回分配端口；原实现无条件读取，导致固定端口成功回复被当作错误。现记录请求端口，仅端口 0 读取载荷。证据见 [验证](../../../design/verification.md#20261209-ssh-config-remote-forward)。
- `SshForwardManager` 保留远端 pump 失败原因供 `failureDetail()`。仍开放：GatewayPorts／非 loopback 远端绑定、服务器范围展示、设备。

## 2026-12-09 进展：服务器拒绝与目的地不可达

- 真实 sshd `config-forward-failures`：`127.0.0.1:22227` 被目标 `PermitOpen` 拒绝，`127.0.0.1:22228` 允许但无监听；两次本地连接均被关闭且读不到 banner，目标日志分别出现 `request was denied` 与 `connect_to ... failed`。
- manager 保持 listener 存活并记录失败；`failureDetail()` 现对 `VaultException` 输出 `code: message`，夹具断言 `SSH_FORWARD_OPEN`。证据见 [验证](../../../design/verification.md#20261209-ssh-forward-denied-unreachable)。
- 仍开放：非 loopback 外部可达、会话中途撤销、RemoteForward 服务器策略、设备生命周期与转发失败的产品界面（当前范围无独立管理界面）。

## 2026-12-09 进展：重复声明、IPv6 loopback、端口冲突

- 真实 sshd `config-forward-duplicate`：相同 `LocalForward` 被合并为一条计划；`[::1]:15082` 可绑定并转发；预先占用的 `127.0.0.1:15083` 在 `exitOnForwardFailure` 否时记录 `failed` 并保留 2 个监听，是时 `start()` 抛错并关闭全部监听。Stop 后两个自建端口均拒绝连接。
- 首轮夹具的关闭后 socket 残留检查失败，定位为 `SshLocalForwardService`／`SshDynamicForwardService` 在 `ServerSocket.bind` 失败时未关闭未绑定的 socket；两处已修复。证据见 [验证](../../../design/verification.md#20261209-ssh-forward-config-duplicate-ipv6)。
- 仍开放：非 loopback 外部可达（夹具容器仅 loopback）、服务器拒绝／目的地不可达、RemoteForward 设备路径、Android 生命周期。

## 2026-12-14 结项评估

- 当前快照定向回归通过：转发相关 JVM 49 项（8／5／7／2／2／25）、`ssh_key_config_test.dart` 61 项，以及真实 sshd 产品夹具七种转发模式（local／dynamic／remote／config／duplicate／failures／remote fixed-port）全部 `cleanup=pass`；同轮 `REFERENCE_COMPARE 78/0`。证据目录 `build/product-jump-20261214-forwarding-ac23b/`。
- 逐项矩阵见 [AC 证据矩阵](research/ac-evidence-matrix-20261214.md)。AC1–AC4、AC6 已闭合；AC5 的 Android 生命周期已由[综合验收计划](../12-07-ssh-terminal-final-acceptance/research/device-acceptance-plan-20261210.md) D5／D6／S2 承接；非 loopback 外部可达与真实服务器转发属额外／综合边界。未发现需扩大产品范围的缺口。
- 本轮补了并发 Stop、Remote 启动失败与 `GatewayPorts` 分类 JVM 回归；Remote 失败曾暴露 `ExecutionException` 包装丢失原错误码，`SshForwardManager` 现解包 listener 自己的失败。真实夹具另验证旧／空暴露 digest 被拒绝，以及 RemoteForward 失败隔离与 `ExitOnForwardFailure` 回收。
- 独立复验：测试单 `20261214T070252Z-subq-savant-ssh-forwarding-closeout` 的 `attempt-20261214T070700Z-subq-savant` 在固定快照 `486f56b` 三项全部 pass；主 agent 核对 pinned 输入、350 文件前后清单与证据后批准。任务可归档。

## 2026-12-09 进展

- `SshDynamicForwardService` 在同一 loopback 监听器按首字节分派 SOCKS4/4a/5；SOCKS4 支持 IPv4 CONNECT、4a 域名、USERID 丢弃、BIND 拒绝（`0x5B`）与 30 秒握手超时。
- `SshDynamicForwardService`／`SshLocalForwardService` 的 Stop 改为关闭全部活动 socket、取消全部 channel；此前单 `activeSocket`／`activeChannel` 的静态并发疑虑已修正，未完成握手可在 Stop 时立即解阻。
- JVM 定向 10 项与真实 sshd 产品夹具（SOCKS5 后 SOCKS4 读取目标 banner）通过；证据见 [验证](../../../design/verification.md#20261209-ssh-socks4-stop)。
- 仍开放：非 loopback 的真实外部可达性、Android Service／锁屏／Doze 与真实账号；重复声明／IPv4／IPv6 已由本轮后续夹具覆盖。
