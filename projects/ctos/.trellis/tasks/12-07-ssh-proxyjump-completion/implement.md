# ProxyJump 子任务执行计划

执行时直接读取 [父 PRD](../10-08-ssh-terminal/prd.md) 的 Requirements／Acceptance Criteria、[逐跳 child 合同](../../spec/backend/ssh-proxyjump-child.md) 与 [公共库合同](../../spec/backend/app-secrets.md) 适用段落以及 [ProxyJump 最新状态](../../../design/ssh-proxyjump.md)；这些长文件不能依赖截断的上下文注入。

- [ ] 对照父任务和现有产品入口明确各 hop 的已实现与待实现能力，核对中间跳板信任和身份选择的实际边界。
- [ ] 按已确认合同补齐逐跳认证、私钥口令管理及中间跳板信任／重连；涉及未决产品选择时先收敛决策。
- [ ] 与信任／Stop 子任务确定跨跳写入、祖先撤销、结果不确定及资源 owner 的交接。
- [ ] 以必要的真实 sshd 场景检查多跳认证组合、拒绝／取消、循环超限和逆序清理；保留原始失败与未覆盖项。
- [ ] 将 Android 与获授权真实服务器场景交综合验收，并按项目交接机制安排及审核适用产品测试。
