# SSH 终端综合验收设计边界

本任务不替代父任务的需求或签收决定。需求以 [父 PRD](../10-08-ssh-terminal/prd.md) 为准；设备与测试交接以 [测试交接设计](../../../design/agent-test-handoff.md) 和 [测试管理](../../../design/codex-test-management.md) 为准。

- 依赖：转发、ProxyJump、信任／Stop、配置导入和 [公共认证底座](../10-08-app-authentication/prd.md) 各自产出可审核结果；各子任务可独立推进，本任务最终综合验收依赖这些结果。
- 建立 AC → 场景 → 执行方／快照／产物 → 结果／限制 → 审核的可追溯映射；失败、阻塞与不确定均保留。
- 应用、真实 SSH 服务、Android 生命周期和跨设备混合备份必须按实际执行边界分层；不将 host JNI、模拟器或旧 APK 结果冒充目标设备／新 APK。
- 不自动更改受测设备、真实账户或生产库；需要时按当次授权和已有项目约定选择隔离环境并记录清理结果。

## 2026-12-10 AC 矩阵初版

- [AC1–AC10 映射](research/ac-matrix-20261210.md) 按环境分层（H-JVM／H-JNI／DEV／SRV／HUM）记录场景、证据、结果和缺口。
- 当前无 AC 可标记父任务通过；主要阻塞为设备／服务器授权、真实 SAF、Doze／Service owner、混合备份恢复与 child hop 非密码效果模型。
