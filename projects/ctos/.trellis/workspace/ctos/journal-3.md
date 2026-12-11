# Journal - ctos (Part 3)

> Continuation from `journal-2.md` (archived at ~2000 lines)
> Started: 2026-12-10

---



## Session 107: SSH 综合验收：lint 基线与设备验收计划
<!-- trellis-session: v=2 fp=2b559bb8b21f65b6 -->

**Date**: 2026-12-10
**Task**: SSH 综合验收：lint 基线与设备验收计划
**Branch**: `antitrust`

### Summary

记录 Android lint 0 errors／3 warnings；起草设备／服务器验收计划，明确所需当次授权。

### Main Changes

- verification 的当前快照基线加入 lintRelease；最终验收 implement 链接设备／服务器验收计划。
- 计划覆盖 DEV D1–D9、SRV S1–S2、MIX M1、人工 H1，以及授权清单、执行顺序与退出条件。

### Git Commits

| Hash | Message |
|------|---------|
| `d4199ca` | docs(ctos): record lint baseline and draft the device acceptance plan |

### Testing

- [OK] OK ./hako bash -lc 'cd android && ./gradlew :app:lintRelease --offline --console=plain' 退出 0；0 errors、3 warnings。

### Status

[OK] **Completed**

### Next Steps

- 设备、服务器与混合库场景等待用户当次授权；未授权部分保持未验。


## Session 108: SSH ProxyJump：目标 hop KBI guarded 准入
<!-- trellis-session: v=2 fp=a70931ca670c5c55 -->

**Date**: 2026-12-10
**Task**: SSH ProxyJump：目标 hop KBI guarded 准入
**Branch**: `antitrust`

### Summary

实现 child hop KBI 的 guarded wire-effect 准入，真实夹具与 native／JVM 回归通过。

### Main Changes

- native：enter_jump_effect 允许 KBI；KBI 请求／应答在效果持有期间发包；新增 guarded begin／respond。
- JNI／Java：guarded binding 与分派；begin／respond 捕获跳板代次；键盘阶段存活检查改用 child 元数据 guard。
- 夹具：目标 sshd 合成账号启用 KBI，新增 jump-password-target-kbi；同步 verification、spec、changelog、README、父 PRD、主线和子任务文档。

### Git Commits

| Hash | Message |
|------|---------|
| `a13884e` | feat(ctos): admit jump KBI under the child wire effect |
| `51f3e86` | docs(ctos): record guarded child KBI evidence |

### Testing

- [OK] OK host-product-jump-test.sh --output /tmp/ctos-product-jump-targetkbi-official-20261210i --expect-jump-open 退出 0；jump-password-target-kbi cleanup=pass，FIXTURE checks=pass、PRODUCT_HOST_INPUTS unchanged=pass。
- [OK] OK native client：10,198,805 checks，admission／descriptor／view／close／open_failure_ownership=pass。
- [OK] OK :app:testReleaseUnitTest 74 套／1232 项，0 失败／错误／跳过。

### Status

[OK] **Completed**

### Next Steps

- child hop 的多轮／PARTIAL／取消、私钥、真实 UI、设备与真实账号仍开放。


## Session 109: SSH ProxyJump：目标 hop KBI 多轮／PARTIAL／取消
<!-- trellis-session: v=2 fp=d057cbca203ff076 -->

**Date**: 2026-12-10
**Task**: SSH ProxyJump：目标 hop KBI 多轮／PARTIAL／取消
**Branch**: `antitrust`

### Summary

扩展 guarded child KBI 的真实夹具矩阵；只改测试夹具，整轮官方夹具通过。

### Main Changes

- SshProductDockerTest.java 新增 jump-password-target-kbi-multi／-partial／-cancel：专用过期密码账号、受限 AuthenticationMethods、提示处取消。
- openssh-jump-fixture.sh 加入三账号、Match 配置与用例断言；同步 verification、changelog、README、mainline、父 PRD 与子任务 implement。

### Git Commits

| Hash | Message |
|------|---------|
| `a06a2bc` | test(ctos): cover multi-round, PARTIAL and cancel target KBI |
| `150588f` | docs(ctos): record the expanded target KBI matrix |

### Testing

- [OK] OK host-product-jump-test.sh --output /tmp/ctos-product-jump-targetkbi-cases-20261210j --expect-jump-open 退出 0；四个目标 KBI 模式均 cleanup=pass，FIXTURE checks=pass、PRODUCT_HOST_INPUTS unchanged=pass。

### Status

[OK] **Completed**

### Next Steps

- child hop 私钥凭据与真实 UI、设备／真实账号仍开放；continue／discovered 路径当前不可达。


## Session 110: SSH ProxyJump：child 私钥效果准入探测
<!-- trellis-session: v=2 fp=02a1bfd1e548549d -->

**Date**: 2026-12-10
**Task**: SSH ProxyJump：child 私钥效果准入探测
**Branch**: `antitrust`

### Summary

探测目标 hop 私钥凭据，确认同一入口被拒并记录所需的额外改动；未保留产品改动。

### Main Changes

- 研究文档新增私钥探测节：effect_callback_frame 仍要求 PASSWORD，私钥发包缺少 guarded 获取。
- verification 更新未覆盖项；代理测试改动已回退。

### Git Commits

| Hash | Message |
|------|---------|
| `367b7f7` | docs(ctos): record the child private-key effect limit |

### Testing

- [OK] FAIL 精简真实夹具（同一产品类／native）：SSH_SESSION_SERVICE at beginUserauthService；探测模式未保留。

### Status

[OK] **Completed**

### Next Steps

- 若继续：放宽两处选择检查、增加 guarded 私钥发包与 native／JNI／Java 分派，并补私钥材料交付测试。


## Session 111: SSH ProxyJump：目标 hop 私钥 guarded 准入
<!-- trellis-session: v=2 fp=dade1caebb015803 -->

**Date**: 2026-12-10
**Task**: SSH ProxyJump：目标 hop 私钥 guarded 准入
**Branch**: `antitrust`

### Summary

实现 child hop 私钥的 guarded wire-effect 准入并通过真实夹具、native 与 JVM 回归。

### Main Changes

- native：准入与私钥字节交付 frame 接受 PRIVATE_KEY；最终发包在效果持有期间完成；新增 guarded begin。
- JNI／Java：guarded binding 与分派；adapter 对受保护 child 的选定私钥调用使用 requireProtectedEffect。
- 夹具：目标 sshd 已保存私钥用例 jump-password-target-key；同步 verification、spec、changelog、README、父 PRD、主线与子任务文档。

### Git Commits

| Hash | Message |
|------|---------|
| `c959519` | feat(ctos): admit jump private keys under the child wire effect |
| `fc67149` | docs(ctos): record guarded child private-key evidence |

### Testing

- [OK] OK host-product-jump-test.sh --output /tmp/ctos-product-jump-targetkey-official-20261210m --expect-jump-open 退出 0；cleanup=pass，FIXTURE checks=pass、PRODUCT_HOST_INPUTS unchanged=pass。
- [OK] OK native client：10,192,698 checks，admission／descriptor／view／close／open_failure_ownership=pass。
- [OK] OK :app:testReleaseUnitTest 74 套／1232 项，0 失败／错误／跳过。

### Status

[OK] **Completed**

### Next Steps

- 带口令／加密私钥在 child hop、continuePrivateKeyAuth child 路径、真实 UI、设备与真实账号仍开放。


## Session 112: SSH ProxyJump：child hop 加密私钥（显式口令）
<!-- trellis-session: v=2 fp=b02d75aa84313bd5 -->

**Date**: 2026-12-10
**Task**: SSH ProxyJump：child hop 加密私钥（显式口令）
**Branch**: `antitrust`

### Summary

验证 child hop 的口令加密私钥可经显式计划口令完成认证；记录交互式提示在跳板循环不可达。

### Main Changes

- 夹具新增口令加密的目标客户端密钥与授权；SshProductDockerTest 新增 jump-password-target-encrypted-key。
- 同步 verification、changelog、README、ssh-proxyjump、父 PRD、主线与子任务文档；只改测试夹具。

### Git Commits

| Hash | Message |
|------|---------|
| `83396d5` | test(ctos): cover an encrypted target key through a jump |
| `cedf3ca` | docs(ctos): record the encrypted target-key path and prompt limit |

### Testing

- [OK] OK host-product-jump-test.sh --output /tmp/ctos-product-jump-targetenckey-official-20261210n --expect-jump-open 退出 0；PRODUCT_DOCKER 目标加密私钥 cleanup=pass，FIXTURE checks=pass、PRODUCT_HOST_INPUTS unchanged=pass。

