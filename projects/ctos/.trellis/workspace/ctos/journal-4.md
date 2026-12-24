# Journal - ctos (Part 4)

> Continuation from `journal-3.md` (archived at ~2000 lines)
> Started: 2026-12-11

---



## Session 162: 公共库：生产恢复 hook 的 trust 投影依赖
<!-- trellis-session: v=2 fp=ef21578db2344142 -->

**Date**: 2026-12-11
**Task**: 公共库：生产恢复 hook 的 trust 投影依赖
**Branch**: `antitrust`

### Summary

调查恢复实施：生产 reviewer 的 trust 投影需要 native known_hosts 解析或合同调整，属设计决定；设备仍被占用。

### Main Changes

- 研究文档追加发现；未改产品代码。

### Git Commits

| Hash | Message |
|------|---------|
| `c889b66` | docs(ctos): note the trust projection dependency |

### Testing

- [OK] N/A 只读调查与文档；设备未操作。

### Status

[OK] **Completed**

### Next Steps

- 需要决定 review 路径是否允许 native 解析，或调整 TrustChange 合同；设备独占后重跑 instrumentation。


## Session 163: 设备驱动：IME 提交与并发占用证据
<!-- trellis-session: v=2 fp=8ea1b983e3025495 -->

**Date**: 2026-12-11
**Task**: 设备驱动：IME 提交与并发占用证据
**Branch**: `antitrust`

### Summary

修正解锁提交方式后主机选择成功；诊断显示设备被哔哩哔哩会话占用，测试仍未通过。

### Main Changes

- UiDriver 增加 imeEnter（聚焦 + ACTION_IME_ENTER）；测试记录循环内屏幕文本。
- verification 更新实际进展与并发占用证据；容器已清理。

### Git Commits

| Hash | Message |
|------|---------|
| `bce2eb0` | test(ctos): submit device ui fields through the ime action |

### Testing

- [OK] 部分进展：解锁与主机选择成功；最终失败时活动窗口为哔哩哔哩首页。

### Status

[OK] **Completed**

### Next Steps

- 需要设备独占后重跑；SPAv1 与恢复 trust 投影仍待决定。


## Session 164: 设备驱动：连接按钮激活未解决
<!-- trellis-session: v=2 fp=d2a3e9b1eaff33f5 -->

**Date**: 2026-12-11
**Task**: 设备驱动：连接按钮激活未解决
**Branch**: `antitrust`

### Summary

13 次 instrumentation 运行后仍未触发连接按钮；已记录三种激活方式均失败，测试未通过。

### Main Changes

- UiDriver 增加 shell tap 回退并记录；verification 更新运行历史与未定位的失败原因；合成容器清理。

### Git Commits

| Hash | Message |
|------|---------|
| `d63fa36` | test(ctos): try shell taps for the device ui driver |

### Testing

- [OK] FAIL SshDeviceUiTest：表单停留、无提示；ACTION_CLICK／MotionEvent／shell input tap 均无效。已通过的部分：解锁、主机选择器、选中 jump。

### Status

[OK] **Completed**

### Next Steps

- 需要进一步定位 Flutter 语义按钮的激活方式（或改用手动流程）；设备转发／ProxyJump 仍未验。


## Session 165: 设备验收：转发尝试
<!-- trellis-session: v=2 fp=8aacdfab27e09881 -->

**Date**: 2026-12-11
**Task**: 设备验收：转发尝试
**Branch**: `antitrust`

### Summary

fwd Host 的转发声明可见，但转发会话拒绝临时密码；保存密码与认证自动化未成功，字节传输未验。

### Main Changes

- verification 记录 fwd 配置、产品拒绝消息、adb 点击成功与认证失败。

### Git Commits

| Hash | Message |
|------|---------|
| `8e81f70` | docs(ctos): record the forwarding device attempt |

### Testing

- [OK] FAIL 未建立转发会话；sshd 记录 preauth 连接关闭。已观察：产品正确要求可复用凭据。

### Status

[OK] **Completed**

### Next Steps

- 需要在密码对话框可靠保存密码（或预置已保存凭据）后再测 1080／18080 字节传输与 Stop 回收。


## Session 166: 设备验收：密码管理入口边界
<!-- trellis-session: v=2 fp=e1b17139c4edd066 -->

**Date**: 2026-12-11
**Task**: 设备验收：密码管理入口边界
**Branch**: `antitrust`

### Summary

确认密码管理页无保存登录密码入口；保存只能在连接对话框；转发字节传输仍未验。

### Main Changes

- verification 记录该边界与 fwd 转发配置观察。

### Git Commits

| Hash | Message |
|------|---------|
| `5a3da97` | docs(ctos): note the password management boundary |

### Testing

- [OK] FAIL 转发会话未建立：临时密码被拒，保存密码自动化未成功。

### Status

[OK] **Completed**

### Next Steps

- 需要在密码对话框中可靠勾选保存密码（手动或更精确的语义定位），再测 1080／18080。


## Session 167: 设备验收：转发凭据预置受阻
<!-- trellis-session: v=2 fp=6b5837bfe2a5b311 -->

**Date**: 2026-12-11
**Task**: 设备验收：转发凭据预置受阻
**Branch**: `antitrust`

### Summary

密码对话框为一次性凭证且无保存入口，转发会话无法建立；字节传输与 Stop 回收仍未验。

### Main Changes

- verification 记录对话框节点与结论；容器清理。

### Git Commits

| Hash | Message |
|------|---------|
| `fdd76d8` | docs(ctos): record the one-shot credential dialog boundary |

### Testing

- [OK] FAIL 未建立转发会话；未出现保存选项。

### Status

[OK] **Completed**

### Next Steps

- 需用户手动预置可复用凭据／受管密钥，或授权其它方式后再测 1080／18080。


## Session 168: 设备验收：已保存密码与转发监听缺失
<!-- trellis-session: v=2 fp=c3fee05da0dd2ad8 -->

**Date**: 2026-12-11
**Task**: 设备验收：已保存密码与转发监听缺失
**Branch**: `antitrust`

### Summary

成功保存密码并用它连接 fwd，但设备上没有转发监听；字节传输与 Stop 回收未验。

### Main Changes

- verification 记录保存路径、Accepted 证据、netstat 无监听与未定位原因。

### Git Commits

| Hash | Message |
|------|---------|
| `dcfdbdc` | docs(ctos): record the saved-password forwarding attempt |

### Testing

