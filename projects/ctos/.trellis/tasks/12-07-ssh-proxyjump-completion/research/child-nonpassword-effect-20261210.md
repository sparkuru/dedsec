# child hop 非密码凭据的效果准入研究（2026-12-10）

本文件只记录源码事实、已观察失败、风险和候选方案，不新增合同、不修改产品或 native 代码。合同来源为 [Stop 与所有权](../../../spec/backend/ssh-stop-ownership.md)、[ProxyJump](../../../spec/backend/ssh-proxyjump.md)；失败证据见[验证](../../../../design/verification.md#20261210-ssh-target-hop-kbi-guard)。

## 1. 已观察事实

- 真实 sshd 夹具中，“跳板 hop 用临时密码、最终目标 hop 用 KBI”在 `SshPasswordConnector.createJumpConnection` 的 `hop.session.beginUserauthService()` 失败，Java 统一映射为 `SSH_SESSION_SERVICE`。
- 目标 sshd 完成 KEX 后客户端立即关闭，没有任何 userauth 请求；跳板 hop 已认证并打开 `direct-tcpip`。
- 根 hop 的 KBI（`jump-kbi`）正常通过；失败只出现在 child hop（`hop > 0`）。

## 2. 源码路径

- `enter_jump_effect()`（`ssh_native_client.c`）是受保护 service／discovery 请求的准入函数；它要求：
  - owner 线程、未关闭／未失败、存在 `upstream_relay`；
  - 没有其它 `jump_effect_generation` 在进行；
  - 非 `automatic_selection`；
  - `authentication_selection_kind == PASSWORD` 且 `authentication_stage == 1`；
  - 已 `completed`，`wire_effect_phase == AUTHENTICATING`；
  - `wire_effect_generation == generation`，`wire_effect_pair()` 成功；
  - KEX 已完成、非初始 KEX、非 rekey；
  - 全局效果快照等于 `generation`。
- 调用者：`ctos_ssh_native_client_begin_userauth_service_guarded()` 与 `ctos_ssh_native_client_begin_auth_discovery_guarded()`。Java 在 `captureFreshSelectedEffect()` 返回非零时调用 guarded 变体。
- wire effect 生命周期：`begin_jump_guarded()` 以当前效果快照建立 CONNECTING 并绑定父子；child KEX 通过 `wire_effect_promote_kex()` 把父子同时提升为 AUTHENTICATING；`wire_effect_authentication_complete()` 在 userauth 成功／失败回复时重置父子。
- KBI 的应答路径不经过 `enter_jump_effect`：`respond_keyboard_interactive()` 使用 `auth_is_live()`、`auth_output_is_clear()`、`auth_effect_upstream_open()` 与 `stop_effect_admit()` 的既有准入。
- 逐字交付路径 `effect_callback_frame()` 另要求 PASSWORD 选择，但它只约束“选定凭据字节”的交付；KBI 不交付该字节。

## 3. 风险与不变量

扩展准入时必须保持：

1. **精确 wire pair**：只能操作与父 hop 成对、同一 generation、同一期限的 child。
2. **代次新鲜**：全局快照必须等于 Java 捕获的 generation；STOP／撤销先赢时不得发送 service／discovery。
3. **STOP 排序**：准入之后、实际发包之前仍要有 STOP CAS；单次准入不可复用于下一包。
4. **单所有者**：`jump_effect_generation` 在调用期间独占，调用后清零；不得与其他效果重入。
5. **秘密交付**：KBI 的 challenge／response 继续走自己的 `auth_proof` 与输入复制准入，不因 service 准入放宽而获得选定凭据字节能力。
6. **完成回收**：KBI 最终 SUCCESS／FAILURE 必须经过 `wire_effect_authentication_complete()`，否则下一 hop 会看到未重置的 wire pair。

## 4. 候选方案

- **A. 在同一 wire effect 下允许 KBI（推荐目标，需验证）**
  - 把 `enter_jump_effect()` 的选择类型限制从“仅 PASSWORD”扩为“PASSWORD 或 KEYBOARD_INTERACTIVE”，保留其余全部检查。
  - 需要 native 正反例：child KBI service／discovery 准入成功；错误 generation、STOP 先赢、父失效、重入、非 AUTHENTICATING 阶段仍拒绝；KBI 完成后 wire effect 已重置；KBI 应答在 STOP 后仍被拒绝。
  - 需要真实夹具：目标 hop KBI、中间 hop KBI（三跳）、KBI PARTIAL／取消。
  - 风险：目前没有证据说明 PASSWORD 限制只是实现时的范围，而不是隐含的不变量；在 native 测试补齐前不能合并。
- **B. 明确不支持并精确失败（低风险短期）**
  - 在 Java 建立 hop 计划时，对 child hop 的非密码显式凭据提前拒绝为 `SSH_JUMP_AUTH_UNSUPPORTED`，而不是等到 `beginUserauthService` 报 `SSH_SESSION_SERVICE`。
  - 不改变 native 安全模型；需要在 product 测试中验证拒绝发生在任何 socket 之前，并更新合同“逐跳凭据”的实际支持范围。
- **C. 独立 KBI 效果域（长期）**
  - 为 KBI 往返建立与选定凭据分离的效果记账；工作量和风险显著高于 A，只有 A 被证明不可行时才考虑。

## 5. 实验：只放宽 `enter_jump_effect` 不足（2026-12-10）

- 临时把 `enter_jump_effect()` 的选择类型限制扩为 `PASSWORD` 或 `KEYBOARD_INTERACTIVE`，其余条件不变，并重跑目标 hop KBI 的真实夹具。
- 结果：失败从 `SSH_SESSION_SERVICE`（service 准入）前移到 `SSH_JUMP_EFFECT_GUARD`（Java）。目标 sshd 的 KEX 已通过，服务请求已发出，但 KBI 认证开始前被拒绝。
- 第二道门：`SshNativeSession.beginKeyboardInteractiveAuth()` 直接调用 `requireFreshEffectGuard()` → `SshNativeCallbackAdapter.requireChildEffectGuard()`。后者在 child 存在 trust source 时，除不确定／已取消外恒拒绝；它不像 `beginSelectedSavedPassword()` 那样先用 `captureFreshSelectedEffect()` 取得代次再调用 guarded native。
- 同时，native 的 `begin_keyboard_interactive_auth()` 没有 generation 参数，也没有 `enter_jump_effect` 路径；即缺少与 `beginPasswordAuthGuarded` 对等的 guarded KBI 入口。
- 因此方案 A 至少需要：guarded native KBI begin（可能还有 respond）、Java 代次捕获与 fence 接线、native 正反例和真实夹具。实验已完整回退，仓库无残留改动。

## 6. 结果（2026-12-10 后续实现）

- 按方案 A 完成：`enter_jump_effect` 允许 KBI；KBI 请求／应答使用 guarded 效果获取；新增 guarded begin／respond 的 native、JNI 与 Java 分派；`requireKeyboardStageLive` 使用 child 元数据 guard。
- 真实 sshd 目标 hop KBI、native 客户端 10,198,805 checks 与 JVM 74 套／1,232 项通过。证据见[验证](../../../../design/verification.md#20261210-ssh-target-hop-kbi)。
- 仍开放：child hop 的多轮改密／PARTIAL／取消，以及 `continueKeyboardInteractiveAuth`／`beginDiscoveredKeyboard` 的 child 路径。

## 7. 私钥 child hop 探测（2026-12-10）

- 临时产品模式：跳板临时密码、目标 hop 使用已保存私钥，经精简真实夹具（同一产品类／native 库、三台真实 sshd）运行。
- 结果：仍在 `beginUserauthService` 失败，Java 映射为 `SSH_SESSION_SERVICE`：
  ```
  im.majo.ctos.VaultException: The SSH session is no longer usable
      at im.majo.ctos.SshNativeSession.beginUserauthService(SshNativeSession.java:1851)
      at im.majo.ctos.SshPasswordConnector.createJumpConnection(SshPasswordConnector.java:1397)
  ```
- 源码上即使允许 `enter_jump_effect` 接受 PRIVATE_KEY，还有两处限制：
  1. `effect_callback_frame()` 要求 `authentication_selection_kind == PASSWORD`，而私钥正文复制走该 frame；
  2. `begin_private_key_auth()` 的发包路径只有 `stop_effect_admit()`，没有 guarded `effect_acquire_for_client()`。
- 因此 child hop 私钥至少需要：放宽两处选择检查、guarded 私钥发包、guarded native begin／JNI／Java 分派，以及私钥材料交付的专项测试。探测改动当时已回退。

### 结果（后续实现）

- 上述四处均已落地，另需 `SshNativeCallbackAdapter.credentialBytes` 对受保护 child 的私钥选定调用改走 `requireProtectedEffect()`。
- 真实 sshd 目标私钥、native 客户端 10,192,698 checks 与 JVM 74 套／1,232 项通过。证据见[验证](../../../../design/verification.md#20261210-ssh-target-hop-key)。

## 8. 建议顺序

1. 先做 B 的产品级精确诊断（若用户接受短期边界），避免把“未实现”暴露为通用会话错误。
2. 为 A 补 native 测试与非密码 child hop 的正反例；通过后再改准入条件并跑完整夹具。
3. 任何方案都不能把本轮失败改写成通过；设备与真实账号另行验收。