### Status

[OK] **Completed**

### Next Steps

- 交互式私钥口令提示需要把 KEY_PASSPHRASE 邮箱接入跳板循环（功能设计）；设备与真实账号仍待授权。


## Session 113: SSH ProxyJump：child hop 私钥口令提示
<!-- trellis-session: v=2 fp=4fed725c8464a115 -->

**Date**: 2026-12-10
**Task**: SSH ProxyJump：child hop 私钥口令提示
**Branch**: `antitrust`

### Summary

把 KEY_PASSPHRASE 邮箱接入跳板循环并验证；JVM 通过，native 未改。

### Main Changes

- 连接器：加密跳板私钥无口令时 deferred；首因素前提示、注入、结束提示；提示中的保存拒绝并说明原因。
- 会话／adapter：child 提示元数据 guard、跳板精确选择检查；测试新增 jump-password-target-key-prompt 与夹具用例。
- 同步 verification、changelog、README、ssh-proxyjump、父 PRD、主线和子任务文档。

### Git Commits

| Hash | Message |
|------|---------|
| `406c1dc` | feat(ctos): prompt for a child jump key phrase |
| `4b540e1` | docs(ctos): record the child jump key phrase prompt |

### Testing

- [OK] OK host-product-jump-test.sh --output /tmp/ctos-product-jump-targetkeyprompt-official-20261210p --expect-jump-open 退出 0；目标口令提示 cleanup=pass，FIXTURE checks=pass、PRODUCT_HOST_INPUTS unchanged=pass。
- [OK] OK :app:testReleaseUnitTest 74 套／1232 项，0 失败／错误／跳过；native 源码未变，既有 10,192,698 checks 证据适用。

### Status

[OK] **Completed**

### Next Steps

- 提示中的保存、设备与真实账号、真实 UI 仍开放；continuePrivateKeyAuth 属方法续接，不在单凭据跳板路径。


## Session 114: SSH 配置：OpenSSH 参考客户端对照
<!-- trellis-session: v=2 fp=97cd2ae3866f63b3 -->

**Date**: 2026-12-10
**Task**: SSH 配置：OpenSSH 参考客户端对照
**Branch**: `antitrust`

### Summary

新增 SshProductReferenceTest，在同一容器内比较产品有效计划与 ssh -G；42 项、0 差异。

### Main Changes

- 对照字段：user／hostname／port／ConnectTimeout／IdentityFile 顺序／ProxyJump／三类转发／ExitOnForwardFailure／GatewayPorts；配置覆盖直接、单跳、多跳、Host * 与重复 IdentityFile。
- 接入官方真实夹具并断言 REFERENCE_COMPARE differences=0；同步 verification、changelog、README、父 PRD、主线和配置导入子任务文档。

### Git Commits

| Hash | Message |
|------|---------|
| `16f64f6` | test(ctos): compare the effective config with the OpenSSH client |
| `afe7e49` | docs(ctos): record the bounded OpenSSH reference comparison |

### Testing

- [OK] OK host-product-jump-test.sh --output /tmp/ctos-product-jump-reference-20261210q --expect-jump-open 退出 0；REFERENCE_COMPARE comparisons=42 differences=0，FIXTURE checks=pass、PRODUCT_HOST_INPUTS unchanged=pass。

### Status

[OK] **Completed**

### Next Steps

- 设备与 SAF 导入后的有效配置仍待授权；ssh -G 不打印的内部策略由 native 审计矩阵负责。


## Session 115: SSH：socket ownership 关闭回执 JVM 切面
<!-- trellis-session: v=2 fp=d18088dd2b825f9a -->

**Date**: 2026-12-10
**Task**: SSH：socket ownership 关闭回执 JVM 切面
**Branch**: `antitrust`

### Summary

为逐资源关闭回执补 4 项 JVM 测试，并用变异核对证明区分力。

### Main Changes

- 新增 SshSocketOwnershipTest：adopted native close 失败保留 owner 重试；raw close 失败消费不重试；descriptor 读取边界；owner 线程绑定。
- 临时丢弃 owner 的重跑使重试测试失败，随后恢复；同步 verification、changelog、README、父 PRD、主线和信任／Stop 子任务 implement。

### Git Commits

| Hash | Message |
|------|---------|
| `b65522a` | test(ctos): pin socket ownership close receipts |
| `e8fcfcf` | docs(ctos): record the socket ownership receipt boundary |

### Testing

- [OK] OK ./hako bash -lc 'cd android && ./gradlew :app:testReleaseUnitTest --tests im.majo.ctos.SshSocketOwnershipTest --offline --console=plain' 退出 0；XML tests=4 failures=0 errors=0 skipped=0。
- [OK] OK 变异版本 4 项中 1 项失败（adoptedNativeCloseFailureRetainsTheSameOwnerForRetry），恢复后工作区干净。

### Status

[OK] **Completed**

### Next Steps

- 真实 JNI／native close 故障注入、trust／role 与 mutation／operation 回执、设备生命周期仍开放。


## Session 116: SSH：连接器 close 回执保留重试
<!-- trellis-session: v=2 fp=4e4345d510cfdc8a -->

**Date**: 2026-12-10
**Task**: SSH：连接器 close 回执保留重试
**Branch**: `antitrust`

### Summary

为 SshTcpConnector.close 的 pending／detached owner 保留语义补两项 JVM 测试并做变异核对。

### Main Changes

- SshTcpConnectorTest 新增 pending socket 与 adopted ownership 的未确认保留／重试／幂等关闭断言。
- 同步 verification、changelog、README、父 PRD、主线和信任／Stop 子任务 implement。

### Git Commits

| Hash | Message |
|------|---------|
| `f38add9` | test(ctos): retain unconfirmed tcp owners for retry |
| `3c6e164` | docs(ctos): record the connector close receipt evidence |

### Testing

- [OK] OK ./hako bash -lc 'cd android && ./gradlew :app:testReleaseUnitTest --tests im.majo.ctos.SshTcpConnectorTest --tests im.majo.ctos.SshSocketOwnershipTest --offline --console=plain' 退出 0；SshTcpConnectorTest 11 项、SshSocketOwnershipTest 4 项，0 失败。
- [OK] OK 变异版本（连接器关闭前清空 owner）11 项中 2 项失败；恢复后工作区干净。

### Status

[OK] **Completed**

### Next Steps

- 真实 JNI／native close 故障注入、trust／role 与 mutation／operation 回执、设备生命周期仍开放。


## Session 117: 综合验收：配置导入设备矩阵测试单
<!-- trellis-session: v=2 fp=eb1cd48a55ae90b1 -->

**Date**: 2026-12-10
**Task**: 综合验收：配置导入设备矩阵测试单
**Branch**: `antitrust`

### Summary

把设备缺口转成符合测试管理格式的 blocked 测试单，接续旧配置导入安全单。

### Main Changes

- 新单 20261210T114339Z-opencode-ssh-config-device-drift-boundary：外部源变化、SAF 取消／冲突、执行边界、无标记／网络、受管密文回收。
- 资源锁 ssh-dev-board-aio3568j；前置条件为当次设备授权与解锁方式；同步综合验收 implement、设备计划和 changelog。

### Git Commits

| Hash | Message |
|------|---------|
| `f14f2b1` | docs(ctos): queue the config-import device drift matrix test |

### Testing

- [OK] N/A 文档／任务单变更；jq 校验 JSON 通过，队列视图显示 blocked。

### Status

[OK] **Completed**

### Next Steps

- 设备授权到位后补齐基线、APK 身份并转 queued；其他设备／服务器场景仍待授权。


## Session 118: 综合验收：混合库恢复测试单
<!-- trellis-session: v=2 fp=f417c31a33b8f2fb -->

**Date**: 2026-12-10
**Task**: 综合验收：混合库恢复测试单
**Branch**: `antitrust`

### Summary

创建混合 SSH／TOTP 库恢复的设备测试单（blocked），并同步综合验收文档。

### Main Changes

- 新单 20261210T114720Z-opencode-mixed-vault-restore：导出、来源／目标认证、混合审阅、成功恢复、失败／锁定／换代与旧备份口令。
- 资源锁 ssh-dev-board-aio3568j；前置条件为当次设备授权、解锁方式与一次性混合库；同步 implement、设备计划和 changelog。

### Git Commits

