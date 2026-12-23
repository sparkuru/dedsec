# SSH 终端与公共认证集成设计

## 2026-11-23 跳板保存密码的逐跳确认（尚未开放连接）

受限的跳板实现准备在每跳完成主机验证后，显示该跳的真实用户名、主机及端口，
让用户明确选择“使用已保存的密码”或取消；不展示当前实现无法接收的输入和保存选项。
不沿用上一次确认授权后续跳板。UI Pro Max 的交互和 Flutter 指南要求保留明确取消、
可访问控件及小屏大字可操作性，因此复用现有可滚动受保护对话框及其生命周期，
不另建外观体系。`savedOnly` 票据、Dart 边界及 Java mailbox 都拒绝输入新密码或保存；
缺少已保存凭据、密钥／交互认证和首次信任仍不是该切片支持的连接。

产品总门禁仍在网络操作前拒绝跳板，待跨跳取消与凭据发送顺序、真实服务端整链、
失败清理和相应复核完成后才可重新评估；界面或协议完成不代表跳板已经可用。

## 2026-11-18 接续：自动提示的保存和复用

沿 R10 在服务器驱动的本地密码和私钥口令提示中复用公共秘密库。指纹核验和服务端方法选择完成后，密码按实际主机、端口和用户名查询，私钥口令按所选加密私钥的确切身份查询。UI Pro Max 的 Flutter 表单和焦点检查支持沿用当前带遮掩输入、输入旁校验及取消操作的可滚动弹窗。默认仅本次，显式勾选才保存；存在精确匹配时可选择使用已保存项，切换时清除输入并取消保存选项。服务器交互式问题仍沿用原题目和应答控件。

选择复用只提交选项，原连接 owner 在当次方法票据及主机证明约束下读出所需秘密。用户显式选择保存的候选必须通过该因素及最终认证，在 shell 成功后、连接发布前经现有受保护库事务写入。取消、锁屏、超时、其他写入、拒绝及迟到应答仍受原连接边界约束。测试覆盖保留旧入口，以及两个自动提示在小屏键盘和大字号下的两个选择。

## 2026-11-16 新目标：服务器驱动的连接认证

按用户新描述，连接页只要求目标和可选的明确私钥；指纹核验后随实际服务器答复
请求密码或展示认证问题。服务器只允许公钥而用户没有提供或提供的密钥被拒绝时，
清楚失败；真实 PARTIAL、最终 SUCCESS 和 `none` 成功保持不同语义。
[实现边界、顺序及验收](../../../../../design/ssh-server-driven-authentication.md)。

