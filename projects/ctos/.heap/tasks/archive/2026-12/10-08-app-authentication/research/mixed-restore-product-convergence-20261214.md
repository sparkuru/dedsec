# 混合 SSH/TOTP 恢复：产品合同确认、P1 实施与验收准备（2026-12-14）

本文件承接 [BASE-01–15 结项审计证据矩阵](base-ac-evidence-matrix-20261214.md)，只处理 BASE-05／09／10 的混合恢复缺口，不重新审计已充分的 55 个子项，也不改变任何现有恢复、信任或覆盖授权语义。所有结论区分「合同依据」「分析」「用户已确认的决定」。

**2026-12-14 P1 更新：用户已正式确认 D1–D5**（原文见第 6 节）。确认的产品决定是：混合恢复保留为本版目标但生产在验收前不挂载（D1，不增加用户实验开关）；v1 采用文件级 `TRUST` 冲突审阅并明确 UI 粒度（D2）；metadata 以显式 `KEY_BINDING`／`ACCOUNT` coverage 行审阅、只展示最小必要非秘密字段（D3）；沿用现有预览页、显式确认和覆盖确认，native approval 只做有界复核（D4）；设备验收留到 P2（D5）。**已确认的是产品语义，不是生产能力**：生产 reviewer／approval 仍未挂载，真实 SAF 混合恢复、跨设备与综合验收仍未执行。

合同来源：

- [本任务 PRD](../prd.md) BASE-05／09／10 及其恢复审阅 AC。
- [SSH 父任务 PRD](../../10-08-ssh-terminal/prd.md) AC9／AC10。
- [综合验收 PRD](../../12-07-ssh-terminal-final-acceptance/prd.md) 与 [AC 矩阵](../../12-07-ssh-terminal-final-acceptance/research/ac-matrix-20261210.md)。
- [App 统一秘密库与公共认证](../../../../../../design/app-authentication.md) 的文件/密钥契约、信任迁移与恢复审阅段落。
- [本任务 design](../design.md) 的恢复审阅合同（含「不解析 known_hosts 或私钥原文到 UI」）。
- [AppSecrets 宿主规范](../../../../../spec/backend/app-secrets.md) 恢复 hook、投影字段与默认拒绝规则。

## 1. 当前能力与原始合同的差距

| 能力 | 当前状态 | 合同依据 | 差距性质 |
| --- | --- | --- | --- |
| 生产 reviewer 挂载 | `AppSecretsOwner` 只挂 `SshPasswordManifestValidator`，没有 `attachSshRestoreReviewer` 调用 | BASE-09 AC；design「生产 provider 缺失时拒绝相关恢复」 | 实现缺口（09.6） |
| Reviewer 投影 | `SshManifestRestoreReviewer` 已实现：来源/目标完整文件与非 TOTP 凭据 coverage，known_hosts 以文件级 `TRUST` 冲突表达 | BASE-09 AC「完整审阅」；design「不解析 known_hosts 到 UI」 | 已实现，未获产品批准 |
| 逐主机信任变化 | 无 `TrustChange`；只有文件级冲突 | design「信任变化/冲突/删除/无法映射」；`TrustChange` 合同存在 | 待决（09.7） |
| keyBindings/accounts 审阅 | P1 前 `requireReviewedMetadata` 直接拒绝任何含这些元数据的来源或目标；P1 后改为显式 `KEY_BINDING`／`ACCOUNT` coverage | BASE-09 AC「私钥身份、凭据关联」 | 已实现（09.8，D3 已确认） |
| 生产审批 | 无 `ExactRestoreApproval` 实现或注册点 | design「一次 host consent receipt 再经审批 gate」；spec「bounded metadata check」 | 待决（09.9） |
| 预览 UI | 已展示 `restoreReview`、覆盖确认和信任确认，并回传 `reviewBinding` | BASE-05／09／10；F0 测试 | 已有，需可理解性改进 |
| 设备 SAF 混合恢复 | 未执行 | BASE-05／09／10；父 AC9／AC10 | 缺验证，需设备授权 |
| 跨设备恢复后实际连接 | 未执行 | 父 AC9／AC10；综合验收 AC5 | 综合验收 |

事实边界：

- JVM 编排能证明「reviewer 返回的投影与双方清单完全一致、绑定不可替换、审批在效果边界复核」，不能证明真实 SSH 信任语义或设备 SAF 路径。
- 当前 known_hosts 的 Java 侧检查需要先给出 host（`SshHostTrustMaterial.inspect` 依赖 native 逐 host 检查）；没有枚举解析器，且 hashed host 无法反推。这是 D2 的关键技术事实。
- P1 前 metadata 的拒绝发生在 reviewer 之前，真实含已保存密码/密钥绑定的混合库无法恢复；P1（D3 已确认）改为显式 coverage 行后，缺行或错绑定仍由 core 拒绝，完整投影可进入提交。

## 2. D1–D4 逐项结论

### D1 混合恢复是否为本版产品目标（已确认）

**用户确认（2026-12-14）：保留为本版产品目标；验收完成前生产保持不挂载，不增加用户实验开关；生产启用另行决定。**

**建议：保留为产品目标，但采用「生产不挂载即默认关闭」的候选方案；不新增面向用户的实验开关，验收通过后再一次性挂载。**

- 合同依据：BASE-05／09／10 与父 AC9／AC10 都要求混合备份恢复；[implement](../implement.md) 同时明确「不挂假 parser/空 reviewer，不启用 production mixed」。两者并不矛盾：合同要求最终能力，当前证据只允许候选实现。
- 「默认关闭」的最简实现是保持 `AppSecretsOwner` 不挂载，在隔离 fixture／JVM 中完成 reviewer + approval 的完整编排；不需要设置项、BuildConfig 开关或用户可见的「实验功能」。
- 不推荐面向用户的开关：它会把未完成的安全路径交给用户开启，增加支持面和误用风险，也不符合「不以降低安全要求换取归档」。
- 本轮不挂载：用户尚未确认 D2–D4，且没有设备授权。即使 D1 被确认，挂载仍依赖 D2–D4 与设备 SAF 验收。

### D2 信任投影保真度（已确认）

**用户确认（2026-12-14）：v1 采用文件级 `TRUST` 冲突审阅；UI 必须明确审阅粒度为整个文件，不提供逐主机指纹列表；不扩展 known_hosts 解析器。**

**建议：v1 接受文件级 `TRUST` 冲突（当前选项 C 形态），但 UI 必须明确「文件级、不列逐主机指纹」，连接时仍以实际指纹核验为准。**

- 合同依据：[本任务 design](../design.md) 明确「投影列明来源/目标信任条目、冲突/变化/删除/无法映射，不解析 known_hosts 或私钥原文到 UI」；[公共契约](../../../../../../design/app-authentication.md) 把实际信任变化语义交给 SSH provider，并要求冲突/删除不得静默。
- 文件级冲突已经能表达：来源独有（`UNKNOWN_MAPPING`）、内容变化（`CONTENT_CHANGED`）、目标独有（`TARGET_REMOVED`），并以精确 object ID 绑定。它不表达「哪个 host 的哪个指纹被新增/替换/删除」。
- 逐主机方案需要新的 known_hosts 枚举解析器（Java 或复用 native OpenSSH 代码）、hashed host 的处理策略、通配/否定/`@cert-authority`/`@revoked`/非标准端口的语义，以及独立安全审阅。它是合同扩展，不是 v1 的必要条件。
- 反向解释：合同中的「信任条目」也可能被读作逐 host 行。本文件不把文件级说成唯一合法解释；若用户持该解释，则当前形态不满足 D2，需要按 A 补解析器。无论哪种粒度，连接时的实际指纹核验始终是权威，审阅不能替代它。
- 因此：文件级 v1 可以被解释为满足原始合同的「信任覆盖审阅」，但不能宣称「逐主机信任条目完整投影」。若用户要求逐主机，则 D2 改为 A，并把解析器所有权、hashed host 显示限制和测试矩阵纳入实施。