| Hash | Message |
|------|---------|
| `868b62d` | docs(ctos): queue the mixed vault restore matrix test |

### Testing

- [OK] N/A 文档／任务单变更；jq 校验 JSON 通过，队列视图显示 blocked。

### Status

[OK] **Completed**

### Next Steps

- 设备授权到位后补齐 APK 身份与一次性混合库并转 queued；公共库合同级剩余项仍按 app-authentication 任务推进。


## Session 119: SSH profiles：固化超限整体拒绝
<!-- trellis-session: v=2 fp=51183a704cb68ff0 -->

**Date**: 2026-12-10
**Task**: SSH profiles：固化超限整体拒绝
**Branch**: `antitrust`

### Summary

把 9 跳声明的整表 SSH_CONFIG_LIMIT 行为固化为断言，并用 8 跳变异核对。

### Main Changes

- SshProductProfilesRouteTest 断言超限配置的每一行都为 SSH_CONFIG_LIMIT、保留 binding 且无 socket；输出行更新。
- openssh-jump-fixture.sh 同步 PRODUCT_PROFILES 断言；verification、changelog、README、主线和 ProxyJump implement 更新。

### Git Commits

| Hash | Message |
|------|---------|
| `bfe2bc9` | test(ctos): pin the whole-file rejection of an over-limit jump |
| `3ecafb8` | docs(ctos): record the pinned over-limit rejection |

### Testing

- [OK] OK 独立运行 SshProductProfilesRouteTest 退出 0，输出 PRODUCT_PROFILES direct=pass none=pass single=pass multi=pass bad-hop=rejected cycle=rejected over-limit=closed sockets=0。
- [OK] OK 变异为 8 跳后断言失败（over-limit must fail closed for every row）；恢复源码。

### Status

[OK] **Completed**

### Next Steps

- 是否改为逐 host 诊断待决定；设备矩阵仍是两张 blocked 测试单。


## Session 120: 公共库：未开始标记的精确 owner 回执
<!-- trellis-session: v=2 fp=46447f447f8c5567 -->

**Date**: 2026-12-10
**Task**: 公共库：未开始标记的精确 owner 回执
**Branch**: `antitrust`

### Summary

为 VaultSession 的未开始标记 owner 校验补 JVM 测试并做变异核对。

### Main Changes

- VaultSessionTest 新增 notStartedMarkerOnlyRetriesForItsExactOwner：精确 owner 可重试，外来 owner 拒绝新用且不重复 revoke。
- 同步 verification、changelog、README、父 PRD 与主线。

### Git Commits

| Hash | Message |
|------|---------|
| `dc5f395` | test(ctos): retry a not-started revocation only for its owner |
| `cd57a48` | docs(ctos): record the not-started owner receipt |

### Testing

- [OK] OK ./hako bash -lc 'cd android && ./gradlew :app:testReleaseUnitTest --tests im.majo.ctos.VaultSessionTest --offline --console=plain' 退出 0；XML tests=21 failures=0 errors=0 skipped=0。
- [OK] OK 变异（移除 owner 相等判断）后 21 项中 1 项失败；恢复源码。

### Status

[OK] **Completed**

### Next Steps

- 真实 native revocation 故障与设备生命周期仍开放；设备矩阵仍为两张 blocked 测试单。


## Session 121: 公共库：Operation 粘性未知回执
<!-- trellis-session: v=2 fp=1768523ffa3fceae -->

**Date**: 2026-12-10
**Task**: 公共库：Operation 粘性未知回执
**Branch**: `antitrust`

### Summary

为 VaultOperation 撤销未知后的粘性回执补 JVM 测试并做变异核对。

### Main Changes

- VaultOperationTest 新增 unconfirmedCancellationKeepsItsReceiptAndIsNotRepeated：二次 cancel 与 retire 不重复撤销。
- 同步 verification、changelog、README、父 PRD 与主线。

### Git Commits

| Hash | Message |
|------|---------|
| `2e27a8c` | test(ctos): keep an unconfirmed operation cancellation sticky |
| `5ff367f` | docs(ctos): record the operation sticky-unknown receipt |

### Testing

- [OK] OK ./hako bash -lc 'cd android && ./gradlew :app:testReleaseUnitTest --tests im.majo.ctos.VaultOperationTest --offline --console=plain' 退出 0；XML tests=4 failures=0 errors=0 skipped=0。
- [OK] OK 变异（移除粘性判断）后 4 项中 1 项失败；恢复源码。

### Status

[OK] **Completed**

### Next Steps

- 真实 native revocation 故障与设备生命周期仍开放；设备矩阵仍为两张 blocked 测试单。


## Session 122: SSH profiles：超限断言的整轮集成验证
<!-- trellis-session: v=2 fp=3ff3f00639a61867 -->

**Date**: 2026-12-10
**Task**: SSH profiles：超限断言的整轮集成验证
**Branch**: `antitrust`

### Summary

完整官方夹具在更新 PRODUCT_PROFILES 期望行后整轮通过。

### Main Changes

- verification 的 #20261210-ssh-profile-route-cycle 增加整轮集成证据与受测身份。

### Git Commits

| Hash | Message |
|------|---------|
| `8079df2` | docs(ctos): close the over-limit fixture integration |

### Testing

- [OK] OK host-product-jump-test.sh --output /tmp/ctos-product-jump-overlimit-20261210r --expect-jump-open 退出 0；PRODUCT_PROFILES … over-limit=closed sockets=0，FIXTURE checks=pass、PRODUCT_HOST_INPUTS unchanged=pass。

### Status

[OK] **Completed**

### Next Steps

- 设备矩阵仍为两张 blocked 测试单；更多离线回执可继续挖掘。


## Session 123: SSH：共享视图重归属未开始标记
<!-- trellis-session: v=2 fp=8d4663232ca5e313 -->

**Date**: 2026-12-10
**Task**: SSH：共享视图重归属未开始标记
**Branch**: `antitrust`

### Summary

为 SshSharedPublicView 的未开始标记 owner 重归属补 JVM 测试并做变异核对。

### Main Changes

- SshNativeSessionTest 新增 sharedViewReownsANotStartedRevokeMarkerAndRetries：标记 owner 必须是共享视图，重试后才关闭底层视图。
- 同步 verification、changelog、README、父 PRD 与主线。

### Git Commits

| Hash | Message |
|------|---------|
| `8ba8dfb` | test(ctos): reown a not-started revoke marker in the shared view |
| `bcbda90` | docs(ctos): record the shared-view marker ownership |

### Testing

- [OK] OK ./hako bash -lc 'cd android && ./gradlew :app:testReleaseUnitTest --tests im.majo.ctos.SshNativeSessionTest --offline --console=plain' 退出 0；XML tests=150 failures=0 errors=0 skipped=0。
- [OK] OK 变异（直接抛原标记）后 150 项中 1 项失败；恢复源码。

### Status

[OK] **Completed**

### Next Steps

- 真实 native 视图撤销故障与设备生命周期仍开放；设备矩阵仍为两张 blocked 测试单。


## Session 124: JVM 全量累计确认
<!-- trellis-session: v=2 fp=dcd731e3f3fdb50d -->

**Date**: 2026-12-10
**Task**: JVM 全量累计确认
**Branch**: `antitrust`

### Summary

当前快照全量 JVM 75 套／1241 项通过；并复核其余回执族无新缺口。

### Main Changes

- verification 新增 20261210-jvm-full-cumulative。

### Git Commits

| Hash | Message |
|------|---------|
| `b667c59` | docs(ctos): confirm the cumulative jvm snapshot |

### Testing

- [OK] OK ./hako bash -lc 'cd android && ./gradlew :app:testReleaseUnitTest --offline --console=plain' 退出 0；reports=75 tests=1241 failures=0 errors=0 skipped=0。

### Status

[OK] **Completed**

### Next Steps

- 下一个有界离线回执尚未发现；设备矩阵仍为两张 blocked 测试单，child continue/discovered 需设计决定。


## Session 125: SPA 触发：SPAv1 候选协议设计
<!-- trellis-session: v=2 fp=5df01432d93ac9a8 -->

**Date**: 2026-12-10
**Task**: SPA 触发：SPAv1 候选协议设计
**Branch**: `antitrust`

### Summary

在规划任务中起草具体的 SPAv1 报文、认证／防重放、回执、授权并存与生命周期提案，待用户确认。

### Main Changes

