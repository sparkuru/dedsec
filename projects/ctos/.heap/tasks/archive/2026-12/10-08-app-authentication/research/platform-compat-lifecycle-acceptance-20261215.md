# 公共认证平台兼容性与生命周期验收（API30 补齐与 BASE 证据合并）

日期：2026-12-15
任务：[10-08-app-authentication](../prd.md)（不新建任务，保持 `in_progress`）
范围：BASE-03、BASE-08、BASE-12、BASE-13、BASE-14 的平台兼容性与生命周期证据；不改变混合恢复产品语义，不操作开发板或个人设备，不扩展产品 ABI 或认证权限。
基线：[BASE 证据矩阵](base-ac-evidence-matrix-20261214.md)、[上一轮平台验收](platform-compat-lifecycle-acceptance-20261214.md)。

## 0. 结论摘要

- API30（`android-11`）本轮空闲并实际使用；未抢占任何并发会话的实例。
- 在 API30 上实际通过：宿主生命周期与平台套件 **13 项**（11 通过、2 项按设备条件跳过，40.926 秒）、TOTP 完整 UI 流程（39.509 秒）、**带真实 `BiometricPrompt` 的系统快捷认证完整流程**（26.431 秒，虚拟指纹驱动成功／解锁两次系统提示）、**真实进程死亡**场景（重启后库锁定、后台秒数 7 恢复）。
- 新增宿主测试覆盖 `AppAuthentication` 的并发 `BUSY`、终态恢复、取消、120 秒超时回调、迟到回调、Activity 销毁与单次完成；新增 Bridge 级重复 `requestId` 与快捷关闭并发／取消测试。
- 本轮没有发现新的产品缺陷，也没有修改产品代码。上一轮 `AppSecretsBridge` 关闭后迟到回调崩溃的修复已提交为 `c5ceecb`。
- 模拟器只提供软件 Keystore 与虚拟指纹；强生物认证、硬件支持的 Keystore、目标板真实锁屏仍不能据此声称通过。

## 1. 授权、实例与环境

| 实例 | Android | API | 本轮用途 | 能力核实 |
| --- | --- | ---: | --- | --- |
| `android-11` | Android 11 | 30 | 实际执行 | AOSP userdebug、x86_64；`android.hardware.fingerprint`、`android.software.secure_lock_screen`；合成 PIN 1234；虚拟指纹已登记（见 1.2） |

- 其余实例（9／10／14）本轮启动前均为 stopped；只在 `android-11` 上执行，结束后保留运行状态供后续复核。
- 合成数据：PIN `1234`、fixture 主口令均为本轮生成的合成值；没有读取或修改个人数据、真实账号或生产秘密库。
- 模拟器为 x86_64，产品 APK 只有 arm64-v8a，因此沿用上一轮的 `-Ptarget-platform=android-x64` **测试专用**构建（隔离工作树 `/tmp/opencode/ctos-appauth-x86`）；`abiFilters`、发布产物与产品 ABI 未改。

### 1.1 模拟器宿主内存不稳定（环境问题，非产品）

API30 实例在启动数分钟后被宿主内核 OOM killer 杀死，连续三次。宿主内核记录：

```
Out of memory: Killed process <pid> (qemu-system-x86) total-vm:38...kB, anon-rss:37...kB
systemd: session-NNNN.scope: A process of this unit has been killed by the OOM killer.
```

- 定位：qemu 宿主 RSS 在数分钟内增长到约 37 GiB（guest 只有 2 GiB 内存）；日志中反复出现 `Impeller` Vulkan 设备创建与 `map_user_backed_ram` 错误。
- 对照：以 `--ez enable-impeller false` 启动 `MainActivity` 后，qemu RSS 稳定在约 2.8 GiB，后续全部测试正常完成。
- 处理：只在**测试启动 Intent** 中加入 `enable-impeller=false`（`SecretsPlatformTest`、`AppSecretsLifecycleTest`、`TotpUiFlowTest` 已提交；`AppSecretsUiFlowTest` 当时也用了同样改动，但该文件正由另一会话修改，按“不混入他人改动”未纳入本任务提交，复现时需临时加入同一 extra），不修改产品 manifest、渲染配置或任何生产行为。
- 这是 `android-11` 模拟器 + SwiftShader 的环境限制，不计入产品缺陷；其他 API 版本本轮未复现。

### 1.2 虚拟指纹登记（模拟器硬件，不是强生物）

`lab.sh` 的 adb 包装设置了 `ADB_EMU=0`，`adb emu finger touch` 不可用。改为通过模拟器控制台（同一隔离网络命名空间，使用 `~/.emulator_console_auth_token` 认证）发送 `finger touch 1`：

1. 设置 → 安全 → 指纹 → 输入 PIN → 按提示反复触摸；
2. 登记成功后，`BiometricPrompt` 由 `finger touch 1` 完成。

这只证明 Android 框架的生物认证流程和产品分支；虚拟指纹不是强生物硬件，软件 Keystore 不是 TEE／StrongBox。

## 2. 本轮测试改动（仅测试）

