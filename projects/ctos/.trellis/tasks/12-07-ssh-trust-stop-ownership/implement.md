# 信任、停止与所有权执行计划

执行时直接读取 [父 PRD](../10-08-ssh-terminal/prd.md) 的 Requirements／Acceptance Criteria 和 [ProxyJump 设计](../../../design/ssh-proxyjump.md) 相应状态；这些长文件不能依赖截断的上下文注入。

- [x] 梳理直接和多跳的实际写入、STOP、库失效与角色关闭顺序，分列已确认行为、源码推断和未覆盖情况。[梳理](research/trust-stop-write-ordering-20261209.md)
- [ ] 研究并落地既有合同所需的共同准入／回执及 owner 保留；不将不同资源的未知失败合并为可重试。
  - 已落地：信任写入在存储原子切换前的 `beforeCommit` 用逐回执共享 `Cancellation` 准入；STOP 先赢拒绝（`SSH_CANCELLED`，回执未写），写入先赢仍按 `confirmTrust` 转不确定。mutation／operation、其他逐资源回执与不可重试边界未改。
  - 已补 JVM 切面：`SshSocketOwnershipTest` 4 项固定 adopted native close 失败保留 owner 重试、raw close 失败消费不重试、描述符读取边界与 owner 线程；`SshTcpConnectorTest` 另两项固定连接器 close 对 pending socket 与 detached ownership 的保留重试。变异核对时对应测试均失败，恢复后通过。[验证](../../../design/verification.md#20261210-ssh-socket-ownership-receipts)
- [ ] 以必要的真实 owner／JNI 屏障覆盖已准入效果、独立撤销、创建期失败、确认前后与逆序关闭。
  - 已覆盖：NEW 与真实 CHANGED 的提交入口屏障（停止前后两种顺序）、根 hop 停止后子 hop 写入被拒；真实 sshd 三跳中间 hop 审阅处 Stop 的链路清理；两跳已建立后在目标密码提示处取消的逆序清理（三 sshd 连接关闭、目标未认证、描述符释放）。仍未覆盖：`SshSessionOwner` 服务停止与 owner 释放、真实 JNI 故障注入、Android 生命周期、循环路由清理。
- [x] 和 ProxyJump／转发子任务交换精确资源身份及测试依赖；不得把旧 `inconclusive` 或局部通过扩写为整链通过。[排序梳理](research/trust-stop-write-ordering-20261209.md) 记录了共享 `Ledger.cancellation`、逐 hop 回执与 fixture 身份；转发 listener 边界仍由转发子任务负责。
- [ ] 按测试交接和独立审核约定记录快照、原始失败与范围，再更新相关设计和父任务证据。
