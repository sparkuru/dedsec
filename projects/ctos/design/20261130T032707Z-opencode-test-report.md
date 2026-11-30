# OpenCode 独立测试报告：SSH／公共秘密库遗留项（2026-11-30）

- 报告时间：2026-11-30T03:27:07Z（Asia/Singapore 11:27）
- 执行方：OpenCode 独立测试 session（operator-authorized；未创建 Trellis task，未领取或修改 Codex 测试单）
- 项目：`projects/ctos`
- 结论范围：仅覆盖本轮实际执行的 JVM、host 测试 JNI 与本机合成 peer；不包含 Android 设备、真实账号、真实服务器或 APK 安装。

## 1. 总体结果

| 项目 | 结果 | 实际覆盖 | 未覆盖边界 |
| --- | --- | --- | --- |
| 跳板 STOP 快照不等待 Cancellation 监视器 | **pass（JVM）** | 2 个新增 JVM 用例：监视器被持有、STOP 已发布时 `liveForJumpEffect()` 返回 false；STOP 后 `admitTerminalIo/admitOutput/admitFactoryStart` 均为 false | 未证明真实 JNI 排空、整条跳板链路或 `requestStop()` 获取 owner 监视器前的行为 |
| 库失效未知时原 SSH 文件视图本地拒绝 | **pass（JVM + 真实 host JNI lease）** | 2 个新增 JVM 用例（未知 begin 拒绝新用、checked -1 不拒绝且同 session 重试）；host JNI `vault-lease-*` 6 项、`vault-session-lease-*` 3 项、新增 `summary()` 本地拒绝断言 | `-1` 由测试钩子构造；不证明生产 JNI 会返回该值、物理释放、既有 borrow 或整链 |
| 独立 operation 取消的未知结果与 owner 保留 | **pass（JVM + 真实 host JNI）** | 4 个新增 JVM 用例（begin 抛错、lease revoke 抛错、确认清理、登记保留）；4 个新增 host JNI 场景（normal / begin-before / end-throws / revoke-unknown） | 未知 begin 后全局 invalidator 可能仍非零；未覆盖 role、callback、创建期与整链 |
| 首次取消与已准入 close 竞态 | **inconclusive（部分新结果）** | 当前源码上独立重跑 `SshTerminalSessionTest` 33 项全通过（含既有 8 项 fake Port 场景 + 新增 late-stop 场景） | 真实 session JNI close-first、真实 connector 重入、completion CAS 两侧精确交错未构造 |
| 真实 owner → terminal → 测试 JNI 的 Stop 预算 | **blocked** | 已构造真实 owner 在自身 executor 上创建 session/terminal 的夹具；预算步骤被合成 peer 根 shell 限制阻断 | 现有 mode 130 仍是测试内联 scheduler，不构成真实 owner 驱动 |
| native 在途效果 | **blocked** | 静态核对：现有可阻塞钩子仍在 admission 之前 | 需在 `main/cpp` 增加准入后屏障 |
| 独立 callback／session／vault 撤销 | **blocked（本轮推进 operation 切片）** | operation 切片已按上表验证 | 独立 callback/session/vault 的整链清理仍未统一 |
| 信任写入／STOP 回执 | **blocked** | 历史仅证明回执确认排序 | 产品信任写入与 STOP/mutation/operation 的统一保护未实现 |
| ProxyJump 逐跳认证、首次信任、多跳 | **blocked／未实现** | 源码证据：`SSH_JUMP_CHAIN_UNSUPPORTED`（多跳）、`SSH_JUMP_AUTH_UNSUPPORTED`（非已保存密码） | 需要产品实现与新的测试基线 |
| TCP 转发 | **未实现** | 仅配置解析/summary 字段（`local_forwards/remote_forwards`） | 无 LocalForward/RemoteForward/DynamicForward 数据通路 |
| SSH config 导入安全矩阵 | **blocked** | 现有 config JVM 套件随全量回归通过 | 最终批准矩阵未确定，未按矩阵执行越界/执行型/信任替换 |
| Android Service 生命周期 | **blocked** | 无 | 当前无设备连接、安装或测试动作授权 |
| 完整 JVM 回归 | **pass** | 70 套 / 1206 项，0 失败 0 错误 0 跳过 | 仅 JVM；不覆盖真实 JNI、设备或网络 |
| host 测试 JNI 矩阵 | **pass** | 默认矩阵 97 个 mode（99 条结果行）+ 124 个隔离场景；输入前后一致 | 合成 peer；不覆盖 Android、真实服务器、设备生命周期 |

## 2. 源码与环境身份

