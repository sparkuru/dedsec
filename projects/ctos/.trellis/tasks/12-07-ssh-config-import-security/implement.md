# 配置导入与安全执行计划

执行时直接读取 [父 PRD](../10-08-ssh-terminal/prd.md) 的 Requirements／Acceptance Criteria、[公共库合同](../../spec/backend/app-secrets.md) 适用段落和 [验证记录](../../../design/verification.md) 对应验证节；这些长文件不能依赖截断的上下文注入。

- [x] 建立父 AC3／AC7／AC8 与现有代码、fixture 和历史结果的映射，区分可复用证据与缺口。[映射](research/ac-mapping-20261210.md)
- [ ] 补齐必要的配置匹配、引用闭包、导入保护及源变化问题；整目录导入保持取消。
  - 当前快照基线重跑未发现需要新实现的行为缺口；外部源变化与设备 SAF 路径尚未实测，不据此改代码。
- [ ] 用必要的正反例验证执行与信任绕过策略、文件位置诊断、无额外效果、受管密文和取消／冲突保护。
  - 已完成：当前快照的七套 native 配置矩阵与完整 JVM（74 套／1,232 项）重跑通过，见[验证](../../../design/verification.md#20261210-ssh-config-import-baseline)；与 OpenSSH 参考客户端的有界有效配置对照（78 项比较、0 差异），见[验证](../../../design/verification.md#20261210-ssh-config-reference-compare)。未完成：设备侧正反例。
- [ ] 同公共库与综合验收子任务协调跨设备文件图、真实 SAF 与完整连接证据。
- [ ] Codex 发起的产品测试按交接约定独立执行／审核；其他 agent 的独立工作按自身授权测试。记录环境和未经验证的边界。

## 2026-12-14 收尾

- [x] 对照综合验收 AC7／AC8 和设备手册第 3 节，关联现有设备单。运行结果、产物身份与独立审核仍待回填，见[逐项复核](../../../design/verification.md#20261214-ssh-child-review)。
