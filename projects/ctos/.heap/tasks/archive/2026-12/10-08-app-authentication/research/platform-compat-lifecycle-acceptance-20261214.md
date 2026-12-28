# 公共认证平台兼容性与生命周期验收（API28／29／34 模拟器）

日期：2026-12-14
任务：[10-08-app-authentication](../prd.md)（不新建任务，保持 `in_progress`）
范围：BASE-03、BASE-08、BASE-12、BASE-13、BASE-14 的平台兼容性与生命周期证据；不重新审计其他 BASE 子项，不改变混合恢复产品语义，不操作真实设备、个人账号或真实用户数据。
基线：[BASE 证据矩阵](base-ac-evidence-matrix-20261214.md)。

## 0. 结论摘要

- 在 `lab-aio:/opt/android-qemu` 的专用模拟器上实际执行了 API28（`android-9`）、API29（`android-10`）与 API34（`android-14`）；API30（`android-11`）整轮被并发 agent 会话占用，本轮**未启动、未使用**。
- 模拟器均为 x86_64 AOSP `userdebug`，没有 ARM 转译。ctOS 产品 APK 只有 arm64-v8a，因此本轮在隔离工作树中用 `-Ptarget-platform=android-x64` 构建了含 Flutter x86_64 引擎的**测试专用** APK；不扩大产品 ABI，不改变发布产物。
- 已通过：API28／29／34 的公共库会话与窗口生命周期、后台保留／零秒／手动锁、TOTP 主动复制（真实 Flutter 按钮与 `ClipData` 敏感标记）、API28／29 的完整系统凭证快捷开启／解锁／关闭流程、API28 的真实熄屏锁定。
- 发现并修复一个真实产品缺陷：`AppSecretsBridge` 关闭后迟到终态回调在主线程抛 `RejectedExecutionException` 导致进程崩溃。修复后 `AppSecretsLifecycleTest` 在 API28／29／34 全部通过。
- 强生物认证、硬件支持的 Keystore、真实设备锁屏／进程死亡仍未验收；模拟器使用软件 Keystore 与虚拟生物硬件，不能冒充真实硬件结果。API34 的 `BiometricPrompt` 未登记生物时无法用 adb 键盘导航自动完成，因而 API34 手动快捷认证流程未完成。

## 1. 授权、实例与环境能力核实

用户本轮授权使用 `ssh lab-aio` 上 `/opt/android-qemu/` 的专用隔离 Android 测试模拟器，并要求与并发的 P2 混合恢复 agent 使用不同实例。

| 实例 | Android | API | 本轮用途 | 能力核实 |
| --- | --- | ---: | --- | --- |
| `android-9` | Android 9 | 28 | 实际执行 | `ro.product.cpu.abilist=x86_64,x86`；`pm list features` 含 `android.hardware.fingerprint`；已设合成 PIN 1234 |
| `android-10` | Android 10 | 29 | 实际执行 | `ro.product.cpu.abilist=x86_64,x86`；`ro.dalvik.vm.native.bridge=libzygisk.so`（Magisk Zygisk，不是 ARM 转译）；含 `android.hardware.fingerprint`、`android.software.secure_lock_screen`；合成 PIN 1234 |
| `android-11` | Android 11 | 30 | **未使用** | 首次尝试使用时已被另一个 agent 会话启动，之后 `lab.sh status 11` 持续显示 running；按“不同实例”授权不抢占 |
| `android-14` | Android 14 | 34 | 实际执行 | `ro.product.cpu.abilist=x86_64`；`ro.dalvik.vm.native.bridge=0`；含 fingerprint／face／secure_lock_screen 特性；合成 PIN 1234（管理流程前清除） |

说明：

- `android-8.1` 为 API27，低于产品 `minSdk 28`，未使用。
- 所有镜像为 AOSP `userdebug`（Magisk 31.1、Vector 2.2），不是真实 ARM 手机或厂商 ROM；没有 Google Play，也没有 ARM 转译。
- 模拟器的 Keystore 是软件实现的，指纹传感器是虚拟设备，未登记真实生物特征。本文件所有 BASE-03／12 结果只代表 **Android 框架流程在模拟器上** 的行为，不代表硬件支持的安全密钥或强生物验收。
- 测试库、PIN 与 TOTP 种子均为合成数据；没有读取或修改个人数据，没有操作真实 SSH 账号。