- design.md 新增 SPAv1 候选设计：UDP 单包、HMAC-SHA256、时间戳/nonce 去重、RESULT/DENY/PENDING、共同口令/独立凭据/现场授权、功能注册表与 WIRELESS_ADB_ENABLE 候选、前台服务与结果缓存。
- prd.md 讨论记录加入提案指针；未修改任何产品代码。

### Git Commits

| Hash | Message |
|------|---------|
| `8263226` | docs(ctos): draft the SPAv1 protocol proposal |

### Testing

- [OK] N/A 文档提案；无代码或运行时变更。

### Status

[OK] **Completed**

### Next Steps

- 需用户逐项确认 6 个待决问题后才能进入实施规划；SSH 设备矩阵仍待授权。


## Session 126: SSH ProxyJump：中间 hop KBI
<!-- trellis-session: v=2 fp=b446a167eb522ed4 -->

**Date**: 2026-12-10
**Task**: SSH ProxyJump：中间 hop KBI
**Branch**: `antitrust`

### Summary

三跳中间 hop 使用 KBI 并继续到目标 PTY，真实夹具整轮通过；只改测试夹具。

### Main Changes

- SshProductDockerTest 新增 multi-jump-middle-kbi：other 使用专用 KBI 账号，凭据 [临时密码, KBI, 临时密码]；端点／用户断言按模式区分。
- 夹具新增 ctosotherkbi 与 Match KBI、known_hosts 条目和用例断言；同步 verification、changelog、README、父 PRD、主线与子任务文档。

### Git Commits

| Hash | Message |
|------|---------|
| `7893a2d` | test(ctos): authenticate a middle hop with jump KBI |
| `24779d8` | docs(ctos): record the middle-hop KBI evidence |

### Testing

- [OK] OK host-product-jump-test.sh --output /tmp/ctos-product-jump-middlekbi-20261210s --expect-jump-open 退出 0；multi-jump-middle-kbi cleanup=pass，FIXTURE checks=pass、PRODUCT_HOST_INPUTS unchanged=pass。

### Status

[OK] **Completed**

### Next Steps

- 设备与真实账号、child continue/discovered 路径、真实 UI 仍开放。


## Session 127: SSH ProxyJump：中间 hop KBI 多轮与 PARTIAL
<!-- trellis-session: v=2 fp=f312d64c7e36c44a -->

**Date**: 2026-12-10
**Task**: SSH ProxyJump：中间 hop KBI 多轮与 PARTIAL
**Branch**: `antitrust`

### Summary

扩展中间 hop KBI 的真实场景：多轮改密成功后继续到目标 PTY，PARTIAL 失败关闭且目标零连接。

### Main Changes

- SshProductDockerTest：multi-jump-middle-kbi-multi／-partial，端点与凭据按模式区分，多轮断言复用。
- 夹具新增 ctosothermultikbi（过期密码）与 ctosotherpartial（Match AuthenticationMethods）及用例断言；同步 verification、changelog、README、父 PRD、主线与子任务文档。

### Git Commits

| Hash | Message |
|------|---------|
| `cf958b9` | test(ctos): cover middle-hop KBI rounds and partial |
| `979660a` | docs(ctos): record the middle-hop KBI result matrix |

### Testing

- [OK] OK host-product-jump-test.sh --output /tmp/ctos-product-jump-middlekbi2-20261210t --expect-jump-open 退出 0；三个中间 hop KBI 模式均 cleanup=pass，FIXTURE checks=pass、PRODUCT_HOST_INPUTS unchanged=pass。

### Status

[OK] **Completed**

### Next Steps

- 设备与真实账号、child continue/discovered、真实 UI 仍开放。


## Session 128: SSH ProxyJump：中间 hop KBI 取消
<!-- trellis-session: v=2 fp=39b42003a0611cad -->

**Date**: 2026-12-10
**Task**: SSH ProxyJump：中间 hop KBI 取消
**Branch**: `antitrust`

### Summary

补中间 hop KBI 提示处取消的真实夹具；反向清理、other 未认证、target 零连接。

### Main Changes

- SshProductDockerTest 新增 multi-jump-middle-kbi-cancel：hop 1 KBI 提示处 cancel。
- 夹具断言 other keyboard 请求但无 Accepted、target 零连接；同步 verification、changelog、README、父 PRD、主线与子任务文档。

### Git Commits

| Hash | Message |
|------|---------|
| `54e5dd4` | test(ctos): cancel a middle-hop KBI prompt |
| `3a79bf7` | docs(ctos): record the middle-hop KBI cancellation |

### Testing

- [OK] OK host-product-jump-test.sh --output /tmp/ctos-product-jump-middlekbi3-20261210u --expect-jump-open 退出 0；四种中间 hop KBI 模式均 cleanup=pass，FIXTURE checks=pass、PRODUCT_HOST_INPUTS unchanged=pass。

### Status

[OK] **Completed**

### Next Steps

- 设备与真实账号、child continue/discovered、真实 UI 仍开放。


## Session 129: SSH ProxyJump：中间 hop KBI 错误与期限
<!-- trellis-session: v=2 fp=9a18b6f509232afa -->

**Date**: 2026-12-10
**Task**: SSH ProxyJump：中间 hop KBI 错误与期限
**Branch**: `antitrust`

### Summary

补中间 hop KBI 的错误回答与 20 秒期限；官方完整夹具六种中间 KBI 结果全部通过。

### Main Changes

- SshProductDockerTest：multi-jump-middle-kbi-wrong／-timeout，复用 ctosotherkbi 与期限逻辑。
- 夹具断言 other 未被 Accepted、target 零连接；同步 verification、changelog、README、父 PRD、主线与子任务文档。

### Git Commits

| Hash | Message |
|------|---------|
| `d79100b` | test(ctos): cover middle-hop KBI errors and deadline |
| `24f6d6c` | docs(ctos): record the middle-hop KBI failure modes |

### Testing

- [OK] OK host-product-jump-test.sh --output /tmp/ctos-product-jump-middlekbi4-20261210v --expect-jump-open 退出 0；六种中间 hop KBI 模式均 cleanup=pass，FIXTURE checks=pass、PRODUCT_HOST_INPUTS unchanged=pass。

### Status

[OK] **Completed**

### Next Steps

- 设备与真实账号、child continue/discovered、真实 UI 仍开放。


## Session 130: SSH ProxyJump：中间 hop 私钥
<!-- trellis-session: v=2 fp=4fb30e7f4dd72ef4 -->

**Date**: 2026-12-10
**Task**: SSH ProxyJump：中间 hop 私钥
**Branch**: `antitrust`

### Summary

三跳中间 hop 使用已保存私钥并通过到目标 PTY；官方完整夹具通过。

### Main Changes

- SshProductDockerTest：为 other hop 装配 other_client 密钥账户，新增 multi-jump-middle-key；路由与已知主机组扩展。
- 夹具新增用例并断言 other 公钥认证与 direct-tcpip、target 密码与 shell；同步 verification、changelog、README、父 PRD、主线与子任务文档。

### Git Commits

| Hash | Message |
|------|---------|
| `6e23ab5` | test(ctos): authenticate a middle hop with a private key |
| `8058c2f` | docs(ctos): record the middle-hop private-key evidence |

### Testing

- [OK] OK host-product-jump-test.sh --output /tmp/ctos-product-jump-middlekey-20261210w --expect-jump-open 退出 0；multi-jump-middle-key cleanup=pass，FIXTURE checks=pass、PRODUCT_HOST_INPUTS unchanged=pass。

### Status

[OK] **Completed**

### Next Steps

- 设备与真实账号、交互式口令提示、continue/discovered 路径、真实 UI 仍开放。


## Session 131: SSH 规范：child KBI／私钥 guarded 合同
<!-- trellis-session: v=2 fp=420cce16d96668da -->

**Date**: 2026-12-10
**Task**: SSH 规范：child KBI／私钥 guarded 合同
**Branch**: `antitrust`

### Summary

把已实现的 child KBI／私钥 guarded 准入与口令提示边界写入规范。

### Main Changes

- ssh-stop-ownership：child KBI／私钥使用同一 wire-effect 准入，逐发送获取／释放；deferred 口令提示的绑定、不可保存与元数据 guard；continue/discovered 在跳板 hop 不可用。
- ssh-proxyjump：加密密钥无计划口令时的单次提示与不可保存边界。

### Git Commits

| Hash | Message |
|------|---------|
| `ba8fb34` | docs(ctos): state the guarded child KBI and key contracts |

### Testing

- [OK] N/A 合同文档更新，对应实现已由既有真实夹具／native／JVM 证据覆盖。

### Status