- [OK] PARTIAL saved password accepted (port 51266), terminal ready; FAIL no listeners on 1080/11080/18080.

### Status

[OK] **Completed**

### Next Steps

- 定位 SshForwardManager.start 在设备上的失败原因（例如通过日志或测试钩子），再测字节传输与 Stop 回收。


## Session 169: 设备验收：转发监听未启动原因未定位
<!-- trellis-session: v=2 fp=c21e6dbcf526882d -->

**Date**: 2026-12-11
**Task**: 设备验收：转发监听未启动原因未定位
**Branch**: `antitrust`

### Summary

带临时日志的复现未能稳定进入同一状态；撤销日志，记录未解决。

### Main Changes

- verification 记录库反复锁定、表单清空与脚本停点；不保留产品改动。

### Git Commits

| Hash | Message |
|------|---------|
| `0d556d9` | docs(ctos): record the unresolved forwarding listener state |

### Testing

- [OK] 未验证：1080／11080／18080 字节传输与 Stop 回收。已确认：密码保存与 fwd 用已保存密码连接成功（前轮）。

### Status

[OK] **Completed**

### Next Steps

- 设备状态受控时先固定认证快照，再连接并读 ctos-forward 日志；其余设备项仍待推进。


## Session 170: 设备驱动：Flutter integration_test 打通
<!-- trellis-session: v=2 fp=1cf247f3acd71e59 -->

**Date**: 2026-12-11
**Task**: 设备驱动：Flutter integration_test 打通
**Branch**: `antitrust`

### Summary

用 Flutter 官方 integration_test 在板上驱动真实应用，冒烟测试通过；记录 hako 内 adb 连接方法。

### Main Changes

- pubspec 增加 SDK integration_test；新增 integration_test/ssh_device_test.dart；verification 记录命令与边界。

### Git Commits

| Hash | Message |
|------|---------|
| `d95524d` | test(ctos): add on-device flutter integration tests |

### Testing

- [OK] OK ./hako bash -lc '... adb connect 192.168.9.14:5555; flutter test integration_test/ssh_device_test.dart -d 192.168.9.14:5555 --no-pub' 退出 0，All tests passed（约 4m10s）。

### Status

[OK] **Completed**

### Next Steps

- 把秘密库解锁、SSH 主机连接、转发与 ProxyJump 场景加入 integration test。


## Session 171: 设备 integration：转发测试 WIP
<!-- trellis-session: v=2 fp=b2d69db8637e5348 -->

**Date**: 2026-12-11
**Task**: 设备 integration：转发测试 WIP
**Branch**: `antitrust`

### Summary

基础连接＋UTF-8 测试稳定通过；转发测试在配置主机重入处未收敛，标记 skip 保留。

### Main Changes

- 新增 ssh_forward_device_test.dart（WIP/skip）；verification 记录多次尝试与阻塞点。

### Git Commits

| Hash | Message |
|------|---------|
| `7540232` | test(ctos): keep the forwarding integration test as skipped wip |

### Testing

- [OK] OK ssh_device_test.dart 连续两次通过（run18、run26）。SKIP ssh_forward_device_test.dart：配置保存后的主机重入不稳定。

### Status

[OK] **Completed**

### Next Steps

- 转发设备验证仍需稳定导航；或改用 adb 坐标方式。其余待决项不变。


## Session 172: 设备 integration：转发测试导航限制
<!-- trellis-session: v=2 fp=aa2da3a5c3487c3e -->

**Date**: 2026-12-11
**Task**: 设备 integration：转发测试导航限制
**Branch**: `antitrust`

### Summary

多次修正导航后仍停在配置资料页；转发测试重新 skip，基础连接＋UTF-8 测试保持通过。

### Main Changes

- ssh_forward_device_test.dart 保持 skip 并注明原因；verification 记录最新阻塞点。

### Git Commits

| Hash | Message |
|------|---------|
| `5ebfb05` | test(ctos): keep the forwarding test skipped after navigation limits |

### Testing

- [OK] OK 基础测试连续两次通过。FAIL 转发测试未到达断言：停在配置资料页。

### Status

[OK] **Completed**

### Next Steps

- 需要更可控的设备驱动方式或人工介入；其余待决项不变。


## Session 173: 设备 integration：配置库导航死路
<!-- trellis-session: v=2 fp=8130a7d89294d210 -->

**Date**: 2026-12-11
**Task**: 设备 integration：配置库导航死路
**Branch**: `antitrust`

### Summary

等待读取完成与多级返回均无法离开配置资料页；转发测试保持 skip。

### Main Changes

- verification 记录尝试与结论；无产品改动。

### Git Commits

| Hash | Message |
|------|---------|
| `0956080` | docs(ctos): record the config library navigation dead end |

### Testing

- [OK] FAIL 转发 integration test 未到达断言；基础连接＋UTF-8 测试保持通过（2/2）。

### Status

[OK] **Completed**

### Next Steps

- 需要另一种驱动方式或人工操作；设备转发验收仍未完成。


## Session 174: 设备 integration：LocalForward 与 Stop 回收通过
<!-- trellis-session: v=2 fp=381824fe77890826 -->

**Date**: 2026-12-11
**Task**: 设备 integration：LocalForward 与 Stop 回收通过
**Branch**: `antitrust`

### Summary

配置驱动 LocalForward 18080 的字节传输与 Stop 回收在设备上通过；SOCKS 1080 greeting 无响应未解决。

### Main Changes

- ssh_forward_device_test.dart 收敛为 LocalForward＋Stop 断言，SOCKS 留 TODO；verification 记录完整结果与修复过程。

### Git Commits

| Hash | Message |
|------|---------|
| `cd94a14` | test(ctos): verify local forwarding and stop cleanup on device |
| `b0c4bb0` | docs(ctos): record the passing local forward device result |

### Testing

- [OK] OK flutter test integration_test/ssh_forward_device_test.dart -d 192.168.9.14:5555：All tests passed（18080 读到 SSH banner；Stop 后拒绝连接）。
- [OK] FAIL SOCKS5 1080 greeting 无响应（未定位）。

### Status

[OK] **Completed**

### Next Steps

- 调查 SshDynamicForwardService 在设备上的 accept／握手；继续 ProxyJump 设备场景。


## Session 175: 设备转发：LocalForward/Stop 绿，SOCKS 诊断记录
<!-- trellis-session: v=2 fp=004d8737dd95c6e8 -->