## 2. 构建快照与产物

产品 APK 仅打包 `arm64-v8a`（`android/app/build.gradle` 的 `abiFilters` 与自定义 JNI 均为 ARM64）。为使 Flutter／Java 层能在 x86_64 模拟器运行：

- 在 `git worktree` 隔离副本 `/tmp/opencode/ctos-appauth-x86`（detached HEAD `96b8e4d`）中构建，使用项目 `hako-env.sh` 的同一容器工具链，但把 `.devhome` 只读式共享挂载，避免与主工作树并发的 Gradle 输出冲突。
- 构建参数 `-Ptarget-platform=android-x64` 只让 Flutter 产出 x86_64 引擎；自定义 ARM64 JNI 库仍可能被打包但本轮测试从不加载它们（涉及 SSH／PTY／Python native 的测试不在本轮范围）。
- 这是验收用测试构建，不是产品 ABI 扩展；`abiFilters`、发布产物与 ABI 合同未改。
- 隔离工作树另外临时移除了 `integration_test` dev dependency（离线构建时该插件未进入 Java classpath，生成了引用它的 plugin registrant）。该改动只在 `/tmp/opencode` 测试副本中，不进入产品工作树。

本轮最终 APK（工作树内，SHA-256）：

| 产物 | SHA-256 |
| --- | --- |
| 正常 `app-release.apk` | `c8b5edc561e57f72b41ac04f160b2380b5cdbb9b9984f49db228aa678bffd02d` |
| 正常 `app-release-androidTest.apk` | `980f2ab552c320e0934a0e50d350ac51ba49ff6e6fdf9c754413f58d2a65dafe` |
| fixture `app-secretsFixture-release.apk` | `720a684cbb9020532f43741dbccc00b9c8e55610023fafb52cc791466a3c7478` |
| fixture `app-secretsFixture-release-androidTest.apk` | `07a72a4165c26fc54880404cd4e59396957d97b801ef02312bfdda625d3eb2a7` |

API29／34 的部分 fixture 流程在**修复前的第一版测试 APK**上执行；API28 与所有生命周期回归在**最终产品 APK**（`c8b5edc5…`）上执行（测试 APK 随后又为新增的按需熄屏测试重建，产品代码未变）。两版唯一产品差异是第 3 节的关闭路径修复，不参与 TOTP／快捷认证正常流程；修复路径本身已由最终产品 APK 的三平台生命周期回归覆盖。

隔离工作树最终 `:app:lintRelease`：**0 error / 3 warning**（`QueryPermissionsNeeded`、`DataExtractionRules`、`StaticFieldLeak`），构建成功。

## 3. 发现的产品缺陷与修复

### 3.1 `AppSecretsBridge` 关闭后迟到回调导致主线程崩溃（已修复）

- **现象**：API29 模拟器上整类运行 `AppSecretsLifecycleTest` 时，`closedBridgeCannotAffectNewContextOrResubmitLatePickerWork` 使进程崩溃；单独运行同一方法却通过，说明是回调排序竞态。
- **堆栈**：`FATAL EXCEPTION: main` → `java.util.concurrent.RejectedExecutionException` → `AppSecretsBridge.cleanupRequest(AppSecretsBridge.java:908)` ← `finishUnchecked` ← `finish` ← `exportFailure`。线程池显示 `Terminated`。
- **根因**：`AppSecretsBridge.close()` 先取消活动请求并排队清理，然后让 worker 关闭；导出失败回调在主线程迟到执行 `finish`，`cleanupRequest` 仍无条件 `worker.execute(totpPreviews::retireInvalid)`（导入预览取消路径同样如此），线程池终止后拒绝执行，异常抛在主线程导致整个进程崩溃，终态回执也无法交付。
- **修复**：新增 `executeOnWorker`，在 worker 已关闭时忽略 `RejectedExecutionException`；`cleanupRequest` 的两处清理提交改用它。已排队的 owner 清理在关闭前已经入队，因此不丢失清理，只避免重复提交。未改变恢复、授权、会话或混合恢复语义。
- **回归**：修复前 API29 整类崩溃；修复后 `AppSecretsLifecycleTest` 在 API28、API29、API34 全部通过，包括原崩溃方法。已留存日志：API28 与平台测试合并运行 OK (9 tests)（生命周期 6 项）；API29 生命周期 OK (6 tests)；API34 与平台测试合并运行 OK (9 tests)（生命周期 6 项）。按需熄屏测试另以单项运行通过。

