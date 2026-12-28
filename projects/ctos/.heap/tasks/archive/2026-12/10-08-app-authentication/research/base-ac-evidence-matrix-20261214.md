# BASE-01–15 结项审计证据矩阵（2026-12-14）

本文件是 [10-08-app-authentication](../prd.md) 的结项审计产物，不新建任务、不改变产品语义、不宣布任何未执行验证通过。合同来源为 [PRD BASE-01–15](../prd.md)、[公共权威契约](../../../../../../design/app-authentication.md)、[宿主规范](../../../../../spec/backend/app-secrets.md)、[SSH 父任务 AC9/AC10](../../10-08-ssh-terminal/prd.md) 与 [综合验收范围](../../12-07-ssh-terminal-final-acceptance/prd.md)。

2026-12-14 第二轮（P0）只处理 BASE-05／09／10 的混合恢复缺口，结论与 43 行专项验收矩阵见 [mixed-restore-product-convergence-20261214](mixed-restore-product-convergence-20261214.md)。该轮公共库 JVM 为 **193**（SshRestoreTest 21），Flutter 仍为 **92**；D1–D4 当时仍待用户确认，生产 mixed 仍 fail-closed。本文件第 1–4 节的 J0／F0 仍是对应审计轮次的快照，不用第二轮的 193 改写。

2026-12-14 P1：用户已确认 D1–D5（产品语义），metadata coverage 与有界 approval 已实现；生产 reviewer 仍未挂载，设备 SAF 混合恢复留 P2。相关行与第 4／5 节已更新；J0／F0 历史快照保留。