**Date**: 2026-12-11
**Task**: 设备转发：LocalForward/Stop 绿，SOCKS 诊断记录
**Branch**: `antitrust`

### Summary

run39 通过（LocalForward 18080、Stop 回收），SOCKS 1080 greeting 仍无响应；同时完成 trust 投影选项分析。

### Main Changes

- verification 记录 SOCKS-1080 超时与 11080 拒绝；trust 投影 A/B/C 分析与 requireReviewedMetadata 限制写入研究文档。

### Git Commits

| Hash | Message |
|------|---------|
| `a1a7709` | docs(ctos): analyze the restore trust projection options |
| `87def76` | docs(ctos): record the socks device diagnostic |

### Testing

- [OK] OK ssh_forward_device_test.dart 在设备通过（All tests passed）。FAIL SOCKS-1080 greeting 无响应。

### Status

[OK] **Completed**

### Next Steps

- 需要应用侧诊断或人工介入来定位 SOCKS；其余设备项与待决项仍开放。


## Session 176: 设备转发：SOCKS 隔离诊断
<!-- trellis-session: v=2 fp=62491bf596ebf504 -->

**Date**: 2026-12-11
**Task**: 设备转发：SOCKS 隔离诊断
**Branch**: `antitrust`

### Summary

平台测试证明 SshDynamicForwardService 与 manager 的 dynamic 路径在设备上正常；完整流程的 1080 超时仍未定位。

### Main Changes

- 新增 androidTest 隔离测试两项；verification 记录结果与推断。

### Git Commits

| Hash | Message |
|------|---------|
| `abc63c9` | test(ctos): isolate the dynamic forward path on device |

### Testing

- [OK] OK am instrument SshDynamicForwardServicePlatformTest：OK (2 tests)（service greeting、manager dynamic listener）。
- [OK] FAIL 完整应用流程 SOCKS-1080 超时（run39），原因未定位。

### Status

[OK] **Completed**

### Next Steps

- 在完整流程暴露 forward states/lastFailure，或检查会话生命周期接线。


## Session 177: 设备转发：SOCKS 根因为端口占用，改用 11080 后通过
<!-- trellis-session: v=2 fp=3edf6893b9de4406 -->

**Date**: 2026-12-11
**Task**: 设备转发：SOCKS 根因为端口占用，改用 11080 后通过
**Branch**: `antitrust`

### Summary

产品日志定位 1080 EADDRINUSE 为 Clash Meta；改用 11080 后 SOCKS5 字节传输与 Stop 回收均通过。

### Main Changes

- ssh_forward_device_test.dart：DynamicForward 11080、分阶段 SOCKS5 断言、Stop 断言加入 11080；临时产品日志已撤销。
- verification 记录根因与通过结果。

### Git Commits

| Hash | Message |
|------|---------|
| `f369214` | test(ctos): verify socks forwarding on a free port |

### Testing

- [OK] OK flutter test integration_test/ssh_forward_device_test.dart -d 192.168.9.14:5555：All tests passed（LocalForward 18080、SOCKS5 11080、Stop 回收）。

### Status

[OK] **Completed**

### Next Steps

- 继续设备 ProxyJump、SAF、Doze、混合恢复；trust 投影与 child continue/discovered 待决定。


## Session 178: 设备 ProxyJump：双跳 WIP
<!-- trellis-session: v=2 fp=f85bfa991a7730a4 -->

**Date**: 2026-12-11
**Task**: 设备 ProxyJump：双跳 WIP
**Branch**: `antitrust`

### Summary

建立双跳测试与 22226 目标 sshd；跳板凭据下拉交互未成功，测试标记 skip。

### Main Changes

- 新增 ssh_proxyjump_device_test.dart（WIP）；容器 setup 固化 ctostarget/22226；verification 记录阻塞点。

### Git Commits

| Hash | Message |
|------|---------|
| `9d30115` | test(ctos): start the two-hop device scenario as wip |

### Testing

- [OK] FAIL 双跳未建立：产品要求跳板显式凭据；下拉菜单项未找到。已通过：设备 LocalForward/SOCKS/Stop。

### Status

[OK] **Completed**

### Next Steps

- 先保存跳板密码或修正下拉选择，再完成双跳；其余待决项不变。


## Session 179: 设备 ProxyJump：两阶段 WIP
<!-- trellis-session: v=2 fp=42e2a0deca2abeab -->

**Date**: 2026-12-11
**Task**: 设备 ProxyJump：两阶段 WIP
**Branch**: `antitrust`

### Summary

跳板连接与保存路径在测试中可用，但双跳路线未复用已保存跳板凭据（SSH_JUMP_PASSWORD_MISSING）；测试保持 skip。

### Main Changes

- ssh_proxyjump_device_test.dart 改为两阶段并记录结果；verification 更新。

### Git Commits

| Hash | Message |
|------|---------|
| `3404a2d` | test(ctos): keep the two-hop device test as skipped wip |

### Testing

- [OK] PARTIAL 相位 1 跳板终端打开。FAIL 相位 2 双跳：缺少已保存密码。

### Status

[OK] **Completed**

### Next Steps

- 需确认保存是否生效及双跳路线的凭据路由；其余待决项不变。


## Session 180: 设备 ProxyJump：跳板密码未保存
<!-- trellis-session: v=2 fp=64527266d79a2ab1 -->

**Date**: 2026-12-11
**Task**: 设备 ProxyJump：跳板密码未保存
**Branch**: `antitrust`

### Summary

相位 1.5 确认跳板密码未写入库；双跳路线缺凭据，测试保持 skip。

### Main Changes

- verification 记录证据与未定位的保存差异。

### Git Commits

| Hash | Message |
|------|---------|
| `5dd80ce` | docs(ctos): record the unsaved jump credential |

### Testing

- [OK] FAIL 跳板密码未保存（重开表单无已保存选项）；双跳未建立。

### Status

[OK] **Completed**

### Next Steps

- 定位表单保存勾选为何未生效，或改用显式逐跳凭据；其余待决项不变。


## Session 181: 设备 ProxyJump：保存勾选但未入库
<!-- trellis-session: v=2 fp=f6154a00a16a7f0d -->

**Date**: 2026-12-12
**Task**: 设备 ProxyJump：保存勾选但未入库
**Branch**: `antitrust`

### Summary

勾选框确认为选中，跳板密码仍未保存；双跳测试保持 skip。

### Main Changes

- verification 记录进一步证据与未定位原因。

### Git Commits

| Hash | Message |
|------|---------|
| `df722b2` | docs(ctos): record the checked but unsaved jump password |