### 3.2 测试机制适配：API28 权限对话框 owner（仅测试）

API28 的运行时权限对话框属于 `com.android.packageinstaller`，原 `TotpUiFlowTest` 只识别 `com.android.permissioncontroller`／`com.google.android.permissioncontroller`，导致相机权限拒绝恢复步骤在 API28 失败。现接受旧 owner，仍然只点击本 fixture 自己请求的 `permission_deny_button`。修复后 API28 完整 TOTP UI 流程通过。

### 3.3 新增按需真实熄屏测试（仅测试）

`AppSecretsLifecycleTest#actualScreenOffLocksTheForegroundSession` 由 `-e ctosScreenOffLock true` 显式启用：解锁后调用平台 `GLOBAL_ACTION_LOCK_SCREEN`，断言真实 `ACTION_SCREEN_OFF` 广播使前台会话锁定。默认跳过，因为它会把设备留在锁屏。API28 实际执行通过（2.431 秒，`/tmp/opencode/api28-screenoff.txt`），随后由协调会话输入合成 PIN 恢复。

## 4. BASE 子项前后状态

只列本轮触及的行；分类沿用[证据矩阵](base-ac-evidence-matrix-20261214.md)的 1–6 定义。“后”不表示整个 BASE 通过。

| 子项 | 前 | 后 | 本轮证据与边界 |
| --- | --- | --- | --- |
| 03.1 独立接口、请求绑定、旧授权不延长会话 | 1 | 1 | API28／29／34 宿主桥接与窗口所有权实测；无全局布尔值接口未变 |
| 03.3 API30 成功／取消／错口令 | 1 | 1 | 保留原 API30 板证据；本轮 API28／29 另测凭证成功、取消、错口令（模拟器软件 Keystore） |
| 03.4 并发 BUSY、锁定、超时、后台、销毁、迟到回调 | 2 | 2 | 迟到回调／关闭路径已实测并修复；`BUSY`、120 秒期限、并发快捷请求仍无直接平台测试 |
| 03.5 强生物认证 | 2 | 2 | 模拟器只有虚拟指纹且未登记；本轮未执行，不能以模拟器冒充强生物硬件 |
| 03.6 API28/29 凭证流程 | 2 | 2 | API28／29 框架 `ConfirmDeviceCredentialIntent` 流程已实际执行并通过；真实硬件 Keystore 仍需真机 |
| 08.1／08.2 共享会话、30/0/正数、手动锁 | 1 | 1 | API28／29／34 复验：Home 宽限、到期、零秒、手动锁、锁定后拒绝 |
| 08.3 真实锁屏事件与进程重启／死亡 | 2 | 2 | API28 真实 `SCREEN_OFF` 锁定通过；进程死亡未执行 |
| 08.6 API28/29 会话与锁屏 | 2 | 2 | API28／29 会话、零秒、Home、手动锁实测；真实熄屏只在 API28 实测通过；真实设备仍待 |
| 12.1–12.4 关闭快捷的本次口令、错误／取消保持、清理、先持久化 | 1 | 1 | API28／29 完整手动流程复验：开启、快捷解锁、取消、错口令、正确关闭、alias 清理、锁定、主口令回退 |
| 12.5 并发快捷请求、迟到回调、换版、库换代 | 2 | 2 | 关闭路径迟到回调缺陷已修复并回归；并发快捷请求／换代仍无直接测试 |
| 12.6 强生物与 API28/29 | 2 | 2 | API28／29 框架流程已验；强生物与硬件 Keystore 仍需真机 |
| 13.1 敏感页保护、普通页恢复 | 1 | 1 | API28／29／34 窗口 owner 状态实测；API34 真截图在敏感页返回 0 字节，普通页正常 650,843 字节 PNG |
| 13.2 嵌套对话框、路由替换、迟到回调、锁库、SAF 返回 | 2 | 2 | 路由／手动锁／前后台切换已随流程覆盖；逐帧转场与完整 SAF 返回矩阵未验 |
| 13.3 API28/29、其他 ROM、不安全显示、逐帧 | 2 | 2 | API28／29／34 已部分执行；其他 ROM、不安全显示、逐帧转场未验 |
| 13.5 后台宽限不泄露任务预览 | 1 | 1 | 未新增最近任务截图证据；后台宽限期间验证码不发布由流程断言 |
| 14.1 主动复制、当前码、敏感标记、会话检查 | 1 | 1 | API28／29／34 真实 Flutter“复制验证码”按钮后读回 `ClipData`：label `ctOS code`、`IS_SENSITIVE`、当前 RFC 码 |
| 14.5 实际 Flutter 复制按钮 E2E | 2 | 1 | API28／29／34 模拟器实际执行；目标板未重跑 |