- 开始 HEAD：`e584855b187a27715914eacb0c4ad5fa76959e0c`。
- 结束 HEAD：`43971de38e2e7c67e9c9ecdcf760d2b8f7f63413`。期间另一 agent 提交了 `43971de chore(thanox-bridge): record compatibility investigation`，只改 `projects/thanox-bridge/.trellis/workspace/ice/*`，与本轮 ctos 输入无关。
- 真实工作树在测试前后相关输入 SHA-256 完全一致（`REAL_TREE_INPUTS_UNCHANGED`）；本轮没有修改、重置或清理真实工作树。
- 测试前 dirty 状态与 diffstat：`build/opencode-20261130T1120Z/snapshots/dirty_before.txt`、`diffstat_before.txt`；测试后：`dirty_after.txt`。真实工作树仍包含用户与其他 agent 的未提交改动。
- 测试单固定输入核对：`SshSessionOwner.java` `06d9bed5…`、`SshNativeSession.java` `23959ea2…`、`SshTerminalSession.java` `871cbb4f…`、`SshNativeCallbackAdapter.java` `3ccdaa7a…`、`SshPasswordConnector.java` `d68aa4cf…`、`VaultSession.java` `098abc5b…`、`SshPublicFileLease.java` `59e828f8…`、`VaultOperation.java` `be3ea900…`、`AppSecrets.java` `c3e96eae…`、`build.gradle` `41a2db98…`、`gradlew` `51c30079…`、`hako` `0b484a96…`、`hako-env.sh` `97ceb7cc…`，均与测试单一致。
- 完整输入清单（302 项）：`build/opencode-20261130T1120Z/snapshots/inputs_before.sha256`（SHA-256 `04a16e5441f1aa2a2ba82234ebc3b79a6e74917d613e7e7afd5419d1af74f3f6`），测试后同摘要。

### 2.1 隔离副本

- 路径：`build/opencode-test-20261130T1120Z/repo`（项目内 `build/` 下，未提交）。
- 生成方式：`rsync -a` 复制工作树（排除 `build/`、`.devhome/`、`.git/`、`dist/`、`.dart_tool/`、`.ruff_cache/`），再复制 `.devhome`（11G）与 `build/ssh-native-g1`（1.2G），并恢复 `.dart_tool`。
- 隔离副本中的产品源码与真实工作树逐字节一致；仅下列测试文件被修改。
- 说明：隔离副本位于真实仓库 `build/` 内，`git status` 会向上找到父仓库；本轮未依赖该副本内的 git 元数据。

### 2.2 测试专用改动（仅隔离副本）

| 文件 | 内容 | 补丁 |
| --- | --- | --- |
| `SshSessionOwnerTest.java` | 新增 `jumpEffectSnapshotDoesNotWaitForHeldCancellationMonitor`、`jumpEffectSnapshotIsNotLaterEffectPermission` | `build/opencode-20261130T1120Z/patches/SshSessionOwnerTest.java.diff` |
| `SshTerminalSessionTest.java` | 新增 `lateStopAfterConfirmedCompletionDoesNotTouchClosedPort` | `patches/SshTerminalSessionTest.java.diff` |
| `VaultOperationTest.java` | 新增 4 项：begin 抛错、lease revoke 未知、确认幂等、登记保留 | `patches/VaultOperationTest.java.diff` |
| `VaultSessionTest.java` | 新增 2 项：未知 begin 本地拒绝、checked -1 重试 | `patches/VaultSessionTest.java.diff` |
| `jni-vault-chain/.../SshFreshVaultRealJniTest.java` | 新增 `operationCancellation`（4 场景）、`ownerStopBudgetStandalone`（未通过）、`root-shell-probe` 诊断；`vaultManagedLeaseFailure` 增加 `summary()` 拒绝断言 | `patches/SshFreshVaultRealJniTest.java.diff` |

补丁摘要：`build/opencode-20261130T1120Z/patches/patches.sha256`。未修改产品源码，未降低既有断言。

## 3. 实际命令与结果

所有命令在隔离副本中执行；工作目录除注明外为隔离副本根目录。

