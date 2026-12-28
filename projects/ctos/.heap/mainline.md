# ctOS Mainline

## 2026-12-11 SSH 设备：当前 APK 连接、远端命令与锁屏断开

AIO-3568J／API30 上安装当前源码 APK `16c6844c…`（保留数据），用设备密码解锁秘密库；对合成 sshd 更新 CHANGED 指纹后 keyboard-interactive 认证成功，终端命令在服务器侧验证（`uid=1000(ctosdev)`、容器主机名）；锁屏结束会话并显示重连入口。UTF-8 显示、转发、设备 ProxyJump、SAF、Doze、混合恢复未验证。[验证](../design/verification.md#20261211-ssh-device-acceptance-current)

## 2026-12-10 SSH 转发：后台会话只复用已保存凭据

`SshForwardSessionsTest` 2 项：混合计划中的临时密码／私钥被转为仅标记，未保存的临时密码或 KBI 使整个计划不可用，且不保留明文。变异后测试失败，定向 2 项通过。[验证](../design/verification.md#20261210-forward-session-credential-reuse)

## 2026-12-10 SSH：deferred 私钥口令关闭回执

`SshKeyPassphraseTest` 新增关闭后拒绝安装口令的断言；移除 `closed = true` 时新测试与既有取消测试均失败，定向 13 项通过。[验证](../design/verification.md#20261210-transient-key-close-receipt)

## 2026-12-10 SSH：跳板信任诊断优先级回执

`SshJumpFailurePriorityTest` 新增 4 项：精确拒绝需两次读取才请求审阅；CHANGED 非精确转 `SSH_JUMP_HOST_TRUST_FAILED`；普通错误不触发 live／exact；生命周期取消优先。把两次读取改为一次时测试失败；定向 7 项通过。[验证](../design/verification.md#20261210-jump-trust-diagnostic-receipts)

## 2026-12-10 公共库：导出标签写入失败的不确定回执

`VaultExportWriterTest` 新增标签中途写入失败用例：断言 `VAULT_EXPORT_UNCERTAIN` 且只写出 body＋半个标签；把 `tagStarted` 移到写入之后时测试失败；`finalizing` guard 在标签前拒绝时无认证备份，移动该检查亦使测试失败。定向 5 项通过。[验证](../design/verification.md#20261210-export-writer-tag-uncertain)

## 2026-12-10 SSH ProxyJump：中间 hop KBI

三跳路线中 `other` 使用 KBI（专用合成账号），成功后继续建立目标连接并执行目标 PTY。真实夹具断言 jump 密码、other `Accepted keyboard-interactive/pam` 与 `direct-tcpip`、target 密码与 shell，整轮退出 0。后续补了中间 hop 的多轮改密成功、PARTIAL 失败关闭（partial 时 target 零连接）、提示处取消、错误回答与 20 秒期限。只改测试夹具。[验证](../design/verification.md#20261210-ssh-target-hop-kbi)

## 2026-12-10 SSH：共享视图重归属“未开始”标记

`SshNativeSessionTest` 新增：底层 lease 的 `SshCleanupNotStartedRuntime` 必须被共享视图重新绑定 owner 后才允许重试；close 报告未开始，第二次 cancel 成功后关闭底层视图一次。直接抛原标记时测试失败；定向 150 项通过。[验证](../design/verification.md#20261210-shared-view-not-started-owner)

## 2026-12-10 公共库：Operation 粘性未知回执

`VaultOperationTest` 新增：撤销抛错后 `cancel()` 为 false 并保留 `cleanupUnconfirmed`／`cleanupFailure`；后续 `cancel()` 与 `retire()` 仍为 false，撤销只调用一次。移除粘性判断时测试失败；4 项通过。[验证](../design/verification.md#20261210-vault-operation-sticky-unknown)

## 2026-12-10 公共库：未开始标记的精确 owner

`VaultSessionTest` 新增“未开始标记只在精确 owner 上可重试”：精确 owner 首次失败保留、第二次成功释放；外来 owner 标记拒绝新用，下一次 lock 直接报告未确认且不重复 revoke。移除 owner 判断时新测试失败；`VaultSessionTest` 21 项通过。[验证](../design/verification.md#20261210-vault-not-started-owner)

## 2026-12-10 SSH：socket ownership 关闭回执

`SshSocketOwnershipTest` 4 项与 `SshTcpConnectorTest` 2 项固定逐资源回执边界：adopted native owner 及连接器 pending／detached owner 关闭未确认时保留重试；未 adopted 的原始描述符关闭失败已消费、不得重试；描述符在 adopted／closed 后不可读；owner 线程之外拒绝。变异核对时对应测试均失败，证明区分力。真实 JNI 故障注入与其余逐资源回执仍开放。[验证](../design/verification.md#20261210-ssh-socket-ownership-receipts)

## 2026-12-10 SSH 配置：OpenSSH 参考对照

产品有效计划与夹具镜像内的 `ssh -G` 对同一份合成 CONFIG 逐字段比较：user、hostname、port、ConnectTimeout、IdentityFile 顺序、ProxyJump（解析为 hostname）、Local／Dynamic／RemoteForward、ExitOnForwardFailure、GatewayPorts，共 78 项、0 差异；覆盖直接 Host、单跳、多跳、`Host *` 默认、三类转发、RequestTTY／ServerAlive 与 Include。参考为 OpenSSH 9.2p1，产品解析器为固定 10.6p1；只改测试夹具，设备与 SAF 导入后配置仍待授权。[验证](../design/verification.md#20261210-ssh-config-reference-compare)

## 2026-12-10 SSH ProxyJump：child hop 私钥口令提示

跳板循环接入 `KEY_PASSPHRASE` 邮箱：加密跳板私钥在计划无口令时创建 deferred 材料，提示回答后注入并继续认证；child 提示阶段使用受保护元数据 guard。真实 sshd（目标加密私钥由提示回答）到达目标 PTY，JVM 74 套／1,232 项通过；native 未改。提示中的保存仍被拒绝，设备／真实账号开放。[验证](../design/verification.md#20261210-ssh-jump-key-prompt)

## 2026-12-10 SSH ProxyJump：目标 hop 私钥接通

child hop 的显式私钥现在也走 guarded wire-effect 准入：准入与私钥字节交付 frame 接受 PRIVATE_KEY，最终发包在效果持有期间完成，新增 guarded begin 的 native／JNI／Java 入口，adapter 对受保护 child 的选定私钥调用使用受保护 owner 元数据 guard。真实 sshd（跳板临时密码、目标已保存私钥）到达目标 PTY；native 客户端 10,192,698 checks、JVM 74 套／1,232 项通过。后续补了口令加密的目标密钥、中间 hop 加密私钥（显式、已保存与交互式提示）与中间 hop 已保存私钥用例。跳板循环没有口令提示邮箱，交互式 `privateKeyPromptStage`／`continuePrivateKeyAuth` 在产品跳板路径不可达；真实 UI 与设备／真实账号仍开放。[验证](../design/verification.md#20261210-ssh-target-hop-key)

## 2026-12-10 SSH ProxyJump：目标 hop KBI 接通

child hop 的显式 KBI 现在通过与密码相同的 guarded wire-effect 准入：`enter_jump_effect` 允许 KBI，KBI 请求／应答在 `jump_effect_generation` 下获取全局效果，新增 guarded begin／respond 的 native、JNI 与 Java 入口，键盘阶段存活检查改用 child 元数据 guard。真实 sshd `jump-password-target-kbi`（跳板临时密码、目标 KBI）到达目标 PTY；native 客户端 10,198,805 checks、JVM 74 套／1,232 项通过。后续补齐目标 hop 的多轮改密、PARTIAL 与取消三个真实夹具，整轮通过。仍开放 child hop 的私钥、真实 UI 与设备／真实账号；`continue`／`discovered` 路径在当前跳板循环中不可达。[验证](../design/verification.md#20261210-ssh-target-hop-kbi)

## 2026-12-10 SSH 综合验收：AC1–AC10 映射初版

综合验收子任务启动并建立 AC1–AC10 可追溯矩阵（H-JVM／H-JNI／DEV／SRV／HUM 分层）。当前无 AC 可标记父任务通过；主要阻塞为设备／服务器授权、真实 SAF、Doze／Service owner、混合备份恢复与 child hop 非密码效果模型。[矩阵](../.trellis/tasks/12-07-ssh-terminal-final-acceptance/research/ac-matrix-20261210.md)

## 2026-12-10 SSH ProxyJump：跳板 KBI 错误回答与期限

真实 PAM 对错误回答继续发轮次，产品整轮错误后以 `SSH_JUMP_KEYBOARD_INTERACTIVE` 拒绝；连接期限缩短为 20 秒且不回答键盘轮次时以 `SSH_ROLE_EXPIRED` 结束。两者目标服务器零连接、跳板日志无 `Accepted`，整轮真实 sshd 夹具通过。[验证](../design/verification.md#20261210-ssh-jump-kbi-errors)

## 2026-12-10 SSH profiles：循环路由与跳数边界

`SshProductProfilesRouteTest` 增加精确元组互指循环：产品 profiles 逐 host 报 `SSH_CONFIG_UNSUPPORTED`，binding 保留且 `sockets=0`。8 跳接受；9 跳为整表 `SSH_CONFIG_LIMIT`（fail closed、不截断、无 socket），已被断言固定，改为 8 跳时断言失败；超限诊断粒度待决定。独立运行通过。[验证](../design/verification.md#20261210-ssh-profile-route-cycle)

## 2026-12-10 SSH ProxyJump：目标 hop 非密码凭据被原生准入拒绝（未通过）

尝试“跳板密码 + 目标 hop KBI”组合，真实夹具失败：`SSH_SESSION_SERVICE` at `beginUserauthService`。源码确认 child hop 的 `enter_jump_effect` 只接受 PASSWORD 选择，KBI／私钥显式凭据无法开始 userauth；根 hop 不受影响。未改产品或 native 代码，未把失败记为通过；修复需扩展 native 效果模型并单独设计。[验证](../design/verification.md#20261210-ssh-target-hop-kbi-guard)

## 2026-12-10 SSH 配置导入／安全：当前快照基线

12-07 配置导入安全子任务经用户授权启动；写成 AC3／AC7／AC8 证据映射并重跑当前快照。七套 native 配置矩阵（evaluator 4,506、handle 5,299、catalog 71,923、detached 1,261、managed-detached 16,027、audit 13,290、resource 4,872；均 effects=0）与完整 JVM（74 套／1,232 项）通过，未发现需新实现的行为缺口。设备 SAF 导入、外部源变化和设备级执行边界负例仍待设备授权。[验证](../design/verification.md#20261210-ssh-config-import-baseline)

## 2026-12-10 SSH ProxyJump／Stop：两跳已建立后的逆序清理

真实 sshd `multi-jump-target-cancel`：jump、other 两跳真实认证后，在目标已保存密码提示处取消；Java 断言 `SSH_CANCELLED`、无目标会话、无提交、描述符释放，服务端断言三个 sshd 均关闭连接且目标未认证／未开会话。前两轮失败均定位为夹具自身缺陷（模式名过滤、2/3 跳 endpoint 映射），修正后整轮 31 条产品模式通过。仍经连接器取消与关闭，`SshSessionOwner` 服务停止／owner 释放与 Android 生命周期未覆盖。[验证](../design/verification.md#20261210-ssh-multi-jump-target-cancel)

## 2026-12-10 SSH ProxyJump：KBI 多轮与 PARTIAL

真实 sshd 夹具补齐跳板 KBI 多轮与 PARTIAL：过期密码合成账号触发 pam_unix 真实多轮改密（旧／当前／新／重复新），产品逐轮回答并到达目标 PTY；`Match User` 限制 `AuthenticationMethods keyboard-interactive:pam,publickey` 后 KBI 只获 partial，产品以 `SSH_JUMP_KEYBOARD_INTERACTIVE` 失败关闭，目标零连接、0 次库提交。只改测试夹具，产品代码与 native 库未改；整轮夹具退出 0。[验证](../design/verification.md#20261210-ssh-jump-kbi-multi-partial)

仍在 ProxyJump 子任务开放：设备与真实账号、KBI 提示的真实 UI 呈现、KBI 超时与轮次上限；跨跳原子排序与完整逆序清理另见信任／Stop 子任务。

## 2026-12-09 SSH 设备配置导入与自建跳板（部分）

用户授权替换受管 config。设备 DocumentsUI 不响应注入点击，改用应用编辑配置追加 `jump`/`target`/`fwd` 并保存成功，主机选择器可见；自建 Docker OpenSSH 重建后 `jump` 手动连接在设备打开终端。DynamicForward SOCKS4 与 ProxyJump 目标连接未完成（文件选择器、认证提示过期、容器到期）。合成容器/临时密码已删除，设备已锁屏；config 保留测试 Host，原 config 备份在证据目录。[验证](../design/verification.md#20261209-ssh-device-config-import)。

仍开放：设备 DynamicForward/ProxyJump、Doze、混合库备份恢复与完整父 AC1–AC10。

## 2026-12-09 SSH 设备端验收（自建 Docker OpenSSH）

AIO-3568J/API30 上手动密码连接自建 Docker sshd（合成账号）：主机指纹一致并保存；终端命令与中文 UTF-8 正常；Stop、通知“停止”、熄屏/锁屏均结束会话，Home 后台与 Activity 重建保持同一会话；CHANGED 指纹单步更新并连接。合成 sshd 已删除。[验证](../design/verification.md#20261209-ssh-device-acceptance)。

仍开放：配置导入依赖的 DynamicForward/ProxyJump 设备场景、Doze、混合库备份恢复、真实账号（按用户指示改用自建服务）与完整父 AC1–AC10。

## 2026-12-09 SSH ProxyJump：逐跳 KBI 取消

跳板 KBI 回答按设计不保存；取消/停止映射为 `SSH_CANCELLED`，`PARTIAL` 失败关闭。真实 sshd `jump-kbi-cancel` 已验证第一个键盘挑战取消后返回 `SSH_CANCELLED` 且目标未被连接；`jump-kbi` 正常路径保持通过。[验证](../design/verification.md#20261209-ssh-jump-kbi-cancel)。

仍开放：KBI 多轮与 PARTIAL 独立夹具、中间 hop CHANGED、跨跳原子排序、设备与真实账号。

## 2026-12-09 SSH ProxyJump：中间跳板 NEW 审阅、保存与重连

所有 child hop（`hop > 0`）现在可写入审阅后的 NEW，确认后整链停止并返回 `SSH_JUMP_TRUST_SAVED`；重连不再审阅，根跳保持写入后继续。真实 sshd `multi-jump-middle-trust`（三跳、other 未知）通过审阅→保存→停止→重连→目标 PTY；JVM 全量 74 套／1229 项通过。[验证](../design/verification.md#20261209-ssh-jump-middle-trust)。

仍开放：中间 hop CHANGED 独立夹具、逐跳 KBI 保存与 PARTIAL／取消、跨跳写入与祖先撤销的原子排序、设备与真实账号。

## 2026-12-09 SSH ProxyJump：逐跳私钥口令保存

跳板私钥行可显式保存口令；桥接拒绝 `save` 与已保存口令／空口令并存，连接器在打开视图前按精确密钥身份写入统一库并重新解析路线，转发会话按保存后可复用处理。真实 sshd `jump-save-passphrase` 夹具通过“保存→以已保存口令重连→目标 PTY”；JVM 全量 74 套／1229 项、`flutter analyze` 与 `ssh_key_config_test` 61 项通过。[验证](../design/verification.md#20261209-ssh-jump-passphrase-save)。

ProxyJump 子任务仍为 in_progress：中间跳板 NEW/CHANGED 信任重连、逐跳 KBI 保存与 PARTIAL／取消、真实 sshd 加密跳板密钥夹具、设备与真实账号未覆盖。

## 2026-12-09 SSH 转发：SOCKS4/4a 与多连接 Stop

`SshDynamicForwardService` 现在同一 loopback 监听器分派 SOCKS4/4a/5，SOCKS4 支持 IPv4 CONNECT、4a 域名、USERID 丢弃与 BIND 拒绝；Local/Dynamic 的 Stop 改为关闭全部活动 socket/channel，未完成握手可立即解阻。定向 JVM 10 项、独立 JDK harness 与真实 sshd 产品夹具（先 SOCKS5 后 SOCKS4 读取目标 banner，`FIXTURE checks=pass`、`PRODUCT_HOST_INPUTS unchanged=pass`）通过。[验证](../design/verification.md#20261209-ssh-socks4-stop)。

转发子任务仍为 in_progress：重复声明／IPv4/IPv6、非 loopback 真实外部可达性、Android Service／锁屏／Doze 与真实账号未覆盖；其余 1207 子任务继续按各自合同推进。

后续复核发现并修复 Stop 跨线程取消 LocalForward native channel 的线程亲和性问题；最终夹具 `local-forward`／`dynamic-forward`／`remote-forward`／`config-forward` 均 `cleanup=pass`。

## 2026-11-27 SSH：终端 session 撤销重试

已在原 owner 上有界接续精确 session 的 checked 未开始撤销；未知结果及逐跳混合未知仍保留 owner，内部 `stop()` 不重置同一次外部 Stop 的预算。201 项相关 JVM、lint 和 14 个 host JNI 合成场景通过；生产 JNI 当前不产生测试钩子的 `-1`。[验证与限制](../design/verification.md#20261127-ssh-terminal-session-cancel-retry)。

继续处理独立撤销、信任持久化、不确定结果、创建期和整链释放，以及逐跳首次信任和重连；父任务保持 in_progress。

## 2026-11-27 SSH 共享 STOP：本地验证

用户明确要求验证，取代此前停测要求。真实产品 Java／测试 JNI 合成链、独立回调 scope、多跳合成接收器、native 认证链与无外网双 sshd 产品路径已分层检查；具体证据及未覆盖项见[验证](../design/verification.md#20261127-ssh-shared-stop-verification)。

父任务仍为 in_progress；继续处理独立撤销、信任持久化、不确定结果、创建期和整链释放，以及逐跳首次信任和重连。设备和真实 Android 生命周期尚未验证。

## 2026-11-27 继续 SSH 父任务：native 效果 STOP 准入（历史检查点）

原连接 shared STOP 接入选定的 Java／JNI 凭据复制、native 认证／签名及 wire 效果，逐跳原 native generation 保持；独立 callback／session／vault 撤销和信任持久化仍不由此证明。[实现与限制](../design/verification.md#20261127-ssh-native-stop-effects)。按用户要求，本轮未测试、lint、构建或操作设备。

继续处理独立撤销及持久化结果、其他 operation、创建期和整链释放，再完成逐跳首次信任及重连；父任务保持 in_progress，不推定设备、真实账号、安装或提交授权。

## 2026-11-27 继续 SSH 父任务：凭据提示与保存上下文（历史检查点）

密码／口令／KBI 和主机指纹审阅邮箱及选定保存上下文已增加局部 shared STOP 准入；连接器取消异常时尝试清理其仍独占的排队字节及当前提示，保留原异常与未确认 owner。[实现与限制](../design/verification.md#20261127-ssh-prompt-mutation-stop)。用户要求停止测试，本次没有运行测试、lint、构建或设备验证。

继续处理 Java STOP 对 root／child native 凭据复制、认证建包和发送的最终效果顺序，以及 host-review 后的信任写入、其他 operation、创建期和整链回收；原 SSH 父任务保持 in_progress，不推定设备、真实账号、安装或提交授权。

## 2026-11-25 继续 SSH 父任务：停止与 owner 结果顺序

共享停止及首因、未附着 owner 清理、终端结果与 connector handoff 增加顺序保护；普通可重试关闭继续等待，native 结果未知时保留原 owner。[合同](spec/backend/ssh-stop-ownership.md)／[验证](../design/verification.md#20261125-ssh-stop-owner-delivery)。

下一步优先处理 bridge 在取消／锁库异常时的结果交付、敏感材料所有权与 VaultSession／lease 撤销确认；本机 probe 已显示 lock begin 抛错可留下未擦除的 Java key。创建期内部 session、信任写入与整链清理仍开放；父任务 in_progress，不推定设备、账号、安装或提交授权。

## 2026-11-25 继续 SSH 父任务：信任回执停止顺序

NEW／CHANGED 信任回执确认与停止请求的原子发布排序：停止先发生时，即使 native 撤销正在等待或结果未知，回执仍保持未确认；确认先发生则保留原结果。[合同](spec/backend/ssh-trust.md)／[验证](../design/verification.md#20261125-ssh-trust-stop-order)。这不替代信任写入准入、创建期 owner、独立撤销及整链清理；父任务保持 in_progress。

## 2026-11-25 继续 SSH 父任务：会话与共享视图取消

单个 session 和 shared view 分别记录其原生失效、callback／lease、关闭准入及未知结果；可确认未开始时保留同一 owner 并允许重试，未知时拒绝重复或提前释放。[会话合同](spec/backend/ssh-stop-ownership.md)／[视图合同](spec/backend/ssh-stop-ownership.md)／[验证](../design/verification.md#20261125-ssh-session-view-cancel)。

原任务保持 in_progress：外层创建期、信任提交、独立 callback／lease、terminal 自动重试与整链生命周期仍未统一完成，不能据此开放首次信任或重连。

## 2026-11-25 继续 SSH 父任务：终端停止准入

共享取消现在先发布本地停止意图，终端各 I/O 与输出依次准入；共享 native 失效或 port 取消结果不明时保留 terminal owner。已准入动作与更早开始的关闭可能在停止后结束。[合同](spec/backend/ssh-stop-ownership.md)。

原 `10-08-ssh-terminal` 保持 in_progress。创建期、信任写入、各 hop／共享 view 失效及 Android 生命周期仍需单独修复和验证；不得把局部终端门禁当作完整跨层取消或首次信任实现。

## 2026-11-25 继续 SSH 父任务：取消异常未修复

此节是最初复现和撤回草案时的检查点；当前终端局部改动以上节为准。

原 `10-08-ssh-terminal` 保持 in_progress。真实测试 JNI 注入 native 失效 begin 前异常后，terminal 的逻辑取消未生效，下一轮模拟 pump 仍执行排队 write 与 step；该缺陷尚未修复，fake port 不等于真实网络证据。[复现](../design/verification.md#20261125-ssh-cancel-invalidation-failure)。

用户主动重试草案因 Android START 和跨层取消的未确认所有权而撤回，产品相关文件已恢复本轮之前哈希。下一步先设计并修复共享准入、native 各 session／view 失效确认、创建期部分 owner 和 cleanup 顺序，再继续首次信任写入与新请求；设备、真实账号、安装及提交未获本次授权。

## 2026-11-25 继续 SSH 父任务：候选转交

原 `10-08-ssh-terminal` 保持 in_progress。已批准的测试候选可在原 provider 管理下一次性转交正文；真实 host JNI 与 JVM 回归通过。独立反例确认该操作不检查 native generation，不得用于授权信任写入或凭据。[验证](../design/verification.md#20261125-ssh-jump-candidate-transfer)。

下一步完成原代次／期限与撤销排序、信任写入结果、旧链真实释放及新请求；首跳 NEW 仍须单独处理。设备、真实账号、安装及提交未获本次授权。

## 2026-11-23 继续 SSH 父任务：候选保留夹具

原 `10-08-ssh-terminal` 保持 current／in_progress。真实 Java／JNI 测试 child 的模拟同意可产生绑定精确候选的一次性非授权保留，候选消费／关闭竞争和邮箱完成点按各自锁序验证；产品首次信任、跨链写入准入和重连仍未开放。[验证](../design/verification.md#20261123-ssh-jump-candidate-reservation)／[接管](../design/handoff-ssh-terminal-client.md#接管摘要2026-11-23-候选保留夹具进行中)。

下一步处理跨链候选转移、取消／期限和不确定持久化，再完成清理及新请求；首跳 NEW 不能机械复用普通直连或 child 路径。设备、真实账号、提交及父任务归档未获本次授权。

## 2026-11-23 继续 SSH 父任务：待审调度夹具

此节为上一检查点；当前进度以上一节为准。

原 `10-08-ssh-terminal` 保持 current／in_progress。签名票据已在测试专用真实 Java／JNI child 中接通父链、relay 和有界入站 poll，批准后仍须观察 idle；实际合成测试与已有产品已知主机回归见[验证](../design/verification.md#20261123-ssh-jump-pending-integrated)。产品首次信任、原子写入及重连仍未开放。[接管](../design/handoff-ssh-terminal-client.md#接管摘要2026-11-23-待审调度夹具进行中)。

继续补 JNI 远端断开、view／generation 竞争和协议负例，再解决精确候选转移、期限／取消排序、不确定提交与实际 owner 释放后的新请求。设备、真实账号、提交及父任务归档未获本次授权。

## 2026-11-23 继续 SSH 父任务：签名审阅与受限入站

此节为上一检查点；当前进度以上一节为准。

原 `10-08-ssh-terminal` 保持 current／in_progress。测试专用真实 child 的一次性签名审阅票据和独立的有界 `EXT_INFO` 输入原语已增加；生产首次信任未开放，两个原语尚未与父链 pump 接通。[接管](../design/handoff-ssh-terminal-client.md#接管摘要2026-11-23-签名审阅与受限入站进行中)、[验证与剩余边界](../design/verification.md#20261123-ssh-jump-signed-review-ext)。

下一步继续连接受限待审流程，补异常报文及扩展广告负例，再分别解决信任写入的效果顺序、不确定回执、旧链清理和重新读取配置后的重连。设备、真实账号、提交及父任务归档仍不在当前操作范围。

## 2026-11-23 继续 SSH 父任务：首次信任等待骨架

此节为上一检查点；当前进度以上一节为准。

本轮按用户“继续当前目录下的task进度”恢复既有 `10-08-ssh-terminal`，未新建任务。已增加单跳 signed-NEW 的保守空闲快照及审核邮箱锁外轮询骨架；两者尚未接入产品，合法目标入站消息仍会被保守拒绝。最终归档的原生定向、JVM、lint／构建及本机隔离双 sshd 均按各自范围通过。[接管](../design/handoff-ssh-terminal-client.md#接管摘要2026-11-23-首次信任等待骨架进行中)、[验证](../design/verification.md#20261123-ssh-jump-pending-wait)。

下一步继续同一父任务：建立独立非授权签名候选 review/ticket 与可处理合法协议报文的有界等待，再解决精确写入的撤销排序、旧链清理和新配置重连。首次／换键信任、多跳和设备验收仍未完成；不推定旧设备、账号、安装或提交授权。保留现有未提交改动与相邻项目状态。

## 2026-11-04 KBI及三处界面修正验收通过，按授权提交

用户反馈“验收通过；可以提交”。正式8b6c2a42…对应本轮独立KBI和UI修正人工验收
通过；沿已完成的377 Flutter/846 JVM、native矩阵、42张最终字体截图及指定板隔离/
保留数据交付与独立复核记录核对来源，不重新安装或扩写手测场景。
[验收及提交范围](../design/verification.md#20261104-ssh-kbi-human-acceptance)。
提交只覆盖本轮56路径，排除既有journal/应用细节TODO和相邻项目；原1008保持
current/in_progress，完整父AC与MFA方法串联开放，不归档或push。

## 2026-11-03 KBI其他认证体验通过，三处界面反馈修正

用户反馈“其他体验认证通过”，要求认证选择框弹窗及说明下移、保存密码状态背景统一、
私钥卡片操作协调。原1008/current/in_progress保持，两个页面/两个测试修正完成；
377 Flutter/analyze、42张实际字体交互状态截图、正常构建/lint/APK审计及独立本地复核PASS。
正常8b6c2a42…已沿本次同功能更新流程保留数据安装指定板并启动，公开身份保持，
专用ADB15057退出无监听，43条TIME_WAIT分开保留；
[验收记录](../design/verification.md#20261103-ssh-ui-feedback)。修正后视觉反馈、
本增量提交及完整父AC仍开放；不操作真实账号，不归档父任务。

## 2026-11-03 KBI正式交付完成，等待人工体验

用户对保留数据更新并启动正式APK另回复“授权”。正常50614d4d…已install-r安装指定板，
新旧v2签名相同，实际hash/UID10131/dataDir/首次安装保持；lastUpdate00:07:09，
MainActivity实际resumed。[交付](../design/verification.md#20261103-ssh-keyboard-interactive-formal-install)
及独立复核PASS。旧公开5e70已备份，专用ADB15055退出无监听，TIME_WAIT单独保留记录。

current_increment=formal_installed_human_review_pending，原1008保持current/in_progress。
下一步等待新增Flutter页面人工体验；不重复安装或索取本次已获授权，不操作真实账号/
正式库、不提交KBI或归档完整父任务。下方待正式更新/授权均为本次交付前历史。

## 2026-11-02 KBI指定板验收通过，等待正式更新确认

用户已授权本次隔离包/合成服务/清理。实际AIO-3568J/API30的KBI方法8.348秒通过，
status0/OK1，6transport/3auth/3shell及三套3/0/1回应与客户端断言一致，14项清理全true。
[证据/首轮失败与修正](../design/verification.md#20261102-ssh-keyboard-interactive-device)：
仅修正Android夹具configRead前置与临时driver空行解析，生产normal50614/fixturefae925/
其他31源码保持；当前test2ec93，driver80eaa28a…，32最终清单一致。独立源码/产物/设备/
清理复核PASS，容器/网络/专用端口监听为空，正式5e70/UID10131/安装公开信息保持。

原1008/current/in_progress，current_increment=device_passed_formal_update_pending。
下一步等待单独保留数据更新正式50614供页面人工体验的确认；本次授权仅隔离验收，
不操作真实账号/正式库、不提交KBI或归档父任务。重连只验RAM提示合同，未点Android
Flutter重连；人工体验、正式安装、完整父AC及MFA方法串联保持开放。下方待设备授权为历史。

## 2026-11-02 KBI隔离设备已授权，首轮夹具失败后重测

用户对指定板隔离测试包/合成KBI/清理回复“授权”。第一轮actualAndroid已完成手动
CHANGED拒绝、忘记后NEW及3/0/1回答/PTY，随后config编辑缺少正常configRead回执而
VAULT_CHANGED，整体未通过。[首轮与清理](../design/verification.md#20261102-ssh-keyboard-interactive-device)。
仅补Android夹具两处读取与正文断言，保留无回执拒绝；生产normal50614d4d/fixturefae925
及全部31项其余源码保持，仅重建测试APK。驱动空reverse列表解析也已修正并有16纯回归。
首轮临时资源实际已清，reverse RuntimeError原标志/仅换行收据保留；正式5e70公开身份保持。
同一当前授权内重测，不重复索取授权；无正式更新/真实账号/新提交/父归档授权。

## 2026-11-02 KBI本地通过，等待指定板隔离验收授权

原1008/current/in_progress继续；[KBI合同](../design/ssh-keyboard-interactive.md)的手动/config
显式方法、多提示/多轮及当次回答已实现。374 Flutter/analyze、846 JVM/57套、reviewed
2399629 native（含639993 KBI）/7115config及64KiB、28张最终字体布局、normal/fixture
构建/分别lint与三APK闭包/签名/来源审计、独立源码/产物/文档复核均PASS。
[实际验证与失败历史](../design/verification.md#20261102-ssh-keyboard-interactive)。

正常50614d4d…、隔离fae92520…/test41dd52c5…均冻结在
`/tmp/ctos-ssh-kbi-20261102.LE2RQCwF`，32源文件hash前后保持；独立报告`review-kbi.md`。
指定板Android夹具只编译/打包，设备授权仍false。下一步须本次192.168.9.14:5555隔离
测试包/合成KBI服务/清理授权；不因历史trust授权直接连接或覆盖正式5e70df40。
独立Paramiko/OpenSSH双客户端3/0/1及真实PTY自检通过并清理；设备驱动85e3657f…
已独立静态复核PASS，要求显式authorized-board-run，未执行ADB。最终本地回执见
`final-local-status.json`，当前可请求新设备授权，无需重复本地实施/规划确认。
新正式更新、人工体验及KBI提交另行确认，父完整AC与MFA串联未完成，不归档或切旁任务。

## 2026-11-02 主机信任已提交，开始交互式认证

用户对52路径提交清单及下一范围回复“可以”。主机信任工作提交
`bb8fa225fe44a1eaceef6ce21380c93d1fbef087`已完成，实际只含批准的52路径与六处部分内容；
旁任务/既有journal/相邻项目和KBI草案均保留在工作区，未push或归档父1008。
[提交核对](../design/verification.md#20261102-ssh-host-trust-commit)。

原1008保持current/in_progress，当前增量为[独立KBI](../design/ssh-keyboard-interactive.md)：
手动/config显式选择，多提示/多轮，回答仅当次；MFA方法串联后续交付。
CSKI/CSKR/CSASkind3、direct-planv2及typed公共通道已冻结，native/Java/Flutter按
独立文件所有权分派trellis-implement，原host/KEX/期限/取消与SUCCESS-only交接不放宽。
本地实施/构建/检查已批准，设备/真实账号/本增量提交未获授权，不重装正式应用。
证据根`/tmp/ctos-ssh-kbi-20261102.LE2RQCwF`，当前未完成测试，不以旧353/828作为新通过。

## 2026-11-02 主机信任人工验收通过，继续1008

用户在正式5e70df40…交付后回复“通过；可以继续；”，本增量human gate通过，
[验收记录](../design/verification.md#20261102-ssh-host-trust-human-acceptance)已更新，HT1–HT8完成。
原父1008继续current/in_progress，完整AC开放；核对下一项已确认需求，不恢复目录导入/
路径适配，不重复安装或索取已获授权。提交清单随后获用户“可以”批准，设备/真实账号/推送/
父归档不随“继续”扩展。下方人工待验状态均为本次反馈前的历史。
主机信任52路径工作提交计划及六处部分内容已独立复核PASS，清单在
`/tmp/ctos-ssh-host-trust-20261102.lFHL3SXq/commit-plan.md`，现按清单执行工作提交，父任务继续。
本轮源码29项及三APK冻结哈希不变，JSON/JSONL、文档链接和diff检查通过，无新产品测试。

## 2026-11-02 主机信任正式更新完成，等待人工体验

用户对保留数据正式更新另回复“授权。”。指定板实际APK由eed028f0…更新为已审阅
5e70df40…，新旧v2签名相同、UID10131/dataDir/首次安装保持，MainActivity实际resumed。
[安装证据](../design/verification.md#20261102-ssh-host-trust-formal-install)及独立审计通过；
旧公开APK已备份，专用ADB15051退出，无监听/剩余TCP状态，未访问正式库资料/真实账号。
当前formal_installed_human_review_pending，不重复索取更新授权或重跑安装；等待新页面
反馈与之后的提交指示，父1008保持current/in_progress，不归档。下方未正式更新/待授权为历史。

## 2026-11-02 指定板主机信任隔离验收通过

[最终记录](../design/verification.md#20261102-ssh-host-trust-device)：同板JNI3项及实际
CHANGED拒绝→两组精确忘记→NEW新pin/密码PTY→KNOWN复用通过，最终方法6.893秒。
两次合成密码/shell、三次TCP与客户端断言一致，包/请求/reverse/relay/容器/网络/ADB全清，
正式eed028f0…及UID/安装元数据保持。两个失败轮次及修复/环境原因保留，不混为通过。
最终353 Flutter/828 JVM、1758432 ARM客户端及构建审计/独立复核通过，正常arm64
5e70df40…尚未安装。下一步等待明确保留数据更新授权及新增页面人工反馈；当前授权仅
隔离验收，不自动正式更新/访问真实账号/提交/归档，父1008继续current/in_progress。

## 2026-11-02 已授权设备验收与拒绝诊断修复

用户回复“授权。”，仅指定192.168.9.14隔离包/合成SSH及清理，不更新正式应用。
[首轮记录](../design/verification.md#20261102-ssh-host-trust-device)：JNI3通过，实际换键
首次拒绝被归成STEP，未记通过；资源全清、正式eed028f0…及公开元数据保持。
已补实际issuer负分类的owner/role/view约束终态诊断及类型化JNI错误，保持无host批准
回调/证据/候选。定向74 JVM/严格JNI编译及1758432 ARM客户端矩阵通过，353 Flutter
重跑通过，正在最终构建并同授权重测。新fixture只修正失败清理所有权，不放宽断言。

## 2026-11-02 主机信任管理本地关卡通过

原1008/current/in_progress继续；[主机信任](../design/ssh-host-trust-management.md)双对象
查询/独立预览/精确忘记已实现，353 Flutter/824 JVM、native四矩阵、20张字体布局、
normal/fixture构建lint及三APK审计/独立check最终PASS。正常arm64 a6b35d7b…未安装，
[真实证据与限制](../design/verification.md#20261102-ssh-host-trust)。
下一步须当前授权的192.168.9.14隔离JNI/真实换键方法与人工体验；本轮无设备/真实账号/
正式安装/提交/归档/dist，父完整AC和HT6继续开放，其他task/既有journal/邻项目保持。

## 2026-11-02 主机信任管理开始本地实施

用户在最终方案后回复“开始”，原1008指针已恢复；当前增量implementing，父in_progress。
按已审阅合同分派native/Java/Flutter实施，层间CSHTv1与metadata字段已固定；只授权本地
实现/测试/构建，不操作设备或真实账号，不提交/归档/dist。前序待审记录为批准前历史。

## 2026-11-02 接续1008：主机信任管理方案待审

- 用户上次已选择R5窄恢复并留待新session，本次要求继续1008；沿原父任务，不新建/归档。
- 已对b1064c7核对双对象、lookup、原拒绝、parser限额和现有import/keyDelete票据；
  旧研究的目录/数字kind已修正。[技术合同](../design/ssh-host-trust-management.md)、父PRD
  HT1–HT8、design/implement及上下文已补齐，状态planning_review_pending。
- 下一步审阅按目标查询两组、单组精确普通记录忘记及匹配marker/shared整组阻断方案；
  获最终方案批准后恢复task指针、分派实施。本次未改产品代码/构建/测试/设备/账号，
  未提交或归档，历史安装许可不扩展到本增量。前序config-first交付及父未完AC保持。

## 2026-11-02 当前修正：实际config导入与独立key

e124正式交付后，用户导入config.bin在第5行被路径限制阻断；只读点名文件确认6Host／
6电脑绝对IdentityFile引用／两把key，原文件未改，临时原文已清。用户明确批准
“先导入连接项，连接时选择私钥”。[当前合同](../design/ssh-config-identity-selection.md)
分离产品IdentityFile提示和实际受管key权威，保留非身份政策、旧图STATIC边和原证明。
前后端已实现，324 Flutter／802 JVM、原生／16张布局、构建lint／三APK与独立复核通过。
正式eed028f0…沿同一次更新流程保留数据安装指定板并启动，UID／数据目录／首次安装
保持，专用ADB15047已停。不恢复目录或迁移，不访问真实key／账号；新平台方法仅编译，
用户已反馈效果通过、实际remote连接成功，人工验收门通过；随后明确“可以提交”，批准
本轮44文件精确清单，排除旁任务／既有journal／未来研究及README旁任务区段，不推送或归档父任务。
[诊断与检查](../design/verification.md#20261102-ssh-config-identity-selection)，父AC开放。

## 2026-11-02 正式交付：单config新版已安装

用户明确“更新上去”。重新核对指定板AIO-3568J／API30及来源／产物，备份原公开b2dAPK
后install-r成功；设备实际e1241897…与审阅包匹配，UID10131／dataDir／首次安装保持，
最后更新10:24:03，MainActivity实际resumed。专用ADB15045已停，无库／账号／SAF操作。
[安装证据](../design/verification.md#20261102-ssh-single-config-formal-install)；人工体验与提交
仍待反馈，父完整AC开放，不归档。下方未授权／未安装描述均为本次明确安装指示前历史。

## 2026-11-02 当前范围：单config多个Host，独立私钥导入

用户反馈Download根目录不可选与电脑路径适配问题，随后明确“不用这个功能”，只需要
导入配置和私钥；进一步澄清“目录”指一个`~/.ssh/config`可导入多个连接项。当前移除
目录页／通道／树快照／整批候选／专用夹具已移除，保留单文件及编辑／粘贴，不做路径适配。
既有库内资料不删除或迁移；R5信任管理研究暂停，不启动其他task。
[当前合同](../design/ssh-key-config-connect.md)与[验证](../design/verification.md#20261102-ssh-single-config)。
父完整AC继续开放，本轮设备／真实账号／提交尚未授权；下方待体验状态为本次反馈前历史。
318 Flutter／799 JVM、当前原生求值3736／枚举71923、8张真实字体布局及正常／隔离
构建lint／三APK v2通过，正式e1241897…构建完成但未安装设备。
独立check最终PASS，无未决产品发现；spec已同步，当前本地交付ready，不提交／归档父任务。

## 2026-11-02 恢复原1008目录增量

用户要求继续，已恢复已有父任务current；目录导入14 Flutter／20 JVM定向检查通过，三个
本地APK哈希仍匹配10-30。旧/tmp原始证据已不存在，历史设备／安装／审阅／布局未重新
核对；见[当前检查](../design/verification.md#20261102-ssh-directory-resume)。用户随后询问
导入范围，已说明；人工体验及提交许可仍待反馈。下一R5信任恢复仅源码研究，未选择或
实现，不推进其他task／设备／真实账号，不归档父任务。

## 2026-10-30 当前推进：direct资料目录批量导入

已验收密钥增量提交360cca2，交付日志e0f866f。按用户“可以提交并继续”，同一1008
下一切片为 [目录批量导入](../design/ssh-directory-import.md)：所选树相对结构映射、
逐项选择／加密私钥解锁、实际native闭包、整批预览和一次提交。保留120秒原context，
不自动导入来源信任／证书或扩展复杂direct选项。819 JVM／331 Flutter、构建lint／APK
审计、28张实际字体布局与指定板31.649秒隔离验证通过，两次公钥登录／PTY，资源全清。
隔离阶段正式fc98及数据保持；用户随后允许，新增b2d91de2…已保留数据更新指定板并
启动，UID／数据目录／首次安装保持；新增交互待人工验收，尚未提交。
[正式安装](../design/verification.md#20261030-ssh-directory-formal-install)。
[验证范围](../design/verification.md#20261030-ssh-directory-import)。
父完整AC继续开放；旁任务README及邻项目保持，不新建／归档父任务。

## 2026-10-30 人工通过：提交SSH密钥增量并继续父任务

用户明确“功能通过；可以提交并继续”。当前正式fc98中的加密私钥、可选保存／复用／
忘记口令、精确删除及卡片视觉修正人工验收通过，commit_authorized=true。
当前提交包含本轮完整依赖与code/spec/design/验证，排除应用细节task及README对应插入、
所有邻项目修改，不推送／归档父任务／更新dist。独立full-scope提交复核PASS，无新增发现。
提交后继续同一1008中下一项已确认需求，先冻结单一切片，不展开整个剩余backlog，
不把“继续”当作真实账号或额外远端部署许可。

## 2026-10-30 视觉反馈：私钥卡片操作区

沿同一1008父任务修正使用／删除铺满卡片及胶囊hover突兀，只修改页面局部Wrap和圆角，
其余30项来源保持。317 Flutter／analyze、24张CJK／图标渲染及正常构建lint／v2审计通过；
独立视觉复核PASS。沿用户已允许的同功能保留数据更新流程，正式fc98已安装同板并启动，
旧公开0e8e已备份，UID10131／dataDir／首次安装保持。等待人工体验，未提交／归档／更新dist。
[本轮证据](../design/verification.md#20261030-ssh-key-card-actions)。前序799 JVM／42.572秒
隔离结果为未变宿主历史验证，本次仅UI修正不记作新执行。

## 2026-10-30 接续：私钥删除

用户指出缺少私钥删除入口并回复“继续”，沿原1008父任务补齐
[合同](../design/ssh-key-deletion.md)：精确预览／一次原子删除身份、公钥、口令和 KEY
Accounts，保留用户 CONFIG 字节和外部原文件；有效缺失身份拒绝与重导入修复引用。
799 JVM／317 Flutter、构建lint／APK审计及指定板隔离42.572秒通过，资源全清，
独立来源与原始证据复核PASS。隔离阶段正式f26a／UID10131及包元数据保持；随后用户
回复“可以”，新正常0e8e63e0…已保留数据更新同板并启动，UID／数据目录／首次安装时间
保持，未访问真实资料。既有加密私钥工作保持，未提交／归档或替换dist。
详见 [安装记录](../design/verification.md#20261030-ssh-key-delete-formal-install)与
[本轮隔离验证](../design/verification.md#20261030-ssh-key-deletion)，当前待用户实际体验。

## 2026-10-30 接续：用户选择加密私钥／可选口令保存

用户在下一步建议后回复“那就继续推进”，授权沿 `10-08-ssh-terminal` 当前父任务实施
`design/ssh-encrypted-key-connect.md`。原生口令实际公钥证明、宿主原子保存忘记／临时或
已存凭据交付与敏感界面分工实施，主会话串行构建检查。默认不保存，不剥除原文件加密，
不要求通用操作解密全部私钥；复杂恢复仍按独立关卡。原锁屏交付与旁任务保持各自范围。

本地最终304 Flutter／786 JVM、材料21005／认证1759380 ARM、五类独立加密私钥互通、
arm64包与v2/新JNI/来源核对通过。用户随后明确回复“允许开发板隔离实测（推荐）”，授权
仅在 `192.168.9.14:5555` 临时安装独立UID测试包、合成账号完整链路及精确清理；保留正式
应用和数据。当前AIO-3568J/API30/arm64完整隔离方法status0／OK1／40.512秒通过，
实际原始加密导入／错误口令／当次连接／保存复用／忘记／同公钥重导入与旧config绑定
回归均通过。服务端5次公钥及shell，资源全部清理，正式7c38／UID10131／包元数据保持。
来源、原始设备证据与清理已由独立reviewer通过。用户随后对正式应用保留数据更新明确
回复“允许”；f26a已install-r更新同一板并启动，实际hash匹配，UID／数据目录／首次安装
时间保持，原公开7c38 APK已保存。`design/verification.md#20261030-ssh-encrypted-formal-install`
记录安装与启动结果；新增Flutter交互的人工体验仍待反馈。
无本轮真实账号、提交、归档或 dist 更新授权。

## 2026-10-30 本轮正式交付与人工验收通过

正式7c38已保留数据更新指定开发板，UID10131/数据目录/首次安装时间保持。用户明确
反馈“效果可以；提交”，本轮提交条件满足；完整SSH生命周期/锁屏断开/主动重连作为同一
增量，排除其他task和邻项目修改。父完整AC仍开放，不归档，不推送。

## 2026-10-30 当前：统一锁屏断开/真实一键重连已在指定板通过

用户明确用192.168.9.14完成当前验收；同一冻结源码/隔离APK在AIO-3568J/API30实际
70.244秒/OK1，真实锁屏锁库并结束SSH、正常解锁无自动连接、实际按钮新代次/PTY及
Home/重建/通知Stop/config回归均通过，独立复核无发现。
[证据](../design/verification.md#20261030-ssh-lock-disconnect-board)。所有隔离资源清理，正式373/UID10131保持。
不再以手机或逐版本测试作当前门槛，不从未测推断不支持；无新源码或重复本地测试。
当前人工体验/正式交付待用户决策，父完整AC开放，不自动安装正式包、提交或归档。

## 2026-10-30 早段：来源/APK保持，原手机入口不可达（已由开发板接续）

用户要求继续同一SSH父task；10-28最终22项来源/APK哈希逐项一致，无新源码或构建。
原192.168.10.9:37821仍No route to host，等待当前无线ADB连接地址；新版未安装、实机待验。
继续锁屏断开/用户主动重连短测，不重启冻结/Doze调查或修改Thanox/VPN。

## 2026-10-28 当前：锁屏断开/主动重连本地通过，手机待入口

锁屏结束待认证/已建立SSH，回来提供“重新连接”，仍经秘密库解锁和全新配置/身份/信任认证。
不自动重连、不重放命令，不引入Mosh或部署tmux。保留Home后台及Activity重建/独立服务。
停止冻结写入者/模板归因和Doze保活，旧调查隔离资源全清、正式042包及UID保持。
最终诊断增量撤下不可靠的六类errno映射，18定向/768全量及构建lint/v2通过；新行为另验。
新行为最终65定向/293全量Flutter、29定向/775全量JVM及构建lint/v2通过，源码/证据复核
无剩余发现。手机安装前离线/No route to host，新版未安装，实机待当前ADB入口；本轮新
服务/网络/代理/合成密钥及ADB已清，正式应用未更新，不提交归档。

## 2026-10-28 历史：手机锁屏保活调查未通过，已停止

用户继续指定PLR110/API36并选择本人正常解锁。亮屏15秒/PTY及服务器keepalive应答正常，
锁屏首个PTY成功后停滞。独立只读采样已确认UID10499父cgroup freeze=1/events frozen=1，
子进程自身freeze=0但有效frozen=1；正常WAKEUP后UID两值变0、测试恢复。冻结写入者待查，
不再仅按native错误分类追查。待用户提供实际模板包名/UID排除及冻结动作代码。
[调查/失败边界](../design/verification.md#20261028-ssh-phone-physical-investigation)。20分钟未开始，
未观察deep idle，不算手机物理锁屏或完整AC通过。仅安全错误码透传已本地768JVM/7Flutter
边界及构建lint/v2通过；JNI六类固定失败分类79定向/771全量及构建lint/v2通过，手机
99.857秒轮仍失败，首个回执仍为通用SSH_SESSION_STEP，不能推断具体errno或根因。
用户Thanox测试包白名单/截图状态已核对，加入后仍复现；用户不能停用模板，禁止再要求
全局停用或擅改Thanox/VPN。临时资源仍在，精确列表见task implement.md；正式042包未更新。

## 2026-10-28 最新：Android16通知权限拒绝状态通过

用户提供192.168.10.9:37821，重新确认PLR110/API36并完成独立包正常安装。真实通知权限
false下完整SSH后台锁库/恢复/真实Flutter提示与应用内关闭10.594秒通过；初轮19.065秒
窄屏IME导航等待失败保留，仅修正夹具正常收键盘前置步骤，没有产品修复或断言放宽。
[证据](../design/verification.md#20261028-ssh-phone-runtime-denied)。测试资源全清、正式042包
及UID10497未变；14秒构建/lint、官方v2及独立复核通过。权限弹窗按钮、手机物理锁屏/
长时Doze和最终人工体验仍待验，父完整task不归档，本轮未提交或更新正式应用。

## 2026-10-28 最新：同板通知通道关闭通过

用户指定192.168.9.14开发板继续，重新核对AIO-3568J/API30。实际处于已解锁状态，
未使用或持久化其提供的系统凭据。独立通道关闭夹具及正常Settings操作后，同一源码
18.907秒通过后台锁库/重建/真实Flutter/应用内停止；首轮首次FGS恢复通道的一次失败
按实际状态保留。[完整证据](../design/verification.md#20261028-ssh-board-channel-denied)。
测试资源全清，正式373包未变；本地15秒构建/lint及独立复核通过。此为Android11通道
关闭验证，不代替API33+运行时权限、手机/Doze或人工体验；父task保持进行中，未提交。

## 2026-10-28 接续：通知拒绝夹具本地准备完成

用户要求继续当前task，恢复SSH父任务会话指针。新增API33+通知实际拒绝的独立opt-in，
覆盖同代次后台/重建、真实Flutter提示与应用内关闭；隔离测试构建/lint、官方v2验签及
独立源码复核通过。[结果](../design/verification.md#20261028-ssh-notification-denied-preparation)。
正常a43/隔离应用66哈希保持，新测试ec6583d7…。历史两份/tmp原始证据已不可用；
没有重新核验历史日志或源码冻结表。下一步确认当前手机目标及隔离安装/通知权限测试授权，
重建临时合成SSH编排后实测。手机/API36/长时Doze/人工体验仍待验，未操作设备或提交。

## 2026-10-27 当前补验：真实熄屏、安全锁定及系统解锁

用户要求同板继续测试并提供设备解锁凭据；仅经正常系统UI输入，不保存凭据或改锁屏
策略。指定Android11板真实安全锁定15秒下SSH往返、系统解锁但库仍锁/原SSH保持，以及
实际终端恢复/输入/重建/通知整轮85.464s通过。
[证据](../design/verification.md#20261027-ssh-physical-lock)。仅测试源追加，生产代码未变；
测试资源全清、正式373包不变，未覆盖正常a43包或提交。手机/API36/深度Doze与父完整
AC仍开放；此前未定因的UI控件等待失败保留，不据新通过虚构生产修复或归档父task。

## 2026-10-26 当前：后台会话与通知 Stop

用户明确选择沿原 SSH 父 task 推进 R8；原 task 已恢复为本会话 current，不新建。
[实施合同](../design/ssh-background-session.md)：服务持有唯一 owner、真实认证后释放材料，
现有 shell 独立于库锁定，通知精确 Stop/返回与重建恢复。本地279 Flutter/765 JVM、
最终ARM矩阵/构建/lint/签名及独立检查通过，APK a43be251…。本轮允许后在指定Android11
板完成隔离后台/重建/通知回归及真实Flutter同包两次通过；资源全清、正式373包不变。
早期一次真实UI控件等待失败未定因，保留失败与后续通过边界。手机锁屏/API36仍待验，
不自动覆盖正式包、提交或标父完整AC通过。其他SSH能力仍guided。

## 2026-10-26 最新：手机真实私钥登录与人工验收通过

最终042c6b73…修复Android16实际64KiB锁页与内部memfd chmod限制；同一PLR110保留
数据更新后，经正式ctOS选择原私钥、核对精确主机指纹并保存信任，实际登录目标及
whoami/非回显PTY标记通过。测试会话和临时资源已清理，用户人工验收并明确授权提交。
[完整证据](../design/verification.md#20261026-phone-ssh)。本轮提交已有私钥/config、
可选保存密码及兼容性修复；父规划未完成项保留in_progress，不新建或归档task。
以下相同日期条目保留各阶段历史，不覆盖本次最终手机结论或提交授权。

## 2026-10-26 最新优先：config 与无口令私钥实际连接

用户报告禁用密码服务无法登录，明确普通 OpenSSH 无口令私钥。复用当前 SSH 父 task，
按[合同](../design/ssh-key-config-connect.md)补齐实际导入、身份选择、native config计划及
key-only登录；保留原未提交密码保存工作。真实账号/个人密钥/设备操作不由本地实现推定
授权；不新建 task，不先继续密码保存设备安装，不将底层认证/解析矩阵当产品能力。

755 JVM/271 Flutter/analyze、原生1758247/issuer75、三类key-only及构建/lint通过；
用户授权后在指定Android11板完成实际私钥/config及保存密码回归，最终正式APK
`373f7161…`已保留数据覆盖安装、设备hash/原UID/启动核对通过。
[当前验证](../design/verification.md#20261026-key-config-device)。设备发现的三处旧路径
假设已修正；中断轮未计成功，测试包/凭据/映射/容器全部清理。未读取个人密钥或访问
实际账号，真实DocumentsUI/新界面人工体验待用户验收。父task保持in_progress，
不提交/归档，不自动启动其他能力。

## 2026-10-26 当前接续：可选保存 SSH 密码

用户明确不新建 task，并在本轮选择推进密码保存。复用已有 SSH 父 task 的直接 R10
切片，按[合同](../design/ssh-saved-password.md)实现默认当次、显式保存、精确账号绑定、
主机核验后复用及单条/全部忘记。已归档客户端 milestone 不重开；父完整范围继续保留。
本地实现完成，255 Flutter/731 JVM/analyze及正式构建/lint通过；独立源码复核通过，
[实测记录](../design/verification.md#20261026-saved-password)。新增能力待当前授权下的隔离
实机审阅（human-required），当前未提交/归档/安装；不推定真实账号授权，不启动其他
父范围。相邻项目修改不属于本轮。

## 2026-10-26 当前交付收尾：正式安装、说明与归档提交

用户已要求并授权正式安装与提交。APK6fa5c1…已保留数据覆盖安装到指定板，实际路径
与SHA核对通过；[功能入口/限制](../design/ssh-terminal.md)和[安装验证](../design/verification.md#20261026-formal-install)
已记录。当前前台密码SSH milestone已[归档](tasks/archive/2026-10/10-08-ssh-terminal-client/prd.md)，原全功能父需求保持in_progress。
构建runner/patch已迁入android/ssh，不依赖活动任务生命周期。后续模式为guided：归档
不自动启动父规划的其他能力，等待用户选择。相邻项目改动不纳入本次提交。

## 2026-10-26 当前：前台密码SSH实际界面验收完成

用户授权的AIO-3568J/Android11实际bridge和Flutter UI均通过，完成NEW确认/保存、密码
认证、PTY命令/渲染输出、KNOWN重连及关闭。[原始证据与清理](../design/verification.md#20261026-password-android)。
只新增一份真实UI测试，314份原有代码/runner保持；测试包和临时服务/凭据已清理，
正式APK已准备但未覆盖安装。本轮前台密码闭环完成，父task全功能仍进行中，同一正式主线。

## 2026-10-25 当前：正式密码SSH本地闭环通过

[生产密码入口](../design/ssh-password-connect.md)已接真实共享库准入、主机键审阅/CAS、
临时密码、TCP与现有PTY。最终独立OpenSSH密码/命令/resize/70秒/退出及本地门禁通过，
[原始证据](../design/verification.md#20261025-password-connect)与独立复核完成。
下一项为当前授权下的Android隔离fixture及实际界面验收；本轮未操作设备/真实库账号，
APK已准备未安装。父task仍进行中，不再拆版本或把可选完整扩展作为基础密码连接前置。

## 2026-10-25 用户更正：最新实现是唯一正式主线

[正式合同](../design/ssh-manifest.md)取消双格式业务选择、默认旧writer和按格式恢复门。
保留已交付TOTP的窄输入适配，重新编码统一当前模型；[本轮验证](../design/verification.md#20261025-ssh-mainline)。
后续以最小可用的密码SSH连接闭环推进实际账号/主机键确认/连接器与操作入口，所需准入
必须落实到该路径；可选证书和恢复能力按自身条件继续补齐，不再按版本拆主线。
父task进行中，本地未提交，未操作设备或真实账号。下方均为历史增量。

## 2026-10-25 当前接续：清单 v2 基础

[显式关系与账号](../design/ssh-manifest.md)加入plaintext2/schema及四candidate完整保留，
默认v1不自动迁移，v2恢复逐侧拒绝。[验证](../design/verification.md#20261025-manifest-v2)。
父task继续in_progress/implementation_complete=false；后续整库语义/账号实际消费、信任/
graph-aware reviewer、完整provider/恢复/connector与父AC，本地未提交，无设备/真实库账号。

## 2026-10-24 当前接续：全部证书事实（本地增量完成）

2026-10-24：[全部证书事实与签名政策](../design/ssh-certificate-facts.md)已实现CSCF168、三份公开摘要/unsigned数值/实际record来源及现代CA签名政策，保留trust/time/principal/revocation未验证。ARM22239与旧材料矩阵、定向145/全量638 JVM、normal100全重跑/fixture111及三APK审计通过；[实测](../design/verification.md#20261024-certificate-facts)。持久graph/账号、完整信任/reviewer/provider/恢复/connector与父AC仍开放；本地未提交，无设备/真实库账号。

Trellis implement限定native/Java，main全部构建与文档，check独立源码/测试/原始证据。source10/protected299，前private current_increment完整转入history。下一步持久关系与账号模型、完整CA/时间/主体/撤销及reviewer；保持生产证书拒绝及provider/恢复关闭，之后才真实Request/connector与父AC。以下为此前历史。

## 2026-10-23 当前接续：全部私钥材料与v1凭据归属（本地增量完成）

2026-10-23：[全部私钥材料与凭据归属](../design/ssh-private-material-ownership.md)已实现全PRIVATE自签/验签、v1口令唯一owner/phrase审计和password namespace/deferred target。ARM19976/独立pair13812/material7784、定向120/全量613 JVM、normal98全重跑/fixture111及三APK审计通过；[实测](../design/verification.md#20261023-private-material)。仍不提供持久关系图/真实密码账号/完整信任/provider/恢复/connector准入，父AC开放；本地未提交，无设备/真实库账号。

Trellis native/Java implement限定源码，main串行全部构建与文档，check独立源码/测试/原始证据。source10/protected295；前pair current_increment完整转入history。下一步全库持久关系authority/覆盖及password target/account模型、完整证书/信任与reviewer，最终Request资源消费义务保持；完整provider之前不开放恢复。以下为此前历史。

## 2026-10-23 当前接续：显式密钥配对证明（本地增量完成）

2026-10-23：[显式密钥配对证明](../design/ssh-key-association.md)已实现精确ID/所选口令、证书plain subject及固定domain实签验签，拒绝仅公开字段相等的伪配对。ARM13814/独立材料7784/fresh认证1748333、定向80/全量586 JVM、normal96全重跑/fixture111与三APK审计通过；[验证](../design/verification.md#20261023-key-association)。报告只覆盖明确所选pairs；全库关联authority/覆盖、凭据目标、完整信任/reviewer/provider/恢复/connector与父AC仍开放。本地未提交，无设备/真实库账号。

主会话负责安全边界实现/源码复核/所有构建，限定worker负责接线/JVM向量及独立原始证据复核。source9/protected292，原resource current_increment原样转入history。下一步明确整库关联authority与覆盖、口令唯一归属/凭据真实目标和信任/reviewer义务，保留动态资源及真实Request最终消费关卡，完整provider之前不开放恢复。以下为此前增量历史。

## 2026-10-23 当前接续：显式资源类型与引用（本地增量完成）

[资源合同](../design/ssh-config-resources.md)已实现显式第四mode/CSCR、五类声明的静态type与真实parent直接references，保留context/cwd/key-loader未决、原owner/预算/cleanup与旧mode。ARM4439含基线/effects0/capabilities0、全部旧矩阵/IO426、定向151/fresh全量564 JVM、normal94全部重跑1m52s/fixture11121s及三APK审计通过；[验证](../design/verification.md#20261023-config-resources)。source15/protected311，patch7afd7a9a…，独立复核无finding。
下一步精确私公钥/证书数学关系与凭据目标/口令唯一性、完整信任和reviewer，再补动态/cwd/key-loader/default/final Request强制点。完整义务与所有入口通过前不注册生产provider或恢复，之后才最终计划connector。报告仍partial-only，原task/父AC继续in_progress；本地未提交，无设备/真实库账号/安装/commit/archive/push/dist。以下是前序历史。

## 2026-10-23 当前接续：CONFIG静态引用与本地效果审计（本地增量完成）

[审计合同](../design/ssh-config-audit.md)已实现独立AUDIT/CSCA、真实静态Include父/行/子与parent直接references、所有分支有限政策；旧mode不升级，原owner/期限/取消/累计预算/清理保持。ARM13290含基线/effects0/capabilities0、旧矩阵/IO426、定向124/fresh全量537 JVM、normal94全部重跑1m39s/fixture11121s与三APK审计通过；[验证](../design/verification.md#20261023-config-audit)。source15/protected307，patch72f09e8a…，checker无具体遗留finding。
下一步非Include typed引用/动态真实Request义务、身份/私公钥/证书数学关联、凭据目标/信任和reviewer；完整provider与所有调用链通过前不注册生产hook/恢复，之后再最终计划connector。报告仍partial-only，原task/父AC继续in_progress。本地未提交，无设备/真实库账号/安装/commit/archive/push/dist。以下为前序增量历史。

## 2026-10-23 当前接续：实际清单受管配置检查（本地增量完成）

[受管合同](../design/ssh-detached-config-managed.md)已实现Java/JNI两阶段owner、已拥有的单份受保护CSDI、所有CONFIG roots与全job累计预算/最终cleanup fence。新ARM3683含baseline/effects0/capabilities0，原矩阵/IO426、定向101/fresh完整JVM514、normal94全部执行1m58s与fixture11122s及三APK审计通过；[验证](../design/verification.md#20261023-detached-managed)。source15/protected303，独立checker无具体遗留finding。
下一步CONFIG/Include typed引用边/全分支政策，再身份/私公钥/证书/凭据目标/信任完整语义与reviewer，之后才能注册生产provider/恢复与最终计划connector。报告partial-only，父任务继续in_progress/implementation_complete=false。本地未提交，无设备/真实库账号/安装/commit/archive/push/dist。以下为前序增量历史。

## 2026-10-23 当前接续：独立 native 配置输入（本地增量完成）

原task仍in_progress，parent implementation_complete=false。[独立配置源](../design/ssh-detached-config.md)已解除活动view依赖，拥有CONFIG副本/原期限与可重试清理，无虚构库能力。专项ARM1261/effects0/capabilities0、原eval3736/catalog71923/handle5201、IO426、fresh JVM483和normal94全部重跑通过；fixture111复用同native，三APK签名隔离/同库与22ALLOC节审计通过。[验证](../design/verification.md#20261023-detached-config)。
下一步Java/JNI实际manifest整库编排与CONFIG/Include引用/政策，之后身份/凭据/证书/信任完整语义，provider完成后再恢复/最终计划connector。原管理密码/导出加密另行判定迁移需求；父AC开放。宿主锁页上限8192KiB，8MiB只证明格式入场/故障清理，真实锁页解析6MiB。仅本地未提交，无设备/真实库账号/安装/发布；旧TOTP mutation/tmp已失不声称重验。以下为此前增量历史。

## 2026-10-23 最新接续：TOTP mutation

原task保持in_progress，parent implementation_complete=false。TOTP add/save/delete/rename
及pending/publication已迁移原origin/context、锁外校验与独占候选，预览跨Request保留
原预算和精确票据所有权。定向196/全量483、normal92全重跑/fixture114/fixed77、lint与
三APK签名隔离/共同库审计通过；独立checker最终批准，无未解决问题。
[验证](../design/verification.md#20261023-totp-mutation)。下一步完整CONFIG/Include/identity/
key/cert/credential-target/trust语义provider，再明确恢复/最终计划connector；生产validator
未注册、SSH恢复未启用。旧sessionManifest路径已移除，管理密码/导出加密不在本轮全迁移声明内。
本地未提交，无设备/真实库账号/安装/发布。


## 2026-10-22 最新接续：SSH trust CAS

原task继续in_progress/parent implementation_complete=false。原审批context/注册/期限与
精确proposal贯穿锁外source/candidate校验；provider可取消，own-CAS只延续原view。
提交后失效明确uncertain并锁库。定向202/全量469、normal92全重跑/fixture114与三APK
审计通过。[验证](../design/verification.md#20261022-ssh-trust-cas)。
下一项剩余TOTP add/save/delete/rename及pending/publication消费者，再补完整语义/
恢复/最终计划connector。本地未提交，无设备/真实库账号/发布，父AC开放。


## 2026-10-22 最新接续：普通SSH凭据保存/删除

原task继续in_progress/parent implementation_complete=false。SSH_SAVE/SSH_DELETE原context/
host gate/注册/期限贯穿，锁外source与candidate校验/加密，独占数组与一次消费已实现；
唯一effect.beforeCommit、wrapper及uncertain保持。定向152/全量455、normal92全重跑/
fixture114和三APK审计通过。[验证](../design/verification.md#20261022-ssh-entry-mutation)。
下一项trust CAS必须保留exact approval与own-NEW-CAS原public view；TOTP mutation、
完整语义/恢复/最终计划connector仍开放。本地未提交，无设备/真实库账号/发布。

## 2026-10-22 最新接续：SSH typed秘密读取

原task继续in_progress/parent implementation_complete=false。credential/private-key/bundle
读取原context/role期限/注册/精确host-KEX-selection贯穿，锁外真实source校验与最终有界
复制已实现；public锁序/即时取消和shared64容量回归保持。定向196、全量JVM444、normal92
全重跑/fixture114及三APK审计通过，独立check无遗留finding。
[验证](../design/verification.md#20261022-ssh-secret-read) · [接管](../design/handoff-ssh-terminal-client.md)。
下一项为普通mutation/trust CAS，再推进完整语义/恢复/最终计划connector；仅本地未提交，
无设备/真实库账号/发布。以下public/TOTP/bundle记录为此前增量历史。

## 2026-10-22 最新接续：SSH public读取

原10-08-ssh-terminal-client继续in_progress/parent implementation_complete=false。
SSH_FILES原context/一次effect、锁外认证/独立loan校验/closure与同步交付已实现；native
lease独立prepare/create/final attach，拒绝参数不转移所有权，不加永久旧epoch revoker。
known_hosts沿用原role.deadline/view，own-CAS与origin.cancel精确撤销保持。最终定向178
通过；全量JVM431、normal92全重跑/fixture114与三APK审计通过。[验证](../design/verification.md#20261022-ssh-public-read)。
下一项为credential/private-key的原请求/实际host-KEX-proof释放，再迁移mutation/trust
CAS及全语义/恢复/最终计划connector。仅本地未提交，无设备/真实库账号/发布。
以下同日TOTP/bundle接续为前一增量历史。[接管](../design/handoff-ssh-terminal-client.md)。

## 2026-10-22 最新接续：TOTP typed读取与最终披露

原10-08-ssh-terminal-client继续in_progress/parent implementation_complete=false。
排队前原read context/期限/epoch/phase、锁外认证/loan校验/生成、一次effect和opaque
receipt已实现；mixed绑定原注册、pure无provider依赖。实际代码按当前窗口/锁库顺序
在pub→session披露，保留transport非重入与Binder阻塞限制，copied回执和cleanup锁外。
final focused140/fresh full JVM410/23reports零失败，normal92全重跑/fixture114/lint、
固定输入normal77/三APK签名隔离/SSH库字节相同通过。[验证](../design/verification.md#20261022-totp-read-validation)。
下一项冻结SSH public snapshot/sessionManifest原请求/role/view/loan/publication边界，
再处理secret release、mutation/trust CAS与全图语义/恢复/最终计划connector。
本地未提交，无设备/真实库账号/commit/archive/push/dist。[接管](../design/handoff-ssh-terminal-client.md)。
以下同日bundle记录为前一增量历史。

## 2026-10-22 当前接续：bundle admission/effect生命周期

原10-08-ssh-terminal-client继续in_progress/parent implementation_complete=false。
审批前原BundleContext/期限/取消/注册与proposal身份、独占candidate/loan、锁外校验与
一次effect消费已实现；修复AtomicFile事务内递归读取与审批撤销后provisional能力残留。
final focused81/fresh full JVM391/22reports零失败，normal92全重跑/fixture114/lint及
固定输入normal77/三APK签名隔离/两包SSH库字节相同通过。[验证](../design/verification.md#20261022-bundle-validation)。
下一项先冻结typed read/sessionManifest尤其TOTP list/code的原context与最终release/
publication边界；再逐mutation/trust CAS与全图语义/恢复/最终计划connector。
本地未提交，不设备/真实库账号/commit/archive/push/dist；实际Android AtomicFile与
native/Flutter运行未执行。[接管](../design/handoff-ssh-terminal-client.md)。

## 2026-10-21 当前接续：恢复预览校验生命周期

原10-08-ssh-terminal-client继续in_progress/parent implementation_complete=false。
已冻结全图语义义务并迁移preview-only capture/锁外实际认证loan校验/审阅/canonical bind/
publication；原期限/取消/不可变validator注册、私有request owner、一次metadata交付claim与
最终commit fence通过。final focused66/fresh full JVM379/21reports零失败、normal92全重跑/
fixture114/lint与三APK签名隔离通过。[验证](../design/verification.md#20261021-preview-validation)。
其他typed/bundle/sessionManifest仍为后续迁移；生产全语义/reviewer未注册，SSH恢复仍拒绝。
下一项先冻结并迁移bundle admission/effect的真实原context/独占candidate/一次消费边界，
再逐入口迁移及补齐detached CONFIG/身份/信任语义，最后最终计划/connector。
本地未提交、不设备/真实库账号/归档/push/dist。[接管](../design/handoff-ssh-terminal-client.md)。

## 2026-10-19 历史：实际清单离线材料检查

原10-08-ssh-terminal-client仍in_progress/implementation_complete=false。无session材料
检查与共享key policy/CSMI/material JNI、Java实际manifest深拷贝/擦除已实现。报告恒
contentOnly=true/admissionComplete=false；CONFIG/身份关联/凭据目标/信任与整库语义仍开放。
材料ARM7784/effects0、原目录71923/eval3736/handle5201、fresh JVM358/20reports、normal95
全重跑/fixture114及三APK签名隔离通过；normal/fixture生产库相同、22分配节对应。
完整认证/PTY ARM1741410/exit0，本轮实测通过；见[验证](../design/verification.md#20261019-manifest-inspection)。
normal a1b24a0e…，material203b273a…；本地未提交，不设备/真实库账号/归档/push/dist。
下一为实际清单语义/引用/身份/信任全图与取消锁边界合同，再做逐字段最终计划/connector。
[接管](../design/handoff-ssh-terminal-client.md)。

## 2026-10-19 历史：声明catalog接续

原`10-08-ssh-terminal-client`继续in_progress。无上下文声明catalog已实现：同一readconf
词法/full Host argv、literal首次来源、静态managed Include和动态延后位置，CSCD与八config
JNI，共用borrow/owner/取消/期限/清理。declarationsOnly，不代表语义有效或最终计划。
strict11、目录ARM71923/effects0、原求值3736/handle5201、focused JVM39、normal95全重跑/
fresh JVM327、fixture114通过；最终archive对应ARM再通过，normal77固定输入再打包，
生产库两包字节相同/22分配节对应，config8/session19/archive83及三APK签名隔离通过。
normal252dc31c…/ARMf0e71e3d…，正式源码和证据复核通过。下一为实际manifest语义validator、
逐字段最终计划/精确选择/connector，SSH恢复门保留；新版Android实际运行未执行。
本地未提交、不设备/真实库账号，不archive/push/dist；父implementation_complete=false。
证据：[验证](../design/verification.md#20261019-config-catalog) · [接管](../design/handoff-ssh-terminal-client.md)。

## 2026-10-19 历史：JNI/Java边界接续

复用既有`10-08-ssh-terminal-client`（in_progress），native readconf之后的JNI/Java求值边界
已实现并过本地门：borrow-only caller lease、64槽opaque registry/短锁cancel、标准UTF8
wire/有界来源诊断、完整Options留native，Java摘要不是最终计划。strict9、focused JVM20、
最终ARM5201/effects0、normal95全重跑/fresh JVM308、fixture114与三APK审计通过。
固定编译输入后normal77项再打包，normal/fixture生产库字节一致，configJNI6/sessionJNI19/
archive83保持；final normal284e9566…/ARM1291cead…。下一为catalog/语义validator与逐字段
最终计划/connector，SSH恢复拒绝门保持。无新版Android实际执行；本地未提交、不设备/
真实账号、无archive/push/dist范围继续。证据和接管统一见[入口](../design/README.md)、
[本轮验证](../design/verification.md#20261019-config-jni)及[接管](../design/handoff-ssh-terminal-client.md)。

以下记录按各自日期解释，旧待执行/当前指针/授权文字不覆盖本节。

2026-10-15 SSH当前窄增量：在 hostfile issuer seam 之上新增 host/fixture-only pinned
OpenSSH 10.6p1 caller `ssh_pinned_client.[ch]`。它绑定 live role、managed public view、
callback environment 与 caller-owned nonblocking socket，经过真实 `ssh_api` packet loop
覆盖 partial read/write、EAGAIN、EOF、cancel/deadline、KNOWN/NEW host evidence、candidate
rollback 和 KEX session digest callback。固定 runner `run.3PZSbIzM` 为
`SSH_HOSTFILE_CALLER_BUILD gate=pass runtime=not-run normal_apk=not-wired`；normal APK
SHA256 `67668e34…`，JVM=177/0/0/0、callback=20、native boundary=27，仍不含 fixture
OpenSSH objects。hako 无 `qemu-aarch64`，未执行 ARM；production event loop/auth/PTY/
forward/service/UI、设备和外部 SSH 仍开放，task 继续 `in_progress`。

2026-10-15 SSH上一窄增量：新增 host/fixture-only pinned OpenSSH 10.6p1 hostfile issuer
seam。它绑定 `ssh/config` root→`ssh/known_hosts` 引用，复用上游 memory-stream parser 和
source-owned formatter；证书先做 revoked certificate/CA 判定，其他证书按当前 policy
拒绝；NEW exact body 走既有 one-shot managed handoff。固定 G1 manifest、严格 C11/Werror
与 AArch64 PIE link runner 通过，但 runtime 因容器无 `qemu-aarch64` 未运行，普通 APK 未接入，
`ssh_native_client` 仍 `ENOTSUP`，task 继续 `in_progress`。

2026-10-15 SSH上一阶段：在 managed `AppSecrets` known_hosts provider 上接入独立
native→managed one-shot candidate handoff，并修正 proposal receipt 校验顺序。精确
snapshot、candidate、proposal 和 proof-aware CAS writer 均绑定 vault UUID/代次/epoch、
对象 identity、host proof 与 base/replacement digest；`writeBack` 在 proposal 仍开放时
校验 `CasResult`，随后在 `finally` 清理 proposal，构造失败的 Java body clone 也立即清零。
177 JVM、native client gate=27、callback gate=20、strict compile/lint/Release 通过，APK
`3a6228f4…`，普通包排除 host-only/fixture。hostfile issuer 已在 G3.4 fixture seam 接入，
生产 OpenSSH caller 尚未接入，
task 继续 `in_progress`。

2026-10-15 SSH前一阶段（provider-only历史）：已把 role/hop/target-bound HostEvidence/CAS
seam 接到真实 managed `AppSecrets` known_hosts provider。精确 snapshot、一次性 replacement
candidate、proposal 和 proof-aware CAS writer 均绑定 vault UUID/代次/epoch、对象 identity、
host proof 与 base/replacement digest；只有 guarded commit 成功才返回 `COMMITTED`。取消路径
在 Store.commit 持锁时仍可立即 revoke。174 JVM、native client gate=27、callback gate=15、
strict compile/lint/Release 通过，APK `718c3934…`，普通包排除 host-only/fixture。生产
OpenSSH caller/hostfile issuer 尚未接入，task 继续 `in_progress`。

2026-10-15 SSH前一窄增量（provider-missing，已被顶部 handoff 取代）：pinned OpenSSH 10.6p1 source map 确认生产 known_hosts
issuer/CAS native-facing contract 尚未存在；新增 `ssh_native_client.[ch]` 只作为
fail-closed boundary，校验 role/PID/UID、CLOEXEC/NONBLOCK socket、callback
environment/token、deadline 和 bounded step，缺 provider 稳定返回 `ENOTSUP`。host-only
gate=27，普通 APK 不含 boundary 或 fixture OpenSSH object；真实 caller、provider、
partial I/O、EOF、cancel、close retry、inbound NEWKEYS/JNI proof、设备和完整客户端仍开放。

2026-10-14 SSH前一阶段：同进程、无 fork/exec 的 KEX-only native launcher 仍作为独立 opt-in fixture/host seam 完成；在此基础上，用户确认同步附着 JNI callback 与受管 config/known_hosts + exact trust proposal/CAS + typed private-key handoff 方向，bounded managed-provider handoff 已接入正常 `libctos_ssh_files.so`。role/hop-bound NEW proposal、host/KEX proof、typed request kind、Java/native 清零与 cleanup retry 通过；host gate=11、162 JVM、lint、assembleRelease 通过，最新 APK `f32bbc83…` 仍只有生产 SSH library。具体 file/CAS provider、ARM、设备、外部 SSH、vault、生产 event loop/caller/auth/PTY/转发/服务/UI和联合AC仍开放。

2026-10-13 G2构建前阶段（历史）：TOTP工作566ca51、归档f3762ba、journal74f8324完成；现有10-08-ssh-terminal-client已启动in_progress，父SSH task同为in_progress，仅维护依赖/集成。用户专项批准本轮`.14` G0安装/合成测试/清理：独立UID/API30/4KiB/Permissive实际1项1.693秒通过，rawmemfd完整可用/ASharedMemory文件形态不适用，夹具已卸载，正式APK3bc762d9前后哈希相同。G1 OpenSSH10.6p1/OpenSSL3.5.9 ABI兼容基线编译通过；当前G2合成上游文件/ProxyJump夹具实施中，Java/Gradle边界修补已复审，有效配置与四拒绝分支检查通过。尚无G2完整构建或设备运行；不是生产客户端/完整native gate。

2026-10-13 当前授权：用户确认TOTP并批准提交/归档与继续SSH；随后明确允许本轮开发板G0操作及真实秘密库操作，密码不保存至任务/日志。当前G0只使用合成数据，未访问真实库、远程账号、Root/剪贴板/系统设置；远程真实SSH账号未授权。main串行全部build/device，TOTP未测边界和共享底座in_progress保持；下方同日TOTP in_progress/SSH planning为验收前历史。

## 2026-10-13 恢复既有 TOTP 与 SSH 任务

- **Subsequent device authorization:** 用户在地址更正后明确“帮我安装、自动测试”。当前`.14`核对AIO-3568J/Android11/API30/arm64，secure=true但当前未锁；最终3bc762d9前台交接修复主包覆盖安装、读回一致。实际0相机失败恢复通过，221Flutter/86定向/analyze及独立UID7项原生通过；系统双二维码选图与管理/生命周期全流程1项72.734秒通过，临时测试包/自有图片已清理，具体失败/核清/修复按验证记录。fixture主包1efe858b，不操作真实库/账号/系统安全。复制最初被自动审批拒绝；随后用户明确允许覆盖，原生合成复制/敏感标记1项6.616秒通过且再清理两个fixture包；0相机不能证明硬件扫码。下方初轮授权/本地检查为历史。

- **Mode / Authorization:** 用户要求检查实现并继续推迟的任务，随后明确“复用现有 task，先 TOTP 后 SSH（推荐）”。复用已存在且已审阅的规划，本轮先恢复 TOTP 本地实施、测试与构建；无本轮设备安装或真实账号授权。
- **Current task:** `10-08-authenticator` 已启动为 `in_progress`。SSH 父/客户端仍 planning，后续按用户确定顺序接续，不创建重复 task。
- **Base pulse:** 工作区初始干净，最新代码提交 `5e67227`；公共库/共同管理及 TOTP SHA1/6/30 核心已实现，API30锁屏凭证快捷曾成功实测。底座仍 `in_progress`，API28/29、生物、真实进程死亡、混合 SSH/native 恢复等开放关卡保持，不据用户“秘密库完成”概括标记全量验收。
- **Dependency boundary:** 按既有合同/联合验收拆分和本轮明确授权接入 TOTP，不要求尚未存在的 SSH 业务先验收才实施 TOTP；生产 SSH validator/reviewer 缺失时继续拒绝相关恢复。
- **Local result:** Authenticator 相机/图片/手动添加、条目列表/倒计时/复制/管理及公共库接入完成；214 Flutter、122 JVM、79定向、analyze、lint0错误3既有警告和45真实字体场景通过，最终arm64/v2 APK `c704ff362ea8402709833217025e800a298917c698183bf6a4550388c40e85eb`。独立复核无剩余具体源码阻塞；完整证据在 `design/verification.md` 和 task check。
- **Next action:** implementation_complete，review=human-required；当前设备已授权安装/自动验收，本轮非copy真实系统选图及清理完成；原生复制已获专项批准并通过；Flutter复制按钮E2E/硬件相机/真实服务账号/跨设备混合关卡另记。SSH随后按已有规划先验证Android native无明文文件视图，不提交/归档当前未验收task。
- **Current board correction:** 用户于本轮更正开发板入口为 `192.168.9.14:5555`，已同步AGENTS/constraints/validation spec，替代错误 `.13` 默认入口；地址更正本身不是安装/验收证据。

## 2026-10-12 最终概览文案收敛与提交批准

- **Authorization:** 用户要求“不建task；在当前task一起完成；完成后提交”，后续“继续任务”保留该授权；不重复提交许可。
- **Scope:** 当前overview-settings全部概览/设置/安全迁移及截图反馈；最终删除DEVICE/Android运行摘要，统一网络/接口/连接范围描述，保留动态来源/计数。只提交本任务相关路径。
- **Evidence:** 最终188全量15秒、analyze1.5秒/14格式、84真字体场景、arm6428.7秒/v2通过；25bcdf7c…开发板安装读回一致。其他产品/测试/Android fixture源未变，已有快捷/返回/PTY有界实机结论与未测项按原APK解释。
- **Result:** 工作提交5e67227完成，本任务已归档到tasks/archive/2026-10/10-12-overview-settings，当前指针已清除；会话记录按收尾流程提交。原底座in_progress和其余业务planning保持，原共享快照审批拒绝边界保留，不自动启动下一任务。

## 2026-10-12 继续概览截图细节与默认解锁

- **Authorization:** 用户在初轮确认有效后追加四项截图要求，本轮“继续任务”恢复同一overview-settings指针；沿用本任务自行连接验收授权与已核对的.14开发板，不新建任务、不推断成功认证凭证授权。
- **Scope:** 分类全宽均分居中、Root标题旁绿/黄信息按钮、移除APP状态及终端眉标题，已登记默认快捷/未登记口令/失败三选择，新请求/取消/代次/路由保护；管理真实口令保持。
- **Evidence:** 独立check无产品缺陷、补3管理认证回归；188全量/53秘密库、analyze/14格式、Android夹具编译及lint0错误3既有警告、84真字体场景、arm64/v2通过。af600c41…已安装并读回一致，详见design/verification.md和task check。
- **Device:** 解锁后的AIO-3568J/API30新版布局、系统快捷直接调起/Home取消后三选择/显式重试/主口令空表单取消、AppPTY公开echo切换保持及四主入口连续双返回桌面/重开通过。成功认证新版未重测，原共享快照写盘审批拒绝不重试，原底座平台/业务关卡保持。
- **Next:** implementation_complete=true、current/in_progress，待新细节观感/成功认证等未测反馈；未提交/归档/替换dist或推进TOTP/SSH。

## 2026-10-12 概览整合与设置迁移

- **Authorization:** 用户明确新建 task、作为 current 并开始完成；已建立 [overview-settings](tasks/archive/2026-10/10-12-overview-settings/prd.md)，完成规划并启动，in_progress。
- **Scope:** 概览合并原信息四分类及完整内容，删除网络现场/能力与恢复和信息主入口；移除顶部导出，将原流程和完整秘密库管理迁到设置/安全。
- **Boundary:** 初轮仅本地；用户随后授权自行连接验收，已在当前AIO-3568J/API30覆盖安装及部分UI检查。未获系统安全修改/真实库改变/账号操作、dist替换或提交归档授权，不推进原公共底座待测项或SSH/TOTP。
- **Result:** 代码、160全量/增强后6专项、analyze/格式、60场景渲染、arm64构建/v2验签通过；APK a441d114…，design/spec同步，未操作设备/替换dist/提交/归档。
- **Device:** a441d114…已安装读回一致，概览/设置/安全及导出取消检查通过；真实共享快照保存/pull被自动审批拒绝并取消确认不存在。板随后系统重启、进入锁屏，原因未确认。
- **Next:** 已请求系统解锁，继续剩余四入口返回和AppPTY检查，保持current/in_progress；详情tasks/archive/2026-10/10-12-overview-settings/device-check.md。

## 2026-10-12 用户确认效果并授权相关任务提交

- **Authorization:** 用户回复“效果可以；提交所有相关 task 文件”，当前成果提交已获授权，不再次请求确认。
- **Scope:** 公共秘密库实现/测试/spec/design，以及app-authentication、Authenticator、SSH父任务和客户端任务的规划/研究/验收文件；仅ctOS，不推送或更改设备。
- **Status:** 用户确认当前实际效果，不替代未测平台/业务AC；底座active/in_progress，其他三个task保持planning。阶段成果提交后记录session，保留未完成关卡，不归档。

## 2026-10-12 恢复公共底座与快捷认证修复

- **Authorization:** 用户设置开发板安全锁屏并授权自行继续测试；仅本轮目标192.168.9.14:5555，不改系统安全设置或操作真实SSH账号，凭证不持久化。
- **Result:** 认证绑定Cipher的AAD移至认证成功后的guard与doFinal之间；同一真实空库流程旧版失败/修复后1项95.811秒通过，登记/快捷解锁/关闭保护/真实认证解密/主口令回退均通过。106JVM、analyze、lint0错误3既有警告与构建/v2验签通过。
- **Delivery:** 主包71d00e7c已覆盖安装、读回一致，UID10131；现有用户库正常UI开启/快捷解锁通过，结束锁定/快捷已开。隔离fixture两包已清理，未改主口令/重建库/导入导出/dist。
- **Next:** 当前指针10-08-app-authentication，active/in_progress；API28/29/生物、真实锁屏/进程死亡/非空混合及正式业务/native联合验收仍开放，不启动TOTP/SSH，不提交/归档。详见 [验证](../design/verification.md#2026-10-12-安全锁屏开发板快捷认证修复与实测)。

## 2026-10-11 主页双返回提交与收尾

- **Authorization:** 用户在下方提示交付后回复“可以提交当前 task”；当前task提交/归档已获授权，不重新请求确认。
- **Result:** 四入口根路由2秒双返回，提示位于下方并自动避让导航/安全区/Snackbar；16定向/154全量、analyze/格式及981ef814 arm64 APK/v2验签通过，用户验收与提交批准单独记录。
- **Scope:** 只提交本任务代码/规范、共享文档内本任务段落及本任务归档/日志。公共秘密库实现、设计/验证与其他任务改动保留未提交，继续暂停。
- **Next:** 功能提交a46a296与本任务归档完成，当前指针已清除；公共底座继续暂停，不push或安装设备。

## 2026-10-11 用户实机反馈与下方提示调整

- **Authorization:** 用户回复“实机验收过；但是能否把 prompt 出现在下方？”。保留为先前交付的用户验收报告，未提供设备/API/安装哈希，不冒称 agent 实测。
- **Current:** 当前任务只将提示改至下方，利用 Scaffold公共布局自动避让导航/安全区/普通Snackbar。返回/2秒/状态逻辑保留；公共秘密库继续暂停。
- **Evidence:** 独立检查最终16定向/154全量、analyze/格式通过；底部几何/Snackbar两顺序与无按钮点击语义通过。新arm64/v2验签通过，APK `981ef8145c01f1ce037f6ee5d80bd5672fe28e46fea591ac3d762fd48f9ef02a`，完整边界见design/verification.md及task check，不沿用旧7ad包证明新布局。
- **Next:** 新版APK供用户确认下方提示位置/同屏反馈观感；保留in_progress / awaiting_position_feedback，不提交/归档或恢复公共底座。

## 2026-10-11 暂停公共底座，切换主页双返回

- **Authorization:** 用户要求“暂停另一个 task；然后开始当前 task”，随后选择“四个主入口，2 秒（推荐）”。本轮本地实现/检查/构建；没有当轮设备安装与操作授权。
- **Paused initiative:** `10-08-app-authentication` 暂停推进；保留 `in_progress` 与所有已有成果/未完成关卡，在 metadata 记录 execution_state=paused。TOTP/SSH仍未启动，不把暂停写成完成。
- **Current initiative:** `10-10-home-double-back-exit`；四入口根路由首次返回提示，2 秒内再次返回退出到桌面。正常路由/弹窗/键盘返回不计数，切换/覆盖/后台重置。
- **Evidence:** Trellis implement/check完成；退出提示被浮动Snackbar遮挡的布局红灯经修复通过，14定向/152全量、analyze/格式、arm64构建/v2验签通过。APK SHA256 `7ad103a9cf2684d79b9e582e30a8e7cb6819d29e2eac3a560e03fae9c2637407`，源码/回归/产物与限制见design/verification.md和task check。
- **Next:** 主页任务保持in_progress / awaiting_device_review，真实Android返回键/手势、IME、桌面与重开需当轮授权验收或用户反馈；未安装/替换dist/提交/归档，不自动恢复公共底座。

## 2026-10-10 本地继续公共底座

- **Authorization:** 用户要求继续已有 task，并回复“暂时没有，先继续本地工作”；本轮只做本地实现/检查及平台夹具准备，没有设备操作。
- **Current task:** `10-08-app-authentication` 当前指针已恢复，继续 `in_progress`；保留其他旁任务与修改，未启动TOTP/SSH客户端。
- **Evidence:** 最终写入期限和末次SSH host gate失效释放两个问题经红灯复现修复；106 JVM/138全量Flutter、analyze、正常/fixture lint0错误3既有警告通过。真实快捷认证手动夹具两APK打包/v2验签/固定target通过，尚无真人认证或设备执行。
- **Next:** 获得已有安全锁屏设备和当轮安装/隔离验证范围后执行已准备的手动夹具；本地结果不替代API28/29、真实进程死亡、非空业务及SSH/native联合验收。详见 [验证](../design/verification.md#2026-10-10-继续任务本地效果边界修复与手动认证夹具)。历史ca85安装包不含此次修复；未提交/归档/替换dist。

## 2026-10-10 统一秘密库实施批准

- **Authorization:** 原“批准”授权底座实施与 SSH 内存探针；用户现回复“配置 B”，授权当前 APK/测试包安装及隔离设备验收。唯一当前目标 `192.168.9.14:5555` 已核对为 T-CHIP AIO-3568J / Android 11 API 30 / arm64 / Permissive；不覆盖用户库、操作真实账号或更改系统安全配置。
- **Current task:** `10-08-app-authentication` 已通过 `task.py start` 进入 `in_progress`；SSH 父任务维护集成，TOTP 与 SSH 客户端仍待底座验收后接入。
- **Execution:** Android 宿主、Flutter 公共设置/解锁 UI 与隔离 native 文件访问探针按独立文件责任推进；实现与检查遵循 Trellis 子代理流程。
- **Local evidence:** 公共流程/SSH 文件图/导出事务/恢复审阅已实现，路径 ID 复用与角色持久移除修复后最终104 JVM通过；未变 Flutter analyze/35定向/138全量保持通过，lint 0 errors/5既有warnings。实际字体窄屏/大字/键盘独立审阅，Linux OpenSSH 内存文件六组研究通过；研究不代替Android/native接入。
- **Scope update:** 2026-10-10 用户明确撤销验证码剪贴板清理，ctOS 仅生成 TOTP 并响应用户主动复制/敏感标记，清理由用户自行处理。清理时长/status/prefs/复制 ID/跟踪及竞态探针移除；后台库超时保留。
- **Device evidence:** 最终17平台测试32.066秒/真实ExternalStorageProvider1六阶段59.838秒通过，两个额外诊断单列；actual path_id_reused=true。真实provider由own磁盘VaultStore/Journal+合成密文认证验证新建/拒绝/确认/取消与主动注入stage/final半途失败清理和旧恢复，每save freshload；不是生产Flutter导出全流程或真正kill/cloud故障。初轮敏感截图/录屏/最近任务及普通恢复已实测，UI/helper源未变。生产库missing、后台30秒保持。详见design/verification.md和research/device-config-b-validation.md。
- **Technical gates:** B无安全锁屏，仅快捷early unavailable通过；成功Keystore/凭证/强生物、API28/29、真实锁屏/进程死亡/权限撤销/云provider、非空混合业务恢复及SSH语义/native接入开放。独立UID空库实际release UI+本机SAF完整流程已通过，不代替这些关卡。剪贴板清理已撤销。
- **Additional evidence:** Bridge关闭/自身timer/旧onStop/迟到picker与0秒失效预览修复后104JVM实际重新执行，analyze/35定向通过，未变138全量未重跑。新ca85/577构建验签/安装读回一致，真实HOME等6项53.408秒通过；旧callback/排序注入/core重建分列，不代表SCREEN_OFF/真实kill/生产SSH。own6套资源及默认test清理，生产missing/后台30保持；正常Main的Rootauto/active和alias维护如实记录。
- **Next:** 当前授权B的Bridge6项和独立UID空库完整UI/SAF 1项235.79秒均通过并精确清理。成功Keystore/凭证/强生物仍需已有锁屏设备；API28/29、真实锁屏/进程死亡/权限撤销或云provider、非空混合与实际SSH/native业务联合验收开放，不改PIN/访问未授权目标。保持in_progress，未提交/归档。
- **Artifact:** 生产main SHA256 ca85ec00dd7eb737454d4380e03fc6c6ae45343e3faac9fc68ab77b372116f3e/UID10131保留，默认577及独立fixture两包已卸载；UI mainf358/test83e安装读回与1项235.79秒结果分别记录。旧a309/cb829/b7c90/c4e817按原版本历史解释。完整报告见research/flutter-ui-config-b.md与research/bridge-lifecycle-config-b.md，未替换dist/提交/归档。
- **Toolchain:** `./hako flutter --version` 已验证可用；容器调用需要 sandbox escalation，已通过自动审查。未替换 dist current APK；本轮已按配置 B 连接并核对设备，安装/实跑结果另记。

## 2026-10-10 统一秘密库、TOTP 与 SSH 规划待审（批准前记录）

- **Mode / Authorization:** guided；持续仅规划，未获代码、构建、设备或账号操作授权，不运行 task.py start。
- **Tasks:** [统一秘密库](tasks/10-08-app-authentication/prd.md)、[Authenticator](tasks/archive/2026-10/10-08-authenticator/prd.md)、[SSH 接入](tasks/archive/2026-10/10-08-ssh-terminal-client/prd.md) 与 [SSH 父任务](tasks/10-08-ssh-terminal/prd.md) 均 planning / awaiting_final_review；ID/原树关系保留。
- **Scope:** 用户撤销 HOTP 的全部设计/实现，只保留已确定离线 TOTP（相机/图片/手动、条目/时间码/复制）与 ctOS 自身完整加密备份，其他平台迁移排除；已确定 SSH 客户端/config/Include/ProxyJump/信任/转发/手动 Stop 范围保留。
- **Base:** 唯一主口令/KDF/密文文件与受管 SSH 文件对象/设备生物或锁屏快捷/共同秘密库设置/使用会话/管理认证解密/改口令/完整导入导出事务/敏感窗口与复制 helper。前台共享、锁屏/手动即锁/重启锁定；后台默认 30 秒可选（0 即锁），验证码复制默认 30 秒可调且仅尽力清理本次 clip，两项设置独立。
- **Dependencies:** 先交付并验收公共底座，再由 TOTP 与 SSH 分别接入；TOTP 页面不是 SSH 的依赖。SSH 父任务管理完整需求和最终集成，不是另一份业务实现；真实依赖写在子 task，而非由父子树位置推导。
- **Technical gates:** native 无明文磁盘文件视图/Include/ProxyJump/信任写回探针宜在底座接口冻结前验证；密码库/KDF/资源上限、API 28/29 与 30+ 真实认证/Keystore、窗口及剪贴板竞争需定向验证。不满足既定行为回规划，不静默降级。
- **Progress:** PRD/design/implement 与 JSONL 已按剩余确定范围整理；产品实现、算法/平台探针和真实设备验收均未开始；2026-10-10 文档/元数据/真实上下文/链接及 diff 检查通过。历史 HOTP 讨论与曾暂定状态见 design/changelog.md 和任务 check.md，以本节最新撤销决定为准。
- **Next:** 对最新完整规划进行共同最终审阅；只有后续明确实施授权才开始公共底座，当前不推进实现。

## 2026-10-06 Flutter 优化交付

- **Mode:** `guided`，已获本任务完整方案实施授权。
- **Task:** 全 Flutter 实现与验证完成，本轮按计划提交及收尾；[归档记录](tasks/archive/2026-10/10-05-flutter-experience-polish/check.md)。
- **Goal gate:** 最终观感与提交确认已通过；2026-10-06 用户回复“观感通过，按计划提交”，原等待确认的阻塞已解除。
- **Authorization:** 用户要求按获奖级品质参照持续优化，澄清范围为整个 Flutter，已同意创建任务并规划，并回复“允许开始实施”。配置 A 可用于已批准方案的 ctOS 有界安装、界面和关键路径验证。
- **Scope:** 全部现有 Flutter 页面/状态，设计统一入口 `design/flutter-experience.md`；不增加产品能力或修改平台权限策略。
- **Evidence:** 最终 analyze 无问题、103 项测试通过、107 场景/127 张 Flutter 矩阵图片与独立 IP 复验；最终 APK `37d22600…` 构建/签名通过，配置 A Android 15 覆盖安装、base.apk 哈希一致。全部信息入口、密码结果/复制、App PTY/Tab/历史/输出搜索复制及关闭已实测。具体边界见 `design/verification.md`。
- **Next action:** 本轮授权涵盖工作提交、此任务归档与 journal，不包含 push。后续新工作仍按 guided 模式另行确认范围。

## 2026-09-28 已完成主线记录

- **Mode:** `guided`
- **Authorization:** On 2026-09-28, the user directed Codex to complete the remaining Trellis task graph in order and archive all legacy tasks, then confirmed the parent task's three-commit plan. That authorization is fulfilled and does not extend to new scope or device actions.
- **Current scope:** The three child tasks and `09-25-product-experience-opportunities` are complete and archived. No active task remains.
- **Current task:** None. The parent integration mapped P0's eight historical acceptance criteria to saved evidence, repaired archive links, and reconciled `design/` with the delivered slices. Its documentation work commit is `3e78ad3`; archive and journal bookkeeping follow.
- **Completed evidence:** P2 implementation `ca04b04`, archive `949a0f6`, journal `a30e0ae`; P1 implementation `fc254a4`, archive `9c78cfe`, journal `5d11297`; P0 implementation `90024df`, archive `d00f11d`; bootstrap archive `71c4130`. Parent integration evidence is in the archived task's `check.md` and `design/verification.md`.
- **Device access:** No device access is currently authorized by this completed graph. Prior task device results remain scoped to their recorded APK and target.
- **Next action:** New project work requires a separate bounded scope; do not infer priority or device authorization from these archives.