未列出的 BASE 子项没有重新审计或改判；矩阵的全局统计不因本文件改写。API30 本轮没有新结果。

## 5. 实际执行记录

### 5.1 API28（`android-9`）

| 场景 | 结果 | 时间 | 关键证据 |
| --- | --- | ---: | --- |
| `TotpUiFlowTest#freshFixtureTotpUiFlow`（`ctosTotpUiFixture=true`、`ctosTotpClipboardCopy=true`） | 通过 | 34.441 秒 | 首次运行在相机权限步骤失败（API28 的权限 owner 是 `com.android.packageinstaller`，原测试未识别）；测试适配后通过，复制、Home 宽限、手动锁、相机拒绝、删除、零秒最终清理阶段全部通过 |
| `AppSecretsUiFlowTest#freshFixtureManualSecureQuickAuthenticationFlow`（`ctosManualSecureQuickAuth=true`） | 通过 | 20.071 秒 | 两次真实 `ConfirmLockPassword`，PIN 驱动 |
| `AppSecretsLifecycleTest` | 通过 | 与平台测试合并运行 OK (9 tests)，30.849 秒 | 6 项生命周期＋3 项平台（其中 1 项跳过）；含关闭后迟到回调回归 |
| `actualScreenOffLocksTheForegroundSession`（`ctosScreenOffLock=true`） | 通过 | 2.431 秒 | 真实 `SCREEN_OFF`，会话锁定（`/tmp/opencode/api28-screenoff.txt`） |
| `SecretsPlatformTest` | 2 通过／1 跳过 | — | 跳过的“无安全锁屏拒绝快捷”因设备已设 PIN，按 `Assume` 跳过；窗口嵌套 owner 与真实 Android KDF／GCM 管理流程通过 |

### 5.2 API29（`android-10`）

| 场景 | 结果 | 时间 | 关键证据 |
| --- | --- | ---: | --- |
| `TotpUiFlowTest#freshFixtureTotpUiFlow`（含剪贴板） | 通过 | 36.813 秒 | 最终 APK；12 个阶段全部通过（日志 `api29-totp-final-logcat.txt`，run `a059a5f5-7c74-4840-9df4-62100991cc96`） |
| `AppSecretsUiFlowTest#freshFixtureManualSecureQuickAuthenticationFlow` | 通过 | 18.705 秒 | 两次真实 `ConfirmLockPassword`，PIN 驱动；10 个阶段全部通过（日志 `api29-manual-final-logcat.txt`，run `1a7e088b-8f62-4b40-b344-385ee0bcf482`） |
| `AppSecretsLifecycleTest` | 通过 6 项 | 25.407 秒 | 修复后；修复前同一整类在关闭回调测试崩溃 |
| `SecretsPlatformTest` | 2 通过／1 跳过 | — | 同 API28 的 PIN 跳过原因 |

### 5.3 API34（`android-14`）

