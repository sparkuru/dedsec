# ProxyJump 子任务执行计划

执行时直接读取 [父 PRD](../10-08-ssh-terminal/prd.md) 的 Requirements／Acceptance Criteria、[逐跳 child 合同](../../spec/backend/ssh-proxyjump.md) 与 [公共库合同](../../spec/backend/app-secrets.md) 适用段落以及 [ProxyJump 最新状态](../../../design/ssh-proxyjump.md)；这些长文件不能依赖截断的上下文注入。

- [x] 对照父任务和现有产品入口明确各 hop 的已实现与待实现能力，核对中间跳板信任和身份选择的实际边界。
- [x] 逐跳私钥口令：桥接/UI 显式 `save`、连接器在打开视图前写入统一库并按密钥身份复用/忘记；转发会话按保存后可复用处理。
- [x] 中间跳板 NEW 审阅／保存／重连：所有 child hop 可写入并停止重连；真实 sshd `multi-jump-middle-trust` 通过。
- [x] 逐跳 KBI 取消：真实 sshd `jump-kbi-cancel` 返回 `SSH_CANCELLED` 且目标未被连接；KBI 回答按设计不保存。
- [x] 中间跳板 CHANGED 独立夹具：真实 sshd `multi-jump-middle-changed` 审阅／保存／停止／重连／目标 PTY 通过；产品代码未改，首次失败是夹具 `allowCommit` 漏配。
- [x] KBI 多轮／PARTIAL 真实夹具：`jump-kbi-multi` 经 pam_unix 真实改密多轮到达目标 PTY；`jump-kbi-partial` 真实 partial 后 `SSH_JUMP_KEYBOARD_INTERACTIVE` 失败关闭，目标零连接、无提交。逐跳 KBI 保存按父任务禁止，不实现。[验证](../../../design/verification.md#20261210-ssh-jump-kbi-multi-partial)
- [x] KBI 错误回答与期限：逐轮错误后 `SSH_JUMP_KEYBOARD_INTERACTIVE`；20 秒期限且不回答得到 `SSH_ROLE_EXPIRED`；两者目标零连接。[验证](../../../design/verification.md#20261210-ssh-jump-kbi-errors)
- [x] 中间 hop KBI：三跳中 `other` 用 KBI 成功后继续建立目标并执行目标 PTY；真实夹具断言三台服务器行为。[验证](../../../design/verification.md#20261210-ssh-target-hop-kbi)
  - 已补：中间 hop 的多轮改密成功路径、PARTIAL 失败关闭（partial 时 target 零连接）、提示处取消（`SSH_CANCELLED`）、错误回答与 20 秒期限；中间 hop 的已保存私钥认证。[验证](../../../design/verification.md#20261210-ssh-target-hop-key)
- [x] 与信任／Stop 子任务确定跨跳写入、祖先撤销、结果不确定及资源 owner 的交接。
  - 已归档的 [信任／Stop 子任务](../archive/2026-12/12-07-ssh-trust-stop-ownership/prd.md) 定义了共享 Stop 准入、回执确认与 owner 保留；真实 owner Stop、逆序释放及未开始／未知撤销已独立执行审核。[owner 链回执](../../../design/verification.md#20261214-ssh-owner-chain)
  - 剩余边界：准入是非阻塞快照，不排空原生失效；Android 服务／屏锁／Doze 下的同一竞争由综合验收负责。
- [x] 为逐跳私钥口令保存补加密跳板密钥夹具（`jump-save-passphrase`），验证保存→已保存口令重连→目标 PTY；其余多跳认证组合、拒绝／取消、循环超限和逆序清理仍待补证。
- [x] 目标（child）hop 的 KBI 显式凭据：扩展效果准入并新增 guarded KBI begin／respond；真实 sshd 目标 KBI、native 10,198,805 checks 与 JVM 74 套／1,232 项通过。[验证](../../../design/verification.md#20261210-ssh-target-hop-kbi)／[方案研究](research/child-nonpassword-effect-20261210.md)
  - 已补：目标 hop 多轮改密、PARTIAL、取消三个真实夹具，整轮通过。
  - 已补：child hop 私钥（guarded 发包、guarded begin、字节交付 frame 与 adapter 选定调用），真实夹具＋native 10,192,698 checks＋JVM 74 套／1,232 项通过。[验证](../../../design/verification.md#20261210-ssh-target-hop-key)
  - 已补：加密私钥在目标 hop 与中间 hop（显式口令、已保存口令、交互式提示）均通过真实夹具。[验证](../../../design/verification.md#20261210-ssh-target-hop-key)
  - 已补：交互式私钥口令提示接入跳板循环（deferred key + `KEY_PASSPHRASE` 邮箱 + child 元数据 guard），真实夹具通过。[验证](../../../design/verification.md#20261210-ssh-jump-key-prompt)
  - 仍开放：提示中的保存（受管视图已打开，只能经计划保存）；`continuePrivateKeyAuth` 是方法续接，跳板每 hop 单凭据不续接；`continueKeyboardInteractiveAuth`／`beginDiscoveredKeyboard` 同样不在跳板循环，设计选项见[决定文档](research/child-continue-discovered-decision-20261210.md)；2026-12-11 自主决定保持 A（不支持续接），用户可改为 B／C。
- [x] 多跳配置循环／超限：产品 profiles 对精确元组循环逐 host 拒绝（`SSH_CONFIG_UNSUPPORTED`），8 跳接受，9 跳整表 `SSH_CONFIG_LIMIT` 且已被断言固定（fail closed、不截断、`sockets=0`）；把 9 跳改为 8 跳时断言失败。[验证](../../../design/verification.md#20261210-ssh-profile-route-cycle)
  - 仍开放：是否把超限改为逐 host 诊断（当前为整表拒绝）。
- [x] 将 Android 与获授权真实服务器场景交综合验收。
  - 已交接：[综合验收设备计划](../12-07-ssh-terminal-final-acceptance/research/device-acceptance-plan-20261210.md) D7（三跳合成环境）与 [runbook §1](../12-07-ssh-terminal-final-acceptance/research/device-manual-runbook-20261212.md)；真实服务器 S1／人工 H1 仍需当次授权。
  - 设备双跳历史尝试约 75 轮后在表单状态间摆动（显式密码模式 `serverDriven=false`；自动模式跳板已保存凭据未被选中），未证明产品缺陷，也未建立终端；保留为未验证，不改写为通过。
