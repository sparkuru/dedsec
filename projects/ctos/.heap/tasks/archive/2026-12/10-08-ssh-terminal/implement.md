# SSH 终端实施计划

2026-12-23 按用户确认的 SSH 功能可用目标结项。[最终验收及保留限制](../../../../../design/verification.md#20261223-1008-close) 为归档依据。以下为原始要求与历史审核，未验证项保留原状态。

## 2026-12-04 接续：ProxyJump 产品多跳与逐跳凭据 UI（本地＋真实 sshd fixture 通过）

- [x] `SshProfilesBridge.profileHosts` 移除“超过一跳即拒绝”，主机行携带按顺序的 `jumps` 端点；目标仍为行本身。
- [x] `SshPasswordConnectBridge` 对配置连接接受严格 `jumps` 计划：逐行校验 method／password／keyId／passphrase／useSavedPassphrase 字段集合、UTF-8／NUL／长度、密钥标识和保存口令互斥，最多八跳；失败或移交后擦除本地副本；拒绝保存逐跳凭据。
- [x] `JumpCredential` 增加 `SAVED_PASSWORD` 与已保存私钥口令；`prepareJumpRoute` 解析已保存口令，`wipeJumpMaterials`／`wipePendingMaterialsLocked` 擦除密码与口令。
- [x] Flutter `SshConfigHost` 解析有序跳板；连接页按跳显示认证卡（已保存密码／临时密码／私钥＋一次性或已保存口令／键盘交互），目标凭据沿用原表单；有跳板时隐藏目标保存开关。
- [x] 临时跳板密码支持逐跳“保存此跳密码”：`jumps` 行可带 `save`；连接器在打开视图前按实际 endpoint 保存、更新 epoch/revision 与配置绑定，再重新解析路线；真实 sshd `jump-save-password` 完成保存→关闭→重连复用。[验证](../../../../../design/verification.md#20261204-ssh-jump-password-save)。
- [x] `flutter analyze` 无问题、Flutter **513 项**、JVM **73 套／1218 项**通过。
- [x] 真实 sshd fixture `bash android/ssh/host-product-jump-test.sh --output /tmp/ctos-product-jump-replay-20261204h` 退出 0：`PRODUCT_PROFILES ... multi=pass`、`jump-save-password`、全部 product 模式 `cleanup=pass`、`FIXTURE checks=pass`、`PRODUCT_HOST_INPUTS unchanged=pass`。[验证](../../../../../design/verification.md#20261204-ssh-jump-password-save)。
- [x] target-hop NEW/CHANGED 支持“审阅保存 → 停止 → 重连”：NEW 在 host evidence 写入，CHANGED 在签名 KEX 后写入；仅确认持久化后返回 `SSH_JUMP_TRUST_SAVED`，不继续目标认证；真实 sshd 未知/变化目标保存后重连目标 PTY，用户拒绝不写入。[验证](../../../../../design/verification.md#20261204-ssh-target-trust-save-reconnect)。
- [ ] target-hop 中间跳板 NEW/CHANGED、私钥口令/KBI 保存、KBI PARTIAL／取消、转发配置驱动产品接线、Android 设备／真实账号服务器与完整父验收仍开放。
- [x] target-hop NEW 的 KEX 前写入实验记录已更新：现由“确认持久化即停止并重连”收敛；写入与祖先撤销的原子排序仍记录为限制。[验证](../../../../../design/verification.md#20261204-ssh-target-trust-save-reconnect)。

## 2026-12-02 接续：三种 TCP 转发数据路径（已完成，真实 fixture 通过）

- [x] 新增 `SshLocalForward` 严格解析及 `SshLocalForwardTest` 2 项。
- [x] 新增 native direct-tcpip `begin_forward`、远端 `tcpip-forward`/`forwarded-tcpip`、`remote_forward_status` 及 JNI/Java 入口。
- [x] 新增 `SshLocalForwardService`（listener/pump/STOP）、`SshDynamicForwardService`（SOCKS5）、`SshRemoteForwardService`、`SshNativeForwardChannel(s)`。
- [x] 真实 Docker sshd fixture 三种模式全部通过，整轮 **EXIT=0**，`FIXTURE checks=pass`、`PRODUCT_HOST_INPUTS unchanged=pass`；旧 multi-jump 标记 not-run。
- [x] 暴露策略 loopback-only；`tcp-forwarding` 清空 blocker、更新 pinned 并转 `queued`。[证据](../../../../../design/verification.md#20261202-ssh-tcp-forward-parser)。
- [x] 独立执行方按原 transport／exposure-consent／failure-and-stop 案例运行并提交报告；`tcp-forwarding` approved。
- [x] ProxyJump 跳板临时密码、私钥、KBI 真实 sshd fixture 通过；`proxyjump-auth-modes` approved（目标 hop 仍为密码，KBI PARTIAL/取消、多跳混合未覆盖）。
- [x] 其余 queued 项随后由独立执行方完成；最终 17 张测试单全部 approved，见 [verification](../../../../../design/verification.md#20261202-ssh-stop-cancel-approval)。

## 2026-12-02 接续：ProxyJump 逐跳认证（连接器实现）

- [x] 新增 `JumpCredential`／`setJumpCredentials`，支持临时密码、私钥/口令、KBI；`bindJump` 校验精确 hop/target；KBI 经 `stepJumpChain` 驱动；材料在 retire/close 擦除。[实现与边界](../../../../../design/verification.md#20261202-ssh-proxyjump-per-hop-auth)。
- [x] JVM 全量 70 套／1205 项、`SshTransientPasswordTest` 7 项通过。
- [x] `proxyjump-auth-modes` 更新 pinned 并转 queued。
- [x] 移除多跳预 socket 拒绝，复用逐跳链；`proxyjump-multihop-route` 更新 pinned 并转 queued。
- [x] 逐跳首次信任增加 mailbox、NEW/CHANGED 审批、受控写入和 hop commit；`proxyjump-first-trust-reconnect` 转 queued。
- [x] 真实 sshd per-hop／多跳／首次信任 fixture 与 TCP 转发随后全部通过并 approved；Flutter/UI 凭据来源、target-hop NEW/CHANGED 仍开放。[审核](../../../../../design/verification.md#20261202-ssh-stop-cancel-approval)。

## 2026-12-02 测试单状态清理

- [x] `independent-revocation`、`partial-create-chain-cleanup`、`trust-write-stop-receipt`、`config-import-security`、`android-service-lifecycle` 更新 pinned 输入并转 `queued`。[状态](../../../../../design/verification.md#20261202-ssh-test-queue)。
- [x] 上述四项随后随产品实现完成转 queued 并全部 approved；当时保持 blocked 是为了避免伪造可执行基线。[最终状态](../../../../../design/verification.md#20261202-ssh-stop-cancel-approval)。

## 2026-12-02 接续：root/child 准入后屏障（已实现，host JNI 133／134）

- [x] main/cpp 测试钩子增加 selected credential copy／password packet 准入后钩子；测试 C 增加 Java 可控屏障。[证据与范围](../../../../../design/verification.md#20261202-ssh-root-child-after-admission)。
- [x] host JNI mode 133 child、134 root（checked saved password）证明已准入复制先于 STOP，STOP 后安全失败、effect=0、peer 密码请求=0；脚本退出 0。
- [x] `native-stop-inflight` 测试单更新 pinned 输入并改为 `queued`，等待独立执行方按原验收运行；Codex 自身运行不算独立 attempt。
- [ ] password packet 准入后路径尚未单独作为 admitted 用例；多跳逐层混合、Android Service／真实服务器仍开放。

## 2026-11-30 接续：jump CHANNEL_OPEN 准入后屏障（单路径已执行）

- [x] 利用既有 `test_before_jump_send` 增加测试侧 pthread／JNI 屏障，不新增产品准入钩子。[证据与范围](../../../../../design/verification.md#20261130-ssh-jump-send-inflight)。
- [x] host JNI mode 132 证明已准入发送先于 STOP，随后安全失败、无 peer channel open、effect 归零，新 `beginJump` 被拒；脚本退出 0、输入未变。
- [ ] root/child 的 selected credential copy／password packet 仍缺准入后产品钩子，原 `native-stop-inflight` 完整验收仍阻塞。

## 2026-11-30 接续：真实 connector close 的合成 TCP 故障（已执行）

- [x] 新增 `SshConnectorRetirementTest.realConnectorCloseRetriesSyntheticTcpStageWithoutExternalStop`：真实 `SshPasswordConnector`／`SshTcpConnector`，合成 socket 首次 close 失败、第二次成功；验证内部 STOP、无外部原因、`tcp` 保留及重试成功。[实现与边界](../../../../../design/verification.md#20261130-ssh-connector-close-synthetic)。
- [x] JVM 全量 70 套／1204 项通过；该测试不建立真实 SSH session，不覆盖 callback／native session JNI 故障或 Android Service。
- [ ] 仍需独立库失效与整链排序、callback／native session 故障、Android Service 生命周期。

## 2026-11-30 接续：role／registry 关闭回执（实现，JVM＋宿主 JNI＋指定板隔离通过）

- [x] `SshRoleContext.close()` 粘性未确认并提供 `cleanupConfirmed()`；`SshRoleRegistry.release()` 关闭成功后才移除，`close()` 尝试全部并保留失败角色。[实现与边界](../../../../../design/verification.md#20261130-ssh-role-registry-close-receipt)。
- [x] `Issued.nativeReleased` 防止重复 native release；`SshNativeRoleBootstrap.release()` 重试只继续 role cleanup；connector 与逐跳关闭在 `issued != null` 时都调用 release。
- [x] JVM 全量 70 套／1203 项、宿主 JNI 退出 0、指定板隔离 7＋1 项通过。
- [ ] 仍需真实 `SshPasswordConnector.close()` 合成故障注入、独立库失效与整链排序、Android Service 生命周期。

## 2026-11-30 接续：文件视图 checked `-1` 显式未开始（实现，JVM＋宿主 JNI＋指定板隔离通过）

- [x] `SshPublicFileLease.revoke()` 的 begin `-1` 保留 active/token 并抛 `SshCleanupNotStartedRuntime`；`close()`、shared view、terminal 转换为可重试未开始回执。[实现与边界](../../../../../design/verification.md#20261130-ssh-lease-checked-retry)。
- [x] `VaultSession.invalidate()` 仅对同一 attached revocation 的该回执保留 `invalidationRetryable`，下一次 `lock()` 可重试；其他 begin/end 未知仍粘性。
- [x] JVM 全量 70 套／1201 项、宿主 JNI（lease retryable/nested 更新）及指定板隔离 7＋1 项通过。
- [ ] 仍需 role/registry 回执、真实 `SshPasswordConnector.close()` 合成故障注入、独立库失效与整链排序、Android Service 生命周期。

## 2026-11-30 接续：资源声明的可重试关闭回执（实现，JVM＋指定板隔离通过）

- [x] 新增精确 owner 的 `SshCleanupRetryable`；native session close／tombstone 与 native callback close 在既有资源契约允许同 owner 重试时抛出，`LinkageError`、粘性未知、取消未知及 role/view 失败保持未知。[实现与边界](../../../../../design/verification.md#20261130-ssh-retryable-close-receipt)。
- [x] `NativePort` 同时接受“未开始”与“可重试”回执；terminal 在共享 STOP 完成后最多续接三轮，未知或预算耗尽保留 owner。
- [x] JVM 全量 70 套／1201 项通过；宿主真实 Java／JNI `host-jni-vault-chain-test.sh` 以当前 release classes 退出 0、输入未变；指定 AIO-3568J/API30 fixture 关闭恢复 7 项及真实 JNI 合成 session 1 项通过，正式应用未变。
- [x] `SshManagedKnownHostsProvider.failClosed()` 将 receipt／snapshot 清理失败纳入粘性未确认，避免重复未知清理；仅静态复核。
- [ ] 仍需真实 `SshPasswordConnector.close()` 合成故障注入、真实 SSH 服务、独立库失效排序与 Android Service 生命周期。

## 2026-11-30 接续：内部关闭 STOP 与外部原因分离（实现，JVM＋指定板隔离通过）

- [x] `Cancellation` 增加内部／外部 STOP 位并保留第一次外部原因；内部关闭先发生时，后续屏锁／service 原因仍可见。仅内部 STOP 时 `stopCode()` 保持 `SSH_CANCELLED` 兼容值，新增 `externalStopRequested()`。[实现与边界](../../../../../design/verification.md#20261130-ssh-internal-external-stop-order)。
- [x] `Factory.cancellationAction` 增加外部／内部二参重载；connector `close()` 使用内部取消，`SshSessionOwner.requestStopInternal()` 与 `SshTerminalSession.requestCancelInternal()` 传播；普通 Stop／屏锁／service 不变。
- [x] JVM `SshSessionOwnerTest` 29、terminal 34、native session 149 项通过；指定 AIO-3568J/API30 fixture 关闭恢复 6 项及真实 JNI 合成 session 1 项通过，正式应用未变。
- [ ] 仍需验证真实 `SshPasswordConnector.close()` 故障注入、逐资源未知回执、真实 SSH 服务与 Android Service 生命周期。

## 2026-11-30 接续：工厂内部 STOP 后的未开始关闭续接（实现，窄范围 JVM 通过）

- [x] 新增绑定精确资源 owner 的 `SshCleanupNotStarted`；`SshNativeSession.close()` 和 `SshSharedPublicView.close()` 只在确认未执行 native 关闭、释放或销毁的检查点抛出。普通未知结果继续使用未确认 `SSH_SESSION_CLEANUP`。[实现与边界](../../../../../design/verification.md#20261130-ssh-factory-close-not-started)。
- [x] terminal 的 `NativePort` 只接受绑定本 port 的回执；共享失效完成后最多重试三轮，并跳过已确认阶段；预算耗尽或任一未知结果保留 owner。首次预算测试暴露 20 次无界关闭，修正 `portCloseUnconfirmed` 准入后 34 项 terminal 测试通过。
- [x] 用户要求自行连接开发板后，在 AIO-3568J/API30 以独立 fixture 运行新增 `SshTerminalCloseRecoveryDeviceTest` **4 项**及真实 JNI `SshNativeSessionPlatformTest#syntheticNativeSessionHandle` **1 项**通过；fixture 已卸载，正式 APK/UID/数据目录/安装时间未变，专用 ADB 已停止。[设备结果](../../../../../design/verification.md#20261130-ssh-factory-close-not-started)。
- [ ] 仍需验证真实 `SshPasswordConnector.close()` 回调重入、真实 SSH 服务或故障注入、逐资源未知矩阵及 Android Service 生命周期；普通细节见[工厂恢复研究](../../../../../design/ssh-factory-close-recovery.md)。
- [ ] 选择性处理 `SshTcpConnector`、`SshPublicFileLease`、trust/callback/role 的“未开始/已确认/未知”回执，以及工厂内部 STOP 之后到达的外部 Stop／屏锁／锁库排序。

## 2026-11-30 测试审核后的接续

OpenCode 的独立测试和证据缺口、17 张现有测试单状态及恢复条件见[验证审核](../../../../../design/verification.md#20261130-opencode-independent-review)。先尝试恢复 run2 的精确 JNI 测试源码与单场命令／计数，再按实际缺口安排后续验证；真实 owner Stop 预算先排查并修复测试夹具。下方各专项测试单仍按自身状态和合同处理，不以 OpenCode 结果代填 attempt。

## 2026-11-30 接续：独立 operation 取消的未知结果（实现待测）

- [x] `VaultOperation.cancel()` 先发布本地取消，再至多一次执行自身 effect begin／end 和精确 lease 撤销；未知结果保留原 owner 与登记项，后续 `cancel()`／`retire()` 不重复。`retire()` 复用同一路径但不执行自身 effect begin；`AppSecrets` 清理路径保留未确认项。[实现与限制](../../../../../design/verification.md#20261130-ssh-operation-cancel-ownership)。
- [ ] 由用户安排的执行方按[专项测试单](../../../../../test/codex-wont-do/20261130T024900Z-gpt-6-ssh-operation-cancel-unknown.json)验证 begin／end／revoke 抛错、后续不重入、登记保留及与真实 lease 的组合；编译通过不代替运行时顺序。
- [ ] 独立 operation 的未知 begin 不补发 end，因此全局 invalidation 计数可能保持非零；factory 内部 STOP 后的可恢复路径、角色／整链清理仍分别处理。

## 2026-11-30 接续：库失效未知后的视图本地拒绝（实现待测）

- [x] 对原真实 `SshPublicFileLease` 增加单向本地拒绝；未知外层失效／附着撤销后保留 token 与原 owner，外层明确未开始时保留既有重试。[实现与限制](../../../../../design/verification.md#20261130-ssh-vault-local-denial)。
- [ ] 由用户安排的执行方按[专项测试单](../../../../../test/codex-wont-do/20261130T021243Z-gpt-6-ssh-vault-unknown-local-denial.json)验证故障顺序、真实 lease 的拒绝及重试；独立 operation JNI、native borrow 和整链清理继续分别处理。
- [x] 单独处理 `VaultOperation.cancel()` 的 begin 未知及重入：该分支不再重复 JNI，未确认 owner 与登记项保留；见上方新切片。仍须由执行方验证运行时顺序，并检查 `retire()` 和其他清理入口。[实现](../../../../../design/verification.md#20261130-ssh-operation-cancel-ownership)。

## 2026-11-30 接续：跳板 STOP 快照读取（实现待测）

- [x] 移除 `liveForJumpEffect()` 对 Cancellation 监视器的等待，保留原子 STOP 时点读取与后续独立效果准入；独立静态复核调用点。[实现及限制](../../../../../design/verification.md#20261130-ssh-jump-stop-snapshot)。
- [ ] 由用户安排的执行方按[测试单](../../../../../test/codex-wont-do/20261130T020256Z-gpt-6-ssh-jump-stop-liveness.json)验证监视器持有、STOP 已发布和后续 effect admission 的确定性顺序；不将纯 JVM 监视器屏障当成完整 JNI／设备验证。

## 2026-11-30 接续：测试审核

- [x] 独立审核执行方的 181 项定向 JVM XML 与两份历史报告补证；保留 fake Port 证据并区分旧快照。[审核记录](../../../../../design/verification.md#20261130-ssh-handoff-review)。
- [ ] 等待竞态报告补充首次 4 项失败、夹具迭代和缺失构建输入，并按真实覆盖范围修正案例；真实 session/JNI 多跳、connector 与 owner 预算仍未验证。
- [ ] 在不把外部 STOP 或未知 native 结果当作可重试的前提下，继续处理 factory 自行 STOP 后清理失败可能永久保留 owner 的限制；先确认可恢复的实际资源路径及绑定回执／独立锁库顺序。[研究](../../../../../design/ssh-factory-close-recovery.md)。

## 2026-11-27 接续：首次取消与在途关闭（实现待测）

- [x] 对 terminal／session 首次取消与已准入关闭建立精确等待、未知结果保留及关闭完成与共享 STOP 的原子顺序；静态复核补齐端口层竞争。已确认关闭不得重复，独立 session／child 所有权保留。[合同及边界](../../../../../design/verification.md#20261127-ssh-first-cancel-close)。
- [ ] 由用户安排的执行方以确定性屏障验证两个顺序、在途异常及回调／资源关闭、owner 释放和多跳混合；真实 Android Service 与设备另行授权、验证。
- [ ] 解决普通工厂关闭自行发布 STOP 后、资源清理失败也可能永久保留 owner 的恢复限制；不能以当前两层本地准入推断其他 callback／lease、创建期或整链清理已完成。

## 2026-11-27 接续：测试报告审核

- [x] 独立核对执行方的 release 与 host JNI 报告，记录可核实的 JVM、日志及摘要，并将输入证据不完整或日志描述不符的两份报告退回；不把局部证据当作整份报告批准。[审核记录](../../../../../design/verification.md#20261127-ssh-handoff-report-review)。
- [x] 11-30 接受历史 host JNI 报告更正，并将无法补全原 APK 输入身份的 release 补证作为 `inconclusive` 报告接受；不将该报告的接受等同于产品通过。[后续审核](../../../../../design/verification.md#20261130-ssh-handoff-review)。
- [ ] 验证真实 owner 停止预算；native 在途效果仍需额外 hook。父任务仍为 `in_progress`。

当前测试由用户安排的其他 agent／session 执行，Codex 负责交接和独立审核；[测试单与协议](../../../../../design/agent-test-handoff.md)。后续实现继续沿本父任务推进，计划中的能力不视为已通过测试。

## 2026-11-27 接续：终端接续明确未开始的会话撤销（局部完成）

- [x] 接续原 session 已确认 native 撤销未开始时的端口取消：在原会话与 terminal owner 之间传递可证明的重试状态，按原所有权调度有界重试，成功后继续正常关闭。
- [x] 实现限于 `SshNativeSession` 的取消／逐跳聚合、`SshTerminalSession` 的端口取消与关闭调度及必要测试；JNI 抛错或混合未知结果不能按未开始重试，已开始的 close、callback-only 清理与其他 owner 各自保留原约束。自动重试耗尽后保留原 owner，并允许后续明确 Stop 再次尝试；内部 `stop()` 不重置同一次外部 Stop 的预算。
- [x] 定向 JVM 和真实 host JNI 故障注入检查明确未开始、重复明确未开始、未知 begin／end、后续独立取消在途和多跳混合结果。[验证](../../../../../design/verification.md#20261127-ssh-terminal-session-cancel-retry)。首次取消与已准入 close 的竞争仍保留原有未确认处理；此切片不开放逐跳首次信任，不推定 Android 生命周期或设备结果。

## 2026-11-23 接续：逐跳首次信任（进行中）

- [x] 将原连接 shared STOP 接入选定 Java／JNI 凭据复制及 native 认证、签名和传输效果；逐跳效果仍保留原生 generation。独立撤销、信任写入及整链清理未由此完成。[实现](../../../../../design/verification.md#20261127-ssh-native-stop-effects)／[本地验证](../../../../../design/verification.md#20261127-ssh-shared-stop-verification)。
- [x] 为密码／口令／KBI 邮箱及主机指纹审阅的票据、答复和 owner 转交，以及配置凭据 mutation context、自动保存 context／字节接管增加共享 STOP 局部准入；共享 effect fence 撤销异常时仅擦除连接器仍独占的排队字节并取消提示。[实现](../../../../../design/verification.md#20261127-ssh-prompt-mutation-stop)／[本地验证](../../../../../design/verification.md#20261127-ssh-shared-stop-verification)。
- [x] 为选定已启动材料、延迟 key phrase 和自动保存安装加入 shared STOP 局部准入，并按精确 owner 清理不确定回执对应的预览；处理旧 owner 撤销未知时已锁屏的新请求结果。实施时停止测试，后续已做本地回归，Android 生命周期仍未验证。[实现](../../../../../design/verification.md#20261127-ssh-started-material-preview)／[本地验证](../../../../../design/verification.md#20261127-ssh-shared-stop-verification)。
- [x] 服务在同步取消回调前发布精确 owner，创建结果结算不被屏锁／服务拒绝抢先覆盖；bridge 对实际结果最多尝试一次回复，并保留已知不确定回执。[合同](../../../../spec/backend/ssh-stop-ownership.md)／[验证与限制](../../../../../design/verification.md#20261127-ssh-result-delivery)。
- [x] 将未启动 connector 的材料退役与真正 create／共享 STOP 准入排序，保留已接管 factory 的原 owner；覆盖构造器和同步 attach 失败。[合同](../../../../spec/backend/ssh-stop-ownership.md)／[最终验证与边界](../../../../../design/verification.md#20261127-ssh-connector-retirement)。
- [x] 锁库、后台及 trust epoch 失效失败时擦除 Java key 并保留未确认 lease；真实 lease destroy 失败向 shared owner 报告，保存不确定回执不会被锁库清理异常覆盖。[合同](../../../../spec/backend/ssh-stop-ownership.md)／[验证与边界](../../../../../design/verification.md#20261127-ssh-vault-revocation)。
- [x] 共享停止及首因先于 native 撤销可见；未附着 owner 清理、终端连接结果和 connector handoff 与停止排序，未确认时保留原 owner，普通可重试关闭仍按原合同等待。[验证及限制](../../../../../design/verification.md#20261125-ssh-stop-owner-delivery)。
- [x] 增加 terminal 本地停止准入：native 撤销异常时拒绝新的 terminal I/O 和输出、擦除排队输入并保留未确认的 terminal owner；已准入操作可能稍后完成。[合同](../../../../spec/backend/ssh-stop-ownership.md)。
- [x] 为 session 自身及 shared view 的撤销、callback／revoke 和 close 增加独立确认状态；明确未开始可按原对象重试，未知结果保留原 owner。[会话合同](../../../../spec/backend/ssh-stop-ownership.md)／[视图合同](../../../../spec/backend/ssh-stop-ownership.md)。
- [x] 信任回执确认按停止请求排序，避免 native 撤销仍等待或异常时误确认可能已写入的 NEW／CHANGED 回执；已确认的先前回执保持原结果。[合同](../../../../spec/backend/ssh-trust.md)／[验证](../../../../../design/verification.md#20261125-ssh-trust-stop-order)。
- [ ] 完成跨层取消异常修复：host-review 后的信任写入、其余 mutation／operation、已准入材料后续清理、独立 callback／session／vault 撤销与其他 native 效果、其他显式 operation 移除、vault begin 失败后的独立 lease／role、创建期内部 session 与整链释放仍需统一处理；terminal 首次取消与已准入 close 的新实现仍待测试并保留工厂关闭失败的恢复限制。bridge 至多尝试一次回复，不能证明实际送达。局部门禁不是创建期或持久化保护。[当前实现与边界](../../../../../design/verification.md#20261127-ssh-first-cancel-close)。
- [x] 补充 `StrictHostKeyChecking ask` 下真实双 sshd 的未知跳板／未知目标拒绝基线，分别确认认证前无密码、无信任写入；模拟 UI 覆盖两跳指纹和密码的实际 endpoint 顺序。[验证](../../../../../design/verification.md#20261123-ssh-jump-product-open)。
- [x] 为真实 child NEW 增加 native-only 临时 pin 与签名 KEX pending，禁止由其产生凭据证明、认证或 shell；默认生产路径继续拒绝 NEW。ARM64/QEMU 合成加密子连接专项及独立源码复核通过，JNI 和持久化仍未接入。
- [x] 用测试专用 JNI hook 接入真实 Java callback、加密库和 child：核验 receiver/source/候选身份、重放和清理重试；生产 JNI 不注册 hooks，时点检查不等于写入授权。
- [x] 修复 provider/source/receipt 嵌套 invalidation 失败时的精确 owner 清理重试；区分禁止新用、清理完成与 begin/end 结果不确定，不重复结束全局 invalidator，child 关闭未完成时也不得继续发送。已 adopted 与未 adopted 路径均经真实 JNI 故障夹具验证；旧的其他 invalidation 路径不由此推定覆盖。[结果](../../../../../design/verification.md#20261123-ssh-jump-provisional-new)。
- [x] 增加受原始逐跳期限和 effect generation 约束的 native-only 保守空闲快照，以及独立的邮箱锁外轮询骨架；前者拒绝任何已观察到的 child 入站数据，后者仍使用普通 Review，二者没有接入产品或互相接通。[合同](../../../../spec/backend/ssh-proxyjump.md#scenario-provisional-new-idle-snapshot-and-review-waiting)。
- [x] 在测试专用真实 child／JNI 中构造绑定原始签名候选和来源的一次性非授权审阅对象；新增独立的 AEAD 受限输入原语，可分段检查并丢弃一条合法广告的 `EXT_INFO`。该阶段两项均非产品能力，后续测试夹具接线见下条。[合同](../../../../spec/backend/ssh-proxyjump.md#scenario-signed-new-fixture-review-and-bounded-extension-input)。
- [x] 测试夹具内将签名票据绑定精确 child，以原逐跳期限在 owner 线程推进父连接／relay／受限 JNI poll；同意后非 idle 继续等待，缺 poll 入口及失效状态拒绝。该切片不提交信任或交付凭据。[验证](../../../../../design/verification.md#20261123-ssh-jump-pending-integrated)。
- [x] 测试夹具内在同意和提示关闭后一次性保留精确候选；provider 与候选别名的消费竞争、关闭及邮箱取消按各自锁序拒绝或撤销。保留不授予写入、凭据或跨链取消准入。[验证](../../../../../design/verification.md#20261123-ssh-jump-candidate-reservation)。
- [x] 由原 provider 一次性转交已保留的测试候选正文，保持原 owner／child 约束及相关关闭时擦除；该对象仍不授予信任写入或认证能力。[验证及代次反例](../../../../../design/verification.md#20261125-ssh-jump-candidate-transfer)。
- [ ] 将用户指纹审核移到 native step／JNI 锁之外；设计 pending 期间不认证的子连接输入检查、父连接与 relay 推进和明确的审核期限。现有 child `step()` 与密码提示 poll 均不能直接用于此状态。[调用链](research/proxyjump-new-post-kex-review-20261123.md)。
- [ ] 将测试夹具的可取消待审流程安全接到产品，并补受限解析器异常、扩展广告和 JNI 远端断开等负例；不能把时点空闲采样、单次签名就绪或普通 NEW Proof 当成写入准入。
- [ ] 建立同一候选与签名证据的一次性信任写授权及撤销／持久化回执；评估先退役旧链再提交，不能复用已关闭的 role／view 或兼容测试入口。候选消费、逐跳期限、generation 和不确定回执须共同处理，避免将时点采样当成保留。[锁序与清理研究](research/proxyjump-new-trust-cas-retry-20261123.md)／[写入边界](research/proxyjump-new-write-boundaries-20261123.md)。
- [ ] 另行完成首跳 NEW：它是无上游 relay 的 JUMP 角色，不能直接套用普通直连审核／写入及 child-only pending；须保留逐跳期限、精确来源和写入后的 revision 保护。[首跳研究](research/proxyjump-root-new-trust-20261123.md)。
- [ ] 解决明确重连结果的发布、service owner 真正释放、配置 binding 刷新和逐跳重新确认，再以真实 sshd 和 Android 分层验证。

## 2026-11-23 接续：受限单跳已贯通，首次使用未完成

- [x] 开放已知主机、逐跳已保存密码确认的单跳产品路线；多跳在联网前拒绝，配置列表与 `ProxyJump none` 同步。
- [x] 在本机隔离真实 sshd 验证正式 connector、加密库与 JNI：目标 PTY、错误目标密钥、目标确认取消、多跳拒绝和清理；完整 Flutter／JVM／lint／release 构建通过。[验证](../../../../../design/verification.md#20261123-ssh-jump-product-open)。
- [ ] 完成逐跳首次主机指纹核验和受保护写入；尤其目标只能经跳板访问时，不能假设用户已能预置信任。保持祖先撤销、CAS、代次、取消和可能已提交未确认的顺序。
- [ ] 完成每跳当次输入／保存密码、逐跳私钥和 KBI，随后扩展多跳、后台生命周期与设备验证。已开放的受限切片不能代替父任务全部验收。

## 2026-11-23 接续：产品入口与逐跳确认（进行中）

以下是本轮开放之前的历史检查点；当前状态以上一节为准。

- [x] 对精确生产路线准备接入逐跳角色、会话和清理草案；在实际保护与互通完成前，产品总门禁在联网及认证交付前拒绝跳板。
- [x] 增加每跳已保存密码的明确确认协议及界面；单独提示真实 endpoint、只允许确认或取消，仍不代表产品跳板可用。
- [x] 将本机 Docker 实测推进到原样生产 connector：跳板被前置拒绝、普通配置直连真实 sshd 并执行 shell。该次为中间源码快照，最终版本需重建重跑。[验证](../../../../../design/verification.md#20261123-ssh-jump-product-gated)。
- [ ] 完成并独立复核祖先取消、库和 view／role 失效与实际 secret clone、JNI 复制和密码建包的共同顺序。当前实验性失效／排空骨架尚未接入真实效果，不构成可开放许可。
- [ ] 为每跳接入服务端方法发现和实际配置优先顺序；现有草案仅检查配置包含 password 就提前提示并直接发起认证，不能开放。修复等待用户确认期间误 step 已完成 KEX session 导致的 `SSH_SESSION_COMPLETE`；同时维持当前跳、祖先及 relay 活性。核对逐跳 `ConnectTimeout` 的起点及用户交互耗时。
- [ ] 在不修改生产门禁或源码的前提下，验证已知主机、逐跳确认的真实跳板登录及逆序清理；再扩展首次／换键信任、当次输入、私钥、KBI、多跳和后台。列表需与最终连接策略同步开放，并覆盖 `ProxyJump none` 和原预算。

## 2026-11-18 接续：受管 ProxyJump 前置能力（进行中）

1. [x] 核对现有固定 OpenSSH 解析、direct/profile 拒绝门禁和旧探针的覆盖边界。[设计](../../../../../design/ssh-proxyjump.md)。
2. [x] 增加只读原生有序跳板声明，复用既有解析和原始生命周期；不得视为完整逐跳连接计划或解除现有拒绝。
3. [x] 运行实际解析器和原有连接门禁回归，记录结果与剩余逐跳配置、认证、信任和传输工作。[验证](../../../../../design/verification.md#20261118-ssh-proxyjump-declaration)。
4. [x] 在同一受保护配置快照上实现原生逐跳有效配置、嵌套优先级、有限循环检查和累计预算；链构建失败不公布部分结果，清理失败可重试。[验证](../../../../../design/verification.md#20261118-ssh-proxyjump-route)。
5. [x] 增加只允许已认证 JUMP 角色使用、绑定下一角色的原生 `direct-tcpip` 通道；扩容至八跳加目标的九个角色，并用双层合成 SSH 验证独立主机证明、认证与终端数据。[验证](../../../../../design/verification.md#20261118-ssh-proxyjump-channel)。
6. [x] 增加由跳板通道持有的原生有界本地字节中继，覆盖背压、半关闭、取消与中继／父会话的精确清理顺序；双层 SSH 中下游服务端仍由测试驱动。[验证](../../../../../design/verification.md#20261118-ssh-proxyjump-relay)。
7. [x] 增加内部原生子连接与递归祖先证明；保护已排队子端密文、callback 角色／所有权、原线程重试及 fd 复用，并用多层合成链验证。[合同](../../../../spec/backend/ssh-proxyjump.md)、[结果](../../../../../design/verification.md#20261118-ssh-proxyjump-child)。
8. [x] 在原生客户端和实时配置求值器之间独占活跃 borrow，保留构造失败、原所有者清理重试及内部线性指针边界。[合同](../../../../spec/backend/ssh-stop-ownership.md)。
9. [x] 修复现有直连 NEW／CHANGED 信任写入和 native 确认之间的取消／屏锁回执，保持凭据保存与服务错误的已有优先级。[合同](../../../../spec/backend/ssh-trust.md)。
10. [x] 增加绑定真实 native child 分派回调的顺序祖先证明检查，拒绝伪造/直接调用；这是内部时点检查，不授予效果能力。ARM64 多层专项已通过。[合同](../../../../spec/backend/ssh-proxyjump.md)、[验证](../../../../../design/verification.md#20261120-ssh-callback-output)。
11. [x] 对现有 Java 终端 data 和 replay 快照按 owner／代次与取消顺序准入；已准入 listener 的物理完成、role/view/祖先独立失效仍有明确边界。[合同](../../../../spec/backend/ssh-stop-ownership.md)。
12. [x] 增加仅在真实分派范围内可用的私有 JNI 时点检查，绑定精确 Java receiver、callback、原线程与环境，不重入 session 表；该原语尚不参与产品效果。
13. [x] 用主机 JVM 将真实 JNI callback／session 锁和原生一跳、两跳加密合成链串在一起，验证 host／KEX／选中凭据回调、直接及更深祖先取消、精确 receiver 与字节擦除；测试使用自有 Java receiver 和手工 session 登记，不构成产品连接。[验证](../../../../../design/verification.md#20261120-ssh-callback-jni-multihop)。
14. [x] 增加已建立子端后的原生跳板逐跳晋升、双向链证明和认证权限退役；受管视图撤销与最终借用释放共同排序，发布前复核角色期限。该原语没有共享 Java 租约或产品后台 owner。[合同](../../../../spec/backend/ssh-proxyjump.md)、[验证](../../../../../design/verification.md#20261120-ssh-jump-retain)。
15. [x] 用真实加密库的基础测试确认第一次信任提交推进 epoch、使旧请求失效，并拒绝新请求携带的旧内容摘要；夹具使用兼容测试入口和内存 Store，不等同产品多跳。
16. [x] 用同一真实 native 受管句柄和三个独立 borrow 运行三层 SSH／目标 JNI 合成链，覆盖逐跳晋升、统一撤销、回调内撤销及确认句柄最终释放；Java 共享 lease 和实际信任效果仍未实现。[验证](../../../../../design/verification.md#20261120-ssh-shared-view-native)。
17. [ ] 沿[连接主线](../../../../../design/ssh-proxyjump.md#连接主线与阻塞顺序2026-11-20)完成产品链，而不是继续把孤立前置测试视为交付：
    - [ ] 实现并接入精确 Java 共享租约的链 owner：各 native 借用独立退役，未完成的借用阻止普通关闭；锁屏／取消立即撤销，清理失败由原 owner 重试。内部 owner 和会话打开重载已实现并经分层验证；产品连接器、真实跳板晋升及其他 native owner 的完整清理尚未接入。[结果](../../../../../design/verification.md#20261120-ssh-shared-java-view)。
    - [ ] 接入生产 JNI 父子会话与逐跳角色编排，保留完整的失败清理所有权；先保持产品拒绝门禁。内部 Java／JNI 子会话 owner、跳板状态／中继／晋升及失败清理已实现；产品连接器、真实角色链和后台 owner 尚未调用。[结果](../../../../../design/verification.md#20261120-ssh-jump-jni-owner)。
    - [ ] 使每跳 native 主机分类和 Java trust CAS 使用同一份当前受保护信任来源。内部 fresh Java/JNI owner 已绑定同次真实库读取的 child receipt／wire，逐类 host evidence 复核 base digest；fresh 敏感效果在真正的祖先 guard 实现前主动拒绝，原租约继续负责撤销。真实 vault／生产 Java callback／JNI 尚未同次贯通，own CAS 后的更新来源及最终效果仍待实现；旧无来源 child 入口仅供 fake view／fake native 测试，受管 lease 或生产 JNI binding 会被拒绝。
    - [ ] 分离整条链的共同身份与每跳账号身份，保持旧角色格式兼容；逐跳保存凭据各自按 host／port／username／key 精确绑定。内部 v2 已区分 chain／target 且拒绝混版本。每跳 trust provider 现在独占一次性 receipt，共享取消并聚合未确认写入；下一跳须消费已认证 parent session 的精确 `JumpAdmission`。该准入只顺序检查 Java 祖先，不是 native 效果原子 guard；产品 factory 尚未发行逐跳角色，同一 hop 的多笔写入另需设计。
    - [ ] 让逐跳认证及审阅展示实际 endpoint／账号。密码、私钥口令和 KBI 提示及 NEW／CHANGED 审阅已携带实际角色的 endpoint／hop，审阅分别等待每笔确认；排队后的失效 NEW 在发布前复查，但检查与发送非原子。产品多跳 factory、各跳密钥选择及可信路由绑定后的跳板换键审阅仍未完成。
    - [ ] 将实际祖先撤销、信任提交、秘密最终复制及输出发布建立共同顺序，处理持久化结果不确定及清理重试；用真实 Java／秘密库／JNI 联合验证一条单跳链。
    - [ ] 完成多跳、后台 owner、界面及真实服务器互通；当前语法循环检查不证明实际端点无循环。实际终端 NativePort 已能冻结并调度内部父子链、逐跳保留和逆序清理，但产品 factory、真实效果及后台端到端仍未完成。[设计](../../../../../design/ssh-proxyjump.md#java-终端的跳板链调度)。全部门禁及授权范围内验证完成后才考虑开放产品连接。
18. [x] 按用户授权创建可重建的本机隔离 Docker 测试环境，贯通真实 sshd 上的原生单跳正向和错误目标密钥拒绝；生产 Java／JNI／vault 产品链及多跳仍在第 17 项。[环境](../../../../../design/ssh-proxyjump.md#本机隔离-openssh-跳板测试环境)、[验证](../../../../../design/verification.md#20261120-ssh-jump-docker-interop)。

## 2026-11-18 隔离 OpenSSH 互通（指定板端到端通过）

1. [x] 在无网络的临时 OpenSSH／PAM 服务器上验证 ARM64 原生 KBI 首方法、密码 PARTIAL 后同连接 KBI、拒绝与 PTY shell。
2. [x] 验证默认 Flutter 表单的主机指纹、服务器问题、隐藏回答及零问题轮次；该测试使用模拟桥接。
3. [x] 用户授权后执行指定板隔离 UI 仪器测试，串起默认表单、Android JNI 和标准 OpenSSH；两条路径通过，测试资源已清理。[设备验证](../../../../../design/verification.md#20261118-ssh-openssh-android-ui)。
4. [x] 核对旧入口与 config 自动顺序的差异，决定暂时保留独立 KBI；它仍可直接选择配置允许的 KBI，避免先询问排序更前的密码。[决定](../../../../../design/ssh-server-driven-authentication.md#独立交互认证入口)。
5. [x] 记录具体结果、失败重试和未测范围；父 1008 保持进行中。[本地验证](../../../../../design/verification.md#20261118-ssh-openssh-interop)。

## 2026-11-18 自动凭据保存和复用（已安装并通过合成账户实测）

1. [x] 记录用户对已安装自动认证候选的逻辑验收，沿现有 1008／R10 处理保存与复用。
2. [x] 扩展原受保护提示，在同一连接与尝试内处理本次输入、明确保存和使用已保存项。
3. [x] 复用同库精确身份读写与原有取消合同，覆盖拒绝后续接、shell 成败、前后台及迟到结果。
4. [x] 执行跨层复核、Flutter/JVM 回归和 APK 构建验签。[本地和候选证据](../../../../../design/verification.md#20261118-ssh-automatic-credentials-local)。
5. [x] 保留数据安装候选，在指定板用隔离应用完成密码 Flutter 界面和私钥口令 Android 桥接／JNI 的合成账户测试。[安装与实测](../../../../../design/verification.md#20261118-ssh-automatic-credentials-device)。
6. [ ] 真实服务器验证。

## 2026-11-16 服务器驱动的认证流程（进行中）

1. [x] 将配置实际允许的三种方法及其优先顺序作为有界的类型化计划传递并冻结；旧计划
   和显式连接语义保持，测试实际 OpenSSH 默认／首值／Include／禁用／非法选项。
2. [x] 扩展同一认证会话的真实方法发现、无凭据成功、所需方法选择及 PARTIAL 状态，
   保持同一角色、KEX、目标、原期限和一次性证明；覆盖密码、KBI、所选私钥及拒绝。
   自动路径已接入，等待用户输入时的空闲会话轮询问题已修正并完成本地分层回归；
   实际 Android JNI、指定板及真实服务器仍需独立验证。
3. [ ] 在受保护的同一连接中按需请求密码／私钥口令或服务器问题；保持保存凭据的
   用户选择、取消、后台、锁屏、迟到回执及秘密清理。
   本次一次性输入及已有兼容入口已接入；自动提示尚不支持保存或复用已有凭据。
4. [ ] 改造目标与可选私钥表单、旧入口及重连，完成合成协议／JVM／Flutter／布局检查；
   只有新流程完整通过后才移除原独立 KBI 首方法入口。
   默认自动表单和受保护重连已接入并通过本地测试；独立 KBI 仍可在“其他认证方式”
   中使用，设备端实际链路和人工体验尚待验证。
5. [ ] 同步设计、规范、验证和接管；设备、实际 Android JNI 与真实服务器分别按当前
   授权验证，完整 1008 父任务仍开放。
   本地结果及失败重试见[验证](../../../../../design/verification.md#20261116-ssh-server-driven-auth)。

## 2026-11-16 认证启动主机证明失败诊断（本地验证）

1. [x] 核对 password／publickey 同步选中凭据回调、session 失败映射、原认证期限和
   上轮写入／取消／owner 终态合同；不扩展 KBI 首方法或更改认证顺序。
2. [x] 复用严格诊断裁决，覆盖密码及私钥开始认证时的同回调证明异常；采用原认证
   guard，不延长原期限、不重放 native、不读取额外秘密。
3. [x] 用真实 Java 凭据回调和跨角色证明构造合成拒绝，测试两种方法、一次读取门禁、
   timeout、取消、视图失效、持久写入及无关异常；完整 JVM、lint 和必要 Flutter 检查。
4. [x] 同步规格、设计、验证与接管，保持父任务进行中，区分 JNI／设备／真实服务证据。
   [结果与首次断言失败](../../../../../design/verification.md#20261116-ssh-auth-proof-diagnostic)。

## 2026-11-16 KEX 主机证明失败诊断（本地验证）

1. [x] 为同一回调的固定证明失败提供只读、受原角色和取消状态约束的诊断；保留会话终态。
2. [x] 仅在 KEX 失败路径重验产品取消、秘密库、原期限及更短传输期限；已有受跟踪
   凭据／换键信任写入则保留原中止结果，其余情况下才返回固定证明错误。协调 owner
   发布与 Stop／锁屏的先后，不改变其他错误的处理。
3. [x] 覆盖实际 Java 回调到连接器的合成链、取消／锁屏／超时／视图失效、非证明错误、
   无重复 native 调用和写入不确定优先级；执行相应 JVM、lint 和必要构建检查。
4. [x] 同步设计、规格和分层验证证据；父任务继续，设备及真实服务器不由本地合成
   测试推定。[实际结果](../../../../../design/verification.md#20261116-ssh-host-proof-diagnostic)。
5. [x] 认证启动回调还会复查主机证明：后续已按原认证期限、一次凭据读取和写入
   不确定合同覆盖错误传播，见本文件顶部的认证启动增量。

## 2026-11-16 配置服务器保活（本地完成，设备待验证）

1. [x] 对照 R6／AC3、当前 strict config gate、固定 OpenSSH 10.6p1 与现有 session
   owner；确认 `./hako flutter --version` 可用。确切范围见
   [研究](research/server-alive-20261116.md)与[设计](../../../../../design/ssh-server-alive.md)。
2. [x] 扩展 native effective config 和 direct/profile 计划 wire；默认、优先级、边界和
   旧版本解析测试通过。只开放这两个实际消费的选项。
3. [x] 连接器将受保护配置快照冻结到原 native 会话；手动及未配置连接禁用，覆盖
   密码／私钥／独立 KBI 的生产投影与配置变更保护。
4. [x] 在加密 session pump 实现保活请求、已排序答复、输入延期、无响应阈值及关闭；
   执行同 socket 加密协议与失效、背压和生命周期回归。
5. [x] 完成 JVM／native／必要 Flutter 与构建检查，逐层报告实际证据并更新 spec、
   设计与验证记录；实机和正式 APK 更新不由本轮继续任务自动授权。
6. [x] 用户授权后备份旧公开 APK、保留数据更新并启动；进一步授权直接修改测试 Host，
   回读确认原内容完整。指定板经实际 JNI／加密 SSH 与合成服务完成认证并发送 69 次
   保活请求，结束时精确清理本次终端、服务和专用 ADB。
   [设备证据及重试](../../../../../design/verification.md#20261116-ssh-server-alive-device)。
7. [x] 已授权候选在指定板通过受限合成服务的设备无应答、后台及锁屏清理验证；
   [真实结果与失败重试](../../../../../design/verification.md#20261116-ssh-screen-lock-and-early-output)。
8. [x] 修复验证中发现的 shell 提前输出时序问题；本地协议回归及候选构建完成。
   用户授权后保留数据更新指定板，提前输出时序与终端显示复测通过。
   [证据](../../../../../design/verification.md#20261116-ssh-early-output-device)。
9. [ ] 用户本人体验、真实服务器及其他环境另行验证；不据这些合成路径推定完整
   1008 父任务验收。

## 2026-11-16 接续与设备体验准备

1. [x] 恢复当前父任务，核对候选摘要、签名和上次冻结的 7 个 Java 文件。
2. [x] 从任务会话恢复合成夹具，移除测试口令输出并完成本机回环自检；记录沙箱限制
   和当前本机地址／端口检查。[结果](../../../../../design/verification.md#20261116-ssh-resume)。
3. [x] 用户回复“授权”后核对指定板和候选，备份旧公开 APK，保留数据更新并启动；
   合成服务已限时开启并提供公开指纹。[交付记录](../../../../../design/verification.md#20261116-ssh-auto-question-delivery)。
4. [ ] 用户对本轮体验回复“正常了”，并询问是否移除独立交互认证入口；当前只读核对
   显示该入口仍覆盖独立首方法。具体测试分支及后续首方法发现方案按反馈继续，
   不据整体反馈推断完整父验收。[记录](../../../../../design/verification.md#20261116-ssh-interactive-entry-feedback)。

## 2026-11-13 连接心智模型重整（用户要求继续实施）

1. [x] 按用户确认的新体验，冻结 host-only 选择结果和自动／旧严格续接模式的 typed
   请求；保留未携带新字段的旧调用语义，验证非法混合参数及原配置最终准入。
2. [x] 在 Java connector 按实际 config 冻结是否能继续；首方法单独成功保持可用，
   仅真实 PARTIAL 且服务端列表允许时走同连接 KBI，保持原凭据、role/KEX、超时、
   换键事务和最终 SUCCESS 门禁。补 config 不允许／不需要及方法拒绝的生产边界测试。
3. [x] 连接页将配置选择和认证选择分层；修复 key-only 取消、binding／key 漂移、
   缺失 User、返回／背景；重排目标、认证、私钥及错误呈现，并移除先验续接勾选项。
4. [x] 按项目主题重排换键弹窗，保留全部真实指纹、来源、溢出可访问性、显式决定与
   原受保护时序；用真实字体预览宽屏／窄屏／横屏／大字号并审阅。
5. [x] 定向测试后执行 Flutter 全量与分析、Android/JVM/lint、必要的原生实际协议和
   签名／来源检查，重新构建可审阅候选并更新设计、规约和任务记录。
6. [ ] 新候选已获当前授权并更新指定板；本轮体验“正常了”的反馈见上节，具体分支未
   逐项说明。不借用旧 b3db… 的反馈推断本版各分支通过。父 1008 保持 in_progress。

源码与本地候选 `1260aae3…` 已完成；首方法前的自动发现未实现，KBI-only 首方法仍
用独立入口。完整检查、录像事实、证据层级和安装边界见
[本次验证](../../../../../design/verification.md#20261113-ssh-auto-question-local)。

## 本机任务共享资料（2026-11-13）

用户为本任务的开发板 ctOS 秘密库操作提供了口令，保存在本机被 Git 忽略、仅用户可读的
`.devhome/ctos-ssh-terminal-vault.secret`。后续 agent 仅在用户授权的设备／秘密库操作中
使用；不得将口令写入任务正文、命令参数、日志或提交。文件可能失效或不存在，应按当前
目标和权限核对；不据此推定其他设备操作已获授权。

## 2026-11-13 人工体验反馈接续

1. [x] 原地呈现有来源和旧指纹的忘记确认，保持受保护事务和失效语义。
2. [x] 调整资料与密码管理展开区域的排版及间距；保留窄屏、大字与键盘回归。
3. [x] 查证服务后续消失，实测连接拒绝／握手中断并补充错误映射；截图故障的唯一原因未知。
4. [x] 本地回归、指定板隔离 UI 两种认证全流程、自建资源清理及同板保留数据更新。
5. [x] 收集用户对本轮修正的人工反馈：“可以；目前能够接受了”。
6. [x] 用户随后允许部分提交；相互依赖的 SSH 改动已提交为 `1546575`，排除无关任务。
7. [x] 核对主机键错误码歧义；真实 CHANGED 与证明绑定异常采用不同错误码，保持拒绝和
   原恢复确认；按新反馈记录密码→KBI 人工通过。
8. [x] 收集 config 私钥续接人工反馈：用户回复“功能通过”。源码增加部分成功的针对性
   提示和弹窗按钮圆角，该源码尚未安装，不能扩写为修正后视觉验收。
9. [ ] 继续研究被回调取消覆盖的证明错误精确诊断；不得改变真实取消／超时及写入不确定
   结果的优先级。[当前限制](../../../../../design/verification.md#20261113-ssh-proof-errors)。
10. [x] 按用户审阅批准的方案实现指纹变化的一次核对、显式信任并继续，以及配置主机
    快捷入口；本地分层核实信任来源、签名、事务、受保护记录和生命周期。设备验收另列。

### 换键交互执行顺序（用户已批准，本地完成）

1. [x] 核对上述反馈、[原生信任／KEX研究](research/host-key-recovery-flow-20261113.md)
   及[界面研究](research/host-key-recovery-journey-20261113.md)，冻结 source/key/role/
   deadline 与 provisional 证据、候选所有权、一次决定和不确定终态的跨层合同。
2. [x] 同 socket 合成 KEX 探针：精确 key 临时批准→签名及 NEWKEYS→原来源 CAS→
   正式 host/KEX 证明→选定凭据；核验 own-CAS epoch、原 view、短连接期限和回调重入。
   若不能证明安全和可用，停在失败边界并更新方案，不伪造一次确认成功或回退到静默信任。
   其中 CAS 为模拟；实际加密秘密库 CAS 由独立 JVM 测试，不能合称设备端到端通过。
3. [x] 接受保护的单次新旧指纹确认及连接进度；仅显示本次实际来源的记录，异常保持
   清晰阻断，常规成功无额外忘记回执或重连确认。保持后台／锁库／取消及迟到结果语义。
4. [x] 提供连接目标区配置主机快捷入口，沿受保护选择和显式选认证／私钥；校验取消、
   旧公开选择重验证、配置或 key 更改、窄屏和大字，临时秘密不回填。
5. [x] 运行 native 实际加密协议／签名失败／源冲突／受限记录、JVM 生命周期和
   Flutter 点击／布局回归及全量检查与候选构建；独立复核并同步规范、设计及实际证据。
6. [x] 用户单独授权后，备份旧公开 APK，保留数据更新指定板并启动；核对实际 APK、
   签名及公开应用身份。[安装记录](../../../../../design/verification.md#20261113-ssh-changed-one-decision-install)。
7. [ ] 用户在限时合成服务上验证真实 JNI／SSH 换键连接及人工视觉体验；提交和父任务
   结束不能由本地或安装通过推定。[本地记录](../../../../../design/verification.md#20261113-ssh-changed-one-decision)。

## 2026-11-13 连接界面与冲突恢复

1. [x] 核对用户截图、整体布局反馈及已有主机信任安全合同，检索Flutter表单与对话框建议。
2. [x] 调整连接表单主次；保留各认证模式、密码／口令管理和忙态／生命周期语义。
3. [x] 实现精确目标的主机密钥变化对话框及复用原查询、预览、确认与提交；覆盖并发与取消。
4. [x] 运行定向及完整Flutter检查、必要构建和实际布局验证；对指定开发板执行本轮授权的
   隔离／合成界面操作，记录实际结果及清理，未跑项不标通过。
5. [x] 完成复核并同步设计、变更历史与验证；助手操作通过后交用户人工验收。

正常候选已按用户批准保留数据更新指定板并启动；后续追加修正及人工反馈见上节。

## 2026-11-06 正式交付完成，等待人工体验

- [x] 用户报告设备恢复，沿既有授权核对冻结来源／实际目标并备份公开旧APK。
- [x] 一次install-r更新正常418f6d13…，实际APK／签名及保留身份全部核对通过。
- [x] MainActivity实际resumed；自有ADB15061进程／监听及日志已清理。
- [x] 独立23组原始回执／实际APK及来源复核通过，只关闭本次更新／启动交付范围。
- [ ] 收集新增MFA／config密码流程人工体验；提交及完整父任务归档仍待对应授权／验收。

[实际交付与限制](../../../../../design/verification.md#20261106-ssh-mfa-formal-install)。下方不可达步骤为历史。

## 2026-11-05 已授权正式交付，等待设备恢复可达

1. [x] 记录同板保留数据更新418f6d13…及启动授权；核对冻结源码／输入／APK／签名。
2. [x] 准备限定目标／身份／旧APK备份／一次install-r／后验及精确清理的控制器，
   6项纯测试、语法／本地来源检查及独立复核完成。
3. [x] 执行只读预检及一次同址重试；均为`No route to host`，未进入备份／安装／启动。
   私有ADB已清理，独立原始回执复核确认安全停止。
4. [ ] 待设备恢复可达或用户提供当前入口，沿现有授权重新核对身份并交付；随后收集人工体验。
   [证据及限制](../../../../../design/verification.md#20261105-ssh-mfa-formal-install)。提交／父任务归档仍未授权。

## 2026-11-04 接续：MFA方法串联已批准

1. [x] 恢复原1008父任务current，核对`bc933b5`及保留现有工作区修改。
2. [x] 核对native／Java／callback／config／UI方法边界及RFC4252/4256；
   写入[范围／设计／MFA1–MFA6建议](../../../../../design/ssh-mfa-authentication.md)。本步无运行验证。
3. [x] 用户回复“开始”，批准两条链、显式默认关闭的续接选项、手动／config覆盖及首方法直接SUCCESS语义。
4. [x] 细化严格计划／阶段／结果wire与config实际顺序，整理implement/check上下文后分派
   trellis-implement；保留原期限／证明／一次秘密消费与SUCCESS-only服务交接。
5. [x] 先完成真实native双阶段加密协议及失败矩阵，再接Java/JNI生命周期与typed Flutter；
   专项检查通过后运行Flutter analyze/test、JVM回归、native回归及正常／隔离构建lint与APK审计。
6. [x] trellis-check独立复核；修正缺失User时重选key清空显式用户名，完整396及字体重验。
   最终JVM856／native2687087（含287236）严格64KiB、config7995、36PNG与两变体lint／
   三APK源／签名／JNI隔离审计通过。随机临时路径产物差异以21冻结输入与最终归档重跑收口。
   spec／设计／验证已同步；[详细证据](../../../../../design/verification.md#20261104-ssh-mfa-local)。
7. [x] 用户回复“授权”后，驱动／12纯测试／独立静态复核后实际执行：
   精确方法10.415秒、5auth／5PTY与取消／重放／配置禁用／保存保持通过，11项清理及
   独立原始运行复核PASS。首轮安装前缺包rc1空输出的驱动失败保留，应用／APK未改；
   只适配该实测返回约定后沿原授权重验。正式8b6c2a42…公开身份保持，真实账号未操作。
8. [ ] 实际设备／人工体验按后续结果收口；提交仍需human-required审阅及当前授权，不归档完整父任务。

阶段建议：先做受限两阶段链及阶段所有权，再做产品连接／重连，最后验证完整依赖闭包。
回退仅撤新增续接入口与协议接口，保留库、已导入key／信任和已交付三种独立认证。
本轮证据目录：`/tmp/ctos-ssh-mfa-20261104.BM2z8Wrk`。容器wrapper初次因sandbox的Docker
socket访问被拒，按现有hako前缀提权重试后Flutter3.35.7/Dart3.9.2可用；未改wrapper或权限配置。
UI采用合同末尾记录的项目UUPM Flutter检索／原组件决定，不新建主题／设计体系。
中断恢复：上述原临时证据目录已不存在，不再当作可复核证据；本轮新证据目录为
`/tmp/ctos-ssh-mfa-20261104.BZ6IOgdm`。产品源码在中断恢复时尚无改动。
研究已落盘`research/mfa-contract-20261104.md`；主会话已接受并在合同冻结CSASv3、
CSAPv1、CSCP/CSPPv3相对顺序能力，以及真正configPassword路径。前端／后端按文件所有权分派。
最终正常`418f6d13…`／隔离`0819dddb…`／测试`78e04242…`，30产品／测试源码与21生成
输入前后保持；原生成native差异及所有首次失败保留，未改构建脚本或放宽检查。
最终指定板证据`/tmp/ctos-ssh-mfa-20261104.BZ6IOgdm/platform/device-6rm2kyp2`，
失败`device-u3nqq1yw`；运行复核`device-runtime-review.md`，正常候选未安装／提交。

## 2026-11-03 KBI体验后的界面修正

用户确认其他认证体验通过，沿原1008完成三处视觉反馈，不新建/提交/归档。

1. [x] 记录反馈与局部设计，保留原认证和存储合同。
2. [x] trellis-implement修正认证弹窗选择及下方说明、保存选项状态、私钥操作一致性。
3. [x] 相关SSH110/最终KBI24、全量377 Flutter/analyze；42张实际字体/大字/窄横屏/
   hover/实际键盘focus，独立trellis-check本地复核PASS。
4. [x] 正常arm64构建47.2秒/lint38秒、来源/v2签名审计PASS；8b6c2a42…已沿本次
   同功能更新流程install-r交付指定板并启动，UID/数据路径/首次安装保持，ADB15057退出。
5. [x] 更新design验证/索引/变更记录及当前状态。
6. [x] 2026-11-04用户反馈“验收通过；可以提交”，修正后人工验收及本轮提交授权已获。
   按本轮明确范围提交，完整父AC与MFA串联保持开放，不归档父任务。

## 2026-11-02 当前增量：KBI实施

[KBI合同](../../../../../design/ssh-keyboard-interactive.md)与
[源码研究](research/next-increment-20261102.md)已准备，原1008继续in_progress。
用户“可以”已批准入口覆盖与MFA拆分；本轮按冻结合同分派本地实现，不扩展设备权限。

1. [x] 核对真实KBI缺口，区分已有Include单文件入口、major direct options及恢复关卡。
2. [x] 用户确认手动/config独立KBI、回答仅当次及方法串联MFA另行交付。
3. [x] 固定协议/源码研究、wire/限额/原期限/生命周期设计与spec上下文已收敛，
   分派trellis-implement（禁止子代理再分派），依native→Java/JNI→Flutter接口依赖推进。
4. [x] 专项及相关全量回归、实际字体布局、normal/fixture构建lint/签名/来源审计；
   trellis-check独立复核、spec/设计/证据更新。设备/真实账号只按当轮授权。
   本地374 Flutter/846 JVM、reviewed2399629 native/7115config及28字体布局/三APK审计通过，
   独立源码/产物/文档复核PASS，设备驱动仅准备；[实际证据](../../../../../design/verification.md#20261102-ssh-keyboard-interactive)。
5. [x] 用户另回复“授权”后，实际运行KBI桥接3/0/1、双信任组/取消/NEW/KNOWN/
   config/PTY及完整资源清理，8.348秒通过；正式5e70公开身份保持。
   重连只检查RAM目标mode/keyset/configAlias，未操作Android Flutter点击重连。
6. [x] 2026-11-03用户另授权保留数据更新正式50614d4d…并启动；实际APK/签名/UID/
   数据路径/首次安装及resumed核对通过，旧公开APK备份、专用ADB15055退出无监听。
7. [x] 2026-11-04人工体验通过并获用户明确提交授权；父完整AC及MFA串联保持开放，不归档父任务。

## 2026-11-02 接续：主机信任管理

状态：本地与指定板隔离JNI3/真实换键KEX/PTY及独立检查通过；用户“通过；可以继续；”
确认新增页面人工体验通过，沿原1008核对下一增量。
原task保持current/in_progress，不新建/提交/归档；正式更新已另获授权并完成，不操作真实账号。合同见
[主机信任管理](../../../../../design/ssh-host-trust-management.md)，验收HT1–HT8。

1. [x] 恢复最后已选增量，核对双对象、真实lookup、parser上限、原拒绝与现有票据。
2. [x] 补齐PRD/设计/执行顺序/上下文：分组查询与忘记、受保护政策阻断、原字节保留。
3. [x] 用户批准本轮方案后恢复原task指针，分派trellis-implement；prompt以
   `Active task: .trellis/tasks/10-08-ssh-terminal`开头，禁止子代理重复分派。
4. [x] Native先冻结有界版本化wire，实现真实parser查询/候选与span保留；补实际键/
   匹配/限额/故障/零外部效果测试。明确接入Gradle和固定材料runner，不修改pinned upstream。
5. [x] Java/JNI实现owned副本和严格wire、两种对象身份、source/candidate生产校验、
   单replacement/独立ticket/原context一次写入；覆盖跨种类、重放、取消/迟到、源变化/
   后台锁库和uncertain。
6. [x] Flutter实现typed四操作、资料页入口/表单/分组/本次预览确认，完整指纹和受限原因、
   原目标代次/回执保护；覆盖窄屏/横屏/键盘/大字和取消。
7. [x] 专项通过后执行全量Flutter/JVM/native旧矩阵、normal/fixture构建lint，核对
   frozen源码/APK来源与哈希；准备Android JNI/合成换键回归，编译不记作运行。
8. [x] trellis-check独立检查最终依赖和实际证据PASS，同步spec/设计/验证/changelog。
   用户另授权后已完成指定板隔离平台验收和清理，又另授权保留数据正式更新并启动；人工体验通过。
9. [x] 人工体验：正式5e70交付后用户反馈“通过；可以继续；”。下层异常场景以各自测试
   证据为准，不扩写用户实操细节；当前提交清单待批准，不归档完整父任务。

验证命令已执行；正式arm64产物另由Flutter显式target-platform构建：

```sh
./hako flutter --version
./hako flutter analyze
./hako flutter test
./hako bash -lc 'cd android && ./gradlew :app:testReleaseUnitTest :app:lintRelease :app:assembleRelease :app:assembleReleaseAndroidTest --console=plain'
./hako flutter build apk --release --target-platform android-arm64
./hako bash -lc 'cd android && ./gradlew -Ptarget-platform=android-arm64 -PctosSecretsUiFixture=true :app:assembleSecretsFixtureRelease :app:assembleSecretsFixtureReleaseAndroidTest :app:lintSecretsFixtureRelease --console=plain'
```

native入口 `android/ssh/android-material-inspector-build.sh --output <新目录>` 已补
`--host-trust-test` / `--static-host-trust-test`；最终静态trust及旧pair/private/certificate
均已构建并由QEMU运行，[命令/数量/产物与限制](../../../../../design/verification.md#20261102-ssh-host-trust)。
ARM C-only/QEMU、Android JNI、真实KEX和人工体验分列。临时证据用独立
`/tmp/ctos-ssh-host-trust-*`；已授权隔离安装并清理，正式APK已另授权install-r更新，
不替换dist、不访问真实key/账号，不提交/归档。
回退只撤入口/API，不恢复用户已忘记的旧信任，不改变其他库数据。

## 2026-11-02 人工验收通过

用户明确反馈效果通过、实际remote连接成功。本轮交付体验门通过，原本地／正式安装
证据保持，未假称agent执行合成平台方法或访问实际账号。用户随后明确“可以提交”，已
批准Phase3.4的44文件精确清单；父完整AC仍开放，不归档或自动开始下一项。

## 2026-11-02 当前修正：config-first与显式key

用户已批准本轮行为，[合同](../../../../../design/ssh-config-identity-selection.md)及研究已冻结；
不再停留于移除目录。原配置／用户key／真实账号不修改；诊断仅保留脱敏结构。

- [x] 产品原生IdentityFile-hint审计／direct类型与旧严格模式隔离；真实native及新wire回归。
- [x] import／stored validator／引用刷新兼容旧STATIC边；library及两处connector显式key。
- [x] typed identityHints、config-first列表、单／多key明确选择及生命周期／16张布局回归。
- [x] 40定向／802全量JVM、86定向／324全量Flutter、native资源／direct／catalog、构建lint／v2及独立PASS。
- [x] spec／设计与真实证据已同步，正式eed028f0…已保留数据安装同板并启动；父完整AC开放。

证据`/tmp/ctos-ssh-resume-20261102.Mtii8sL0`，独立`review-config-identity.md`最终PASS。
新合成平台方法仅编译，未安装隔离包／操作真实key或账号；实际导入和人工体验待重试。
源码19项／native输入36项核对，最终normal／fixture冻结同一4feccdec…库；首次产物差异
与测试夹具／命令失败均保留。安装UID／dataDir／首次安装保持，专用ADB15047已停。

## 2026-11-02 正式保留数据更新

用户“更新上去”后，已将已审阅e1241897…install-r更新指定开发板并启动；设备hash与
UID／dataDir／首次安装保持核对通过，旧公开b2dAPK已备份，专用ADB15045成功停止。
`design/verification.md#20261102-ssh-single-config-formal-install`记录新证据；未操作真实
库／密钥／账号或SAF，新增范围人工体验及提交仍待反馈，父完整AC开放。

## 2026-11-02 用户要求撤下目录功能

本轮授权为单config读取多个Host及独立私钥导入；不做路径适配。沿原父任务实施，不另建
任务，不把先前目录测试通过等同人工验收。

- [x] 移除目录页／API／宿主树导入与专用provider／测试，保留单文件路径、库内资料及共享修正。
- [x] 简化配置导入文案，验证一个config的多个连接项与独立私钥路径，不添加自动适配。
- [x] analyze／41定向／318全量Flutter、799 JVM／lint／正常及fixture构建／v2、3736及71923原生／8张布局。
- [x] 独立check最终PASS，已同步需求／设计／spec与真实检查；本轮无设备／真实账号／提交授权，父完整AC开放。

证据 `/tmp/ctos-ssh-resume-20261102.Mtii8sL0`，正式e1241897…、fixture496da199…、
teste9e04db9…。旧目录临时脚本移出后analyze通过；未将删除前测试或旧设备结果记作本轮
通过。详情见 `design/verification.md#20261102-ssh-single-config`。

## 2026-11-02 恢复目录增量

已恢复本父任务current；用户询问批量导入内容，已说明支持集合和显式排除范围，未推定
新增人工验收或提交许可。定向14 Flutter／20 JVM重新执行通过，三个本地产物哈希仍与
10-30相同。旧/tmp原始证据已不存在，设备／安装／审阅／布局无法重新核对；
本轮证据和限制见 `design/verification.md#20261102-ssh-directory-resume`。
R5主机信任恢复仅开展下一步源码研究，不启动未经选择的新增量。

## 2026-10-30 当前接续：direct资料目录批量导入

已验收密钥增量commit360cca2，日志e0f866f；用户要求继续原父任务。按
`design/ssh-directory-import.md`和`research/next-increment-20261030.md`实施R7下一切片。

- [x] 有界SAF树快照、原Context／期限／取消、实际类型及逐密钥解锁、明确排除阻断项。
- [x] 整套候选／严格native闭包、替换／真正unchanged、一次bundle提交与回执。
- [x] typed预览与文件选择／解锁／冲突确认、保护窗和布局回归。
- [x] 819 JVM／331 Flutter、实际native／合成provider／两次连接验证和事实记录。
- [x] 最终源码／产物／原始证据及布局独立审阅，review-final.json PASS，无未决发现。
- [x] 用户回复允许后保留数据更新指定板正式b2d91de2…并启动，核对hash及包身份保持。
- [ ] 新增目录页面人工体验；安装许可不等于提交许可。

证据 `/tmp/ctos-ssh-directory-20261030.bmVGMsZS`，正常b2d91de2…／fixture5b7dfa17…／
testf5903623…。指定板方法31.649秒OK1，正式fc98和UID10131／包元数据保持，隔离资源
及专用ADB15041／15491已清。28张实际字体布局通过；详情和未验证项见
`design/verification.md#20261030-ssh-directory-import`。随后已正式安装并启动，证据为
`design/verification.md#20261030-ssh-directory-formal-install`。本增量未提交，父完整AC开放。

不放宽120秒BundleContext；不导入来源主机信任／证书，不读取真实账号或改外部原件。

## 2026-10-30 用户验收通过，授权提交并继续

用户“功能通过；可以提交并继续”，当前正式fc98密钥管理／删除／视觉修正人工门通过。
当前变更按一个密钥生命周期增量提交，排除其他任务和邻项目；父完整AC保持开放，不归档。
提交后接续下一项已确认需求；提交前最后full-scope复核PASS，31项来源与已审阅fc98一致。

## 2026-10-30 体验反馈：私钥卡片操作区

用户指出按钮突兀。本轮仅调整 `library_page.dart` 的操作布局／局部圆角：内容宽度Wrap、
间距12／换行8，48dp触控；保留全部回调、准入和确认。主会话运行Flutter检查／真实字体
渲染、正常APK构建验签，并沿用户已允许的同功能保留数据更新流程交付；不重跑未改宿主
与原生矩阵，不将前序799 JVM／42.572秒记作本轮新执行。

结果：317 Flutter／analyze、24张实际字体及hover／大字展示、正常构建lint／v2通过，
独立视觉PASS；fc98已保留数据更新同板并启动，UID／dataDir／首次安装保持。证据
`design/verification.md#20261030-ssh-key-card-actions`，人工体验仍待，不提交／归档父任务。

## 2026-10-30 接续：私钥删除

合同 `design/ssh-key-deletion.md`；研究 `research/key-deletion-20261030.md`。
保持已有加密私钥改动及人工体验待办，不新建／归档父任务，不修改其他任务或邻项目。

- [x] 精确删除 proposal／公开影响预览／原票据一次提交与取消，清理关联公钥、口令和 KEY Accounts。
- [x] 保留 CONFIG 字节、窄 stored 缺失身份规则、全有效身份拒绝、重导入原子修复引用。
- [x] Flutter 删除确认与终态保护，typed API、缺失路径说明、生命周期和展示回归。
- [x] 799 JVM／317 Flutter／指定板实际native与SSH链路42.572秒、构建lint和独立检查。

最终正常APK0e8e63e0…，fixture7ac3c57b…、teste9e04db9…；隔离阶段正式f26a保持，资源全清。
`design/verification.md#20261030-ssh-key-deletion`记录实际范围、三次前序失败及最终通过；
review-final.json独立PASS。随后用户回复“可以”，正式0e8e已保留数据安装同板并启动，
UID／dataDir／首次安装时间保持；新增交互待人工体验，不提交或归档父任务。


## 2026-10-30 当前：加密私钥／可选口令保存

- [x] 原生公钥导出支持实际口令、加密标记和错误分类；保留原无口令 ABI，覆盖原矩阵。
- [x] 宿主原始文件预览／原期限解锁、加密图准入、当次与已存口令最终证明绑定。
- [x] 同库原子保存／单条与全部忘记、替换失效、不影响 TOTP／密码／无关身份。
- [x] 受保护 Flutter 导入与两种连接、默认不保存、忘记确认及重试／取消／后台回归。
- [x] 主会话串行运行 focused/full JVM、Flutter analyze/test、native ARM 矩阵和构建/lint。
- [x] 独立 Trellis check，更新 design/spec/实际证据；当前授权板隔离方法通过并清理。
- [x] 用户明确允许后保留数据更新指定板正式f26a并启动，核对hash／UID／数据目录／首次安装时间。
- [ ] 新增 Flutter 交互的人工体验反馈；安装许可不等于验收或提交许可。

合同为 `design/ssh-encrypted-key-connect.md`，研究在 `research/encrypted-key-path-20261030.md`。
本轮不修改其他 planning task 或邻项目，不提交／归档父任务或替换 dist。

当前结果：304 Flutter／786 JVM、ARM材料21005／客户端1759380、五类独立加密私钥
互通、最终arm64/APK/v2/新JNI审计及指定板完整隔离方法40.512秒通过。来源与证据独立
复核通过，隔离阶段正式7c38保持；随后按当前允许保留数据安装正式f26a并启动。
详见 `design/verification.md#20261030-ssh-encrypted-key` 及其中的后续正式安装记录。

## 2026-10-30 正式交付：保留数据安装及人工验收通过，获准提交

用户对“保留数据更新正式APK→实际体验→确认后提交当前增量”回复可以。正式7c38d4dc…
已install-r安装到指定板并启动，设备哈希匹配，UID10131/dataDir/首次安装时间保持；未卸载
或清数据，未访问真实秘密/账号。证据/tmp/ctos-ssh-formal-install-20261030.Eoz7sCcb含旧APK
备份与前后包状态。用户已回复“效果可以；提交”，体验门通过，commit_authorized=true条件满足。
提交准备为完整R8依赖+新锁屏断开/一键重连同一增量，排除app-detail-fixes task/README三行
及所有邻项目修改。父完整AC开放，不归档。下方“正式未更新/未授权”仅为安装前历史状态。

## 2026-10-30 当前：指定开发板闭环通过，禁止再以手机/版本矩阵阻塞

用户明确指定192.168.9.14完成当前验收，指出不应将统一锁屏锁库/SSH一起断开模型拆成
各系统适配或强制手机补验。已重新核对AIO-3568J/API30，使用完全相同的冻结源码及两个
隔离APK；actualSafKeyImportManualThenConfigAndStaleBinding实际70.244秒/OK1/status0。
真实锁屏锁库并关闭旧SSH/CPU锁释放、正常系统解锁后无自动连接、实际Flutter提示和一键
重连建立新代次/KNOWN/PTY、旧receiver隔离，以及Home/重建/通知Stop/config回归均通过。

证据/tmp/ctos-ssh-board-lock-close-20261030.q0wCJO1f，design/verification.md当前10-30节。
独立reviewer复核阶段/源码/哈希/成功日志无发现。所有本轮隔离包、请求、reverse、容器/
网络/精确代理、合成私钥/JSON、专用ADB均已清；正式373包前后相同、UID10131保持。
无源码变化/未重复构建，本地293 Flutter/775 JVM仍为10-28记录。当前切片进入人工体验/
正式交付决策，手机或逐版本测试不再是当前前置，未测不推断不支持。父完整AC继续开放，
不新建/归档、不自动覆盖正式APK或提交，commit_authorized仍false。

## 2026-10-30 早段：原手机入口离线（随后已改用开发板完成）

用户要求继续。当前任务仍为本父task；逐项核对10-28最终来源/APK表，22项全部一致，
git diff检查通过。未修改源码、未重复构建或将旧293 Flutter/775 JVM写成今日重跑。
只重试原192.168.10.9:37821入口，仍No route to host；已请求手机当前无线调试连接地址。
新版尚未安装、实机短测未运行，未重建合成服务或更改Thanox/VPN；后续按下方既有步骤
接续隔离验收，不重启锁屏保活/冻结/Doze调查。

## 2026-10-28 当前：锁屏结束连接，用户主动重连

用户明确选择此行为，覆盖此前锁屏保活目标。停止冻结写入者/Thanox排查，不再要求模板
代码或停用规则。保留普通Home后台及Activity重建会话，锁屏停止SSH；精确断开原因和
主动重新连接入口，正常解锁库和新认证/信任，不自动重连或重放命令。tmux/Mosh仅讨论，
未授权部署远端组件。最终源码已冻结：分析/65定向/293全量Flutter、29定向/775全量JVM、
normal/fixture/test构建lint及官方v2通过，独立源码/证据复核无剩余发现。正常APK7c38d4dc…、
fixture5e0b9ef5…、testc665402e…，来源哈希与日志在新证据目录。未变原生输入核对相同。
手机安装前已离线，原入口重连No route to host，新版未安装，尚无新行为设备通过记录。
当前仅等待可用手机ADB入口；不重跑冻结归因或改变Thanox/VPN。commit_authorized仍false。

本次新验证证据/tmp/ctos-ssh-lock-close-20261028.wh75chqr；下列临时资源已全部清理，与旧调查分开：
容器/内部网络ctos-ssh-lock-close-20261028（10.160.240.2:2222），仅loopback15469的socat；
client_key/request.json及六个容器/挂载合成hostkey私钥已删，容器/网络/精确socat已移除，
15469无监听，专用ADB15038已停。安装前离线，未创建新版远端请求或reverse、未安装两包。
此前重连核对同一PLR110/API36及正式042基线。后续拿到当前入口先核对身份和源码/APK表，
只重建合成服务/请求/专用reverse并安装两个隔离包，不重跑本地全套除非源码变化。
正常UI为测试包开启通知后，运行actualSafKeyImportManualThenConfigAndStaleBinding，参数
ctosSshBackground/ctosSshPhysicalLock/ctosSshManualDeviceUnlock/ctosSshScreenOffDiagnostics=true，
ctosSshResetOwnedFixtureVault=true及新的合成ctosSshKeyRequestFile；禁止旧HoldSeconds/
ForegroundIdleSeconds参数。手机仅用户本人正常解锁，结束再清理并核对正式包。

上一调查已结束：确认UID10499父cgroup.freeze=1、子有效frozen=1，正常唤醒后解除；
整轮124.469秒失败，15秒hold实际100秒，未观察Doze。触发者未定，不再追问。
试验性六类errno映射因上游EIO/携带errno不可靠已撤下，JNI回到原固定STEP；保留安全
Vault公开错误码透传及夹具修复。最终18定向/768全量、normal/fixture构建lint和三APK官方
v2通过，核心输入未变。旧测试两包/请求/reverse、容器/网络、两精确socat、私钥/request
和专用ADB15038均已清；正式042哈希及UID10497保持。下面精确资源列表仅作已清历史。

## 2026-10-28 手机真实锁屏/自然休眠：历史调查（已停止并清理）

最新JNI固定六类诊断：79定向/771全量、normal/fixture构建lint与三APK官方v2通过，
核心C/静态库/config对象未变且hash核对一致。仅更新两个隔离包；新应用APK3e79e9d7…
包含六类token。手机同一15秒亮屏/15秒熄屏轮99.857秒失败，hold实际67秒，deep idle
未观察；清理前首个同代次回执仍SSH_SESSION_STEP，未命中六类。约50秒停滞先取证再
WAKEUP结束；未开始20分钟观察。当前reviewer只读追踪剩余通用错误路径，不立即重测。
日志android-jni-category-physical.log、jni-category-terminal-final.txt、
source-apk-jni-category-final.sha256和jni-full-results.json；详见design/verification当前调查节。

本轮临时资源（清理只针对这些精确目标）：专用ADB15038/手机192.168.10.9:37821；
Docker容器和内部网络同名ctos-ssh-phone-lock-20261028（内部10.160.224.2）；
socat127.0.0.1:15459及192.168.9.5:15479（仅range192.168.9.5/32）到内部2222；
reverse15459；remote/data/local/tmp/ctos-ssh-key-phonelock20261028.json与
ctos-ssh-key-phonelockdirect20261028.json；独立包im.majo.ctos.secretsfixture及.test。
本地证据目录含client_key/request.json/request-direct.json合成秘密，结束删这三个，保留日志。
sshd仅本轮容器启用ClientAlive10/Count2/DEBUG3，删除容器即可回收；正式sshd未改。
Thanox白名单为用户本人操作，agent不修改/恢复；测试后提醒用户可移除该测试包条目。

最新有效控制：加入ctosSshForegroundIdleSeconds=15后，亮屏实际空闲15秒、前后PTY通过，
服务器08:37:08.808发送channel keepalive(type98)、08:37:08.822收到type100应答；随后
锁屏后才失效，整轮137.03秒失败。不存在已证实的“连接总在10秒到期”结论，源码扫描也
未发现无条件10秒已认证期限；目前范围收窄为锁屏后的调度/生命周期/既有链路。

用户截图/tmp/tmp/Screenshot_2026-10-28-16-43-09-09.jpg显示测试包BackgroundTask允许，
SmartFreeze/XMode/CleanTasks关闭、ResidentApp开启；不能再以未加白名单解释。截图非
自动模板代码，未据此推断具体暂停机制。只读系统事件只取得finished-inst结束进程记录，
尚无提前进程被杀证据；screenoff与背景超时取消链源码审阅未发现额外已建立SSH取消路径。
下一步仅在现有terminalSink记录精确代次首个closed/failed公开原因、在清理前固化；不改
Thanox/VPN或系统策略，不再要求用户停用模板。20分钟观察继续待短测可靠后进行。

后续状态：用户报告Thanox模板会在锁屏时暂停新后台进程，已本人将精确测试包加入白名单，
并确认Shell/ADB不受暂停；加入后仍复现停滞，不能将后续结果直接归因于Thanox。用户明确
无法停用整条模板（会破坏状态一致性），禁止再次要求停用或擅改模板/VPN。维持现状诊断。

已取得有效LAN前台控制2.699秒/OK1；受限监听最初只允许手机源10.9而实际来流源为本机9.5，
原策略拒绝连接；仅按观察源9.5/32重建监听，无路由/VPN更改。手机存在Clash VPN且不可bypass。
先前短测与ADB reverse的两次keepalive type98未获应答并30秒超时，不能混称global80探针。
直接LAN锁屏轮也未通过：15秒目标实际95秒后退出，服务端约10秒后见peer close（本轮不是
keepalive超时）。20分钟自然观察尚未开始，deep idle未观察到。

夹具修复：原始错误保留、cleanup异常作为suppressed且所有自有清理继续尝试；显式
ctosSshResetOwnedFixtureVault=true仅在隔离身份/UID/无Activity无会话/三固定regular文件
预检后删除本轮自有库，随后原fresh检查不变；实际重置1文件5408字节后LAN前台控制通过。
当前源码2714ee3f…/测试APKbf436a4f…，16秒构建/lint0错误5警告及官方v2通过。
下一步：不改任何模板，以亮屏15秒空闲控制检验是否约10秒连接本身失效，再与锁屏区分。

用户要求继续，选择本人手动正常解锁。当前目标仍为192.168.10.9:37821/PLR110/API36，
实际未充电、mForceIdle=false，未更改锁屏/电源/网络策略；只用隔离包及合成SSH服务。
本轮证据/tmp/ctos-ssh-phone-lock-20261028.aQnbyEbK，正式042包保留。

- [x] 准备独立服务/包，正常系统界面授予测试包通知权限；fresh-data失败一轮保留。
- [x] 手机禁止shell pm clear；使用正常系统Settings只清测试包数据，随后正常Settings恢复测试包通知。
- [x] 15秒物理测试首个熄屏PTY成功；第一轮主会话过早WAKEUP导致96.061秒失败，用户已正常解锁。
- [x] 新增15..1800秒自然熄屏观察/实际idle采样，14秒构建/lint/v2及独立源码复核通过。
- [x] 15秒新夹具在hold_started后停滞；只读记录FGS/自身CPU锁/isFrozen=false、系统INACTIVE。
  主会话按超时WAKEUP后hold跳至214秒，整轮220.531秒失败，未计通过。
- [ ] 使用显式opt-in的自有测试线程诊断定位阻塞调用；不改严格锁屏/锁库/会话断言。
- [ ] 根据诊断继续真实锁屏和自然20分钟观察；目前未开始20分钟，不据熄屏时长声称Doze通过。
- [ ] 清理本轮隔离资源、核对正式应用，更新最终验证结果。

用户当前已再次正常解锁并同意开始诊断。agent不处理手机凭据。短测完成就绪前不要求
用户再次解锁；诊断若超时，先保存线程/时钟证据，再正常唤醒结束失败轮。

## 2026-10-28 手机通知权限拒绝状态补验

- [x] 用户提供当前192.168.10.9:37821入口，重新核对PLR110/API36，隔离两包正常安装。
- [x] 实际POST_NOTIFICATIONS=false，原严格夹具首轮19.065秒在概览导航失败，保留结果与原APK。
- [x] 仅夹具补自身真实IME状态检查/正常BACK及导航可见等待，独立复核及14秒构建/lint/v2通过。
- [x] 重跑10.594秒通过，日志确认实际键盘展开→收起→导航可见；完整真实Flutter关闭及锁库保持。
- [x] 核对正常/隔离应用APK不变，隔离资源清理，正式042包/UID10497与前相同，证据及spec同步。
- [ ] 权限弹窗按钮、手机物理锁屏、长时Doze和最终人工体验；保留父完整AC及提交/安装授权边界。

实测与首轮失败见design/verification.md#20261028-ssh-phone-runtime-denied。本轮没有产品代码
变化，未将历史Flutter/JVM/原生检查记作重新运行，也未更新正式应用或提交归档。

## 2026-10-28 接续：通知权限拒绝验证

后续用户指定同一Android11板，追加独立通道关闭场景并完成实测；它不替代API33+权限拒绝。

- [x] 当前核对AIO-3568J/API30、隔离安装，通过正常Settings关闭测试SSH通道。
- [x] 同一严格测试18.907秒通过：后台锁库/重建/真实Flutter/应用内关闭/CPU锁释放。
- [x] 首次FGS将通道0恢复2的一轮失败保留，首次展示后正常Settings再次关闭、实际0/locked4后复测。
- [x] 隔离包/请求/reverse/容器/网络/socat/专用ADB清理，正式373包哈希前后相同。

本次15秒构建/lint、官方v2验签、独立源码与证据复核通过。详见
design/verification.md#20261028-ssh-board-channel-denied；手机/API36/长时Doze与人工体验仍待验。

用户要求继续当前进行中 task，恢复本父任务指针，继续 R8 验证，不新建任务。

- [x] 核对现存正常/隔离/测试 APK，三个哈希与10-27记录一致。
- [x] 确认历史 `/tmp` 原始证据目录已不存在；不宣称重新核验历史源码冻结或原始日志。
- [x] 增加独立 opt-in：API33+ 实际拒绝通知权限下的连接、后台锁库、重建、真实终端与应用内关闭。
- [x] 编译隔离测试包、lint及独立检查；记录本轮来源、产物与未运行边界。
- [ ] 确认当前手机目标及本轮隔离安装/通知权限测试授权后，重建临时合成SSH运行环境并实测、清理。

本轮本地准备不推定新的设备/账号操作授权。手机/API36、长时Doze及人工体验仍待验，
不自动安装正式应用、提交或归档父task。

## 2026-10-27 真实熄屏与系统解锁补验

- [x] 用户明确要求继续同板测试；正常系统凭据解锁，不在测试请求/文档/日志保存凭据。
- [x] opt-in真实SLEEP/WAKEUP、Power/Keyguard/vault三重状态及15秒熄屏PTY/代次/CPU锁。
- [x] 安全系统凭据控件就绪后由主会话正常输入；解锁不自动解锁库，原SSH继续。
- [x] 同一整轮实际Flutter恢复/新输入输出/重建/通知Stop与旧通知隔离，85.464s通过。
- [x] 测试包/请求/容器/网络/私有ADB进程清理，正式373包和生产源码保持。

111任务/15s隔离构建lint和新test4d712a28…官方v2通过；原279 Flutter/765 JVM/ARM按无
变化生产源码保留。证据design/verification.md#20261027-ssh-physical-lock。手机/API36、
深度Doze及人工审阅/正式安装/提交仍按各自授权，父完整task不归档。

## 2026-10-26 当前：后台会话与通知 Stop

用户选择本切片，沿原父 task 实施，不新建；合同见 design/ssh-background-session.md。

- [x] 恢复历史、明确 R8，核对 Activity 与库锁定导致断线的双重所有权问题。
- [x] 原生已认证权限与秘密读取生命周期分离，材料释放及认证前失效回归。
- [x] 独立 SSH 前台服务、唯一 owner、精确通知 Stop、失败与关闭回收。
- [x] Activity 订阅/重建、有界输出恢复、Flutter 事件与通知导航。
- [x] JVM/native/Flutter、lint、构建及独立 Trellis check。
- [x] 当前授权Android11板隔离后台锁库/重建/通知及实际Flutter恢复/输入/导航；同步记录。
- [ ] 手机物理锁屏/API36通知权限、ROM边界及完整父AC；正式安装/人工审阅/提交另按授权。

本轮本地实施已获选择，设备安装/真实账号不沿用历史授权。human-required：服务、
通知与锁屏存活须实机验收后再提交；父完整 AC 保持开放。

本地最终：279 Flutter/analyze、765 JVM、最终archive ARM1755235、正常/隔离构建lint及
签名通过。APK a43be251…，完整哈希与初轮失败/修正见design/verification.md#20261026-ssh-background。
本轮设备授权后，bridge14.833s及真实Flutter18.802/19.211s通过；一次扩展UI控件等待
失败尚未定因，详列证据不计通过。临时资源全清、正式373包不变；未替换dist或提交。

## 2026-10-26 最终验收与提交

- [x] 64KiB锁页实际child回归及内部memfd权限故障矩阵，保留锁页/擦除和严格对外FD规则。
- [x] 最终源码/产物冻结，完整原生、三类密钥互通、构建/lint与开发板四项回归通过。
- [x] 用户明确允许后，042版保留数据更新手机，核对APK哈希及原UID。
- [x] 正式ctOS原有私钥实际登录，公开主机键核验/保存，whoami及非回显PTY标记通过。
- [x] 测试会话、临时包和UI XML清理；用户人工验收并明确授权提交。
- [x] 最终文档/证据一致性复核通过，按用户明确授权提交本轮SSH变更；会话记录单独收尾。

审阅分类human-required，已由用户明确验收通过。真实DocumentsUI仍未专项操作；其余
导入/config/保存密码具备隔离实际bridge回归，不扩大为父完整AC通过。下方是前序阶段
记录，本轮最终证据见design/verification.md#20261026-phone-ssh。父task保留in_progress。

## 最新实施：config 与无口令私钥

- [x] 核对当前产品缺口，用户确认普通 OpenSSH 私钥无口令；复用原 task，不访问个人密钥。
- [x] 调查真实 native 私钥认证、config effective Options、SAF和原子图事务，记录当前合同。
- [x] native 真实公钥 blob 导出与 direct-plan 接口及严格测试，保留旧矩阵。
- [x] 扩展唯一 manifest 准入/原子 metadata 变更，实际 key/config 导入预览及连接/主机核验。
- [x] 受保护私钥/配置导入、编辑/别名选择与无密码认证 UI，保留旧密码路径及其改动。
- [x] key-only 隔离互通、相关 JVM/Flutter、lint/产物与独立复核；设备/账号按当前授权。
- [x] 同步 design/spec/验证，父 AC 不因该直接场景全部完成。
- [x] 当前授权下隔离Android私钥/config及保存密码回归，清理后保留数据正式覆盖安装。
- [ ] 真实DocumentsUI/文件grant、新界面人工体验及用户实际密钥/目标验收；未访问真实账号。

主会话继续串行全部 hako/设备执行与文档；native、host、Flutter 分开归属给 Trellis
implement，独立 check 复核。下方密码保存切片是已完成本地验证的前序记录。

本轮先完成753 JVM/271 Flutter本地检查；设备发现三处legacy路径消费后修正，
最终755 JVM、完整native1758247/issuer75、独立实际路径key-only及两项Android回归通过。
正式373f7161…已保留数据安装并核对，见design/verification.md#20261026-key-config-device。
真实系统选择器/人工界面/用户实际目标未验收；不提交或归档父task。

## 2026-10-26 当前实施切片

用户已选择可选保存 SSH 密码，不新建任务。本节取代下文历史 planning 对当前切片的描述；
父任务此轮拥有直接 R10 工作，不重开已归档的前台密码子任务。

- [x] 扩展正式 profile/validator：精确 Account/密码绑定及多个目标，保持 TOTP/信任。
- [x] 公共原生命周期内原子保存/忘记账号与密码，接 selected saved read，默认当次不写密码。
- [x] 精确 metadata-only status/bridge/API 与保存/复用/忘记 UI，防旧目标/迟到请求复用。
- [x] 针对性 JVM/Flutter，然后全量731 JVM/255 Flutter/analyze、Android lint/构建与源码独立复核。
- [x] 同步 design/spec/实际验证，见 design/verification.md#20261026-saved-password。
- [ ] 当前未授权的新能力实机验收；隔离 Android 回归已准备，父完整 AC 继续开放。

提交审阅分类：human-required。新增敏感表单和实际 saved-account/native 连接尚未实机，
不能用 widget/JVM 或历史一次密码验收替代。先按项目设备授权约定完成隔离实机审阅，
当前不提交/归档，不启动其他父规划范围。

主会话负责文档和全部串行 hako 构建；Trellis implement 分别拥有 Java 与 Flutter，check
独立审阅最终源码/检查结果。先完成可复核变更，再报告设备验收缺口。保留完整父 AC 未完成。

状态：planning / 已确定范围整理完成，待共同最终审阅。旧完整审阅候选失效，步骤按共享底座依赖排序；此清单不是实施授权。

## 0. 规划收敛门槛

- [x] 建 task，读取 design 入口、规划、约束及终端/Runtime spec。
- [x] 核实当前终端、APK 能力、配置标准及客户端候选，形成 design 初稿。
- [x] 用户选择 B：Include / ProxyJump 进入首版，基础及主要功能参照 OpenSSH。
- [x] 用户选择存储方式 A：用户主动导入到 App 内部私有 SSH 目录，不持续同步外部目录。
- [x] 用户按建议选择 Q4a：首版拒绝配置驱动的本地命令执行，无手动启用，保留 Include / 受管 ProxyJump。
- [x] 用户选择 Q4b：允许用户主动选择长期加密保存密码与私钥口令，同时保留仅当次使用。
- [x] 用户选择 Q4d：连接前生物/系统锁屏凭证验证，公共认证作为 App 一等公民供其他内部服务调用。
- [x] 建立先公共认证底座、后 SSH 接入两个子任务，均保持 planning。
- [x] 用户同意首版 config 基础 TCP 转发：LocalForward / 固定目标 RemoteForward / DynamicForward。
- [x] 用户选择监听策略：默认仅本机，config 显式要求对外监听时连接前确认暴露范围。
- [x] 用户确认 Q4c 信任边界：config 不能跳过指纹核验，未知确认、变化拦截；主要认证/config 与桌面扩展按初始 UI 目标落实为明确契约。
- [x] 用户选择 Q3：保留后台连接、手动 Stop，与现有两个终端心智模型统一；独立 SSH 前台服务，导航不主动断开。
- [x] 用户明确 SSH 输入及 ↑/↓ 交远端，ctOS 不追加远端程序操作，不设特定程序的兼容验收。
- [x] 固定主要 config/认证契约、资源工程初值、上游 config 超时语义、输入职责与原生可行性关卡；客户端版本/来源/许可证必须在实施首个探针锁定。
- [x] 按最终决定收敛整理 PRD，保留源码锚点，核对 R1–R11 / AC1–AC10，技术未验证项单列。
- [x] 更新 design、implement 及两个真实 JSONL，准备完整规划审阅。
- [ ] 用户在后续消息批准最新完整规划后才执行 task.py start。

## 父子执行顺序

父 task 维护源需求/依赖/集成，不作为实施入口。最终规划批准后，先执行 [公共认证底座](../10-08-app-authentication/implement.md)，交付独立可验收接口，再执行 [SSH 接入](../../2026-10/10-08-ssh-terminal-client/implement.md)。下文为 SSH 主体清单，供子任务引用。

## 1. 客户端与协议探针

- [ ] 在实现授权范围内选定及固定客户端依赖；使用隔离临时 SSH 测试服务和临时测试密钥，禁止读取个人 ~/.ssh。
- [ ] 验证密码、批准的密钥格式/加密格式、未知/变化指纹、SSH remote PTY、窗口变化、取消/断线关闭及超时。
- [ ] 主方案 native OpenSSH：确认 APK 原生目录、Bionic/API 28、arm64、16 KiB、私有 passwd/home/路径语义、known_hosts/密钥、认证 UI/askpass 及每跳派生客户端。同版本参考 OpenSSH 对照配置结果与实际连接。Dart/Python 仅保留方案比较，不能在失败时自动降级。
- [ ] 证明列表/配置预览不执行 Match exec/LocalCommand 等命令；核对 `ssh -G` 的副作用边界，验证 Include 闭包和每跳继承私有环境。
- [ ] 实现 R9/AC8 的 native 配置求值及执行边界检查，覆盖根文件/Include/每跳/CLI，区分自定义代理命令与受管 ProxyJump；禁止命令夹具在导入/预览/连接各阶段均不执行，none/no 不误报。
- [ ] 若探针不能实现批准行为，回规划调整方案；不删验收项或暗中换路线。

## 2. 配置、统一秘密库接入与信任

- [ ] 基于原生 OpenSSH 受约束求值实现诊断、别名列表和有效配置模型；目录索引不另写连接配置求值器。用相同版本参考客户端对照批准的语义。
- [ ] 实现公共密文文件对象/稳定受管 SSH 逻辑结构、解锁后的内置 config 编辑及用户主动 SAF 文件/目录导入，保留 Include 相对结构；有界内存或加密 staging 验证后同代次原子提交，缺失引用和冲突可恢复，取消/失败不替换旧配置。不持续同步外部目录，不删除外部源，不自动覆盖密钥/信任；配置信息与 Portable 版本资源分离。
- [ ] 优先完成加密文件对象到 native 的内存/匿名 FD/受管文件访问探针，覆盖 config/Include/IdentityFile/known_hosts、ProxyJump 每跳继承/写回、权限与生命周期；不支持时回规划，不用普通磁盘明文临时文件悄悄替代。随后实现密钥引用/缺失恢复、独立认证秘密通道和加密信任对象；根 config/Include/每跳拒绝绕过指纹核验的选项，定位不覆盖、不静默降级，导入信任单列审阅。
- [ ] 依赖公共统一秘密库已验证接口，实现 SSH 类型化 adapter 与连接操作上下文；锁定时共享主口令/设备快捷入口，各跳核验身份/host key；落实已确认的前台共享和后台可配置秒数/锁屏/手动即锁策略，不另建 SSH-only 解锁路径。
- [ ] R10：用户显式保存/忘记统一库 SSH namespace 条目，绑定身份/目标；公共底座负责 KDF/便携密文/设备包装/迁移。快捷失效回主口令，不经 argv/环境/日志传秘密，SSH 全部忘记不删除 TOTP；config/Include/私钥/关联公钥或证书/信任一并加密迁移已确认，导入校验闭包/路径/身份并审阅信任；native 内存访问视图不另存长期明文副本。
- [ ] 按最终批准的安全矩阵验证执行型配置、越界 Include/IdentityFile、导入信任替换、外部修改/混合快照、secret 导出及普通转发；明确同 UID 脚本不受文件子目录隔离，禁止将私有文件等同硬件密钥保护。
- [ ] Include / ProxyJump 为必做：先验证引用相对基准、嵌套/条件/通配/引用上限、配置集合快照及单/多跳认证/信任/全链路关闭，再做界面连接流程。

## 3. 会话管理与共享终端

- [ ] SSH adapter 拥有客户端、socket/进程和 remote PTY；与 App/Root adapter 共享视图能力。
- [ ] 接入 native 基础 TCP 转发，展示请求方向/监听/目的地及建立结果；默认 loopback，对外暴露在启动前确认并绑定会话/配置/监听集合，拒绝取消不创建监听、配置变更重审，远端实际范围未知不虚报；落实 ExitOnForwardFailure、资源所有权与 Stop 后回收，预览/导入不得绑定端口。
- [ ] 用可信状态事件区分退出、失败和取消；远端字节不得参与可信状态解析。
- [ ] 写入串行、generation/sessionId、迟到回调和认证响应隔离，取消及关闭幂等且资源有界。
- [ ] SSH 的字符/IME 编辑、Tab/控制键/↑/↓ 发送当前远端会话，不触发本地历史替换、提示符猜测或行回填；输出渲染与 PTY 窗口同步沿用终端职责，不加入程序专属模式/操作。验证传输、窗口事件和旧会话隔离，不建立特定远端程序兼容验收。
- [ ] 实现独立非导出 SSH 前台服务、相应平台服务类型/通知与页面重新附着；资源不由 Activity 持有，有界输出、单活动会话、sessionId 隔离。
- [ ] 页面 Stop/换用及通知 Stop 全链路幂等回收；后台导航不主动断开，Activity 重建不重启客户端。验证通知拒绝、服务启动失败、锁屏/Doze、断网与系统停止；不扩大 HFTP/Root 权限，不自动重连/重放。

## 4. 页面与验证

- [ ] 在终端增加 SSH 入口、主机列表、配置编辑/导入和实际目标标题。
- [ ] 完整呈现配置错误、等待、取消、指纹确认、认证、失败恢复、连接和断开状态。
- [ ] 使用当前主题及组件；覆盖 320×568、软键盘、横屏、840 dp 阅读列及大字，保留单输入与输出选择。
- [ ] Flutter 测试：AC2/3/4/5/6 的 UI/状态、配置夹具、旧会话隔离、秘密不进入历史、本机入口回归。
- [ ] 隔离 SSH 集成测试：AC1/2/4/5，测试端点不同端口/密钥、认证失败/取消、窗口变化、Ctrl-C 和资源关闭。
- [ ] 转发验证 AC3/R6：本地、固定目标远端与 SOCKS4/5 代理真实双向传输，多条/重复声明、IPv4/IPv6、端口冲突/服务器拒绝、ExitOnForwardFailure yes/no、目的端不可达、后台/重建不重复监听、Stop 后资源关闭；非 loopback 确认/拒绝/取消、IPv4/IPv6/通配/GatewayPorts、配置变更、旧确认隔离及远端实际范围未知用隔离夹具验证。
- [ ] 导入验证 AC7：取消/失败、引用缺失及冲突、外部文件修改、URI 权限撤销、重新导入；证明连接只读取已导入的有效私有配置。
- [ ] 凭据验证 AC9：当次/保存/重启、共享解锁/锁定/取消、目标及密钥身份/库代次错配、快捷失效回主口令、单条/SSH 全部忘记、多跳隔离、混合加密备份恢复及日志泄露检查；平台真实 Keystore 证据来自公共底座并做 SSH 集成，不用 JVM mock 声称设备通过。
- [ ] 获当前授权后用显式设备 serial 做无 Root SSH、IME/Tab/中文、尺寸、复制、断开、页面/后台及 App/Root 定向回归。没有授权或设备时记“未运行”。

## 验证命令与证据

本轮仅文档检查：链接、源码锚点、task 状态、JSON/JSONL 及 `git diff --check`。无需 App 构建或设备操作。

后续按变更层执行：

```bash
./hako flutter analyze
./hako flutter test
./hako bash -lc 'cd android && ./gradlew :app:lintRelease --console=plain'
```

在需要替换 release 产物且有授权时运行 `./hako current`。Python/native 测试及 SSH 夹具的具体命令在路线固定后补全，不能虚构现有 ssh 测试命令。设备检查先确认当前任务目标，再使用每条显式 `adb -s <当前授权目标>` 命令。

## 风险文件与审阅点

| 文件/责任 | 风险与检查 |
| --- | --- |
| lib/main.dart、lib/terminal_interaction.dart | 本机 PTY 回归、输入/历史、状态事件、IME 与键盘布局；应按职责提取 SSH 模块，避免继续堆集中状态。 |
| Android MainActivity / 独立 SSH 服务 / Pty / pty.c（按路线） | FD/PID/socket 所有权、跨线程退出、受管 argv/环境、认证秘密及生命周期。 |
| pubspec / Gradle / Portable manifest（按路线） | 依赖版本、SDK/ABI、离线启动、打包来源和许可证。 |
| 新 SSH 私有存储及 SAF 模块 | 原子保存、路径映射、导入取消/缺失、不覆盖无关用户内容、秘密日志与备份范围。 |

已拆公共认证与 SSH 接入，依赖写在各子 PRD/implement，先底座后集成。日后 implement/check 分派前加载真正的 spec/研究上下文，不派实现 agent 来完成未批准规划。

## 收尾与回退

- [ ] 同步 design/ssh-terminal.md、architecture、compatibility、dependencies、verification、changelog 及索引；严分计划、实现和实测。
- [ ] 对可见页面、权限和真实连接做 human-required 定向审阅，再按任务授权提交/归档。
- [ ] 依赖或客户端失败可回退 SSH 入口及 adapter；不回退用户的配置/密钥数据，不撤销其他任务改动。

## 统一模型更新的启动门槛

用户已明确统一秘密库，旧完整 SSH 审阅版本失效。先完成公共底座的主口令/便携库/统一会话/设备材料/迁移契约，Authenticator 与 SSH 分别接入；锁定共享策略已确认，SSH 完整受管文件备份已确认，管理操作再次手动输入及真实认证解密已确认，首版更换主口令已确认，关闭快捷方式也须本次口令认证解密已确认，剩余确定产品范围已整理；native 无明文磁盘视图/引用兼容探针必须通过，否则回规划，不静默落盘。全部 planning，无实施批准，未运行 task.py start。

## 2026-11-16 RequestTTY no 接续（本地）

- [x] 接受固定解析器的 `no`/`false` 并保持既有直接连接选项限制和首值优先。
- [x] 冻结配置快照中的完整 TTY 取值；认证成功后绑定同一 native 会话，默认仍分配 PTY。
- [x] 无 PTY 的 shell、成功门禁、提前输出、拒绝/关闭、输入输出及尺寸 no-op 有本地合成实测。
- [x] 运行针对性配置、JVM 和原生加密合成 peer 测试；同步设计与验证记录。

Android JNI、设备和真实服务器仍需独立实测，完整父 AC 保持开放。

## 2026-12-06 转发计划层

- 接受最终目标的 `LocalForward`、`DynamicForward` 与固定目标 `RemoteForward`；v6 plan 导出监听/目标端点、`ExitOnForwardFailure`、`GatewayPorts`、`ClearAllForwardings`。
- ProxyJump 中间 hop 的转发关键字、streamlocal 及单参数远端动态转发继续拒绝。
- Java 增加 v6 解析、`SshForwardPlan` 暴露分类/digest 与主机行 `forwards` 元数据。
- 监听器、服务生命周期、连接桥准入、暴露确认 UI 与 Flutter 展示留待下一增量；研究见 `research/forwarding-product-wiring-20261206.md`。

## 2026-12-07 转发监听器脚手架与 native 阻塞

- 实现 `SshForwardManager`/`SshForwardSessions`、服务所有权、连接桥准入与 Flutter 暴露确认/摘要。
- 真实 fixture 证明终端角色占用 hop 0 后无法建立第二条直连角色（`ssh_role_bootstrap.c` EEXIST）；产品路径暂以 `SSH_FORWARD_UNSUPPORTED` 关闭。
- 研究与选项见 `research/forwarding-product-wiring-20261206.md`；未开放产品转发。

## 2026-12-07 直连角色放宽与 config-forward

- 用户选择放宽直连角色：`ssh_role_bootstrap.c` 只拒绝相同 nonce 或同 hop 相同 binding；多个 hop 0 角色可并存。
- 移除产品 gate；真实 fixture 新增 `config-forward`：配置目标同时声明 LocalForward 与 DynamicForward，终端会话保持，两个入口均到达目标 SSH banner。
- 目标 sshd fixture 局部改为 `AllowTcpForwarding local` 以验证目标侧转发。

## 2026-12-07 首次信任 + 保存密码可重试取消

- 保持既有“显式保存在打开受管视图前提交”的顺序；不把保存移到 KEX 之后（信任写入会撤销视图 lease，实测 `VAULT_CHANGED`）。
- `SshPasswordConnector.trustWritten()` 暴露 trust receipt 是否已写入；`SshPasswordConnectBridge.completionFailure` 只在“已确认保存、无 trust 写入、普通取消/超时”时保留原错误，不再锁库。
- 新增真实 sshd `direct-first-trust-save` 模式：未知直连主机审批、NEW trust、保存密码、转发声明保留并进入目标 PTY；夹具同时保留原有 `config-forward` 与全部 profile。
- 新增 `SshChangedHostFlowTest.confirmedSaveBeforeTrustCancellationStaysRetryable` 与 `SshPasswordConnectBridgeCompletionTest.confirmedSaveBeforeAnyTrustWriteStaysRetryableThroughBridge`；JVM 74 套／1225 项。
- Release APK `0d7a39d4…` 已保留数据安装到 `192.168.9.14:5555`；设备复测手动新端点 + 保存密码成功，保存的密码可再次连接使用，无 `VAULT_COMMIT_UNCERTAIN`。测试合成账号/主机信任已清理。
