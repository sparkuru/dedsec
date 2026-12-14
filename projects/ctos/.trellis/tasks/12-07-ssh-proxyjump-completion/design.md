# ProxyJump 子任务设计边界

需求权威为 [父 PRD](../10-08-ssh-terminal/prd.md)；产品边界和已有证据见 [ProxyJump 设计](../../../design/ssh-proxyjump.md) 与 [逐跳路线合同](../../spec/backend/ssh-proxyjump.md)。本文件不预先选定未研究的写入或认证实现。

- 每跳独立绑定实际 endpoint、账号、配置快照、host key 证明、认证材料和原请求；目标及祖先角色的存活不得互相冒充。
- 新／变化信任审阅、持久化回执和重连在原 owner 下结算；祖先撤销与写入的共同顺序由信任／Stop 子任务共同约束。
- 临时材料按已有生命周期擦除；长期保存必须显式选中并依目标或密钥身份绑定，KBI 挑战不默认可保存。
- 覆盖三跳以上、组合失败和逆序释放时区分已确认、明确未开始、未知状态；旧证据只证明其原有快照和场景。

## 2026-12-10 研究：child hop 非密码凭据的效果准入

- [研究记录](research/child-nonpassword-effect-20261210.md)：固定 `enter_jump_effect` 的现有条件、wire effect 生命周期、风险不变量与三种候选方案。
- 结论：方案 A（同 wire effect 下允许 KBI）是目标，但实验证明仅放宽 native 选择检查会把失败前移到 Java effect guard；还需要 guarded KBI 入口与 native 正反例。后续已按 A 完成 guarded begin／respond 并验证通过；child hop 的多轮／PARTIAL／取消与私钥仍开放。[验证](../../../design/verification.md#20261210-ssh-target-hop-kbi)

## 2026-12-10 进展：child hop 私钥口令提示

- 加密跳板私钥在计划无口令时创建 deferred `SshTransientKey`；跳板循环在首因素前用 `KEY_PASSPHRASE` 邮箱提示并把答案注入，再开始认证。
- `privateKeyPromptStage`／`requirePrivateKeyPromptStageLive` 使用 child 元数据 guard；跳板选择用 `requireJumpKeySelection`；提示等待不调用仅支持自动选择的 native prompt 轮询。
- 真实夹具（目标加密私钥由提示回答）通过；JVM 74 套／1,232 项；native 未改。[验证](../../../design/verification.md#20261210-ssh-jump-key-prompt)
- 边界：提示中的保存被拒绝；`continuePrivateKeyAuth`（方法续接）不在单凭据跳板路径。

## 2026-12-10 设计决定：child continue／discovered

- [决定文档](research/child-continue-discovered-decision-20261210.md)：现状不可达、支持所需五层改动、A/B/C 三选项。2026-12-11 决定保持 A（不支持续接）；用户可改为 B／C，出现真实 MFA 需求时再评估 B。

## 2026-12-10 进展：目标 hop 私钥

- child hop 私钥接通：`enter_jump_effect` 与私钥字节交付 frame 接受 PRIVATE_KEY；私钥最终发包在 guarded 时获取效果；新增 guarded native begin／JNI／Java 分派；adapter 对受保护 child 的选定私钥调用使用 `requireProtectedEffect()`。
- 真实 sshd（跳板临时密码、目标已保存私钥）到达目标 PTY；native 10,192,698 checks、JVM 74 套／1,232 项通过。[验证](../../../design/verification.md#20261210-ssh-target-hop-key)
- 已补：口令加密的目标密钥与中间 hop 密钥（显式口令、已保存口令、交互式提示）、中间 hop 的已保存私钥均通过真实夹具；跳板循环没有口令提示邮箱，交互式提示与 `continuePrivateKeyAuth` 在产品跳板路径不可达。
- 仍开放：交互式口令提示（需功能设计）、设备与真实账号。

## 2026-12-10 进展：中间 hop KBI

- 三跳路线中 `other` 使用 KBI（专用 `ctosotherkbi` 账号），成功后继续建立目标连接并执行目标 PTY。
- 真实夹具断言 jump 密码、other KBI 与 `direct-tcpip`、target 密码与 shell；整轮通过。
- 另补 `other` 的多轮改密成功路径、PARTIAL 失败关闭（partial 时 target 零连接）、提示处取消、错误回答与 20 秒期限。[验证](../../../design/verification.md#20261210-ssh-target-hop-kbi)

## 2026-12-10 进展：跳板 KBI 错误回答与期限

- 错误回答：PAM 继续发轮次，测试逐轮回答错误口令，产品以 `SSH_JUMP_KEYBOARD_INTERACTIVE` 拒绝，目标零连接。
- 期限：该模式把连接期限缩短为 20 秒且不回答键盘轮次，最终为 `SSH_ROLE_EXPIRED`；目标零连接。
- 真实 sshd 整轮夹具通过；仍只覆盖合成账号，设备与真实账号开放。[验证](../../../design/verification.md#20261210-ssh-jump-kbi-errors)

## 2026-12-10 进展：产品 profiles 的循环路由与跳数边界

- `SshProductProfilesRouteTest` 增加 `cycle-a ↔ cycle-b`：产品 profiles 逐 host 报 `SSH_CONFIG_UNSUPPORTED`，binding 保留，`sockets=0`。
- 8 跳被接受为有效路线；9 跳观察为整表 `SSH_CONFIG_LIMIT`（fail closed，不截断）。9 跳的整表行为未固化为断言，是否改为逐 host 诊断待决定。
- 只改测试源码；独立运行通过。[验证](../../../design/verification.md#20261210-ssh-profile-route-cycle)

## 2026-12-10 发现：目标 hop 非密码显式凭据被原生效果准入拒绝

- 尝试补“跳板密码 + 目标 hop KBI”组合时真实失败：`SSH_SESSION_SERVICE` at `beginUserauthService` for the target child hop。
- 原因：`enter_jump_effect` 只接受 `authentication_selection_kind == PASSWORD` 且 `stage == 1`；child hop 的 KBI／私钥选择无法通过受保护服务请求。根 hop 不受影响。
- 未修改产品或 native 代码；失败轮保留。修复需要扩展 native 效果模型，属安全敏感变更，单独设计后实施。[验证](../../../design/verification.md#20261210-ssh-target-hop-kbi-guard)

## 2026-12-10 进展：KBI 多轮与 PARTIAL

- `jump-kbi-multi`：合成账号 `ctosmulti` 使用过期密码，pam_unix 产生真实多轮改密对话；产品逐轮回答并最终到达目标 PTY。测试按提示文本区分旧口令与“New/Retype”新口令，断言至少两个带提示的轮次和至少一次改密提示。
- `jump-kbi-partial`：`Match User ctospartial` 限制 `AuthenticationMethods keyboard-interactive:pam,publickey`；KBI 成功后服务器只给 partial，产品以 `SSH_JUMP_KEYBOARD_INTERACTIVE` 失败关闭，无目标会话、0 次库提交；目标 sshd 无任何连接记录。
- 只改 `SshProductDockerTest.java` 与 `openssh-jump-fixture.sh`，产品代码和 native 库未改；整轮真实 sshd 夹具退出 0。[验证](../../../design/verification.md#20261210-ssh-jump-kbi-multi-partial)
- 仍开放：设备、真实账号、KBI 提示的真实 UI 呈现、超时与 16 轮上限触发。

## 2026-12-09 进展：逐跳私钥口令保存

- 跳板私钥行新增显式保存口令；桥接严格校验 `save` 与 `useSavedPassphrase`／空口令互斥。
- 连接器在打开视图前按该跳精确受管密钥身份写入口令，刷新 epoch/revision 与配置绑定后重新解析路线；转发会话把待保存口令的跳板私钥视为保存后可复用。
- 复用／忘记沿用既有密钥口令入口。真实 sshd `jump-save-passphrase` 夹具已验证“保存→以已保存口令重连→目标 PTY”；设备、KBI 保存与 KBI PARTIAL／取消仍开放。证据见 [验证](../../../design/verification.md#20261209-ssh-jump-passphrase-save)。

## 2026-12-09 进展：中间跳板 CHANGED

- 新增真实 sshd `multi-jump-middle-changed`：`other` 的 known_hosts 记录为 `rogue_host` 错误密钥，审阅 `hop=1`、`changed=true`，批准后写入并返回 `SSH_JUMP_TRUST_SAVED`；重连不再审阅并执行目标 PTY。
- 首次运行失败来自夹具 `Store.allowCommit` 未包含新模式（`AssertionError: unexpected vault commit`），不是产品缺陷；只修夹具后通过。产品代码、native 库未改。证据见 [验证](../../../design/verification.md#20261209-ssh-jump-middle-changed)。
- 仍开放：设备、真实账号；KBI 多轮／PARTIAL；跨跳原子排序。

## 2026-12-09 进展：中间跳板 NEW

- 所有 `hop > 0` child hop 均可写入审阅后的 NEW（并设置 stopAfter）；任一 child 写入确认后整链停止并返回 `SSH_JUMP_TRUST_SAVED`，重连不再审阅。根跳 `hop 0` 保持写入后继续。
- 真实 sshd `multi-jump-middle-trust` 通过：审阅 hop 1、保存、停止、重连、目标 PTY。CHANGED 独立夹具、设备与跨跳原子排序仍开放。[验证](../../../design/verification.md#20261209-ssh-jump-middle-trust)。

## 2026-12-09 进展：逐跳 KBI 取消

- KBI 回答按父任务不保存；取消/停止映射为 `SSH_CANCELLED`，`PARTIAL` 失败关闭。真实 sshd `jump-kbi-cancel` 通过，目标未被连接；多轮虽由 `CHALLENGE` 循环支持，但标准 PAM 夹具只产生单轮。[验证](../../../design/verification.md#20261209-ssh-jump-kbi-cancel)。

## 2026-12-14 结项审计

- [AC 证据矩阵](research/ac-evidence-matrix-20261214.md) 逐项核对 AC1–AC5：未发现新的产品实现缺口；设备／真实服务层由综合验收 D7／S1／H1 承接，需当次授权。
- 当前 `SshPasswordConnector`、`SshNativeSession`、`SshNativeCallbackAdapter`、`SshSessionOwner`、`SshManagedKnownHostsProvider`、`ssh_native_client.c`、`ssh_session_jni.c` 的摘要与 12-10／12-14 证据记录一致；当前快照定向 JVM 115 项通过，12-14 整轮真实 sshd 夹具的 50 个产品模式全部通过（由转发结项会话执行，本会话审计）。
- 信任／Stop 交接已由已归档的 [12-07-ssh-trust-stop-ownership](../archive/2026-12/12-07-ssh-trust-stop-ownership/prd.md) 关闭：写入在持久化切换前有共享 Stop 准入，真实 owner Stop 逆序释放、未开始重试与未知保留均已独立执行审核。其不覆盖的 Android 服务／屏锁／Doze 属综合验收。
- 9 跳整表 `SSH_CONFIG_LIMIT` 已被断言固定（fail closed、不截断）；是否改为逐 host 诊断仍是产品语义问题，不是当前合同缺口。
