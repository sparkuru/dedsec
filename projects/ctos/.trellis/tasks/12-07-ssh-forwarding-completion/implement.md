# 转发子任务执行计划

执行时直接读取 [父 PRD](../10-08-ssh-terminal/prd.md) 的 Requirements／Acceptance Criteria、[ssh-native.md](../../spec/backend/ssh-native.md) 适用段落和 [验证记录](../../../design/verification.md) 对应验证节；这些长文件不能依赖截断的上下文注入。

- [x] 开始实现前复核父 PRD、现有代码、已批准凭据／暴露策略和该任务规划；记录已覆盖及尚缺范围。
- [x] 补齐 SOCKS4（同监听器 SOCKS4/4a/5 分派、BIND 拒绝、4a 域名），Local/Dynamic/Remote 的配置、结果与 Stop 路径保持原合同；真实 sshd 已用产品路径覆盖 SOCKS5+SOCKS4。
- [x] 确定性核实并处理并发握手／关闭疑点：两服务改为关闭全部活动 socket/channel，未完成握手在 Stop 时解阻；与信任及 Stop 子任务的共同 owner 交界仍按各自合同保持。
- [ ] 真实 sshd 覆盖重复声明、适用 IPv4/IPv6 地址族及非 loopback 暴露的真实外部可达性；已有 local/dynamic/remote/config 四类真实传输。
- [ ] 与综合验收协调真实 Android 后台、重建、锁屏和通知 Stop 场景，记录受测快照和当前授权。
- [ ] 必要产品测试按项目约定独立审核；更新 design 与任务状态，未验收不得标记完成。