[OK] **Completed**

### Next Steps

- child continue/discovered 仍需设计决定；设备矩阵仍为两张 blocked 测试单。


## Session 132: SSH 配置：参考对照扩展到 RequestTTY／ServerAlive
<!-- trellis-session: v=2 fp=44b83759d4c1ef0d -->

**Date**: 2026-12-10
**Task**: SSH 配置：参考对照扩展到 RequestTTY／ServerAlive
**Branch**: `antitrust`

### Summary

把 OpenSSH 参考对照从 42 项扩展到 69 项，新增 requesttty、serveraliveinterval、serveralivecountmax；官方夹具通过。

### Main Changes

- SshProductReferenceTest：新增字段与 RequestTTY 归一（ssh -G 把 no/yes 打印为 false/true）。
- 夹具 reference.config 增加 RequestTTY/ServerAlive 与 force-tty Host；同步 verification、changelog、README、mainline、配置导入映射与 implement。

### Git Commits

| Hash | Message |
|------|---------|
| `d051fb6` | test(ctos): compare request-tty and server-alive with ssh -G |
| `06cfa4a` | docs(ctos): record the extended reference comparison |

### Testing

- [OK] OK host-product-jump-test.sh --output /tmp/ctos-product-jump-reference2-20261210x --expect-jump-open 退出 0；REFERENCE_COMPARE comparisons=69 differences=0，FIXTURE checks=pass、PRODUCT_HOST_INPUTS unchanged=pass。

### Status

[OK] **Completed**

### Next Steps

- 设备与 SAF 导入后的有效配置仍待授权；其余 SSH 回执族已饱和。


## Session 133: SSH ProxyJump：中间 hop 加密私钥
<!-- trellis-session: v=2 fp=f0c30f91f827516b -->

**Date**: 2026-12-10
**Task**: SSH ProxyJump：中间 hop 加密私钥
**Branch**: `antitrust`

### Summary

中间 hop 使用口令加密私钥（计划提供口令）并通过官方完整夹具。

### Main Changes

- 夹具新增 other_client_enc 与授权；SshProductDockerTest 新增 multi-jump-middle-encrypted-key，密钥装配按模式选择。
- 同步 verification、changelog、README、mainline、父 PRD 与子任务文档；只改测试夹具。

### Git Commits

| Hash | Message |
|------|---------|
| `bad581c` | test(ctos): pass an encrypted key through a middle hop |
| `942e766` | docs(ctos): record the middle-hop encrypted-key evidence |

### Testing

- [OK] OK host-product-jump-test.sh --output /tmp/ctos-product-jump-middleenckey-20261210y --expect-jump-open 退出 0；multi-jump-middle-encrypted-key cleanup=pass，FIXTURE checks=pass、PRODUCT_HOST_INPUTS unchanged=pass。

### Status

[OK] **Completed**

### Next Steps

- 设备与真实账号、交互式口令提示、continue/discovered 路径、真实 UI 仍开放。


## Session 134: 公共库：导出标签写入失败的不确定回执
<!-- trellis-session: v=2 fp=d78bf2e265538e9b -->

**Date**: 2026-12-10
**Task**: 公共库：导出标签写入失败的不确定回执
**Branch**: `antitrust`

### Summary

为 VaultExportWriter 标签中途写入失败补 JVM 测试并做变异核对。

### Main Changes

- VaultExportWriterTest 新增 providerTagWriteFailureIsExplicitlyUncertain：断言 VAULT_EXPORT_UNCERTAIN 与部分标签写出。
- 同步 verification、changelog、README、父 PRD 与主线。

### Git Commits

| Hash | Message |
|------|---------|
| `9e44036` | test(ctos): mark a failed export tag write uncertain |
| `c3d8c03` | docs(ctos): record the export tag uncertainty |

### Testing

- [OK] OK ./hako bash -lc 'cd android && ./gradlew :app:testReleaseUnitTest --tests im.majo.ctos.VaultExportWriterTest --offline --console=plain' 退出 0；XML tests=4 failures=0 errors=0 skipped=0。
- [OK] OK 变异（tagStarted 移到写入之后）后 4 项中 1 项失败；恢复源码。

### Status

[OK] **Completed**

### Next Steps

- 真实 SAF provider／设备与 finalizing guard 断言仍开放；设备矩阵仍为两张 blocked 测试单。


## Session 135: 公共库：导出 finalizing guard 前置拒绝
<!-- trellis-session: v=2 fp=eff10bd0f2862669 -->

**Date**: 2026-12-10
**Task**: 公共库：导出 finalizing guard 前置拒绝
**Branch**: `antitrust`

### Summary

断言 finalizing guard 在 GCM 标签前拒绝时不产生认证备份，并做变异核对。

### Main Changes

- VaultExportWriterTest 新增 finalizingRejectionBeforeTagLeavesNoAuthenticatedBackup：原错误返回、只写 body、解析失败。
- 同步 verification、changelog、README、父 PRD 与主线。

### Git Commits

| Hash | Message |
|------|---------|
| `00b888b` | test(ctos): reject the finalizing guard before the export tag |
| `2f6620e` | docs(ctos): record the finalizing export guard |

### Testing

- [OK] OK ./hako bash -lc 'cd android && ./gradlew :app:testReleaseUnitTest --tests im.majo.ctos.VaultExportWriterTest --offline --console=plain' 退出 0；XML tests=5 failures=0 errors=0 skipped=0。
- [OK] OK 变异（finalizing.check 移到标签后）后 5 项中 1 项失败；恢复源码。

### Status

[OK] **Completed**

### Next Steps

- 真实 SAF provider／设备仍开放；设备矩阵仍为两张 blocked 测试单。


## Session 136: SSH ProxyJump：child continue/discovered 设计决定
<!-- trellis-session: v=2 fp=2972b60bb9b6cd14 -->

**Date**: 2026-12-10
**Task**: SSH ProxyJump：child continue/discovered 设计决定
**Branch**: `antitrust`

### Summary

记录 child 续接路径的现状、所需改动与 A/B/C 选项，建议保持不支持，待用户确认。

### Main Changes

- 新增 research/child-continue-discovered-decision-20261210.md，并在子任务 design/implement 中链接。

### Git Commits

| Hash | Message |
|------|---------|
| `1a78078` | docs(ctos): decide the child continue and discovered boundary |

### Testing

- [OK] N/A 纯设计文档；现有失败关闭行为已由真实夹具覆盖。

### Status

[OK] **Completed**

### Next Steps

- 用户确认 A/B/C；设备矩阵与 SPAv1 确认仍待输入。


## Session 137: SSH：跳板信任诊断优先级回执
<!-- trellis-session: v=2 fp=be5fbcd80ab47a15 -->

**Date**: 2026-12-10
**Task**: SSH：跳板信任诊断优先级回执
**Branch**: `antitrust`

### Summary

为 jumpTrustDiagnostic 的优先级与两次精确读取语义补 4 项 JVM 测试并做变异核对。

### Main Changes

- SshJumpFailurePriorityTest 新增精确拒绝两次读取、CHANGED 转信任失败、普通错误直通、生命周期取消优先。
- 同步 verification、changelog、README、父 PRD 与主线。

### Git Commits

| Hash | Message |
|------|---------|
| `aeb3396` | test(ctos): pin the jump trust diagnostic priority |
| `bac5370` | docs(ctos): record the jump trust diagnostic receipts |

### Testing

- [OK] OK ./hako bash -lc 'cd android && ./gradlew :app:testReleaseUnitTest --tests im.majo.ctos.SshJumpFailurePriorityTest --offline --console=plain' 退出 0；XML tests=7 failures=0 errors=0 skipped=0。
- [OK] OK 变异（两次读取改为一次）后 7 项中 1 项失败；恢复源码。

### Status

[OK] **Completed**

### Next Steps

- 真实 connector／native 故障与设备生命周期仍开放；设备矩阵仍为两张 blocked 测试单。


## Session 138: 综合验收：AC 矩阵刷新
<!-- trellis-session: v=2 fp=377bb2678851a252 -->

**Date**: 2026-12-10
**Task**: 综合验收：AC 矩阵刷新
**Branch**: `antitrust`

### Summary

把当日新增的参考对照、guarded child KBI／私钥／提示、逆序清理与回执补入 AC 矩阵。

### Main Changes

- ac-matrix-20261210.md 的 AC3／AC4／AC5／AC10 行与汇总更新；无代码改动。

### Git Commits

