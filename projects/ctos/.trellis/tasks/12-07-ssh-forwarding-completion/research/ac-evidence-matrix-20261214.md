# 转发子任务 AC 证据矩阵（2026-12-14 结项评估）

本文件按 [子任务 PRD](../prd.md) 的六条 AC 逐项核对源码、测试与历史验收证据；它是工作矩阵，不是父任务签收结论。

## 快照与身份

- 受测快照：`486f56b`（独立 attempt 开始时的 HEAD；测试期间 HEAD 因并发归档 ProxyJump 移到 `e062c26`，23 个 pinned 文件无差异、350 文件输入清单前后一致）。
- 本轮改动只涉及转发：`SshForwardManager.java`、转发 JVM 测试、`SshProductDockerTest.java` 与 `openssh-jump-fixture.sh`；未修改 ProxyJump、配置导入／安全、公共秘密库或已归档任务。
- 真实 sshd 产物：主 agent 自测 `build/product-jump-20261214-forwarding-ac23b/`，独立 attempt `build/codex-wont-do/20261214T070252Z-subq-savant-ssh-forwarding-closeout/attempt-20261214T070700Z-subq-savant/product-jump/`；两者 `libctos_ssh_files.so` `4c2d64d9…`、`libctos_host_compat.so` `8f6e51ef…`、release `SshPasswordConnector.class` `03fce801…`。
- 历史证据按 [verification.md](../../../../design/verification.md) 的锚点引用；历史条目只证明其记录的旧快照。

## 分类

1. **已完成且证据充分**：实现存在，且当前或同范围证据覆盖该 AC。
2. **已实现但缺少验证**：实现存在，但具体场景没有可审核的运行证据。
3. **存在产品实现缺口**：实现与合同不一致；本轮未发现。
4. **已由综合验收明确承接**：子任务边界外，且 [综合验收计划](../../12-07-ssh-terminal-final-acceptance/research/device-acceptance-plan-20261210.md) 已明确列入（D5／D6／S2）。
5. **原始合同未要求的额外验证**：值得记录，但不在本子任务 AC 或父合同内。

## 逐项矩阵

### AC1 三类转发真实传输、多条／重复、适用 IPv4／IPv6

