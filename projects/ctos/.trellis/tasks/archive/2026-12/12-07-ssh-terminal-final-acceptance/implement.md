# SSH 终端综合验收执行计划

2026-12-23 按用户确认的 SSH 功能可用目标结项。[最终验收及保留限制](../../../../../design/verification.md#20261223-1008-close) 为归档依据。以下为原始要求与历史审核，未验证项保留原状态。

2026-12-23 [xagapro 独立候选与分项证据](../../../../../design/verification.md#20261223-xagapro)。修复候选 edc360fb… 同轮 36 项通过，转发 JVM 24 项通过。两跳、回环三类转发及混合恢复后登录通过。后续 [前台与设备凭据验证](../../../../../design/verification.md#20261223-xagapro-ui) 覆盖 1008-xaga-rig、1008-resume-ui 和 1008-quick-return。[开发板重连按钮复验通过](../../../../../design/verification.md#20261223-board-resume)，真实强生物与跨物理设备待验，未签收父任务。

2026-12-23 1008 综合验收 D1，catrice 作业 `1008-d1-echo` 复核既有回显修改。Master 对照旧版复现草稿清空，当前终端 26 项通过。AC2 仍待 SSH 设备验收。[证据](../../../../../design/verification.md#20261223-d1-echo)

本轮 catrice 作业由 Master 统一实测。1008-xaga-rig 负责前台检查（锁屏拒绝通过，交互待验），1008-android-config、1008-android-pty、1008-Jump、1008-Restore、1008-Forward 分别负责配置、PTY、两跳、混合恢复与转发，1008-stop-fix 负责远端监听释放修复。

执行时直接读取 [父 PRD](../10-08-ssh-terminal/prd.md) 的完整 Requirements／Acceptance Criteria、[公共库合同](../../../../spec/backend/app-secrets.md) 适用段落和 [验证记录](../../../../../design/verification.md) 对应证据；这些长文件不能依赖截断的上下文注入。

- [x] 收集其他五项子任务的结果、源码和产物身份，映射父 AC1–AC10；记录已有证据与缺口。[初版矩阵](research/ac-matrix-20261210.md)（无 AC 可标记通过，多数为部分通过）
  - 2026-12-15 刷新统一基线：四个 SSH 子任务已归档，公共认证 BASE 为 74／4／0／10／0／0，P3 技术准入 Go。见 [P3 准备基线](research/p3-cross-device-baseline-20261215.md) 与[矩阵顶部](research/ac-matrix-20261210.md)。
- [ ] 只为实际缺口制定必要的产品测试需求、前置条件、资源和验收标准；遵守 Codex 测试交接协议。
  - 已起草[设备／服务器验收计划](research/device-acceptance-plan-20261210.md)：执行前需当次设备、解锁方式、服务器／账号与混合库授权。2026-12-15 追加 D10–D13（跨设备恢复、恢复后 SSH、两业务联合、生命周期复验）。
  - 已按测试管理格式创建一张 blocked 测试单接续旧的配置导入安全单：[外部源变化、SAF 取消／冲突与设备执行边界](../../../../../test/codex-wont-do/20261210T114339Z-opencode-ssh-config-device-drift-boundary.json)；设备授权到位前不转 queued。
  - 另建 blocked 测试单覆盖混合 SSH／TOTP 库恢复：[导出、恢复与换代](../../../../../test/codex-wont-do/20261210T114720Z-opencode-mixed-vault-restore.json)。
  - 2026-12-15 核对：混合库单仍 blocked（无当次设备授权，pinned 输入漂移）；配置单为 queued（已执行并审阅为 partial，剩余 C1／C5／C6 与读取失败注入）。P3 最小设备、混合库内容、联合范围与执行顺序已整理，尚未执行。
- [ ] 分别验证终端／旧入口、真实 SSH、Android 生命周期以及公共库跨业务／跨设备场景；设备及账号按当次授权。
- [ ] 独立审核报告和人工反馈，核对源码漂移、失败与不确定结果；不要因为报告被接受就标为通过。
- [ ] 将实际结果同步到项目 design 和父任务，由父任务管理者逐项作最终签收决定；不自动归档。
