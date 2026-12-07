# 转发子任务执行计划

执行时直接读取 [父 PRD](../10-08-ssh-terminal/prd.md) 的 Requirements／Acceptance Criteria、[ssh-native.md](../../spec/backend/ssh-native.md) 适用段落和 [验证记录](../../../design/verification.md) 对应验证节；这些长文件不能依赖截断的上下文注入。

- [ ] 开始实现前复核父 PRD、现有代码、已批准凭据／暴露策略和该任务规划；记录已覆盖及尚缺范围。
- [ ] 补齐 SOCKS4，并使 Local／Dynamic／Remote 的配置、结果、失败及 Stop 路径满足父合同。
- [ ] 用最小必要的确定性场景核实并处理并发握手／关闭疑点；与信任及 Stop 子任务约定共同 owner 交界。
- [ ] 分别覆盖真实 sshd 的三类数据传输、重复声明、地址族、监听／服务器失败及暴露确认；避免重复已有充分覆盖。
- [ ] 与综合验收协调真实 Android 后台、重建、锁屏和通知 Stop 场景，记录受测快照和当前授权。
- [ ] Codex 发起的必要产品测试按项目约定交接并由独立 Codex 审核；其他 agent 的独立工作按自身授权测试。更新 design 与任务状态，未验收不得标记完成。