| # | 命令 | 结果 |
| --- | --- | --- |
| 1 | `./hako bash -lc 'cd android && ./gradlew :app:testReleaseUnitTest --rerun --tests …SshSessionOwnerTest …SshTerminalSessionTest …VaultOperationTest …VaultSessionTest --offline --console=plain'` | **exit 1**：`compileSshConfigEvaluator` 报 `noncanonical pinned input`（隔离副本缺少 `build/ssh-native-g1`） |
| 2 | 同上（复制 `build/ssh-native-g1` 后） | **exit 1**：`compileFlutterBuildRelease` 缺少 `.dart_tool/package_config.json` |
| 3 | 同上（恢复 `.dart_tool` 后） | **exit 1**：`VaultOperationTest` 编译错误（`CountingLease` 为 final，不能匿名继承） |
| 4 | 同上（改为非 final 后） | **exit 1**：92 项中 2 项失败——`unknownOuterBeginDenies…` 期望 `VAULT_LOCKED` 实得 `VAULT_CHANGED`；`explicitlyUnstarted…` 中测试替身 `revoke()` 未置 confirmed |
| 5 | 同上（修正测试假设后） | **exit 0**：92 项，0 失败；XML：`SshSessionOwnerTest 30`、`SshTerminalSessionTest 33`、`VaultOperationTest 7`、`VaultSessionTest 22` |
| 6 | `./hako bash -lc 'cd android && ./gradlew :app:testReleaseUnitTest --rerun --offline --console=plain'` | **exit 0**：70 套 / 1206 项，0 失败 0 错误 0 跳过 |
| 7 | `bash android/ssh/host-jni-vault-chain-test.sh --output build/opencode-20261130T1120Z/host-jni/run1` | **exit 1**：全部测试场景实际通过，但脚本结束时 `source inputs changed during the test`；原因是执行期间我修改了 pinned 测试文件 |
| 8 | 同上 `--output …/run2`（源码冻结后） | **exit 0**：默认矩阵 97 个 mode（99 条结果行）+ 124 个隔离场景；`SSH_FRESH_VAULT_JNI_INPUTS unchanged=pass` |
| 9 | `java … SshFreshVaultRealJniTest operation-cancel-{normal,begin-before,end-throws,revoke-unknown}` | **全部 exit 0**：分别输出 `confirmed=true` 与 `confirmed=false`，断言通过 |
| 10 | `java … SshFreshVaultRealJniTest owner-stop-budget` | **exit 1**：`IOException: synthetic peer pump failed`（真实 owner 打开根 shell 时） |
| 11 | `java … SshFreshVaultRealJniTest root-shell-probe` | **exit 0**：`admitted=false VaultException: The SSH session is no longer usable` |

中间失败与夹具迭代均保留在日志中，未只记录最后一轮。

### 3.1 全量 JVM 分布（节选）

`SshNativeSessionTest 149`、`SshTerminalSessionTest 33`、`SshSessionOwnerTest 30`、`SshProductionBridgeTest 38`、`SshManagedKnownHostsProviderTest 41`、`SshChangedHostFlowTest 42`、`VaultTest 43`、`VaultManifestLifecycleTest 25`、`VaultSessionTest 22`、`VaultOperationTest 7`。完整逐套计数：`build/opencode-20261130T1120Z/jvm/full-xml/`。

## 4. 历史证据补证：first-cancel-close-race

原始证据目录：`build/codex-wont-do/20261127T062718Z-gpt-6-ssh-first-cancel-close-race/20261130T011211Z-att1/`。

- `iteration/terminal-only.log`（SHA-256 `175596d8…`）：`32 tests completed, 4 failed`，退出码文件 `terminal-only.exit` 为 `EXIT:1`。
- 失败项：`factoryClosePublishingStopInCloseDoesNotDeadlockOrRepeatClose`、`closeAdmittedFirstDefersInitialStopAndSettlesOnce`、`unknownSharedInvalidationBeforeCancellationRetainsOwnerWithoutRetry`、`closeAdmittedFirstThenFailureAfterStopRetainsUnconfirmedOwner`；失败位置分别为该轮测试源码第 732、656、757、703 行。
- `iteration/terminal-only-2.log`（SHA-256 `501d0db9…`）：同一批 32 项通过，`terminal-only-2.exit` 为 `EXIT:0`。
- 原始基线测试：`original/SshTerminalSessionTest.java`（SHA-256 `9893e360…`，2026-11-25）；最终受测文件：`SshTerminalSessionTest.tested.java`（SHA-256 `3b28cd5e…`）。
- **证据缺口**：第一次失败时的测试源码未保存，只有失败日志、原始基线和最终版本。无法证明两次迭代之间只调整了夹具而没有削弱断言；本报告不推断失败原因。最终 32 项 XML（`xml/TEST-im.majo.ctos.SshTerminalSessionTest.xml`，SHA-256 `adc02eb1…`）只证明最终版本。
- 386 项清单未包含 `android/app/build.gradle`、`hako`、`hako-env.sh`、`android/gradlew` 的历史身份。当前身份已在本报告第 2 节给出，但不能替代当时快照。
- 本轮针对当前源码的 33 项是**新的独立结果**，不冒充历史补证。

## 5. 失败、阻塞与未覆盖

### 5.1 真实 owner Stop 预算（blocked）

两次具体现象：

