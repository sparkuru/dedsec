# 转发子任务执行计划

执行时直接读取 [父 PRD](../10-08-ssh-terminal/prd.md) 的 Requirements／Acceptance Criteria、[ssh-native.md](../../spec/backend/ssh-native.md) 适用段落和 [验证记录](../../../design/verification.md) 对应验证节；这些长文件不能依赖截断的上下文注入。

- [x] 开始实现前复核父 PRD、现有代码、已批准凭据／暴露策略和该任务规划；记录已覆盖及尚缺范围。
- [x] 补齐 SOCKS4（同监听器 SOCKS4/4a/5 分派、BIND 拒绝、4a 域名），Local/Dynamic/Remote 的配置、结果与 Stop 路径保持原合同；真实 sshd 已用产品路径覆盖 SOCKS5+SOCKS4。
- [x] 确定性核实并处理并发握手／关闭疑点：两服务改为关闭全部活动 socket/channel，未完成握手在 Stop 时解阻；与信任及 Stop 子任务的共同 owner 交界仍按各自合同保持。
- [x] 真实 sshd 覆盖重复声明、IPv4／IPv6 loopback 与监听冲突：`config-forward-duplicate` 验证相同声明合并、`[::1]` 转发、`ExitOnForwardFailure` 否/是及 Stop 回收；绑定失败泄漏的未绑定 `ServerSocket` 已修复。非 loopback 暴露的真实外部可达性仍待授权环境。
- [x] 真实 sshd 覆盖服务器拒绝与目的地不可达：`config-forward-failures` 验证单通道失败被关闭且不产生 banner，manager 记录 `SSH_FORWARD_OPEN`，listener 继续存活；`failureDetail` 现保留稳定错误码。
- [x] 真实 sshd 覆盖配置驱动固定端口 RemoteForward：`config-remote-forward` 验证曝光确认、服务器监听、真实 banner 与 Stop；修复 native 在固定端口成功回复上错误读取分配端口的缺陷。
- [x] 与综合验收协调真实 Android 后台、重建、锁屏和通知 Stop 场景，记录受测快照和当前授权。已写入[综合验收设备计划](../12-07-ssh-terminal-final-acceptance/research/device-acceptance-plan-20261210.md) D5／D6／S2，由该任务在当次授权下执行；本子任务不重复设备矩阵。
- [x] 必要产品测试按项目约定独立审核；更新 design 与任务状态。测试单 `20261214T070252Z-subq-savant-ssh-forwarding-closeout` 的 `attempt-20261214T070700Z-subq-savant` 在固定快照 `486f56b` 三项全部 pass，主 agent 复核后批准；[design](design.md) 与 [AC 矩阵](research/ac-evidence-matrix-20261214.md) 已更新。