2026-12-14 P2：在 `lab-aio` API30 x86_64 AOSP 模拟器的隔离 fixture 完成混合恢复设备验收，并修复 import 最终 guard 在 AtomicFile 写事务中读库导致 `VAULT_IO` 的宿主缺陷。05.4、10.7 转为充分；05.6／09.6／10.8 的设备部分已取得隔离证据，生产挂载仍未决定。详见 [verification](../../../../../../design/verification.md#20261214-mixed-restore-p2) 与[混合恢复收敛](mixed-restore-product-convergence-20261214.md)第 11 节。

2026-12-15 平台补齐：API30 实例空闲，实际执行生命周期／平台套件 13 项、TOTP UI 流程、带真实 `BiometricPrompt` 的手动快捷认证（虚拟指纹）与真实进程死亡场景。03.6、08.3、08.6 转为充分；03.4、12.5 的剩余分支收窄。随后用户确认 BASE-03.7 方案 B（活动期 `BUSY`、终态后 `PARAMETERS`、至多一次终态、无去重缓存），03.7 转为充分；API34 补充前台延迟执行、错误映射与窗口转场矩阵后 03.4 转为充分。模拟器软件 Keystore／虚拟指纹不代替强生物与硬件安全能力。详见[平台验收 20261215](platform-compat-lifecycle-acceptance-20261215.md)。

2026-12-15 P2b（arm64 补充）：在 AIO-3568J／API30／arm64 的隔离用户 10 上，以真实 `SshPasswordManifestValidator` 完成核心混合恢复（预览、错误口令/取消保持、提交、内容读回、旧目标口令拒绝、改口令），并完成真实 DocumentsUI 端到端与混合恢复 UI 空/非空目标、TOTP 覆盖 SSH 目标（UI validator 仍为 shape-only）。BASE-11.4 的快捷重登记因测试用户无锁屏凭据阻塞。详见 [verification P2b](../../../../../../design/verification.md#20261215-mixed-restore-arm64)。

2026-12-15 第四轮（arm64 候选回归与重登记闭环）：开发板隔离用户 10 上以当前源码 arm64 候选 fixture 完成真实 owner／validator／reviewer／approval、真实 Flutter 入口、真实 DocumentsUI 返回与选择、空／非空／TOTP 覆盖 SSH 目标及真实 validator 核心恢复（含改口令），8 项全部 OK；普通 arm64 fixture 仍拒绝混合 preview。API29 完成候选 owner／UI 恢复、`VaultStoreTest` 4 项与 `VaultExportJournalTest` 9 项、中断源读取保持、进程死亡后完整旧代次恢复。快捷重登记早先“未完成”定位为测试驱动的错误预期（等待父流程回执、误设会话保持解锁），API29 完整改口令→再登记→快捷解锁通过，11.4／12.5 转充分。统计 **68／10／0／10／0／0**；强生物／硬件 Keystore、正式发布启用与跨设备仍开放。详见 [verification](../../../../../../design/verification.md#20261215-app-auth-arm64-rekey-interruption)。

2026-12-15 P2c（候选接入）：用户结束 P2 隔离验收并授权候选接入，但未授权正式发布。`AppSecretsOwner` 只在 `ctosMixedRestoreCandidate=true` 的构建中注册 `ctos-ssh` v1 的 reviewer／approval；普通发布构建恒不挂载。API30 候选 fixture 以真实 owner 完成混合恢复、真实 DocumentsUI 返回与选择；普通构建同一 preview 仍被拒绝。API28 首跑发现 `guardRead()` 未适配旧 `AtomicFile`（base 为在写代次、`.bak` 为已提交代次）并修复。05.6、09.6、09.9、10.8 由实现缺口转为缺验证（发布启用、arm64 运行、跨设备等）；11.4／12.5 的设备重登记尝试仍未通过。详见 [verification P2c](../../../../../../design/verification.md#20261215-mixed-restore-candidate)。

2026-12-15 第五轮（独立结项前审核，无设备操作）：逐项复核 10 个缺验证与 10 个综合承接子项，并按原始合同而非上一轮文字结论重分类。

- **14.5 纠正为充分**：2026-12-14 平台验收已在 API28／29／34 实际点击真实 Flutter“复制验证码”并读回 `ClipData`（label `ctOS code`、`IS_SENSITIVE`、当前 RFC 码），2026-12-15 API30 TOTP 流程同样执行；该平台记录当时已把 14.5 记为 2→1，但其“不改写矩阵全局统计”的说明使本行未更新，2026-12-15 平台记录随后按 1／1 继续引用。已归档 Authenticator 的“未验证”只属于该任务当时的快照。
- **05.6／09.6／10.8 的候选能力已完成**：真实 `AppSecretsOwner`、真实 validator／reviewer／approval、真实 DocumentsUI 返回与选择、API28／29／30 与 arm64 开发板混合恢复、改口令、中断源读取保持及提交窗口进程死亡恢复均已记录。普通构建的正式启用是**同一个发布决定**，只在 09.9 计一次；跨设备与实际连接分别归 05.7／09.10／09.5。
- **06.4／10.5 的原合同部分已覆盖**：BASE-06 的本次 SAF 授权／无持久 grant／无广泛权限在 API30 目标 ROM 实测，API28／29／34 有真实 picker 抽样；BASE-10 的进程死亡、读取截断保持、事务恢复、真实 provider 与 DocumentsUI 行为已分列。其他厂商 ROM、云 provider、权限撤销、任意其他 provider 属于合同外兼容性扩展（E），不是归档门槛，也不单列为验收行。
- **01.4／03.5／12.6 仍缺验证**：只缺强生物真机（以及可选的 API28／29 物理设备）；API30 开发板提供真实 Keystore 但没有生物 feature，模拟器虚拟指纹不能外推。
- 修正后统计：**74 充分／4 缺验证／0 实现缺口／10 综合承接／0 扩展／0 待决**（缺验证为 01.4、03.5、09.9 的发布启用、12.6）。

## 1. 基线与快照

| 代号 | 快照 | 说明 |
| --- | --- | --- |
| **J0** | 当前源码，测试运行于 HEAD `b427e17` 工作树（2026-12-14）；随后仓库前进到 `5340b11`，只含 SSH 转发、任务归档与 bsp 文档改动，公共库源码未变 | 公共库 10 个 JVM 类 **190 项，0 失败/错误/跳过**：VaultTest 43、VaultSessionTest 21、VaultOperationTest 4、VaultManifestTest 28、VaultManifestLifecycleTest 25、VaultExportTransactionTest 26、VaultExportWriterTest 5、SshRestoreTest 18、SshManifestRestoreReviewerTest 4、SshBundleTest 16。日志 `/tmp/opencode/ctos-appauth-jvm-20261214.log`，XML `build/app/test-results/testReleaseUnitTest/`。 |
| **J1／F1** | 当前源码，2026-12-14 P1 实跑 | 公共库十类 **198 JVM**（Restore 25、Reviewer 5，其余不变），全 Android 单测 **1269**，0 失败/错误/跳过；Flutter 三份 **92** 通过；lint 0 errors/3 既有 warnings。详见 [混合恢复收敛](mixed-restore-product-convergence-20261214.md)第 10 节。 |
| **F0** | 当前源码，本轮实跑 | `secrets_ui_test.dart`、`settings_navigation_test.dart`、`authenticator_test.dart` 共 **92 项通过**。日志 `/tmp/opencode/ctos-appauth-flutter-20261214.log`。 |
| **D-QA** | 设备 AIO-3568J／API30 安全锁屏，主包 `71d00e7c…`（2026-10-12） | 真实快捷认证 1 项 95.811 秒 E2E。`AppAuthentication.java` 当前 SHA-256 仍为 `337c3fde…`，与当轮冻结值一致；诊断测试 `53c1e050…` 也一致。 |
| **D-UI** | 设备 API30，独立 UID fixture 主 `f3582423…`／测试 `83e6302e…`（2026-10-10） | 空库完整 Flutter/Main/Bridge/真实 SAF UI E2E 1 项 235.79 秒。对应当时的 AppSecrets 快照。 |
| **D-BR** | 设备 API30，主包 `ca85ec00…`（2026-10-10） | Bridge／Store／prefs／Journal 生命周期 6 项 53.408 秒。 |
| **D-AUTH** | 设备 API30，主包 `3bc762d9…`（2026-10-13） | Authenticator TOTP 真实 UI／原生集成验收，已归档。 |
| **D-CFG** | 设备 AIO-3568J 用户 10，APK `879f20ad…`（2026-12-14） | SSH 配置导入设备矩阵；用于 BASE-06/09 的 SAF 与密文落盘边界。 |
| **D-EMU** | `lab-aio` Android 11／API30／x86_64 AOSP userdebug 模拟器，fixture 主 `3f6f942f…`／测试 `7e834aae…`（2026-12-14） | 隔离 fixture 的混合恢复 P2：空/非空目标、TOTP 覆盖 SSH 目标、取消/错误口令保持、恢复后快捷重登记（系统 PIN）、非空混合库改口令。见 [verification](../../../../../../design/verification.md#20261214-mixed-restore-p2)。 |
| **D-EMU-AUTH** | 同一 `lab-aio` API30 模拟器（2026-12-15），合成 PIN 与登记虚拟指纹；x86_64 测试构建 | 生命周期／平台 13 项、TOTP UI 流程、真实 `BiometricPrompt` 快捷认证开启／解锁、`am kill` 进程死亡后锁定与设置恢复。虚拟硬件，不代表强生物或硬件 Keystore。见[平台验收 20261215](platform-compat-lifecycle-acceptance-20261215.md)。 |
| **D-ARM64** | AIO-3568J／API30／arm64-v8a 开发板，隔离用户 10，fixture 主 `d95abc0f…`／测试 `2f86a96a…`（2026-12-15） | 真实生产 validator 的核心混合恢复（preview/commit/读回/改口令）、真实 DocumentsUI 端到端（纯 TOTP 空库）、混合恢复 UI 空/非空目标与 TOTP 覆盖 SSH 目标（shape-only validator）。见 [verification](../../../../../../design/verification.md#20261215-mixed-restore-arm64)。 |
| **D-CAND** | `lab-aio` API30／API28 模拟器；x86 fixture 候选主 `64583e84…`／测试 `5fa4225a…`，普通主 `a2b65e2a…`／测试 `e2ffb0c1…`（2026-12-15） | 真实 `AppSecretsOwner` 候选路径：混合 preview/commit/内容/旧口令拒绝；真实 DocumentsUI BACK 与文件选择；普通构建同一 preview 拒绝；API28 旧 `AtomicFile` guard 兼容。arm64 普通 `50883797…`／候选 `021f878e…` 只构建未运行。见 [verification](../../../../../../design/verification.md#20261215-mixed-restore-candidate)。 |
| **D-ARM64-CAND** | AIO-3568J／API30／arm64 开发板，隔离用户 10；候选 fixture 主 `e7403485…`／测试 `41f6cc9b…`（2026-12-15） | 真实 owner／validator／reviewer／approval、生产 Flutter 入口、真实 DocumentsUI BACK／选择、空／非空／TOTP 覆盖 SSH 目标、真实 validator 核心改口令，8 项 `OK (1 test)`。见 [verification 第四轮](../../../../../../design/verification.md#20261215-app-auth-arm64-rekey-interruption)。 |
| **D-API29** | `lab-aio` Android 10／API29／x86_64 AOSP，合成 PIN `1234`；普通 fixture 主 `b0b05f96…`／测试 `1b991f09…`，候选主 `0df107f9…`／测试 `41f6cc9b…`（2026-12-15） | 快捷重登记／再解锁、候选 owner 与生产 UI 恢复、`VaultStoreTest`／`VaultExportJournalTest`、中断源读取保持、进程死亡后完整旧代次恢复。见 [verification 第四轮](../../../../../../design/verification.md#20261215-app-auth-arm64-rekey-interruption)。 |
| **H** | 2026-10-10/11/12 的宿主 JVM／lint 记录 | 多数已被 J0 重新覆盖；设备结果不被 JVM 替代。 |
| **R** | 本任务 `research/` | [base-acceptance-boundary](base-acceptance-boundary.md)、[production-ssh-restore-integration](production-ssh-restore-integration-20261210.md)、[ssh-memory-results](ssh-memory-results.md)、[export-transaction-plan](export-transaction-plan.md)、[device-config-b-validation](device-config-b-validation.md)、[flutter-ui-config-b](flutter-ui-config-b.md)、[bridge-lifecycle-config-b](bridge-lifecycle-config-b.md)。 |

设备证据按记录中的 APK／源码快照解释。J0 在 AppSecrets 后续改动（最后 2026-11-30 `3dd21c8`）之后重新覆盖当前源码，但**不能**替代设备结果；反之，旧设备 APK 也不自动代表当前源码。

## 2. 分类图例

- **1 充分**：该层（JVM／合同／已列明的设备快照）已实现且有足够可审核证据。
- **2 缺验证**：已实现，但合同要求的验证尚未执行或证据不足。
- **3 实现缺口**：产品路径本身尚未完成。
- **4 综合承接**：跨业务／设备联合结果已明确由 SSH 父任务或综合验收汇总。
- **5 扩展**：原始合同之外的要求（当前无确认项）。
- **6 待决**：需要用户决定的产品语义或兼容性。

分类针对“子项行”，不是整个 BASE；同一 BASE 可拆成多类。**不**从 PRD checkbox 推断进度。

## 3. 逐项矩阵

### BASE-01 统一初始化、主口令、便携库、快捷与导出

> 原始合同：统一首次设置/导入、主口令派生、认证加密文件、内存库会话、设备快捷开启/关闭、加密导出/确认覆盖；主口令与明文不落盘，源口令可在新设备恢复，不依赖原设备 Keystore。

| 子项 | 类 | 实现与证据 | 快照／边界 | 最小剩余工作 |
| --- | --- | --- | --- | --- |
| 01.1 初始化/导入/KDF/AEAD/内存会话/导出与覆盖确认 | 1 | J0 VaultTest 覆盖 Argon2id RFC 向量、AES-GCM NIST 向量、头/密文篡改、错误口令；D-UI 空库真实 UI/SAF 全流程（创建、取消、手动锁、错/对口径、改口令、新导出、同名取消、明确覆盖、双口令导入） | D-UI 是 2026-10-10 AppSecrets 快照；J0 覆盖当前合同 | 无独立代码工作；平台变体见 01.4 |
| 01.2 设备快捷开启/关闭与主口令回退 | 1 | D-QA：真实登记包装、锁定后快捷解锁、关闭取消/错口令保护、正确关闭锁定并清 alias、主口令回退 | API30 系统凭证分支；源码 `337c3fde…` 未变 | 无；API28/29、生物见 01.4 |
| 01.3 明文与主口令不落盘 | 1 | 设备私有目录只有 `app-secrets.bin` 加密信封（D-CFG C6 临时 root 观测）；J0 密钥/明文擦除与 loan 合同 | 同 UID/Root 或进程被攻破不保证隔离；设备堆观察未做 | 无独立代码工作；设备内存观测归综合验收 |
| 01.4 API28/29 与强生物／真实 Keystore 分支 | 2 | API28／29 模拟器实际执行 `ConfirmDeviceCredentialIntent` 快捷开启／解锁／关闭（真实框架、软件 Keystore）；API30 AIO-3568J 安全锁屏真实 Keystore 快捷流程 95.811 秒；API30／34 `BiometricPrompt`＋虚拟指纹；强生物与硬件支持的 Keystore 仍未在真机验证 | API28／29／30／34；API30 板卡为真实 Keystore，其余为模拟器软件 Keystore／虚拟指纹 | 取得强生物真机（必要时一台 API28／29 物理设备）执行同一 E2E；不得用 mock／模拟器替代“真实 Keystore”。最小清单见[平台验收 20261215](platform-compat-lifecycle-acceptance-20261215.md)第 13.6 节 |
| 01.5 真实第二台设备的源口令恢复 | 4 | J0 独立安装实例恢复；D-UI 同设备不同安装环境导入 | 真实跨设备联合归 [综合验收 AC10](../../12-07-ssh-terminal-final-acceptance/prd.md) | 综合验收按受测 APK 执行并回填 |

### BASE-02 类型化条目与受限 adapter

> 原始合同：保存类型化/分命名空间的 TOTP 种子和用户主动保存的 SSH 密码/私钥口令；adapter 逐次绑定用途/条目/目标；不提供任意秘密枚举或向 Flutter 返回数据密钥。

| 子项 | 类 | 实现与证据 | 快照／边界 | 最小剩余工作 |
| --- | --- | --- | --- | --- |
| 02.1 类型化命名空间与 adapter 绑定 | 1 | J0 VaultManifestTest、VaultManifestLifecycleTest；TotpReadValidationTest/TotpMutationValidationTest、SshSecretReadValidationTest、SshSavedPasswordTest；D-AUTH 实际 TOTP 列表/预览/重命名/删除 | 设备为业务快照；当前合同由 J0 覆盖 | 无 |
| 02.2 无任意秘密枚举、不向 Flutter 返回数据密钥 | 1 | 源码投影为条目标签/代码/opaque token；`SshRestoreTest.publicProjectionNeverExposesCredentialDigestAndTokensCannotReplay` | 同 UID 不是 OS 沙箱边界 | 无 |
| 02.3 两个业务 adapter 的真实业务流 | 4 | TOTP 已归档；SSH 由 SSH 子任务负责 | 父 AC9 | 综合验收汇总 |

### BASE-03 独立系统认证接口

> 原始合同：统一可用性、用途/目标/请求绑定、并发、取消、生命周期及错误；认证绑定 Keystore 密码操作，不返回全局已认证布尔值。

| 子项 | 类 | 实现与证据 | 快照／边界 | 最小剩余工作 |
| --- | --- | --- | --- | --- |
| 03.1 独立接口、无全局布尔、请求/目标绑定；旧系统授权不延长库会话、锁定拒绝新操作 | 1 | `AppAuthentication` 持有单个绑定 `Request`/Cipher；D-QA 实际流程；J0 VaultSessionTest 的 epoch/lease/锁定拒绝；源码审阅 | API30 设备 + JVM | 无 |
| 03.2 可用性与安全锁屏前置 | 1 | D-QA 安全锁屏板 `isDeviceSecure=true` 成功；无锁屏板在 worker/store/key 前拒绝（2026-10-10 记录） | API30 | 无；其他 API 见 03.6 |
| 03.3 API30 成功／取消／错口令 | 1 | D-QA 95.811 秒 E2E；取消与错误口令保留原状态 | API30 系统凭证分支 | 无 |
| 03.4 并发 BUSY、锁定、超时、期限、后台、销毁、迟到回调 | 1 | 2026-12-15 API30 宿主测试覆盖并发 `BUSY`、终态后恢复、取消、120 秒超时回调、迟到结果、重复取消、销毁与单次完成；Bridge 级重复 ID 并发 `BUSY`；Activity 销毁/关闭 Bridge 期间终态一次；API34 外部驱动实测成功后待前台 `awaitingSuccess` 不执行、`onResume` 后一次完成；错误码映射由纯函数测试固定。框架实际 lockout 后被 `DEVICE_CREDENTIAL` 回退到 PIN，未向应用投递 lockout 错误（已记录日志） | API30／34 模拟器 + 源码 | `perform` 的期限二次检查仅源码；锁定错误投递受框架回退限制 |
| 03.5 强生物认证 | 2 | 代码允许 `BIOMETRIC_STRONG`；API30／34 真实 `BiometricPrompt`＋虚拟指纹成功（非强生物）；目标板未报告生物 feature；框架 lockout 回退设备凭证已记录 | 模拟器虚拟指纹；无强生物设备 | 取得有强生物的设备授权后实测（最小场景见[平台验收 20261215](platform-compat-lifecycle-acceptance-20261215.md)第 13.6 节） |
| 03.6 API28/29 凭证流程 | 1 | `KeyguardManager.createConfirmDeviceCredentialIntent` + 120 秒 key validity 分支；2026-12-14 API28／29 模拟器实际执行开启／解锁／关闭，2026-12-15 API30 `BiometricPrompt` 实际执行 | 模拟器软件 Keystore | 硬件支持的 Keystore 与强生物归 03.5／01.4 |
| 03.7 重复 requestId 语义 | 1 | 2026-12-15 用户确认方案 B：活动期间重复提交 `BUSY`，终态后复用 `PARAMETERS`，原请求至多一次终态完成，无结果复用/合并/缓存。实现 [VaultRequestAdmission](../../../../../../android/app/src/main/java/im/majo/ctos/VaultRequestAdmission.java)＋`AppAuthentication` 与该合同一致；实测活动期间 `BUSY`、终态后 `PARAMETERS`。设计已同步 | 合同已定 | 无；不实现去重 |

### BASE-04 服务复用、前台交接与会话分离

> 原始合同：服务复用同一库与认证；需要新解锁由前台承接，后台返回 `foreground_required`；系统短授权与库会话分别管理；旧库/旧调用方回调不复用。

| 子项 | 类 | 实现与证据 | 快照／边界 | 最小剩余工作 |
| --- | --- | --- | --- | --- |
| 04.1 服务与 UI 共用唯一 `AppSecrets`/认证实例 | 1 | [AppSecretsOwner](../../../../../../android/app/src/main/java/im/majo/ctos/AppSecretsOwner.java) 单实例；SSH 服务测试 | 公开合同 | 无 |
| 04.2 后台需新解锁返回 foreground_required | 1 | J0 `VaultSessionTest.backgroundOperationRequiresForegroundEvenInsideGrace`；SSH 服务相关拒绝测试 | JVM；真实 Service 生命周期见 04.5 | 无 |
| 04.3 旧回调/旧库代次/旧请求不复用 | 1 | J0 VaultSessionTest/VaultOperationTest：epoch、late unlock、unknown begin/end、owner 保留 | JVM | 无 |
| 04.4 Activity/Bridge 前后台、销毁与迟到 picker | 1 | D-BR 6 项；Flutter F0 取消/销毁测试 | `ca85…` 快照；当前源码 J0 不覆盖 Android 生命周期 | 无；其他平台见 04.5 |
| 04.5 Android Service owner、通知、Doze、锁屏生命周期 | 4 | 由 [综合验收](../../12-07-ssh-terminal-final-acceptance/prd.md) D5/D6 承接 | 需要当前设备授权 | 综合验收执行并回填 |

### BASE-05 导入预览、覆盖与失败保持

> 原始合同：先完整验证/预览，再明确覆盖并原子提交；失败/取消保留旧库及快捷材料；成功后旧会话/快捷材料失效，新设备重新登记；不自动合并，不导出系统/Keystore 解锁材料。

| 子项 | 类 | 实现与证据 | 快照／边界 | 最小剩余工作 |
| --- | --- | --- | --- | --- |
| 05.1 预览、校验、明确覆盖、原子提交 | 1 | J0 VaultTest `emptyTargetNeedsOnlySourcePassword`、`previewExpirationAndTargetReplacementRejectCommit`、`mixedManifestRestoresOnIndependentInstallation`；D-UI 导入预览/双口令/确认 | D-UI 旧 AppSecrets 快照 | 无 |
| 05.2 失败/取消保留旧库与快捷材料 | 1 | J0 `importWrongTargetCancelledAndTrustUnreviewedPreserveEverything`；D-UI 取消后目标密文不变 | 同上 | 无 |
| 05.3 成功后旧会话/快捷材料失效、新身份 | 1 | `importCommit` 以 `commit(next, null, …)` 清快捷材料并锁库；D-UI 新 UUID/gen1/nonce、旧目标口令拒绝 | 设备未在导入后重新登记快捷 | 无 |
| 05.4 导入后重新登记快捷 | 1 | D-EMU：混合恢复后真实提示→口令表单→系统 PIN→quick wrapper 登记（`mixedRestoreNonEmptyTargetFlow` + `ctosMixedQuick`）；`setQuick` 合同由 J0 覆盖 | API30 AOSP 模拟器；真实板级仍以 D-QA 为基线 | 无独立代码工作；真实板/生物复验归综合验收 |
| 05.5 不自动合并、不导出系统/Keystore 材料 | 1 | manifest 只含库对象；快捷包装不在导出包内（J0 导出/恢复测试） | 合同 | 无 |
| 05.6 非空混合 SSH/TOTP 恢复 | 1 | P1 metadata coverage＋有界 approval；P2／P2b 隔离设备恢复；候选构建已在 `AppSecretsOwner` 挂载真实 reviewer／approval，API30／API28／API29 与 arm64 开发板（用户 10）以真实 owner 完成 preview→commit→内容一致→旧口令拒绝（arm64 另含真实 DocumentsUI 返回／选择与真实 validator 核心改口令）；普通构建同一 preview 仍拒绝。正式发布启用是单一产品决定，只在 09.9 计一次；跨设备见 05.7 | 候选生产路径已验证；普通发布未启用 | 无独立技术工作；发布启用见 09.9，跨设备见 05.7 |
| 05.7 跨设备实际恢复 | 4 | 综合验收 AC10 | 设备与库授权 | 综合验收执行 |

### BASE-06 边界、权限与普通页面

> 原始合同：不导出跨 App API，不改 Root 权限；SAF 仅本次明确选取授权，不扩大用途或新增广泛存储权限/持久 grant；不批量给无关功能增加验证；普通页面不被全 App 登录墙阻挡。

| 子项 | 类 | 实现与证据 | 快照／边界 | 最小剩余工作 |
| --- | --- | --- | --- | --- |
| 06.1 无跨 App 秘密 API、不改 Root | 1 | 主源码只有本应用 Binder/MethodChannel；设备运行未改 Root 设置 | API30 设备 | 无 |
| 06.2 SAF 本次授权、无持久 grant／广泛权限 | 1 | D-CFG C1：导入后无持久 URI 授权、原 URI 不可读；导出使用本次 tree grant；manifest 无广泛存储权限 | AIO-3568J 用户 10 | 无；README provider 的撤权边界见 06.4 |
| 06.3 不批量加验证、无全 App 登录墙 | 1 | 设备普通页面、设置、终端可用；秘密页只在需要时解锁 | API30 | 无 |
| 06.4 其他平台/ROM 的 SAF 与权限行为 | 1 | 原合同项已在 API30 目标 ROM 实测：导入后无持久 URI 授权、原 URI 不可读（D-CFG C1），导出只用本次 tree grant，manifest 无广泛存储权限；API28／29／34 已实际驱动系统 picker／TOTP 流程作为兼容性抽样。其他厂商 ROM 属合同外扩展（E），不是归档门槛 | API30 目标 ROM 实测＋API28／29／34 模拟器抽样 | 无（原合同）；其他 ROM 只在用户另行要求时验证 |

### BASE-07 统一库取代 SSH 设备专用方案

> 原始合同：此前 SSH 的 device-only 凭据加密/不迁移方案由统一主口令库替代；SSH 仍控制用户主动保存、目标绑定、host key 核验及受管 native 通道。

| 子项 | 类 | 实现与证据 | 快照／边界 | 最小剩余工作 |
| --- | --- | --- | --- | --- |
| 07.1 统一库与唯一 KDF/Keystore 用途 | 1 | 主源码只有 `VaultEnvelope` 做 Argon2id；只有 `AppAuthentication` 使用 AndroidKeyStore；SSH 凭据经 AppSecrets | 源码审阅 + J0/设备 | 无 |
| 07.2 旧库 schema 迁移 | 1 | [兼容性](../../../../../../design/compatibility.md) 明确不迁移旧 schema/旧库；统一库是现行格式 | 产品已记录 | 无 |
| 07.3 SSH 保存/目标绑定/host key/native 通道；已建立 transport 锁库不断开、新凭据请求仍受限 | 4 | SSH 各子任务与父 AC5/AC6/AC9；公共会话侧拒绝新操作由 J0 覆盖，transport 生命周期归 SSH | 业务范围 | 综合验收汇总 |

### BASE-08 共享会话与后台保留

> 原始合同：前台跨页面/业务共享；锁屏/手动锁立即锁，进程重启锁定；后台保留秒数为非负整数，默认 30，0 即锁；TOTP/SSH 共用设置；业务目标检查仍逐次执行。

| 子项 | 类 | 实现与证据 | 快照／边界 | 最小剩余工作 |
| --- | --- | --- | --- | --- |
| 08.1 共享前台会话、单调期限、30/0/正数、持久设置 | 1 | J0 VaultSessionTest 21 项（默认、0、缩短、调大不恢复、边界、重启锁定）；D-BR 6 项；D-AUTH Home 宽限/0 秒 | API30 + JVM | 无 |
| 08.2 手动锁 | 1 | J0 VaultSessionTest；D-UI 手动锁；D-AUTH | API30 | 无 |
| 08.3 真实锁屏事件与进程重启/死亡 | 1 | API28 真实 `ACTION_SCREEN_OFF` 锁定；2026-12-15 API30 `am kill` 后重启为锁定、后台秒数 7 恢复、会话不恢复 | AOSP 模拟器 | 目标板重跑归综合验收 |
| 08.4 迟到回调、系统时间变化、缩短/调大 | 1 | J0：单调时钟、delayed callback、shortening 以原后台时刻、调大不恢复、超时回调不是唯一判据 | JVM；系统 `elapsedRealtime` 由源码使用 | 无 |
| 08.5 TOTP/SSH 跨业务共用设置、不重复询问 | 4 | 设置在公共页；真实两业务导航由综合验收 AC10 | 父任务 | 综合验收执行 |
| 08.6 API28/29 会话与锁屏 | 1 | API28／29 会话、零秒、Home、手动锁实测；API28 真实熄屏；API30 复验并完成进程死亡场景 | AOSP 模拟器；API29 真实熄屏未单独执行 | 目标板行为归综合验收 |

### BASE-09 受管 SSH 文件图、备份恢复与审阅

> 原始合同：config/Include/私钥/关联公钥或证书/信任/凭据一起加密保护与备份恢复；公共库持有类型化文件对象/逻辑引用和加密事务，SSH adapter 校验语义/闭包/信任；不能长期留明文私钥；来源必须是用户主动导入；外部原件不自动删除；另一设备恢复引用/身份/凭据/信任；目标路径/FD/SAF 不复用；遍历/越界/重复/缺失/篡改/超限/取消不覆盖旧状态；配置与密钥/信任同代次提交；不执行导入配置、不绕过指纹检查；锁定时持久数据/导出只有密文。

| 子项 | 类 | 实现与证据 | 快照／边界 | 最小剩余工作 |
| --- | --- | --- | --- | --- |
| 09.1 加密文件对象、manifest、图事务 | 1 | J0 VaultManifestTest 28、VaultManifestLifecycleTest 25、SshBundleTest 16 | JVM | 无 |
| 09.2 生产 SSH 语义校验 | 1 | [SshPasswordManifestValidator](../../../../../../android/app/src/main/java/im/majo/ctos/SshPasswordManifestValidator.java) 已在 owner 挂载：shape、known_hosts/config/public/private、keyBindings/accounts、配置资源审计、detached 求值；D-CFG 设备导入 | 目标板；真实连接见 09.5 | 无 |
| 09.3 逻辑路径不复用源 FD/SAF；拒绝矩阵 | 1 | J0：manifest 只存逻辑路径/对象；`malformedPathDuplicatesMissingReferencesAndCyclesReject`、摘要尾部/未知 TOTP 拒绝、preview 过期/目标替换、取消/锁定 | JVM | 无 |
| 09.4 config/密钥/信任同代次提交、不执行配置 | 1 | J0 SshBundleTest 完整图增改删；D-CFG C4 预览拒绝执行型声明且无标记 | 设备预览层；实际连接见 09.5 | 无 |
| 09.5 恢复后实际可连接/指纹检查 | 4 | SSH 客户端联合验收；父 AC5/AC9 | 设备与真实服务 | 综合验收 |
| 09.6 生产混合恢复端到端（reviewer 挂载） | 1 | reviewer／approval 有 JVM 编排与 metadata 投影；P2／P2b 隔离设备恢复；候选构建 `AppSecretsOwner` 已注册 `ctos-ssh` v1，API30 候选 fixture 完成真实 owner UI 恢复、真实 DocumentsUI BACK 与文件选择；普通构建仍 fail-closed；API28／29 通过；arm64 候选 fixture 在开发板完成真实 owner／validator／reviewer／approval、真实 Flutter 入口、真实 DocumentsUI BACK 与选择、空／非空／TOTP 覆盖 SSH 目标及核心改口令 | 候选生产路径已验证；正式发布未启用 | 无独立技术工作；发布启用见 09.9，跨设备／实际连接见 09.10／09.5 |
| 09.7 信任投影保真度（逐主机 vs 文件级） | 1 | 用户已确认 v1 文件级 `TRUST` 冲突；UI 明示不列逐主机、连接仍核验指纹；不扩展解析器 | D2 已确认（产品语义） | 无合同工作；真实设备观感属 P2 |
| 09.8 含 keyBindings/accounts 的审阅元数据 | 1 | `SshRestoreReview`／`SshManifestRestoreReviewer` 生成并校验显式 `KEY_BINDING`／`ACCOUNT` coverage，只含非秘密字段；缺行/篡改拒绝；D-EMU 实际展示密钥绑定/账号行并完成恢复；D-ARM64 真实 validator 下 ACCOUNT coverage 绑定并完成核心恢复，UI 也展示 metadata 行 | JVM + API30 模拟器 + arm64 开发板 | 无；真实板观感归综合验收 |
| 09.9 审批 UI 与 reviewer 注册 | 2 | Flutter 沿用现有预览页并回传 binding；有界 `SshRestoreApproval` 已实现；P2／P2b 设备提交经真实 approval；候选构建注册点已启用并由 arm64 候选 fixture 完成提交。普通发布构建仍不注册，混合导入保持 fail-closed | 唯一剩余：正式发布启用决定（产品决定，不是新的实现缺陷） | 用户决定是否在普通构建启用；无其他技术工作 |
| 09.10 跨设备实际恢复 | 4 | 综合验收 AC10 | 设备与库授权 | 综合验收 |
| 09.11 Android native 文件视图/擦除（宿主） | 1 | [ssh-memory-results](ssh-memory-results.md) 六组 Linux/glibc 探针；2026-12-14 host 文件/IO 436 套/1,639 次擦除检查通过 | 宿主 JNI，非设备内存 | 无 |
| 09.12 设备进程内存观测 | 4 | 综合验收 AC7 残余 | 设备 | 综合验收记录方法或明确未执行 |
| 09.13 锁定时持久数据/导出只有密文 | 1 | D-CFG C6 加密信封；D-UI 私有目录检查 | AIO-3568J 用户 10 / API30 | 无 |

### BASE-10 管理操作真实认证解密与文件导出

> 原始合同：导出/覆盖/改主口令必须重新手动输入主口令并在公共宿主真实认证解密，不能以生物/已解锁会话/字符串比对替代；来源完整认证后仍校验内容/引用/信任并预览；覆盖验证当前目标口令，空目标只验证来源；管理授权一次性绑定并在效果边界复核；失败不改旧库/设备材料；同名确认、失败只清本次创建部分、保护原文件；清理失败明确反馈。

| 子项 | 类 | 实现与证据 | 快照／边界 | 最小剩余工作 |
| --- | --- | --- | --- | --- |
| 10.1 管理操作重新输入主口令并真实解密 | 1 | J0：导出/导入/改口令/关闭快捷均以口令派生与 GCM 认证；D-UI 管理操作实测；F0 管理页仍需口令 | API30 + JVM | 无 |
| 10.2 来源先认证再消费；目标口令；空目标 | 1 | J0 `emptyTargetNeedsOnlySourcePassword`、错误目标口令保留原库、认证前不消费明文 | JVM | 无 |
| 10.3 授权绑定/复核/失败保持 | 1 | J0 `previewExpirationAndTargetReplacementRejectCommit`、SshRestoreTest 绑定/换代/撤销、VaultTest uncertain 回执 | JVM | 无 |
| 10.4 文件导出同名确认、精确清理、保护旧文件 | 1 | J0 VaultExportTransactionTest 26、VaultExportWriterTest 5；D-CFG 不涉及导出；D-UI 真实 SAF 导出/同名取消/明确覆盖 | D-UI 旧快照；当前 provider 事务由 J0 覆盖，真实 provider 六阶段为 2026-10-10 | 无 |
| 10.5 权限撤销、真实进程死亡、云 provider、其他 provider | 1 | 原合同项已覆盖：API29 真实进程死亡（import commit 约 200 ms 后被杀）后只恢复完整旧代次且旧口令可认证；截断源读取后目标密文／快捷材料保持；`VaultStoreTest` 4 项与 `VaultExportJournalTest` 9 项事务恢复；真实 ExternalStorageProvider 六阶段与真实 DocumentsUI 导出／导入分列。权限撤销、云 provider、其他 provider 属合同外兼容性扩展（E），原合同不要求 | API29 模拟器＋API30／arm64 设备 | 无（原合同）；扩展仅在用户另行授权时验证 |
| 10.6 改口令：旧备份旧口令、新库新口令 | 1 | J0 `passphraseChangePreservesContentsAndOldBackupUsesOldPassword`、`deliveredTotpPasswordChangeReencodesSameContentAndRetainsEnvelopeRules` | JVM | 无 |
| 10.7 设备上的非空混合库改口令 | 1 | D-EMU：恢复后的非空混合库改口令，3 文件／1 binding／1 account 保留，旧口令拒绝；D-ARM64：真实 validator 核心恢复后改口令，2 文件／1 account 保留；D-UI 为旧空库快照 | API30 AOSP 模拟器 + arm64 开发板 | 无独立代码工作 |
| 10.8 混合 SSH/TOTP 恢复 | 1 | 同 05.6／09.6：候选实现与候选验收已完成（真实 owner／validator／reviewer／approval、真实 DocumentsUI、API28／29／30 与 arm64）；普通构建仍拒绝，正式发布未启用 | 候选生产路径已验证 | 无独立技术工作；发布启用见 09.9，跨设备见 09.10 |

### BASE-11 首版更换主口令

> 原始合同：旧口令真实解密，设置/确认新口令，对完整混合库及受管文件以新盐/密钥/nonce 重加密、验证、原子提交；提交前失败/取消保留旧库/快捷；成功换代使旧会话/包装失效并允许重登记；提交后登记失败仍用新口令；历史备份用旧口令；TOTP/SSH/私钥自身口令不变。

| 子项 | 类 | 实现与证据 | 快照／边界 | 最小剩余工作 |
| --- | --- | --- | --- | --- |
| 11.1 旧口令认证、新口令确认、完整重加密/读回/原子提交 | 1 | J0 VaultTest、VaultManifestLifecycleTest `exportAndPasswordChangePreserveExactCurrentAuthenticatedPlaintext`；D-UI 空库改口令 | JVM 当前；设备空库旧快照 | 无 |
| 11.2 提交前失败/取消保留旧库与快捷 | 1 | J0 `failedChangeAndMismatchPreserveOldVaultAndQuickMaterial` | JVM | 无 |
| 11.3 成功后旧会话/包装失效、旧口令拒绝、可重登记 | 1 | J0：`store.quick=null`、session locked、旧口令 AUTH 拒绝；D-UI 新口令成功/旧口令拒绝 | 设备未做重登记 | 无 |
| 11.4 设备上的快捷重登记 | 1 | JVM `VaultTest.rekeyClearsQuickAndAllowsFreshReenrollment`；2026-12-15 API29 模拟器（真实框架、软件 Keymaster、合成 PIN）完整执行改口令→系统凭证→新 wrapper 持久化→旧 wrapper 不相等→快捷解锁。此前“wrapper 已持久化但 Flutter 回执未出现”经定位为测试驱动等待了错误的父流程回执、并误设会话应保持解锁：产品流程实际已返回设置页，不是产品、异步交互或平台缺陷 | API29 模拟器；API30 硬件 Keystore／强生物分支由 12.6／03.5 跟踪 | 无（硬件分支见 12.6） |
| 11.5 旧备份旧口令、业务秘密不变 | 1 | J0 明文内容等同、旧备份以旧口令验证 | JVM | 无 |
| 11.6 写入/提交中断后的完整旧或新代次 | 1 | J0 uncertain commit / AtomicFile 恢复合同 | JVM；真实 provider 中断见 10.5 | 无 |

### BASE-12 关闭设备快捷解锁

> 原始合同：关闭必须重新输入当前主口令并真实认证解密；错误/取消/提交前失败保留原状态；成功只移除本设备包装/专属密钥并锁定库、拒绝旧快捷请求，保留完整密文与主口令路径；先持久化停用再清理；清理失败仍保持停用。

| 子项 | 类 | 实现与证据 | 快照／边界 | 最小剩余工作 |
| --- | --- | --- | --- | --- |
| 12.1 本次主口令真实解密 | 1 | J0 `disableQuickRequiresFreshDecryptionAndCommitsDisabledBeforeCleanup`；D-QA 正确口令关闭 | API30 + JVM | 无 |
| 12.2 错误/取消保留原状态 | 1 | D-QA 取消/错口令保护；J0 错误口令快捷材料不变 | API30 | 无 |
| 12.3 成功清包装/alias、锁库、拒绝旧快捷、保留库 | 1 | D-QA 断言包装/自有 alias 消失、锁定、主口令回退；J0 密文保留 | API30 | 无 |
| 12.4 先持久化停用、清理失败不复活 | 1 | J0 提交顺序与清理失败合同；`cleanupDisabledKeys` 有界重试 | JVM | 无 |
| 12.5 并发快捷请求、迟到回调、重登记换版、库换代 | 1 | J0 快捷材料绑定/换代；F0 迟到取消路由；2026-12-15 API30 宿主测试并发 BUSY，Bridge 快捷关闭在活动请求期间 `BUSY`、取消后可关闭并锁定，关闭路径迟到回调缺陷已修复；`VaultTest.rekeyClearsQuickAndAllowsFreshReenrollment` 覆盖改口令换代清 wrapper 与新登记；API29 设备完成换版重登记及新 wrapper 快捷解锁 | API29 模拟器 + API30 模拟器 + JVM | 无；API30 生物 token `getAuthToken -3` 环境限制记入 12.6 |
| 12.6 强生物与 API28/29 | 2 | API28／29 模拟器完整手动流程（开启、快捷解锁、取消、错口令、正确关闭、alias 清理、锁定、主口令回退）；API30 板卡真实流程；强生物关闭分支未执行；API30 模拟器 Keymaster `-3` 阻塞重登记换版 | 模拟器软件 Keystore＋API30 板卡 | 同 03.5／03.6；在强生物真机验证“生物不能代替主口令关闭”（最小清单见[平台验收 20261215](platform-compat-lifecycle-acceptance-20261215.md)第 13.6 节） |

### BASE-13 敏感页面显示保护

> 原始合同：敏感页禁截图/录屏、隐藏最近任务；普通页保留；公共宿主/Flutter 协调生命周期；先保护再呈现、先移除秘密再释放标记；嵌套/迟到回调不误清其他 owner；显示保护不代替解锁或业务授权；后台宽限不允许任务预览泄露。

| 子项 | 类 | 实现与证据 | 快照／边界 | 最小剩余工作 |
| --- | --- | --- | --- | --- |
| 13.1 敏感页 FLAG_SECURE/最近任务、普通页恢复 | 1 | 2026-10-10 API30：合成口令页截图无可用 PNG、录屏 App 区黑、最近任务空、picker 返回、普通捕获恢复；D-AUTH 实际 TOTP FLAG_SECURE；2026-10-26 SSH 表单断言 | API30 目标 ROM | 无 |
| 13.2 嵌套对话框、路由替换、迟到回调、锁库、SAF 返回 | 1 | Window helper 嵌套/继承/后台 owner 在 API30 与 API28／29／34 实测；“路由替换后对话框仍持有保护、SAF 后台期间保护保持、返回后清除、迟到/未知 owner 无影响”实测；2026-12-15 当前源码真实 DocumentsUI `ACTION_OPEN_DOCUMENT` 往返：picker 覆盖期间保持保护、BACK 返回后仍保护、释放后恢复截图；具名阶段逐帧截图与 TOTP UI 流程（API34 205 帧、API28 376 帧）中所有受保护阶段无应用内容帧 | API28／29／30／34 模拟器 | 无；13.3 的平台差异另记 |
| 13.3 API28/29、其他 ROM、不安全显示、逐帧转场 | 1 | 逐帧转场在 API34／API29 阶段矩阵与 API34／API28 TOTP 流程实测；敏感窗口截图在 API28（全黑 PNG）、API34（全黑位图；此前 `screencap` 0 字节）、API30 目标板（无可用 PNG、录屏 App 区黑）分别记录；最近任务 API34 保护卡空白、API30 板空卡，API29 对比不可区分；其他厂商 ROM 与不安全显示按原合同为扩展项（E） | API28／29／30／34；目标 ROM 已记，其他 ROM 未测 | 无（合同内）；不要求覆盖所有厂商 ROM 或 Root／被攻破进程 |
| 13.4 不影响其他窗口 owner 与普通输出复制 | 1 | F0 authenticator 嵌套 owner 测试；源码 helper 合同 | JVM/Flutter | 无 |
| 13.5 后台宽限不泄露任务预览 | 1 | API30 最近任务空记录 | API30 | 无 |

### BASE-14 验证码主动复制

> 原始合同：用户主动复制时经 TOTP adapter 检查有效条目/会话并生成当前码，写入附敏感标记的 ClipData；不自动更新、不读取/监听/清空/跟踪剪贴板、不设清理时间/复制 ID、不持久化、不改普通复制；清理由用户自理。

| 子项 | 类 | 实现与证据 | 快照／边界 | 最小剩余工作 |
| --- | --- | --- | --- | --- |
| 14.1 仅主动复制、当前码、敏感标记、会话/条目检查 | 1 | 设备原生同步专项 1 项 6.616 秒通过（真实 Bridge 写入公开合成当前 TOTP，断言 label/数量/当前码/`IS_SENSITIVE`，不读原内容）；J0 相关 TOTP 读合同 | D-AUTH 快照；未做实际 Flutter 复制按钮 E2E | 无（宿主合同） |
| 14.2 无清理设置/字段/复制 ID/读取/监听/清空/跟踪/timer | 1 | 源码检索与已撤销的 ClipboardRaceTest；设计已收敛 | 源码审阅 | 无 |
| 14.3 无效条目/锁定/过期拒绝 | 1 | J0 TOTP read/mutation 校验 | JVM | 无 |
| 14.4 不延长会话、不影响普通复制 | 1 | J0 会话/发布合同 | JVM | 无 |
| 14.5 实际 Flutter 复制按钮 E2E | 1 | 2026-12-14 平台验收在 API28／29／34 实际点击真实 Flutter“复制验证码”，读回 `ClipData` label `ctOS code`、`IS_SENSITIVE` 与当前 RFC 码；2026-12-15 API30 TOTP 流程同样执行。测试源码 `TotpUiFlowTest.copyOwnSyntheticCode`（需显式 `ctosTotpClipboardCopy=true`）。已归档 Authenticator 的“未验证”只属于其当时快照 | API28／29／30／34 模拟器；目标板未重跑 | 无（原合同）；目标板重跑非必需 |

### BASE-15 公共设置与业务入口

> 原始合同：工作台 Authenticator 与 TOTP/SSH 共同的“秘密库设置”入口；唯一管理主口令、快捷、后台秒数、加密导入导出，取消验证码清理时间；首次设置/导入/解锁由公共流程承接并回原业务，取消无半成品；入口/导航不替代授权，不停止已建立 SSH，不给普通页面加登录墙。

| 子项 | 类 | 实现与证据 | 快照／边界 | 最小剩余工作 |
| --- | --- | --- | --- | --- |
| 15.1 工作台 Authenticator 与设置/安全入口 | 1 | D-AUTH 真实工作台→初始化→验证器；2026-10-12 概览/设置迁移记录 | API30 设备 | 无 |
| 15.2 唯一设置页内容与无清理时间 | 1 | 设置页源码；D-AUTH/D-UI 管理页；BASE-14 收敛 | 当前源码 | 无 |
| 15.3 首次设置/导入/解锁回原业务、取消无半成品 | 1 | D-UI：创建/取消/导入/解锁；D-AUTH：工作台返回 | 设备旧快照 | 无 |
| 15.4 导航不替代授权、不停止 SSH、无登录墙（源码合同） | 1 | 源码 + 父任务设备记录 | 合同 | 无 |
| 15.5 TOTP/SSH 同一设置页/同一状态的联合设备场景 | 4 | 综合验收 AC10 | 需要设备与两业务 | 综合验收执行 |

## 4. 专项：生产恢复 reviewer 的五问

1. **是否已生产挂载？** 普通发布构建仍否；候选构建已是。[AppSecretsOwner](../../../../../../android/app/src/main/java/im/majo/ctos/AppSecretsOwner.java) 始终注册 `SshPasswordManifestValidator`，只在 `BuildConfig.MIXED_RESTORE_CANDIDATE` 为真时注册 `ctos-ssh` v1 的 `SshManifestRestoreReviewer`＋`SshRestoreApproval`。该 BuildConfig 只由 `ctosMixedRestoreCandidate=true` 构建属性打开；普通构建 mixed 导入继续 fail-closed。
2. **现有 JVM／设备覆盖什么、缺什么？** 覆盖公共编排：完整 coverage 校验（文件、非 TOTP 凭据、`KEY_BINDING`、`ACCOUNT`）、credential token 化、双端快照/注册版本/绑定、部分覆盖/重复/错身份/错内容/缺 metadata 行/篡改 metadata 行拒绝、超限/非法 trust 引用、投影不可变、reviewer 替换/撤销、最终 guard、取消/锁定/过期保持旧记录、纯 TOTP legacy 兼容但不得静默丢弃目标 SSH、生产 manifest reviewer 的 preview→commit→内容核对、纯 SSH→空目标、纯 TOTP→SSH 目标移除、纯 SSH→非空 TOTP 目标、metadata→空/非空目标，以及 2026-12-15 的候选 owner 设备路径、真实 DocumentsUI 返回/选择、普通构建拒绝和 API28 guard 兼容。缺：正式发布启用（产品决定，只在 09.9 计一次）、Doze、跨设备与实际连接（P3／综合验收）、强生物与硬件支持的 Keystore 真机（01.4／03.5／12.6）。2026-12-15 第四轮已补 arm64 候选包运行、API29 恢复、恢复中进程死亡与 11.4／12.5 设备重登记；逐主机 trust 已由 D2 明确不做。
3. **信任投影是否已有明确产品决策？** 是。2026-12-14 用户确认 D2：v1 文件级 `TRUST` 冲突，UI 明示粒度，不扩展 known_hosts 解析器。
4. **距离 BASE-09/10 与父 AC9/AC10 的缺口？** BASE-09/10：正式发布启用、arm64 候选运行、API28/29/强生物/真实锁屏/进程死亡等平台关卡、11.4/12.5 设备重登记。父 AC9/AC10：跨设备恢复、两业务设置/会话联合、实际连接与综合设备场景。
5. **必须由用户决定的兼容性或产品语义？** D1–D4 已确认；D5 的设备与时机授权仍待安排。正式发布启用是单独决定，候选挂载不构成该授权。

## 5. 需要用户决定的事项

| # | 问题 | 选项 | 推荐 | 影响与不决策的后果 |
| --- | --- | --- | --- | --- |
| D1 | 混合 SSH/TOTP 恢复是否现在作为产品目标？ | A 保持 fail-closed；B 先实现但默认关闭的显式开关；C 完整接入默认开启 | **B**（完成合同与 JVM/设备 SAF 验收后再评估 C） | A 则混合备份不能恢复，BASE-09/10 与父 AC9/AC10 的混合部分保持未完成；不决策就是 A。 |
| D2 | 信任投影保真度 | A 逐主机 TrustChange（需 known_hosts 解析器）；B 文件级 TRUST 冲突（当前 C 形态）；C 调整 TrustChange 合同允许空 host | **B 作为 v1**，并在 UI 明确“文件级、无逐主机指纹” | 选 A 需要新的解析器所有权与安全审阅；不决策则维持当前文件级、不能宣称“信任条目完整投影”。 |
| D3 | keyBindings/accounts 的审阅投影 | A 新增 coverage kind（KEY_BINDING/ACCOUNT）；B 作为已覆盖对象的派生摘要行；C 继续拒绝 | **A**（显式、可绑定、不泄露秘密） | C 则真实混合库（含已保存密码/密钥绑定）仍无法恢复；不决策就是 C。 |
| D4 | 审批入口与授权方式 | A 沿用现有公共设置/恢复预览页 + 一次确认；B 新增独立管理页 | **A** | 无 UI 则只能挂载一个无用户确认的 approval，不符合“用户审阅确认”；不决策则不挂载。 |
| D5 | 剩余平台验收的设备与时机 | API28/29、强生物、真实锁屏/进程死亡、Doze | 按 [综合验收设备计划](../../12-07-ssh-terminal-final-acceptance/research/device-acceptance-plan-20261210.md) 安排并当次授权 | 无设备授权则 BASE-03/08/12/13 的对应行无法关闭，任务不能归档。 |

2026-12-14 用户已确认（产品语义，非生产能力）：

- **D1**：混合 SSH/TOTP 恢复属于本版产品目标；验收完成前生产保持不挂载，不增加用户实验开关；生产启用另行决定。
- **D2**：v1 文件级 `TRUST` 冲突审阅；UI 明示整个文件粒度，不提供逐主机指纹列表；不扩展 known_hosts 解析器。
- **D3**：显式 `KEY_BINDING`／`ACCOUNT` coverage；展示字段最小必要，不展示秘密内容。
- **D4**：沿用现有恢复预览页、显式确认和覆盖确认；保持现有管理认证和授权边界，不增加重复审批页面。
- **D5**：设备验收本轮不执行，留到 P2。
- **BASE-03.7**（2026-12-15）：用户确认方案 B。活动请求期间重复提交 `BUSY`；已终态 requestId 再次提交 `PARAMETERS`；原请求至多一次终态完成；不实现结果复用、请求合并或额外缓存。

上表的 D1–D4 选项文字保留为决策过程记录，以本段确认结果为准。2026-12-15 候选构建已挂载 reviewer／approval；普通发布构建仍未挂载，正式发布启用是单独决定。真实 SAF、跨设备与实际连接仍由 P3 或综合验收执行。

## 6. 综合验收明确承接的事项

依据 [综合验收 PRD](../../12-07-ssh-terminal-final-acceptance/prd.md) 与 [AC 矩阵](../../12-07-ssh-terminal-final-acceptance/research/ac-matrix-20261210.md)：

- 父 AC9/AC10 的混合 SSH/TOTP 备份恢复、跨设备恢复后实际连接、两业务同一设置页/会话联合。
- Android Service/Activity 重建、锁屏、Doze、通知 Stop 等生命周期场景（与本任务 BASE-08 的真实锁屏/进程死亡证据可共用，但本任务仍需拥有自己适用平台关卡的结论）。
- 真实 SAF 读取失败注入、实际连接路径观测、uid 级网络归因、设备进程内存观测（AC7/AC8 残余）。
- 父 AC1–AC10 的最终汇总与人工体验。

2026-12-15 第五轮逐项责任表（“归档前必须”指本子任务独立归档，不含父任务最终签收）：

| 子项 | 承接任务 | 对应 AC／设备计划 | 验收场景 | 归档前必须？ | 尚需设备与授权 |
| --- | --- | --- | --- | --- | --- |
| 01.5 第二台设备的源口令恢复 | 综合验收＋父任务 | 父 AC10；M1 | 另一安装/设备以来源口令恢复同一格式库 | 否 | 第二台设备或独立安装环境＋库授权 |
| 02.3 两个业务 adapter 真实业务流 | 父任务＋综合验收 | AC9；TOTP 已归档，SSH 由 SSH 子任务 | TOTP／SSH 实际业务操作 | 否 | 两业务设备；真实账号按需 |
| 04.5 Service owner、通知、Doze、锁屏 | 综合验收 | AC6；D2／D3／D4／D5 | Stop、通知、Doze、锁屏生命周期 | 否 | 目标板＋Doze 操作授权 |
| 05.7 跨设备实际恢复 | 综合验收 | AC10；M1；blocked 混合库测试单 | 另一设备恢复并可用 | 否 | 第二台设备＋一次性混合库 |
| 07.3 SSH 保存／目标绑定／host key／native | SSH 子任务＋父任务＋综合验收 | AC5／AC6／AC9；D7／S1 | 真实主机信任与连接 | 否 | 合成或真实 sshd＋设备 |
| 08.5 跨业务共用设置 | 综合验收 | AC10 | TOTP／SSH 同设置同状态 | 否 | 两业务设备 |
| 09.5 恢复后实际可连接／指纹 | 综合验收 | AC5／AC9；S1 | 恢复后连接并核验主机指纹 | 否 | 服务器与账号授权 |
| 09.10 跨设备实际恢复 | 综合验收 | AC10；M1；blocked 混合库测试单 | 同 05.7 | 否 | 第二台设备＋一次性混合库 |
| 09.12 设备进程内存观测 | 综合验收 | AC7 残余；DEV＋native probe | 记录方法或明确未执行 | 否 | 设备调试授权 |
| 15.5 两业务同一设置页／状态 | 综合验收 | AC10 | 同一设置页与会话联合 | 否 | 两业务设备 |

这些项目由父任务／综合验收汇总，不构成“父任务等子任务归档、子任务又等父任务验收”的循环：本子任务可在自身平台与发布决定收敛后独立归档，联合结果继续在父任务维护。

综合验收的任务项**不**自动满足本任务 BASE-03/08/12/13 的独立平台验收，也不把混合恢复的产品决定转移出去；本任务不能以“综合验收会做”替代自己的实现与合同缺口。

## 7. 最小归档路径与当前状态

当前**不能归档**。最小路径（不降低标准）：

1. D1–D4 已确认（见第 5 节）；不再需要产品语义决定。
2. 隔离 fixture 的设备混合恢复（P2）已完成（API30 模拟器，2026-12-14）：空/非空目标、纯 TOTP 覆盖 SSH 目标、失败/取消/旧库保持、内容读回、快捷重登记与非空混合库改口令。P2b 在 arm64 开发板补真实 validator 核心恢复与真实 DocumentsUI。P2c（2026-12-15）已把生产 reviewer／approval 挂载到候选构建并完成 API30 候选 owner、真实 DocumentsUI 返回/选择、普通构建拒绝和 API28 兼容回归。2026-12-15 第四轮在 arm64 候选 fixture 上完成真实 owner／picker／空／非空／TOTP 覆盖 SSH 目标／核心改口令回归，并在 API29 完成候选恢复与中断一致性；正式发布启用仍保持关闭。
3. API28／29／30／34 模拟器框架项已执行（见 [平台验收 20261215](platform-compat-lifecycle-acceptance-20261215.md)）；13.2／13.3 已于 2026-12-15 第三轮收尾；11.4／12.5 已于第四轮在 API29 设备闭环；仍缺强生物与硬件支持的 Keystore 真机分支（01.4／03.5／12.6）。
4. 用户对正式发布启用（09.9）作出决定；若明确延后，则以该决定记录，不把同一发布决定重复计为技术缺陷。
5. 全量 JVM/Flutter/lint 最终检查已由 2026-12-15 第四轮完成（1274 JVM／92 Flutter／lint 0 errors）；本矩阵已更新，第五轮完成独立文档审核。满足第 3–4 项后按标准 Trellis 流程 `task.py archive`。

**当前状态：`in_progress`，未归档。** 候选构建已挂载 reviewer／approval，普通发布构建仍未挂载；强生物／硬件 Keystore 真机（01.4／03.5／12.6）与 09.9 的发布启用决定仍开放。P3 联合验收（05.7、09.5、09.10、15.5 等）由父任务／综合验收承接，不是本子任务独立归档的前置。

## 8. 实际执行的验证

- J0：190 项公共库 JVM，0 失败/错误/跳过（命令与分类见第 1 节）。
- F0：92 项 Flutter，0 失败（`secrets_ui_test`、`settings_navigation_test`、`authenticator_test`）。
- 复核 `AppAuthentication.java` 与诊断测试 SHA-256 仍等于 D-QA 冻结值。
- P1（2026-12-14）：定向 JVM、完整 JVM、Flutter 三份测试、analyze 与 Android lint 结果见 [混合恢复收敛](mixed-restore-product-convergence-20261214.md)第 10 节；生产 `AppSecretsOwner` 仍无 `attachSshRestoreReviewer` 调用。
- P2（2026-12-14）：`lab-aio` Android 11／API30／x86_64 AOSP 模拟器隔离 fixture，主 APK `3f6f942f…`／测试 APK `7e834aae…`；`mixedRestoreNonEmptyTargetFlow`（含错误口令、预览取消、内容读回、旧口令拒绝、非空混合库改口令）、`mixedRestoreEmptyTargetFlow`、`mixedRestoreTotpOverSshTargetFlow`、以及 `ctosMixedQuick=true` 的导入后快捷重登记四项均 `OK (1 test)`。全 Android JVM **1270**（公共库十类 **199**，SshRestore 26），lint 无本轮警告。设备与环境细节、以及“写中读删除 `.new`”缺陷及修复见 [verification P2](../../../../../../design/verification.md#20261214-mixed-restore-p2)。
- P2b（2026-12-15）：AIO-3568J／API30／arm64 隔离用户 10，fixture 主 `d95abc0f…`／测试 `2f86a96a…`。`mixedRestoreProductionValidatorCoreFlow`（`ctosRealValidator=true`，真实生产 validator：错误口令/取消保持、提交、内容读回、旧目标口令拒绝、改口令）**OK 32.6 秒**；`freshFixtureEndToEndFlow`（真实 DocumentsUI）**OK 131.9 秒**；`mixedRestoreEmptyTargetFlow`／`mixedRestoreNonEmptyTargetFlow`／`mixedRestoreTotpOverSshTargetFlow`（shape-only validator）分别 **OK 24.6／81.7／39.0 秒**。BASE-11.4 因测试用户无锁屏凭据阻塞。详见 [verification P2b](../../../../../../design/verification.md#20261215-mixed-restore-arm64)。
- 平台补齐（2026-12-15）：同一 API30 模拟器，合成 PIN 与虚拟指纹；`AppSecretsLifecycleTest`＋`SecretsPlatformTest` **OK (13 tests)**、`TotpUiFlowTest` **OK (1 test)**、`AppSecretsUiFlowTest#freshFixtureManualSecureQuickAuthenticationFlow` **OK (1 test)**（26.431 秒，两次真实 `BiometricPrompt`）；`am kill` 后重启为锁定且后台秒数 7 恢复。公共库 JVM 十类 **199 项** 0 失败。细节与模拟器 OOM 环境问题见[平台验收 20261215](platform-compat-lifecycle-acceptance-20261215.md)。
- P2 收尾（2026-12-15）：完整 JVM **1271 项，0 失败/错误/跳过**，公共库十类 **200**（VaultTest 44，新增 `rekeyClearsQuickAndAllowsFreshReenrollment`：改口令清旧 wrapper、锁定、新口令解锁后写入不同新 wrapper）。API30 模拟器上虚拟指纹认证被系统接受，但 Keymaster `getAuthToken failed: -3` 使 wrapper 无法持久化；三次重试与重启仍复现，BiometricPrompt 期间 uiautomator 无节点、PIN 回退不可自动驱动，11.4／12.5 的设备重登记未取得新证据。MR-40 的 D-EMU 与 API30 手动成功证据保留，不因本轮环境失败降级。生产挂载决策：候选构建 Go、生产发布 No-Go，完整 A–E 决策表见[混合恢复收敛](mixed-restore-product-convergence-20261214.md)第 13 节。
- P2c 候选接入（2026-12-15）：完整 JVM **1274 项，0 失败/错误/跳过**；lint **0 errors / 3 既有 warnings**。API30 候选 fixture 的 `MixedRestoreOwnerTest`、`mixedRestoreProductionOwnerFlow`、`mixedRestoreRealPickerBackFlow`、`mixedRestoreRealPickerSelectFlow` 均 `OK (1 test)`；普通 fixture 的 `MixedRestoreOwnerTest` `OK (1 test)`（混合 preview 被拒绝）。API28 首跑暴露 `VaultStore.guardRead()` 未适配旧 `AtomicFile` 的缺陷，修复后 `MixedRestoreOwnerTest` `OK (1 test)`。arm64 普通 `50883797…`／候选 `021f878e…` 只构建未运行。详见 [verification P2c](../../../../../../design/verification.md#20261215-mixed-restore-candidate)。
- 第四轮（2026-12-15）：arm64 候选 fixture（开发板用户 10，主 `e7403485…`／测试 `41f6cc9b…`）8 项全部 `OK (1 test)`：owner 13.473、生产入口 42.020、真实 picker BACK 5.855、真实 picker 选择 19.240、空目标 24.358、非空目标 83.008、TOTP 覆盖 SSH 目标 39.116、真实 validator 核心 32.631 秒；arm64 普通 fixture 拒绝混合 preview。API29（x86_64 普通 fixture 主 `b0b05f96…`／测试 `1b991f09…`）快捷重登记 19.208 秒、4 次系统 PIN 通过；中断源读取 8.264 秒保持目标；进程死亡后恢复完整旧代次；候选 fixture（主 `0df107f9…`／测试 `41f6cc9b…`）owner 2.023 秒与 UI 24.773 秒通过。完整 JVM **1274**（公共库十类 **200**）、Flutter **92**、lint 0 errors/3 既有 warnings。详见 [verification 第四轮](../../../../../../design/verification.md#20261215-app-auth-arm64-rekey-interruption)。
- 第五轮独立审核（2026-12-15，无设备操作）：未重跑测试或设备，只复核书面证据、提交与测试源码。可追溯核对：`/tmp/opencode/round-final/` 的 arm64 候选主 `e7403485…`／测试 `41f6cc9b…`、x86 候选主 `0df107f9…`／测试 `41f6cc9b…`、x86 普通主 `b0b05f96…`／测试 `1b991f09…`，`round-artifacts/` 的 arm64 普通主 `5d84314d…`／测试 `b8224150…`，以及 `ctos-candidate-artifacts/` 的 P2c 六包，均与记录一致；第四轮设备原始日志不在本机，未声称重读或复验。`flutter test` 日志独立确认 92 项通过、analyze 无问题；JVM 1274 的 XML 已不在本地，按书面记录引用。

### 分类统计（按行，含交叉引用的重复行）

| 分类 | 行数 |
| --- | --- |
| 1 充分 | 74 |
| 2 缺验证 | 4 |
| 3 实现缺口 | 0 |
| 4 综合承接 | 10 |
| 5 扩展 | 0 |
| 6 待决 | 0 |

2026-12-15 第四轮（快捷重登记根因与 API29 设备证据）后：11.4、12.5 由 2 转 1，为 68／10／0／10／0／0。此前 2026-12-15 P2c 候选接入（05.6、09.6、09.9、10.8 由 3 转 2）后为 66／12／0／10／0／0；第三轮 BASE-13 收尾（13.2、13.3 由 2 转 1）后为 66／8／4／10／0／0；第二轮平台项（03.4 由 2 转 1）后为 64／10／4／10／0／0；同日 BASE-03.7 由 6 转 1（用户确认方案 B）后为 63／11／4／10／0／0；同日第一轮平台补齐后、03.7 决定前为 62／11／4／10／0／1；2026-12-14 P2 后为 59／14／4／10／0／1，P1 后为 57／16／4／10／0／1，P1 前快照为 55／16／3／10／0／4。分类针对子项，不代表整个 BASE 通过。P2 收尾与第四轮不改变其他行分类；P2c 只把候选挂载的四个恢复子项转为缺验证，不表示正式发布启用。

2026-12-15 第五轮独立审核后：14.5、05.6、09.6、10.8、06.4、10.5 由 2 转 1，为 **74／4／0／10／0／0**；09.9 保留为唯一的正式发布启用门槛，01.4／03.5／12.6 保留为强生物／硬件 Keystore 真机门槛。14.5 的转类依据是 2026-12-14 平台验收已记录的真实 Flutter 复制按钮 E2E（当时未改写全局统计）；其余见各行与文首第五轮说明。
