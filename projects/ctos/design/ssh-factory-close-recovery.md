# SSH 工厂关闭后的安全恢复研究

状态：2026-11-30 起分阶段实现。当前已实现**精确“未开始”关闭回执**与终端同 owner 有界续接；普通未知结果仍保守保留 owner，真实生产路径、JNI 故障顺序和逐资源未知矩阵尚未验证。本页接续 [SSH 接管档案](handoff-ssh-terminal-client.md) 和 [首次取消与关闭的当前实现](verification.md#20261127-ssh-first-cancel-close)，不改变已有关闭或取消合同。

## 2026-11-30 已实现的最小切片

- `SshCleanupNotStarted` 是绑定精确资源对象的 `VaultException` 子类，代码仍为 `SSH_SESSION_CLEANUP`；它不是通用重试许可。
- `SshNativeSession.close()` 仅在“跳板 child 仍持有父会话”“同一 owner 的 close 已在进行”“独立取消/收尾仍在进行”等未执行任何 native 关闭或释放的检查点抛出该回执；`terminalCloseUnconfirmed`、未知取消和未知 callback 清理仍是普通未确认失败。
- `SshSharedPublicView.close()` 仅在未 seal、仍有 session 借用、另一 close 正在进行或共享取消处于可重试态时抛出该回执；此前 close 失败、取消正在失效/撤销或取消未确认仍是未确认失败。
- `SshTerminalSession.NativePort.close()` 用精确 port 身份包装该回执；`Port.closeRetryable()` 只接受绑定本 port 的回执。terminal 在共享 STOP 已完成且自身取消已结算后，最多重试同一 port close 三轮；已确认的 session 链和工厂资源由既有幂等阶段跳过，任一未知结果立即保留 owner。预算耗尽后发布 `SSH_TERMINAL_CLEANUP_PENDING` 并保留原 owner。
- 普通异常、超时快照或仅凭异常码不授予重试；工厂内部 STOP 与外部 Stop 的首因显示顺序未在本切片改变。
- 新增 `SshCleanupRetryable`：native session close／tombstone 与 native callback close 在既有资源契约允许原 owner 重试时声明可重试；lease、shared view、managed provider 的粘性未知、`LinkageError`、取消未知和 role/view 失败不转换。terminal 接受绑定本 port 的两类回执并仍限制三轮。
- 真实 `SshPasswordConnector.close()` 的合成 TCP 阶段故障已由 JVM 测试覆盖：首次关闭保留 `tcp`、发布内部 STOP 并抛错，第二次关闭重试成功。[记录](verification.md#20261130-ssh-connector-close-synthetic)。该测试不是真实 SSH session 或 callback／native JNI 故障。

仍未实现：`SshTcpConnector` 的非 native 阶段、`SshPublicFileLease`、trust/role 等其他逐资源的“未开始/已确认/未知”回执；真实生产故障路径和 Android 生命周期验证。工厂内部 STOP 与外部 Stop／屏锁／service 的原因位已分离，外部原因在内部 STOP 之后仍可见；失败结算、重试准入与独立库失效的完整共同排序仍未完成。

后续 OpenCode 的 terminal JVM 测试增加了 fake Port 的迟到 Stop 场景；另一次历史 fake 夹具先有 4 项失败，最终 32 项通过但首次失败时的测试源码缺失。两者都没有构造真实 `SshPasswordConnector.close()` 的取消回调、可恢复的精确资源回执或 completion CAS 两侧竞争，不能证明本页方案或关闭该问题。[独立审核](verification.md#20261130-opencode-independent-review)。

## 当前问题

`SshTerminalSession.NativePort.close()` 先关闭 session 链，再调用工厂资源的 `close()`；真实 `SshPasswordConnector.close()` 首先调用自己的 `cancel()`，并发布同一连接的共享 STOP。terminal 若在该次 close 准入后看到 STOP、随后 close 抛错，会保留未确认的 owner，不重试端口。这也覆盖内部自行发布 STOP 后的资源错误，因此某些本来可恢复的清理可能一直停留。代码位置：`SshTerminalSession.java` 的 `NativePort.close`／`recordPortCloseFailure`，`SshPasswordConnector.java` 的 `cancel`／`close`。

当前不能仅按异常码解除保守状态：`SshSharedPublicView.close()` 的 `SSH_SESSION_CLEANUP` 同时涵盖 source 关闭尚未开始及先前关闭失败等不同状态；`SshPublicFileLease.close()` 将未确认的 native destroy 报为 `SSH_FILE_VIEW`；`SshTcpConnector.close()` 的异常本身不证明对应描述符仍未消费。即使单次关闭尚未开始，重复整个 `SshPasswordConnector.cancel()` 也可能再次触及已执行的其他取消步骤。线程身份、`active()` 快照或捕获 `VaultException` 都不是重试许可。

`VaultSession.lock()` 是独立失效入口：在已附着 lease 的 `active()` 为 false 时，它不会再次调用该 lease 的 `revoke()`，仍可能继续 vault 局部失效和 native effect 顺序。因此，仅监听 lease 的 `revoke()` 不能证明整个关闭尝试期间没有独立锁库或失效。具体覆盖和安全排序仍需设计，不把读取 `active()` 当作外部动作已经发生。

## 待完成的最小合同

以下是需要继续证明和实现的方向，不是已经授予重试的规则。当前最小切片覆盖第 1、3、4 项中 terminal→port 的精确未开始／资源声明可重试回执、阶段跳过和有界续接，并已分离内部／外部 STOP 的原因位；第 2 项的失败结算与重试准入、第 5 项真实生产路径及其余逐资源回执仍未完成：

1. 在原 terminal 的同一 owner 上，为每次 factory close 绑定精确的连接 `Cancellation`、terminal、connector、已确认的 session 链与本次尝试；旧回执、其他连接或尚未确认的 chain close 均不能授权后续清理。
2. 内部 close 发起的 STOP 与外部 Stop／屏锁／service 拒绝及独立 vault 失效要有可区分、原子排序的证据；外部事件即使发生在内部 STOP 之后也不能被现有首个 STOP 位吞掉。保留首因显示语义，失败结算和后续重试准入均需同一有效顺序。
3. 对实际可能需要恢复的资源，在其原所有权与原同步点下区分“未开始”“已确认完成”和“结果未知”；只对绑定精确对象的明确未开始结果允许原 owner 有界续接。JNI begin／end、destroy、描述符及其他效果一旦结果未知，不根据异常码、重试次数或时点快照重复。
4. 已确认完成的 chain close、内部取消及每个已完成资源阶段不能重复；内部取消回调重新进入 owner 时不能把自己误判成外部事件，也不能忽略真正并发到达的外部事件。锁不得跨 JNI、阻塞的资源关闭或外部回调。
5. 先确认至少一个真实生产路径会出现可区分且能被解决的未开始结果，再选定最小实现；当前共享 view 的 `pending` 拒绝能否在正常已关闭链后发生尚无证据，不能为证明进度而只接通永不使用的分支。

## 验证边界

由用户安排的测试执行方在当前授权范围内使用确定性屏障，分别检查内部 STOP 先后、内部 STOP 后外部 Stop／屏锁／锁库、已确认未开始、begin／end 或 destroy 未知、逐阶段失败和同一 owner 的预算耗尽；记录源快照、执行线程、实际 JNI 调用计数与 owner／资源状态。需要真实资源或特定线程的测试不能由 fake Port 的通过结果代替；Android Service 和设备仍需单独授权与证据。

当前可复核的定向 JVM 结果及其报告缺口见 [2026-11-30 审核](verification.md#20261130-ssh-handoff-review)。