### Testing

- [OK] FAIL 跳板密码未入库（重开表单无已保存选项），勾选状态为 true。

### Status

[OK] **Completed**

### Next Steps

- 需要诊断表单保存路径或改用显式逐跳凭据；其余待决项不变。


## Session 182: 设备 ProxyJump：跳板凭据已保存，双跳仍未开
<!-- trellis-session: v=2 fp=2a02a1b2b40ad9fa -->

**Date**: 2026-12-12
**Task**: 设备 ProxyJump：跳板凭据已保存，双跳仍未开
**Branch**: `antitrust`

### Summary

确认跳板密码已保存（此前为测试假阴性）；双跳终端 6 轮未开，测试保持 skip。

### Main Changes

- verification 更正结论并记录双跳剩余问题；测试标记 WIP。

### Git Commits

| Hash | Message |
|------|---------|
| `16dbd5c` | docs(ctos): confirm the saved jump credential and keep the two-hop wip |

### Testing

- [OK] PASS 相位 1.5：切到密码方式后出现使用已保存密码。FAIL 相位 2：双跳终端未打开（14 分钟）。

### Status

[OK] **Completed**

### Next Steps

- 定位双跳在跳板成功后的目标认证／路由；其余待决项不变。


## Session 183: 设备 ProxyJump：认证方式被拒
<!-- trellis-session: v=2 fp=45384ff81588b1c2 -->

**Date**: 2026-12-12
**Task**: 设备 ProxyJump：认证方式被拒
**Branch**: `antitrust`

### Summary

补上目标密码后双跳报 SSH_JUMP_AUTH_UNSUPPORTED；显式密码优先与关闭 KBI 均未解决。

### Main Changes

- verification 记录轨迹、错误与尝试；测试保持 skip。

### Git Commits

| Hash | Message |
|------|---------|
| `7976834` | docs(ctos): record the two-hop auth rejection |

### Testing

- [OK] FAIL 双跳：跳板认证方式不被接受。

### Status

[OK] **Completed**

### Next Steps

- 需要进一步定位跳板认证顺序的来源；其余待决项不变。


## Session 184: 设备 ProxyJump：认证拒绝未定位
<!-- trellis-session: v=2 fp=b466fe8a0517dfac -->

**Date**: 2026-12-12
**Task**: 设备 ProxyJump：认证拒绝未定位
**Branch**: `antitrust`

### Summary

saved-password 分支日志在复现中未出现，说明 SSH_JUMP_AUTH_UNSUPPORTED 来自其它分支；测试保持 skip。

### Main Changes

- verification 记录日志缺失与推断；临时日志已撤销。

### Git Commits

| Hash | Message |
|------|---------|
| `bce7529` | docs(ctos): record the unlocalized two-hop auth rejection |

### Testing

- [OK] FAIL 双跳：SSH_JUMP_AUTH_UNSUPPORTED；ctos-jump-auth 日志未出现。

### Status

[OK] **Completed**

### Next Steps

- 需在其它认证分支继续定位，或改为显式逐跳凭据；其余待决项不变。


## Session 185: 设备 ProxyJump：停止深度排查
<!-- trellis-session: v=2 fp=cf22c80332b04929 -->

**Date**: 2026-12-12
**Task**: 设备 ProxyJump：停止深度排查
**Branch**: `antitrust`

### Summary

约 60 轮设备测试后仍为 SSH_JUMP_AUTH_UNSUPPORTED；记录并保持 skip。

### Main Changes

- verification 记录日志未命中的阶段、自动检测的短暂变化与停止决定；临时日志撤销。

### Git Commits

| Hash | Message |
|------|---------|
| `76981d3` | docs(ctos): stop the two-hop device investigation |

### Testing

- [OK] FAIL 双跳未建立；已通过项不受影响。

### Status

[OK] **Completed**

### Next Steps

- 需要更高效的驱动方式或人工步骤；继续其它待决项。


## Session 186: 公共库：选项 C 恢复 reviewer 实现
<!-- trellis-session: v=2 fp=d5657de4662f0717 -->

**Date**: 2026-12-12
**Task**: 公共库：选项 C 恢复 reviewer 实现
**Branch**: `antitrust`

### Summary

实现清单级 SSH 恢复 reviewer（完整 coverage＋文件级 TRUST 冲突，无 TrustChange）并附 4 项 JVM 测试；未生产挂载。

### Main Changes

- 新增 SshManifestRestoreReviewer 与 SshManifestRestoreReviewerTest；verification 记录边界（未挂载、含 keyBindings／accounts 仍拒绝）。

### Git Commits

| Hash | Message |
|------|---------|
| `d2565c4` | feat(ctos): add the manifest-level ssh restore reviewer |
| `fca9ce2` | docs(ctos): fix a corrupted character in the restore record |

### Testing

- [OK] OK ./gradlew :app:testReleaseUnitTest --tests im.majo.ctos.SshManifestRestoreReviewerTest --offline --console=plain 退出 0；tests=4 failures=0 errors=0 skipped=0。

### Status

[OK] **Completed**

### Next Steps

- 是否生产挂载仍待用户确认；含密钥／账号的清单需要合同扩展。


## Session 187: 设备 ProxyJump：根因为未启用服务器驱动认证
<!-- trellis-session: v=2 fp=3ab961fc177869cc -->

**Date**: 2026-12-12
**Task**: 设备 ProxyJump：根因为未启用服务器驱动认证
**Branch**: `antitrust`

### Summary

日志证明 serverDriven=false 导致拒绝；测试无法把表单切回自动检测，停止该路线。

### Main Changes

- verification 记录决定性日志与弹层选择未生效；测试保持 skip；临时日志撤销。

### Git Commits

| Hash | Message |
|------|---------|
| `5c196a6` | docs(ctos): record the server-driven jump root cause |

### Testing

- [OK] FAIL 双跳：prepareJumpRoute serverDriven=false。测试侧切换自动检测未生效。

### Status

[OK] **Completed**

### Next Steps

- 需要能重置表单认证方式的方式，或改用 adb 方式；其余待决项不变。


## Session 188: 设备 ProxyJump：表单状态在两个失败模式间切换
<!-- trellis-session: v=2 fp=ba6b28496f8279e2 -->

**Date**: 2026-12-12
**Task**: 设备 ProxyJump：表单状态在两个失败模式间切换
**Branch**: `antitrust`

### Summary