| Hash | Message |
|------|---------|
| `8286d83` | docs(ctos): refresh the acceptance matrix with today's evidence |

### Testing

- [OK] N/A 任务管理文档；所引证据均为已记录的通过结果。

### Status

[OK] **Completed**

### Next Steps

- 设备矩阵仍为两张 blocked 测试单；SPAv1 与 child continue/discovered 待决定。


## Session 139: SSH：deferred 私钥口令关闭回执
<!-- trellis-session: v=2 fp=414432971181d732 -->

**Date**: 2026-12-10
**Task**: SSH：deferred 私钥口令关闭回执
**Branch**: `antitrust`

### Summary

为 deferred SshTransientKey 关闭后拒绝安装口令补 JVM 测试并做变异核对。

### Main Changes

- SshKeyPassphraseTest 新增 closingADeferredKeyRetiresItsPhraseAndRejectsLaterSupply。
- 同步 verification、changelog、README、父 PRD 与主线。

### Git Commits

| Hash | Message |
|------|---------|
| `af7c0dc` | test(ctos): retire a deferred key phrase on close |
| `4901492` | docs(ctos): record the deferred key close receipt |

### Testing

- [OK] OK ./hako bash -lc 'cd android && ./gradlew :app:testReleaseUnitTest --tests im.majo.ctos.SshKeyPassphraseTest --offline --console=plain' 退出 0；XML tests=13 failures=0 errors=0 skipped=0。
- [OK] OK 变异（移除 closed = true）后 13 项中 2 项失败；恢复源码。

### Status

[OK] **Completed**

### Next Steps

- 真实 native 库与设备仍开放；设备矩阵仍为两张 blocked 测试单。


## Session 140: SPA 触发：SPAv1 威胁模型与时序
<!-- trellis-session: v=2 fp=7d6a3f54ef4e7b42 -->

**Date**: 2026-12-10
**Task**: SPA 触发：SPAv1 威胁模型与时序
**Branch**: `antitrust`

### Summary

补充 SPAv1 威胁模型、防重放窗口、请求／回执时序、DENY 不可认证性与现场授权等待，未改待确认字段。

### Main Changes

- design.md 新增 2026-12-10 补充分析节；prd.md 讨论记录登记。

### Git Commits

| Hash | Message |
|------|---------|
| `e0c3138` | docs(ctos): add the SPAv1 threat model and receipt timing |

### Testing

- [OK] N/A 设计文档；无代码或运行时变更。

### Status

[OK] **Completed**

### Next Steps

- 仍待用户确认 SPAv1 的 6 个字段级问题后才能进入实施规划。


## Session 141: SSH ProxyJump：中间 hop 已保存口令
<!-- trellis-session: v=2 fp=1df612fc32528733 -->

**Date**: 2026-12-10
**Task**: SSH ProxyJump：中间 hop 已保存口令
**Branch**: `antitrust`

### Summary

中间 hop 使用已保存口令的加密私钥并通过官方完整夹具。

### Main Changes

- 测试库为 other 密钥加入 SSH_KEY_PASSPHRASE 条目与 passphraseEntryId；新增 multi-jump-middle-saved-passphrase，计划用 useSavedPassphrase。
- 夹具用例断言 other 公钥认证与 direct-tcpip、target 密码与 shell；同步 verification、changelog、README、mainline、父 PRD 与子任务文档。只改测试夹具。

### Git Commits

| Hash | Message |
|------|---------|
| `4ec2237` | test(ctos): use a saved key phrase through a middle hop |
| `6cbff30` | docs(ctos): record the saved middle-hop key phrase |

### Testing

- [OK] OK host-product-jump-test.sh --output /tmp/ctos-product-jump-middlesaved-20261210z --expect-jump-open 退出 0；multi-jump-middle-saved-passphrase cleanup=pass，FIXTURE checks=pass、PRODUCT_HOST_INPUTS unchanged=pass。

### Status

[OK] **Completed**

### Next Steps

- 设备与真实账号、交互式口令提示、continue/discovered 路径、真实 UI 仍开放。


## Session 142: SPA 触发：SPAv1 状态机与错误码
<!-- trellis-session: v=2 fp=5ed16d9a46fbab6f -->

**Date**: 2026-12-10
**Task**: SPA 触发：SPAv1 状态机与错误码
**Branch**: `antitrust`

### Summary

补充接收器状态机、转移表与错误码可见性，不改变待确认字段。

### Main Changes

- design.md 新增 SPAv1 接收器状态机与错误码节；prd.md 讨论记录登记。

### Git Commits

| Hash | Message |
|------|---------|
| `33391c6` | docs(ctos): add the SPAv1 receiver state machine |

### Testing

- [OK] N/A 设计文档；无代码或运行时变更。

### Status

[OK] **Completed**

### Next Steps

- 仍待用户确认 SPAv1 的字段级问题后才能进入实施规划。


## Session 143: SSH ProxyJump：中间 hop 交互式口令提示
<!-- trellis-session: v=2 fp=327e3276ef00666a -->

**Date**: 2026-12-10
**Task**: SSH ProxyJump：中间 hop 交互式口令提示
**Branch**: `antitrust`

### Summary

中间 hop 的加密私钥通过 KEY_PASSPHRASE 邮箱提示完成认证；官方完整夹具通过。

### Main Changes

- SshProductDockerTest：multi-jump-middle-key-prompt，事件层区分中间 hop 端点并断言提示恰好一次；otherClientName 复用加密密钥。
- 夹具加入用例并断言 other 公钥认证与 direct-tcpip、target 密码与 shell；同步 verification、changelog、README、mainline、父 PRD 与子任务文档。只改测试夹具。

### Git Commits

| Hash | Message |
|------|---------|
| `831ef10` | test(ctos): answer a middle-hop key phrase through the prompt |
| `a29828d` | docs(ctos): record the prompted middle-hop key phrase |

### Testing

- [OK] OK host-product-jump-test.sh --output /tmp/ctos-product-jump-middlekeyprompt-20261210aa --expect-jump-open 退出 0；multi-jump-middle-key-prompt cleanup=pass，FIXTURE checks=pass、PRODUCT_HOST_INPUTS unchanged=pass。

### Status

[OK] **Completed**

### Next Steps

- 设备与真实账号、提示中的保存、continue/discovered 路径、真实 UI 仍开放。


## Session 144: JVM 全量确认与 SPAv1 凭据生命周期
<!-- trellis-session: v=2 fp=a9c7a8b838f4e865 -->

**Date**: 2026-12-10
**Task**: JVM 全量确认与 SPAv1 凭据生命周期
**Branch**: `antitrust`

### Summary

当前快照 JVM 75 套／1248 项通过；SPA 设计补凭据存储与生命周期。

### Main Changes

- verification 的累计 JVM 节记录新增 7 项后的再次全量结果。
- SPA design.md 新增凭据类型、存储依赖、库锁定行为与生命周期；prd 讨论记录登记。

### Git Commits

| Hash | Message |
|------|---------|
| `b8c74b5` | docs(ctos): confirm the cumulative jvm snapshot again |
| `0d98109` | docs(ctos): add the SPAv1 credential lifecycle |

### Testing

- [OK] OK ./hako bash -lc 'cd android && ./gradlew :app:testReleaseUnitTest --offline --console=plain' 退出 0；reports=75 tests=1248 failures=0 errors=0 skipped=0。

### Status

[OK] **Completed**

### Next Steps

- SPAv1 字段级问题仍待用户确认；设备矩阵仍为两张 blocked 测试单。


## Session 145: SSH 转发：后台会话凭据复用回执
<!-- trellis-session: v=2 fp=fcc8384dd4af89ae -->

**Date**: 2026-12-10
**Task**: SSH 转发：后台会话凭据复用回执
**Branch**: `antitrust`

### Summary

为 SshForwardSessions 的凭据清洗补 2 项 JVM 测试并做变异核对。

### Main Changes

- 新增 SshForwardSessionsTest：临时密码／私钥转为仅标记；未保存临时密码或 KBI 使计划不可用；不保留明文。
- 同步 verification、changelog、README、父 PRD 与主线。

### Git Commits

| Hash | Message |
|------|---------|
| `c93fc11` | test(ctos): reject transient forwarding credentials |
| `b5c736f` | docs(ctos): record the forwarding credential receipt |

### Testing

- [OK] OK ./hako bash -lc 'cd android && ./gradlew :app:testReleaseUnitTest --tests im.majo.ctos.SshForwardSessionsTest --offline --console=plain' 退出 0；XML tests=2 failures=0 errors=0 skipped=0。
- [OK] OK 变异（未保存临时密码当作已保存）后 2 项中 1 项失败；恢复源码。

