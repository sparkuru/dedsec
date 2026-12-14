# SSH 配置转发完善与验收

## Goal

完成 1008 父任务 R6 / AC3、AC6 中的配置驱动 TCP 转发，使转发行为、暴露确认和关闭结果可按真实会话验收。

## Background

截至 2026-12-07，LocalForward、SOCKS5 DynamicForward 和固定目标 RemoteForward 已有产品接线；隔离真实 sshd 及开发板分别验证了配置驱动的本地／动态转发，RemoteForward 的产品路径、外部可达性与设备生命周期尚未完整验证。证据及版本边界见 [转发设备记录](../../../design/verification.md#20261207-ssh-forward-device) 和 [产品接线](../../../design/ssh-terminal.md)。当前 [动态转发实现](../../../android/app/src/main/java/im/majo/ctos/SshDynamicForwardService.java) 只接受 SOCKS5；并发握手与 Stop 的清理疑点来自静态阅读，尚未复现。

## Requirements

- 按父任务保留 LocalForward、固定目标 RemoteForward、SOCKS4/5 DynamicForward、多条／重复声明、IPv4/IPv6、ExitOnForwardFailure 及会话 Stop 契约；不得把登录成功视为转发成功。
- 默认请求 loopback；非 loopback／通配或远端监听按实际暴露范围在连接前确认，确认绑定本次请求及不可变有效配置，拒绝、取消或配置变化不得复用许可。
- 保留已选可复用凭据策略：转发会话使用已保存密码、已保存私钥口令或无口令受管私钥；临时秘密和 KBI 继续按现有合同拒绝，除非用户另行改变决策。
- 跟 [信任与 Stop 子任务](../12-07-ssh-trust-stop-ownership/prd.md) 协调所有权；本任务负责转发 listener、并发 socket／channel 与转发状态的完整行为。

## Acceptance Criteria

- [x] 配置声明的 LocalForward、固定目标 RemoteForward 与 SOCKS4/5 DynamicForward 能在隔离真实 sshd 上双向传输；覆盖多条／重复声明及适用 IPv4/IPv6。
- [x] 监听冲突、服务器拒绝、目的地不可达和 `ExitOnForwardFailure` yes/no 的结果与资源回收符合父任务合同。
- [x] 非 loopback／通配和远端服务器决定范围的展示、确认、拒绝、取消、配置变化与旧确认隔离可验证；不虚报远端监听范围。
- [x] 确定性核对并发未完成 SOCKS 握手、活动通道、Stop 和关闭竞态；所有属于本会话的 listener、socket、channel 与 worker 按合同回收。先验证静态疑点，失败时再修复，不预断为已复现缺陷。
- [x] 页面重建、后台和 Stop 不重复监听；相关 Android 生命周期结果交由 [综合验收](../12-07-ssh-terminal-final-acceptance/prd.md) 汇总。
- [x] 保留受测源码、设备／夹具与产物身份；Codex 发起的产品测试按交接约定独立执行及审核，未覆盖项和历史证据边界如实记录。

2026-12-14 结项：AC1–AC4、AC6 已由定向回归与独立 attempt 闭合；AC5 由[综合验收设备计划](../12-07-ssh-terminal-final-acceptance/research/device-acceptance-plan-20261210.md) D5／D6／S2 承接。逐项证据见 [AC 证据矩阵](research/ac-evidence-matrix-20261214.md)。

## Out of Scope

不引入独立转发管理界面、SSH agent、远端动态转发、streamlocal 或绕过凭据／主机信任的后台认证。设备、真实账号与外部服务操作仍须当前授权。