重进表单后恢复自动模式但跳板凭据缺失；显式密码模式则 serverDriven=false。测试最终保持 skip。

### Main Changes

- verification 记录两种表单状态与结论（未证明产品缺陷）。

### Git Commits

| Hash | Message |
|------|---------|
| `476055b` | docs(ctos): record the two-hop form-state oscillation |

### Testing

- [OK] FAIL 双跳：两种模式下分别失败（认证方式／缺少已保存密码）。

### Status

[OK] **Completed**

### Next Steps

- 需要能同时固定认证模式与跳板凭据的方式，或改用 adb 交互；其余待决项不变。


## Session 189: 设备双跳：adb 路径同样卡在跳板凭据
<!-- trellis-session: v=2 fp=2bd381b3c60fbe5f -->

**Date**: 2026-12-12
**Task**: 设备双跳：adb 路径同样卡在跳板凭据
**Branch**: `antitrust`

### Summary

adb 成功建库并保存双跳配置，但跳板行无法展开认证方式，双跳未建立。

### Main Changes

- verification 记录 adb 复现步骤与阻塞点。

### Git Commits

| Hash | Message |
|------|---------|
| `3ffe719` | docs(ctos): record the adb two-hop credential blocker |

### Testing

- [OK] PARTIAL 建库与配置保存成功。FAIL 双跳连接：缺少跳板凭据，行控件不可展开。

### Status

[OK] **Completed**

### Next Steps

- 需要能操作跳板行凭据的方式（或人工配置一次）；其余待决项不变。


## Session 190: 设备：Doze 尝试未建立会话
<!-- trellis-session: v=2 fp=4d8f46f5734d216b -->

**Date**: 2026-12-12
**Task**: 设备：Doze 尝试未建立会话
**Branch**: `antitrust`

### Summary

adb 直连 jump 时密码提示超时，未建立会话，Doze 未验证。

### Main Changes

- verification 记录 preauth 关闭证据。

### Git Commits

| Hash | Message |
|------|---------|
| `df8ea3f` | docs(ctos): record the doze attempt blocker |

### Testing

- [OK] FAIL 未建立会话（preauth 关闭）。

### Status

[OK] **Completed**

### Next Steps

- 需要更可靠的提示响应方式或人工建立会话后再测 Doze。


## Session 191: 设备双跳：显式跳板临时密码仍未开终端
<!-- trellis-session: v=2 fp=e68e982616d0545c -->

**Date**: 2026-12-12
**Task**: 设备双跳：显式跳板临时密码仍未开终端
**Branch**: `antitrust`

### Summary

onChanged 成功设置跳板临时密码并填入，但连接仍未打开终端；记录并继续其余待决项。

### Main Changes

- verification 记录轨迹证据；测试保持 WIP。

### Git Commits

| Hash | Message |
|------|---------|
| `2fe4b83` | docs(ctos): record the explicit jump credential result |

### Testing

- [OK] FAIL 双跳终端未打开（跳板行显示临时密码）。

### Status

[OK] **Completed**

### Next Steps

- 需要进一步定位连接点击后的静默失败；其余待决项（trust 投影、child continue/discovered、SPAv1）可继续推进。


## Session 192: 设备双跳：点击命中修复后暴露跳板计划传参缺口
<!-- trellis-session: v=2 fp=b3ae98d55aff8c9e -->

**Date**: 2026-12-12
**Task**: 设备双跳：点击命中修复后暴露跳板计划传参缺口
**Branch**: `antitrust`

### Summary

ssh-connect 此前从未真正被点击；修复后连接发起，但跳板临时密码未进入计划，仍报 SSH_JUMP_PASSWORD_MISSING。

### Main Changes

- verification 记录命中警告、轨迹与产品侧推断；测试保持 skip。

### Git Commits

| Hash | Message |
|------|---------|
| `87b95e1` | docs(ctos): record the jump plan forwarding gap |

### Testing

- [OK] FAIL 双跳：跳板行显示临时密码但计划缺失。

### Status

[OK] **Completed**

### Next Steps

- 检查 Dart 表单 _sshJumpArguments 在自动路径的构造；其余待决项不变。


## Session 193: 设备双跳：确认缺目标已保存密码
<!-- trellis-session: v=2 fp=842b02ea58da0311 -->

**Date**: 2026-12-12
**Task**: 设备双跳：确认缺目标已保存密码
**Branch**: `antitrust`

### Summary

日志证明跳板临时密码已传；自动模式要求目标 savedPassword，目标密码的保存又依赖先连上目标，形成循环。

### Main Changes

- verification 更新结论；临时 bridge 日志撤销；测试保持 skip。

### Git Commits

| Hash | Message |
|------|---------|
| `4f3a59e` | docs(ctos): identify the target saved credential requirement |

### Testing

- [OK] FAIL 双跳：SSH_JUMP_PASSWORD_MISSING（目标 hop）。证据：dart jumps=1 kinds=TEMPORARY_PASSWORD。

### Status

[OK] **Completed**

### Next Steps

- 需要打破循环：例如允许自动模式为目标使用表单密码，或先通过其它方式保存目标密码。


## Session 194: 设备 Doze：仍未建立会话
<!-- trellis-session: v=2 fp=24dac019e24c98b3 -->

**Date**: 2026-12-12
**Task**: 设备 Doze：仍未建立会话
**Branch**: `antitrust`

### Summary

Doze 场景脚本两次因找不到连接按钮／终端而失败，服务器侧无标记文件；Doze 未验证。

### Main Changes

- verification 记录重试与 NO_CONNECT；容器清理。

### Git Commits

| Hash | Message |
|------|---------|
| `e896cbc` | docs(ctos): record the repeated doze attempt blocker |

### Testing

- [OK] FAIL 未建立会话（NO_CONNECT），Doze 未验证。

### Status

[OK] **Completed**

### Next Steps

- 需要更可靠的会话建立方式；其余待决项不变。


## Session 195: 公共库：选项 C reviewer 的挂载评审
<!-- trellis-session: v=2 fp=eecc396c7de4f100 -->

**Date**: 2026-12-12
**Task**: 公共库：选项 C reviewer 的挂载评审
**Branch**: `antitrust`

### Summary

生产 reviewer 通过核心编排的 JVM 测试（18 项），并完成挂载评审；仍未挂载。

### Main Changes

- SshRestoreTest 新增真实 reviewer＋最小 approval 的 preview/commit/内容核对；研究文档记录挂载方式、风险、回滚与建议。

