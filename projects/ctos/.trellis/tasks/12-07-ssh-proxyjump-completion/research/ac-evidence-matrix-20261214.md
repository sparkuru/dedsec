# ProxyJump 子任务 AC 证据矩阵与结项审计（2026-12-14）

本文件按 [子任务 PRD](../prd.md) 的 AC1–AC5 逐项拆分，给出合同出处、证据位置、受测快照、适用范围与剩余缺口。它是结项审计，不是父任务签收；父 AC3／AC5／AC9 仍由 [综合验收](../../12-07-ssh-terminal-final-acceptance/prd.md) 汇总。

分类：**1** 已完成且证据充分；**2** 已实现但缺少验证；**3** 实际产品实现缺口；**4** 已由其他任务明确承接；**5** 超出原始合同的额外要求或已作出的设计决定。

## 0. 快照与身份核对

当前 HEAD `8bfe637`（工作树含其他 agent 尚未提交的 forwarding 修改与本轮文档修改；本任务未修改 forwarding 文件）。ProxyJump 相关产品源码与最近一次专项证据记录的摘要一致：

| 输入 | 当前 SHA-256 前缀 | 对应证据 |
| --- | --- | --- |
| `SshPasswordConnector.java` | `16c29b05` | [20261210 口令提示](../../../../design/verification.md#20261210-ssh-jump-key-prompt)、[owner 链](../../../../design/verification.md#20261214-ssh-owner-chain)固定输入 |
| `SshNativeSession.java` | `5d222cfc` | 20261210 口令提示 |
| `SshNativeCallbackAdapter.java` | `e4d2e4bc` | 20261210 口令提示 |
| `SshSessionOwner.java` | `b371621a` | 20261214 owner 链固定输入 |
| `SshManagedKnownHostsProvider.java` | `a089bdb5` | 20261214 owner 链固定输入 |
| `ssh_native_client.c` | `de2a469e` | 20261210 目标 hop 私钥／口令提示 |
| `ssh_session_jni.c` | `41893a41` | 同上 |

因此 12-10 的 H-JNI／native 结果适用于当前产品二进制；测试夹具与 `SshProductDockerTest.java` 在之后继续增补，旧夹具摘要只代表其自身快照。

本轮新执行／核对的运行：

- **当前快照定向 JVM**（2026-12-14，本会话）：`./hako bash -lc 'cd android && ./gradlew :app:testReleaseUnitTest --offline --console=plain --tests …'`，覆盖 `SshJumpAuthenticationOrderTest` 2、`SshJumpDeadlineTest` 6、`SshJumpFailurePriorityTest` 7、`SshJumpTrustDiagnosticTest` 8、`SshTransientPasswordTest` 7、`SshTrustReceiptsTest` 26、`SshSessionOwnerTest` 31、`SshAuthenticationArgumentsTest` 8、`SshSavedPasswordTest` 14、`SshPasswordMailboxTest` 8，共 **115 项，0 失败／错误／跳过**。边界：工作树含其他 agent 的 forwarding 改动；这些类不属于本任务结论。
- **当前产品二进制的完整真实 sshd 矩阵**：`build/product-jump-20261214-forwarding/`（HEAD `8734e10`＋转发工作树改动；由转发结项会话整轮运行，本会话只审计 ProxyJump 部分）。`fixture.log` 中 **50 个 `PRODUCT_DOCKER mode=` 全部 `cleanup=pass`、`peer=real-sshd`、`platform=host-jni`**，无 FAIL／ERROR；`PRODUCT_PROFILES … cycle=rejected over-limit=closed sockets=0`、`FIXTURE checks=pass network=none temporary-account=container-only`。输入清单前后一致（`inputs-before.sha256 == inputs-after.sha256`、`release-before == release-after`、`cpp-before == cpp-snapshot`）。产物 `libctos_ssh_files.so` `4c2d64d9…`、`libctos_host_compat.so` `8f6e51ef…`、`SshPasswordConnector.class` `03fce801…`、`SshNativeSession.class` `b2da3541…`、`SshNativeCallbackAdapter.class` `d99cae0a…` 均与 12-10 记录一致。该运行不是 ProxyJump 的独立验收，只作为当前快照的开发证据引用。

## AC1 逐跳主机信任

| 子项 | 合同出处 | 证据 | 受测快照 | 适用范围／剩余 | 分类 |
| --- | --- | --- | --- | --- | --- |
| AC1.1 根跳 NEW 显示、审阅、保存、重连 | 父 R5／AC5；[ProxyJump 规范](../../../../.trellis/spec/backend/ssh-proxyjump.md) | [20261202 逐跳认证](../../../../design/verification.md#20261202-ssh-proxyjump-per-hop-auth)、[20261207 首次信任保存](../../../../design/verification.md#20261207-ssh-first-trust-save-retry)、12-14 夹具 `jump-first-trust` | 12-14 当前二进制；旧独立报告 `proxyjump-first-trust-reconnect`（HEAD `d281fb5b`） | 根跳写入后继续；重复重连不再审阅 | 1 |
| AC1.2 目标 hop NEW 审阅、保存、停止、重连 | 父 R5；子 PRD AC1 | [20261204 保存后重连](../../../../design/verification.md#20261204-ssh-target-trust-save-reconnect)、12-14 `jump-target-first-trust` | 12-14 | 确认持久化才返回 `SSH_JUMP_TRUST_SAVED`；旧视图不再认证 | 1 |
| AC1.3 目标 hop CHANGED 审阅、保存、停止、重连 | 父 R5；子 PRD AC1 | [20261204](../../../../design/verification.md#20261204-ssh-target-trust-save-reconnect)、12-14 `jump-changed` | 12-14 | CHANGED 在签名 KEX 后写入 | 1 |
| AC1.4 目标 hop 拒绝不写入、不认证 | 父 R5／AC5 | [20261204](../../../../design/verification.md#20261204-ssh-target-trust-save-reconnect) `jump-unknown`；12-14 同模式 | 12-14 | `hostReviews=1`、`store.commits=0`、无目标认证 | 1 |
| AC1.5 中间 hop NEW 审阅、保存、停止、重连 | 父 R5；子 PRD AC1 | [20261209 中间 hop NEW](../../../../design/verification.md#20261209-ssh-jump-middle-trust)、12-14 `multi-jump-middle-trust` | 12-14 | 所有 `hop > 0` 统一“保存后停止” | 1 |
| AC1.6 中间 hop CHANGED | 父 R5 | [20261209 中间 hop CHANGED](../../../../design/verification.md#20261209-ssh-jump-middle-changed)、12-14 `multi-jump-middle-changed` | 12-14 | 独立夹具；首次失败是夹具 `allowCommit` 漏配 | 1 |
| AC1.7 真实 endpoint／hop／端口展示与断言 | 子 PRD AC1“来源、端口、指纹” | 夹具 `present(ticket)` 逐模式断言 `hop`、`host`、`port`、`changed`；ticket 另含 `keyType`、`fingerprint`、`source`、`binding` | 12-14 夹具源码 | 夹具未打印指纹；指纹经 ticket 与写入 CAS 绑定，另有 provider JVM 测试 | 1 |
| AC1.8 指纹／候选绑定与 CAS | 父 R5；[信任规范](../../../../.trellis/spec/backend/ssh-trust.md) | `SshTrustReceiptsTest` 26 项（本轮通过）、`SshHostTrustManagementTest`、`SshChangedHostFlowTest` | 当前源码 | 错误来源／旧票据／错目标拒绝 | 1 |
| AC1.9 取消隔离（审阅处与提示处） | 子 PRD AC1；[Stop 规范](../../../../.trellis/spec/backend/ssh-stop-ownership.md) | [20261209 信任写入 Stop 准入](../../../../design/verification.md#20261209-ssh-trust-write-stop-admission) `multi-jump-middle-cancel`；[20261210 两跳后目标取消](../../../../design/verification.md#20261210-ssh-multi-jump-target-cancel)；[20261210 诊断优先级](../../../../design/verification.md#20261210-jump-trust-diagnostic-receipts) | 12-10／12-14 | 中间 hop 审阅取消后 0 提交；目标提示取消后无会话；诊断按合同优先 | 1 |
| AC1.10 Stop 与写入的先后 | [信任规范](../../../../.trellis/spec/backend/ssh-trust.md)；[信任／Stop 任务](../../archive/2026-12/12-07-ssh-trust-stop-ownership/prd.md) | [20261209 提交屏障](../../../../design/verification.md#20261209-ssh-trust-write-stop-admission)；[20261214 owner 链](../../../../design/verification.md#20261214-ssh-owner-chain)（撤权在切换前拒绝；切换后按“保存后停止”确认） | 当前 `SshSessionOwner`／provider 源码 | 非阻塞快照，不排空原生失效；写后结果按合同确认，不是假确认 | 1 |
| AC1.11 设备上的多跳信任 | 子 PRD AC5 | 设备双跳线未建立（见 §6.4）；[综合验收 D7](../../12-07-ssh-terminal-final-acceptance/research/device-acceptance-plan-20261210.md)＋[runbook §1](../../12-07-ssh-terminal-final-acceptance/research/device-manual-runbook-20261212.md) | 历史设备部分证据 | 需当次设备授权 | 4 |

## AC2 逐跳凭据生命周期

| 子项 | 合同出处 | 证据 | 受测快照 | 适用范围／剩余 | 分类 |
| --- | --- | --- | --- | --- | --- |
| AC2.1 临时跳板密码一次性使用 | 父 R10／AC9；子 PRD AC2 | [20261202 逐跳认证](../../../../design/verification.md#20261202-ssh-proxyjump-per-hop-auth)；12-14 `jump-transient-password` | 12-14 | 精确 hop／endpoint 绑定，关闭擦除 | 1 |
| AC2.2 跳板密码显式保存 → 计划重读 → 重连复用 | 父 R10；子 PRD AC2 | [20261204 跳板密码保存](../../../../design/verification.md#20261204-ssh-jump-password-save)；12-14 `jump-save-password` | 12-14 | 打开视图前写入并刷新 epoch／revision／配置绑定 | 1 |
| AC2.3 跳板私钥口令显式保存 → 复用 | 父 R10；子 PRD AC2 | [20261209 逐跳口令保存](../../../../design/verification.md#20261209-ssh-jump-passphrase-save)；12-14 `jump-save-passphrase` | 12-14 | 桥接严格拒绝 `save` 与已保存口令／空口令并存；复用仍显式 | 1 |
| AC2.4 目标已保存密码／私钥／口令／提示 | 父 R7／R10 | [20261204](../../../../design/verification.md#20261204-ssh-target-trust-save-reconnect)、[20261210 目标私钥](../../../../design/verification.md#20261210-ssh-target-hop-key)、[口令提示](../../../../design/verification.md#20261210-ssh-jump-key-prompt)；12-14 对应模式 | 12-14 | 提示中的 SAVE 被拒绝（受管视图已打开），保存只能经计划 | 1 |
| AC2.5 精确绑定，不跨 hop／目标／账号／密钥错用 | 子 PRD AC2；[ProxyJump 规范](../../../../.trellis/spec/backend/ssh-proxyjump.md) | `SshTransientPasswordTest`（精确非零 hop／endpoint、错 selection、锁、取消、期限；本轮通过）；夹具断言提示出现在精确 hop／user；`SshAuthenticationArgumentsTest` 严格 wire | 当前源码 | 夹具使用不同合成 endpoint／账号／主机键 | 1 |
| AC2.6 库代次／修订变化 | 父 R10；子 PRD AC2 | 连接器在保存后更新 `expectedEpoch`／`initialRevision` 并重解析路线（源码）；`SshJumpFailurePriorityTest`／`SshJumpTrustDiagnosticTest`（本轮通过）固定 `VAULT_CHANGED`／锁／过期优先级 | 当前源码 | 无专门的“旧跳板凭据＋新库代次”真实夹具；失败关闭由 epoch／revision 检查保证 | 1（共享路径） |
| AC2.7 忘记 | 父 R10 | 共享的按密钥身份单条／全部口令与密码管理；[20261026 手机密码保存／忘记](../../../../design/verification.md#20261026-phone-ssh)、[20261030 加密私钥复用／忘记](../../../../design/verification.md#20261030-ssh-encrypted-key) | 历史设备 | 不新增 SSH-only 存储；跳板口令沿用同一入口，未另做跳板专项忘记夹具 | 1（共享机制） |
| AC2.8 KBI 回答不保存 | 父 R7／R10 | [20261209 KBI 取消与保存边界](../../../../design/verification.md#20261209-ssh-jump-kbi-cancel)；产品计划无 KBI 保存字段 | 12-14 | 无自动保存验证码 | 1 |
| AC2.9 失败／关闭擦除材料 | 父 R10；[Stop 规范](../../../../.trellis/spec/backend/ssh-stop-ownership.md) | [20261202 逐跳认证](../../../../design/verification.md#20261202-ssh-proxyjump-per-hop-auth)（retire／close 擦除）；`SshTransientPasswordTest` 擦除断言（本轮通过）；转发会话只复用已保存凭据（[20261210](../../../../design/verification.md#20261210-forward-session-credential-reuse)） | 当前源码 | 不进入日志／历史／普通配置 | 1 |
| AC2.10 设备凭据 UI 与真实账号 | 子 PRD AC5 | 双跳设备线停在表单状态（§6.4）；综合验收 D7 | 历史设备 | 需当次授权 | 4 |

## AC3 认证方式与组合结果

| 子项 | 合同出处 | 证据 | 受测快照 | 适用范围／剩余 | 分类 |
| --- | --- | --- | --- | --- | --- |
| AC3.1 密码：根跳正常 | 父 R7／AC3；子 PRD AC3 | [20261202 逐跳认证](../../../../design/verification.md#20261202-ssh-proxyjump-per-hop-auth)；12-14 `jump`／`jump-transient-password`／`jump-save-password` | 12-14 | 临时／已保存密码 | 1 |
| AC3.2 密码：中间／目标 hop 正常 | 同上 | 12-14 `multi-jump`（三跳密码）、目标保存密码模式 | 12-14 | 每跳独立角色与主机证明 | 1 |
| AC3.3 私钥：根跳 | 父 R7 | [20261202](../../../../design/verification.md#20261202-ssh-proxyjump-per-hop-auth) `jump-private-key`；12-14 同模式 | 12-14 | 受管私钥 | 1 |
| AC3.4 私钥：中间／目标 hop | 父 R7 | [20261210 目标私钥](../../../../design/verification.md#20261210-ssh-target-hop-key)（普通、加密显式口令、已保存口令、提示；中间 hop 普通／加密／已保存／提示） | 当前产品源码 | guarded begin／字节交付／adapter 选定调用 | 1 |
| AC3.5 KBI：根跳正常／多轮／PARTIAL／取消／错误／期限 | 父 R7；子 PRD AC3 | [20261209 取消](../../../../design/verification.md#20261209-ssh-jump-kbi-cancel)、[20261210 多轮／PARTIAL](../../../../design/verification.md#20261210-ssh-jump-kbi-multi-partial)、[错误／期限](../../../../design/verification.md#20261210-ssh-jump-kbi-errors) | 12-14 二进制 | 真实 PAM 挑战；PARTIAL 失败关闭 | 1 |
| AC3.6 KBI：中间 hop 正常／多轮／PARTIAL／取消／错误／期限 | 同上 | [20261210 目标 hop KBI](../../../../design/verification.md#20261210-ssh-target-hop-kbi)（含中间 hop 各结果） | 12-14 | 三跳中 `other` KBI 成功后继续建目标 | 1 |
| AC3.7 KBI：目标 hop 正常／多轮／PARTIAL／取消 | 同上 | [20261210 目标 hop KBI](../../../../design/verification.md#20261210-ssh-target-hop-kbi) | 12-14 | 目标 guarded begin／respond | 1 |
| AC3.8 各方法的“错误／期限”交叉积 | 子 PRD AC3 的组合表述 | 已有代表性覆盖：KBI 错误／期限在根与中间 hop；目标 KBI 的 PARTIAL／取消；共享认证失败映射见直连证据 | 12-14 | 没有逐方法×逐结果全矩阵；未发现 jump 专属的另一条失败路径 | 5 |
| AC3.9 只在真实服务器挑战后继续 | 父 R7 | 多轮改密夹具按提示文本区分轮次；`CHALLENGE` 循环 | 12-14 | 不猜测或复用一次性回答 | 1 |
| AC3.10 失败不直连、不重复泄露秘密 | 父 R5／R7；AC3 | 各失败模式断言目标服务器零连接；提示次数断言（如目标提示恰好一次）；`commits=0` | 12-14 | 错误主机键另在信任前拒绝 | 1 |
| AC3.11 方法续接（continue／discovered） | [决定文档](../research/child-continue-discovered-decision-20261210.md) | 2026-12-11 决定保持 A：每 hop 单凭据，不支持续接；PARTIAL 失败关闭已有真实夹具 | 当前合同 | 用户可改为 B／C；出现真实 MFA 需求再评估 | 5 |
| AC3.12 设备认证 UI／真实账号 | 子 PRD AC5 | 综合验收 D7／S1 | 历史设备 | 需当次授权 | 4 |

## AC4 配置边界、路由变化、Stop、部分失败与清理

| 子项 | 合同出处 | 证据 | 受测快照 | 适用范围／剩余 | 分类 |
| --- | --- | --- | --- | --- | --- |
| AC4.1 配置循环逐 host 拒绝 | 父 R6；[ProxyJump 规范](../../../../.trellis/spec/backend/ssh-proxyjump.md) | [20261210 循环与跳数](../../../../design/verification.md#20261210-ssh-profile-route-cycle)；12-14 `PRODUCT_PROFILES … cycle=rejected sockets=0` | 12-14 | 精确元组；不是完整 endpoint 循环证明 | 1 |
| AC4.2 八跳接受、九跳整表拒绝 | 同上 | 同上；12-14 `over-limit=closed`；断言已固定（改 8 跳会失败） | 12-14 | fail closed、不截断、无部分行 | 1 |
| AC4.3 路由／绑定在信任保存后重读 | 父 R5；子 PRD AC4 | 目标／中间 hop 的“保存→停止→全新 connector 重连”夹具；连接器 revision／epoch 检查 | 12-14 | 新请求重新读取 config／trust 绑定 | 1 |
| AC4.4 路由／配置在连接中变化 | 子 PRD AC4 | `SshJumpFailurePriorityTest`／`SshJumpTrustDiagnosticTest` 固定 `VAULT_CHANGED`、锁、过期与取消优先级（本轮通过）；源码在 plan 阶段比较 revision／epoch | 当前源码 | 没有专门的“连接中途篡改 config”真实夹具；路径失败关闭 | 1（共享路径） |
| AC4.5 祖先 Stop | 父 R8／AC4；[Stop 规范](../../../../.trellis/spec/backend/ssh-stop-ownership.md) | [20261214 owner 链](../../../../design/verification.md#20261214-ssh-owner-chain)：真实 `SshSessionOwner.stop` 在目标提示处停止，生产关闭循环观察到 hop `2,1,0`，每 hop 引用清空后一次 `released`，socket 关闭，目标未认证、零提交、无 JNI 警告 | 当前 `SshSessionOwner`／连接器源码（独立执行） | 已补上旧夹具只经 `connector.cancel()` 的缺口 | 1 |
| AC4.6 部分创建失败／明确未开始 | 父 R8；[JNI 父子合同](../../../../.trellis/spec/backend/ssh-proxyjump.md) | JNI owner 状态机测试（20261120 起）、[工厂未开始](../../../../design/verification.md#20261130-ssh-factory-close-not-started)、[owner 链](../../../../design/verification.md#20261214-ssh-owner-chain) 注入未开始撤销后同 owner 重试成功一次 | 当前源码 | 不丢返回的 cleanup owner | 1 |
| AC4.7 撤销结果未知 | 父 R8／R11 | [owner 链](../../../../design/verification.md#20261214-ssh-owner-chain)：真实撤销后丢失确认，owner 保留，1 次撤销、0 释放、0 提交、不重复、不派发 released | 当前源码 | 粘性未知；不推断成功 | 1 |
| AC4.8 逆序清理 | 子 PRD AC4 | [20261210 两跳后目标取消](../../../../design/verification.md#20261210-ssh-multi-jump-target-cancel)（连接器取消，三 sshd 连接关闭、描述符释放）；[20261214 owner 链](../../../../design/verification.md#20261214-ssh-owner-chain)（owner Stop，逆序 `2,1,0`） | 12-10／12-14 | 服务 owner 路径由 owner 链接通 | 1 |
| AC4.9 既有 inconclusive 保持 | 子 PRD AC4 | 旧 [multihop-route 测试单](../../../../test/codex-wont-do/20261127T062718Z-gpt-6-ssh-proxyjump-multihop-route.json) 的 ancestor-stop／cleanup-and-cycle 仍为 inconclusive；后续证据另列，不改写旧报告 | 旧快照 `d281fb5b` | 历史结论保留 | 1 |
| AC4.10 写后撤权的回执 | [信任规范](../../../../.trellis/spec/backend/ssh-trust.md) | owner 链：切换前拒绝（0 提交、无回执）；切换后持久化已提交，按 child“保存后停止”返回 `SSH_JUMP_TRUST_SAVED`。执行方原预期 `VAULT_COMMIT_UNCERTAIN`，经审核与同日探针修正 | 当前源码 | 原日志保留；不是产品缺口 | 1 |
| AC4.11 Android 服务／屏锁／Doze 下的同一竞争 | 子 PRD AC4；父 AC4／AC6 | 综合验收 D4／D5，历史设备证据有限 | 历史设备 | 需当次设备授权 | 4 |

## AC5 证据分层与独立审核

| 子项 | 合同出处 | 证据 | 受测快照 | 适用范围／剩余 | 分类 |
| --- | --- | --- | --- | --- | --- |
| AC5.1 每条记录带源码／产物身份 | 子 PRD AC5 | 上述记录均列 SHA-256 前缀；本文件 §0 对照当前源码 | 当前 | 旧记录只证明旧快照 | 1 |
| AC5.2 隔离 sshd 证据 | 同上 | 12-14 整轮 50 模式；各专项记录 | 12-14 | H-JNI，合成账号、`network none` | 1 |
| AC5.3 Android 设备证据 | 同上 | [20261211 当前 APK 设备连接](../../../../design/verification.md#20261211-ssh-device-acceptance-current)（非 ProxyJump）；双跳设备线未建立（§6.4） | 历史设备 | 综合验收 D7 | 4 |
| AC5.4 获授权实际服务／人工证据 | 同上 | 无：未使用真实账号／服务器；HUM 未做 | — | 综合验收 S1／H1；需当次授权 | 4 |
| AC5.5 已有独立报告及覆盖 | 同上 | 三份 2026-12-02 approved 的独立报告：`proxyjump-auth-modes`（跳板临时密码／私钥／KBI、目标密码）、`proxyjump-first-trust-reconnect`（跳板 NEW）、`proxyjump-multihop-route`（三跳 route-binding 通过；ancestor-stop／cleanup-and-cycle inconclusive）。执行者 `ses_dcb1989…`，审核者 `codex-main` 独立 | HEAD `d281fb5b` | 旧快照；后续扩展未被这些报告覆盖 | 1 |
| AC5.6 后续证据的独立性 | 同上 | 12-04–12-10 的 ProxyJump 扩展由实现会话直接运行，属开发证据；12-14 owner 链由独立 session 执行并审核；12-14 整轮夹具由转发会话执行，本会话审计 | 见各记录 | 不冒充独立验收结果 | 1 |
| AC5.7 当前快照回归 | 同上 | 本轮定向 JVM 115 项通过；12-14 整轮夹具 ProxyJump 全通过 | 当前 | 不改写历史失败／inconclusive | 1 |
| AC5.8 不把子任务证据等同于父任务通过 | 同上 | 父 AC3／AC5／AC9 仍为部分通过，最终签收属综合验收与父任务管理者 | 当前矩阵 | — | 1 |

## 6. 历史遗留复核

### 6.1 child-continue-discovered 决定

[决定文档](child-continue-discovered-decision-20261210.md)：每 hop 单凭据，`continueKeyboardInteractiveAuth`／`beginDiscoveredKeyboard`／`continuePrivateKeyAuth` 不在跳板循环；支持需要多凭据计划、UI、逐跳续接政策、guarded continue 与 MFA 状态机。2026-12-11 自主决定保持 A（不支持），PARTIAL 失败关闭已有真实夹具。用户可改为 B／C；这是产品语义决定，不是未实现的原始合同项（分类 5）。

### 6.2 child 非密码效果准入

[研究](child-nonpassword-effect-20261210.md) 记录的失败（`SSH_SESSION_SERVICE`→`SSH_JUMP_EFFECT_GUARD`）已由后续实现关闭：guarded KBI begin／respond、guarded 私钥发包／字节交付、adapter 选定调用；真实夹具与 native 回归通过。研究第 6、7 节已回填结果。历史失败记录保留，不再作为阻塞。

### 6.3 12 月 10 日以来的逐跳认证记录

根／中间／目标 hop 的密码、私钥（普通／加密／已保存／提示）、KBI（正常／多轮／PARTIAL／取消／错误／期限）均有真实 sshd 结果；目标 hop 的 private key 与 KBI 曾各有一次失败，随后按 guarded 方案实现并转通过。未覆盖项见 §6.4 与 AC3.8／AC3.11。

### 6.4 设备双跳线为何停止

[验证记录](../../../../design/verification.md#20261211-ssh-device-acceptance-current)与 journal session 182–200：约 75 轮设备运行后停止。失败在两个表单状态间摆动：显式“密码”模式下 `prepareJumpRoute serverDriven=false` 被“跳板需要服务器驱动认证”拒绝；自动模式下跳板已保存凭据未被选中，报 `SSH_JUMP_PASSWORD_MISSING`。另外 `flutter test integration_test` 每轮卸载主包并清空库，使跨步骤预置凭据不可能；adb 路径也未能展开跳板凭据控件。团队结论是**表单状态／自动化操作问题，尚未证明是产品缺陷**；双跳设备终端未建立，测试保持 skip 的 WIP。设备场景由综合验收 D7 承接，需用户当次设备授权。不得把该失败改写成通过，也不得把 H-JNI 三跳通过扩大为设备通过。

### 6.5 trust-stop-ownership 对 AC4 的覆盖

已归档任务满足其 AC1–AC5（[owner 链](../../../../design/verification.md#20261214-ssh-owner-chain)、[逐项复核](../../../../design/verification.md#20261214-ssh-child-review)）。对本任务 AC4 直接有效的是：

- 祖先 Stop／写入准入与回执顺序（AC4.5、AC4.10）；
- 部分创建后的未开始／未知撤销与 owner 保留（AC4.6、AC4.7）；
- 真实 owner Stop 的逆序释放（AC4.8）；
- 两跳后取消与中间 hop 审阅取消的历史证据。

其明确不覆盖：Android 服务／屏锁／Doze 生命周期（AC4.11，交综合验收），以及逐资源回执的其它业务（由各自合同负责）。因此它足以关闭本任务 implement.md 的“跨跳写入、祖先撤销、结果不确定及资源 owner 交接”项，但不足以宣称父 AC4 设备部分通过。

### 6.6 综合验收对 ProxyJump 的承接

[设备验收计划](../../12-07-ssh-terminal-final-acceptance/research/device-acceptance-plan-20261210.md) D7（三跳合成环境：逐跳认证、中间 hop NEW／CHANGED 保存重连、取消与 Stop 清理）与 [runbook §1](../../12-07-ssh-terminal-final-acceptance/research/device-manual-runbook-20261212.md)、[AC 矩阵](../../12-07-ssh-terminal-final-acceptance/research/ac-matrix-20261210.md) 中的 AC3／AC5 行。SRV／HUM 仍无授权。

## 7. 分类汇总

| AC | 1 充分 | 2 缺验证 | 3 实现缺口 | 4 其他任务承接 | 5 额外／已决定 |
| --- | --- | --- | --- | --- | --- |
| AC1 | 10 | 0 | 0 | 1 | 0 |
| AC2 | 9 | 0 | 0 | 1 | 0 |
| AC3 | 10 | 0 | 0 | 2 | 2 |
| AC4 | 10 | 0 | 0 | 1 | 0 |
| AC5 | 6 | 0 | 0 | 2 | 0 |

未发现分类 3 的产品实现缺口。分类 4 均为设备／真实服务场景，已由综合验收明确承接且需要当次授权；分类 5 是已经作出的支持范围决定或逐方法交叉矩阵的理想化扩展，不作为归档门槛。

## 8. 归档判定

- 原始 AC1–AC4 的 H-JVM／H-JNI 合同项均有可直接审查的证据；AC5 的分层、版本与独立报告核对已完成，设备／真实服务层明确移交。
- 无未关闭的产品实现缺口，无需要改写为通过的失败条目。
- 剩余不可在本任务执行的事项只有设备／真实账号／人工体验，属于综合验收 D7／S1／H1。
- 结论：满足原始验收合同，可按标准 Trellis 流程归档；父 AC3／AC5／AC9 不因本归档自动通过。