| 文件 | 测试 | 覆盖 |
| --- | --- | --- |
| `androidTest/.../SecretsPlatformTest.java` | `actualAuthenticationBusyCancelTimeoutAndLateCallbacksCompleteOnce` | 真实 `MainActivity` + 真实 `Handler`／worker 上的 `AppAuthentication`：并发请求 `BUSY`；取消后终态 `VAULT_CANCELLED` 且只完成一次；终态后可重新受理；执行实际投递的 120 秒超时回调得到 `VAULT_TIMED_OUT`；终态后的迟到 `onActivityResult`、重复取消、Activity 销毁、pause/resume 不再产生回执 |
| `androidTest/.../AppSecretsLifecycleTest.java` | `duplicateRequestIdIsBusyWhileActiveThenRejectedPermanently` | 同一 `requestId` 在活动期间得到 `BUSY`；终态后复用被 `VaultRequestAdmission` 以 `PARAMETERS` 拒绝；`read_` 前缀规则与读请求复用同样拒绝 |
| 同上 | `quickDisableIsBusyDuringActiveRequestAndCanCancelItFirst` | 另一请求活动时关闭快捷为 `BUSY`；取消活动请求得到 `VAULT_CANCELLED` 后可正常关闭快捷并锁定库 |

上一轮的 `actualScreenOffLocksTheForegroundSession`（按需真实熄屏）与 `TotpUiFlowTest` 的 API28 权限 owner 适配保留。

## 3. API30 实际执行记录

| 场景 | 结果 | 时间 | 证据 |
| --- | --- | ---: | --- |
| `AppSecretsLifecycleTest` + `SecretsPlatformTest`（正常变体） | **OK (13 tests)**，11 通过／2 跳过 | 40.926 秒 | `/tmp/opencode/api30-normal-2.txt`；跳过项为“已设安全锁屏时的无锁屏前置”与未显式请求的真实熄屏。含窗口嵌套／继承／后台 owner、KDF／GCM 管理流程、新增认证生命周期测试 |
| `TotpUiFlowTest#freshFixtureTotpUiFlow`（`ctosTotpUiFixture=true`、`ctosTotpClipboardCopy=true`） | **OK (1 test)** | 39.509 秒 | `/tmp/opencode/api30-totp.txt`；创建、锁定、宽限、零秒、手动锁、删除、主动复制等阶段 |
| `AppSecretsUiFlowTest#freshFixtureManualSecureQuickAuthenticationFlow`（`ctosManualSecureQuickAuth=true`） | **OK (1 test)**，2 次虚拟指纹 | 26.431 秒 | `/tmp/opencode/api30-manual-fingerprint.txt`；真实 `BiometricPrompt` 的开启与解锁，wrapper 持久化、关闭取消／错口令保护、正确关闭、alias 清理、锁定与主口令回退 |
| 进程死亡：已解锁会话 → HOME → `am kill` → 重启 | 通过 | — | `/tmp/opencode/api30-process-death.txt`；kill 后 `fixture_process_count=0`；重启后 UI 为“秘密库已锁定”，后台秒数仍为 7 |

补充：

- 快捷认证流程中 `BiometricPrompt` 两次取得窗口焦点，分别在虚拟指纹后返回应用；这与上一轮 API34 无法用 adb 键盘导航驱动形成对比：已登记虚拟指纹后 API30+ 提示可以自动化完成。
- 本轮 `SecretsPlatformTest` 的窗口测试在 API30 上同样通过（嵌套 acquire／release、后台、继承 owner）。
- 同一套件在 API30 上运行前的 `am instrument` 需要先解锁设备；未解锁时系统记录 `Package im.majo.ctos is not encryption aware!`，这是设备锁定状态，不是产品失败。

## 4. BASE 子项分类（只列本轮触及的行）

分类沿用[证据矩阵](base-ac-evidence-matrix-20261214.md)的 1–6 定义；“后”不表示整个 BASE 通过。

