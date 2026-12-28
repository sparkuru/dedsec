# 生产 SSH 恢复 hook 接入：现状与选项（2026-12-10）

本文件记录事实、风险与选项，供用户决定；不修改产品或安全策略。合同来源为 [AppSecrets](../../../.trellis/spec/backend/app-secrets.md) 与 [SSH 配置导入规范](../../../.trellis/spec/backend/ssh-config-import.md)。

## 1. 现状

- `AppSecrets.attachSshRestoreReviewer(id, version, reviewer, approval)` 已存在，但**生产代码没有调用者**；只有 `SshRestoreTest` 等测试调用。
- 没有注册 reviewer 时，包含 SSH 对象的恢复预览被明确拒绝（fail-closed）。
- 已具备：`SshRestoreReviewer` 合同、`SshRestoreReview`／`ExactRestoreApproval`、`SshRestoreTest` 的合成审阅测试、`SshVaultAdapter` 的 bundle 提交与 SSH validator 边界。
- 缺失：生产 reviewer 的实际实现（对真实来源／目标清单给出 coverage／conflict／trust 投影）、审批 UI 接线、启动时注册点、提交时与 native／信任校验的联合路径。

## 2. 风险

- 若只注册一个不完整的 reviewer 就打开 mixed 导入，会把“有 SSH 对象”的恢复从 fail-closed 变为可执行，而 trust 冲突、密钥口令关联、外部来源等校验可能不全。
- 真实 SAF／设备路径未验收；JVM 结果不能替代。
- 恢复成功后旧会话／包装失效、重新登记等行为需要与公共库会话合同一起验证。

## 3. 选项

- **A. 保持 fail-closed（现状）**
  - 直到设备授权与完整联合验收可用；不改变安全姿态。
  - 混合恢复的用户需求暂时只能通过不启用。
- **B. 实现 Java 侧生产 reviewer 与注册点，但保留显式开关**
  - 先完成语义校验与 JVM 测试，默认仍关闭；需要用户明确开启并有设备验收。
  - 风险中等，需要明确 approval UI 与来源信任。
- **C. 直接完整接入（默认开启 mixed 导入）**
  - 需要同时完成 reviewer、approval UI、native／信任联合校验、设备验收与失败恢复；不在一轮内可行。

## 4. 建议

保持 A，先由用户确认是否需要 mixed 恢复的产品目标；若需要，按 B 实施并保留显式开关，设备验收后再评估 C。

## 5. 2026-12-11 追加发现：trust 投影的来源

- `SshRestoreReview.TrustChange` 需要逐条的 host、port、keyType 与来源／目标指纹。
- 纯 Java 侧没有 known_hosts 解析器；现有 `SshHostTrustMaterial.inspect` 依赖 native `ctos_ssh_files`（`nativeInspect`）。
- 因此生产 reviewer 若要产出 trust 变更，必须先决定：
  1. 允许 review 路径调用 native known_hosts 检查并写入合同；
  2. 或本版只产出 coverage／conflict，trust 行保持不可用（但 `TrustChange` 要求非空 host，需合同调整）。
- 在此之前不能实现完整的生产 reviewer。

## 6. 2026-12-11 追加：trust 投影的可行选项

- **A. 允许 review 路径调用 native known_hosts 检查**：`SshHostTrustMaterial.inspect(body, host, port, …)` 需要先知道 host，而枚举 host 仍缺解析器；等于还要再引入一层解析。不建议。
- **B. 调整 `TrustChange` 合同**：允许空 host 的文件级 trust 行。改动合同和 UI，但能表达“此 known_hosts 文件将被导入／替换／移除”。
- **C. 只用 coverage + `Conflict(kind=TRUST)`（推荐 v1）**：`TrustChange` 留空，known_hosts 的导入／替换／移除以文件级冲突行表达（`SshRestoreReview.Conflict` 已支持 TRUST 与源／目标对象 ID）。不需要解析器，也不改变现有合同；代价是没有逐主机指纹展示。
- 另外发现：`SshRestoreReview.requireReviewedMetadata` 对含 `keyBindings` 或 `accounts` 的清单直接返回 `VAULT_SSH_REVIEW_REQUIRED`，即使已注册 reviewer。含私钥／凭据的混合恢复因此还需要单独的合同扩展（review 行类型或 file-level 审阅），这与 trust 投影相互独立。

## 7. 2026-12-12 挂载评审（选项 C）

- 现状：`SshManifestRestoreReviewer` 已实现并有 JVM 测试；`SshRestoreTest` 新增的真实编排测试用该 reviewer 与最小 approval 完成 preview→commit→内容核对（18 项通过）。
- 挂载方式：在 `AppSecretsOwner.acquire` 中 `attachSshValidator` 之后调用
  `instance.attachSshRestoreReviewer("ctos-ssh", "1", new SshManifestRestoreReviewer(), approval)`。
  approval 只需做有界复核：`review.requireOpen()`，并确认 `consent.reviewBinding` 与 `review.binding` 一致；真正的用户确认已由 Flutter 预览页展示并由核心绑定。
- 风险：
  - mixed 导入将从 fail-closed 变为可执行；
  - trust 变更只有文件级冲突，没有逐主机指纹；
  - 含 `keyBindings`／`accounts` 的包仍会被拒绝（循环依赖未解决）；
  - 真实 SAF／设备路径尚未验证。
- 回滚：删除该一次挂载调用即回到 fail-closed。
- 建议：在用户确认产品目标，并完成一次设备 SAF 导入验收后再挂载；当前证据只支持“挂载在 Java 层可行”。

## 8. 需要用户确认

1. mixed SSH／TOTP 恢复是否是当前产品目标，还是继续 fail-closed？
2. 若实施，是否接受“Java 完成、设备未验收前默认关闭”的 B 方案？
3. 审批 UI 的入口与授权方式（沿用现有公共设置页）。
