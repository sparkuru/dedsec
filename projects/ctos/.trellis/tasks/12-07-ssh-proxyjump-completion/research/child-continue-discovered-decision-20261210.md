# child hop 的 continue／discovered 路径：设计决定（2026-12-10）

本文件记录现状、可选项与建议，供用户确认；不修改产品或 native 代码。合同来源为 [ProxyJump 规范](../../../spec/backend/ssh-proxyjump.md) 与 [Stop／所有权规范](../../../spec/backend/ssh-stop-ownership.md)。

## 1. 现状

- 每个跳板 hop 的计划只携带**一个**凭据（`SshPasswordConnector.JumpCredential`）。
- 跳板认证循环对 PARTIAL 使用 `firstFactorNeedsContinuation(success, partial, false)`，即不允许续接，直接失败。
- `continueKeyboardInteractiveAuth()` 与 `beginDiscoveredKeyboard()` 只被主连接的 `completeServerDrivenAuthentication()` 使用；跳板循环不调用它们。
- `privateKeyPromptStage()` 等提示方法已按 child 元数据 guard 接通（口令提示），但这与“认证方法续接”是不同机制。
- 因此当前产品路径**不可达**，不是缺一个 guard；`jump-kbi-partial` 等夹具已把失败关闭行为固定。

## 2. 若要支持，需要什么

1. 每 hop 的**多凭据计划**（例如密码后 KBI、公钥后 KBI）与对应的 UI 采集。
2. 每 hop 的续接政策：读取该跳有效配置的 `PasswordAuthentication`／`KbdInteractiveAuthentication` 与 `passwordThenKeyboardAllowed`／`publickeyThenKeyboardAllowed`。
3. child 侧 guarded 的 `continueKeyboardInteractiveAuth`／`beginDiscoveredKeyboard`（native 都要 generation 参数与效果获取）。
4. 逐 hop 的 MFA 状态机与失败回执，不得把某一跳的 PARTIAL 当成整链成功，也不得在旧视图上继续。
5. 测试：native 正反例（代次、STOP、错误 owner）、真实夹具（跳板 MFA 成功后继续到下一跳／目标）、取消与 PARTIAL。

## 3. 选项

- **A. 保持不支持（建议）**
  - 与“每 hop 一个凭据”的现有模型一致，攻击面最小；失败关闭已有真实夹具。
  - 需要可 MFA 的跳板服务器时，用户可改用不带跳板的多因素目标路径，或等待该功能。
- **B. 仅支持目标 hop 的续接**
  - 目标 hop 是终点：完成 MFA 后才打开终端。仍需多凭据计划与 guarded continue，但不用把续接状态带过 hop 边界。
  - 适合“跳板已知 + 目标需要 KBI 后密码”的真实服务器。
- **C. 支持任意 hop 的续接**
  - 最完整，也最复杂：续接后的 hop 还要继续打开下一跳，效果排序与清理面最大。

## 4. 建议

先保持 A；只有出现真实服务器需求时再做 B，B 稳定后再评估 C。无论选哪个，都不应把 PARTIAL 当作成功，也不应让续接越过 hop 的 wire effect 或 STOP 准入。

## 5. 决定（2026-12-11）

保持 **A：跳板 hop 不支持认证方法续接**。理由：每 hop 只携带一个凭据；现有 PARTIAL 失败关闭已有真实夹具；B／C 需要多凭据计划、UI、guarded continue 与逐 hop MFA 状态机。该决定由本次自主推进按“自行决策”作出，用户可随时改为 B 或 C；出现真实服务器 MFA 需求时再评估 B。

## 6. 参考

- [目标 hop KBI 验证](../../../../design/verification.md#20261210-ssh-target-hop-kbi)
- [KBI 多轮／PARTIAL](../../../../design/verification.md#20261210-ssh-jump-kbi-multi-partial)
- [child 非密码效果准入研究](child-nonpassword-effect-20261210.md)