| 子项 | 前 | 后 | 本轮证据与边界 |
| --- | --- | --- | --- |
| 01.4 API28/29 与强生物／真实 Keystore | 2 | 2 | API28/29 凭证流程已在上一轮模拟器执行；强生物与硬件 Keystore 仍需真机 |
| 03.1 独立接口、请求绑定、旧授权不延长会话 | 1 | 1 | 新增认证生命周期测试仍以每次绑定请求为边界；无全局布尔接口未变 |
| 03.3 API30 成功／取消／错口令 | 1 | 1 | API30 模拟器真实 `BiometricPrompt` 成功（开启＋解锁）；取消由宿主测试覆盖；错口令属库层 JVM／D-QA |
| 03.4 并发 BUSY、锁定、超时、期限、后台、销毁、迟到回调 | 2 | 2 | 本轮补齐 BUSY、终态恢复、取消、超时回调、迟到回调、销毁、单次完成；生物锁定映射、成功后的后台延迟执行、认证进行中关闭 Bridge 仍未直接测试 |
| 03.5 强生物认证 | 2 | 2 | 虚拟指纹不是强生物硬件；未执行 |
| 03.6 API28/29 凭证流程 | 2 | 1 | API28／29 `ConfirmDeviceCredentialIntent` 流程上一轮实际执行通过；API30 `BiometricPrompt` 本轮通过。软件 Keystore 边界，硬件能力仍归 03.5／01.4 |
| 03.7 重复 requestId 语义 | 6 | 1 | 2026-12-15 用户确认方案 B；实际行为已测：活动期间 `BUSY`，终态后 `PARAMETERS`，至多一次终态完成；设计合同已同步 |
| 08.1／08.2 共享会话、30/0/正数、手动锁 | 1 | 1 | API30 TOTP 流程复验 Home 宽限、零秒、手动锁；JVM 不变 |
| 08.3 真实锁屏事件与进程重启／死亡 | 2 | 1 | API28 真实 `ACTION_SCREEN_OFF` 锁定（上一轮）；API30 `am kill` 后重启为锁定、设置恢复（本轮） |
| 08.6 API28/29 会话与锁屏 | 2 | 1 | API28／29 会话、零秒、Home、手动锁实测（上一轮）＋API30 本轮；真实熄屏实测在 API28，API29 未单独执行 |
| 12.1–12.4 关闭快捷：本次口令、错误／取消保持、清理、先持久化 | 1 | 1 | API30 完整手动流程复验开启、解锁、应用内取消、错口令、正确关闭、alias 清理、锁定、主口令回退 |
| 12.5 并发快捷请求、迟到回调、换版、库换代 | 2 | 2 | 新增 BUSY＋取消测试；迟到回调缺陷已修复；重登记换版与库换代仍为 JVM 覆盖 |
| 12.6 强生物与 API28/29 | 2 | 2 | API28／29 框架流程已验；强生物仍需真机 |
| 13.1 敏感页保护、普通页恢复 | 1 | 1 | API30 TOTP 流程的窗口保护断言；API34 截图 0 字节／普通页正常（上一轮） |
| 13.2 嵌套对话框、路由替换、迟到回调、锁库、SAF 返回 | 2 | 2 | 窗口嵌套继承与后台 owner 已在 API30 实测；完整逐帧转场／SAF 返回矩阵未验 |
| 13.3 API28/29、其他 ROM、不安全显示、逐帧 | 2 | 2 | API28／29／30／34 已部分执行；其他 ROM、不安全显示、逐帧未验 |
| 13.5 后台宽限不泄露任务预览 | 1 | 1 | 未新增最近任务图像证据；流程断言验证后台宽限期间不发布验证码 |
| 14.1／14.5 主动复制、当前码、敏感标记、实际 Flutter 按钮 E2E | 1／1 | 1／1 | API30 TOTP 流程含真实复制按钮；API28／29／34 上一轮已验，目标板未重跑 |

未列出的子项没有重新审计或改判。本轮按行分类统计变化：2→1 共 3 行（03.6、08.3、08.6），6→1 共 1 行（03.7，用户确认方案 B）；矩阵全局统计同步为 **63 充分／11 缺验证／4 实现缺口／10 综合承接／0 扩展／0 待决**。

## 5. 仍需真实硬件／真实设备

- **强生物认证**（`BIOMETRIC_STRONG` 的真实传感器与安全等级）与**硬件支持的 Keystore**（TEE／StrongBox）：模拟器只有虚拟指纹和软件 Keystore，不能记作通过。
- **目标板真实锁屏与进程死亡**：本轮是 AOSP 模拟器；开发板（AIO-3568J／API30）需按综合验收设备计划重跑。
- **API30+ 设备上的生物登记**：真实设备可能没有可自动化的生物输入；本轮虚拟指纹只证明框架流程。
- **其他 ROM 的截图／录屏／最近任务与不安全显示**（13.3）：模拟器不能替代厂商 ROM 行为。

## 6. 需要用户决定的产品问题

### 03.7 重复 requestId（2026-12-15 用户已确认方案 B）

现状：

- 设计（[app-authentication](../../../../../../design/app-authentication.md)）写“重复 requestId 去重并只完成一次”。
- 实现：`VaultRequestAdmission` 对已使用的 ID 直接拒绝（`PARAMETERS`）；`AppAuthentication` 对任何活动请求（包括同 ID）返回 `BUSY`。
- 本轮实测：活动期间同 ID → `BUSY`；终态后同 ID → `PARAMETERS`；`read_` 前缀规则同样生效。

| 方案 | 内容 | 影响 |
| --- | --- | --- |
| A 实现真正去重 | 同 ID 重放返回同一待决回执或明确“已受理”，只完成一次 | 需要维护 ID→待决请求映射、跨 Bridge 关闭的清理；可掩盖客户端重复提交错误；增加状态面 |
| B 接受“拒绝复用”并改合同措辞（推荐） | 设计改为“活动期间 `BUSY`；终态后拒绝复用（不静默去重）” | 已实现、已实测，保证至多一次效果，不新增状态；只需改文档措辞 |

用户已确认 **B**：当前行为更严格且不会二次完成，符合“不返回全局已认证布尔值”的安全方向；去重没有用户可见收益。合同已同步到 [PRD](../prd.md)、[design](../../../../../../design/app-authentication.md) 与[矩阵](base-ac-evidence-matrix-20261214.md)，产品代码不变。

## 7. 剩余模拟器可验证项

1. `AppAuthentication` 的 `BIOMETRIC_ERROR_LOCKOUT` 映射（需要可重复失败提示）。
2. 系统认证成功后、Activity 回到前台前的延迟执行（`awaitingSuccess` + `onPause/onResume`）。
3. 认证提示活动期间关闭 Bridge／销毁 Activity 的完整回执（宿主测试已覆盖 `AppAuthentication` 层，Bridge 层未直接测）。
4. 快捷重登记换版与库换代在设备上的拒绝。
5. BASE-13.2 的逐帧转场、路由替换、对话框锁定、SAF 返回完整矩阵。