### D3 keyBindings/accounts 的审阅投影（已确认）

**用户确认（2026-12-14）：采用显式 `KEY_BINDING`／`ACCOUNT` coverage；展示字段遵循最小必要原则，不展示秘密内容。**

**建议：采用显式 coverage 行（`KEY_BINDING`／`ACCOUNT`），而不是继续拒绝或仅做 UI 派生摘要。**

- 合同依据：BASE-09 AC 要求恢复「私钥身份、凭据关联」；design 要求来源与已认证目标的完整审阅。当前直接拒绝使含已保存 SSH 密码或密钥绑定的真实混合库无法恢复，属于合同未完成，而不是可选扩展。
- 为什么放在 coverage：coverage 是核心唯一做「期望集合相等 + 重复拒绝 + 对象绑定核对 + 纳入 reviewBinding」的列表。把元数据放进去可以复用同一完整性和防替换机制。
- 为什么不选「UI 派生摘要」：摘要不在核心里，容易只显示而不绑定；若另建一条 metadata 绑定路径，等于重复实现 coverage 的完整性和上限检查。
- 为什么不继续拒绝：这会让 BASE-09／10 的混合部分长期无法闭环，且与「凭据关联一起恢复」的合同直接冲突。
- 行形状的最小约束（实施时再固定编码）：
  - `kind=KEY_BINDING`，`objectId=binding.id`，`path=私钥文件逻辑路径`，`identity=私钥身份`，`objectBinding` 为对 private/public/certificate/passphrase 引用 ID 与双方对象绑定的域分隔摘要。
  - `kind=ACCOUNT`，`objectId=account.id`，`path` 与 `identity` 分别承载受限长度的目标/主机与账号信息，`objectBinding` 为对 targetIdentity/host/port/username/authKind/credentialId 及被引用对象绑定的域分隔摘要。
  - 不包含任何口令、私钥或种子明文；所有被引用 ID 必须同时出现在 coverage；重复行、缺行、错绑定一律拒绝。
- 兼容性：mixed 恢复尚未启用，可以改变投影形状；纯 TOTP legacy 路径不受影响。旧的混合 preview/binding 本就不被生产接受，无需兼容。

### D4 审批入口与授权方式（已确认）

**用户确认（2026-12-14）：沿用现有恢复预览页、显式确认和覆盖确认；保持现有管理认证和授权边界，不增加重复审批页面。**

**建议：沿用现有恢复预览页；一次显式「已审阅并批准」确认 + 覆盖确认；提交携带 `reviewBinding`；native `ExactRestoreApproval` 只做有界复核。**

- 合同依据：spec 要求 approval 是 bounded metadata check，不得解析、读写磁盘或拉起系统 UI；design 要求 host consent receipt 再经审批 gate。
- 现有页面已经展示审阅行、要求覆盖确认和信任确认，并把接受的 `reviewBinding` 传给 `importCommit`；F0 有对应测试。这是 D4=A 的现成形态。
- native approval 的职责应明确为：`review.requireOpen()`、`consent.reviewBinding == review.binding`、provider/registration 未变、期限/代次有效。它不是第二个用户身份因素，也不能替代用户确认。
- 若产品要求「恢复前再做一次系统认证」，那是新的授权要求（目前没有可绑定任意同意的系统凭证 receipt），不应在 v1 悄悄加入。
- UI 需要改进的是可理解性，而不是流程：分组、把 object ID 解析成路径/类型、只在有来源信任记录时显示该列表、明确文件级信任限制。

### 安全审阅汇总

| # | 检查点 | 结论 | 依据／残余风险 |
| --- | --- | --- | --- |
| S1 | 投影是否泄露秘密 | 通过 | coverage 只含类型/ID/路径/身份/摘要；凭据摘要经每预览随机 HMAC 替换，F0/J0 断言不显示原始摘要；metadata 行不得含口令或私钥内容。 |
| S2 | 审阅是否可被替换 | 通过（JVM） | reviewBinding 绑定双方密文摘要、provider 版本/代次、完整投影；consent 与 approval 在提交前后复核；目标换代/来源替换/换版/撤销/过期均拒绝。 |
| S3 | 信任审阅是否会被误解为连接授权 | 需持续披露 | 审阅只描述覆盖/变化；连接仍以实际目标/端口/指纹核验。文件级投影看不到逐主机变化，UI 必须明说。 |
| S4 | 不完整/不支持内容 | 默认拒绝 | 缺 validator/reviewer/approval、coverage 不全/重复/超限、metadata 无投影、畸形 SSH 内容均拒绝，保留旧库；不截断风险。 |
| S5 | reviewer 执行位置与资源 | 有界 | reviewer 在最终请求互斥前运行，只读内存 manifest；不得做磁盘/系统 UI/网络。当前 reviewer 无 I/O。 |
| S6 | 恢复是否扩大主机信任 | 否 | 恢复只替换库内容；known_hosts 变化仍受连接时指纹检查。来源可解密不等于远端身份可信。 |
| S7 | 失败保持与原子性 | 通过（JVM） | 提交前失败/取消保留原库与快捷材料；提交后不确定锁库并恢复，不谎报旧库保留。 |
| S8 | 平台兼容 | 本轮修正一处 | `SshManifestRestoreReviewer` 的 Java 9 集合工厂改为 API28 可用集合；API28/29 整体仍未设备验证。 |
| S9 | 隐私最小化 | 基本满足 | 投影可含主机名、用户名、逻辑路径等用户自己的元数据，仅在本地审阅页显示；不写日志、不返回任意秘密枚举。 |

残余风险按优先级：文件级信任审阅的表达力（D2）、metadata 投影字段的显示与绑定编码（D3）、approval 不能独立证明用户在场（D4）、真实 SAF/provider 与跨设备行为（设备／综合验收）。

## 3. 推荐的最小产品范围（v1）

在用户确认 D2=B、D3=A、D4=A 的前提下：

1. Reviewer：`SshManifestRestoreReviewer` 扩展 metadata coverage；完整覆盖来源与已认证目标的全部 SSH 文件、非 TOTP 凭据、key binding 与 account；known_hosts 以文件级 `TRUST` 冲突表达。
2. Approval：实现一个有界的 `ExactRestoreApproval`，只复核 review open、consent binding、provider 注册与期限/代次。
3. 挂载：在上述合同完成且设备 SAF 混合恢复验收通过后，才在 `AppSecretsOwner` 注册；验收前保持不挂载。
4. UI：沿用现有预览页；明确来源/现有分组、文件级信任限制、完整确认和取消；失败保持原库。
5. 保持：纯 TOTP legacy 路径不变；来源或目标任一含 SSH 都必须有 validator + reviewer + approval；目标 SSH 被纯 TOTP 来源覆盖时仍展示目标影响。
6. 不做：逐主机 trust 解析、用户可见实验开关、自动合并、部分恢复、SSH 转发/ProxyJump 扩展、跨 App 导出。

## 4. 混合恢复专项验收矩阵

状态代码：

- `E`：现有证据可直接复用（注明来源）。
- `N`：需要新的独立验证（JVM／Flutter／设备）。
- `FA`：父任务综合验收承接。
- `D`：依赖用户产品决定。
- `OK`：本轮范围内已由现有证据闭合（不含综合验收）。

所有者：`BASE` = 公共库自身验收；`FA` = 父任务跨业务设备综合验收；`USER` = 产品决定。