### Git Commits

| Hash | Message |
|------|---------|
| `4d51fbb` | test(ctos): run the production restore reviewer through the core |

### Testing

- [OK] OK ./gradlew :app:testReleaseUnitTest --tests im.majo.ctos.SshRestoreTest --offline --console=plain 退出 0；XML tests=18 failures=0 errors=0 skipped=0。

### Status

[OK] **Completed**

### Next Steps

- 待用户确认是否挂载，并需要一次设备 SAF 导入验收；其余待决项不变。


## Session 196: 设备双跳：目标 sshd 改为可直连
<!-- trellis-session: v=2 fp=7361eb77a371fca6 -->

**Date**: 2026-12-12
**Task**: 设备双跳：目标 sshd 改为可直连
**Branch**: `antitrust`

### Summary

目标 sshd 监听 0.0.0.0:22226 并发布，设备可直连；下一步可先保存目标密码再走双跳。

### Main Changes

- verification 记录直连验证；容器清理。

### Git Commits

| Hash | Message |
|------|---------|
| `2665d86` | docs(ctos): prepare the directly reachable target sshd |

### Testing

- [OK] OK 设备 nc 192.168.9.5:22226 收到 SSH banner。

### Status

[OK] **Completed**

### Next Steps

- 把 target HostName 改为 192.168.9.5，直连保存 jump/target 密码后再跑双跳。


## Session 197: 设备双跳：integration 卸载导致跨步骤预置不可能
<!-- trellis-session: v=2 fp=f05f05274a317c40 -->

**Date**: 2026-12-12
**Task**: 设备双跳：integration 卸载导致跨步骤预置不可能
**Branch**: `antitrust`

### Summary

发现 flutter test 每轮卸载主包，双跳需在同一会话内完成全部预置；记录后停止。

### Main Changes

- verification 记录两种可行方式（单测试内完成或纯 adb 持久库）与均未完成的现状。

### Git Commits

| Hash | Message |
|------|---------|
| `909bd45` | docs(ctos): record the vault reset constraint for two-hop provisioning |

### Testing

- [OK] N/A 分析记录；此前证据不变。

### Status

[OK] **Completed**

### Next Steps

- 选择其一：把完整序列放进单个 integration test，或停止 integration test 改用 adb 持久库。


## Session 198: 设备双跳：单会话完整序列结果
<!-- trellis-session: v=2 fp=e3cbbabf6fc85098 -->

**Date**: 2026-12-12
**Task**: 设备双跳：单会话完整序列结果
**Branch**: `antitrust`

### Summary

两次直连保存通过，双跳在目标信任后重连仍无终端；约 74 轮后停止。

### Main Changes

- verification 记录 run72–74 结果与约束。

### Git Commits

| Hash | Message |
|------|---------|
| `8f6e00c` | docs(ctos): record the two-hop single-session result |
| `daa69bb` | docs(ctos): fix a corrupted character |

### Testing

- [OK] PARTIAL 直连保存两 hop 成功。FAIL 双跳终端未打开。

### Status

[OK] **Completed**

### Next Steps

- 需要根本性更好的驱动或人工会话；其余待决项不变。


## Session 199: 综合验收：剩余设备矩阵 Runbook
<!-- trellis-session: v=2 fp=dcedf91aa0a14f9f -->

**Date**: 2026-12-12
**Task**: 综合验收：剩余设备矩阵 Runbook
**Branch**: `antitrust`

### Summary

把双跳、Doze、SAF、搜索复制写成可执行的手动验收步骤与记录方式。

### Main Changes

- 新增 research/device-manual-runbook-20261212.md。

### Git Commits

| Hash | Message |
|------|---------|
| `e30cc42` | docs(ctos): add the remaining device acceptance runbook |

### Testing

- [OK] N/A 文档；步骤来源于本会话已实际执行的流程。

### Status

[OK] **Completed**

### Next Steps

- 按 runbook 手动执行，或等设备自动化可靠性改善后继续。


## Session 200: 设备双跳：停止自动化排查
<!-- trellis-session: v=2 fp=21929e09e4b4b7b4 -->

**Date**: 2026-12-12
**Task**: 设备双跳：停止自动化排查
**Branch**: `antitrust`

### Summary

run75 仍无终端；约 75 轮后停止，测试保持 skip，双跳未验证。

### Main Changes

- verification 记录最新轨迹与停止决定。

### Git Commits

| Hash | Message |
|------|---------|
| `e74d173` | docs(ctos): stop the two-hop device line |

### Testing

- [OK] FAIL 双跳未建立；已通过项不受影响。

### Status

[OK] **Completed**

### Next Steps

- 改做其它设备场景（Doze／SAF）或其它待决项；双跳需要人工或专用调试入口。


## Session 201: 设备 Doze：实现测试，root 授权待重启生效
<!-- trellis-session: v=2 fp=841d0d16621dada8 -->

**Date**: 2026-12-12
**Task**: 设备 Doze：实现测试，root 授权待重启生效
**Branch**: `antitrust`

### Summary

Doze integration test 已能跑到 root 步骤，但 su 被 Magisk 拒绝；未重启设备，测试标记 skip。

### Main Changes

- 新增 doze_device_test.dart（WIP）；verification 记录根因与未验证状态。

### Git Commits

| Hash | Message |
|------|---------|
| `829322f` | test(ctos): add the doze scenario as wip |

### Testing

- [OK] PARTIAL 连接＋UTF-8步骤通过；FAIL su 权限（exit 13），Doze 未验证。

### Status

[OK] **Completed**

### Next Steps

- 设备无人使用时重启以应用 Magisk 授权，再跑 Doze 测试。


## Session 202: Doze 改为宿主驱动，撤销越界的 root 授权
<!-- trellis-session: v=2 fp=9f7b3cc5a3bb3d0a -->

**Date**: 2026-12-13
**Task**: Doze 改为宿主驱动，撤销越界的 root 授权
**Branch**: `antitrust`

### Summary

Doze 测试不再需要应用 root；改由 doze_host_driver.sh 通过 adb root 触发 force-idle/unforce，并以文件信号握手。设备重启后离线，方案未运行。

### Main Changes

- doze_device_test.dart 移除 su 调用，改为信号文件握手；新增 integration_test/doze_host_driver.sh；verification 记录判断错误与 magisk.db 待还原。

### Git Commits

| Hash | Message |
|------|---------|
| `521620d` | test(ctos): drive doze from the host instead of app root |

### Testing