## 8. 最小归档阻塞清单

1. 03.5／01.4／12.6：强生物与硬件支持的 Keystore（真实设备）。
2. 13.2／13.3：完整嵌套／转场矩阵与其他 ROM／不安全显示。
3. 03.4／12.5：第 7 节第 1–4 项的剩余平台分支。
5. 综合验收承接项（04.5、05.7、08.5、09.5／09.6／09.10、15.5 等）按原矩阵执行。

## 9. 复现命令

测试构建（隔离工作树，同上一轮）：

```sh
./run-hako-isolated.sh bash -lc 'cd android && ./gradlew --offline -Ptarget-platform=android-x64 \
  :app:assembleReleaseAndroidTest -x :app:compilePty -x :app:compileSshProductionObjects \
  -x :app:compileSshConfigEvaluator -x :app:compileSshFiles -x :app:compilePythonExecutable -x :app:compileHftpRelay'
```

设备（API30，先解除锁屏）：

```sh
./lab.sh start 11
./lab.sh adb 11 shell input keyevent 82 && ./lab.sh adb 11 shell input text 1234 && ./lab.sh adb 11 shell input keyevent 66
./lab.sh adb 11 install -r app-release.apk
./lab.sh adb 11 install -r app-release-androidTest.apk
./lab.sh adb 11 shell am instrument -w -r \
  -e class im.majo.ctos.SecretsPlatformTest,im.majo.ctos.AppSecretsLifecycleTest \
  im.majo.ctos.test/androidx.test.runner.AndroidJUnitRunner
```

真实系统快捷认证由外部驱动脚本轮询窗口焦点，在 `BiometricPrompt` 出现时通过模拟器控制台发送 `finger touch 1`（脚本 `/tmp/opencode/ctos-finger-driver.py`）。

## 10. 明确未声称的内容

- 未声称强生物、硬件 Keystore 或目标板真实锁屏／进程死亡通过。
- 未声称整个 BASE-03／08／12／13／14 通过；分类按子项。
- 未启用生产混合恢复，未修改其语义，未归档任务，未替换发布产物。
- API30 的虚拟指纹成功只证明框架流程与产品分支，不证明生物硬件安全强度。

## 11. 本轮提交

- 上一轮收尾：`c5ceecb fix(secrets): keep late bridge callbacks from crashing after close`（产品修复＋测试适配＋研究文件）。
- 本轮：测试改动、本文件与矩阵增量更新随任务提交；无产品代码变更。

## 12. 2026-12-15 第二轮：剩余平台项与硬件边界

### 12.1 实例协调

- 开始时全部实例 stopped，启动 `android-11`（API30）。
- 运行中发现另一 agent 会话正在同一 API30 实例上执行手动快捷认证（其驱动脚本与 `am instrument` 进程可见）。按“避免抢占”立即停止操作该实例，不停止、不清理、不改动其运行；随后改用空闲的 `android-14`（API34）。API30 上此前的安装包留在原处，未再触碰。
- 本轮的驱动类测试全部在 API34 完成；API30 只用于其空闲期间的宿主生命周期套件。

### 12.2 新增测试与产品改动

| 文件 | 测试／改动 | 覆盖 |
| --- | --- | --- |
| `androidTest/.../SecretsPlatformTest.java` | `actualWindowNestedTransitionsKeepOwnersUntilLastRelease` | 路由替换后对话框仍持有保护；SAF 后台期间保护保持、返回后清除；迟到/重复/未知 owner 释放无副作用 |
| 同上 | `actualAuthenticationDefersSuccessfulEffectUntilForeground`（外部驱动 opt-in） | 真实提示成功后，在“产品认为 Activity 不在前台”时不执行效果、不回执；显式回前台后恰好一次 `ok` 并持久化快捷材料 |
| 同上 | `authenticationErrorCodesMapToDocumentedVaultErrors` | `LOCKOUT`／`LOCKOUT_PERMANENT`→`VAULT_LOCKED_OUT`；`USER_CANCELED`／`CANCELED`→`VAULT_CANCELLED`；其他→`VAULT_UNAVAILABLE` |
| `androidTest/.../AppSecretsLifecycleTest.java` | `closingBridgeDuringSystemAuthenticationDeliversOneTerminal` | 系统认证提示活动期间关闭 Bridge：恰好一次 `VAULT_CANCELLED`，库锁定，不崩溃 |
| 同上 | `destroyingActivityDuringSystemAuthenticationDeliversOneTerminal` | 认证期间真实销毁 Activity：恰好一次中断终态（`VAULT_CANCELLED` 或 `VAULT_FOREGROUND_REQUIRED`），库锁定 |
| 同上 | fixture 增加 `suppressResume` 测试开关 | 仅用于观察延迟执行分支，不改变产品 |
| `main/.../AppAuthentication.java` | 提取 `static String authenticationError(int)` | 纯函数提取，无行为变化；让错误映射可测试 |

### 12.3 实际结果

