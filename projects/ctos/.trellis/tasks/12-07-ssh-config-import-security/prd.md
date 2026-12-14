# SSH 配置导入与安全验收

## Goal

完成父任务 R3、R7、R9 的配置、受管导入和安全边界核验，对应 AC3、AC7、AC8。

## Background

单 config 的多个 Host、单独私钥导入及部分 native/JVM 安全检查已有实现与证据；历史局部结果不覆盖当前版本的完整导入、外部源变化和跨层安全矩阵。已取消整目录导入与自动路径适配的需求保持取消。[父任务](../10-08-ssh-terminal/prd.md)／[验证记录](../../../design/verification.md)。

## Requirements

- 用户主动经 SAF 导入 config、必要 Include 与私钥，使用受管加密副本；缺失引用、冲突、取消和失败均明确处理，不自动修改或删除外部源。
- 保持 OpenSSH 范围内 Host／通配／否定／首值／重复 IdentityFile 和 Include 层级语义，并对不支持项给出准确来源与诊断。
- 根 config、嵌套 Include 与跳板中的执行型声明及绕过 host key 验证的有效选项均须拒绝并定位；不可静默忽略、回退直连或提供放行开关。
- 同公共库子任务协调导入预览、文件图闭包、信任记录与加密持久化；实际产品连接和父级安全验收由综合验收汇总。

## Acceptance Criteria

- [x] 多个明确 Host、Host *、Include 嵌套／通配／条件引用、相对路径、缺失及资源上限可按合同核对；有效配置与受控 OpenSSH 参考客户端比较。
- [ ] 源文件更改或 SAF 授权撤销不影响已导入副本；重新导入须用户主动触发，取消／失败不替换有效状态或删除源。
- [ ] 根／Include／跳板中的执行型与信任绕过声明被定位并阻断；导入、预览和连接不产生夹具标记或额外请求，合法 `none`／`no` 不误报。
- [ ] 受管配置、私钥及引用持久密文保护；缺失／冲突／来源变化不绕过预览和确认，秘密不进入普通日志或输出。
- [ ] 依当前快照分别记录 JVM、native、设备和外部源行为；Codex 发起的产品测试按交接协议独立审核，不能用既有局部通过冒充完整矩阵。

2026-12-14 维持 in_progress。第 2–4 项的设备观察仍待回填。lab-aio 隔离 Android 模拟器仅支持 x86_64／x86，现有 APK 的 SSH 原生库只有 ARM64，无法安装执行。需兼容 ARM64 的隔离设备环境；AIO-3568J 的隔离用户测试尚未获授权。验收编号按上表顺序，见[逐项复核](../../../design/verification.md#20261214-ssh-child-review)与[设备单](../../../test/codex-wont-do/20261210T114339Z-opencode-ssh-config-device-drift-boundary.json)。

## Out of Scope

不恢复整目录扫描／自动迁移，不新增本地命令执行或绕过 host key 的开关，不覆盖用户真实配置或扩大 SAF 授权。