原配置计划只有各方法启用及两条 KBI 续接布尔值，缺少自动选择所需的完整首方法
优先次序；现在已接入固定 OpenSSH 实际有效顺序、同一连接的认证状态机及受保护动态
提示并完成本地分层回归。旧显式入口在设备端到端完成之前保持可用；自动提示的保存／
复用仍待实现。[验证及范围](../../../../../design/verification.md#20261116-ssh-server-driven-auth)。

配置首步采用 CSCP／CSPP v5：保留 v4 字段，在保活次数后增加一个 u32；低 24 位
依次存放最多三个非零方法码（1 公钥、2 keyboard-interactive、3 密码），左对齐、
尾部补零，高 8 位为零。固定 parser 的实际 PreferredAuthentications 决定首出现顺序，
禁用方法不进入序列，重复项只保留首位置；无显式值按固定 OpenSSH 已支持方法的默认
顺序公钥→交互式→密码。接收端严格校验唯一性、空位、已启用集合及未知值；v1–v4
不包含完整顺序，标记未知，不能为自动认证猜测顺序。该计划字段单独完成不代表自动
认证已实现；旧显式连接仍按既有认证选择运行。

认证内核在既有 owner 与不可变已选计划上使用不取凭据的同连接 `none` 发现：
仅在已完成 KEX、主机信任和 userauth service 之后开始一次，沿用用户名与原期限；
结果分别是 PENDING、METHODS、NONE_SUCCESS、PARTIAL，方法位只表达公钥、KBI、密码
及存在其他名称。仅接收有界、合法的当前 server 列表；方法列表不可证明凭据有效。
NONE_SUCCESS 是真实最终认证成功，不能作为密码／私钥成功返回，也不能继续认证；
METHODS／PARTIAL 只允许向当前 server 确实列出的方法推进。旧 session 若未调用发现
则不改变行为。延期绑定、动态密码及整体自动入口已接入，相关设备验收尚未完成。

新自动会话使用不可变 CSASv4 连接计划：保留原角色、用户名和可选的明确私钥元数据，
不含登录密码；KBI 形状用于未选私钥的计划，私钥形状用于已选私钥的计划，另附 u32
实际允许的方法 mask（公钥1、KBI2、密码4）。无选中私钥的计划不能授权公钥；mask 0
仍可处理真实 `none` 成功。v4 必须先完成发现，之后才可按实际服务器方法和计划授权
启动认证；旧 CSASv1–v3 与现有显式入口不变。该计划不按自身推断服务器列表或交付秘密。

动态密码首步以 CSASv4、当前发现答复和原计划回执共同授权，不在连接计划中保存密码。
完成主机核验后，服务端确实列出密码且配置允许，才可向同一 owner 提交一次新输入；
native 复核计划、角色、原 KEX、会话、视图、期限与当前方法，生成绑定原计划及 KEX
的 CSAPv2 阶段回执。传输中各层拥有的秘密副本须擦除；空值和超长值沿现有密码边界
拒绝。此 native 首步本身不创建 UI 输入票据，不证明动态界面或 MFA 已接通。

密码输入票据独立于服务器 KBI 问题：由原 native owner 在上述发现后创建，绑定原角色、
会话阶段、随机 id、deadline 和前台／secret 状态；跨线程只能对当前票据提交一次。
取消、过期、信任或会话变化时销毁待消费副本，owner 消费后立即交给同一 native 阶段并
擦除副本；迟到／重复结果不能进入任何连接。等待期间继续驱动原连接、复核状态。不得
把本地密码问题伪装为服务器发送的 KBI challenge。

认证发现完成、上一因素 PARTIAL 或某方法普通拒绝后，旧 `step()` 故意返回 EALREADY，不能在动态输入
等待循环中调用。新增同 owner 的有界 prompt poll：复核原计划、角色、视图、KEX、
实际方法和期限，非阻塞读取加密流，仅消费有界 banner／扩展或识别断开；不接受未经
请求的认证结果，不产生 credential request。UI 等待时用此 poll，随后再次验证并在
同一 session 提交输入。断开或异常应在等待时中止，不能因用户尚未点击就误报失败。

动态密码或已选私钥真实收到 PARTIAL 后，只有服务器本次列表确实包含 KBI、且原
CSASv4 和配置允许，才能按原 owner／KEX 进入 KBI。普通拒绝不算因素通过，但可按
服务器最新列表选择配置允许、尚未尝试的其他方法；不重放被拒绝的输入。自动计划
每种方法最多尝试一次，最多三种方法；切换已选计划的首方法本身占用第二 native
阶段，因而最多使用第四阶段。各转换使用 CSAPv2 证明原始计划和实际阶段；历史
CSASv3 的第二阶段和 CSAPv1 回执不改变。无支持的下一方法时，PARTIAL 报需要更多
认证，普通拒绝保留实际拒绝错误；不得将其标成成功或暗中尝试未授权凭据。

## 2026-11-16 认证启动时的主机证明失败诊断（本地验证）

密码和私钥的 `begin*Auth` 会在 native 调用期间同步请求受选凭据；Java 回调复核
原 host／KEX／身份绑定后才允许一次读取。若该回调报告内部 `SSH_HOST_PROOF_INVALID`，
session 原本仍因回调撤销以 `SSH_SESSION_CANCELLED` 结束。连接器可复用 KEX 的固定
诊断裁决，但只包围密码／私钥的首次认证启动：确认是同一回调、原角色和原请求仍有效，
本次没有受跟踪的凭据／换键信任写入，才返回证明失败；底层 session 不重试或继续。
诊断前还须验证 callback 与该 native session 的对象身份完全一致，禁止跨连接引用错误。

此时握手已经完成，诊断 guard 采用原认证 `check()` 与原请求期限，不使用已结束的
`ConnectTimeout`。已取消／锁库／视图失效、写入不确定、回调外部取消以及 owner
发布竞争沿上轮合同。KBI 首方法及自动续接不改变；不以普通认证拒绝、其他回调错误或
异常文本推断证明错误。JVM 测试须触发真实 Java 选中凭据回调的跨角色证明拒绝，验证
密码和私钥均无秘密读取、无第二次 native 认证及无 shell，并单独测试各项生命周期和
模拟的较短连接期限已过而认证原期限仍有效的分支。生产调用采用 `check()`；模拟时钟
不等于真实配置或设备端到端结果。设备、JNI 和真实服务器证据另列。

## 2026-11-16 主机证明失败的连接诊断（本地验证）

本切片针对 AC4 的已知诊断缺口：主机证明回调因角色／绑定不一致失败后，native
会停止握手，Java 会话将回调自身的撤销统一归为 `SSH_SESSION_CANCELLED`。只在
同一次 KEX 的该终态确实对应内部 `SSH_HOST_PROOF_INVALID`、原回调没有外部取消，
且本次未发生受跟踪的凭据／换键信任写入、原连接的取消、秘密库及实际传输期限检查
仍通过时，连接器向原有界面透出固定证明
错误。底层会话仍保持终态，不重试 native，也不为失败的证明提供凭据或信任能力。

连接 owner 在发布此类失败时要与 Stop／锁屏的取消状态协调：先发生的取消或锁屏保留
原有终态；正常失败先发布后，迟到的取消不能改写已完成的结果。换键或凭据持久写入
结果不确定时仍按原桥接规则锁库并报告 `VAULT_COMMIT_UNCERTAIN`。受跟踪写入一旦发生，
诊断保留原 `SSH_SESSION_CANCELLED`，以覆盖 future 发布后、界面收到回执前的取消。
普通 native 错误、
真实 CHANGED、用户取消和其他回调错误不由字符串推断成证明失败。
显式 session／回调取消与普通期限或视图错误竞争时保留 session 取消；guard 已报告
`VAULT_COMMIT_UNCERTAIN` 时仍由不确定结果优先。

范围为回调快照、KEX 连接器错误转换、owner 的终态顺序及其 JVM 竞争测试；原生协议、
认证选择、持久信任与 Flutter 文案不变。短于原请求期限的配置 `ConnectTimeout` 在
此失败路径上重新检查，但不改变其他成功或交互路径的既有期限语义。真实 JNI、设备
与真实服务器结论仍须分别获得证据。
认证启动时的回调和原认证期限未纳入该 KEX 切片，后续处理见上节。

## 2026-11-16 服务器保活配置（本地实现）

由固定 OpenSSH Options 求值 `ServerAliveInterval`／`ServerAliveCountMax`，在
CSCP／CSPP 新版本中承载非负有界值，旧版本解码为 interval 0/count 3。连接器从同一
已验证配置快照冻结策略，手动连接保持 interval 0；认证成功后、会话交接前向同一
native owner 配置一次。native shell pump 在无服务器输入的实际间隔后发送需要答复的
`keepalive@openssh.com`，有序匹配 SUCCESS／FAILURE；输入重置时间，答复重置未响应
计数，超限按已有终态关闭资源。计时使用现有 CLOCK_BOOTTIME，不另起线程或继承旧
会话授权。默认、配置顺序、源变化、缓冲背压、取消／锁屏和异常均须测试。

当前尚无其他客户端 global request；未来 TCP 转发必须引入共享有序答复关联，不得将
所有 global reply 误归保活。当前不实现首认证自动发现、ProxyJump 或转发，其他未消费
配置继续拒绝。分层边界见 [设计](../../../../../design/ssh-server-alive.md)与
[研究](research/server-alive-20261116.md)。

## 2026-11-13 连接目标、认证与后续问题的统一流程（用户要求继续实施）

**界面与选择。** 连接页保持一条操作主线：选填连接目标 → 在同页选择认证 → 按该
方式填写密码或选择实际私钥 → 连接。配置主机选择只返回已选 Host，不在配置列表里
混入认证方式或密钥；资料管理入口与快捷入口保持一致。选定配置后以紧凑的别名／目标
摘要及明确的更换、切手动操作代替重复的只读大字段堆叠；缺失用户名仍允许填写。密码、
私钥和服务器直接提问仍在连接页选择；不要根据 IdentityFile 提示擅自选密钥或忽略
真实配置政策。换键弹窗调整宽度、指纹信息层次、来源详情、间距和按钮样式，完整指纹、
可复制性、大字号滚动、实际来源与真实按钮一次确认仍保留。

配置选择结果需有明确的“仅目标”类型，不能沿用两个默认 false 被解读为私钥的结果。
取消选择器需复核并恢复原公开目标与认证状态；新目标已有选择只在身份、成员与来源
binding 完整复核后保留，否则要求重选，密码和私钥口令按原保护规则清除。当前 key-only
取消会清掉 config 与认证模式；同目标新 binding / key 元数据也存在 UI 重验缺口，
本轮一并修复，不把宿主既有最终 guard 当作 UI 可以静默换选择的依据。

**服务器后续问题。** 用户已选择：首方法实际部分成功且服务器确实提供后续问题时，
直接在原连接呈现问题，用户自行输入或取消。去除要求用户预先理解的复选框；在内部
新增有界自动续接意图，与旧显式 `continueKeyboardInteractive` 严格模式区分，保持旧
调用的参数与策略语义。自动模式先按真实 config 和已选首方法冻结可用能力；若配置
不允许 KBI，仍允许首方法单独成功，只有服务端确实返回 PARTIAL 才给出无法继续的
准确提示。仅在有效能力、真实 PARTIAL 和服务器方法列表均允许时，复用原不可变
CSASv3/CSAP、同 socket/role/KEX、一次密钥读取和 KBI 票据；普通 REJECTED、其他后续
方法、阶段重试及自动填答不在范围。最终 USERAUTH_SUCCESS 和 PTY/shell 仍是交接门槛。

自动续接涉及 Flutter 事件就绪与页面生命期：即使问题先于状态/回执到达，也必须在
原受保护请求、有效前台/秘密库和截止时间下展示或安全取消；后台、关闭、锁定与迟到
结果不能复活页面。普通单因素成功不能仅因新增的 KBI 等待或多余握手而受阻。重连只
携带公开目标与自动续接意图，重新求值配置，不携带旧问题、回答、密钥或 stage。
此前换键签名及精确来源 CAS 不因认证体验改变。

**验证边界。** 针对 config 无 KBI 但首方法成功、真实 PARTIAL、服务端无 KBI、配置
顺序限制、首方法拒绝、换键、取消／后台／锁库／迟到挑战分别验证；Flutter 实际字体
与视图尺寸检查 320×568、568×320 和宽屏／2× 字号。JNI/Android、设备安装与用户体验
另行记证，不能由编译或 mock 推断。研究依据：
[配置选择](research/config-selection-journey-20261113.md)、
[后续认证](research/mfa-automatic-continuation-20261113.md)。

## 2026-11-13 换键后一次核对并继续（本地实现）

用户选择直接核对新旧指纹，明确“信任新指纹并继续”后继续该连接。此前 CHANGED
在 native 直接失败且未把新 key 发给 UI；config 的实际 trustPath 在 connector 已求值，
现有错误弹窗不携带该事实，故回退要求用户从两组中选择。新方案绑定原连接的实际
来源、旧记录和服务器本次 key；确认后只继续受审阅 key 的握手，验证实际 KEX 签名、
完成 source-bound 替换后方可向远端认证流程交付所选凭据。本地密钥检视及用户明确
选择的保存动作仍按既有合同处理。禁止凭 Dart 指纹或两个来源指纹相同来
授权；受保护／共享记录、源失效、取消和未确定写入仍须安全处理。

用户审阅该目标及完整范围后选择“按方案实施”。本地分层测试已覆盖 native 证据、
实际秘密库提交和生命周期；JNI 与设备端到端仍待单独验证。与旧“忘记后由用户手动
重连”约束的差异仅限本轮显式信任并继续的交互。
[背景和证据](../../../../../design/ssh-host-trust-management.md#2026-11-13-换键后继续连接本地实现)。

初步执行边界：使用不具备凭据权限的独立 provisional 审核／签名事实，绑定实际单一
受管来源、旧记录、新 key、原 role/owner/view、期限及配置快照；不能把它包装成正式
hostProof 或从 Dart 文本反推权限。新 key 的签名／NEWKEYS 通过后，原 owner 对原来源
执行一次 guarded CAS，成功时才共同发布正式 host/KEX proof。既有 NEW 提前提交与
CHANGED 直接终止不能直接复用为此时序。候选跨回调所有权、回调重入、超时及 own-CAS
epoch 已分别由同 socket 合成协议和 JVM 实际秘密库测试；失败／不确定不得执行认证或自动重试。

连接目标区域另提供配置主机快捷选择，沿用受保护选择和显式认证／实际私钥；取消后
重新验证并恢复公开选择，不回填秘密；配置或 key 已变化则要求重选。独立研究：
[原生信任与KEX](research/host-key-recovery-flow-20261113.md)、
[界面路径](research/host-key-recovery-journey-20261113.md)。

## 2026-11-13 私钥续接诊断与指纹对话框

首方法实际 PARTIAL 而用户未允许续接时，用 `SSH_AUTH_PARTIAL` 表示服务器要求继续
认证；提示只条件性提及交互式选项，不声称服务器一定提供 KBI。实际拒绝仍为原错误，
不自动重试、不改变后续方法或 shell 准入。换键与忘记确认的文本按钮采用现有 12dp
圆角状态层，保留颜色、触控范围和受保护确认。用户手动及 config 私钥续接均反馈通过；
本轮修正后的设备视觉验收仍开放。
[验证](../../../../../design/verification.md#20261113-ssh-key-config-dialog-feedback)。

## 2026-11-13 接续：区分主机证明失败与换键

内部 host proof／role／key／digest 绑定异常使用 `SSH_HOST_PROOF_INVALID`，持续拒绝
认证及信任写入；界面只说明身份验证未完成，不提供忘记旧指纹。实际 CHANGED 分类继续
使用 `SSH_HOST_KEY_CHANGED` 并走原预览、确认和新连接审核。JNI 回调失败可能经现有
生命周期检查转换为取消等错误，不承诺所有内部失败都以新码到达界面。

## 2026-11-13 人工反馈接续：原地忘记与失败诊断

冲突提示的忘记操作应留在连接页上下文，直接呈现针对实际目标／来源的最新忘记预览和
明确确认；不能仅隐藏管理页而绕过锁库／前后台／期限／取消／源绑定及终态回执。配置
实际来源不能推断时须安全地要求选择，受保护记录阻止删除。管理区展开标题与子操作
提供充分的视觉间距，保留窄屏、大字、键盘及无障碍操作。

重新诊断图二通用错误，区分真实连接错误映射、服务是否存活、主机变化和认证挑战；
不得将缺失测试服务误判为应用认证通过或失败。合成服务须有可核对的生命周期和结束原因。
已为 `SSH_SESSION_STEP` 增加协商／通信失败提示；确认和终态回执要求真实按钮，覆盖／
伪造路由结果不能沿用授权。实际两种认证的隔离界面及正式更新结果见
[验证](../../../../../design/verification.md#20261113-ssh-feedback-direct-recovery)，后续人工反馈见下。
用户随后反馈“可以；目前能够接受了”，本轮体验按该范围记录为可接受，详见
[人工反馈](../../../../../design/verification.md#20261113-ssh-feedback-human-acceptance)。

## 2026-11-13 连接表单与主机密钥变化恢复

用户要求整体表单主次清楚，冲突时提供查看、忘记和取消。表单以连接目标、认证凭据、
本次选项及连接操作为主线，私钥／配置及密码管理作为次要入口；删除重复空闲返回，保留
忙态取消。保存／复用／忘记密码、私钥口令和续接选择的既有状态语义与清理保持。
UI/UX Pro Max Flutter与UX检索支持按约束布局、清晰错误恢复、确认破坏性操作和触控可达；
采用现有主题和组件，覆盖窄屏、大字、键盘及宽屏，不引入新设计体系。

仅对`SSH_HOSTKEY_CHANGED`／`SSH_HOST_KEY_CHANGED`提供目标绑定的冲突对话框；撤销、
不支持及其他失败保持既有错误路径。冲突仍拒绝连接，不能凭UI文本或旧结果批准新键。
查看／忘记复用已有受保护主机信任查询及source-bound preview／commit；预填实际目标，
无需手工重新输入，忘记前显示真实旧指纹并二次确认。手动密码／独立KBI使用password组，
手动私钥使用config组；配置主机的实际信任文件可能非默认路径，不能仅凭模式猜组，
应展示可管理组及其范围并要求用户明确选择。无法管理的来源仍安全失败。
现有失败不提供新密钥指纹；明确说明重连时才可核对，禁止编造或隐式接受。完成忘记后
要求用户主动重连，连接方式／目标从公开提示重读并复核，秘密不保留或自动重放。

失败事件与原连接RPC可能先后到达，冲突界面必须仅出现一次，不能在原连接仍持资源时
提前执行信任操作；覆盖、后台、锁库、取消、重连及迟到回执均不能复活失效对话框或
越过原保护／提交结果生命周期。完整主机信任及秘密库约束见相关spec。

11-06最新状态：用户报告恢复并要求继续，已沿既有授权保留数据更新正常418f6d13…并启动。
实际APK／签名、保留身份及MainActivity核对通过，自有ADB已清理；
[交付记录](../../../../../design/verification.md#20261106-ssh-mfa-formal-install)。人工体验／提交／完整父AC仍开放。
下方不可达为11-05历史。

11-05最新交付状态：用户另授权同板保留数据更新正常418f6d13…并启动，准备及独立复核完成；
指定板连接返回`No route to host`，未备份／安装／启动，自有ADB已清理。
现有授权保留，等待设备恢复可达；[执行记录](../../../../../design/verification.md#20261105-ssh-mfa-formal-install)。
下方未获正式更新授权仅描述11-04隔离阶段，真实账号／提交／完整父AC仍开放。

## 2026-11-04 已批准增量：方法串联

[已批准设计](../../../../../design/ssh-mfa-authentication.md)约定password／publickey→KBI单次续接。
现有native丢弃后续方法列表且partial进入终态，Java／callback为一次冻结选择；必须显式
区分方法完成与全部认证完成，绑定同一计划／host／KEX／原期限及独立阶段收据，不能放宽
单方法一次消费。config需消费实际方法顺序，UI保留单选择框并加默认关闭的续接选项。
用户回复“开始”后已按冻结wire分派实现；本地分层检查、正常／隔离APK闭包及独立复核通过，
最终正常418f6d13…与隔离0819dddb…使用相同生产JNI5356b964…；原生按确切最终归档重验。
用户随后另回复“授权”，实际指定板方法10.415秒、5auth／5PTY及全部清理与独立证据复核
通过；正式更新／账号／提交未获本轮授权，父完整AC不关闭。
项目UUPM Flutter检索支持继承字体缩放、controller回收及忙态反馈；续接选项沿已验收的
圆角整行交互／48dp／说明换行，认证方式切换即清除，独立KBI不显示或发送续接许可。

## 2026-11-03 KBI界面反馈修正

用户已反馈其他认证体验通过；本轮只调整Flutter表单与私钥卡片。
认证选择使用单个有标签的表单入口及可滚动选择对话框，复用原认证切换/敏感数据清理；
说明紧跟选择框。弹窗受原路由/前后台/忙态约束，迟到选择无效。
同类保存选项用圆角Material限制hover/focus/press，保留可见状态与整行点击。
私钥使用/删除等操作统一有边框按钮、48dp触控和12dp圆角，按内容宽度换行；
删除保留错误色、图标及原确认流程。协议、平台接口、库格式和认证范围保持。
验证以有意义的widget回归、实际字体与交互状态截图、正常APK构建/lint/审阅为准；
既有native/JVM/指定板合成认证结果仍引用原证据，不冒充本轮重跑。

## 2026-11-02 当前实施：keyboard-interactive

[本轮合同](../../../../../design/ssh-keyboard-interactive.md)实现手动/config显式KBI，
多提示/多轮与默认当次回答；保留host/KEX、原deadline和partial无shell，MFA串联另行。
需要独立method-aware协议状态、选定方法证明、严格JNI/Java挑战wire、原轮次一次响应、
typed受保护表单和清理回执。用户“可以”已批准入口/MFA拆分，wire和具体资源上限
现已在合同冻结并完成本地实现/检查/构建；另获“授权”后指定板隔离8.348秒通过并清理。
首次夹具编辑回执与空reverse解析错误已修正，生产源码保持；2026-11-03又另获正式
保留数据更新授权，50614d4d…已安装启动。人工体验待反馈，不授权真实账号操作。

## 2026-11-02 接续：主机信任管理已批准实施

[本轮合同](../../../../../design/ssh-host-trust-management.md)补齐R5/AC5窄恢复：实际host+port
查询两种精确对象，按组预览/忘记全部普通单目标旧记录；共享/通配和匹配CA/吊销/
不支持记录整组拒绝。忘记不批准新键或恢复连接。固定parser+原byte spans生成单对象
source-bound replacement，保留无关字节、原context/期限与一次bundle事务。独立wire/
typed通道，不改CSMI、vault schema或NEW-only trust authority。UI复用Form/保护路由/
主题/可滚动确认框，UUPM Flutter检索支持Form、Semantics、大字和48dp操作。
用户回复“开始”批准本地实施/测试，native/JNI、Java与Flutter按明确所有权并行实施。
CSHTv1与四操作metadata合同已固定；最终353 Flutter/828 JVM、native矩阵/20张布局、
normal/fixture构建审计与指定板JNI3/真实CHANGED→忘记→NEW/Known/PTY均通过并清理。
原生实际负分类只增加受约束终态诊断及类型异常，不新增批准回调；正式5e70已保留数据更新并启动，
新增页面已获用户“通过；可以继续；”反馈，人工体验门通过，沿原1008核对下一增量，
完整父AC保持开放。

## 2026-11-02 当前：配置身份路径只作提示

用户已明确批准先导入Host连接项、连接时选受管私钥。实施合同为
[SSH配置连接项与显式私钥选择](../../../../../design/ssh-config-identity-selection.md)，研究为
`research/config-independent-identity-20261102.md`。新增受限产品原生hint／direct结果，
原generic模式严格；保留旧可证明STATIC身份边而不是迁移或关闭图校验。前后端接口增加
有界identityHints，keyIds列当前可用key，连接两处准备均绑定显式key；原schema／CSAS／
KEX不放宽。UI沿现有受保护选择弹窗，单key也明确点选，路径提示可滚动、48dp操作，
取消不选择；复用既有Form／Semantics／大字规范，不建适配向导或第二设计体系。

## 2026-11-02 当前范围：config中的多个Host

用户澄清“批量”指一个config导入多个Host，明确不需要目录功能及路径适配。本轮退掉
目录页／typed API／ssh.directory*通道／树快照与候选／专用provider及测试；保留已有
单文件config与私钥导入、配置编辑／粘贴、真实native多Host求值和原秘密库／认证生命周期。
已有目录导入结果使用相同文件模型，移除入口不迁移或删除库内资料。共享生命周期修正
若仍适用于单文件导入则保留；不使用整文件git回退覆盖无关改动。界面沿用现有Wrap动作区，
配置入口简化为“导入配置”，说明一个config可有多个连接；UI/UX Pro Max Flutter检索已核对现有Form／Semantics／大字规范，不新设计迁移交互或主题。
目录合同转为历史记录，原授权未包含本轮设备安装／真实账号或提交。

2026-10-30 当前接续：[direct资料目录导入](../../../../../design/ssh-directory-import.md)，
一次树快照、明确选择／逐密钥解锁、严格引用闭包与整批原子提交。固定120秒原票据，
来源信任／证书等必须阻断或由用户明确排除，不以目录picker代替交付。

2026-10-30 私钥删除接续：按 [合同](../../../../../design/ssh-key-deletion.md) 实现精确预览／
原子删除，保留用户 CONFIG 和外部原文件，所有有效缺失身份阻断连接，重导入修复引用。
已有加密私钥增量保留；删除已过799 JVM／317 Flutter及指定板隔离42.572秒、独立PASS。
隔离阶段正式f26a保持；随后获用户允许，正式0e8e已保留数据安装并启动，待人工体验。

## 2026-10-30 当前：加密私钥与口令保存

用户已选择继续 [加密私钥合同](../../../../../design/ssh-encrypted-key-connect.md)，先扩展真实原生
口令公钥导出，再实现原始加密文件／真实公钥关联、临时或已存口令交付及原子保存忘记，
接现有敏感页面。默认不保存，不要求通用操作解密全部私钥，不开放不完整恢复校验。
界面沿 Material Form、口令遮蔽／禁建议／默认不保存、异步忙态／就地错误／明确取消；
已按 UI/UX Pro Max Flutter 检索核对，不改变既有主题或建立第二设计体系。

2026-10-30 当前：统一锁屏断开/实际一键重连已在用户指定开发板70.244秒通过，同一
源码/隔离包且原后台/重建/通知回归保持；不新增分版本模型或强制手机门槛。
[实测与清理](../../../../../design/verification.md#20261030-ssh-lock-disconnect-board)，正式包未更新。

2026-10-28 当前获批方向：锁屏结束SSH，用户回来点“重新连接”，复用现有受保护连接
入口和全新认证/主机信任上下文。保留普通Home后台、重建与独立服务所有权；不承诺冻结
期间能执行代码。停止手机锁屏保活/Doze和模板归因，不引入Mosh或远端tmux依赖。
重新连接提示只可保留RAM中的公开端点和选择ID/别名，不能保留秘密、旧binding、票据或
Activity闭包；当前配置/密钥失效须提示重选，不静默切换密码或不同目标。下方锁屏保活
描述为历史，不再作为当前验收目标。已实现并过本地293 Flutter/775 JVM及构建lint/v2；
手机ADB离线，新版未安装，[实机待入口](../../../../../design/verification.md#20261028-ssh-lock-disconnect)。

2026-10-26 当前切片：用户选择后台会话与通知 Stop，实施合同见
[后台生命周期](../../../../../design/ssh-background-session.md)。服务拥有原 owner；实际 SUCCESS
后的 shell 与库解锁期限分离，认证/秘密读取保留原准入；不增加重连/跳板/转发。

## 当前直接实施：config / 无口令私钥

用户最新反馈取代继续密码保存设备验收的优先级，以真正的 publickey-only 连接为目标。
当前合同为 [config 与私钥连接](../../../../../design/ssh-key-config-connect.md)，研究依据见
research/private-key-connection-path.md 与 research/config-key-import-connection.md。
先扩展真实 native 公钥导出/effective plan 和原子 metadata，再接宿主导入/validator/connector
与受保护界面。保留此前修改与完整父范围；这是同一正式模型扩展，不另起格式/客户端。

## 2026-10-26 已选择接续：密码保存

用户选择可选保存 SSH 密码，复用本任务直接实施。沿正式 manifest 的 Account/SSH_PASSWORD
记录保存精确端点及账号，稳定 ID/target 由无歧义 tuple 摘要生成，不从 opaque target
反解端点。多个端点各自保存，整个实际 manifest 验证覆盖账号/密码一一绑定、规范身份、
类型与长度；旧生成 CONFIG/KNOWN_HOSTS 和无关 TOTP 保留，其他未支持对象仍拒绝。

连接表单保留默认当次密码，另提供显式保存、使用已存密码及确认后忘记单条/全部密码。
已存密码不回填 Flutter；表单按精确 tuple 查询公开 saved 状态，编辑目标立即撤销旧选择，
异步回执用 revision 隔离。复用密码继续经 selected credential 的真实主机键/KEX 与最终
typed read；使用前复查 Account 与当前 role/selection。保存和 Account 同次原子事务，
请求在排队前捕获 epoch/deadline/cancel/validator；取消和 uncertain 沿用公共写入语义。
显式保存可在实际连接前完成，失败不宣称回滚已明确保存的密文；界面说明“连接时保存”。
新保存完成后才创建 public view/role，不能放宽任意 epoch 变化以继续旧请求。

固定通道合同：defaults 增加 savedPassword(bool)；passwordStatus(requestId,host,port,username)
返回 saved(bool)；passwordConnect 在原字段上增加 useSavedPassword/savePassword(bool)，
使用已存时 password 为空且 savePassword=false。forgetPassword(requestId,host,port,username,all)
返回 forgotten(bool)。不接受任意 entryId/target 或从 Flutter 传入账号绑定。

UI 决策遵循现有主题与 Form，使用可读标签的原生复选控件、忙状态和破坏性确认。
已按 UI/UX Pro Max Flutter 查询核对 Form/Semantics/辅助技术建议；覆盖窄屏、横屏、大字、
后台/迟到及失败重输。设备安装/真实账号不由本轮选择推定授权。

2026-10-08，planning。用户已选择含 Include / ProxyJump 的兼容范围 B，要求基础及主要功能与 OpenSSH 相似；存储管理选择 A，用户主动导入后使用 App 内部私有副本；首版按建议拒绝配置驱动的本地命令执行，保留受管 ProxyJump；允许用户选择长期加密保存密码/私钥口令。生物/系统锁屏凭证验证已选择公共组件，其他内部服务可复用；config 基础 TCP 转发及默认 loopback、显式对外监听连接前确认已确定；用户已确认 config 不得绕过主机指纹核验；本设计因剩余确定范围整理完成，待共同最终审阅。依赖候选未安装或实测。需求权威见 [prd.md](prd.md)，项目入口见 [SSH 终端规划](../../../../../design/ssh-terminal.md)。

## 现有边界及复用

| 边界 | 证据 | 对设计的影响 |
| --- | --- | --- |
| Flutter 终端状态 | `lib/main.dart:48`、`:99`、`:277`、`:331` | xterm 最多 3000 行、串行写入、会话 generation 可复用；SSH 状态应来自可信控制事件。当前依靠输出文字判断退出，不能直接用于远端流。 |
| 终端输入 | `lib/terminal_interaction.dart:9`、`:195`、`:285` | 共用 IME 差量编辑；认证秘密须用独立输入通道。SSH 输入和控制键交远端；不沿用本机历史截获、提示符识别及行回填，不加入远端程序专属操作逻辑。 |
| 本机 PTY | `android/app/src/main/java/im/majo/ctos/MainActivity.java:257`、`android/app/src/main/cpp/pty.c:18` | JNI 当前仅启动本机 Shell。采用 native 客户端需受管 argv 启动和进程退出/停止管理；禁止向 Shell 输入框拼接 ssh 命令。 |
| APK 运行包 | `android/app/src/main/java/im/majo/ctos/PortablePackages.java:29`、`:65`、`:205` | 可增加 APK 内原生工具；不可用下载到数据目录的 Linux/glibc 二进制代替 Android/Bionic 客户端，也不可全局改 HOME。 |
| 生命周期 | `android/app/src/main/java/im/majo/ctos/MainActivity.java:298`、`:320`、`:330` | 当前停止通过 generation 驱动读线程退出并最终关闭 FD，onStop 没有关闭 PTY。SSH 必须显式拥有 socket/子进程、取消认证和幂等关闭；用户已确认后台保留与手动 Stop，SSH 资源由独立前台服务持有。 |

## 客户端候选

| 路线 | 与现有环境的关系 | 代价和待验证项 | 适用范围 |
| --- | --- | --- | --- |
| APK 内置 OpenSSH native 客户端 | 复用 Portable 原生程序分发及 JNI PTY | Android API 28/Bionic、arm64、16 KiB、OpenSSL/其他依赖、许可证、私有路径；客户端配置也可能执行命令，必须先定义产品允许范围。需要可靠认证 UI/askpass 及资源回收。 | 配置兼容优先；用户需要 Include/ProxyJump 等进阶行为时优先评估。 |
| Dart SSH 库，例如 dartssh2 | 与 Flutter/xterm 直接连接，仍完全随 APK 提供 | 需自己实现 config、私有密钥存储/SAF 和主机信任；验证当前 Dart 3.9、密码/密钥/窗口变化及依赖来源。库支持 SSH 不代表具备 OpenSSH config 语义。 | 常用配置子集的优先候选，减少 JNI/Python IPC。 |
| Python + Paramiko | 复用内置 CPython 和 cryptography | 还需 bcrypt/PyNaCl 等依赖的 Android cp313 wheel 兼容研究；配置解析不会自动用于连接。需设计长会话 IPC，不能套用 15 秒工作台任务。 | Python 环境复用优先的候选；不能因已有 cryptography 就宣称可用。 |

根据已确认的 B 方案，技术主方案改为 APK 内置真实 OpenSSH native 客户端，复用 Portable 与 JNI PTY，由 OpenSSH 负责配置求值、认证、连接和跳板语义。Dart/Python 路线仅保留比较记录；若 native 探针不可行，必须回规划说明原因及兼容影响，不能自动降级为自写字段子集。当前只确定研究/设计路线，尚未固定版本、构建或证明 Android 可用。

## 首版 OpenSSH 配置与认证契约

“主要功能相似”按可测试能力收敛；产品明确选择 B 不等于要求所有桌面功能，也不等于授权本轮运行客户端。

| 能力 | 规划范围 | 验证及边界 |
| --- | --- | --- |
| config、Host 规则与生效选项 | 已确认方向，交给 native OpenSSH 求值 | 大小写、注释、引号、首值/累加、通配/否定，与相同版本参考客户端比较；UI 别名枚举只作索引，不能另写一套连接配置求值。 |
| Include | 已确认进入首版 | 多文件、嵌套、通配词法顺序、条件 Include；相对基准沿用用户配置的 SSH 目录语义，不能统一改成当前包含文件目录。用户主动单文件导入，运行使用私有副本，不持续同步；2026-11-02取消目录扫描及路径适配。 |
| ProxyJump | 已确认进入首版 | 单跳/多跳，每跳配置、认证与信任独立；失败/取消回收整条链，禁止直连回退。 |
| 密码、keyboard-interactive、RSA/Ed25519/ECDSA 私钥及加密私钥 | 常用认证交付契约，具体算法/格式组合逐项由 native 探针验证；可选长期保存已确认 | 与所选 OpenSSH/OpenSSL 构建支持一致；密码/口令由宿主凭据库加密保存，不能添加非 OpenSSH 的 config 密码字段。 |
| known_hosts、HostKeyAlias、UserKnownHostsFile、指纹核验及保活 | 主要连接契约；禁止绕过核验已确认 | 原生维护 OpenSSH 格式 known_hosts，ctOS 不平行维护另一套不一致的信任库；桌面绝对路径需导入诊断；坚持 R5 的未知确认/变化拦截，不允许配置绕过。 |
| Match host/user/originalhost/all 等不执行命令的条件 | 主要 config 条件求值契约 | 枚举和实际连接需使用一致条件语义；具体 Match 条件随固定版本写入矩阵。 |
| SSH 输入/控制键、终端输出与窗口尺寸 | 已确认，用户要求远端处理自身操作 | ↑/↓ 送远端，不截获为本地历史；ctOS 负责输入传输、终端渲染与 PTY 尺寸同步，不设远端程序名称的兼容验收。 |
| RemoteCommand、RequestTTY | 主要 config 能力，逐项对照固定版本 | 求值和连接遵循选项语义，不因界面默认交互而静默丢弃；远端程序逻辑仍由远端处理。 |
| 本机 Shell 的通用 ssh CLI | 当前 UI/config 交付不包含通用 CLI | 当前请求以 UI 主机入口为目标；增加 CLI 需另验认证/暴露确认桥、服务所有权及输入边界，不能直接把受管二进制等同已交付 CLI。 |
| Match exec、自定义 ProxyCommand、LocalCommand、KnownHostsCommand 等本地命令 | 已确认首版拒绝，无手动放行开关 | 定位执行型声明并拦截；不得静默忽略后直连。无执行效果的 none/no 不误报；ProxyJump 的宿主拥有客户端链保留。 |
| LocalForward / RemoteForward / DynamicForward 基础 TCP 转发 | 已确认进入首版，默认 loopback；对外监听连接前确认 | LocalForward、固定 TCP 目标的 RemoteForward、SOCKS4/5 DynamicForward；多条声明、IPv4/IPv6、建立失败及 Stop 全链路关闭。与任意本地命令执行分开；ProxyJump 内部转发不受普通转发产品范围影响。 |
| ssh-agent、ControlMaster/Persist、X11、FIDO/PKCS11、GSSAPI、SFTP/scp 界面 | 桌面/外部依赖扩展，当前不交付 | 不因为原生库可能支持就宣称 ctOS 提供完整产品功能；后台进程及外部依赖边界需另行设计。 |

## 需求收敛与技术验证边界

用户已确认输入归远端、无程序兼容清单、后台手动 Stop、基础转发与暴露确认，以及 config 不能绕过主机核验。下列内容把原始“基础、主要功能与 OpenSSH 相似”落实为具体工程契约，桌面扩展不由原生客户端存在而自动成为新增产品入口；整版仍待最终审阅，未实施。

交互定位已由用户确定：SSH 输入和 ↑/↓ 交远端，ctOS 不追加远端程序逻辑；已撤销特定程序/全屏支持深度的范围与兼容验收建议。认证格式和 config 的具体实现由原生探针验证；无法达到交付契约时说明原因并回到规划，不以选定库不支持为由静默删需求。
- 常用认证/配置：密码、keyboard-interactive、RSA/Ed25519/ECDSA OpenSSH/PEM 常用私钥及加密私钥；HostKeyAlias/UserKnownHostsFile、非执行 Match host/user/originalhost/all、RemoteCommand、RequestTTY 进入兼容矩阵。私有路径与缺失引用诊断保留，配置不能引用受管 SSH 数据区之外的文件；无法映射的桌面绝对路径显式报错，导入时由用户匹配，不静默重写。
- 主机信任：沿用 R5，未知主机确认、变化指纹阻止连接；不提供 StrictHostKeyChecking=no/off 等绕过核验的策略，不静默忽略其配置。ask 为默认，yes 不自动登记未知主机，按相同版本规则诊断。accept-new/no/off 或其他能跳过人工核验/变化拦截的有效选项拒绝并定位，根 config/Include/每跳一致执行；不能用宿主参数覆盖配置来假装兼容。常用证书/算法最终以固定客户端构建和测试矩阵为准，不借“相似”承诺全部桌面认证设备。
- 延后：本机 Shell 暴露通用 ssh CLI、ssh-agent/agent 转发、ControlMaster/Persist、X11、FIDO/PKCS11/GSSAPI、SFTP/scp 界面、独立转发管理 UI、多会话及 SSH server。APK 中受管可执行文件仍须 native 策略，界面限制不能作为 CLI 绕过入口。

当前范围用于日常设备连接与已确认跳板/转发；扩展通用桌面 CLI 需另设计所有权、认证桥和外部依赖。远端程序操作不增加 ctOS 专属模式或兼容清单。

## Android 原生客户端适配研究

- 受管启动使用明确 argv 与 APK 原生程序路径，指定 `-F` 私有 config；资源所有权包括 ProxyJump 派生客户端，不能仅停止最外层 PID。
- `ssh -G` 可用作有效配置参考，但会求值 Match；upstream 的 Match exec 调用本地 Shell。主机列表刷新不能直接对未经约束的用户配置运行 `ssh -G` 并当成纯解析。按已批准 R9，在固定版本解析器/执行边界阻止自定义命令，并在列表与连接前对 Include 闭包做无副作用诊断；不能用几条正则完成此边界。该策略覆盖宿主入口、可提供的 ssh CLI 及每跳客户端，不仅依赖 Flutter 按钮检查。
- 用户目录解析与 getpwuid 返回值有关，单纯给子进程设置 HOME 或 `-F` 不足以证明 Include、`~`、`%d`、默认密钥和 known_hosts 都映射正确。建议集中适配该客户端的私有 home/path，保留 Include 与 IdentityFile 各自的上游相对路径语义，不修改进程外全局 HOME、系统 passwd 或其他 App 文件。
- native ProxyJump 会派生客户端并传递 config；需保证派生使用同一 APK 可执行路径、私有目录与每跳认证通道，不依赖系统 PATH 上有 ssh。
- 未选版本与构建配置前不承诺所有算法/条件项；实施探针对同一 OpenSSH 版本做配置和实际协议对照，补全来源/哈希/许可证。

## 公共认证与父子交付

用户最新明确把 Authenticator 主口令/便携库/设备快捷解锁模型应用到 SSH。统一契约见 [App 秘密库与公共认证](../../../../../design/app-authentication.md)；公共底座持有 KDF/加密文件/库会话/设备包装，SSH 只提供类型化身份 adapter 与受管 native 通道，不另建认证 UI/加密库。现有宿主尚无此实现。

先交付 [统一秘密库底座](../10-08-app-authentication/design.md)，独立验证格式/会话/两消费者及平台认证，再交付 [SSH 接入](../../2026-10/10-08-ssh-terminal-client/design.md)；Authenticator 也依赖此底座但不依赖 SSH。父任务只管理源需求/依赖/集成；公共接口默认 App 内部复用，不导出跨 App 服务，不自动改变既有 Root/HFTP 策略。

## 建议模块与数据流

```text
终端会话选择 → SSH 主机列表 → 有效配置快照
                              ↓
                    主机核验 → 认证 → SSH transport + remote PTY
                              ↓
                      共享终端显示/输入/尺寸/输出选择

配置编辑 / SAF 导入 → App 私有 SSH 配置与密钥仓库
主机核验             → App 私有信任记录
```

- `SshConfigRepository`：保存原始文本及 Include 文件集合，枚举主机目录并调用受约束的 OpenSSH 配置求值获取有效选项/诊断。保存需原子替换，连接使用不可变配置快照，避免连接中改 config 改变目标；不能只将根 config 文本冻结而继续读取变化中的 Include。
- `SshProfile`：包含 alias、host、port、user、选定认证及存活参数，不含密码；主机列表与实际连接共用同一解析结果。
- `TerminalSession`：区分 app / root / ssh；控制器提供 start、write、resize、close、output 和 typed state。本地 PTY 与 SSH adapter 各自拥有资源，不共用 Root 采集或 HFTP adapter。
- 控制事件建议含 sessionId、kind、phase、reason、exitCode；输出仍为字节流，禁止从远端文本识别可信状态。旧会话输出、尺寸回调、认证响应和写入均按 sessionId/generation 丢弃。
- `SshTrustStore`：SSH adapter 管理公共加密库中的 known_hosts 逻辑对象及核验 UI，native 使用受管临时视图执行 HostKeyAlias/端口/哈希主机名语义；每跳分别核验，更新回送 host 检查并加密原子保存。记录随统一加密包导出，导入信任需单独预览审阅，变化指纹仍拦截；不另建明文已信任缓存，不随 Portable 升级删除。
- 密码/私钥口令用独立遮挡输入；默认仅当次使用，用户选择保存时交给宿主凭据库。具体技术路线需验证 native 对秘密的回显和保留；禁止通过 argv、环境变量、TerminalCommandHistory 或日志传递认证秘密。
- `SshCredentialAdapter`（原 SshCredentialVault 业务角色）：只处理目标/账号/私钥身份绑定、显式保存/忘记及匹配的 native 请求，存储和解锁委托公共 AppSecrets；不持有独立加密密钥或库。释放秘密前校验当前连接、库代次及 host key 核验，远端输出不能触发任意凭据读取。

## 可选长期保存的统一秘密库接入（用户已改为公共模型）

用户允许主动选择长期加密保存密码及私钥口令；这不是自动保存全部输入，也不包含动态验证码/一次性挑战的长期保存或云同步。每条认证输入默认不勾选保存，成功认证后原子保存；失败输入不覆盖先前有效记录。用户可选择当次输入，长期保存与系统解锁分别管理。

统一存储建议为主口令 KDF + 认证加密便携库，设备 Keystore 仅包装用户主动开启的公共快捷解锁材料；格式/nonce/AAD/参数限额只在公共底座实现。SSH 条目仍带身份绑定，内存和 native 暴露仍需约束，不承诺私钥不可导出或硬件签名。旧设备-only SSH 凭据密文建议已被取代。

| 边界 | 建议契约 |
| --- | --- |
| 密码绑定 | 绑定实际目标、端口及用户名，与 UI 别名分开；目标变更不能只凭同一 alias 继续使用旧密码。每跳独立匹配，在主机核验之后释放。 |
| 私钥口令绑定 | 绑定导入密钥身份，不只绑定可替换路径；替换密钥后重新确认保存关联，不复用旧记录。 |
| 状态与认证 | locked / unlocking / usable / failed；取消解锁不启动或继续秘密认证，不保存未确认输入；旧会话认证响应按 generation 丢弃。 |
| native IPC | 受管认证请求带 session/请求 ID 和固定身份，由可信控制通道传递；不经 argv/环境/stdout，不暴露可任意查询全部凭据的接口。CLI 如进入首版也须复用 host-owned 认证桥，不直接读取密文库或获得加密密钥。 |
| 删除与恢复 | 忘记单条/SSH 全部条目通过公共 namespace 操作，不删除 TOTP 或公共主口令。快捷密钥失效回退公共主口令路径，密文校验失败不覆盖/不明文降级；删除不撤销服务器授权。 |
| 生命周期 | 每次秘密请求检查公共库会话与受限连接上下文，认证结束释放明文，连接存活不延长库会话；有效前台会话跨功能不重复解锁同一库，后台按公共可配置秒数到期锁定，锁屏/手动/进程重启锁定。后台新解锁需前台，取消/旧代次回调被拒绝。 |
| 迁移与硬件 | SSH 已保存密码/私钥口令随统一主口令加密库迁移；config/Include/私钥/关联公钥或证书/信任已确认一并加密打包，导入校验引用/路径/身份并审阅信任。设备 Keystore 不迁移，不假定 StrongBox；无快捷方式仍有主口令路径。 |

最新统一规则为每次连接使用凭据时验证公共库会话并建立本次匹配操作上下文，各跳独立核验身份/主机。库锁定时用主口令或已启用的系统快捷方式解锁；不再强制保留 SSH-only 每连接系统弹窗规则。有效前台会话共享、后台秒数可配置已确认，仍逐次检查资源/身份，不是免验证任意读取。

API 兼容研究：`setUserAuthenticationParameters` 为 API 30+，API 28/29 需使用兼容认证窗口/API，不能仅复制最新示例。Android 10 及以下的 BiometricPrompt 认证器组合存在限制；需对生物识别与系统锁屏凭证采用合适兼容路径。快捷解锁需满足系统密钥认证策略；无安全锁屏/验证不可用时通过主口令解锁或当次远端重输恢复，不启用免验证设备材料。API 兼容分支集中在公共组件，不在各服务重复实现，具体平台行为经最终审阅和实测固定。

证据：[Android Keystore](https://developer.android.com/privacy-and-security/keystore)、[系统认证 UI](https://developer.android.com/identity/sign-in/biometric-auth)、[KeyGenParameterSpec.Builder](https://developer.android.com/reference/android/security/keystore/KeyGenParameterSpec.Builder)。加密格式、绑定与 native 通道是本项目设计建议；本轮未实现密钥生成/加密/认证 UI，也未实测设备支持。

## 配置契约建议

配置权威副本存为公共秘密库的加密文件对象/稳定逻辑 SSH 数据区，独立于版本化 Portable 资源；解锁后编辑/求值/连接使用受管临时内存访问视图，不能将该逻辑区理解为另一份长期明文目录。不读取 Android 系统 `/etc/ssh` 或其他 App 的 config。路径映射由 SSH 功能负责，不修改本机 Shell HOME。

首版示例（仅设计夹具，不是实际设备地址）：

```sshconfig
Host lab-board
    HostName board.example.invalid
    User operator
    Port 22
    IdentityFile ~/.ssh/keys/lab_ed25519
    IdentitiesOnly yes

Host lab-spare
    HostName spare.example.invalid
    User operator
    Port 2222

Host *
    ConnectTimeout 10
    ServerAliveInterval 30
    ServerAliveCountMax 3
```

- 明确 alias 去重、Host 多别名、通配与否定规则、首次取值及多 IdentityFile 的解析夹具；列表只列可枚举的具体别名。缺少 User 时提供补全错误，不把 Android App UID 推断成远端用户。
- 维护客户端私有 home 与 SSH 目录，`~/.ssh/` 引用映射至该目录；IdentityFile 裸相对路径按所选 OpenSSH 版本和受管工作目录解析，不冒充“相对于 config 文件”。导入时提示缺失密钥并让用户匹配；电脑绝对路径不能假装在手机存在。采用已确认的用户主动导入和私有副本模式；本地命令执行按 R9 拒绝，越界路径及其他兼容项继续收敛。
- 未支持的有效配置明确报错并阻止受影响条目连接；不静默忽略 ProxyJump、ProxyCommand、Match、端口转发、RemoteCommand 或信任选项而直连/执行。解析配置本身不得执行命令。
- Include 已进入首版：需明确 SAF 授权目录/导入依赖文件、相对基准、词法展开顺序、最大文件数/深度/大小及循环拒绝；不能只选单个 config 后宣称引用文件可读。官方相对 Include 基准为用户 SSH 配置目录，而非根 config 位置或上一层 Include 文件所在目录。
- ProxyJump 已进入首版：支持单跳/多跳、每跳独立配置/认证/信任、取消及全链路关闭，失败不能退回直连。config 基础 TCP 转发已批准，默认 loopback、显式对外监听连接前确认；独立转发管理界面不随之进入首版。

### 配置目录管理决定（已选择 A）

用户选择主动 SAF 导入、不持续读取外部目录；2026-10-09 进一步要求这些内容一并加密保护/备份，因此 A 现为受管加密副本与逻辑目录，保留解锁后 config 编辑。下表 B 仍未采用，不能沿用此前明文目录实现。

| 模式 | 用户行为 | 技术与数据影响 |
| --- | --- | --- |
| A：App 私有 SSH 目录（已选） | 在 App 编辑／粘贴 config，或分别选择 config / Include 文件 / 私钥导入；修改外部文件后手动重新导入 | 主动导入并保留受管逻辑目录，持久副本进入统一加密包；native 内存/FD 访问视图和引用兼容须探针验证。导入有界、冲突/信任先确认，卸载移除 App 副本，外部源不变。 |
| B：持续读取授权外部目录（未采用） | 用户在外部工具编辑，连接前重新读取授权目录 | SAF URI 不是普通 POSIX 路径，仍需有界私有快照供 native 使用；同步/授权失效等工作不进入本任务。 |

导入契约：用户选择 SSH 专用源目录或明确文件，列出拟导入对象与冲突；Include/密钥引用按保持的目录结构验证，缺失对象提示补充。先在有界内存或密文 staging 中验证并通过公共库事务提交，取消/失败保留旧配置/对象关系，不创建长期明文 staging。外部源不修改、不删除；连接不依赖导入后的 URI 可用性，不保留用于持续同步的授权。已导入 known_hosts 不因配置更新自动成为可信记录；导入清单把信任记录单列，用户明确审阅并接受后再有界合并，冲突不自动覆盖。没有显式接受的候选记录不参与连接核验；首次连接仍按 R5。

已有 ToolFiles 是私有副本导入，HFTP 支持目录授权；它们提供可复用的文件/权限处理模式，不能直接宣称 native ssh 能打开 SAF URI。Manifest 当前 `allowBackup=false`；这不替代 SSH 密钥的导入、清理及秘密保存产品决定。

## A / B 风险边界比较（2026-10-08）

用户要求比较安全性后已选择目录模式 A。以下保留威胁分析与所选方案的边界；它们属于规划，不是已实现或实测的安全能力。

在正常 Android 沙箱、相同认证保护的前提下，建议 A：App 内部私有 SSH 目录，外部目录仅供显式导入。A 减少外部编辑器/文件提供方参与运行配置及秘密存储，更易固定审阅过的连接配置。B 的风险取决于外部 provider、其他获授权应用及同步策略，不能把 SAF 授权描述为“任何应用都能访问”，也不能视为排他锁或内容可信证明。

| 风险 | A：内部私有副本 | B：持续读取外部目录 | 建议的产品边界 |
| --- | --- | --- | --- |
| 第三方读取/修改 | 正常情况下其他 UID 的应用无法直接访问内部文件；主动分享/导出另算 | provider、其他获访问权限的应用或云同步链路可能读取/修改；不是仅由 ctOS 控制 | 私钥、known_hosts 保持内部私有；不共享 SSH 数据目录给 FileProvider/HFTP，不申请全文件权限。 |
| 配置被替换 | 导入/内置编辑是显式变化；仍需验证内容 | 每次连接可能取得变化后的目标、跳板、引用和信任设置；跨文件读取可能得到混合版本 | 审阅后冻结整个 Include 闭包，连接使用同一快照；外部变更不能静默进入已确认连接。 |
| 私钥副本与泄露 | 受管副本加密，但外部原件不会因此消失；运行时已解密私钥仍暴露于进程/同 UID 攻击面 | 外部原件及私有快照均可能存在，泄露面增加；provider 是否加密不能由 SAF 推断 | 优先有口令的私钥；用户可选择通过宿主凭据库长期加密保存口令，解锁已选择公共生物/系统锁屏凭证验证。拒绝把密码放 config；不自动删除外部源，秘密只经用户主动的完整加密备份导出。 |
| 执行型配置 | 复制到私有目录不改变命令的危险性 | 外部修改更容易把新执行行为带入连接/预览 | 用户已选择首版拒绝 Match exec、自定义 ProxyCommand、LocalCommand、KnownHostsCommand 等本地执行功能，报出位置/原因，不提供放行开关。ProxyJump 的受管客户端链保留。 |
| 信任被替换/绕过 | 私有 known_hosts 更易保护，但恶意导入仍可修改信任 | 外部 known_hosts 或 config 可被修改，弱化校验或指定另一份信任文件 | 信任记录与配置导入分开；不自动信任导入的 host keys，不静默覆盖既有信任；拒绝安全默认下的关闭核验选项并解释兼容差异。首次接受须支持用户经其他可信渠道比对指纹。 |
| 路径与 Include 越界 | 同 UID 能读其他 ctOS 文件，目录名字和 chmod 不是额外沙箱 | tree 授权限制 URI 读取范围，但导入后的绝对/父目录引用仍需约束 | 应用索引、导入及客户端求值分别校验实际路径/引用闭包、软链、大小/数量/深度；仅允许受管 SSH 范围，范围外显式错误，不能静默改路径；与主动导入后使用私有副本的决定一致。 |
| 卸载、迁移、清理 | 清数据/卸载会丢失私有配置、密钥副本和信任 | 外部原件通常保留，但授权/同步/设备迁移仍可失效 | 完整受管 SSH 文件加密备份已确认，目标路径/引用/信任需验证；删除手机副本不等于撤销服务器授权。密钥泄露需要在服务器撤销对应公钥。 |
| 网络/会话副作用 | 存储私有不限制转发监听、agent 转发或本地进程 | 同样，且外部修改可引入这些选项 | 当前不交付 agent 转发，config 基础 TCP 转发已批准；默认 loopback、显式对外监听连接前确认已确定，进程数及全链路停止需显式契约。 |

### 两种存储都不能提供的隔离

- **同 App UID 的任意代码**：现有应用 Shell 由 APK fork/exec，未降权（`android/app/src/main/cpp/pty.c:51`）；终端 Python 和 native 执行型配置也可使用 App 权限。内部私有目录隔离其他 App，不隔离这些代码；明文文件及解锁后可读秘密不能靠再建一个子目录或 0600 权限保护。运行不可信本地脚本和保护同 UID 明文私钥不能同时宣称互不影响。
- **Root、系统或 ctOS 自身被攻破**：普通私有文件不构成独立硬件边界。即便使用 Keystore 包装加密私钥文件，客户端解密/使用时仍需面对进程内秘密和调用权限风险。真正用不可导出硬件 SSH 密钥签名需 OpenSSH 签名代理/适配，不能因存储在私有目录或“加密保存”就声称已经实现。
- **首次信任错误**：显示指纹并接受仅建立后续一致性，不能自动证明第一次连接的就是期望设备。每跳和最终目标都需核验；跳板转发不能替代目标服务器 host key 校验。网络加密不补救用户接受了错误服务器。
- **远端账号权限与已经执行的命令**：SSH 连接是用户主动远端操作，远端账号权限决定影响；本地 App 非 Root 不代表远端非 Root。断开、关闭转发或清理手机密钥不撤销已经完成的远端操作。

### 建议的安全默认与兼容取舍

已确定 A + 用户主动导入、首版拒绝配置驱动的本地命令执行、用户可选长期加密保存密码/私钥口令，保留 Include / 受管 ProxyJump。公共认证及生物/锁屏凭证验证已确定；config 基础 TCP 转发已确定；显式对外监听连接前确认已确定；主机核验禁止 config 绕过已确定；主要配置/认证按原生契约验证，受管路径和桌面扩展范围明确告知与 OpenSSH 的差异。兼容目标不应通过隐藏禁用、字段丢弃或“私有目录所以可信”实现。本地执行范围及长期保存选择不扩大为其他安全默认或实施授权。

执行型声明诊断覆盖根文件、所有 Include 文件及每跳配置，显示文件/行号、字段和修复动作。若无法证明一个条目不受禁止执行行为影响，则阻止其连接；若无法准确限定受影响条目，阻止该配置集合并说明原因。不能执行命令来判断它是否安全，也不能先解析运行一次再显示错误。原生策略应区分用户自定义 ProxyCommand 和宿主拥有的 ProxyJump 派生，避免误杀已批准的多跳功能；具体版本适配在探针中验证。

现有 `android:allowBackup=false`（`AndroidManifest.xml:14`）及 `data_extraction_rules.xml` 排除规则只是已核实配置，不是对每个 ROM、手动导出、云端原件或运行中秘密的实测保证。新增 SSH 数据需按所选系统/设备验证迁移和清理行为；无设备操作授权时不执行验证。

### 安全证据来源

- [Android 内部私有存储](https://developer.android.com/training/data-storage/app-specific) 与 [应用沙箱](https://source.android.com/docs/security/app-sandbox)：提供其他 App UID 的隔离；同 UID 终端风险是结合 ctOS fork/exec 源码的推断。
- [SAF 目录和持久 URI 授权](https://developer.android.com/training/data-storage/shared/documents-files)：用户选择目录限定 ctOS 获得的访问范围；授权本身不验证内容，也不承诺其他编辑器或 provider 不能修改源。
- [OpenSSH 配置手册](https://man.openbsd.org/ssh_config)：执行型命令、信任/转发选项的语义；禁用建议属于产品范围选择，不能视为原生 OpenSSH 已经默认限制全部执行功能。
- [Android Keystore](https://developer.android.com/privacy-and-security/keystore)：不可导出 Keystore 密钥与加密文件的区别，应用被攻破仍可能滥用密钥；本任务尚无硬件 SSH 签名适配。

## 交互与状态建议

在已有“应用 Shell”“Root PTY”后增加“SSH”入口，进入具体主机列表；配置动作放主机列表中，列表项点击即连接。空列表提供配置编辑/导入，解析错误显示位置和恢复入口。会话标题显示别名及 user@host:port，连接等待可取消，失败可重试/编辑。

连接状态：idle → connecting → awaiting_host_trust → authenticating → connected → closing → closed；任意中间状态可 cancelled/failed。拒绝指纹与取消输入均关闭正在连接的资源；网络故障不会自动重连或自动重放命令。

认证 UI 与远端终端输入分离。沿用 TerminalView、底部单一输入、五个快捷键、折叠及输出快照；SSH 中 ↑/↓ 和其他控制键按终端键编码发送远端，ctOS 不提供本地/远端历史切换，不调用本机 TerminalCommandHistory 替换输入。输入适配只处理字符/IME 编辑及控制序列的传输，不从远端提示符推断命令行、回填底部输入或追加远端程序操作；远端输出交终端渲染器解析，窗口变化同步 remote PTY。Start/Stop 与已有两个终端一致，不新增全屏/程序模式。检查限于字符与控制键送达、输出渲染、尺寸事件和会话隔离，不建立指定远端程序的兼容验收。

UUPM 本地查询已完成（design-system + Flutter stack）：取用清晰等待/错误恢复、长列表按需构建和触控可访问性；继续使用 `lib/ui/ctos_theme.dart` 及现有 Card/阅读宽度。查询给出的网页 Hero、字体下载、配色覆盖等不适用于现有 App，不形成第二套设计系统；界面稿为待审建议。

## 工程界限及实施首个技术关卡

工程初值用于使资源有界，不覆盖用户 config 的上游选项语义：单活动终端；2026-10-10 与公共 v1 库统一，受管导入/Include/密钥/信任闭包最多 128 文件、引用深度 8、单文件 1 MiB、文件总量 8 MiB（完整 manifest 明文最多 12 MiB）。旧候选 256/16/32 MiB 不再适用，不能接受无法由共同库保存/恢复的闭包。跳板最多 8 跳，普通转发最多 32 条；服务输出环形缓存最多 4 MiB，UI 沿用 3000 行滚动历史。超过上限给出可定位诊断，导入保持旧数据，不截掉配置字段继续连接。输出裁剪明确显示历史截断，不能影响当前可信状态。实施中的内存/流量证据若要求调整初值，记录变动，不取消有界性或改变已确认安全规则。

连接/保活使用有效 config 的 ConnectTimeout、ServerAliveInterval、ServerAliveCountMax 与选定 OpenSSH 默认；上方示例的 10/30/3 是用户可编辑的配置夹具，不是宿主隐式覆盖。Stop/取消始终可用。认证并发只允许一个系统请求，新独立请求返回 BUSY，重复 requestId 去重并只完成一次；不无限排队。系统 AuthContext 在成功后最长 120 秒且限当前设备包装/系统认证流程，完成/失败/取消即失效；公共库会话期限按前台共享/后台用户可配置秒数及锁屏/手动即锁规则，不把系统期限当作库会话或连接生存期；等待用户系统认证最多 120 秒。系统 UI 导致的生命周期切换与普通后台分别处理，OS 密钥认证窗口不能被 App 上下文延长。多跳/系统 API 探针验证这些工程期限，无法在有限期限中满足已批准行为时回规划。

在产品代码开始大规模接入前，以临时测试密钥和隔离测试端点证明：真实 OpenSSH 在 Android/Bionic 打包运行；private home/Include 语义、受控每跳子进程和 secrets/control IPC 可实现；native 求值/执行边界拒绝本地命令和绕过信任策略；APK 无需安装其他 App。先固定版本、来源哈希、构建依赖及许可证，不能把浏览 master 的研究当依赖锁定。本轮没有运行该探针；后续只有完整规划获实施批准才能执行。

## 已确认基础 TCP 转发与监听确认

用户同意首版包含 config 中的 LocalForward、RemoteForward、DynamicForward。它们随既有 SSH 会话建立与结束，不新增独立转发常驻服务或管理界面；后台保留与手动 Stop 沿用 R8。

- 使用 native OpenSSH 的 TCP 转发求值与数据通道，不另写一套代理；首版含本地端口到远端可达 TCP 目标、远端监听到客户端可达固定 TCP 目标，以及客户端 SOCKS4/5 动态代理。支持多条/重复声明与 IPv4/IPv6；Unix-domain socket、远端动态 SOCKS、TUN/TAP 及运行中 escape 命令修改转发为进一步能力，不能因字段同名静默执行。
- 配置/主机列表求值和导入不建立监听、不做转发探测；通过目标/每跳 host key 和远端认证后，当前会话才建立转发。连接预览展示转发方向、申请监听地址/端口及固定目的地，SOCKS 显示为动态目标。实际状态需区别请求、成功/失败、服务器决定的远端监听和目的端连接结果，不能仅凭远端输出判定。
- 默认监听遵循 OpenSSH 的 loopback 行为；显式 bind address 和客户端 GatewayPorts 可以改变本地暴露面，远端监听还受服务器 GatewayPorts/权限决定。不能把本地客户端字段当成对服务器实际监听的保证。用户已选择默认仅本机，显式非 loopback/通配监听连接前展示暴露范围并额外确认，不设置永久记住开关。Gate 位于启动/监听之前，批准结果绑定 sessionId、有效配置快照与所确认的监听集合；变化后只能在新确认下建立新连接。拒绝/取消结束本次连接，不静默删字段或降为 loopback。监听地址不能证明属于 loopback 时按对外暴露处理；覆盖 IPv4/IPv6、空地址、通配、指定接口及 GatewayPorts 引出的变化。远端默认请求 loopback，但 sshd 的策略可能扩大范围，客户端不能仅从转发请求成功证明服务器实际仅监听本机；无法证实时需说明为请求范围/服务器决定并走暴露确认，不能显示“已保证仅本机”。
- 遵循 ExitOnForwardFailure：yes 时请求的转发无法建立则结束本次 SSH；no 时 SSH 可继续，但展示具体转发失败。转发已建立后目的端不可达与建立监听失败分别呈现，不扩大该选项为“任意目标连接失败都退出”。远端端口 0 等实际分配值若进入固定版本支持范围，需从可信客户端事件获取，不猜测端口。
- 转发与 SSH 服务共用 sessionId/所有权；页面重建或返回不重复监听。Stop、换用、取消或连接结束关闭本地监听、已有转发通道及当前连接请求的远端转发；不影响其他应用/其他 SSH 连接。多跳同样关闭全链路，不通过 Root 修改端口权限、VPN、路由或防火墙。
- 数据面测试验证 LocalForward、固定目标 RemoteForward 和 SOCKS4/5 的双向字节传输，多条转发、IPv4/IPv6、端口冲突/服务器拒绝、ExitOnForwardFailure yes/no、目的地不可达、后台持续及 Stop 后不可再访问。非 loopback/通配监听增加展示、接受/拒绝/取消、配置变更、旧 session 确认复用、实际监听地址及 Stop 的隔离网络夹具，不读取个人 SSH 配置或创建实际局域网暴露。

依据：[OpenSSH ssh_config](https://man.openbsd.org/ssh_config) 的转发、客户端 GatewayPorts 和 ExitOnForwardFailure，以及 [sshd_config](https://man.openbsd.org/sshd_config) 的服务器 GatewayPorts 定义（yes 可强制通配监听）；范围、状态 UI 及安全确认策略为 ctOS 产品设计，尚未实现或验证。

## 已确认会话生命周期与服务设计

用户选择“保留连接”，并要求“和其他两个 terminal 一样，手动 stop；保持心智模型统一”。沿用现有单活动终端，Stop 和“换用”都是显式结束当前会话；普通导航、切后台、系统认证 UI 切换及 Activity 重建不主动关闭 SSH。会话退出仍包括远端 exit、网络故障和系统终止，不把“手动 Stop”承诺为永不掉线。新连接必须在旧会话结束后发起，不静默替换；公共库锁定不主动断开已经完成远端认证的 SSH。

- 独立、非导出的 SSH 前台服务拥有客户端/跳板子进程、PTY、读写线程、会话状态及有界输出。Activity/Flutter 只订阅并发送带 sessionId 的输入与 Stop；重建后重新附着，去重回放输出，不重复启动客户端。切后台后继续读取输出，不依赖 Flutter 页面仍存在；缓冲达到上限时裁剪滚动历史并记录截断，不因无限输出耗尽内存。
- 从前台用户连接动作启动服务并及时建立通知；通知显示会话及返回/Stop，Stop 绑定当前 sessionId，旧通知不能误停新会话。Android 13+ 通知权限拒绝时按平台实际可见性说明并保留页面 Stop；不得宣称用户仍能从通知栏操作。启动失败清理资源并显示原因。
- 规划采用 Android 14+ `specialUse` 类型，声明 `FOREGROUND_SERVICE_SPECIAL_USE` 及描述交互 SSH 持续会话的 subtype；这是依据官方类型定义作出的设计判断，实施需在目标版本验证。Android 9–13 走相应兼容前台服务路径。不能直接借 HFTP 的 `dataSync` 类型；Android 15+ 对 dataSync 后台运行有时限，不适合作为持续交互连接的默认设计。不为满足 connectedDevice 的前置条件额外申请与业务无关的网络修改权限。
- Stop/取消/失败精确关闭整个跳板进程树、FD/socket 和秘密通道，待回收完成才释放活动会话；终止前台状态和通知。服务使用不自动恢复连接的启动策略，无开机连接或网络恢复后命令重放；Android 系统停止/强制停止遵循系统行为，不能依赖必有销毁回调。
- 已完成远端认证的连接不因本地认证上下文过期而主动断开；本次用途/目标绑定上下文在认证结束后失效，明文尽快释放。后台不会自动拉起新生物认证，重连及需要新凭据的操作须回到前台。
- 验证普通后台、返回、旋转/Activity 重建、通知 Stop、页面 Stop/换用、多跳取消、断网、系统停止、通知拒绝及锁屏/Doze。前台服务不承诺绕过 Doze 或 OEM 电源限制，首版不自动增加 Root、长持 wake lock 或电源豁免；把受限时的断开/恢复结果如实记录。现有 App/Root UI 的手动操作沿用，旧原生 PTY 的生存期不随本任务暗中扩大。

依据：[前台服务类型](https://developer.android.com/develop/background-work/services/fgs/service-types)、[服务启动](https://developer.android.com/develop/background-work/services/fgs/launch)、[后台启动限制](https://developer.android.com/develop/background-work/services/fgs/restrictions-bg-start)、[dataSync 时限](https://developer.android.com/develop/background-work/services/fgs/timeout)、[Doze 限制](https://developer.android.com/training/monitoring-device-state/doze-standby)。本轮仅研究及规划，未验证设备后台存活。

## 风险、兼容及回退

- SSH 走 App 网络权限，遵守当前 VPN/网络环境，不复用 HFTP Root 中继，不自动修改系统网络。
- SSH 必须避免已有输入中的本机提示符识别、行回填和本地历史截获；以输入字节/控制键、输出渲染与尺寸同步检查传输职责，不按指定远端程序承诺或验收兼容程度。
- 后台及设备休眠不能沿用 HFTP 存活结论；本机 PTY 文档与代码差异记录为现状，本 task 不顺带扩大旧终端的生命周期行为。
- native / Python 候选涉及 ABI、来源、加密依赖及许可证；Dart 候选涉及 SDK 下限和主机信任默认行为，均须实现前做可复现探针。
- 失败可回到主机列表且保留配置；停止只负责本地资源，不承诺终止所有远端进程。实现回退关闭 SSH 入口并恢复原依赖/adapter；不删除用户配置、密钥或信任记录。
- Android 11 与手机的连接、IME、尺寸和生命周期结论分别记录。任何真实连接/安装都须任务内独立授权。

## 外部研究（2026-10-08）

- [OpenSSH 配置手册](https://man.openbsd.org/ssh_config)：定义 Host 模式、首个获得值优先、IdentityFile 累加及 Include/ProxyJump 等语义。其完整行为比字段读取广得多；本规划需声明兼容范围。
- [dartssh2 发布文档](https://pub.dev/packages/dartssh2)：提供远端 Shell/PTY、认证及主机验证回调；缺少 onVerifyHostKey 会接受主机密钥，ctOS 必须实现自己的信任判断。发布页当日为 4.1.0，仅候选，未安装，未锁定；[维护源码](https://github.com/vicajilau/dartssh2)。
- [Paramiko 配置文档](https://docs.paramiko.org/en/stable/api/config.html)：SSHConfig 提供查找结果，调用方仍需显式应用连接配置，不能等同 OpenSSH 客户端；[安装文档](https://www.paramiko.org/installing.html) 列出 cryptography、bcrypt、PyNaCl 依赖。
- [Termux OpenSSH 构建定义](https://github.com/termux/termux-packages/blob/master/packages/openssh/build.sh)：作为 Android 构建工作量的研究入口；不是可直接复制到 ctOS 的运行环境，也不要求安装 Termux。
- [OpenSSH ssh 手册](https://man.openbsd.org/ssh)：`-F` 指定用户配置且不读系统配置；`-G` 求值 Host/Match；`-J` 支持多跳。用于配置对照计划，尚未运行这些命令。
- [upstream readconf.c](https://github.com/openssh/openssh-portable/blob/master/readconf.c) 与 [ssh.c](https://github.com/openssh/openssh-portable/blob/master/ssh.c)：本轮查阅 Match exec、passwd home 及 ProxyJump 派生逻辑。上述 Android 路径和只读求值适配建议是据源码作出的推断，尚未在 ctOS 上验证；master 仅作研究来源，不是选定依赖版本。

只查阅文档及源码，未运行外部示例、未下载二进制、未做 APK、协议或设备验证。
## 2026-11-16 接续：RequestTTY no

实施前，R6 的 `RequestTTY no` 在配置计划及运行路径被拒绝；本增量以固定 OpenSSH
解析器的首个生效值为准，传递既有计划字段，不改 wire 版本。`no`/`false` 跳过
PTY 请求，`auto`/`yes`/`force` 及手动连接保留现有 PTY；对重复配置快照冻结
完整取值，变化时拒绝。其他未消费选项仍拒绝，独立 KBI 入口保留。

认证完整成功后、会话提升前，将无 PTY 策略绑定原 native 会话一次；channel open
确认后直接请求 shell，仍须收到 shell 成功才开放输入与提前输出。拒绝、提前关闭和
取消沿用既有清理；无 PTY 时尺寸变化成功消费但不发送 window-change。远端可能不
回显、无提示符或不按终端处理控制字节，不能声称具有 PTY 语义。

验证包括真实配置解析及优先级、计划解码/快照冻结、认证及会话生命周期、加密合成
peer 的请求顺序/输入输出/提前输出/拒绝/关闭/尺寸，以及现有 PTY 回归；编译与实际
运行分别记录。设备、APK 安装和真实服务器不作为本增量的隐含授权或实测结果。
