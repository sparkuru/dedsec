# 信任写入、Stop 与资源所有权排序梳理（2026-12-09）

本文件对应 [任务执行计划](../implement.md) 的第一步：以源码为准，梳理直接连接和多跳链中“信任实际写入、持久化回执、取消／屏锁／服务停止、角色与视图关闭”的实际顺序，并区分已确认行为、仅源码推断和尚未覆盖的情况。合同来源是 [Stop 与所有权](../../../spec/backend/ssh-stop-ownership.md)、[主机信任](../../../spec/backend/ssh-trust.md) 和 [ProxyJump](../../../spec/backend/ssh-proxyjump.md)；本文件不新增合同，只记录现状与缺口。

## 结论摘要

1. **确认与写入回执已经和共享 STOP 单点排序，写入本身此前没有。** `trustCommit.cancellation.confirmTrust(...)` 在 `CANCELLED | STOP_REQUESTED` 时失败，因此“写入已提交、确认前 Stop”稳定收敛为 `VAULT_COMMIT_UNCERTAIN`；但写入前的最后准入只看角色存活（`role.requireBound()`／`requireActive()`），而角色要等连接清理阶段才关闭，所以 Stop 已发布、原生失效仍在排空时，一个新的写入仍可能启动。
2. **多跳共用同一份取消与回执账本。** `TrustCommitState.Ledger.cancellation` 被根跳和全部 child hop 共享，hop 的审阅邮箱、凭据安装和回执确认都使用这同一个 `Cancellation`；因此“祖先 Stop”等于整条链的同一个 STOP 位，不存在逐跳独立授权。
3. **本轮补齐的最小切片：写入准入。** 在 provider 的最终效果 guard 上增加 `admitTrustWrite()`，由共享 `Cancellation.admitTerminalIo()` 在存储的 `beforeCommit()`（暂存完成后、原子切换前）判定；STOP 先赢时拒绝本次写入，回执保持 UNWRITTEN，不产生“可能已提交”的不确定结果。写入已经越过的情形仍按原合同转未知。
4. **仍未覆盖：** 3 跳中间 hop 的 Stop、Android 生命周期和真实服务器；本轮用真实 sshd 夹具补了中间 hop 审阅处 Stop 的链路清理证据（见验证记录）。

## 实际顺序（直接连接）

1. `SshSessionOwner` 从 `Factory.trustCancellation()` 取到连接级 `Cancellation`；密码连接器返回的就是 `TrustCommitState.Ledger.cancellation`（`SshSessionOwner.java` 构造函数；`SshPasswordConnector.trustCancellation()`）。
2. Stop、屏锁、服务启动失败都会先 `markStop` 再 `cancel(...)`：`STOP_REQUESTED` 在进入监视器之前发布，原生失效 `beginJumpEffectInvalidation` 在监视器内执行（`SshSessionOwner.Cancellation.markStop/cancel`）。
3. `SshPasswordConnector.cancel()` 在 STOP 发布后只清理提示邮箱、临时凭据和 mutation 上下文；角色、视图、registry 仍在 `close()` 中按“session → tcp → callback → handoff → trust → role release → view → registry”的顺序关闭。因此 STOP 与角色失效之间有可观察窗口，这个窗口正是写入准入必须自己判定的区间。
4. 信任写入的实际链路：native 回调 `onNativeHostKey` → `SshManagedKnownHostsProvider.write(...)` → `SshVaultAdapter.updateTrust(...)` → `AppSecrets.updateTrust(...)` → `store.commit(envelope, quick, guard)`。`VaultStore.commit` 先写暂存文件并 `fsync`，随后调用 `guard.beforeCommit()`，成功后才 `finishWrite` 做原子切换。
5. 回执确认：native 完成 KEX 后 `confirmNewNativeCompletion()`／`confirmChangedNativeCompletion()` → `TrustCommitState.confirm(kind)` → `Cancellation.confirmTrust(receipt, scope)`。`confirmTrust` 与 STOP 在同一位上原子判定；失败即 `VAULT_COMMIT_UNCERTAIN`，vault 随后锁定。
6. 角色/视图关闭与确认的交叉：确认使用 `role.publishBound` 把元数据发布与角色关闭、视图撤销排序；provider 在 `newInvalidated`／`changedInvalidated` 置位后释放锁，确认不能越过失效。