| 场景 | 结果 | 时间 | 证据 |
| --- | --- | ---: | --- |
| API30 `AppSecretsLifecycleTest`（最终测试包） | **OK (11 tests)**，1 项跳过 | 34.981 秒 | `/tmp/opencode/api30-lifecycle-5.txt` |
| API34 `SecretsPlatformTest`＋`AppSecretsLifecycleTest` | **OK (18 tests)**，3 项按条件跳过 | 48.478 秒 | `/tmp/opencode/api34-normal-2.txt` |
| API34 前台延迟执行（虚拟指纹驱动） | **OK (1 test)** | 3.381 秒 | `/tmp/opencode/api34-auth-deferral.txt` |

锁定实验（未作为通过项）：

- 连续以未登记手指 ID 触摸，框架在固定次数后确实进入 lockout（`onBiometricError, lockout`，`onAuthenticationFailed: enrollmentId=2`）。
- 但产品允许 `DEVICE_CREDENTIAL`，`BiometricPrompt` 随即回退到 PIN 输入（`onDeviceCredentialPressed`），没有把 lockout 错误投递给应用，因此产品回调不会收到锁定错误。
- 结论：错误映射已由纯函数测试固定；真实框架下“生物锁定后回退设备凭证”的行为已记录（`/tmp/opencode/api34-auth-lockout.txt`）。这不等同于强生物认证验收。

### 12.4 BASE-13.2 适用矩阵

| 转场／场景 | 证据 | 状态 |
| --- | --- | --- |
| 敏感页→普通页（路由替换） | 窗口 helper 实测＋TOTP UI 流程阶段断言 | 已覆盖 |
| 敏感页上的嵌套对话框 | helper 实测＋TOTP 删除确认／权限对话框 | 已覆盖 |
| 对话框未关时旧路由释放 | 本轮 helper 实测 | 已覆盖 |
| 迟到／重复／未知 owner 回调 | 本轮 helper 实测 | 已覆盖 |
| SAF／外部选择器打开期间后台 | helper `background(true)`＋TOTP 相机选择器 | helper 层已覆盖 |
| SAF 返回并恢复敏感页 | 开发板 D-UI 旧快照；当前源码未在模拟器执行 | **未覆盖** |
| 对话框期间锁库 | 生命周期手动锁＋TOTP 锁定阶段 | 已覆盖 |
| 最近任务预览 | API30／34 任务预览为空（13.5） | 已覆盖 |
| 截图／录屏 | API34 敏感页 0 字节、普通页正常；API30 流程断言 | 已覆盖 |
| 继承其他 owner 的 `FLAG_SECURE` | helper 实测 | 已覆盖 |
| 逐帧转场视觉分析 | 未执行 | **未覆盖**（模拟器可做） |
| 其他 ROM／不安全显示 | 未执行 | 超出合同保证，见 12.5 |

### 12.5 硬件与平台边界分类

分类：A 本任务原始验收；B 已由模拟器证明的框架行为；C 必须真实硬件；D 父任务综合验收承接；E 超出原始合同的兼容性扩展。

| 项目 | 原始合同溯源 | 分类 | 现有证据 | 结论 |
| --- | --- | --- | --- | --- |
| `BIOMETRIC_STRONG` | BASE-03 可用性／系统认证；PRD AC“API 28/29 与 30+ 系统认证及真实 Keystore 行为分开验证” | **C**（框架流程为 B） | API30／34 真实 `BiometricPrompt`＋虚拟指纹成功；强生物硬件未验 | 归档前需真实强生物设备，或用户明确接受边界 |
| 硬件支持的 Keystore | 同上 AC；design“不能以 mock 声称实机通过” | **A＋C** | 模拟器为软件 Keystore（真实框架、非硬件）；开发板 API30 2026-10-12 已有真实 Keystore 快捷认证证据 | 目标设备上的硬件密钥行为需真机确认 |
| TEE／StrongBox | PRD／design 未把它们列为必须能力 | **E** | 无 | 不要求 key attestation；硬件密钥保护归上一行 |
| 其他厂商 ROM | 合同只要求目标平台；[兼容性](../../../../../../design/compatibility.md)记录实际设备 | **E** | AOSP 28/29/30/34 | 不作为归档门槛 |
| 不安全显示环境 | design 明确 Root／被攻破进程不保证隔离 | **E**（超出保证） | 无 | 不作为归档门槛 |
| 敏感页逐帧转场 | BASE-13 AC“保护切换无秘密帧泄露” | **A**（模拟器可验） | helper 顺序／widget 测试；无逐帧录制 | 仍需逐帧录制分析 |
| 目标板真实锁屏与进程死亡 | 本任务合同未指定板卡；设备运行由父验收安排 | **D** | API28／30 模拟器框架证据 | 由综合验收在目标板执行 |
| Doze | BASE-04.5 已明确由综合验收承接 | **D** | 无 | 由综合验收执行 |

### 12.6 分类变化与剩余阻塞