| 场景 | 结果 | 时间 | 关键证据 |
| --- | --- | ---: | --- |
| `AppSecretsLifecycleTest`＋`SecretsPlatformTest` | 通过 9 项（含 1 跳过） | 31.924 秒 | 修复后；含真实窗口 owner 与 KDF 流程 |
| `TotpUiFlowTest#freshFixtureTotpUiFlow`（含剪贴板） | 通过（第二次） | 29.78 秒 | 第一次 10.316 秒失败于预览页滚动守卫“Page scroll must remain in the same active window”，属 UI 自动化时序波动；第二次全部阶段通过 |
| `AppSecretsUiFlowTest#freshFixtureManagementOnlyFlow` | 通过 | 13.061 秒 | 创建、错配、锁定、错口令、正确解锁、改口令、旧口令拒绝 |
| `freshFixtureManualSecureQuickAuthenticationFlow` | **未完成** | 95.415 秒 | 驱动日志 `/tmp/opencode/api34-manual-attempt.txt`：反复 `pin-fallback-keynav`、`PIN_ENTRIES=0 PIN_TAPS=0`，最终 `Human system authentication did not complete`。uiautomator 在该 `BiometricPrompt` 前台时只能取到桌面节点，adb 键盘导航无法到达 PIN 回退；模拟器未登记生物特征。没有取得可通过的成功证据，不据此判产品失败 |

### 5.4 API30（`android-11`）

未执行：首次尝试启动时该实例已由并发 agent 会话持有，之后保持 running。没有启动、安装或读取该实例；API30 的现有行为仍引用此前 AIO-3568J／API30 板证据与 JVM 结果，本文件不新增结论。

## 6. 平台差异与限制

- **API28／29 与 API30+ 分支不同**：`AppAuthentication` 在 API<30 使用 `KeyguardManager.createConfirmDeviceCredentialIntent` 与 120 秒认证有效期密钥；API30+ 使用带 `CryptoObject` 的 `BiometricPrompt`。API28／29 的凭证流程可以由 adb 驱动 PIN 完成；API34 的 `BiometricPrompt` 无法由 adb 键盘导航驱动，未登记生物特征时没有可自动化的成功路径（实际尝试见 5.3）。
- **模拟器不是硬件安全边界**：软件 Keystore、虚拟指纹、无真实 TEE／StrongBox。API28／29 的成功只能证明框架流程和产品分支，不证明硬件支持密钥或强生物。
- **截图保护**：API34 在敏感 TOTP 页前台时执行 `screencap` 两次均得到 0 字节（`/tmp/opencode/api34-secure-{1,2}.png`），普通桌面页得到完整 650,843 字节 PNG（`/tmp/opencode/api34-ordinary.png`）；这与 `FLAG_SECURE` 及 `setRecentsScreenshotEnabled(false)`（API33+）合同一致。最近任务卡片的直接图像仍未单独验证。
- **模拟器图形问题（当轮观察，未留存日志）**：API29 首次运行普通应用时曾在模拟器图形层崩溃，重试通过；堆栈不含 ctOS 帧。因未保存 logcat，此条不作为可审核证据，只作为环境噪声提示。
- **x86_64 测试构建**：只用于让 Flutter／Java 层在模拟器执行；不涉及 SSH／PTY／Python native 路径，也不改变产品 ABI。

## 7. 通过／失败／环境受限／仍需真机

- **本轮通过**：API28／29／34 的 BASE-08 会话、BASE-13 窗口 owner、BASE-14 主动复制；API28／29 的 BASE-03 系统凭证流程与 BASE-12 开启／关闭快捷；API28 的真实熄屏锁定；三平台的生命周期整类回归。
- **本轮失败后修复并通过**：`AppSecretsBridge` 关闭后迟到回调崩溃（产品）；API28 权限对话框 owner 识别（测试）；API34 Totp 预览滚动一次时序波动（重试通过）。
- **环境受限**：API30 实例被并发会话占用；API34 `BiometricPrompt` 无已登记生物特征，adb 无法驱动 PIN 回退；API28／29／34 均为 x86_64 软件 Keystore。
- **仍需真机／真实硬件**：硬件支持的 Keystore、强生物、真实锁屏与进程死亡、`BUSY`／120 秒超时／并发快捷请求、API30 `BiometricPrompt` 成功路径、目标板重跑 BASE-13／14。