### Status

[OK] **Completed**

### Next Steps

- 真实转发会话、设备与 open() 完整拒绝路径仍开放；设备矩阵仍为两张 blocked 测试单。


## Session 146: SPA 触发：功能注册表与无线 ADB schema
<!-- trellis-session: v=2 fp=751f19f36b2d98ce -->

**Date**: 2026-12-10
**Task**: SPA 触发：功能注册表与无线 ADB schema
**Branch**: `antitrust`

### Summary

把 SPA 功能注册表的 TLV 编码与 WIRELESS_ADB_ENABLE 的参数／结果／状态写具体，全部为候选。

### Main Changes

- design.md 新增功能注册表节；prd.md 讨论记录登记。未改变已列待确认问题。

### Git Commits

| Hash | Message |
|------|---------|
| `af4e98c` | docs(ctos): specify the SPA function registry |

### Testing

- [OK] N/A 设计文档；无代码或运行时变更。

### Status

[OK] **Completed**

### Next Steps

- 仍待用户确认传输、凭据、现场授权与 ADB 开关策略后才能进入实施规划。


## Session 147: 文档链接检查与修复
<!-- trellis-session: v=2 fp=0c6cad900712a97f -->

**Date**: 2026-12-10
**Task**: 文档链接检查与修复
**Branch**: `antitrust`

### Summary

对 design／.trellis 文档做相对链接与锚点检查，修复两处坏链；归档任务的历史链接保持不动。

### Main Changes

- design/ssh-terminal.md 研究链接补 ../；10-08-ssh-terminal/implement.md 状态链接改为 ../../../design/verification.md。

### Git Commits

| Hash | Message |
|------|---------|
| `9ace83c` | docs(ctos): repair two relative documentation links |

### Testing

- [OK] OK 自建检查器扫描 2,897 个相对链接／锚点：修复前 3 处坏链（其中两处为同一类路径错误），修复后仅剩归档任务 2026-09 的 2 条历史链接。

### Status

[OK] **Completed**

### Next Steps

- 归档历史不重写；设备矩阵与 SPAv1 确认仍待输入。


## Session 148: 公共库：生产 SSH 恢复 hook 接入研究
<!-- trellis-session: v=2 fp=474201ee99d665e5 -->

**Date**: 2026-12-10
**Task**: 公共库：生产 SSH 恢复 hook 接入研究
**Branch**: `antitrust`

### Summary

固定生产恢复 hook 仅测试调用的事实，给出 A/B/C 选项与建议，等待产品决定。

### Main Changes

- 新增 research/production-ssh-restore-integration-20261210.md；AC10 矩阵下一步引用。

### Git Commits

| Hash | Message |
|------|---------|
| `1a5d1ee` | docs(ctos): record the production ssh restore decision |

### Testing

- [OK] N/A 只读调查与设计文档；无代码或运行时变更。

### Status

[OK] **Completed**

### Next Steps

- 需用户确认 mixed 恢复是否为产品目标，以及是否接受默认关闭的 B 方案。


## Session 149: SPA 触发：SPAv1 验证计划
<!-- trellis-session: v=2 fp=1a0d8fe74b94b54c -->

**Date**: 2026-12-10
**Task**: SPA 触发：SPAv1 验证计划
**Branch**: `antitrust`

### Summary

把 SPAv1 提案映射到 L1–L5 测试层与 SP-01～SP-17 候选用例，明确证据与退出条件。

### Main Changes

- design.md 新增验证计划节；prd.md 讨论记录登记。未实现任何层。

### Git Commits

| Hash | Message |
|------|---------|
| `fffc5d2` | docs(ctos): plan the SPAv1 verification layers |

### Testing

- [OK] N/A 规划文档；无代码或运行时变更。

### Status

[OK] **Completed**

### Next Steps

- 字段级确认后按 L1 开始实现；L4 需要设备与 Wi-Fi 授权。


## Session 150: Android lint 基线复核
<!-- trellis-session: v=2 fp=cb57f23142fb8351 -->

**Date**: 2026-12-10
**Task**: Android lint 基线复核
**Branch**: `antitrust`

### Summary

最近 Java 改动后重跑 lintRelease：0 errors、3 既有 warnings。

### Main Changes

- verification 的当前快照基线追加 lint 结果。

### Git Commits

| Hash | Message |
|------|---------|
| `b9ede7a` | docs(ctos): refresh the lint baseline |

### Testing

- [OK] OK ./hako bash -lc 'cd android && ./gradlew :app:lintRelease --offline --console=plain' 退出 0；0 errors、3 warnings。

### Status

[OK] **Completed**

### Next Steps

- 回执族已饱和；设备矩阵、SPAv1 确认与 child continue/discovered 决定仍待输入。


## Session 151: SSH 配置：Include 参考对照
<!-- trellis-session: v=2 fp=8f5c3b8a0264e6ca -->

**Date**: 2026-12-10
**Task**: SSH 配置：Include 参考对照
**Branch**: `antitrust`

### Summary

把参考对照扩展到 Include：产品从受管图解析、参考按 ~/.ssh 解析，同源文件放两处后 78 项 0 差异。

### Main Changes

- SshProductReferenceTest 解析根配置的 Include 行并把被包含文件加入 manifest；夹具新增 reference.inc 与 included 别名，并把文件放到参考客户端的 ~/.ssh。
- 同步 verification、changelog、README、mainline、配置导入映射与 implement。

### Git Commits

| Hash | Message |
|------|---------|
| `e1e6fd8` | test(ctos): compare Include resolution with ssh -G |
| `84e78f0` | docs(ctos): record the Include reference comparison |

### Testing

- [OK] OK host-product-jump-test.sh --output /tmp/ctos-product-jump-include-20261210bb --expect-jump-open 退出 0；REFERENCE_COMPARE comparisons=78 differences=0，FIXTURE checks=pass、PRODUCT_HOST_INPUTS unchanged=pass。

### Status

[OK] **Completed**

### Next Steps

- 设备与 SAF 导入后的有效配置仍待授权；其余离线回执空间已饱和。


## Session 152: JVM 全量确认：76 套／1250 项
<!-- trellis-session: v=2 fp=2c2b256f2a8e1fb3 -->

**Date**: 2026-12-11
**Task**: JVM 全量确认：76 套／1250 项
**Branch**: `antitrust`

### Summary

当前快照全量 JVM 通过，新增转发凭据测试后为 76 套／1250 项。

### Main Changes

- verification 的累计 JVM 节记录 2026-12-11 结果。

### Git Commits

| Hash | Message |
|------|---------|
| `48ba6f4` | docs(ctos): confirm the cumulative jvm snapshot for 76 suites |

### Testing

- [OK] OK ./hako bash -lc 'cd android && ./gradlew :app:testReleaseUnitTest --offline --console=plain' 退出 0；reports=76 tests=1250 failures=0 errors=0 skipped=0。

### Status

[OK] **Completed**

### Next Steps

- 设备矩阵、SPAv1 确认与 child continue/discovered 决定仍待输入。


## Session 153: ProxyJump：确定 child continue/discovered 边界
<!-- trellis-session: v=2 fp=fcdc81d6006450e6 -->

**Date**: 2026-12-11
**Task**: ProxyJump：确定 child continue/discovered 边界
**Branch**: `antitrust`

### Summary

按自行决策授权采用 A：跳板 hop 不支持认证方法续接；更新任务与研究文档。

### Main Changes

- 决定文档记录理由与可逆性；子任务 design/implement 同步。

### Git Commits

| Hash | Message |
|------|---------|
| `e659702` | docs(ctos): keep per-hop authentication single-credential |

### Testing

- [OK] N/A 文档决定；现有 PARTIAL 失败关闭已由真实夹具覆盖。

### Status

[OK] **Completed**

### Next Steps

- 若用户改为 B／C，需要多凭据计划、UI、guarded continue 与逐 hop MFA 状态机；设备矩阵仍待授权。


## Session 154: SSH 设备验收：当前 APK 连接、远端命令与锁屏
<!-- trellis-session: v=2 fp=d9e7759bbf46c446 -->

**Date**: 2026-12-11
**Task**: SSH 设备验收：当前 APK 连接、远端命令与锁屏
**Branch**: `antitrust`

### Summary

在用户当次授权下完成设备端部分验收：安装当前 APK、解锁、连接合成 sshd、远端命令验证与锁屏断开。