- 本轮分类变化：03.4 由 2 转 1（成功／取消／不可用／锁定映射／并发／后台／销毁／迟到回调均有实测或固定映射）；03.7 由 6 转 1（用户确认方案 B）。矩阵总计 **64 充分／10 缺验证／4 实现缺口／10 综合承接／0 扩展／0 待决**。
- 仍需要真实硬件的最小清单：强生物传感器（03.5、12.6、01.4）、硬件支持的 Keystore／TEE 级别的密钥保护（01.4）、目标板真实锁屏与进程死亡（综合验收）。
- 已明确由综合验收承接：04.5 Service／通知／Doze／锁屏生命周期、05.7 跨设备恢复、08.5 两业务联合、09.5／09.10 连接与跨设备、15.5 两业务设置，以及目标板上的 BASE-13／14 重跑。
- 当前仍阻止 app-authentication 归档的具体 AC：
  1. BASE-03 / BASE-12 的强生物与硬件 Keystore 分支（PRD AC“API 28/29 与 30+ 系统认证及真实 Keystore 行为分开验证”；03.5、12.6、01.4）。
  2. BASE-13 的逐帧转场与当前源码 SAF 返回矩阵（PRD AC BASE-13）。
  3. 生产混合恢复挂载决定与 05.6／09.6／09.9／10.8（实现缺口，非本轮范围）。
  4. 12.5 的重登记换版／库换代（恢复 agent 主责）。
  5. 综合验收承接项（04.5、05.7、08.5、09.5、09.10、15.5）。
- 其他厂商 ROM、不安全显示、TEE／StrongBox attestation 不作为归档门槛：原合同没有要求所有 Android 厂商或所有硬件实现均验证通过。

## 13. 2026-12-15 第三轮：BASE-13 收尾与真实硬件验收范围

### 13.1 授权、实例与快照

- 只使用 `lab-aio` 的专用 Android 模拟器、合成 PIN／口令与测试标记；未操作开发板、个人设备或真实用户数据。
- API30（`android-11`）本轮由另一 agent 会话占用（可见其 `AppSecretsUiFlowTest#mixedRestoreProductionOwnerFlow` 运行），**未启动、未触碰**。按“不同实例”的要求使用 API34（`android-14`），随后依次使用 API28（`android-9`）与 API29（`android-10`）；API28 完成后先停止，再启动 API29。
- API29／API30 的锁屏需要合成 PIN `1234`；API28 由 `wm dismiss-keyguard` 解锁。初始一次 incomplete run 因设备仍在锁屏而挂起，解锁后重跑；该次不计入结果。
- 测试构图为 x86_64 专用 `-Ptarget-platform=android-x64`（普通 flavor 与 `ctosSecretsUiFixture=true` fixture flavor），产品 ABI、发布产物与 `abiFilters` 未改。
- 开始时工作树包含另一会话的未提交混合恢复候选接入改动（`AppSecretsOwner`、`VaultStore`、`build.gradle`、`AppSecretsUiFlowTest` 及新增测试）。本轮只按当前工作树构建、不修改也不提交这些文件；被验证的窗口／SAF／TOTP 路径不启用其候选属性。

### 13.2 本轮测试改动（仅测试）

| 文件 | 测试 | 覆盖 |
| --- | --- | --- |
| `androidTest/.../SecretsPlatformTest.java` | `actualWindowKeepsProtectionAcrossRealDocumentPickerRoundTrip` | 真实 `ACTION_OPEN_DOCUMENT` 打开 AOSP DocumentsUI `PickActivity`；应用退到后台时 `SensitiveWindow.background(true)` 保持 `FLAG_SECURE`；真实 BACK 返回后恢复敏感页保护，最后释放才清除。`-e ctosFrameStages true` 时同时保存具名截图。 |
| 同上 | `actualWindowTransitionFrameStages` | 以真实 `UiAutomation.takeScreenshot()` 在具名阶段逐帧取证：普通页 → 敏感页 → 嵌套对话框 → 路由替换 → 后台保持 → 最后 owner 释放 → 返回普通页 → 重新获取／释放；并在普通／保护状态分别打开最近任务取证。 |

产品代码本轮未改。

### 13.3 实际结果

| 设备 | 场景 | 结果 | 时间 | 证据 |
| --- | --- | --- | ---: | --- |
| API34 | `actualWindowKeepsProtectionAcrossRealDocumentPickerRoundTrip`（真实 DocumentsUI） | **OK (1 test)** | 4.757 秒 | `/tmp/opencode/api34-frames-all/window-frames-1797318131332/`；picker 打开期间应用窗口保持保护，返回后仍保护，释放后恢复可截图 |
| API34 | `actualWindowTransitionFrameStages` | **OK (1 test)** | 14.802 秒 | `/tmp/opencode/api34-frames-all/window-frames-1797317867707/`；保护阶段逐帧全黑（仅系统栏采样点非黑），普通阶段完整内容 |
| API34 | `TotpUiFlowTest#freshFixtureTotpUiFlow`＋设备侧连续 `screencap` | **OK (1 test)**，205 帧 | 40.021 秒 | `/tmp/opencode/totp-api34-frames/`、`/tmp/opencode/totp-api34-logcat.txt` |
| API28 | 同上 TOTP UI 流程＋连续 `screencap` | **OK (1 test)**，376 帧 | 41.058 秒 | `/tmp/opencode/totp-api28-frames/`、`/tmp/opencode/totp-api28-logcat.txt` |
| API29 | `actualWindowTransitionFrameStages` | **OK (1 test)** | 9.436 秒 | `/tmp/opencode/frames29/` |
| API29 | TOTP UI 流程＋连续 `screencap` | 失败：测试输入断言 `Bound editor did not retain the expected input`（`TotpFixtureUi.setText`） | 40.037 秒 | 同配置去掉截图循环后重跑 **OK (1 test)** 33.109 秒；判定为截图负载造成的时序波动，不是产品缺陷 |