| 证据 | 结果 |
| --- | --- |
| [20261209-ssh-socks4-stop](../../../../design/verification.md#20261209-ssh-socks4-stop) | DynamicForward 同监听器 SOCKS5＋SOCKS4 读取真实目标 banner；Stop 解阻未完成握手 |
| [20261209-ssh-forward-config-duplicate-ipv6](../../../../design/verification.md#20261209-ssh-forward-config-duplicate-ipv6) | 相同 LocalForward 合并、`[::1]` loopback 实际转发 |
| [20261209-ssh-config-remote-forward](../../../../design/verification.md#20261209-ssh-config-remote-forward) | 固定端口 RemoteForward 经服务器监听读取真实 banner；零端口由 `remote-forward` 覆盖 |
| [20261209-ssh-jump-passphrase-save](../../../../design/verification.md#20261209-ssh-jump-passphrase-save) | 同轮复验 local／dynamic／remote／config 四模式 `cleanup=pass` |
| [20261207-ssh-forward-device](../../../../design/verification.md#20261207-ssh-forward-device) | 设备 LocalForward＋SOCKS5 真实 HTTP 请求／响应；Stop 后监听消失 |
| [20261211-ssh-device-acceptance-current](../../../../design/verification.md#20261211-ssh-device-acceptance-current) | 设备 integration test：LocalForward 18080 读到 banner、Stop 后拒连；SOCKS5 11080 分阶段握手与 Stop 通过；Android 运行时隔离 2 项通过 |
| 本轮 `build/product-jump-20261214-forwarding` | 当前快照重新通过：`local-forward`、`dynamic-forward`、`remote-forward`、`config-forward`、`config-forward-duplicate`、`config-forward-failures`、`config-remote-forward` 全部 `cleanup=pass peer=real-sshd` |

**分类：1（已完成且证据充分）**。边界：真实夹具以读取 banner 证明服务器→客户端方向，客户端→服务器由设备 HTTP 请求／SOCKS 请求及目标日志覆盖；Remote 的反向载荷没有单独回显。IPv6 只在 LocalForward loopback 实测；Dynamic／Remote 的 IPv6 与远端非 loopback 未测。设备 Remote 路径属 AC5／综合验收 D6，不是本 AC 的隔离夹具要求。

### AC2 冲突、服务器拒绝、目的地不可达、ExitOnForwardFailure 与回收

| 证据 | 结果 |
| --- | --- |
| [20261209-ssh-forward-denied-unreachable](../../../../design/verification.md#20261209-ssh-forward-denied-unreachable) | `PermitOpen` 拒绝与目的地无监听均关闭该连接、不产生 banner；listener 保留；`failureDetail` 保留 `SSH_FORWARD_OPEN` |
| [20261209-ssh-forward-config-duplicate-ipv6](../../../../design/verification.md#20261209-ssh-forward-config-duplicate-ipv6) | 端口冲突在 no 时记 `failed` 并保留其他监听；yes 时 `start()` 抛错并关闭全部监听；Stop 后拒连 |
| 本轮 `SshForwardManagerTest` 新增 3 项 | Remote 启动失败在 no 时记录稳定失败码／failed 状态与 detail；yes 时整次 `start()` 抛出原错误；Remote 未确认暴露被拒绝 |
| 本轮真实 sshd `config-remote-forward` | 远端端口被占用时一条监听成功、一条失败隔离；`ExitOnForwardFailure` yes 时整组停止并回收 15086；`cleanup=pass` |
| 独立 attempt `attempt-20261214T070700Z-subq-savant` | 同一快照复跑通过；测试单 `approved` |

**分类：1（已完成且证据充分，分层）**。边界：真实服务器策略拒绝以“远端端口被占用”表示，而不是 `PermitListen` 策略拒绝；两种都走服务器拒绝 `tcpip-forward` 的产品失败路径。Local／Dynamic 的 `PermitOpen` 拒绝与目的地不可达另见 12-09 证据。

### AC3 暴露范围展示、确认、拒绝、取消、配置变化与旧确认隔离

| 证据 | 结果 |
| --- | --- |
| `ssh_key_config_test.dart` 61 项（本轮） | 取消不发送请求；确认发送精确 digest；严格字段闭集；暴露位与 `serverDecided` 约束 |
| `SshDirectConfigPlanTest.versionSixCarriesForwardDeclarationsAndExposure`（本轮 25 项套件） | wildcard／loopback／remote 分类；Remote `serverDecided`；digest 随声明变化 |
| `SshForwardManagerTest.externalListenerRequiresTheExactExposureApproval` 与新增 `remoteListenerRequiresTheExactExposureApproval` | 未确认的 Local／Remote 监听在 manager 层被拒绝 |
| `SshPasswordConnector.captureForwards`（源码） | 连接时重新求值，确认必需但 digest 不符、或旧 digest 与当前配置不符，均返回 `SSH_FORWARD_EXPOSURE` |
| `SshForwardSessions.refresh`（源码） | 启动监听前重读受管配置，digest 变化返回 `VAULT_CHANGED`，并刷新 binding |
| 本轮真实 sshd `config-remote-forward` | 空 digest 与旧 digest 均在创建连接时被 `SSH_FORWARD_EXPOSURE` 拒绝；正确 digest 后才建立监听 |
| `SshForwardManagerTest.gatewayPortsWidensTheDefaultLocalListenerOnlyAfterConfirmation`（新增） | `GatewayPorts` 非零时默认本地监听分类为 wildcard 且实际绑定 `0.0.0.0`；为 0 时 loopback；Remote 始终 server-decided 并要求确认 |
| 对话框（源码） | 展示方向、端点、暴露文字；Remote 明确“实际可达范围由服务器决定”；确认只对本次连接有效 |

**分类：1（已完成且证据充分，分层）**。边界：`VAULT_CHANGED`（启动前配置重读）仍只有源码路径；真实外部可达性不在本 AC 文字内，且综合验收计划 §8 明确排除（分类 5）。

### AC4 并发握手、活动通道、Stop 与关闭竞态、资源回收

| 证据 | 结果 |
| --- | --- |
| [20261209-ssh-socks4-stop](../../../../design/verification.md#20261209-ssh-socks4-stop) | 未完成握手在 Stop 时立即解阻；服务跟踪全部活动 socket／channel；worker 在创建线程取消 |
| 本轮 `SshLocalForwardServiceTest.stopClosesEverySimultaneousConnection`（新增） | 两个同时活动的本地连接都完成回显，Stop 后两个 channel 都被取消 |
| 本轮 `SshDynamicForwardServiceTest.stopClosesEverySimultaneousSocksSession`（新增） | 两个同时活动的 SOCKS5 会话都完成回显，Stop 后两个 channel 都被取消 |
| 真实 sshd（本轮及历史） | 所有转发模式 `cleanup=pass`；Stop 后端口拒连 |
| 设备 [20261207-ssh-forward-device](../../../../design/verification.md#20261207-ssh-forward-device) 与 [20261211-ssh-device-acceptance-current](../../../../design/verification.md#20261211-ssh-device-acceptance-current) | Local／Dynamic 会话关闭后监听消失；12-11 integration test 再次覆盖两个本地入口与 Stop |

**分类：1（已完成且证据充分，分层）**。边界：Remote pump 的关闭竞态没有单独压力用例；Android Service 生命周期见 AC5。

### AC5 页面重建、后台、Stop 不重复监听；Android 生命周期

| 证据 | 结果 |
| --- | --- |
| 综合验收计划 D5／D6 | 明确包含“页面重建不重复监听”、Service owner Stop 与三类转发设备场景 |
| `SshSessionService.installForwards`／`closeForwards`（源码） | 新 manager 替换旧 owner 时关闭旧监听；Stop、屏锁、服务释放与 destroy 都关闭 |
| [20261207-ssh-forward-device](../../../../design/verification.md#20261207-ssh-forward-device) | 设备 Stop 后监听消失（仅 Local／Dynamic） |
| [20261211-ssh-device-acceptance-current](../../../../design/verification.md#20261211-ssh-device-acceptance-current) | 设备转发场景未完成；不得记为通过 |

**分类：4（已由综合验收明确承接）**，Stop 部分另有分类 1 的设备证据。子任务 PRD 明确把相关 Android 生命周期结果交给综合验收；本子任务不重复设备矩阵。

### AC6 受测身份、独立执行与审核、未覆盖边界

| 证据 | 结果 |
| --- | --- |
| verification 与本轮输出 | 源码／native／夹具／APK 身份均有记录；未覆盖项逐条保留 |
| [20261127T062718Z-gpt-6-ssh-tcp-forwarding](../../../../test/codex-wont-do/20261127T062718Z-gpt-6-ssh-tcp-forwarding.json) | 已 approved；独立执行方覆盖当时的真实三类转发与 6 项 JVM 服务测试 |
| [20261214T070252Z-subq-savant-ssh-forwarding-closeout](../../../../test/codex-wont-do/20261214T070252Z-subq-savant-ssh-forwarding-closeout.json) | 独立 attempt `attempt-20261214T070700Z-subq-savant` 在固定快照复验当前转发：JVM 49、Flutter 61、真实夹具七模式；主 agent 复核 pinned 输入、350 文件前后清单与证据后 `approved` |
| 12-09 与主 agent 的 12-14 自测 | 由实现 agent 自己运行，按项目约定不冒充独立 attempt；仅作开发证据 |

**分类：1（已完成且证据充分）**。边界：独立 attempt 只覆盖 H-JVM＋H-JNI；设备、真实服务器与外部网络暴露不在此范围。证据清单中 `evidence-sha256.txt` 的自引用行无法自校验，其余条目均通过（见测试单 review findings）。

## 汇总

| 分类 | AC |
| --- | --- |
| 1 已完成且证据充分 | AC1、AC2、AC3、AC4、AC6 |
| 2 已实现但缺少验证 | 无 |
| 3 产品实现缺口 | 无 |
| 4 综合验收承接 | AC5（Android 生命周期；设备 Remote 与页面重建） |
| 5 额外验证 | 非 loopback 真实外部可达性、真实服务器转发（综合验收 §8／S2 边界） |

**结论：AC1–AC4、AC6 已闭合；AC5 按子任务 PRD 明确转交综合验收。可以归档。**

## 定向回归与独立复验（2026-12-14）

命令均在项目 `./hako` 内执行，未运行全量测试。

- 主 agent 自测：`:app:testReleaseUnitTest --tests SshForwardManagerTest --tests SshLocalForwardServiceTest --tests SshDynamicForwardServiceTest --tests SshForwardSessionsTest --tests SshLocalForwardTest --tests SshDirectConfigPlanTest`：`BUILD SUCCESSFUL`；XML 分别 8／5／7／2／2／25 项（合计 49），0 失败／错误／跳过；并发／失败三套以 `--rerun` 复跑结果相同。
- 主 agent 自测：`flutter test --no-pub test/ssh_key_config_test.dart`：61 项全部通过。
- 主 agent 自测：`bash android/ssh/host-product-jump-test.sh --output build/product-jump-20261214-forwarding-ac23b --expect-jump-open`：退出 0；转发七模式、`REFERENCE_COMPARE comparisons=78 differences=0`、`FIXTURE checks=pass`、`PRODUCT_HOST_INPUTS unchanged=pass`。同夹具的 ProxyJump 模式不属于本子任务结论。
- 独立复验：测试单 `20261214T070252Z-subq-savant-ssh-forwarding-closeout` 的 `attempt-20261214T070700Z-subq-savant` 在同一固定快照重跑三项，全部 pass；主 agent 核对 23 个 pinned 文件与 350 文件前后清单一致、证据摘要与日志后批准。证据在 `build/codex-wont-do/20261214T070252Z-subq-savant-ssh-forwarding-closeout/attempt-20261214T070700Z-subq-savant/`。
- 新增测试先暴露 Remote 失败被包装成 `ExecutionException`；`SshForwardManager` 现解包并抛出 listener 自己的失败，保留稳定错误码。并发 Stop 测试用于固定“全部活动连接”而非“最后一个连接”的行为；`GatewayPorts` 测试固定默认本地监听的分类与绑定一致。
