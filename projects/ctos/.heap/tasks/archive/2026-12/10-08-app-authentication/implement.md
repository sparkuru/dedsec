# 统一秘密库与公共认证实施计划初稿

2026-12-15 第四轮回归：新增/加强的设备测试（仅测试源码）：`freshFixtureSecureQuickRekeyFlow` 改为等待父流程回执并要求 wrapper 换代；`mixedRestoreInterruptedSourceReadPreservesTarget`（截断源流失败保持）；`mixedRestoreProcessDeathCommitWindow`＋`mixedRestoreProcessDeathRecoveryVerification`（进程死亡后完整旧/新代次）；`SshImportFixtureProvider.awaitOpened`；真实 DocumentsUI 行结构的可点击祖先回退。API29 上快捷重登记、候选恢复、Store/导出 journal、中断与进程死亡均通过；开发板 arm64 候选 fixture 8 项恢复回归通过。产品源码未改。详见 [check](check.md) 与 [verification](../../../../../design/verification.md#20261215-app-auth-arm64-rekey-interruption)。

2026-12-15 候选接入：`android/app/build.gradle` 新增 `ctosMixedRestoreCandidate` 构建属性（默认 false，生成 `BuildConfig.MIXED_RESTORE_CANDIDATE`）；`AppSecretsOwner.configure()` 在候选构建注册 `ctos-ssh` v1 的 `SshManifestRestoreReviewer`／`SshRestoreApproval`，普通构建只注册 validator。新增 `MixedRestoreCandidateWiringTest`（JVM 边界与提交）、`VaultStoreGuardTest`（API28/29 `.bak` guard）、`MixedRestoreOwnerTest`（真实 owner 在候选/普通构建下的不同结果）以及 `mixedRestoreProductionOwnerFlow`／`mixedRestoreRealPickerBackFlow`／`mixedRestoreRealPickerSelectFlow`（API30 设备，真实 DocumentsUI）。API28 设备首跑暴露并修复 `VaultStore.guardRead()` 的旧 `AtomicFile` 兼容问题。完整检查与未完成项见 [check](check.md) 与 [verification](../../../../../design/verification.md#20261215-mixed-restore-candidate)。

2026-12-15 P2b（arm64 补充设备验收）：在 AIO-3568J／API30／arm64 隔离用户 10 上，以真实 `SshPasswordManifestValidator` 完成核心混合恢复（预览、错误口令/取消保持、提交、内容读回、旧目标口令拒绝、改口令），以真实 DocumentsUI 完成纯 TOTP 端到端，并以 shape-only validator 完成混合恢复 UI 空/非空目标与 TOTP 覆盖 SSH 目标。新增测试仅：`ctosRealValidator` 选项、`mixedRestoreProductionValidatorCoreFlow`、valid password-profile manifest 构造，以及隔离用户 `Download/ctos` 父目录的 MediaStore 探针创建。BASE-11.4 快捷重登记因测试用户无锁屏凭据阻塞。生产 `AppSecretsOwner` 仍未挂载。详见 [check](check.md) 与 [verification](../../../../../design/verification.md#20261215-mixed-restore-arm64)。

2026-12-14 P2（设备验收）：在 `lab-aio` API30 x86_64 AOSP 模拟器的隔离 fixture 完成混合恢复设备验收，并修复 import 最终 guard 在 `AtomicFile` 写事务中读库导致 `VAULT_IO` 的宿主缺陷（`Store.guardRead()`／`VaultStore.guardRead()`＋`unchangedGuard()`）；新增 JVM 回归。生产 `AppSecretsOwner` 仍未挂载，真实 arm64 validator／picker／跨设备未验。结果见 [check](check.md) 与 [verification](../../../../../design/verification.md#20261214-mixed-restore-p2)。

2026-12-14 结项审计：不新增实现项。当前快照 190 JVM／92 Flutter 通过；剩余工作按 [证据矩阵](research/base-ac-evidence-matrix-20261214.md) 分为平台验证（API28/29、强生物、真实锁屏/进程死亡）、待决产品语义（混合恢复挂载、信任投影、keyBindings/accounts 审阅）和综合验收承接项。未获决定前保持 fail-closed，不改变恢复/覆盖/信任语义。

2026-12-14 混合恢复专项：完成非敏感的验收准备，不推进待决产品路径。已做：恢复审阅 UI 分组与文件级信任说明、冲突行解析为类型/路径、仅在确有来源信任记录时显示该列表；补充 `VAULT_SSH_REVIEW_REQUIRED`/`VAULT_TRUST_REVIEW` 拒绝文案；`SshManifestRestoreReviewer` 改用 API28 兼容集合；`SshRestoreTest` 增加纯 SSH→空目标、生产 reviewer 下 TOTP→SSH 目标移除、metadata 仍拒绝三项。公共库 193 JVM、92 Flutter、全 Android 单测 1264 通过，lint 0 errors/3 既有 warnings。未挂载 reviewer，未改恢复合同。后续 P1–P4 与依赖见[收敛文件](research/mixed-restore-product-convergence-20261214.md)。

2026-12-14 P1（D1–D5 已确认）：实现显式 `KEY_BINDING`／`ACCOUNT` restore coverage 与非秘密展示，metadata 行纳入完整性与 reviewBinding；新增有界 `SshRestoreApproval`，只复核 review／consent 元数据，不解析文件、不访问磁盘、不拉起系统 UI。补齐 metadata→空/非空目标、缺行／篡改、纯 SSH→非空 TOTP 目标 JVM 场景及 Flutter metadata 行断言（MR-04/07/09/28/34）。生产 `AppSecretsOwner` 仍未挂载 reviewer，设备 SAF 混合恢复留 P2；不加用户开关或测试后门。完整检查见 [check](check.md)。

2026-12-07 任务拆分：本任务继续承接 1008 的公共底座、混合 SSH／TOTP 恢复及系统认证剩余验收，原状态与既有范围不变；文件图导入与端到端设备证据分别和 [配置导入](../12-07-ssh-config-import-security/prd.md)、[综合验收](../12-07-ssh-terminal-final-acceptance/prd.md) 协调。

2026-10-12当前进度：AAD改为系统认证成功后的受保护效果步骤，API30保持原Cipher；增加独立UID公开能力、精确alias初始化及资源核清诊断。真实空库快捷E2E旧实现失败/修复通过，主包71d00e7c覆盖安装及现有用户库快捷开启/解锁通过。下一步继续API28/29/生物与未完成生命周期/非空/业务验收，禁止初始化探针或单平台结果代替全部底座。范围与证据见 [check](check.md)。

状态 in_progress / 2026-10-10 用户已批准最新完整规划及先行公共底座实施，task.py start 已成功。先交付公共库/认证/设置/设备材料/备份/隐私配套，再供 TOTP 与 SSH 分别接入，TOTP 页面不是 SSH 的依赖；技术探针、实现与验收分别记录，真实设备安装及账号操作仍需当前授权。

1. 固定统一 AppSecrets/系统认证边界、类型化条目与受限业务请求；阅读共享设计、host-bridge、错误/日志规范，选定 KDF/认证加密库及参数/文件/条目上限。
2. 验证 KDF/加密向量、主口令初始化、混合 namespace/文件对象库、manifest 引用/内容摘要/身份、文件头/AAD、参数上限、旧备份与格式版本；受管明文/主口令不得落盘。
3. 实现公共内存库会话、代次/取消/失效及原子保存；落实前台共享、锁屏/手动即锁/重启锁定和后台超时统一设置（默认 30 秒、0 即锁、用户选秒数）；固定合法输入范围/持久化，单调截止时间逐次验证，两测试 adapter 逐次绑定操作和资源。
4. 实现 BASE-12 的关闭前新输入口令认证解密和绑定库/设备材料版本的一次授权，提交前失败/取消保留原状态；先持久化停用再撤销会话/快捷请求、清理包装/密钥，提交后清理失败不重新启用，保留密文库和主口令路径。
   做 API 28/29 与 30+ 系统验证/认证绑定 Keystore 探针；实现 UI 协调、BUSY/去重/有限期限、前台附着、设备快捷材料登记/解封/关闭及主口令回退。
5. 实现 BASE-15 唯一秘密库设置/路由与测试入口，管理主口令/快捷/后台解锁时间/备份；统一首次创建/导入/解锁及原业务返回/取消恢复，入口不替代授权、普通页面不加墙、不因导航停止 SSH。
   实现收敛后的 BASE-14：helper 仅响应用户主动复制，在有效会话检查后生成当前 TOTP 并附敏感标记。2026-10-10 用户撤销清理：删除清理设置/status/prefs/复制 ID 与竞态探针，不读取/监听/清空/跟踪剪贴板，不运行清理 timer；清理由用户自理。
   实现 BASE-13 公共敏感窗口协调与首次设置/解锁/管理口令 UI 接入，保护先于秘密呈现、清理秘密先于释放标记，兼顾 route/dialog owner、库锁定与系统 UI 返回；两个测试消费者展示时复用，普通页面不受影响。
   实现公共管理操作的真实口令派生/认证解密与一次授权，导出验证当前密文，来源导入验证不可变来源，覆盖已有库额外验证当前目标口令；空目标不要求不存在的口令。强制认证完成前不消费任何明文，认证后做业务校验，再预览确认并在效果边界复核操作/快照/代次；错误统一提示口令错误或文件损坏，不用生物/已解锁会话替代。实现首版更换主口令的旧口令验证、新口令确认、新盐/密钥/nonce 完整重加密、认证读回/内容一致性及原子切换；提交前失败保护旧库/材料，提交后换代拒绝旧包装、允许重新登记，登记失败保留新库/新口令路径。显示旧备份继续用旧口令，不修改业务认证秘密。
   实现一次性的首次使用/设置/迁移 UI 与 SAF 密文流；完整包经来源口令认证及 SSH adapter 的引用/文件/信任验证后预览确认覆盖。密钥/config/Include/信任/凭据同代次原子提交，失败保留旧库及所有关联，成功失效旧会话/快捷材料并重新询问快捷登记。测试越界/重复/链接/缺失引用/超限/冲突和中断恢复，不把原设备绝对路径/授权带入运行环境。
6. 验证 BASE-15 两消费者同页/同设置、原业务返回、初始化/导入/解锁取消无半成品、前台有效会话复用/锁定不被导航绕过、管理再次口令及普通页面/已建立 SSH 不受影响。
   验证 BASE-14 主动复制/敏感标记和无效条目/锁定拒绝；检查无清理设置/字段/复制 ID/读取/监听/清空/跟踪及 timer。普通复制/库会话不受影响，不再做跨应用清理探针。
   验证 BASE-13 页面/对话框嵌套、路由替换/迟到、前后台/锁屏/SAF 返回无秘密帧及普通页面恢复；目标平台截图/录屏/最近任务/不安全显示分别记录，不以 mock 替代实测。
   验证 BASE-12 错误口令/取消/提交前失败、正确关闭后两业务回主口令且数据不变、材料重登记/换代/并发/迟到拒绝、停用及密钥清理中断重启不复活快捷、清理失败保留停用和恢复路径。
   验证 BASE-11 的错误旧口令/新口令确认不一致、取消、重加密/读回/提交前失败、写入/切换中断后的完整旧或新代次恢复、改后内容关联不变、旧备份旧口令/新库新口令、旧会话/包装拒绝及重新登记失败回退。
   验证 BASE-10 的错口令/截断/AAD/密文篡改、认证前明文拒绝、认证后非法 schema/内容拒绝、来源与目标不同口令/空目标、假 trusted 标记、来源替换/目标换代、锁定/取消/迟到；导出按 2026-10-10 用户决定验证同名确认、仅本次新建部分清理及明确的恢复回执。导入提交前保护旧库/设备材料，提交不确定按实际状态恢复。
   两测试消费者检查跨用途/目标/代次拒绝、后台 0/正数/默认与期限边界、宽限内回前台、锁屏/手动即锁、系统时间变化、迟到回调、超时设置缩短/延长及关闭竞态；重启只恢复设置，不恢复秘密会话。交付同一库契约供两个业务 task 接入。
7. 映射公共 AC 与 SSH 父 AC10 / Authenticator AC，更新领域文档、依赖/兼容/实际验证。设备/账号检查需当前授权；未运行不得标通过。

2026-10-10 剩余公共接口补齐：实现有界不可变 `SshBundleProposal` 和 `SshVaultAdapter.bundleRequest/commitBundle`，新增 SSH_BUNDLE_WRITE purpose，走共同 commitManifest；exact proposal 审批/旧对象CAS/最终引用闭包/SSH validator/会话与快照均在效果边界复核。没有正式 validator 时拒绝，包括删除最后一项 SSH。保留无关秘密/文件和材料绑定，拒绝隐式级联；不实现客户端 UI/SAF 导入目录、简化 OpenSSH parser 或真实连接。测试完整图新增/替换/删除、无关对象保留、越界/超限/悬空/环、私钥口令关联、审批/锁定/重放/取消及提交失败保护。

恢复审阅编排：新增独立 `SshRestoreReviewer`/不可变有界 review/ExactRestoreApproval/host consent 及 core-computed reviewBinding。只要 source 或 authenticated target 包含 SSH 就要求覆盖完整 SSH 对象的审阅；target临时manifest擦除，原目标口令要求保留。新增 commit overload含reviewBinding，TOTP-only旧路径可兼容，mixed旧bool无binding拒绝。Bridge/UI显示实际coverage/trust/conflict并传绑定（与新导出 owner 协调）；不挂假parser/空reviewer，不启用production mixed。测试partial coverage/超限/替换投影/错误binding/provider换版撤销/目标SSH被TOTP覆盖/取消/迟到及shared commit hook。

2026-10-10 用户确认导出行为：实现 password exportPreview → 单目录/单文件名 → 精确同名覆盖审阅 → exportCommit/Cancel 与终态回执。引擎将本次创建文件与预存旧对象严格分角色，stage 和 final 均写/close/读回核验，final 使用 createDocument 新 ID 避免直接截断原文件；覆盖采用随机旧 rollback 名及失败补偿，finalVerified 后旧清理失败保留 final。私有最小阶段记录支持未完成导出提示/用户重新授权同目录恢复，不存密码/明文库、不自动扫目录、不持久 tree grant。运行中 cancel/timeout/close 等清理终态后返回，不在主线程阻塞 I/O。故障矩阵覆盖创建复用旧 ID、改名/ID变化、碰撞/目标变化、写/close/读回错、旧改名后取消、postcommit旧删除失败/效果未知、cleanup/rollback失败、重启记录；UI展示对应位置及已完成/已清理/待恢复，不能误说无文件。

后续按实际项目命令执行 ./hako flutter analyze、./hako flutter test、Android lint/宿主测试及真实平台验证；当前仅文档链接/JSON/JSONL/diff 检查。依赖顺序为共享底座 → Authenticator 或 SSH，各任务独立最终审阅；父子结构不自动调度。

风险点为新公共密文 schema、系统认证/会话、覆盖事务和首次使用 UI。回退只关闭新入口/快捷材料，保留密文及无关数据，不改 Root/HFTP 或提供免验证恢复。

HOTP 的 schema/计数/发码/恢复/校准任务已移除。先在接口冻结前协调 SSH native 加密文件内存读取可行性探针，再完成底座验收，随后开始业务集成；不能据“底座先行”假设 native 文件访问已可用。当前批准包含探针与本地实现，实际结果另行记录。