### Main Changes

- 记录 APK 16c6844c、设备身份、CHANGED 指纹更新、keyboard-interactive 认证、服务器侧标记文件与锁屏状态；合成容器已删除。
- AC 矩阵与 design／mainline／changelog／README 同步。

### Git Commits

| Hash | Message |
|------|---------|
| `bc41dad` | docs(ctos): record the current device acceptance slice |

### Testing

- [OK] OK 设备 AIO-3568J/API30：SSH 终端会话建立，服务器日志 Accepted keyboard-interactive/pam；远端生成 uid=1000(ctosdev) 与主机名标记；锁屏后应用显示已断开。
- [OK] N/A 未验证：UTF-8 显示、搜索复制、尺寸调整、转发、设备 ProxyJump、SAF、Doze、混合恢复。

### Status

[OK] **Completed**

### Next Steps

- 继续设备专项需要你确认下一步范围；离线项仍为 child continue/discovered 与 SPAv1 确认。


## Session 155: SSH 设备验收：UTF-8 与尺寸调整
<!-- trellis-session: v=2 fp=a4584f24e11346c2 -->

**Date**: 2026-12-11
**Task**: SSH 设备验收：UTF-8 与尺寸调整
**Branch**: `antitrust`

### Summary

设备上验证 1,441 字节中文／emoji 输出完整；发现旋转后远端 PTY 1×116 异常；搜索／复制未确认。

### Main Changes

- 记录输出快照读取方法、60/60 UTF-8 结果、尺寸异常与未确认项；同步 AC 矩阵、父 PRD、changelog、README。

### Git Commits

| Hash | Message |
|------|---------|
| `980fbee` | docs(ctos): record UTF-8 and resize device results |

### Testing

- [OK] OK AIO-3568J/API30：终端文本快照含 60 段中文测试，无替换字符。
- [OK] FAIL 尺寸调整：横屏后立即仍 26×68，随后 1×116，应用横屏时仍 1×116。
- [OK] 未确认：搜索过滤（ABC-000 仍在）、复制。

### Status

[OK] **Completed**

### Next Steps

- 修复旋转尺寸传播并复测；其余设备项仍开放。


## Session 156: SSH 终端：旋转尺寸传播修复
<!-- trellis-session: v=2 fp=aaef987f493e1f76 -->

**Date**: 2026-12-11
**Task**: SSH 终端：旋转尺寸传播修复
**Branch**: `antitrust`

### Summary

修复退化 resize 与丢失最终尺寸的问题；Flutter 517 项通过，设备复测未完成。

### Main Changes

- lib/main.dart：resize 合并到下一帧、丢弃 <2 行/列、保留 pending、didChangeMetrics 补发。
- verification 记录异常、修复与未完成的设备复测；不声称设备已验证。

### Git Commits

| Hash | Message |
|------|---------|
| `a0024f3` | fix(ctos): coalesce and bound terminal resize events |
| `34fff9f` | docs(ctos): record the resize fix and pending device retest |

### Testing

- [OK] OK ./hako bash -lc 'flutter analyze --no-pub && flutter test --no-pub --reporter compact' 退出 0；517 项通过。
- [OK] 未完成：设备复测（三次自动化尝试因会话重建不稳定中止）。

### Status

[OK] **Completed**

### Next Steps

- 需要更可靠的设备端交互方式或人工复测旋转尺寸；其余设备项仍开放。


## Session 157: SSH 终端：旋转尺寸修复设备复测通过
<!-- trellis-session: v=2 fp=8d354c65d9a483cd -->

**Date**: 2026-12-11
**Task**: SSH 终端：旋转尺寸修复设备复测通过
**Branch**: `antitrust`

### Summary

修复后的 APK 在 AIO-3568J 上复测：26×68 → 18×116 → 26×68，不再出现 1×116。

### Main Changes

- verification 记录设备复测结果与 APK 身份；AC 矩阵同步。

### Git Commits

| Hash | Message |
|------|---------|
| `1dac4fd` | docs(ctos): mark the resize fix pending device retest |
| `369b119` | docs(ctos): confirm the resize fix on the device |

### Testing

- [OK] OK 设备复测：竖屏 26 68、横屏 18 116、回竖屏 26 68。
- [OK] OK Flutter analyze 无问题，517 项测试通过（修复提交时）。

### Status

[OK] **Completed**

### Next Steps

- 继续 AC2／AC6 剩余设备场景（搜索／复制、转发、ProxyJump、SAF、Doze、混合恢复）或回到离线任务。


## Session 158: SSH 设备验收：搜索与复制边界
<!-- trellis-session: v=2 fp=ba69adb8554511bb -->

**Date**: 2026-12-11
**Task**: SSH 设备验收：搜索与复制边界
**Branch**: `antitrust`

### Summary

设备上多次尝试终端搜索／复制：搜索未显示过滤，复制按钮可点但剪贴板无法读回。

### Main Changes

- verification 记录实际观察与限制；不记为通过。

### Git Commits

| Hash | Message |
|------|---------|
| `34eadbc` | docs(ctos): record the terminal search and copy limits |

### Testing

- [OK] 未通过／未确认：搜索输入后快照未过滤；KEYCODE_PASTE 读回为空。

### Status

[OK] **Completed**

### Next Steps

- 需要人工目视或可读回剪贴板的方式；继续转发／ProxyJump 设备场景需要更可靠的驱动。


## Session 159: SSH 设备验收：转发／ProxyJump 未完成
<!-- trellis-session: v=2 fp=776fde0a70ce2a5a -->

**Date**: 2026-12-11
**Task**: SSH 设备验收：转发／ProxyJump 未完成
**Branch**: `antitrust`

### Summary

设备上准备了双 sshd，但自动化仅成功选中 target，连接按钮无法稳定定位；如实记录未完成。

### Main Changes

- verification 记录配置列表含真实 Host（未触）与测试 Host、22226 目标 sshd、NO_CONNECT 结果；容器已清理。

### Git Commits

| Hash | Message |
|------|---------|
| `8e9afe3` | docs(ctos): record the incomplete device proxyjump attempt |

### Testing

- [OK] SELECTED_TARGET 成功；设备 ProxyJump 未完成（NO_CONNECT）。

### Status

[OK] **Completed**

### Next Steps

- 需要更可靠的设备驱动方式；host 侧 ProxyJump 已由真实夹具覆盖。


## Session 160: 设备驱动：instrumentation 无障碍 UiDriver
<!-- trellis-session: v=2 fp=acd45674390fd2ed -->

**Date**: 2026-12-11
**Task**: 设备驱动：instrumentation 无障碍 UiDriver
**Branch**: `antitrust`

### Summary

用项目 instrumentation 基础设施替代 adb 坐标点击：新增 UiDriver 与 SshDeviceUiTest，修正三处问题，但最终步骤受设备并发占用影响未通过。

### Main Changes

- androidTest 新增 UiDriver（UiAutomation 节点遍历／点击／SET_TEXT）与 SshDeviceUiTest（参数化口令、启动 MainActivity、终端连接）。
- verification 记录方法、三次失败修正与并发占用证据；测试未接入套件。

### Git Commits

| Hash | Message |
|------|---------|
| `796afa0` | test(ctos): add an in-process accessibility ui driver |

### Testing

- [OK] FAIL 最终运行在 host picker 步骤失败；运行期间设备前台被哔哩哔哩占用。构建 :app:assembleReleaseAndroidTest 成功并安装。

### Status

[OK] **Completed**

### Next Steps

- 需要设备独占或明确协调后重跑；之后继续转发／ProxyJump 设备场景。


## Session 161: 设备驱动：失败屏幕诊断
<!-- trellis-session: v=2 fp=c2fb47645da9439e -->

**Date**: 2026-12-11
**Task**: 设备驱动：失败屏幕诊断
**Branch**: `antitrust`

### Summary

给 SshDeviceUiTest 的主机选择与终端等待加失败屏幕文本，便于区分并发干扰与逻辑错误；设备被其他应用占用，未重跑。

### Main Changes

- SshDeviceUiTest 的断言包含 driver.text()；:app:assembleReleaseAndroidTest 构建成功。

### Git Commits

| Hash | Message |
|------|---------|
| `82bd365` | test(ctos): report the screen when the device ui step fails |

### Testing

- [OK] BUILD OK；设备运行待独占时重跑。

### Status

[OK] **Completed**

### Next Steps

- 设备前台为 im.majo.mikufans.SettingsActivity，等无人占用后重跑 instrumentation。
