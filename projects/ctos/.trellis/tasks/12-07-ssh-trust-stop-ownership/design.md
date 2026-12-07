# 信任、停止与所有权设计边界

此文记录跨层边界；[父 PRD](../10-08-ssh-terminal/prd.md)、[STOP 准入](../../spec/backend/ssh-native-stop-admission.md)、[信任回执](../../spec/backend/ssh-trust-commit-ack.md) 和 [库撤销所有权](../../spec/backend/ssh-vault-revocation-ownership.md) 是当前合同来源。写入与祖先撤销的最终方案仍需基于实际代码研究并按既有规范审阅。

- 数据流：请求和 hop 绑定 → 效果准入／实际信任写入 → 原 owner 的回执／不确定结果 → STOP／撤销 → 逐资源结算与释放。
- 区分 Stop 发布、已准入操作排空、持久化确认及物理释放；任何单一标志或 Java 本地拒绝都不单独证明后续阶段完成。
- 真实错误路径需保留确切角色、视图、token 和回执；只在资源合同明确允许时针对同一 owner 有界续接。
- ProxyJump、转发及公共库子任务分别负责其业务效果；本任务拥有跨层共同顺序与回收合同，综合验收负责设备生命周期汇总。