### 4.1 目标状态与内容组合

| ID | 来源 | 目标 | 期望 | 现状 | 所有者 |
| --- | --- | --- | --- | --- | --- |
| MR-01 | 纯 TOTP | 空 | legacy 路径，无需 SSH hook | `OK` E：J0 `pureTotpLegacyPathNeedsNoSshHook…`；D-UI 空库真实 UI/SAF | BASE |
| MR-02 | 纯 SSH | 空 | 需完整审阅；只验证来源口令 | `OK`：`SshRestoreTest.productionManifestReviewerRestoresPureSshIntoEmptyTarget`（JVM）；设备未验 | BASE |
| MR-03 | 混合 | 空 | 需完整审阅；只验证来源口令 | `OK`：J0；P2 设备（API30 模拟器） | BASE |
| MR-04 | 含 metadata | 空 | D3 决定后覆盖 metadata | `OK`（P1 JVM＋P2 设备）：metadata coverage 行；`productionReviewerRestoresReviewedMetadataIntoEmptyTarget`；API30 fixture 恢复含 metadata 来源通过 | BASE |
| MR-05 | 纯 TOTP | 非空 TOTP | legacy 路径 | `E`：J0／D-UI | BASE |
| MR-06 | 纯 TOTP | 非空 SSH | 必须展示目标 SSH 移除影响 | `OK`：J0；P2 设备显示“文件 · 移除现有内容”并提交覆盖 | BASE |
| MR-07 | 纯 SSH | 非空 TOTP | 展示导入的 SSH 对象 | `OK`（P1 JVM）：`productionReviewerImportsSshOverNonEmptyTotpTarget`；设备未验 | BASE |
| MR-08 | 混合 | 非空混合 | 双方完整 coverage + 冲突 | `OK`：J0；P2 设备（API30 fixture） | BASE |
| MR-09 | 含 metadata | 非空含 metadata | D3 决定后覆盖 metadata | `OK`（P1 JVM＋P2 设备）：双方 metadata coverage 与冲突；`productionReviewerShowsBothMetadataSidesAndConflicts`；API30 fixture 显示双方 metadata 并通过 | BASE |
| MR-10 | 同 ID 不同内容 | 同 ID 不同内容 | identity/content 冲突可见且不可静默 | `E`：`SshManifestRestoreReviewerTest`；P2 设备显示身份/内容变更冲突 | BASE |
| MR-11 | 来源/目标口令不同 | 已有库 | 来源与目标分别认证 | `E`：J0 `emptyTargetNeedsOnlySourcePassword` 等；D-UI TOTP；P2 设备来源/目标口令分别使用 | BASE |
| MR-12 | 错误目标口令 | 已有库 | 拒绝且保留原库 | `E`：J0 `actualFreshTargetPasswordRequired…` | BASE |

### 4.2 正常、取消、失败与不支持输入

| ID | 场景 | 期望 | 现状 | 所有者 |
| --- | --- | --- | --- | --- |
| MR-13 | 预览阶段取消 | 不提交，原库/快捷材料不变 | `E`：J0；D-UI TOTP；P2 设备取消后密文逐字节不变 | BASE |
| MR-14 | 提交 guard 取消 | 不提交，原库不变 | `E`：J0 `cancellationLockExpiryAndSnapshotChange…` | BASE |
| MR-15 | 提交前 IO 失败 | 原库不变 | `E`：J0 `preclaimIoAndCancellationRetainRecord…` | BASE |
| MR-16 | 提交后结果不确定 | 锁库并从未确定状态恢复，不谎报旧库保留 | `E`：J0 `preclaimIo…afterClaimNeverReopens` | BASE |
| MR-17 | 预览过期 | 拒绝 | `E`：J0 | BASE |
| MR-18 | 预览/提交期间锁库 | 拒绝 | `E`：J0 | BASE |
| MR-19 | reviewer 换版/撤销 | 旧 preview 失效 | `E`：J0 `providerReplacementRevocation…` | BASE |
| MR-20 | 错误 binding / 拒绝 consent | 拒绝 | `E`：J0 `oldBooleanWrongBinding…` | BASE |
| MR-21 | 审批在最终 guard 撤回 | 拒绝 | `E`：J0 `finalGuardRechecksApproval…` | BASE |
| MR-22 | 缺 SSH validator | 拒绝 | `E`：J0 `missingHooksRejectEitherSshSide…` | BASE |
| MR-23 | 缺 reviewer | 拒绝 | `E`：J0 同上 | BASE |
| MR-24 | coverage 缺失/重复/错身份/错内容 | 拒绝 | `E`：J0 `partialDuplicateWrongIdentity…` | BASE |
| MR-25 | 审阅超限 | 拒绝，不截断 | `E`：J0 `boundsAndInvalidTrustReferences…` | BASE |
| MR-26 | 非法 trust/coverage 引用 | 拒绝 | `E`：J0 同上 | BASE |
| MR-27 | 畸形 SSH 文件/引用/闭包 | 拒绝且不覆盖 | `E`：J0 manifest 测试；D-CFG 设备导入边界 | BASE |
| MR-28 | 含 keyBindings/accounts | D3 决定前拒绝；决定后必须完整审阅 | `OK`（P1 JVM＋P2 设备）：缺行/篡改行拒绝；完整行可提交并显示 | BASE |
| MR-29 | 纯 TOTP legacy 提交却带 mixed review binding | 拒绝 | `E`：J0 | BASE |

### 4.3 用户审阅完整性与可理解性

| ID | 场景 | 期望 | 现状 | 所有者 |
| --- | --- | --- | --- | --- |
| MR-30 | 来源 coverage | 全部文件 + 非 TOTP 凭据 | `E`：J0；`SshManifestRestoreReviewerTest`；P2 设备“来源库（将导入）” | BASE |
| MR-31 | 目标 coverage | 已认证目标的全部对应对象 | `E`：J0；P2 设备“现有库（将被覆盖）” | BASE |
| MR-32 | 纯 TOTP 来源覆盖 SSH 目标 | 目标信任/文件/凭据移除可见 | `OK`：J0；P2 设备显示移除并提交 | BASE |
| MR-33 | 信任文件导入/变化/删除 | 文件级 TRUST 行可见 | `E`：JVM；F0 fixture 显示；P2 设备文件级说明 | BASE |
| MR-34 | metadata 行 | D3 决定后可见且绑定 | `OK`（P1 JVM/Flutter＋P2 设备）：展示密钥绑定/账号行；绑定变化与篡改拒绝 | BASE |
| MR-35 | 凭据摘要泄露 | 不显示原始摘要，只显示 opaque token | `E`：J0 `publicProjectionNeverExposes…`；F0 `bound-key` 不显示 | BASE |
| MR-36 | 长投影 | 可滚动且不截断 | `E`：F0 `restore projection scrolls…`；P2 设备 40 行长投影滚动 | BASE |
| MR-37 | 最终确认 | 必须勾选审阅确认；提交携带接受的 binding | `E`：F0；P2 设备勾选并提交 reviewBinding | BASE |
| MR-38 | 文件级信任限制说明 | UI 明确不列逐主机、连接仍核验 | `OK`：文案改进 + F0 断言；P2 API30 设备断言原文；人工观感未评 | BASE |

### 4.4 成功后与跨设备