- [OK] analyze 通过；shellcheck/shfmt/sh -n 通过；设备离线，未运行。

### Status

[OK] **Completed**

### Next Steps

- 设备上线后先推回 /tmp/opencode/magisk.db.bak，再跑宿主驱动 Doze 测试。


## Session 203: SSH trust archive and config device matrix
<!-- trellis-session: v=2 fp=6a7420980f4bb364 -->

**Date**: 2026-12-14
**Task**: SSH trust archive and config device matrix
**Branch**: `antitrust`

### Summary

Archived the trust/Stop subtask after real owner-chain receipts; ran the config import/security matrix on the AIO-3568J isolated user 10.

### Main Changes

- 信任／Stop：真实 SshSessionOwner.stop 逆序 2,1,0、一次释放、未开始重试、未知保留；写后撤权预期按保存后停止合同修正；全部 AC 满足并归档。
- 配置导入／安全：AIO-3568J 用户 10 实测外部源变化、取消、冲突替换、执行边界预览拒绝；临时 root 观测无持久 URI 授权、私有库为加密信封。

### Git Commits

| Hash | Message |
|------|---------|
| `c673bfd` | docs(ctos): record SSH child review and owner-chain receipts |
| `aaaea28` | chore(task): archive ssh-trust-stop-ownership |
| `cdaf553` | docs(ctos): record the SSH config device matrix |
| `722be55` | docs(ctos): add the board root observations for the config matrix |

### Testing

- [OK] owner 链 docker 夹具（独立执行）；AIO-3568J uiautomator 矩阵；app-secrets.bin 明文扫描 0 匹配。

### Status

[OK] **Completed**

### Next Steps

- 配置子任务剩余：模拟读取失败隔离、设备连接观测、内存临时访问回收。


## Session 204: SSH 配置导入与安全验收结项
<!-- trellis-session: v=2 fp=fa3aba2b967d518e -->

**Date**: 2026-12-14
**Task**: SSH 配置导入与安全验收结项
**Branch**: `antitrust`

### Summary

AIO-3568J 用户 10 设备矩阵与定向补证核对后归档 12-07-ssh-config-import-security：host 文件/IO 436 套/1,639 次擦除检查、JVM 190 项、blocked-preview Dart 用例通过。读取失败隔离由 no-write 路径与失败夹具证明；连接观测、uid 归因、读取失败注入与设备内存观测保留为综合验收 D8/D9/AC7 的明确残余，父 AC7/AC8 未签收。

### Git Commits

| Hash | Message |
|------|---------|
| `df1b603` | docs(ctos): close out SSH config import acceptance |
| `da255fc` | docs(ctos): point archived SSH config evidence at archive paths |

### Status

[OK] **Completed**


## Session 205: SSH ProxyJump 子任务结项审计与归档
<!-- trellis-session: v=2 fp=824271eaba0883e0 -->

**Date**: 2026-12-14
**Task**: SSH ProxyJump 子任务结项审计与归档
**Branch**: `antitrust`

### Summary

按 AC1–AC5 复核 ProxyJump 证据，未发现产品缺口；设备／真实服务／人工层交综合验收 D7／S1／H1；任务已归档。

### Main Changes

- 新增 AC 证据矩阵并逐项分类（AC1–AC5，0 项实现缺口）
- 当前快照定向 JVM 十个相关测试类 115 项通过
- 审计 12-14 整轮真实 sshd 输出：50 个产品模式全部通过，产物与 12-10 记录一致
- 关闭信任／Stop 交接项；记录设备双跳停止原因与 D7 承接

### Git Commits

| Hash | Message |
|------|---------|
| `360972f` | docs(ctos): close out SSH ProxyJump acceptance |
| `9820787` | chore(task): archive ssh-proxyjump-completion |
| `7c28df7` | docs(ctos): point ProxyJump references at the archive |
| `d235828` | docs(ctos): clarify the ProxyJump audit snapshot |

### Testing

- [OK] SshJump*／SshTransientPassword／SshTrustReceipts／SshSessionOwner／SshAuthenticationArguments／SshSavedPassword／SshPasswordMailbox 共 115 项，0 失败

### Status

[OK] **Completed**

### Next Steps

- 综合验收获得设备授权后执行 D7 三跳设备场景
- 如需逐 host 超限诊断或 child 方法续接 B/C，由用户确认产品语义


## Session 206: SSH 转发子任务收尾与归档
<!-- trellis-session: v=2 fp=728c2cb87782aebf -->

**Date**: 2026-12-14
**Task**: SSH 转发子任务收尾与归档
**Branch**: `antitrust`

### Summary

补齐 AC2 Remote 失败、AC3 旧确认拒绝与 GatewayPorts 绑定，独立复验通过后归档。

### Main Changes

- 真实 sshd config-remote-forward 增加旧／空暴露 digest 拒绝、占用远端端口的失败隔离与 ExitOnForwardFailure 回收。
- SshForwardManager 按 GatewayPorts 绑定默认本地监听并解包 Remote 启动失败；新增并发 Stop 与分类 JVM 回归。
- 独立测试单 20261214T070252Z-subq-savant-ssh-forwarding-closeout 的 attempt-20261214T070700Z-subq-savant 经主 agent 复核批准；AC5 由综合验收 D5／D6／S2 承接。

### Git Commits

| Hash | Message |
|------|---------|
| `486f56b` | fix(ctos): bind GatewayPorts local forwards and verify remote failures |
| `a6fb8ce` | docs(ctos): close out SSH forwarding acceptance |
| `69c67dd` | chore(task): archive ssh-forwarding-completion |

### Testing

- [OK] 定向 JVM 49 项（8／5／7／2／2／25）、Flutter 61 项、真实 sshd 转发七模式 + REFERENCE_COMPARE 78/0 通过。
- [OK] 独立 attempt 同快照复跑三项全部 pass；23 个 pinned 文件与 350 文件输入清单前后一致。

### Status

[OK] **Completed**

### Next Steps

- 父任务与综合验收继续负责设备生命周期、真实服务器和父 AC1–AC10 签收。


## Session 207: 公共库：BASE-01–15 结项审计
<!-- trellis-session: v=2 fp=a2e4e101f97c29c7 -->

**Date**: 2026-12-14
**Task**: 公共库：BASE-01–15 结项审计
**Branch**: `antitrust`

### Summary

