# 信任、停止与所有权设计边界

此文记录跨层边界；[父 PRD](../10-08-ssh-terminal/prd.md)、[STOP 准入](../../spec/backend/ssh-stop-ownership.md)、[信任回执](../../spec/backend/ssh-trust.md) 和 [库撤销所有权](../../spec/backend/ssh-stop-ownership.md) 是当前合同来源。写入与祖先撤销的最终方案仍需基于实际代码研究并按既有规范审阅。

- 数据流：请求和 hop 绑定 → 效果准入／实际信任写入 → 原 owner 的回执／不确定结果 → STOP／撤销 → 逐资源结算与释放。
- 区分 Stop 发布、已准入操作排空、持久化确认及物理释放；任何单一标志或 Java 本地拒绝都不单独证明后续阶段完成。
- 写入准入已落到逐回执的 `TrustCommitObserver.admitTrustWrite()`：provider 把它组合进交给信任更新的最终 `EffectGuard`，存储在暂存完成、原子切换前调用 `beforeCommit()`。共享取消先赢时写入被拒（`SSH_CANCELLED`，回执保持未写），写入先赢时仍按 `confirmTrust` 收敛为不确定。该判定是非阻塞快照，不排空原生失效，也不替代确认。[排序梳理](research/trust-stop-write-ordering-20261209.md)。
- 真实错误路径需保留确切角色、视图、token 和回执；只在资源合同明确允许时针对同一 owner 有界续接。
- ProxyJump、转发及公共库子任务分别负责其业务效果；本任务拥有跨层共同顺序与回收合同，综合验收负责设备生命周期汇总。
- 已验证的 JVM 屏障序列（真实 `AppSecrets` 加密与会话，内存存储，NEW 与真实 CHANGED 两条写入路径）和真实 sshd 两处取消：中间 hop 审阅处 Stop 的链路清理，以及两跳已建立后在目标密码提示处取消的逆序清理（三个 sshd 连接均关闭、目标未认证、Java 侧无会话／无提交且描述符释放）。两者均走连接器自身取消与夹具 close，未经过 `SshSessionOwner` 的服务停止／owner 释放。Android 生命周期、真实屏锁、真实服务器与循环路由清理仍未验证。[两跳后取消验证](../../../design/verification.md#20261210-ssh-multi-jump-target-cancel)