| ID | 场景 | 期望 | 现状 | 所有者 |
| --- | --- | --- | --- | --- |
| MR-39 | 恢复成功 | 新 UUID/gen1、旧快捷材料清空、会话锁定 | `E`：J0；D-UI TOTP；P2 设备快捷材料清空/会话锁定/旧口令拒绝 | BASE |
| MR-40 | 恢复后快捷重登记 | 系统认证后重新登记可用 | `OK`（P2 设备）：API30 模拟器，导入后提示→口令表单→系统 PIN→quick wrapper 登记 | BASE |
| MR-41 | 恢复后 SSH 实际连接 | 主机指纹核验、凭据可用 | `FA`：综合验收 AC5／AC10 | FA |
| MR-42 | 真实第二台设备恢复 | 同一格式、不同设备可恢复 | `FA`：综合验收 AC10 | FA |
| MR-43 | 两业务同一设置/会话 | TOTP/SSH 设置一致、导航不绕过授权 | `FA`：综合验收 AC10 | FA |

### 4.5 矩阵统计

- 已有 JVM／Flutter 证据：MR-01–03/05–06/08/10–27/29–33/35–39；P1 补齐 MR-04/07/09/28/34。
- P2 设备证据（API30 x86_64 AOSP 模拟器、隔离 fixture）：MR-03/04/06/08/09/10/11/13/28/30/31/32/33/34/36/37/38/39/40。picker 启动结果为 fixture 注入，真实选择交互与真实 arm64 validator 仍未验。
- 仍需设备/综合验证：MR-38 人工观感、MR-41/42/43 综合验收；真实 SAF picker、强生物、API28/29 另列。
- 等待产品决定的 MR：无（D1–D5 已于 2026-12-14 确认）。
- 明确不能以 JVM 替代的：真实 SAF 混合恢复、恢复后重新登记、实际 SSH 连接、跨设备联合；P2 已覆盖其中隔离设备可覆盖的部分。

### 4.6 P2b arm64 补充（2026-12-15，AIO-3568J 用户 10）

不改变上表原来的状态码，只追加 arm64 证据：

| MR | arm64 结果 | 层 |
| --- | --- | --- |
| MR-03/08 | 空／非空目标恢复通过 | UI（shape-only validator）＋ MR-08 核心（真实 validator） |
| MR-04/09/28/34 | metadata（key binding／account）审阅行显示并通过；核心真实 validator 覆盖 account | UI＋核心 |
| MR-06/32/33 | TOTP 覆盖 SSH 目标：移除行、文件级信任说明、取消保持、确认后 1 TOTP／0 文件 | UI |
| MR-10/11/13/30/31/37/39 | 冲突可见、双口令、取消保持、双方分组、确认绑定、恢复后锁定/旧口令拒绝 | UI；MR-13/39 另有核心 |
| MR-40 | **阻塞**：隔离测试用户无锁屏凭据，未取得系统认证，不重登记 | 需要设备安全凭据 |
| MR-38 | 文案断言通过；人工观感仍未评 | UI |

真实 DocumentsUI 通过 `freshFixtureEndToEndFlow`（纯 TOTP 空库，131.9 秒）单独记录；混合恢复的 picker 仍是注入结果，不据此把 MR-03 等记作真实 picker 通过。真实 arm64 validator 只由 `mixedRestoreProductionValidatorCoreFlow` 证明。

## 5. 已有证据可复用的范围

| 证据 | 可复用 | 不可外推到 |
| --- | --- | --- |
| J0：190 项公共库 JVM（Vault/Session/Operation/Manifest/ManifestLifecycle/ExportTransaction/ExportWriter/Restore/Reviewer/Bundle）；本轮重跑为 193 项 | 核心编排、绑定、失败保持、reviewer/validator 合同 | 真实 SSH 信任语义、设备 SAF、跨设备连接 |
| F0：92 项 Flutter（secrets_ui/settings_navigation/authenticator） | 预览展示、确认绑定、取消与错误文案 | 真实 provider、真实设备文件选择 |
| D-UI：2026-10-10 空库真实 UI/SAF E2E（235.79 秒） | 纯 TOTP／空库的创建、导出、同名覆盖、双方口令、取消与恢复流程 | 非空混合库、SSH 文件恢复、当前 APK |
| D-CFG：2026-12-14 SSH 配置导入设备矩阵 | SAF 本次授权、受管密文落盘、配置预览拒绝执行 | 恢复审阅、信任迁移、目标覆盖 |
| D-QA：2026-10-12 快捷认证 E2E（95.811 秒） | 本设备快捷登记/解封/关闭机制 | 恢复后的重登记（未执行） |
| SshRestoreTest／ReviewerTest | 公共编排与文件级 trust 投影 | 生产挂载、逐主机 trust、metadata 投影 |

任何 D3 合同变更都会改变 reviewBinding 的 canonical 编码，并使现有混合 preview 测试的精确投影断言需要更新；纯 TOTP legacy 证据不受影响。

## 6. 用户已确认的决定（2026-12-14）

1. **D1 已确认**：混合 SSH/TOTP 恢复属于本版产品目标。验收完成前生产保持不挂载，不增加用户实验开关；生产启用另行决定。
2. **D2 已确认**：v1 采用文件级 `TRUST` 冲突审阅。UI 必须明确告知审阅粒度为整个文件，不提供逐主机指纹列表；不扩展 known_hosts 解析器。
3. **D3 已确认**：采用显式 `KEY_BINDING`／`ACCOUNT` coverage。展示字段遵循最小必要原则，不展示秘密内容。
4. **D4 已确认**：沿用现有恢复预览页、显式确认和覆盖确认。保持现有管理认证和授权边界，不增加重复审批页面。
5. **D5 已确认**：设备验收暂不在本轮执行，留到 P2。

这些是产品语义决定，不等于生产能力已启用：生产 reviewer／approval 仍未挂载，真实 SAF、跨设备与实际连接验收仍未执行。

## 7. 后续实施阶段与依赖

| 阶段 | 内容 | 依赖 | 当前状态 |
| --- | --- | --- | --- |
| P0 | 合同收敛、验收矩阵、UI 可理解性与拒绝文案、定向测试 | 无 | 已完成（见第 9 节） |
| P1 | metadata coverage 合同与 reviewer；ExactRestoreApproval；注册点；JVM 测试；spec/UI 更新 | D2/D3/D4 确认 | **已完成（2026-12-14，见第 9 节）** |
| P2 | 隔离 fixture 的混合恢复设备验收：空/非空目标、混合/纯 TOTP 覆盖 SSH 目标、正常/取消/失败、内容读回、快捷重登记、非空混合库改口令 | P1 + 设备授权（D5） | **已完成（2026-12-14，API30 模拟器；见第 11 节）** |
| P2b | arm64 开发板补充：真实生产 validator 核心恢复、真实 DocumentsUI、混合恢复 UI 空/非空目标与 TOTP 覆盖 SSH 目标 | P2 + 本轮设备授权 | **已完成（2026-12-15，AIO-3568J 用户 10；见第 12 节；BASE-11.4 阻塞）** |
| P3 | 跨设备恢复、实际 SSH 连接、指纹核验、两业务设置/会话联合 | P2 + 综合验收设备授权 | 未开始 |
| P4 | 全量 JVM/Flutter/lint、回填证据矩阵与验证记录、独立 check、归档评估 | P2/P3 适用结果 | 未开始 |

P1 顺序：先扩展 review 合同与测试，再实现 approval，最后保持生产不挂载；每一步保持默认拒绝。生产挂载是 P2 设备验收通过后的单独决定。

P2 的设备验收必须与生产挂载隔离：reviewer/approval 只能由独立 fixture Application 或测试钩子注册，生产 `AppSecretsOwner` 保持不挂载；不得为了取得证据在生产包打开 mixed。fixture 需要同时准备非空混合来源与非空目标（含 known_hosts、已保存密码/密钥绑定），并使用合成数据。

## 8. BASE-05、09、10 距离闭环的剩余工作