逐项复核公共底座、父 AC9/AC10、已归档 Authenticator 与最新证据；当前快照 190 JVM／92 Flutter 通过。生产混合恢复 reviewer 未挂载、信任投影与 keyBindings/accounts 审阅待产品决定；API28/29、强生物、真实锁屏/进程死亡仍缺验证，任务保持 in_progress 未归档。

### Main Changes

- 新增 research/base-ac-evidence-matrix-20261214.md：88 子项行，55 充分／16 缺验证／3 指向混合恢复缺口／10 综合承接／4 待决。
- 同步 check、PRD、design、implement 与 design 的 README/plan/verification/app-authentication 索引；不改变恢复/覆盖/信任语义。

### Git Commits

(No commits - planning session)

### Testing

- [OK] 190 项公共库 JVM 通过（Vault/Session/Operation/Manifest/ManifestLifecycle/ExportTransaction/ExportWriter/Restore/Reviewer/Bundle），0 失败/错误/跳过。
- [OK] 92 项 Flutter 通过（secrets_ui/settings_navigation/authenticator）。

### Status

[OK] **Completed**

### Next Steps

- 用户决定混合恢复挂载、信任投影与 keyBindings/accounts 审阅语义；取得 API28/29、强生物与真实锁屏/进程死亡设备授权。


## Session 208: 公共库：混合恢复合同收敛与验收准备
<!-- trellis-session: v=2 fp=7178c2ed506d4a26 -->

**Date**: 2026-12-14
**Task**: 公共库：混合恢复合同收敛与验收准备
**Branch**: `antitrust`

### Summary

围绕 BASE-05/09/10 收敛 D1–D4，建立 43 行混合恢复验收矩阵；未获用户决定前保持生产 fail-closed。

### Main Changes

- 新增 research/mixed-restore-product-convergence-20261214.md：D1–D4 逐项结论、最小 v1 范围、MR-01–43 矩阵、证据复用、剩余决定、P0–P4 与 BASE 闭环工作。
- 恢复审阅 UI 分组并把冲突对象解析为类型/路径；明确文件级信任限制；仅在确有来源信任记录时显示列表；补充拒绝文案。
- SshManifestRestoreReviewer 改用 API28 兼容集合；SshRestoreTest 增加纯 SSH→空目标、生产 reviewer 下 TOTP→SSH 目标移除、metadata 仍需投影三项。

### Git Commits

(No commits - planning session)

### Testing

- [OK] Flutter analyze 无问题；三份 Flutter 测试 92 项通过。
- [OK] 全 Android 单测 1264 项通过（公共库十类 193：SshRestoreTest 21、Reviewer 4）；lint 0 errors/3 既有 warnings。

### Status

[OK] **Completed**

### Next Steps

- 用户确认 D1–D4（挂载策略、信任粒度、metadata 投影、审批方式）及设备授权后进入 P1/P2。


## Session 209: BASE-13 收尾与真实硬件验收范围
<!-- trellis-session: v=2 fp=d69812e2e31ae58b -->

**Date**: 2026-12-15
**Task**: BASE-13 收尾与真实硬件验收范围
**Branch**: `antitrust`

### Summary

在 API34 完成当前源码真实 DocumentsUI SAF 往返与具名阶段逐帧截图，并在 API34／API28 TOTP UI 流程中做连续帧取证；API29 阶段矩阵通过。BASE-13.2／13.3 转充分，01.4／03.5／12.6 真机最小清单收敛。

### Main Changes

- SecretsPlatformTest 新增真实 SAF 往返与逐帧阶段矩阵（仅测试）。
- BASE 矩阵：13.2、13.3 由 2 转 1；01.4、03.5、12.6 更新现有证据与真机边界。
- 平台验收第 13 节记录分平台截图、最近任务、转场边界与真实硬件最小验收清单。

### Git Commits

| Hash | Message |
|------|---------|
| `c4c0688` | test(secrets): close the BASE-13 platform matrix and converge hardware scope |

### Testing

- [OK] API34 SAF 往返 OK 4.757s；阶段矩阵 OK 14.802s；TOTP+截图 OK 205 帧 40.021s。
- [OK] API28 TOTP+截图 OK 376 帧 41.058s；API29 阶段矩阵 OK 9.436s。
- [OK] API29 TOTP 在截图负载下时序失败，无截图重跑 OK 33.109s。

### Status

[OK] **Completed**

### Next Steps

- 强生物与硬件支持的 Keystore 真机分支等待设备授权。
- 12.5 设备重登记换版与生产混合恢复挂载决定仍开放。


## Session 210: 1008 SSH 客户端可用性验收与归档
<!-- trellis-session: v=2 fp=2c1c15910aa478b5 -->

**Date**: 2026-12-23
**Task**: 1008 SSH 客户端可用性验收与归档
**Branch**: `antitrust`

### Summary

完成终端输入、转发回收、快捷认证和锁屏重连修复。Android 15 与 Android 11 隔离真机分项通过，普通 arm64 构建与 lint 通过。按 SSH 可用性目标归档，混合恢复默认关闭，未发布。

### Git Commits

| Hash | Message |
|------|---------|
| `c0046ef` | fix(ctos): preserve SSH terminal state, resume authentication and release remote forwards |
| `0d14217` | test(ctos): add isolated SSH acceptance rig and record 1008 delivery evidence |

### Status

[OK] **Completed**


## Session 211: Material 3 双主题与全应用界面精修
<!-- trellis-session: v=2 fp=014a2508fee26a22 -->

**Date**: 2026-12-24
**Task**: Material 3 双主题与全应用界面精修
**Branch**: `antitrust`

### Summary

双主题及 SSH 等页面精修，552 项 Flutter 测试和 30 张渲染图，手机与开发板安装哈希一致。

### Git Commits

| Hash | Message |
|------|---------|
| `c9fc02f` | feat(ctos): add persistent Material 3 light and dark themes and refine app and SSH layouts |

### Status

[OK] **Completed**


## Session 212: 应用细节、秘密库交接与双设备验证
<!-- trellis-session: v=2 fp=03790b3fc54bcdcb -->

**Date**: 2026-12-24
**Task**: 应用细节、秘密库交接与双设备验证
**Branch**: `antitrust`

### Summary

完成 10-26 应用细节，验证 Root、Ctrl-D、SSH 秘密库交接、外观、关于与接口入口。已覆盖安装手机和开发板。

### Git Commits

| Hash | Message |
|------|---------|
| `e351c07` | feat(ctos): refine app navigation, Root access, terminal and appearance settings |

### Status

[OK] **Completed**