1. 直接用 fixture 线程创建的 session 交给真实 owner：`SshNativeSession.terminalChain` 要求 event-loop 线程，owner 在自身 executor 构造 `NativePort` 时抛 `SSH session I/O must run on its event-loop thread`（`host-jni/owner-stop-budget.log`）。
2. 改为在 owner executor 上完成 vault/lease/callback/session/KEX/认证后：preamble 成功，owner 开始根 shell 时合成 peer 泵失败 `IOException: synthetic peer pump failed`（`host-jni/run2-owner-stop-budget.log`）。
3. 独立诊断：同一 fixture 在认证后直接 `beginShell` 也失败，`admitted=false VaultException: The SSH session is no longer usable`（`host-jni/root-shell-probe.log`）。说明当前合成 peer 夹具不支持“认证后根 shell”路径，与 owner 线程无关。

解除条件（交 Codex）：扩展合成 peer 支持认证后根 shell，或授权在测试夹具中把整条链的创建放到 owner executor 并补齐 peer 的 shell 握手；随后才能验证三轮预算、后续显式 Stop 和未知结果。现有 mode 130 仅为测试内联 scheduler，不能替代。

### 5.2 其余阻塞

- native 在途效果：唯一 post-admission 探针仍只覆盖 jump CHANNEL_OPEN 发送且无 Java 回调；需在 `main/cpp` 增加准入后屏障并更新 pinned 基线。
- 独立撤销：operation 切片已完成并验证；独立 callback/session/vault 撤销仍缺统一合同与实现。
- 信任写入：产品信任写入与 STOP/mutation/operation 的统一保护未实现；历史仅证明回执排序。
- ProxyJump：产品入口仅单跳 + 已保存密码；`SshPasswordConnector` 明确拒绝多跳和非保存密码。
- TCP 转发：只有配置 summary，没有转发数据通路。
- config 导入安全：最终安全矩阵未批准；本轮只跑既有 JVM 套件。
- Android Service：无设备授权，未执行 adb/安装/生命周期。

### 5.3 竞态未覆盖

- 真实 session JNI 的 close-first（callback/role/view 后续阶段）。
- 真实 `SshPasswordConnector.close` 的取消回调重入。
- completion CAS 在 `portCloseConfirmed` 之后、最终准入之前的精确交错；当前只能通过 closeHook 在 close 内部发布 STOP，无法确定性命中该窗口。

## 6. 建议 Codex 下一步

1. 扩展 host 合成 peer 的根 shell 支持，完成真实 owner Stop 预算；或提供测试可见的 session/executor 构造缝（产品改动需明确授权）。
2. 在 `main/cpp` 的测试钩子段增加“准入成功后、凭据复制/建包/发送前”的屏障，解锁 native 在途效果测试。
3. 统一独立 callback/session/vault 撤销合同并实现，再刷新对应测试单基线。
4. 实现产品信任写入与 STOP 的顺序保护。
5. 实现 ProxyJump 多跳、逐跳临时凭据/私钥/KBI、首次信任与重连。
6. 实现 native TCP 转发（LocalForward/RemoteForward/DynamicForward）及 Stop 清理。
7. 批准 config 导入安全矩阵后执行对应测试单。
8. 如需设备验证，先给出目标 serial、APK、动作与合成服务范围的明确授权。
9. 若需关闭 first-cancel-close-race 的历史补证，提供第一次失败时的测试源码或接受该项为 inconclusive。

## 7. 证据位置与摘要

根目录：`build/opencode-20261130T1120Z/`（1.7M）。

| 证据 | 路径 | SHA-256 |
| --- | --- | --- |
| 输入清单（前后一致） | `snapshots/inputs_before.sha256` / `inputs_after.sha256` | `04a16e54…` |
| 开始/结束状态 | `snapshots/start.txt`、`end.txt`、`dirty_before.txt`、`dirty_after.txt` | 见清单 |
| 定向 JVM XML | `jvm/targeted-xml/` + `jvm/targeted-xml.sha256` | 见清单 |
| 全量 JVM XML | `jvm/full-xml/`（70 个）+ `jvm/full-xml.sha256` | 见清单 |
| JVM 日志（含失败轮次） | `jvm/targeted-1..5.log`、`jvm/full-1.log` | 见清单 |
| 测试补丁 | `patches/*.diff` + `patches.sha256` | 见清单 |
| host JNI run2 | `host-jni/run2-logs/` + `host-jni/run2-logs.sha256` | 见清单 |
| 新增 operation 场景 | `host-jni/run2-operation-cancel-*.log` | 见清单 |
| owner 阻塞证据 | `host-jni/owner-stop-budget*.log`、`host-jni/root-shell-probe.log` | 见清单 |
| 全部证据清单 | `evidence-manifest.sha256` | `226d9cad700a8da9cff592c4dcad8311e49d71793c194808b6033092a3ae5bcf` |

保留位置：项目 `build/` 下，未提交；可被后续构建清理。隔离副本 `build/opencode-test-20261130T1120Z/repo` 保留完整受测测试源码与构建产物，供复核；清理前请先确认无其他 agent 使用。