## 实际顺序（ProxyJump 多跳）

1. `createJumpConnection` 只创建一份 `sharedView`、一个 `SshRoleRegistry` 和一份 `trustCommit`；每个 hop 依次 issue 角色，child hop 通过 `parent.commit.forNextHop(next, view, admission)` 得到新回执，所有回执共享同一 `ledger.cancellation`。
2. `prepareJumpCallback` 把 `hop.commit.cancellation` 传给该 hop 的主机审阅邮箱；`SshHostKeyReviewMailbox` 的 ticket 安装、resolve 和交付都在邮箱监视器内用 `admitTerminalIo()` 判定。因此祖先 Stop 后，后续 hop 的审阅和凭据安装被拒。
3. 每个 hop 完成 KEX 后立即 `confirmChangedNativeCompletion()`／`confirmNewNativeCompletion()` 并检查 `trustCommit.publicationUncertain()`；任一 hop 写入未确认，整条链按不确定处理。child hop 确认写入后抛 `SSH_JUMP_TRUST_SAVED`，要求重连而不是在旧视图继续。
4. 本轮之前的行为缺口：hop 的 `provider.write(...)` 期间，guard 只包含 `request.requireTrust(...)`／`requireChangedTrust(...)` 和角色存活，不包含共享 STOP。Stop 在审阅通过后、写入提交前到达时，写入仍会提交，随后确认失败 → `VAULT_COMMIT_UNCERTAIN`。结果保守，但违反了“STOP 之后拒绝新准入效果”的可观察顺序。

## 本轮实现

- `SshManagedKnownHostsProvider.TrustCommitObserver` 增加 `admitTrustWrite()`，默认空实现，保持既有测试观察者和 fixture 语义。
- `SshManagedKnownHostsProvider.trustWriteGuard()` 把 `commitObserver.admitTrustWrite()` 放进 `check()` 和 `beforeCommit()`；NEW 与 CHANGED 两条写入路径都传入该 guard。`AppSecrets.updateTrust` 会把该 guard 组合进最终 `boundGuard`，因此判定点覆盖“暂存完成、原子切换之前”。
- `SshPasswordConnector.TrustCommitState.admitTrustWrite()` 使用共享 `Cancellation.admitTerminalIo()`，拒绝时抛 `SSH_CANCELLED`。这是非阻塞快照，不建立跨线程锁，也不替代 `confirmTrust` 的原子确认：STOP 在判定之后、切换之前到达时，写入仍可能完成，按既有规则转为不确定。
- 拒绝发生在写入前，provider 的 `persisted` 仍为 false，回执保持 UNWRITTEN，`publicationUncertain()` 为 false；不锁库、不产生假确认。

## 已确认 / 推断 / 未覆盖

**源码确认**

- 共享 STOP 的发布先于原生失效监视器，`admitTerminalIo()` 不等待该监视器。
- 回执确认与 STOP 在同一原子位上排序，写入已提交但未确认时报告不确定。
- hop 的审阅邮箱、child admission、回执账本都绑定同一 `ledger.cancellation`。
- 角色在 `SshPasswordConnector.close()` 的清理阶段才释放；`cancel()` 不立即关闭角色。
- 存储的 `beforeCommit()` 位于暂存与 `finishWrite` 之间，抛错会 `failWrite` 丢弃暂存。

**源码推断（未用运行时屏障证明）**

- Stop 与写入的真实竞争窗口长度取决于 vault 打开、候选校验和加密耗时；本轮只在确定性屏障（存储提交入口）两侧证明两种顺序，没有测量生产时序。
- 原生失效排空期间旧回调是否还会进入 provider，取决于 native KEP/KEX 状态机；本轮不声称覆盖所有 native 入口。

**未覆盖**

- Android Service、真实屏锁、Doze 下的信任写入与 Stop 竞争。
- 3 跳场景中在已建立两个 hop 后停止的完整逆序清理（本轮补的是中间 hop 审阅处的 Stop）。
- 长时间审批的旧复现未固化为自动回归这一事实仍需在任务文档中明确记录（见下）。
- `SshTcpConnector`、`SshPublicFileLease`、trust/role 其他逐资源的“未开始/已确认/未知”回执。
