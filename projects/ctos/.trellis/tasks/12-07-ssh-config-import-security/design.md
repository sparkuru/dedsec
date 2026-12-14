# 配置导入与安全设计边界

产品需求以 [父 PRD](../10-08-ssh-terminal/prd.md) 和 [SSH 规划](../../../design/ssh-terminal.md) 为准，配置审计与资源限制见 [配置审计](../../spec/backend/ssh-config-import.md)／[配置资源](../../spec/backend/ssh-config-import.md)。本任务不另建配置语义或秘密存储模型。

- 数据流：用户本次 SAF 选择 → 有界读取及来源绑定 → config／Include／身份与信任校验 → 预览确认 → 公共库受管密文事务 → 每次连接重新核验。
- 外部源、已导入快照和运行期视图分别维护身份与生命周期；禁止用历史授权或来源路径替代当前操作确认。
- 安全负例覆盖 root、Include、跳板及有效配置；合法无执行效果的声明不得因简单文本匹配误拒。
- 与公共库子任务共享备份／恢复图合同；新发现的行为缺口先记录事实和证据，再按原需求决定修复。

## 2026-12-10 证据映射与当前快照基线

- [映射](research/ac-mapping-20261210.md) 把 AC3／AC7／AC8 关注点分到可复用夹具、历史实测与缺口；设备 SAF／外部源变化是主要缺口。
- 当前快照七套 native 配置矩阵与完整 JVM 重跑通过，未发现需要新实现的行为缺口；详见[验证](../../../design/verification.md#20261210-ssh-config-import-baseline)。
- 参考对照：同一夹具容器内产品有效计划与 `ssh -G` 首轮比较 42 项，加入 RequestTTY／ServerAlive 后 69 项，加入 Include 后 78 项，均为 0 差异（参考 9.2p1，产品解析器 10.6p1）；只覆盖稳定字段，不代表所有默认值一致。[验证](../../../design/verification.md#20261210-ssh-config-reference-compare)
- 2026-12-14 设备用户矩阵：AIO-3568J 独立用户 10（无 root）上用当前 APK 实测外部源修改／删除不影响受管副本、主动重导生效、SAF 与预览取消保留旧库、冲突替换；五类执行型／信任绕过声明在预览定位拒绝，合法对照与 ProxyJump 接受；SAF 授权撤销、私有目录密文和 uid 级网络归因未验证。[设备证据](../../../design/verification.md#20261214-ssh-config-device)