## 8. 最小剩余验收范围

1. API30 实例空闲时补跑同一套生命周期与 TOTP 流程（不接管其他会话的实例）。
2. 在真实设备上执行：硬件 Keystore 的快捷开启／解锁／关闭、强生物（若有）、真实锁屏与进程死亡、并发 BUSY／超时。
3. API30+ 手动快捷认证需要已登记生物特征或人工操作；本轮只记录在 `BiometricPrompt` 处无法自动驱动的限制。
4. 其他 BASE 行（混合恢复 P2、跨设备 SAF、两业务联合）继续由原矩阵与综合验收承接；本轮未改变其状态。

## 9. 复现命令

构建（隔离工作树，`-x` 只跳过本机用不到的原生任务）：

```sh
./gradlew --offline -PctosSecretsUiFixture=true -Ptarget-platform=android-x64 \
  :app:assembleSecretsFixtureRelease :app:assembleSecretsFixtureReleaseAndroidTest \
  -x :app:compilePty -x :app:compileSshProductionObjects -x :app:compileSshConfigEvaluator \
  -x :app:compileSshFiles -x :app:compilePythonExecutable -x :app:compileHftpRelay
```

正常变体去掉 fixture 参数并改为 `:app:assembleRelease :app:assembleReleaseAndroidTest`。

设备（`V` 为 `9`／`10`／`14`）：

```sh
./lab.sh start V
./lab.sh adb V shell locksettings set-pin 1234      # 已有凭证时先 clear --old 1234
./lab.sh adb V install -r app-secretsFixture-release.apk
./lab.sh adb V install -r app-secretsFixture-release-androidTest.apk
./lab.sh adb V shell am instrument -w -r \
  -e class im.majo.ctos.TotpUiFlowTest#freshFixtureTotpUiFlow \
  -e ctosTotpUiFixture true -e ctosTotpClipboardCopy true \
  im.majo.ctos.secretsfixture.test/androidx.test.runner.AndroidJUnitRunner
```

手动快捷认证由外部驱动脚本完成：轮询 `dumpsys window` 的 `mCurrentFocus`，在 API28／29 的 `ConfirmLockPassword` 出现时输入合成 PIN 并回车。API30+ 的 `BiometricPrompt` 不能这样驱动（见第 6 节）。

正常变体：

```sh
./lab.sh adb V shell am instrument -w -r \
  -e class im.majo.ctos.AppSecretsLifecycleTest,im.majo.ctos.SecretsPlatformTest \
  im.majo.ctos.test/androidx.test.runner.AndroidJUnitRunner
# 真实熄屏（设备随后留在锁屏，需要外部输入 PIN 解锁）：
./lab.sh adb V shell am instrument -w -r \
  -e class im.majo.ctos.AppSecretsLifecycleTest#actualScreenOffLocksTheForegroundSession \
  -e ctosScreenOffLock true im.majo.ctos.test/androidx.test.runner.AndroidJUnitRunner
```

## 10. 明确未声称的内容

- 未声称 API30 本轮通过，也未用 API28／29 结果替代 API30。
- 未声称强生物、硬件 Keystore 或真实设备锁屏／进程死亡通过。
- 未声称整个 BASE-03／08／12／13／14 通过；分类按子项，不代表整个 BASE。
- 未启用生产混合恢复，未修改其产品语义，未归档任务，未提交或替换发布产物。

## 11. 独立复核

由独立子代理对产品／测试 diff 与本文件做只读复核，共三轮：第一轮确认 diff 只含有界关闭路径修复与测试适配，但指出本文件若干数字和证据归属错误；第二轮核对修正后仍指出 8 项；第三轮 7 项 PASS，剩余第 5 项按保存日志中的实际字符串（`pin-fallback-keynav`、`PIN_ENTRIES=0 PIN_TAPS=0`、`Human system authentication did not complete`、95.415 秒）改写并删除未记录的窗口属性声明。复核不修改源码、设备或测试结果。
