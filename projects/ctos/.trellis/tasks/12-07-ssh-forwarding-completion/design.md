# 转发子任务设计边界

本文件记录任务边界；产品需求以 [父 PRD](../10-08-ssh-terminal/prd.md) 为准，现有实现及合同以 [转发规范](../../spec/backend/ssh-tcp-forwarding.md) 与 [研究](../10-08-ssh-terminal/research/forwarding-product-wiring-20261206.md) 为准。此拆分不批准新的产品决策。

- 数据流：有效 config → 转发计划与暴露摘要 → 本次确认 → 连接／服务 owner → listener 与受限转发 session → Stop 及回收。
- 真实远端监听范围由服务器决定；新会话或配置变化不得沿用旧确认。新增 SOCKS4 须遵循既有受管 SSH 通道和失败关闭规则。
- 并发资源须以实际 owner 追踪，包含握手尚未结束、连接正在建立及已有活动通道；待验证的单 socket 引用疑点不视为已证实。
- 转发连接使用现有明确选择的可复用凭据，并与公共库锁定、逐跳身份、host key 及 Stop 语义协作；不得将一次性秘密延长到监听周期。
- 修改前记录行为基线；不满足已确认合同则失败关闭，并保留可回退到已知版本的源码与证据，不改用户已有配置或信任数据。

## 2026-12-09 进展

- `SshDynamicForwardService` 在同一 loopback 监听器按首字节分派 SOCKS4/4a/5；SOCKS4 支持 IPv4 CONNECT、4a 域名、USERID 丢弃、BIND 拒绝（`0x5B`）与 30 秒握手超时。
- `SshDynamicForwardService`／`SshLocalForwardService` 的 Stop 改为关闭全部活动 socket、取消全部 channel；此前单 `activeSocket`／`activeChannel` 的静态并发疑虑已修正，未完成握手可在 Stop 时立即解阻。
- JVM 定向 10 项与真实 sshd 产品夹具（SOCKS5 后 SOCKS4 读取目标 banner）通过；证据见 [验证](../../../design/verification.md#20261209-ssh-socks4-stop)。
- 仍开放：重复声明／IPv4/IPv6、非 loopback 的真实外部可达性、Android Service／锁屏／Doze 与真实账号。