| BASE／子项 | 剩余工作 | 依赖 |
| --- | --- | --- |
| 05.4 | 导入成功后系统认证并重新登记快捷方式（隔离库设备 E2E） | 设备授权（D5） |
| 05.6／09.6／10.8 | P1 合同已实现（metadata coverage + 有界 approval）；剩余生产挂载与设备 SAF 混合恢复 | 设备授权；生产挂载另行决定 |
| 05.7／09.10 | 真实跨设备恢复 | 综合验收 AC10 |
| 09.7 | 文件级信任审阅已确认并在 UI 明示；逐主机明确不做 | D2 已确认 |
| 09.8 | metadata coverage 已实现并纳入 binding | D3 已确认；设备未验 |
| 09.9 | 有界 `ExactRestoreApproval` 已实现；生产注册仍未挂载 | D4 已确认；P2 后决定 |
| 09.12 | 设备进程内存观测 | 综合验收 AC7 残余 |
| 10.5 | 权限撤销、真实进程死亡、云/其他 provider | 设备/外部 provider |
| 10.7 | 设备非空混合库改口令 | 设备授权 |

P1 后任务继续保持 `in_progress`：P2/P3、平台关卡与综合验收未完成，不归档。本轮不操作设备。

## 9. P0 实际完成与验证（2026-12-14 上一轮）

- 新增本收敛文件与专项矩阵（第 1–8 节）。
- Flutter 恢复审阅展示改为分组、可读的摘要，冲突行解析为类型/路径，明确文件级信任限制；仅在确有来源信任记录时显示该列表。
- 恢复相关拒绝文案补充 `VAULT_SSH_REVIEW_REQUIRED` 与 `VAULT_TRUST_REVIEW`。
- 修正 `SshManifestRestoreReviewer` 中 `Map.of()`/`List.of()` 的 API 28 兼容性问题（项目规范要求使用 `VaultCollections`/`Collections`）。
- `SshRestoreTest` 增加纯 SSH→空目标、生产 reviewer 下纯 TOTP→SSH 目标移除两项编排断言。
- 未改动恢复/信任/覆盖语义，未挂载 reviewer。

### P0 验证记录

| 检查 | 命令 | 结果 |
| --- | --- | --- |
| Flutter 静态检查 | `./hako flutter analyze --no-pub` | 通过，无问题 |
| 公共库／UI 定向 Flutter | `./hako flutter test --no-pub test/secrets_ui_test.dart test/settings_navigation_test.dart test/authenticator_test.dart` | **92 项通过**（与 F0 同量；secrets_ui 53 含更新后的恢复审阅断言） |
| 公共库完整 JVM | `./hako bash -lc 'cd android && ./gradlew :app:testReleaseUnitTest --offline --console=plain'` | 全 Android 单测 **1264 项，0 失败/错误/跳过**；其中公共库十类 **193 项**（SshRestoreTest 由 18 增至 21） |
| 定向 JVM | 同一 Gradle 任务加 `--tests im.majo.ctos.SshRestoreTest --tests im.majo.ctos.SshManifestRestoreReviewerTest` | XML `SshRestoreTest tests=21`、`Reviewer tests=4`，均 0 失败/错误/跳过 |
| Android lint | `./hako bash -lc 'cd android && ./gradlew :app:lintRelease --offline --console=plain'` | 通过，**0 errors / 3 既有 warnings** |

未运行：设备 SAF 混合恢复、真实跨设备恢复、恢复后快捷重登记、API28/29、强生物、真实锁屏/进程死亡、Doze。

## 10. P1 实际完成与验证（2026-12-14 本轮）

产品决定见第 6 节；以下只列实现与证据，不把 JVM/Flutter 当作设备验收。

- **D2／BASE-09.7**：reviewer 继续以文件级 `TRUST` 冲突表达 known_hosts；Flutter 审阅页明确「文件级、不列逐个主机、连接仍核验指纹」，没有新增 known_hosts 解析器或逐主机指纹列表。
- **D3／BASE-09.8**：`SshRestoreReview` 新增 `KEY_BINDING`／`ACCOUNT` coverage kind；`SshManifestRestoreReviewer` 对来源与已认证目标的全部 key binding／account 生成显式行，并对同 ID 变化和目标独有对象生成冲突行。metadata 行只含类型、对象 ID、逻辑路径／目标、身份和域分隔摘要，不包含口令、私钥或种子明文；对条目的引用只绑定 ID／类型／身份，不嵌入低熵秘密摘要。
- **D4／BASE-09.9**：新增有界 `SshRestoreApproval`，只复核 review 未关闭、consent 与 review 的 binding／provider／快照摘要一致及 consent 结构；它不是第二个身份因素，不解析文件、不访问磁盘、不拉起系统 UI。生产 `AppSecretsOwner` 仍未调用 `attachSshRestoreReviewer`。
- **契约与边界**：`AppSecrets.preview` 不再在 reviewer 前笼统拒绝 keyBindings/accounts；完整性由 core 的期望 coverage 相等、重复拒绝、对象绑定核对和 reviewBinding 承担。纯 TOTP legacy 路径不变；来源或目标任一含 SSH 仍要求 validator + reviewer + approval。
- **MR-04／07／09／28／34**：新增 JVM 场景（metadata→空目标、双方 metadata 冲突、metadata 缺行／篡改拒绝、纯 SSH→非空 TOTP 目标），Flutter 增加 metadata 行展示断言。MR-38 的文案限制说明继续由 widget 断言。
- **未做**：没有改变生产挂载状态，没有新增用户开关或测试后门，没有设备操作，没有把 P2/P3 记作通过。

### P1 验证记录

| 检查 | 命令 | 结果 |
| --- | --- | --- |
| Flutter 静态检查 | `./hako flutter analyze --no-pub` | 通过，无问题 |
| 公共库／UI Flutter | `./hako flutter test --no-pub test/secrets_ui_test.dart test/settings_navigation_test.dart test/authenticator_test.dart` | **92 项通过**（secrets_ui 53 含 metadata 行断言） |
| 定向 JVM | `:app:testReleaseUnitTest --tests im.majo.ctos.SshRestoreTest --tests im.majo.ctos.SshManifestRestoreReviewerTest` | `SshRestoreTest 25`、`SshManifestRestoreReviewerTest 5`，0 失败/错误/跳过 |
| 定向 JVM（生命周期） | 加 `--tests im.majo.ctos.VaultManifestLifecycleTest` | 55 项通过，0 失败/错误/跳过 |
| 完整 JVM + lint | `:app:testReleaseUnitTest :app:lintRelease` | 全 Android 单测 **1269 项**，0 失败/错误/跳过；公共库十类 **198 项**（Vault43／Session21／Operation4／Manifest28／ManifestLifecycle25／ExportTransaction26／ExportWriter5／Restore25／Reviewer5／Bundle16）；lint **0 errors / 3 既有 warnings** |

未运行：设备 SAF 混合恢复、真实跨设备恢复、恢复后快捷重登记、API28/29、强生物、真实锁屏/进程死亡、Doze。未进行设备操作，生产 mixed 仍未启用，未归档。

## 11. P2 实际完成与验证（2026-12-14 本轮）