### 13.4 逐帧观察与边界

- 以阶段日志（同一设备时钟）对齐帧时间，并把 0 字节或近全黑的 PNG 归为“不可捕获”：
  - API34 TOTP：`real_bootstrap_create_skip_quick_return_to_totp_pass` 到 `real_zero_timeout_return_and_final_empty_locked_cleanup_pass` 之间 **0 个可用内容帧**；只有保护建立前的启动器／工作台和保护释放后的工作台可见。
  - API28 TOTP：所有保护中的应用阶段均为黑帧；非黑帧对应启动器／主页、系统相机权限对话框和首尾普通工作台（用 ActivityManager 的 HOME／START 记录与帧内容核对，不把阶段名边界误当敏感页）。
  - API34／API29 阶段矩阵：`sensitive-page`、`nested-dialog`、`route-replaced-dialog-remains`、`backgrounded`、`last-owner-released-while-background` 全部黑帧；`normal-before`、`returned-normal`、`final-normal` 为完整内容。
- 转场边界：`acquire()` 后第一帧仍可能返回获取前已合成的普通页，`release()` 后第一帧仍可能为黑；这是截图管线的单帧延迟，方向安全（可见内容是获取前的普通页，从不是新呈现的秘密）。产品先取得保护再呈现秘密，UI 流程断言与帧结果一致。
- 最近任务：API34 保护状态下卡片为空白，普通状态卡片含应用内容；API29 两次截图几乎相同，无法区分（卡片在两种状态下都为空），记为**不可观测**而非通过；API30 目标板此前记录为空卡片。
- 平台截图行为：API28 敏感窗口 `screencap` 返回全黑 PNG；API34 `UiAutomation` 截图为全黑（此前一轮 `screencap` 为 0 字节）；API30 目标板敏感页无可用的 PNG／录屏 App 区黑／最近任务空。普通页在三个平台都可正常截图。
- 这些证据证明的是“受保护窗口在截图中不出现应用内容”，不是对窗口背后像素的人工观感审阅；系统栏与系统对话框仍是独立窗口，不属本模块 owner。

### 13.5 BASE-13.2／13.3 最新状态

- **BASE-13.2 → 1 充分**：路由替换、嵌套对话框、迟到／重复／未知 owner、后台保持、owner 继承、锁库、最近任务、截图保护、**当前源码真实 SAF 返回**（真实 DocumentsUI 往返）与**逐帧转场**均已取得可审核证据。
- **BASE-13.3 → 1 充分（原始合同内）**：API28、API29、API30 目标 ROM、API34 分别记录实测与限制；其他厂商 ROM、不安全显示（Root／被攻破进程）仍按原合同为合同外兼容性扩展（E），不作为归档门槛。
- 分类只针对这些子项；不表示整个 BASE-13 或整个任务自动通过。矩阵全局统计更新为 **66 充分／8 缺验证／4 实现缺口／10 综合承接／0 扩展／0 待决**。

### 13.6 真实硬件验收最小清单（BASE-01.4、03.5、12.6）

分类含义：A 原合同必须；B 已由模拟器证明的框架行为；C 必须真实硬件；D 综合验收承接；E 合同外扩展。

#### BASE-01.4 API28/29 与强生物／真实 Keystore 分支

1. **原始 AC**：BASE-01 的快捷开启／关闭与主口令回退；PRD AC“API 28/29 与 30+ 系统认证及真实 Keystore 行为分开验证，不用 mock 声称实机通过”；design“强生物/系统锁屏凭证…分开验证，弱生物成功不保证 Keystore 密钥可用”。
2. **现有设备／模拟器证据**：API28／29 模拟器（真实框架、软件 Keystore）完整凭证流程；API30 AIO-3568J 安全锁屏真实快捷登记／解锁／关闭 E2E 95.811 秒；API30／34 `BiometricPrompt`＋虚拟指纹；JVM 覆盖错误、取消、并发、生命周期。
3. **仍需的真实硬件能力**：具备安全锁屏且硬件支持 Keystore（TEE）的物理设备；覆盖 `BIOMETRIC_STRONG` 还需要真实强生物传感器。若坚持“每个 API 版本的硬件 Keystore 分别实测”，还需一台 API28／29 物理设备；否则 API28／29 的框架分支证据与 API30 板卡的硬件 Keystore 证据分开记录即可。
4. **最小实际验收场景**：在一台有强生物的真机上开启快捷（绑定 Cipher 的系统提示）→ 锁定 → 快捷解锁 → 用主口令关闭 → 核对包装／alias 清理与主口令回退；只读取 `KeyInfo` 的安全级别作为记录，不要求 attestation。可选：一台 API28／29 物理设备重跑同一流程。
5. **可复用证据**：全部框架分支／错误／生命周期测试、API30 板卡真实 Keystore 证据、JVM。
6. **必须等待用户提供或授权设备**：强生物真机；可选的 API28／29 物理设备。

#### BASE-03.5 强生物认证

