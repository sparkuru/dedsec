# 公共秘密库与认证实施检查

2026-12-23 按用户确认的 SSH 功能可用目标结项。[最终验收及保留限制](../../../../../design/verification.md#20261223-1008-close) 为归档依据。以下为原始要求与历史审核，未验证项保留原状态。

2026-12-23 [xagapro 独立候选与分项证据](../../../../../design/verification.md#20261223-xagapro)。修复候选 edc360fb… 同轮 36 项通过，转发 JVM 24 项通过。两跳、回环三类转发及混合恢复后登录通过。后续 [前台与设备凭据验证](../../../../../design/verification.md#20261223-xagapro-ui) 覆盖 1008-xaga-rig、1008-resume-ui 和 1008-quick-return。[开发板重连按钮复验通过](../../../../../design/verification.md#20261223-board-resume)，真实强生物与跨物理设备待验，未签收父任务。

## 2026-12-15 第五轮：独立结项前审核（无设备操作）

- **范围与授权**：作为独立审核方复核 10 个缺验证与 10 个综合承接子项；不重新实施已完成功能，不操作设备，不部署 APK，不连接真实服务，不改变产品实现或生产启用状态，不降低原始验收要求，不新建 task。
- **方法**：逐项追溯原合同（本任务 PRD、公共契约、父 AC9／AC10、综合验收 PRD／AC 矩阵／设备计划）、现有证据、对应源码／产物／平台。区分实际独立复验与对已有报告的独立审阅；第四轮设备原始日志不在本机，未声称重读或复验。
- **可独立核对**：`/tmp/opencode/round-final/`、`round-artifacts/`、`ctos-candidate-artifacts/` 的 APK SHA-256 与记录一致（arm64 候选 `e7403485…`／`41f6cc9b…`、arm64 普通 `5d84314d…`／`b8224150…`、x86 普通 `b0b05f96…`／`1b991f09…`、x86 候选 `0df107f9…`／`41f6cc9b…`、P2c 六包）；Flutter 日志 92 项通过、analyze 无问题。构建日志显示候选包显式传 `-PctosMixedRestoreCandidate=true`，普通包未传；`AppSecretsOwner.configure` 只在 `BuildConfig.MIXED_RESTORE_CANDIDATE` 为真时注册 `ctos-ssh` v1 reviewer／approval。JVM 1274 的 XML 已不在本地，按书面记录引用。
- **14.5 纠正为充分**：2026-12-14 平台验收已在 API28／29／34 执行真实 Flutter“复制验证码”并读回 `ClipData`（label `ctOS code`／`IS_SENSITIVE`／当前 RFC 码），2026-12-15 API30 TOTP 流程同样执行；矩阵此前未随该平台记录更新（该记录声明不改写全局统计，后续记录按 1／1 引用）。已归档 Authenticator 的“未验证”只属于其当时快照。
- **05.6／09.6／10.8**：候选实现与候选验收已完成（真实 owner／validator／reviewer／approval、真实 DocumentsUI、API28／29／30、arm64 开发板、改口令、中断源读取保持、提交窗口进程死亡后完整旧代次恢复）。普通构建正式启用是同一个发布决定，只在 09.9 计一次；跨设备／实际连接归 05.7／09.10／09.5。
- **06.4／10.5**：原合同部分已覆盖（API30 目标 ROM 的 SAF 本次授权／无持久 grant、真实 provider 六阶段、真实 DocumentsUI、API29 进程死亡／读取截断／事务恢复）；其他厂商 ROM、云 provider、权限撤销、其他 provider 为合同外兼容性扩展（E），不是归档门槛。
- **01.4／03.5／12.6**：仍缺强生物真机；最小场景见[平台验收](research/platform-compat-lifecycle-acceptance-20261215.md)第 13.6 节。API30 开发板有真实 Keystore 但无任何生物 feature，模拟器虚拟指纹不外推为强生物通过。
- **未发现**把 shape-only validator、注入 picker、fixture 中断或模拟器行为误记为真实硬件／真实 provider 通过的情况；各记录已分层说明。
- **修正统计**：74 充分／4 缺验证／0 实现缺口／10 综合承接／0 扩展／0 待决（缺验证：01.4、03.5、09.9 发布启用、12.6）。
- **结论**：P3 技术条件 Go；P3 执行授权尚缺（本轮无设备授权）；正式发布启用 No-Go。当前任务尚不具备独立归档条件，最小剩余为一次强生物真机最小流程与 09.9 的发布启用决定。未归档、未启动 P3。

## 2026-12-15 第四轮：arm64 候选回归、快捷重登记根因与恢复中断

- **授权与边界**：开发板 AIO-3568J（`192.168.9.14:5555`／API30／arm64／serial `2ab664ac1bada31e`）隔离用户 10；`lab-aio` API29 专用模拟器（`android-10`，合成 PIN `1234`）。只用 fixture、合成口令与数据；未清除现有用户数据、未修改任何锁屏凭据、未使用真实账号/秘密/服务。开发板结束后切回用户 0 并卸载 fixture；API29 实例恢复停止。API30 模拟器由另一会话占用，未触碰。
- **测试源码变更（产品源码未改）**：`AppSecretsUiFlowTest` 的快捷重登记断言、截断源读取测试、进程死亡窗口与恢复验证、真实 DocumentsUI 行结构回退；`SshImportFixtureProvider.awaitOpened`。完整 diff 只含这两个测试文件。
- **快捷重登记根因**：测试在嵌套快捷表单后等待 `本设备快捷解锁已开启。`，但设置页实际显示父操作回执（`秘密库已创建。`／`主口令已更换，旧备份仍使用旧口令。`）；辅助方法又用“wrapper 存在且会话解锁”判定完成，创建后会话本就解锁，改口令后则按设计锁定。失败时可见文本为设置页，开启表单已返回。不是产品、异步交互或平台缺陷；断言未放宽。
- **BASE-11.4／12.5 闭环**：API29 `freshFixtureSecureQuickRekeyFlow` **OK (1 test)** 19.208 秒，4 次系统 PIN：首次登记、首次快捷解锁、改口令后再登记、新 wrapper 快捷解锁。11.4、12.5 转 **1 充分**；API30 虚拟指纹 Keymaster `getAuthToken -3` 仍记入 12.6 环境限制。
- **arm64 候选回归**（fixture 主 `e7403485…`／测试 `41f6cc9b…`）：`MixedRestoreOwnerTest`、`mixedRestoreProductionOwnerFlow`、`mixedRestoreRealPickerBackFlow`、`mixedRestoreRealPickerSelectFlow`、`mixedRestoreEmptyTargetFlow`、`mixedRestoreNonEmptyTargetFlow`、`mixedRestoreTotpOverSshTargetFlow`、`mixedRestoreProductionValidatorCoreFlow -e ctosRealValidator true` 八项均 **OK (1 test)**（13.473／42.020／5.855／19.240／24.358／83.008／39.116／32.631 秒）。arm64 普通 fixture 的同一 owner 测试仍断言混合 preview 被拒绝。
- **API29 恢复与中断**：候选 owner **OK** 2.023 秒、生产 UI 入口 **OK** 24.773 秒；`VaultStoreTest` **OK (4 tests)**、`VaultExportJournalTest` **OK (9 tests)**；截断源读取后目标密文/快捷材料保持 **OK** 8.264 秒；import commit 约 200 ms 后进程被杀，重启只恢复完整旧代次且旧口令可认证。
- **完整检查**：`:app:testReleaseUnitTest` **1274 项，0 失败/错误/跳过**（公共库十类 **200**，`VaultStoreGuardTest` 另 1）；Flutter 三份 **92 项通过**；`flutter analyze` 无问题；`:app:lintRelease` **0 errors / 3 既有 warnings**。
- **未覆盖**：强生物/硬件 Keystore、目标板真实锁屏/Doze、真实 SAF 授权撤销与云 provider、跨设备/实际连接（P3／综合验收）、正式发布启用决定。任务保持 `in_progress`，未归档。

## 2026-12-15 第三轮：BASE-13 收尾与真实硬件验收范围

- **授权与边界**：只用 `lab-aio` 专用模拟器（API34，随后 API28／API29；API30 由另一会话占用，未触碰）、合成 PIN／口令与测试标记；未操作开发板、个人设备或真实用户数据。测试构建为 x86_64 专用 `-Ptarget-platform=android-x64`，产品 ABI 与发布产物未改。
- **仅测试改动**：`SecretsPlatformTest` 新增当前源码上的真实 DocumentsUI `ACTION_OPEN_DOCUMENT` 往返（picker 覆盖时保持保护、BACK 返回后恢复、释放后清除）和具名阶段逐帧截图矩阵（含最近任务）。无产品代码变更。
- **实际结果**：API34 SAF 往返 **OK (1 test)** 4.757 秒；API34 阶段矩阵 **OK** 14.802 秒；API34 TOTP UI 流程＋连续截图 **OK**，205 帧，40.021 秒；API28 TOTP＋截图 **OK**，376 帧，41.058 秒；API29 阶段矩阵 **OK** 9.436 秒。API29 TOTP 在截图负载下因测试输入断言失败，去掉截图循环重跑 **OK** 33.109 秒，判为时序波动而非产品缺陷。
- **逐帧结论**：所有受保护阶段截图均为黑帧（无应用内容）；只有保护建立前的启动器／工作台、系统权限对话框和保护释放后的工作台可见。API34 最近任务保护卡空白；API29 对比不可区分，记不可观测。转场首帧存在截图管线单帧延迟，方向安全。
- **BASE-13.2／13.3**：均转 **1 充分**（13.3 限原合同内；其他 ROM／不安全显示仍为扩展项 E）。证据见[平台验收](research/platform-compat-lifecycle-acceptance-20261215.md)第 13 节。
- **真实硬件最小清单**：01.4、03.5、12.6 的原始 AC、已有证据、所需能力、最小场景、可复用项与待授权设备已逐项收敛（同上第 13.6 节）；StrongBox attestation、所有厂商 ROM、所有认证硬件型号不作为默认归档门槛。
- **剩余阻塞**：强生物与硬件支持的 Keystore 真机（01.4／03.5／12.6）、12.5 设备重登记换版、生产混合恢复挂载决定与 05.6／09.6／09.9／10.8、综合验收承接项。任务保持 `in_progress`，未归档。

## 2026-12-15 P2c：候选接入、真实 owner 回归与 API28 guard 修复

- **授权与边界**：用户确认 P2 隔离验收结束，授权候选接入与回归，不授权正式发布／分发／真实用户启用；D1–D4 不变，不新增用户实验开关。只用 `lab-aio` 隔离模拟器与合成数据；未操作开发板／个人设备，未改锁屏凭据。API30 用于候选路径，API28 用于兼容性，API29 被另一会话占用未触碰。
- **候选边界**：`ctosMixedRestoreCandidate=true` → `BuildConfig.MIXED_RESTORE_CANDIDATE`；`AppSecretsOwner` 只在为真时注册 `ctos-ssh` v1 的 `SshManifestRestoreReviewer`＋`SshRestoreApproval`。普通构建恒为 false，`./hako current`／发布路径不传该属性。候选挂载是构建输入，不是用户开关或测试放行；实际审阅、管理认证、覆盖确认和失败保持合同不变。
- **产物**（SHA-256）：arm64 普通 `5088379723531e1460c3d287541aa354c5b8a98fac7fe39253800793e8489e55`；arm64 候选 `021f878eeef9f4e60a1e901240735ddb590a1d8a235e44ab0e71e8aa0c614dbb`（两者均未安装／运行）；x86 fixture 候选主／测试 `64583e84…`／`5fa4225a…`；x86 fixture 普通主／测试 `a2b65e2a…`／`e2ffb0c1…`。
- **API30 候选 fixture**：`MixedRestoreOwnerTest`、`mixedRestoreProductionOwnerFlow`、`mixedRestoreRealPickerBackFlow`、`mixedRestoreRealPickerSelectFlow` 均 `OK (1 test)`。真实 owner、真实 validator（无文件 manifest）、真实 reviewer／approval；真实 DocumentsUI 的 BACK 返回和文件选择均通过。
- **普通构建边界**：同一 `MixedRestoreOwnerTest` 在普通 fixture 上 `OK (1 test)`，混合 preview 被 `VAULT_SSH_REVIEW_REQUIRED` 拒绝且目标密文不变。
- **API28 产品缺陷与修复**：首跑 `MixedRestoreOwnerTest` 在 import 最终 guard 以 `VAULT_CHANGED` 失败。API28／29 `AtomicFile.startWrite()` 直接写 base，旧代次在 `.bak`；原 `guardRead()` 只读 base。修复 `VaultStore.readableGuardFile()` 优先 `.bak`、否则 base、从不读 `.new`；新增 `VaultStoreGuardTest`；API28 重跑 `OK (1 test)`，API30 复跑 `OK (1 test)`。API29 未实测。
- **BASE-11.4／12.5**：`freshFixtureSecureQuickRekeyFlow -e ctosSecureQuickRekey true -e ctosEmulatorPin 1234` 未通过。快捷 wrapper 观察到已持久化且会话解锁，但 Flutter 回执未出现、页面仍在开启表单，后续快捷解锁／改口令／再登记未完成；不记通过。11.4 保持 2，12.5 保持 2。
- **完整检查**：`:app:testReleaseUnitTest` **1274 项，0 失败/错误/跳过**；`:app:lintRelease` **0 errors / 3 既有 warnings**。
- **未覆盖**：arm64 候选包运行、强生物／硬件 Keystore、目标板真实锁屏／进程死亡／Doze、API29 恢复、恢复中进程死亡、跨设备与实际连接。正式发布仍为 No-Go；任务保持 `in_progress`，未归档。

## 2026-12-15 P2 收尾：11.4／12.5、AtomicFile/Bridge 影响与生产挂载决策

- **授权与边界**：只使用 API30 专用模拟器（`android-11`，合成 PIN，虚拟指纹）与合成数据；未修改真实用户或开发板锁屏凭据。生产 `AppSecretsOwner` 保持不挂载，未连接真实 SSH，未进入 P3。
- **JVM**：完整 `:app:testReleaseUnitTest` **1271 项，0 失败/错误/跳过**，公共库十类 **200**（SshRestoreTest 26、Reviewer 5、VaultTest 44）。新增 `VaultTest.rekeyClearsQuickAndAllowsFreshReenrollment`：改口令清旧 wrapper、锁定，新口令解锁后写入不同新 wrapper。
- **AtomicFile／Bridge 影响**：`c802c32` 的 `guardRead()` 修复由 `SshRestoreTest.finalGuardReadKeepsPendingAtomicWrite` 及当前 26 项恢复套件覆盖；`c5ceecb` 只处理 worker 关闭后的迟到清理提交，不改变恢复的预览/提交/读回语义，其设备回归由[平台验收 20261215](research/platform-compat-lifecycle-acceptance-20261215.md) 记录。
- **BASE-11.4／12.5 设备部分**：API30 模拟器上虚拟指纹认证被系统接受，但 Keymaster `getAuthToken failed: -3` 使 quick wrapper 无法持久化；三次重试与一次重启仍复现，BiometricPrompt 期间 uiautomator 无节点、PIN 回退不可自动驱动。11.4 保持 2；12.5 保持 2 但范围收窄。MR-40 的 D-EMU／API30 手动成功证据保留，不因本轮环境失败降级。
- **生产挂载决策**：候选构建挂载 **Go**（先取得生产路径证据，避免循环依赖）；生产发布启用 **No-Go**（候选真实 picker 混合恢复、11.4／12.5 设备重登记、API28/29、跨设备/实际连接未完成）。完整 A–E 决策表见[混合恢复收敛](research/mixed-restore-product-convergence-20261214.md)第 13 节。
- **未覆盖**：混合恢复的真实 picker、API28/29 恢复、恢复中的进程死亡/Doze、跨设备恢复与实际 SSH 连接、强生物/硬件 Keystore。任务保持 `in_progress`，未归档。

## 2026-12-15 第二轮：BASE-03.7 决定与剩余平台项

- **BASE-03.7 决定**：用户确认方案 B。正式合同：活动请求期间重复提交 `BUSY`；已终态 requestId 再次提交 `PARAMETERS`；原请求至多一次终态完成；不实现结果复用、请求合并或额外缓存。同步 PRD、design、本文件与证据矩阵；现有实现与测试保留，产品代码不改。
- **实例协调**：API30 被另一 agent 会话用于手动快捷认证，立即让出并改用空闲 API34；未停止或清理对方实例。
- **新增实测**：API30 生命周期套件 `OK (11 tests)`（34.981 秒）；API34 平台＋生命周期套件 `OK (18 tests)`（48.478 秒，3 项按条件跳过）；API34 前台延迟执行外部驱动测试 `OK (1 test)`（3.381 秒，虚拟指纹成功后不执行、回前台后恰好一次完成）。
- **锁定边界**：框架实际进入生物 lockout 后，因产品允许 `DEVICE_CREDENTIAL`，`BiometricPrompt` 回退 PIN 而不向应用投递错误。错误码映射已提取为纯函数并由平台测试固定；不声称强生物通过。
- **BASE-13.2 矩阵**：路由替换、嵌套对话框、迟到／未知 owner、后台保持、继承 owner、锁库、最近任务与截图保护已覆盖；当前源码 SAF 返回和逐帧转场仍缺。详见[平台验收](research/platform-compat-lifecycle-acceptance-20261215.md)第 12 节。
- **分类**：03.4 转充分；03.7 转充分。矩阵 **64／10／4／10／0／0**。
- **硬件边界**：强生物与硬件 Keystore 为真实硬件项；其他厂商 ROM、不安全显示、TEE／StrongBox attestation 为合同外扩展；目标板锁屏／进程死亡与 Doze 由综合验收承接。
- 任务保持 `in_progress`，未归档。

## 2026-12-15 P2b：混合恢复 arm64 开发板补充验收

- **授权与边界**：用户指定 AIO-3568J `192.168.9.14:5555`（Android 11／API30／arm64-v8a／userdebug）的隔离用户 10。只用 fixture 与合成数据；未清除现有数据、未修改锁屏凭据、未使用真实账号/私钥/服务、未连接外部 SSH。生产 `AppSecretsOwner` 保持不挂载。
- **产物**：fixture 主 APK `d95abc0f…`、测试 APK `2f86a96a…`，`-Ptarget-platform=android-arm64 -PctosSecretsUiFixture=true`；证书 `8d36c8be…`；源码 `c900ae8`＋仅测试文件改动。
- **真实 validator（arm64）**：`mixedRestoreProductionValidatorCoreFlow`＋`ctosRealValidator=true`，真实 `SshPasswordManifestValidator` 与完整 password profile；`OK (1 test)` 32.6 秒。错误来源口令/取消保持目标，提交后完整 manifest 一致，旧目标口令拒绝，非空混合库改口令保留 2 文件/1 account。
- **真实 DocumentsUI**：`freshFixtureEndToEndFlow` `OK (1 test)` 131.9 秒，真实 picker 导出/导入/同名覆盖/取消/双口令。
- **混合 UI（shape-only validator）**：空目标／非空目标／TOTP 覆盖 SSH 目标分别 `OK (1 test)` 24.6／81.7／39.0 秒；metadata、文件级信任说明、取消保持、提交与改口令通过。
- **阻塞**：BASE-11.4／MR-40 快捷重登记需要安全锁屏凭据；隔离用户 10 没有凭据，且本轮未授权创建/修改，未执行。
- **未覆盖**：混合恢复的真实 picker 交互（本轮真实 picker 只在纯 TOTP 流程）、跨设备恢复与实际 SSH 连接（P3／综合验收）、强生物、API28/29、真实锁屏事件/Doze。生产混合仍未启用，任务保持 `in_progress`，未归档。
- **记录**：[verification P2b](../../../../../design/verification.md#20261215-mixed-restore-arm64)、[混合恢复专项](research/mixed-restore-product-convergence-20261214.md) 第 12 节、[BASE 矩阵](research/base-ac-evidence-matrix-20261214.md)。证据日志 `/tmp/opencode/ctos-arm64-*.log`。

## 2026-12-15 平台补齐：API30 生命周期、系统认证与进程死亡

- **授权与边界**：继续使用 `lab-aio` 专用 Android 模拟器；只操作 `android-11`，未占用其他会话实例，未操作开发板或个人设备。合成 PIN／口令，生产库与账号未触碰。
- **环境问题（非产品）**：API30 模拟器在 Impeller 渲染下 qemu 宿主 RSS 涨到约 37 GiB 并被内核 OOM killer 杀死；以测试 Intent 的 `enable-impeller=false` 启动后稳定在约 2.8 GiB。只改测试启动参数，不改产品 manifest／渲染。
- **虚拟指纹**：`lab.sh` 禁用 `adb emu`，通过模拟器控制台 `finger touch 1` 完成设置中的指纹登记并驱动 `BiometricPrompt`。虚拟硬件，不代表强生物。
- **实际结果**：`AppSecretsLifecycleTest`＋`SecretsPlatformTest` **OK (13 tests)**（40.926 秒，2 项按条件跳过）；`TotpUiFlowTest#freshFixtureTotpUiFlow` **OK (1 test)**（39.509 秒）；`AppSecretsUiFlowTest#freshFixtureManualSecureQuickAuthenticationFlow` **OK (1 test)**（26.431 秒，真实 `BiometricPrompt` 开启＋解锁）；`am kill` 后重启为“秘密库已锁定”、后台秒数 7 恢复。
- **新增测试（仅测试）**：`AppAuthentication` 并发 BUSY、终态恢复、取消、120 秒超时回调、迟到回调、Activity 销毁、单次完成；Bridge 重复 `requestId`（活动期 BUSY／终态后 PARAMETERS）；快捷关闭并发 BUSY 与取消。
- **分类**：03.6、08.3、08.6 转充分；03.4、12.5 剩余分支收窄。公共库 JVM 十类 **199 项** 通过。
- **未覆盖**：强生物与硬件 Keystore、目标板真实锁屏、13.2／13.3 完整矩阵、03.7 合同措辞仍待用户决定。任务保持 `in_progress`，未归档。
- 详见 [research/platform-compat-lifecycle-acceptance-20261215.md](research/platform-compat-lifecycle-acceptance-20261215.md)。

## 2026-12-14 P2：混合恢复隔离设备验收（API30 模拟器）

- **授权与边界**：用户指定 `lab-aio` `/opt/android-qemu/` 的隔离 AVD 与本任务设备验收；只用专用测试实例和合成数据，不操作开发板、个人设备、真实账号。生产 `AppSecretsOwner` 保持不挂载，未改生产启用状态。
- **环境与产物**：Android 11／API30／x86_64 AOSP userdebug（Emulator 37.3.10.0）；fixture 主 APK `3f6f942f…`、测试 APK `7e834aae…`，`-Ptarget-platform=android-x64 -PctosSecretsUiFixture=true`。设备临时 PIN 仅用于系统身份确认场景。
- **分层**：x86_64 不能加载 arm64 OpenSSH，fixture validator 为 shape-only；`SshManifestRestoreReviewer`／`SshRestoreApproval` 为真实产品类。AOSP DocumentsUI 无法从 accessibility 点击目录行，故用 `ActivityMonitor` 只替换 picker 启动结果；之后读取、预览、确认、提交、持久化为产品代码。
- **通过场景**：`mixedRestoreNonEmptyTargetFlow`（错误来源口令保持、预览取消保持、确认后完整内容一致、旧目标口令拒绝、非空混合库改口令）、`mixedRestoreEmptyTargetFlow`、`mixedRestoreTotpOverSshTargetFlow`（目标 SSH 移除行可见、取消保持、确认后仅 TOTP）、`mixedRestoreNonEmptyTargetFlow` + `ctosMixedQuick=true`（导入后真实系统 PIN 快捷重登记，MR-40）。最终 APK 上四项均 `OK (1 test)`。
- **产品缺陷与修复**：import 最终 guard 在 `AtomicFile` 写事务中通过 `AtomicFile.openRead()` 读库；API30 实现会删除 pending `.new`，导致 rename 失败并返回 `VAULT_IO`。修复：`AppSecrets.Store.guardRead()`（默认 read）＋`VaultStore.guardRead()` 直接读 base；import 使用 `unchangedGuard()`。JVM 回归 `SshRestoreTest.finalGuardReadKeepsPendingAtomicWrite` 在变异回退时失败。该缺陷影响所有恢复导入，不只是混合。
- **检查**：全 Android JVM **1270 项，0 失败/错误/跳过**（公共库十类 **199**，SshRestore 26）；`:app:lintRelease` 无本轮警告；Flutter 源码未改，不重复 92 项。
- **未覆盖**：真实 arm64 validator、真实 picker 交互、强生物/真实锁屏事件、跨设备与实际 SSH 连接、API28/29。生产混合仍未启用；任务保持 `in_progress`，未归档。

## 2026-12-14 P1：混合恢复 D1–D5 确认与 metadata／approval 实施

- **产品决定**：D1 混合恢复为本版目标但验收前生产不挂载、无用户实验开关；D2 文件级 `TRUST` 审阅并明示粒度；D3 显式 `KEY_BINDING`／`ACCOUNT` coverage、最小必要非秘密字段；D4 沿用现有预览页与确认、有界 native approval；D5 设备验收留 P2。正式记录见 [收敛文件](research/mixed-restore-product-convergence-20261214.md) 第 6 节、[BASE 证据矩阵](research/base-ac-evidence-matrix-20261214.md) 第 5 节及 [公共契约](../../../../../design/app-authentication.md)。
- **实现**：`SshRestoreReview` 增加 metadata coverage kind 与域分隔摘要；`SshManifestRestoreReviewer` 生成来源/目标完整 metadata 行及变化/移除冲突；新增有界 `SshRestoreApproval`；`AppSecrets.preview` 不再在 reviewer 前笼统拒绝 metadata，完整性由 core 的期望集合相等、重复/绑定核对和 reviewBinding 承担。metadata 行不含口令、私钥、种子或低熵秘密摘要。
- **MR 状态**：MR-04、MR-07、MR-09、MR-28、MR-34 从待决/待补变为 JVM/Flutter 定向证据（设备未验）；MR-38 文案限制继续有 widget 断言；MR-40、MR-41–43 仍需设备或综合验收。
- **实际验证**：`./hako flutter analyze --no-pub` 无问题；三份 Flutter 测试 **92 项通过**；定向 JVM `SshRestoreTest 25`／`SshManifestRestoreReviewerTest 5`／`VaultManifestLifecycleTest 25` 通过；完整 `:app:testReleaseUnitTest` **1269 项，0 失败/错误/跳过**（公共库十类 **198**）；`:app:lintRelease` **0 errors / 3 既有 warnings**。
- **生产状态**：`AppSecretsOwner` 仍未调用 `attachSshRestoreReviewer`，mixed 导入保持 fail-closed；没有用户开关、测试后门或特殊放行。未运行设备 SAF 混合恢复、跨设备、快捷重登记、API28/29、强生物、真实锁屏/进程死亡或 Doze。任务保持 `in_progress`，未归档。

## 2026-12-14 结项审计：BASE-01–15 证据矩阵

- 逐项审计落入 [research/base-ac-evidence-matrix-20261214.md](research/base-ac-evidence-matrix-20261214.md)：88 个子项行，分类为 55 充分、16 缺验证、3 实现缺口（同一根问题：生产混合恢复未挂载）、10 综合承接、0 扩展、4 待决。分类按子项，不代表整个 BASE 通过。
- 当前快照实跑：公共库 **190 JVM**（Vault 43／Session 21／Operation 4／Manifest 28／ManifestLifecycle 25／ExportTransaction 26／ExportWriter 5／Restore 18／Reviewer 4／Bundle 16），0 失败/错误/跳过；Flutter **92 项**（secrets_ui／settings_navigation／authenticator），全部通过。`AppAuthentication.java` 与诊断测试 SHA-256 仍等于 2026-10-12 设备冻结值。
- 生产恢复 reviewer 仍未挂载（`AppSecretsOwner` 只挂 validator）；选项 C 未获用户产品决定；含 keyBindings/accounts 的清单仍被 `requireReviewedMetadata` 拒绝。没有擅自改变恢复、覆盖或信任语义。
- 未归档：API28/29、强生物、真实锁屏/进程死亡、非空混合设备恢复等原合同关卡仍缺验证。任务保持 `in_progress`；本轮无产品源码变更，未重跑设备或 lint，未提交/归档。

## 2026-12-14 混合恢复专项：合同收敛、安全审阅与验收准备

- 不重新展开 BASE-01–15 审计；专项文件为 [research/mixed-restore-product-convergence-20261214.md](research/mixed-restore-product-convergence-20261214.md)，含 D1–D4 逐项结论、最小 v1 范围、43 行验收矩阵（MR-01–43）、证据复用范围、剩余用户决定、P0–P4 阶段与 BASE-05/09/10 闭环剩余工作。
- D1–D4 均未获用户确认，因此未挂载 reviewer、未新增 metadata 投影、未实现生产 approval，也未改变恢复/信任/覆盖授权语义。建议为：验收前生产不挂载（默认关闭，无用户可见实验开关）、文件级信任 v1、metadata coverage 行、沿用现有预览页并有界复核 approval。（P1 后续已由用户确认并实现，见本文件顶部。）
- 非敏感工作已直接完成：恢复审阅展示分组并解析冲突对象为类型/路径，明确文件级信任限制，仅有来源信任记录时才显示该列表；补充 SSH 审阅与信任确认的拒绝文案；`SshManifestRestoreReviewer` 的 `Map.of`/`List.of` 改为 API28 兼容集合。
- 实际验证：`./hako flutter analyze --no-pub` 无问题；三份 Flutter 测试 **92 项通过**；完整 `:app:testReleaseUnitTest` **1264 项，0 失败/错误/跳过**，其中公共库十类 **193 项**（SshRestoreTest 21、Reviewer 4）；`:app:lintRelease` **0 errors / 3 既有 warnings**。未运行设备 SAF 混合恢复、跨设备、快捷重登记或其他平台关卡。
- 任务保持 `in_progress`；未归档、未提交、未做设备操作。

## 2026-10-12 用户确认与阶段成果提交

用户在修复安装与真实快捷认证交付后回复“效果可以；提交所有相关 task 文件”。本轮授权提交公共底座实现/测试/spec/design，以及四个相关task的规划/研究/验收文件；不推送、不改变设备或未完成AC。沿用前轮冻结源码与实际检查结果，提交前补做范围、凭据/产物、JSON/JSONL及diff复核；底座active/in_progress，Authenticator、SSH父/客户端仍planning，不归档。

## 2026-10-12 恢复：安全锁屏真实快捷认证

- 当前授权目标192.168.9.14:5555 / AIO-3568J Android11 API30；用户已设置安全锁屏并授权自行继续测试。凭证只用于当前UI，不进入文件/记录；不改系统安全设置、真实账号或已有库内容。
- 原Cipher在系统认证前updateAAD；移动同一materialBinding至成功认证、执行加密前guard/epoch/deadline之后及doFinal之前，保留CryptoObject与认证参数以及后续持久化检查。新增固定独立UID诊断，公开能力/初始化/自身资源读取分开，初始化返回不冒称认证通过。原ROM具体异常未直接捕获，AOSP11缓存机制及同板红绿支持判断。
- 同一未变手动E2E旧实现登记失败100.698秒；修复后run290a2d3e-17e5-4ce3-9bac-afe3e69a7a3e **1项95.811秒通过**、0失败/跳过，真实登记包装、快捷解锁并认证解密未变空库、关闭取消/错口令保护、正确关闭/alias清理及主口令回退。独立reviewer读取原始日志，排除连续日志中历史run；无源码残项。
- 106 JVM实际重新执行全绿、analyze无问题、正常/fixture lint0错误3既有警告、instrumentation编译及APK验签通过。Flutter本轮未改未全量重跑，最新154为10-11结果。两轮ownstate诊断分别0.035/0.036秒；失败先核清再卸载/重建UID，成功后无未决journal/包装/授权/进程，两个fixture包已精确卸载。
- 主包 **71d00e7cab8460f3bd93e87f6dc6e8ccf2a3a58b2245f73a149791c586b6bcef** 已install-r并读回一致，UID10131保持。现有库正常UI开启快捷及锁定后快捷解锁成功，结束已锁定/快捷已开启，口令/内容未重建或更改；这是公开UI证据，不是已有密文内容私有读回审计。
- 成功快捷的本板API30凭证分支关卡已补齐；生物/API28/29、真实锁屏事件/进程死亡、非空混合及其他平台/业务关卡仍开放，不把整个BASE-03/12或任务标完成，不开始两个业务。active/in_progress，未提交/归档/dist替换。完整 [验证](../../../../../design/verification.md#2026-10-12-安全锁屏开发板快捷认证修复与实测)。

## 2026-10-10 继续任务：本地效果边界修复

- 恢复已有 `in_progress` 任务的当前指针；用户明确“暂时没有，先继续本地工作”。本轮没有设备访问、安装或安全设置操作，历史配置 B 结果仍按当时包解释。
- 新增两项回归，在原实现上均失败：typed mutation 在存储最终 guard 前到达操作期限仍提交；SSH 最后一次 host-key gate 使会话失效后仍释放凭据。已补最终 `clock.now() >= operation.deadline` 拒绝，并把 credential/private-key 最后 gate 放进 core，在 clone 后、`protectedEffect` 前运行，再向 receiver 释放。锁定/取消/恰好到期六场景拒绝，clone 均在 `finally` 擦除。
- 修复后实际 **106 JVM**（Vault37/Session7/Writer3/Bundle16/Restore17/Export26），0 failure/error/skipped，XML 2026-10-10T09:46:11–37Z；Flutter analyze 无问题、**138 全量测试**重新执行通过。Android lint 当前 **0 errors/3 warnings**（QueryPermissionsNeeded/AndroidGradlePluginVersion/DataExtractionRules），此前5项是历史报告。主 agent 独立核对红灯日志、源码顺序、XML、lint及Flutter终态。
- 增加显式手动安全锁屏夹具 `AppSecretsUiFlowTest#freshFixtureManualSecureQuickAuthenticationFlow`，实际独立UID release UI/Bridge/Owner 路径；仅 `ctosManualSecureQuickAuth=true` 且已有安全锁屏、fresh vault/journal/marker/alias 时启动。真实系统登记/解锁由人完成，等待只读自身包装和会话，不遍历/输入/记录系统凭证节点；关闭时取消/错口令保护、正确关闭和异步alias清理、口令回退/会话密钥认证空manifest均设断言。只有编译/源码审阅，不计认证成功；未来命令及产物见 [验证记录](../../../../../design/verification.md#2026-10-10-继续任务本地效果边界修复与手动认证夹具)。
- 最终fixture两APK打包12秒、正常instrumentation编译7秒通过；fixture main `61c49cb4…` / test `8be2cd33…`，v2同证书与target包核对通过，UI test SHA `05b7a759…`。opt-in fixture lint另跑12秒、0 errors/3 warnings。主agent独立核对最终源码/两包SHA、完整验签/target、构建日志；未运行任何instrumentation/真人认证。
- 日志 `/tmp/ctos-secrets-check-{red,android}.log`、`/tmp/ctos-secrets-check-flutter-{analyze,full}.log`，持久契约已更新 [宿主spec](../../../../spec/backend/app-secrets.md)。成功认证/API28/29、真实进程死亡及业务联合关卡仍开放；任务in_progress，未提交/归档或替换dist。当前源码已变化，原安装ca85包不包含本轮修复。

## 2026-10-10 配置 B 追加：Bridge 与独立 UID UI

- Bridge关闭/自身计时/迟到picker及0秒后台失效预览清理修复，独立review通过；保留fresh locked epoch请求。修复后实际104 JVM、analyze/35定向通过，lint0错误/5既有警告；此前未变138全量未重跑。
- 主 `ca85ec00dd7eb737454d4380e03fc6c6ae45343e3faac9fc68ab77b372116f3e` 与测试 `577d54687631df40bc40b8d70ca08944aa7c83a2fb7f3177910365d2556a1757` 编译/v2同证书/安装读回一致。B真HOME/返回等6项53.408秒通过；直接旧回调、队列排序注入和core重建另标，不称真实锁屏/kill/生产SSH。
- own6套文件/设置仅在workers退出后由targetUID精确清理，默认测试包已卸载。正常Main Root自动启动和模块alias维护如实记录；生产公开库missing/快捷不可用未启用/后台30前后保持。完整 [报告](research/bridge-lifecycle-config-b.md)。
- 显式独立包im.majo.ctos.secretsfixture/.test实际UID10142/10143，只关闭自身Root自动启动；主fixture f358不变。probe894导航/取消1项4.123秒及a7c7真实管理1项29.272秒分版记录。最终83e/9e源码审阅、编译10秒/v2同证书/设备读回一致，完整实际release Flutter/Main/Bridge空库E2E **1项235.79秒通过，0失败/跳过**：管理、新导出/同名取消/覆盖、双方错误口令/取消恢复及确认后fresh UUID/gen1/nonce/完整认证manifest相同、旧目标口令拒绝/来源实际UI解锁。全部阶段连续原始TAG保存；test内精确回收与独立readonly0.175均通过，外部文件/空叶目录/授权及两fresh fixture包已清理。生产ca85/UID10131读回一致，公开missing/快捷不可用未开/后台30保持。历史失败、一次被拒绝的额外备份留档及安全收窄、只读诊断均分别说明，不合并计数；完整 [报告](research/flutter-ui-config-b.md)。
- 主ca85已替代下节a309保留安装，历史17平台/真实provider六阶段仍属于原包；不合并为当前全部重测。成功认证/API28/29/未测SAF故障和两业务联合验收仍开放，任务in_progress，未提交/替换dist/归档。
- 最终主agent独立读完整235.79秒JUnit结果、全部连续stage、安装/设备读回/UID、独立readonly及卸载/精确文件和权限清理收据，并查看生产设置图。14项源码SHA保持、冻结UI报告SHA匹配；23 Markdown/203本地目标、4 task JSON/8 JSONL及引用路径有效，diff检查通过。Session12用`--no-commit`记录且明确任务仍in_progress，不把本轮验证通过写成公共底座全部验收。

## 2026-10-10 配置 B 追加：路径 ID 与真实目录

初轮设备验证后继续真实存储 provider 检查，发现并修复 journal 将历史 original 路径 ID 与当前 final 混淆，以及已删除对象角色引用未消费的问题。现仅有 distinct rollback/阶段/名字/元数据证据时允许历史路径 ID 复用；当前 stage/final/rollback 仍不得别名。删除角色需确认不存在并持久确认移除，未确认 final 移除时不恢复旧路径；恢复旧文件后保留实际 returned ID/version 直到历史角色消费确认；已验证 final 永不被回收。

- 源码 owner 与独立 reviewer 冻结 4 个生产/回归文件、3 个真实 picker/test 文件；主 agent 核对两份源码签名全部一致。
- Android JVM/lint/testcompile 退出 0、36 秒，XML 04:30:42–56Z：**104 JVM、0 failure/error/skipped**，26 项 ExportTransaction 含 3 个路径复用/持久失败/重启回归；Journal instrument 由 5 增至 9，含 14 个非法状态负例/4 个合法阶段及恢复，不将子场景计为独立 tests。lint 0 errors/5 既有 warnings；Flutter 源未变，不重复已通过的 138 全量。
- 新主 APK **`a309bd9d46393af5dacc6eced11577f36f85ce60911cffcabc5f016e1db3dd9f`**、平台测试 APK **`cb829f963d8cc42235829a85277dfdcdbdcab2ae8cd6834c9a938fb473f3427f`** 构建/v2 签名、配置 B 安装读回一致，证书不变，主构建 15.3 秒/32.2 MB。**17 组合实跑通过，32.066 秒，无失败/跳过**。
- 真实 picker fixture 在测试 APK 中，authority/本轮 UUID 叶目录/固定目标包严格校验、nonce/release ACK/有界 lease、exact 临时 grant 撤销；独立 VaultStore/真实私有 Journal/实际 ContentResolver，未启动 MainActivity/Owner/Bridge/Auth/Keystore。首跑跨 UID 匿名 ResultReceiver 类反序列化崩溃发生于导出前；修为 framework base Parcelable/known path marker，增加 target UID 撤权兜底。修订 APK **`b7c90f2b700a47b0ea0de39ca092fa07832677c3716435d7aed7a3e87c403021`** 验签/安装读回一致，**真实 provider1 六阶段通过，59.838 秒**；首次/拒绝/确认/取消及两种中段写入主动注入失败的实际清理/旧内容恢复均通过，真实 `path_id_reused=true`。17 项 source 未变，不重复；独立撤权/元数据 preflight1 0.055 秒单列诊断。
- 真实测试自身 cache/Journal/marker、exact tree grant/release ACK、空外部叶目录和临时 XML 已清理；只保留本轮新建 ctOS 空 parent。唯一旧 crash 加密缓存经主会话根据唯一 producer/时间/canonical 固定结构确认归属，strict UUID/217bytes/mtime/header/wrapper0 双检后 exact 删除与回读。清理辅助包 `c4e8170ed0e053fefa3e5a82efef94015f25e7ae1ded47b3775923fbcf3a9cc5` 编译/lint/v2签名/安装读回一致，cleanup1 0.06 秒通过；preflight1/cleanup1 均单列诊断，不计17+真实1验收。测试包已卸载、pm path/fixture grant/外部 exact grant 为空，主a309保留。
- 真实 native/provider 六阶段不替代生产 Flutter 导出口令全流程、真正进程死亡/云端/权限撤销中断或全部 BASE；无锁屏 B 仍不能验证成功快捷认证，API 28/29、生产会话及正式 SSH 接入待验。完整证据见 [设备记录](research/device-config-b-validation.md)。
- 最终主 agent 独立核对 XML104、17/真实1/cleanup1 日志、各包设备读回哈希、7项冻结源签名并查看真实 picker/初轮隐私图片；29 Markdown/217本地目标和4 task JSON/JSONL有效，diff检查通过。Session11以 `--no-commit` 记录；未提交/归档，待用户已有锁屏设备信息。

## 2026-10-10 配置 B：实际设备检查

用户指定配置 B，授权当前 APK/测试包安装和隔离验收；唯一目标 `192.168.9.14:5555` 当前核对为 T-CHIP AIO-3568J / Android 11 API 30 / arm64 / Permissive。主 APK `6c0f00e6…` 与最终测试 APK `ac95d226…` 验签、安装读回一致。以下本地记录中的未安装/未授权是此前阶段历史。

- **13 项全通过，无 failure/skip，30.211 秒**：Store4、Journal5、隔离 DocumentsProvider adapter1、真实 Window/认证不可用/Android crypto3。修复仅测试 provider 固定 bootstrap 及 targetContext 包名/UID，未增加生产权限；测试编译/lint 通过，0 errors/5 既有 warnings。
- BC/KDF/GCM 的合成 TOTP 保存、错误口令、导出、改口令、旧包恢复、0/1 秒超时在自身 MemoryStore 验证；磁盘 AtomicFile 另由 Store 夹具证明，完整加密磁盘联合恢复仍 open。create 2035 ms/组合 22856 ms 是单次板上样本。
- 真实合成口令页未提交：敏感 screenshot 两次无可用 PNG、录屏 App 区域黑、最近任务卡为空；取消后普通 screenshot/录屏恢复。真实系统 picker 打开/取消，没有读取用户文件；Window helper 嵌套/背景/继承基线通过，不外推全部 ROM/转场。
- 实机 `Keyguard.isDeviceSecure=false`，快捷在 worker/store/key 操作前拒绝；未跳过此检查。成功 DEVICE_CREDENTIAL/强生物 CryptoObject 与 Keystore 生命周期需已有安全锁屏设备；未设置 PIN 或生物登记。
- 无 key 操作结论只限独立 AppAuth unavailable 实例；实际 MainActivity 启动包含正常 bridge 状态读取和模块孤立 alias 维护，不称整套测试零 Keystore 作用、不据此推定实际删除 alias。
- 测试 APK 已卸载/fixture grant 回收、四个视频与一个 XML 精确清理；主 App 保留，公开库前后 missing、后台 30 秒。无真实账号、用户库修改、系统安全设置变更或外部备份创建。
- 主 agent 独立读最终日志/哈希、查看安全/普通录屏帧及最终设置；持久 [完整设备记录](research/device-config-b-validation.md)，临时原始证据 `/tmp/ctos-config-b-20261010/`。真实存储 SAF 覆盖/权限撤销/进程死亡、API 28/29、生产会话完整生命周期和 SSH 语义/native/双方业务联合验收仍开放，任务保持 in_progress，未提交/归档或替换 dist。

## 2026-10-10 当前冻结：公共图、导出事务及恢复审阅

用户决定的同名确认/失败精确清理及来源/目标恢复审阅已实现，最终联合源码审查无遗留必须修复项。此前章节的“当前/最新”、数字和包哈希按对应阶段历史解释，本节是最新本地结果；BASE/设备/业务联合验收仍开放。

- 最终 Android 组合检查退出 0、1 分钟：**101 JVM**（35 Vault/7 Session/3 Writer/16 Bundle/17 Restore/23 ExportTransaction）0 failure/error/skipped，XML 2026-10-10T03:25:43–57Z；lint **0 errors/5 既有 warnings**。4 VaultStore、5 Journal、1 SAF adapter 共 **10 项**隔离 instrumentation 夹具仅编译通过，未设备执行。主 agent 和 reviewer 独立读日志/XML/报告。
- Flutter analyze 无问题，**35 定向/138 全量**测试通过；实际 CJK/Material 字体 320 dp/2x/键盘渲染 1 项通过。主 agent/reviewer 实看同名确认/取消、成功残留/恢复、完整恢复审阅及底部动作；已知状态中文化，opaque credential binding 不显示为正文。临时日志 `/tmp/ctos-export-{analyze,focused,full,visual,android-final}.log`、13 项源签名 `/tmp/ctos-export-source-sha256.txt`，全部核对一致。
- 导出仅本次 tree grant，bounded 完整同名查询、随机新 stage/final、精确旧 rename-returned ID 链，绝不对原 URI 写流。journal 显式 fsync/持久读回与 finishCalled 防护，未确认记录前不清旧；恢复 role/version/content 不足不删替代文档。final 已验证后旧清理失败保留新备份。请求入队后取消/超时/session 变化和 exact cached receipt/recovery picker 取消保留真实终态，不显示假的已清理；坏 journal 报稳定错误且拒绝新导出，不妨碍普通库使用。不承诺任意 provider 的原子或 I/O 完成期限。
- 源码冻结后 release build 32.5 秒、32.2 MB；最新 APK SHA-256 **`6c0f00e61f7ad90bcd2e31b675027e619987cd191ec302c1c589946d55d8739b`**，v2 签名核验通过，开发证书 `8d36c8be418174cb4cda0b897ff3e32b2da6f84032819726e8e5671872df52ef`。测试 APK **`5517df88df8ba054c069d7092770ca246c42f2df9cdd3ee294f62fdc80efd16d`**。未安装、未替换 dist、未提交/归档。
- `human-required`：待当前目标/安装授权后运行 owned-file/provider 夹具与系统流程；API 28/29、30+ Keystore、截图/录屏/最近任务、真实 SAF/provider 授权/故障/中断及性能未验。正式 SSH validator/reviewer/native 尚未挂载，synthetic test 仅证明公共编排，相关 mixed 导入继续拒绝。独立与联合 AC 分列，不标产品全部通过。
- 最终 25 Markdown 本地目标、四 task JSON/JSONL 及其引用路径有效，`git diff --check` 通过；session 10 已用 `add_session.py --no-commit` 记录，无自动提交。设备安装需本任务当前授权，依据 `.trellis/spec/trellis-plus/validation.md`，不沿用历史设备结果或授权。

## 2026-10-10 追加决定：清理由用户自行处理

用户明确撤销验证码剪贴板清理，理由是职责/权限影响过大及越权风险；ctOS 提供 TOTP，验证码清理由用户自行处理。该决定取代旧 BASE-14 默认 30 秒可调清理要求，取消 clipboard 清理策略待决/平台竞态探针关卡，不取消后台库超时、敏感页面或用户主动复制/敏感标记。

已同步 BASE-14/15、AUTH-06/12、公共和 TOTP 的 PRD/design/implement、公共领域/架构/兼容/索引、代码规范及任务元数据。Android/Flutter 删除清理时长输入/参数/模型、status 清理能力字段、prefs 读写、copy ID/保留跟踪及合成 ClipboardRaceTest；仅 typed 当前 TOTP 主动复制附敏感标记，无读取/监听/清空/清理 timer。以下第一版检查数量/截图/包哈希按变更前历史解释，最新验证在本节追加。

- Android 最终检查退出 0、45 秒：**45 项 JVM**（35 VaultTest/7 Session/3 Export）0 failure/error/skipped，XML timestamp 2026-10-10T02:27:13Z；lint 0 errors/5 既有 warnings、4 项恢复夹具编译通过。临时日志 `/tmp/ctos-host-clipboard-removal-check.log`；没有设备运行。
- Flutter 最终 analyze 无问题、28 定向/131 全量通过，主 agent 核对 `/tmp/ctos-secrets-no-clipboard-{analyze,focused,full}.log`。后台库秒数的0/正数/超限和保存失败保留草稿仍验证，管理回执/请求修复保留，大字号标签已纠正；清理字段/控件/参数检索无残留。
- 27 Markdown 本地目标和相关 task JSON/JSONL 有效，diff 检查通过；旧历史研究记录保留但不进入当前验收要求。新 BASE-14 主动复制的设备业务集成仍未运行，不能因为移除清理就声明其他 BASE 全部验收。
- 最新设置 320 dp/1x/2x 实际字体渲染 1 项通过、6 张图；独立 review 实看 timeout 正常/大字及大字 backup，无清理字段、后台完整标签/保存可达。最终全范围 delta check 冻结，无额外已证实问题；其他平台/产品关卡保持开放。
- 最终 arm64 APK 构建/签名核验通过（30.8 秒、32.1 MB），`build/app/outputs/flutter-apk/app-release.apk` SHA-256 `72a2dd5513ccb085e031a64130d90384214d2413b5fabd719d9417231297e1d7`；证书仍 `8d36c8be418174cb4cda0b897ff3e32b2da6f84032819726e8e5671872df52ef`。未安装/替换 dist/commit/archive；新包替代本记录下面第一版 `36d3985d…` 作为当前可审阅产物。

## 2026-10-10 实施批准与恢复

- 用户在最新完整规划摘要后回复“批准”，授权先启动公共底座并前置协调 SSH 无明文磁盘文件访问探针。
- `task.py start .trellis/tasks/10-08-app-authentication` 成功，当前子任务为 `in_progress`；父任务不作为实现入口，TOTP/SSH 完整接入仍依赖底座验收。
- 服务重启后核对当前指针、task JSON 与 git 状态，确认启动已经完成、尚无产品代码/探针文件写入；恢复原 Android 宿主与 native 探针责任，另分派 Flutter 公共 UI。
- 四 task 的实施前产物/JSONL 门槛已检查：各有 PRD/design/implement，48 条真实文件上下文有效；文档 `git diff --check` 通过。
- `./hako flutter --version` 验证 Flutter 3.35.7 / Dart 3.9.2 可用。普通 sandbox 的 Docker socket 调用被拒；同一项目命令的 `require_escalated` 经自动审查批准后成功。这不是产品测试。
- 本轮未连接设备、安装 APK、运行真实账号或读取个人 SSH 配置；实际产品、算法、平台及 native 集成结论待后续检查。

## 技术关卡

- 公共密文格式/密码库/KDF 参数与资源限额需固定并验证，原子提交/崩溃恢复及业务命名空间不得仅靠 mock 断言。
- native 临时视图必须支持逻辑文件引用/目录匹配、Include、各跳继承和主机信任写回；普通磁盘明文 staging 不合约。
- 剪贴板条件清理的 API 核对/合成反例属历史；用户已撤销清理，不继续跨应用竞态探针。只验证主动复制/敏感标记和未扩大职责。
- 真实 Keystore、安全窗口、剪贴板平台行为及可见页面审阅尚未运行，不将本地单元/widget 测试记为设备验收。

## 验收状态

BASE-01..15 当前均未标记产品验收通过。实现、检查及未运行项将在本记录持续追加。

## 2026-10-10 源码及本地最终检查

- Android 公共核心/桥接、完整密文+包装记录、manifest、设备认证、共享单调会话、安全窗口和类型化 adapter 已实现；Flutter 公共初始化/解锁/管理/设置已接入工作台，未伪造完整 Authenticator/SSH 业务入口。
- 独立检查修复 API 28 集合工厂兼容、主线程读写/锁阻塞、错误口令重试 ID、晚回调解锁、typed mutation/target/connection/hostGate 实际效果复核、独立 exact trust proposal consent、snapshot 与 material binding、AtomicFile 无声提交失败读回和预览到期擦除。
- `./hako bash -lc 'cd android && ./gradlew :app:testReleaseUnitTest :app:lintRelease :app:assembleReleaseAndroidTest --console=plain'` 最终退出 0，39 秒；BC 1.86 冻结源码。主 agent 核对 XML：VaultTest 35、VaultSessionTest 7、VaultExportWriterTest 3、ClipboardRaceTest 1，**46 项全通过，0 skipped/failure/error**，timestamp 2026-10-10T02:19:19Z。lint 报告 **0 errors / 5 既有 warnings**。
- 最后一轮独立交错复核增加 `EffectGuard.beforeCommit`/`VaultRequestPhase`，guard wrapper 必须转发 hook；最终权限核验后声明提交阶段，与取消使用小 mutex 排序、不在主线程等待 I/O。pre-claim 取消保留旧记录，after-guard/after-persist 取消可能新记录已提交，返回 `VAULT_COMMIT_UNCERTAIN` 并锁库、不迟到解锁。取消/超时/close 统一分类，export-tag 阶段为 `VAULT_EXPORT_UNCERTAIN`。4 项新增 core 测试覆盖实际 rekey/持久状态及 create/import/shortcut/typed SSH hook 链；前一轮 42 项仅历史。
- `VaultStoreTest` **4 项隔离 owned-file 恢复/提交夹具编译通过**，没有设备运行；APK 为 `build/app/outputs/apk/androidTest/release/app-release-androidTest.apk`。完整宿主日志临时位于 `/tmp/ctos-host-final-check.log`，持久记录为本节及测试源；临时目录清理后不假定日志仍存在。
- BC JAR 和固定官方 LICENSE 哈希主 agent 再核对一致，见 design/dependencies.md。格式参数、限制及跨层接口已收录 `.trellis/spec/{backend,frontend}/app-secrets.md`，design 索引维护实际状态。
- Flutter 最终 `flutter analyze` 无问题、定向 28 项和全量 **131 项测试通过**。主 agent 核对 `/tmp/ctos-secrets-review-flutter.log`；取消的管理写入/导出等实际宿主终止结果可见并需确认，已完成操作不被本地 cancelled 标记遮蔽。新增 320 dp/2 倍字/240 px keyboard inset 回执可达性回归通过；前一轮 24/127 仅历史。
- 最终冻结源码的 arm64 release APK 构建成功（32.1 MB），`build/app/outputs/flutter-apk/app-release.apk` SHA-256 `36d3985d3b2cc6f32688fc62afb04a82375dce45dfe710c8288a249479bef3bb`；主 agent `apksigner verify --verbose --print-certs` 确认 v2 签名通过。开发证书 SHA-256 `8d36c8be418174cb4cda0b897ff3e32b2da6f84032819726e8e5671872df52ef`。测试包 SHA-256 `d8e400f9f9c4604ee6e4a34eec66d59fc906677f678d04f9047d7dfc861f5fc9`；未安装/替换 dist。最后全范围 review 冻结未见额外已证实源码问题；BASE/platform gates 未过，质量验收不记全通过。
- 新增宿主/前端七节规范和上下文索引；23 Markdown 本地目标及任务 JSONL 路径全部存在，最终 `git diff --check` 通过。所有 dirty planning/task 文档保留未提交。
- 原生 OpenSSH 研究独立重放 **6 PASS**，版本/源码/测试二进制哈希与实际范围见 `research/ssh-memory-results.md`，持久原始日志 `research/ssh-memory-validation.log`。Linux/glibc 结果不证明 Android/Bionic/完整 SSH 登录/每跳安全通道已集成。

## 未完成验收与回规划关卡

| 条款/范围 | 当前代码与证据 | 未完成内容 |
| --- | --- | --- |
| BASE-01/02/05/07/09/10/11/12 | 真实 KDF/加解密、混合格式、typed 操作和完整记录事务 JVM 检查 | 跨安装/设备、真实 AtomicFile 崩溃恢复；生产 SSH 语义校验/native 集成及受管文件图业务入口 |
| BASE-03/04/08 | 认证绑定 Cipher 分支、进程唯一 owner、monotonic session/late lock 检查 | API 28/29 与 30+ 真实 Keystore/强生物/凭证、服务与两业务完整生命周期 |
| BASE-06/13/15 | 无普通页面登录墙；敏感路由 owner/初始化返回和共享设置 | 真实截图/录屏/最近任务、目标 ROM、完整业务设置入口及人工观感审阅 |
| BASE-10 同名确认与失败精确清理 | 用户已决定提示覆盖、失败清理本次部分且保护原文件；新 stage/final/rollback 事务实施中 | 同名确认/故障补偿/恢复回执的源码与真实 provider 验证；清理或恢复失败须报告精确位置，不能称已清理 |
| BASE-14（新范围） | 主动复制当前 TOTP/敏感提示；用户清理，无 ctOS 清理设置/跟踪 | 主动复制/敏感标记随 TOTP 业务做目标平台集成；旧清理策略/竞态关卡撤销 |

此前主 agent 解释“探针”指验证旧规划中默认 30 秒清理并保留后续 clip 的可行性；只做 API 核对/合成反例，未读取或清理用户手机剪贴板。用户随后明确撤销清理，收敛范围见本文件顶部；其他平台/SSH/SAF 验收仍未完成，任务 in_progress，不提交/归档；本轮没有真实设备安装/账号授权。

## 下一步可审阅验证

提交审阅分类为 `human-required`，依据 `.trellis/spec/trellis-plus/index.md` 的平台/权限/观感规则：Keystore、SAF、截图/最近任务不能由 JVM/widget 检查替代；原产品约定还有两项实质关卡。这里记录待验场景，不构成当前设备操作授权。

- 经当前授权确认目标后，安装准确哈希 APK/测试包，在隔离测试文件运行 4 项恢复夹具；不删除生产秘密库、不覆盖既有用户秘密。
- 在无真实秘密的独立验收环境检查创建/错口令重试/锁定、0/30 秒后台期限、屏幕锁、快捷启用/失效/关闭、改口令及后台库保留设置；API 28/29、30+ 分列结果。
- 合成 TOTP-only 包经真实 SAF 导出/取消/读回/损坏导入/预览覆盖；输入源/目标不同口令、锁定或取消临界时检查明确的完成/不确定反馈。生产 SSH 包当前必须拒绝，不以夹具绕过。
- 320 dp 与软键盘检查管理路径，截图/录屏/最近任务不含秘密，普通页截图恢复；人工给出对应场景通过/失败。验证码清理由用户处理，不测试或重新实现自动清理。

共同 bounded bundle mutation 已在本轮补齐，生产 SSH adapter 的完整语义/信任校验和真实 native 集成仍在其接入时完成，混合包真正跨环境恢复属于联合验收；保持无明文磁盘 staging。独立公共合同/适用平台关卡与客户端联合 AC 分列，不能用“尚无完整客户端”阻止实现其自身；未完成的独立关卡和任务授权仍约束下一步，不据合同就绪声明完整产品通过或自行提交/归档。

## 2026-10-10 继续实施：公共文件图与导出事务

- 只读复核发现底座独立验收与真实 SSH 恢复 AC 的循环，证据见 `research/base-acceptance-boundary.md`。按既有责任拆分保留全部联合目标，公共接口先验证，配置/信任/native/实际可连接恢复在客户端接入时补联合证据；没有把 BASE-09 整体标通过或自动启动业务。
- 新增 `SshBundleProposal` 与 `SshVaultAdapter.bundleRequest/commitBundle`，native-only SSH_BUNDLE_WRITE exact capability，deep copies/full object CAS/bounded closed graph/default-deny ExactBundleApproval+validator（包括最后一个 SSH 对象删除），复用共同 commitManifest/material epoch/beforeCommit。有关联口令/共享引用删除拒绝，无级联；无关 TOTP/SSH 数据保留。真实生产 validator 未提供，相关写入及 mixed 导入仍拒绝。
- 最终 host bundle 检查退出 0、25 秒：**61 项 JVM**（35 Vault/7 Session/3 Export/16 Bundle），XML timestamp 2026-10-10T02:48:17–20Z，0 failures/errors/skipped；lint 0 errors/5 既有 warnings、instrumentation APK 编译通过，未设备执行。主 agent 已读 XML/log，独立 review 未见必须修复残项。临时日志 `/tmp/ctos-host-bundle-frozen-check.log`；新 backup 事务正在修改，因此这不是下一 APK 的最终全范围检查。
- 统一 SSH 父设计与公共 v1 的图上限：128 文件/单文件 1 MiB/文件总量 8 MiB/深度 8、完整 manifest 明文 12 MiB。旧 256/16/32 MiB 候选不再适用，超限完整拒绝，不截断字段或闭包。
- 用户对导出关卡给出明确新行为：同名提示覆盖，失败删除仅本次新创建的部分并保护原文件。已记录 stage/new final/confirmed old/rollback 的分角色方案及 create-new final，而非向可预测 final 名做覆盖 rename；同名/失败/补偿/重启明确回执正在实施。研究见 `research/export-transaction-plan.md`，尚未记平台或实现检查通过。
- 恢复公共核心暂冻结：新增版本化 `SshRestoreReviewer`、有界 `SshRestoreReview`、default-deny `ExactRestoreApproval` 和 core-owned consent；来源或已认证目标任一有 SSH 都需完整 coverage，包括纯 TOTP 覆盖目标 SSH。core 校验原始 provider 对象绑定后，credential 投影采用临时随机 HMAC opaque token，避免公开低熵口令的猜测验证器；reviewBinding 绑定实际显示投影/双方密文/注册版本。旧 bool-only mixed 提交拒绝，生产 hook 未挂载继续 fail-closed。
- 中间 JVM 检查退出 0、31 秒，主 agent 独立读 `/tmp/ctos-host-restore-jvm-check-2.log` 和 XML（2026-10-10T03:05:14–28Z）：**91 项**（35 Vault/7 Session/3 Writer/16 Bundle/17 Restore/13 ExportTransaction）零 failure/error/skipped。UI/导出后续必修项和适配仍在修改，不能当最终源码或 APK 验证；最终联合检查待冻结。