完整设备记录见 [verification.md 的 P2 条目](../../../../../../design/verification.md#20261214-mixed-restore-p2)。本节只记录结论。

- **环境**：`lab-aio` 的 `android-11` AVD（Android 11／API30／x86_64／AOSP userdebug，Emulator 37.3.10.0，KVM，headless）。受测 fixture 主 APK `3f6f942f…`、测试 APK `7e834aae…`，以 `-Ptarget-platform=android-x64 -PctosSecretsUiFixture=true` 构建。设备临时 PIN 仅用于系统身份确认场景。
- **隔离与真实性**：fixture UID 与合成库；生产 `AppSecretsOwner` 未挂载 reviewer。x86_64 不能加载 arm64 OpenSSH，因此 validator 是 shape-only fixture，`SshManifestRestoreReviewer` 和 `SshRestoreApproval` 为真实产品类。AOSP DocumentsUI 的目录行不暴露 accessibility CLICK，故只用 `ActivityMonitor` 替换 picker 启动结果；URI 读取、预览、确认、提交与持久化均为产品代码。
- **通过场景**（最终 APK，各 `OK (1 test)`）：非空目标混合恢复（错误来源口令保持、预览取消保持、确认后完整内容一致、旧目标口令拒绝、恢复后改口令）；空目标恢复；纯 TOTP 来源覆盖 SSH 目标（移除行可见、取消保持、确认后 1 TOTP／0 文件）；导入后快捷重登记（真实系统 PIN，MR-40）。
- **产品缺陷与修复**：import 最终 guard 在 `AtomicFile` 写事务中读取 base，API30 实现会删除 pending `.new`，使恢复提交以 `VAULT_IO` 失败。修复为 `Store.guardRead()`／`VaultStore.guardRead()`（直接读 base，不触碰 `.new`）加 import 使用 `unchangedGuard()`；JVM 回归 `SshRestoreTest.finalGuardReadKeepsPendingAtomicWrite`，变异回退时失败。该缺陷影响所有恢复导入，不只是混合。
- **最终检查**：全 Android JVM **1270 项**通过（公共库十类 199，SshRestore 26），lint 无本轮警告；Flutter 源码未改，不重复 92 项。
- **仍未覆盖**：真实 arm64 原生 SSH validator、真实 picker 交互、强生物／真实锁屏事件、跨设备与实际 SSH 连接（P3／综合验收）、API28/29。生产混合恢复仍未启用，任务保持 `in_progress`。

## 12. P2b arm64 设备补充验收（2026-12-15）

用户授权开发板 `192.168.9.14:5555`（AIO-3568J，Android 11／API30／arm64-v8a／userdebug，serial `2ab664ac1bada31e`）的隔离用户 10（`ctos-test`）执行本任务验收。只使用 fixture 与合成数据：未清除现有用户数据，未修改 user 10 或 user 0 的锁屏凭据，未使用真实账号、真实私钥或真实 SSH 服务，未连接外部服务。fixture 主/测试包只装 user 10；运行结束后两包已卸载，当前用户已切回 user 0。生产 `AppSecretsOwner` 保持不挂载 reviewer。

受测产物：fixture 主 APK SHA-256 `d95abc0ff03d3058e3876fb7b4455c718435abdf686d4af8d86b0b470a4687fc`，测试 APK `2f86a96a1aa1759170ac41f6ed02ad12bff9756b659f9c5e5af580c29b51dc8e`，均以 `-Ptarget-platform=android-arm64 -PctosSecretsUiFixture=true` 构建，v2 签名证书 SHA-256 `8d36c8be418174cb4cda0b897ff3e32b2da6f84032819726e8e5671872df52ef`。源码快照为 HEAD `c900ae8` 加本轮仅测试文件的改动；产品源码未改。

| 场景 | 机制 | 实际结果 |
| --- | --- | --- |
| `mixedRestoreProductionValidatorCoreFlow` + `ctosRealValidator=true` | 真实 `SshPasswordManifestValidator`；完整 password profile（config／known_hosts／saved account）；core `preview`→`importCommit`→内容读回→改口令 | **OK (1 test)，32.6 秒**：错误来源口令保留目标；预览取消保留目标；提交后完整 manifest 与来源一致；旧目标口令拒绝；非空混合库改口令保留 2 文件／1 account，旧口令拒绝 |
| `freshFixtureEndToEndFlow` | 真实系统 DocumentsUI 的导出/导入/同名覆盖/取消/双口令 | **OK (1 test)，131.9 秒**：arm64 真机上的真实 picker 选择、取消与返回 |
| `mixedRestoreEmptyTargetFlow` | fixture reviewer/approval 为真实类，validator 为 shape-only | **OK (1 test)，24.6 秒** |
| `mixedRestoreNonEmptyTargetFlow` | 同上 | **OK (1 test)，81.7 秒**：审阅分组、metadata、文件级信任说明、错误口令/取消保持、提交、旧目标口令拒绝、改口令 |
| `mixedRestoreTotpOverSshTargetFlow` | 同上 | **OK (1 test)，39.0 秒**：目标 SSH 移除行与文件级信任说明可见，取消保持，确认后目标只剩 TOTP |

边界：

- **arm64 validator 结论只来自第一项**。其余混合 UI 项的 validator 是 shape-only，只证明 UI／编排／真实 reviewer 与 approval，不能替代原生 validator 结论。
- **真实 DocumentsUI 结论只来自第二项**。混合恢复的 picker 启动结果仍由 `ActivityMonitor` 注入，不记为真实 picker 交互。
- **BASE-11.4／MR-40 在 arm64 未完成**：隔离用户 10 没有锁屏凭据（`cmd lock_settings verify --user 10` 以空凭据成功）；设置或修改测试用户的锁屏凭据不在本轮授权内，按“无法建立安全隔离条件”记录阻塞。改口令本身（非空混合库）已通过。
- 长预览期间在该 ROM 上观察到一次无障碍 CLICK 被延迟重放，产生第二个导入表单；一次性 fixture import provider 因此拒绝第二次读取。这是测试驱动/平台现象，未在本轮定位根因，也不影响真实 picker 流程和核心恢复流程。未据此修改产品代码。

## 13. P2 收尾与生产挂载决策（2026-12-15）

本节只收敛已有证据与剩余项，不重新展开 BASE 全面审计，不启用生产混合恢复。设备范围为本轮授权的 API30 专用模拟器（`android-11`，合成 PIN `1234`，已登记虚拟指纹）；未修改任何真实用户或开发板锁屏凭据。

### 13.1 本轮实际执行

| 检查 | 命令/场景 | 结果 |
| --- | --- | --- |
| 公共库完整 JVM | `:app:testReleaseUnitTest --offline` | **1270 项，0 失败/错误/跳过**；公共库十类 **199**（SshRestore 26、Reviewer 5、Vault 43），覆盖 `finalGuardReadKeepsPendingAtomicWrite` |
| 改口令后快捷重登记（合同层） | 新增 `VaultTest.rekeyClearsQuickAndAllowsFreshReenrollment` | **通过**（VaultTest 44）：改口令清除旧 wrapper、锁定会话；新口令解锁后可 `setQuick` 写入新 wrapper，且不复用旧字节 |
| 设备快捷重登记（API30 模拟器） | `freshFixtureManualSecureQuickAuthenticationFlow` 与 `freshFixtureSecureQuickRekeyFlow` | **未完成**：虚拟指纹认证被系统接受，但随后 `keymaster_worker: getAuthToken failed: -3`，wrapper 未持久化。三次重试与一次模拟器重启后仍复现；BiometricPrompt 期间 `uiautomator` 取不到节点，PIN 回退无法自动驱动 |

MR-40 的既有结论不因本轮环境失败而降级：2026-12-14 API30 模拟器曾以真实系统 PIN 完成“恢复后快捷重登记”，2026-12-15 平台验收也记录过 API30 手动快捷流程通过（26.431 秒）。本轮只说明当前模拟器状态下无法取得“改口令后重登记”的新证据。为取得干净环境，本轮只卸载了模拟器上遗留的 ctOS 生产/测试安装包（测试设备，不涉及用户数据）；未清除任何用户数据或锁屏凭据。

### 13.2 BASE-11.4 与 12.5

- **11.4 未闭环，类 2 保持**：JVM 已证明改口令后旧 wrapper 清除且新登记合同可接受；设备上“改口令→系统认证→重登记”受上述 Keymaster 环境问题阻塞，未取得通过证据。
- **12.5 未整体闭环，类 2 保持但范围收窄**：并发 `BUSY`、活动请求取消、快捷关闭并发、迟到回调（`c5ceecb` 修复）、改口令换代清 wrapper 与重登记合同均有证据；仍缺设备上的“重登记换版/库换代”完整行为。
- 这两项都不构成恢复核心的新产品缺陷；不把环境 Keymaster 失败写成产品失败，也不把它写成通过。

### 13.3 生产挂载决策表

分类：**A** 挂载前必须完成；**B** 挂载后的候选版本回归；**C** 父任务综合验收承接；**D** 真实硬件兼容性限制；**E** 已有充分证据，无需重复。

| 项 | 分类 | 当前证据／理由 | 下一步 |
| --- | --- | --- | --- |
| 生产 `AppSecretsOwner` 注册 reviewer／approval 与 provider 版本 | **A** | 唯一明确的实现缺口：生产代码没有 `attachSshRestoreReviewer`，mixed 保持 fail-closed | 在候选构建中挂载并只运行验收，不发布 |
| 候选构建中的混合恢复真实 DocumentsUI | **B** | 混合流程 picker 仍为注入；独立纯 TOTP 流程在 arm64 真机通过（131.9 秒） | 挂载候选包后跑一次真实 picker 混合恢复 |
| 恢复后快捷重登记（MR-40） | **E** | D-EMU API30 模拟器真实系统 PIN 已通过；D-QA 板级快捷认证有基线 | 不重复；arm64 缺锁屏凭据不降级 |
| 改口令后快捷重登记（11.4） | **B** | JVM 合同通过；API30 模拟器当前 Keymaster `-3`，无法完成 | 使用 Keymaster 正常的模拟器或已授权安全锁屏设备 |
| 重登记换版／库换代设备行为（12.5） | **B** | 并发/取消/迟到/JVM 换代已有；设备换版重登记同上阻塞 | 与 11.4 同一次设备回归 |
| API28/29 恢复与 Keystore 分支 | **B/D** | 仅有 API30 恢复证据；API28/29 平台测试是另一层 | 取得 API28/29 设备授权后跑恢复 |
| 强生物与硬件 Keystore | **D** | 模拟器虚拟指纹/软件 Keystore 不代表硬件安全强度 | 综合验收或明确记录限制 |
| 进程死亡、Doze、权限撤销中的恢复 | **B** | `10.5` 未执行；`08.3` 已有 API30 `am kill` 会话锁定证据，但非恢复中 | 候选版本设备回归 |
| 跨设备恢复、恢复后实际连接、两业务设置/会话 | **C** | 05.7／09.5／09.10／15.5 明确由 [综合验收](../../12-07-ssh-terminal-final-acceptance/prd.md) AC10 承接 | P3／综合验收 |
| 文件级 trust 审阅表达力与 approval 边界 | **E** | D2 已确认文件级并明示粒度；D4 已确认 approval 只做有界复核 | 不重复 |
| 恢复核心、失败保持、AtomicFile guard | **E** | SshRestore 26／Reviewer 5 JVM；D-EMU、D-ARM64 设备；`c802c32` 修复及回归 | 不重复 |

### 13.4 Go／No-Go

- **候选构建挂载：Go。** 恢复核心已有 JVM、API30 模拟器、arm64 真实 validator 与真实 DocumentsUI 分层证据；继续不挂载只会让“生产路径验收”停留在循环依赖。挂载只进入候选构建，不进入发布，也不新增用户开关。
- **生产发布启用：No-Go。** 至少还需候选构建的真实 picker 混合恢复、11.4／12.5 的设备重登记回归、API28/29 恢复，以及综合验收的跨设备/实际连接。强生物与硬件 Keystore 属硬件限制，需按 D 类记录。
- 理由不是“尚未挂载所以不能决定”；本轮明确决定先挂载到候选构建以取得 B 类证据，发布门槛另行判断。

## 14. 2026-12-15 候选接入与回归（P2c）

本节记录用户结束 P2 隔离验收后，进入“混合恢复生产候选版本接入及回归”阶段的结果。D1–D4 的产品语义不变；不新增用户实验开关；不授权正式发布、分发或面向真实用户启用。

### 14.1 候选边界

- 构建属性 `ctosMixedRestoreCandidate=true` 才生成 `BuildConfig.MIXED_RESTORE_CANDIDATE=true`；省略时为 `false`。
- `AppSecretsOwner.configure()` 在候选构建注册 `ctos-ssh` v1 的 `SshManifestRestoreReviewer` 与 `SshRestoreApproval`；普通构建只注册生产 `SshPasswordManifestValidator`。
- 这是构建输入而不是用户设置：没有设置页、实验开关或运行时后门。普通发布构建、`./hako current` 与 `dist/` 路径不传该属性，混合导入继续 fail-closed。
- 候选挂载不改变审阅、覆盖确认、管理认证、失败保持或未支持内容拒绝的合同；同一 `SshRestoreApproval` 仍只做有界元数据复核。

### 14.2 产物身份

| 层 | 产物 | SHA-256 |
| --- | --- | --- |
| 正式形态 arm64，普通构建（未发布） | `ctos-normal-release-arm64.apk` | `5088379723531e1460c3d287541aa354c5b8a98fac7fe39253800793e8489e55` |
| 正式形态 arm64，候选构建（未发布） | `ctos-candidate-arm64.apk` | `021f878eeef9f4e60a1e901240735ddb590a1d8a235e44ab0e71e8aa0c614dbb` |
| x86_64 fixture，候选 | 主／测试 | `64583e84c26869ac9cc1bebddb888a324a9cd0c1de32c3a59d4c6d52691b1232`／`5fa4225a3c420d6c4752b013b9403a4157d6b58fe60250eab42d97766936b8cc` |
| x86_64 fixture，普通 | 主／测试 | `a2b65e2a316342dce2c1c0667c336f7b5d42cb255fbe4018e25c31ef157ff4b0`／`e2ffb0c1e5cfa2c2bef51522aacdfd6b128a1f89cea23f2c51abe7e0b87b5781` |

arm64 两包只构建并记录身份；本轮无 arm64 设备授权，未安装、未运行。x86_64 包是 ABI 测试构建，不扩大产品 ABI。

### 14.3 实际回归

| 场景 | 构建 | 结果 |
| --- | --- | --- |
| `MixedRestoreOwnerTest`：真实 owner，无 reviewer／validator 覆盖，混合 preview→commit→内容→旧口令拒绝 | API30 候选 fixture | **OK (1 test)** |
| 同上，混合 preview 必须被拒绝且目标不变 | API30 普通 fixture | **OK (1 test)**，`VAULT_SSH_REVIEW_REQUIRED` |
| `mixedRestoreProductionOwnerFlow`：真实 Flutter 入口、审阅、取消保持、覆盖确认、提交、锁定 | API30 候选 fixture | **OK (1 test)** |
| `mixedRestoreRealPickerBackFlow`：真实 DocumentsUI 打开后 BACK 返回 | API30 候选 fixture | **OK (1 test)** |
| `mixedRestoreRealPickerSelectFlow`：真实 DocumentsUI 选择文件、审阅、提交、读回 | API30 候选 fixture | **OK (1 test)** |
| `MixedRestoreOwnerTest` | API28 候选 fixture | 首跑 `VAULT_CHANGED`；修复后 **OK (1 test)** |

API29 实例由另一会话占用，本轮未触碰，API29 恢复未实测。

### 14.4 API28／29 guard 兼容缺陷

API28 首跑在 import 最终 guard 失败。Android 9／10 的 `AtomicFile.startWrite()` 直接把新代次写入 base，并把旧代次保留在 `.bak`；Android 11+ 写入 `.new`，base 保持已提交代次。原 `VaultStore.guardRead()` 只读 base，在 API28／29 会读到未完成写入。

修复：`VaultStore.readableGuardFile()` 在 `.bak` 存在时返回 `.bak`，否则返回 base；永远不读 pending `.new`。新增 JVM `VaultStoreGuardTest` 固定三种状态。API28 设备重跑通过，API30 复跑通过；API29 使用同一旧框架实现但未实测。

### 14.5 MR 矩阵增量

不改变第 4 节原状态码，只追加候选证据：

- MR-03／08：真实 DocumentsUI 选择纯混合来源到空目标（MR-03）；候选 owner 的非空目标恢复（MR-08）。
- MR-13／37／39：候选 owner 流中的预览取消保持、确认绑定、提交后锁定和旧目标口令拒绝。
- MR-22／23：普通构建缺 reviewer 时混合 preview 仍被拒绝；候选构建同一路径可用。
- MR-28／34：生产 owner 的 ACCOUNT／credential coverage 行可见并完成提交。
- MR-30／31：候选 owner 流显示来源与现有库分组。
- MR-40：结论不变（D-EMU／API30 手动证据保留）。
- MR-41–43：仍为综合验收承接。

### 14.6 BASE-11.4／12.5

`freshFixtureSecureQuickRekeyFlow -e ctosSecureQuickRekey true -e ctosEmulatorPin 1234` 未通过：快捷 wrapper 观察到已持久化且会话解锁，但 Flutter 回执未出现、页面仍在开启表单，后续快捷解锁／改口令／再登记未完成。不把该状态写成通过；11.4 保持 2，12.5 保持 2。设备换版重登记仍需 Keymaster 正常的环境或已授权安全锁屏设备。

### 14.7 结论与 P3

- 候选挂载已实现并回归：普通构建边界未被打开，候选路径由真实 owner 驱动。
- 正式发布仍为 **No-Go**：arm64 候选包未运行，11.4／12.5 设备重登记未完成，API29 未实测，恢复中进程死亡／Doze、跨设备与实际连接仍未验。
- 尚不具备进入 P3 的条件。P3 是跨设备恢复、实际 SSH 连接与两业务联合，仍需要综合验收设备授权；本轮未启动 P3。

## 15. 2026-12-15 第四轮：arm64 候选回归、11.4／12.5 闭环与恢复中断

### 15.1 快捷重登记“未完成”的根因更正

第 14.6 节记录的是“未通过”，本轮完成定位：

- 测试在“创建→快捷登记”和“改口令→快捷再登记”后等待 `本设备快捷解锁已开启。`。快捷表单由 `offerSecretQuickUnlock` 嵌套在 create／changePassword 流程中；表单返回后设置页显示的是父操作回执（`秘密库已创建。`／`主口令已更换，旧备份仍使用旧口令。`），enableQuick 自己的回执不会出现。
- 辅助方法以 `wrapper != null && session.unlocked()` 判定完成。创建后会话本来就已解锁，该条件既不证明 wrapper 是本次写入，也会在改口令后错误要求会话保持解锁（改口令按设计使旧会话失效）。
- 失败时的可见文本为设置页，开启表单已返回；没有产品挂起、丢失异步回调或平台限制的证据。
- 只改测试：等待父回执、要求 wrapper 与改口令前不同、会话状态留给后续快捷解锁步骤断言。断言没有放宽。

API29 结果：`freshFixtureSecureQuickRekeyFlow` **OK (1 test)** 19.208 秒，4 次真实系统锁屏 PIN（首次登记、首次快捷解锁、改口令后再登记、新 wrapper 快捷解锁）。BASE-11.4／12.5 由此转充分；API30 虚拟指纹路径的 Keymaster `getAuthToken -3` 仍作为 12.6 的平台环境限制记录。

### 15.2 arm64 候选回归（AIO-3568J／API30／arm64，隔离用户 10）

候选 fixture 主 `e7403485…`／测试 `41f6cc9b…`，当前源码（产品源码未改）：

| 场景 | 结果 | 时间 |
| --- | --- | ---: |
| `MixedRestoreOwnerTest`（真实 owner／validator／reviewer／approval） | OK | 13.473 秒 |
| `mixedRestoreProductionOwnerFlow`（真实 Flutter 入口、取消保持、覆盖确认、提交、锁定） | OK | 42.020 秒 |
| `mixedRestoreRealPickerBackFlow`（真实 DocumentsUI BACK） | OK | 5.855 秒 |
| `mixedRestoreRealPickerSelectFlow`（真实 DocumentsUI 选择、审阅、提交、读回） | OK | 19.240 秒 |
| `mixedRestoreEmptyTargetFlow`（shape-only） | OK | 24.358 秒 |
| `mixedRestoreNonEmptyTargetFlow`（shape-only） | OK | 83.008 秒 |
| `mixedRestoreTotpOverSshTargetFlow`（shape-only） | OK | 39.116 秒 |
| `mixedRestoreProductionValidatorCoreFlow -e ctosRealValidator true` | OK | 32.631 秒 |

- arm64 普通 fixture：`MixedRestoreOwnerTest` OK，混合 preview 被 `VAULT_SSH_REVIEW_REQUIRED` 拒绝。
- 三个 UI 流程加 `ctosRealValidator=true` 时被拒绝（`操作未完成，请重试。`），因为合成 manifest 面向 fixture validator、不满足生产 SSH 语义；真实 validator 由 core 与 owner 流程覆盖，属证据分层而非产品失败。
- 本板 DocumentsUI 不暴露 AOSP `item_root` 链；测试改为点击包含精确 UUID 标题的最近可点击祖先（到达 `dir_list` 后），仍只操作本轮自有文件。

### 15.3 API29 恢复与中断

- 候选 fixture：`MixedRestoreOwnerTest` OK 2.023 秒；`mixedRestoreProductionOwnerFlow` OK 24.773 秒。API29 与 API28 同为旧 `AtomicFile` 语义，`48bdb3d` 的 `.bak` guard 在 API29 实测通过。
- 普通构建：`VaultStoreTest` OK (4 tests)、`VaultExportJournalTest` OK (9 tests)。
- 中断源读取：在 fixture provider 开始读取后截断 900 KiB 流，UI 给出有界错误，目标密文与快捷材料逐字节保持，会话可用；OK 8.264 秒。
- 进程死亡：`importCommit` 前绑定 preview，进程内 watchdog 在约 200 ms 后杀死进程；重启验证只恢复完整旧代次且旧口令可认证，没有半库或混合代次。

### 15.4 MR 矩阵增量

不改变第 4 节原状态码，只追加第四轮证据：

- MR-03／08／13／28／30／31／34／37／39：arm64 候选 fixture 的真实 owner、真实 DocumentsUI 选择、空／非空目标、审阅分组、确认绑定、提交后锁定与旧口令拒绝。
- MR-22／23：arm64 普通 fixture 仍拒绝混合 preview。
- MR-40：结论不变（D-EMU／API30 手动证据保留）；BASE-11.4 的“改口令后重登记”是不同场景，已在 API29 通过。

### 15.5 结论

- 本轮未发现新的产品实现缺口；11.4／12.5 的“未完成”是测试驱动问题。
- 正式发布仍 **No-Go**：强生物与硬件 Keystore、目标板真实锁屏／Doze、真实 SAF 授权撤销与云 provider、跨设备与实际连接（P3／综合验收）以及发布启用决定仍未完成。
- 仍不具备启动 P3 的条件；P3 需要综合验收设备授权，本轮未启动。