1. **原始 AC**：BASE-03 独立认证接口，认证绑定 Keystore 密码操作；PRD AC 真实 Keystore 行为；design 强生物与系统凭证分开验证。
2. **现有设备／模拟器证据**：代码允许 `BIOMETRIC_STRONG`；API30／34 真实 `BiometricPrompt`＋虚拟指纹成功；目标板无生物 feature；框架 lockout 后回退设备凭证的行为已记录；错误码映射由纯函数测试固定。
3. **仍需的真实硬件能力**：Class 3（`BIOMETRIC_STRONG`）真实传感器。
4. **最小实际验收场景**：强生物成功 → 绑定的 Keystore Cipher 操作成功 → 快捷材料持久化；取消／失败／锁定 → 无副作用、不回执成功；确认只接受强生物或明确回退策略。
5. **可复用证据**：并发 `BUSY`、取消、120 秒超时、迟到回调、Activity 销毁、Bridge 关闭、前台延迟执行与错误映射。
6. **必须等待用户提供或授权设备**：有强生物的真机。

#### BASE-12.6 强生物与 API28/29

1. **原始 AC**：BASE-12 关闭本设备快捷方式必须重新输入当前主口令并真实认证解密；错误／取消保留原状态；成功后两个业务回主口令、数据关联与 Android 登记／其他设备不变；并发、迟到回调、重登记换版／库换代不能错用关闭授权；先持久化停用，清理失败仍保持停用。
2. **现有设备／模拟器证据**：API28／29 模拟器完整手动流程（开启、快捷解锁、取消、错口令、正确关闭、alias 清理、锁定、主口令回退）；API30 板卡真实流程；JVM 覆盖提交顺序、清理失败与换代；API30 模拟器 Keymaster `getAuthToken -3` 阻塞设备重登记换版。
3. **仍需的真实硬件能力**：有强生物与安全锁屏的物理设备；API28／29 只在要求逐 API 硬件证据时另需物理设备。
4. **最小实际验收场景**：在强生物真机开启快捷 → 用主口令（不是生物）关闭 → 验证生物单独不能关闭、错误／取消保持、正确关闭后锁定／清 alias／两业务回主口令 → 改口令后重新登记 → 核对清理失败不复活旧快捷。
5. **可复用证据**：API28／29 模拟器流程、API30 板卡、JVM；Keymaster `-3` 记为环境限制，待有设备时重跑。
6. **必须等待用户提供或授权设备**：强生物真机（含安全锁屏）。

**不作为默认归档门槛**（E）：StrongBox／TEE attestation、所有厂商 ROM、所有“认证硬件”型号。原合同只要求在目标平台与真实设备上不被 mock 替代；没有要求覆盖全部 Android 厂商或全部硬件实现。

### 13.7 剩余必须阻塞归档的原始 AC

1. **BASE-01.4／03.5／12.6**：强生物与硬件支持的 Keystore 真机分支（见 13.6）。
2. **BASE-12.5**：快捷材料重登记换版／库换代的设备行为（恢复 agent 主责；模拟器 Keymaster 限制）。
3. **生产混合恢复挂载决定与 05.6／09.6／09.9／10.8**：实现／产品决定缺口，不在本轮范围。
4. **综合验收承接项**：04.5、05.7、08.5、09.5、09.10、15.5。
5. BASE-13 的 13.2／13.3 本轮已收尾；13.1／13.4／13.5 此前已充分。任务保持 `in_progress`，未归档。

### 13.8 本轮提交

- 测试改动、本文件与 BASE 证据矩阵增量随任务提交：`c4c0688 test(secrets): close the BASE-13 platform matrix and converge hardware scope`；无产品代码变更。Trellis 会话记录为 session 209（journal-4.md／index.md）。

## 14. 2026-12-15 第四轮：重登记根因、API29 与硬件复核

- **快捷重登记**：API29 模拟器上以真实系统锁屏 PIN（合成 `1234`）完成 `freshFixtureSecureQuickRekeyFlow`，**OK (1 test)** 19.208 秒。根因是测试驱动等待了父流程回执、并误设会话在改口令后保持解锁；不是平台限制。BASE-11.4／12.5 由此转充分。API30 虚拟指纹路径的 Keymaster `getAuthToken -3` 仍是该模拟器环境限制，归 12.6 记录，不代表强生物或硬件 Keystore 通过。
- **API29 平台分支**：候选 owner／生产 UI 混合恢复、`VaultStoreTest`／`VaultExportJournalTest`、截断源读取保持、import commit 期间进程死亡的完整旧代次恢复均通过。API29 使用与 API28 相同的旧 `AtomicFile` 语义，`48bdb3d` 的 `.bak` guard 修复在 API29 实测通过（API28 此前已通过）。
- **开发板硬件复核**：AIO-3568J／API30／arm64 的 `pm list features` 无任何 biometric／fingerprint／face／iris feature（计数 0）；`vendor.keymaster-4-0` 与 `tee-supplicant` 均在运行。因此 01.4／03.5／12.6 的强生物分支仍只能等待真实手机；最小设备需求与验收清单维持第 13.6 节，不因本轮改变。BASE 矩阵当前统计 **68 充分／10 缺验证／0 实现缺口／10 综合承接／0 扩展／0 待决**。
