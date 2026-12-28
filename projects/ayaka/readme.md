# Ayaka

一加 Ace 6T 定制版（OnePlus PLR110）的个人研究与改造记录。当前基线为 Android 16，ColorOS PLR110_16.0.1.306。

## 从这里开始

- [设备与固件](device/readme.md) · [应用清单与快照差异](device/inventory/readme.md)
- [系统遥测](telemetry/readme.md) · [隐私检查清单](telemetry/checklist.md) · [运营商注册服务](telemetry/carrier/regservice/readme.md)
- [系统精简](debloat/readme.md) · [功能恢复](features/readme.md) · [定制内容](customization/readme.md)
- [工具与 ADB 使用约定](tools/readme.md)

## roadmap

-   [ ] 在恢复禁用系统原生组件情况下, 恢复灵动岛
-   [ ] 提取定制主题
-   [ ] 处理系统遥测行为
    -   [ ] 运营商

## 怎样记录一个问题

按研究对象组织。每个问题先在对应目录的 `readme.md` 写清现象和复现方法，步骤复杂时再拆出 `reproduce.md` 和脚本。

1. **现象与条件**。描述要验证的问题、设备、系统构建号、组件版本、用户范围和观察日期。
2. **复现思路**。说明选用哪些数据做对照，哪些结果支持判断，哪些情况只能记为未知。
3. **操作步骤**。给出输入、依赖、执行目录、命令和预期输出。标明离线、设备只读或会改变状态。涉及修改时另列影响和恢复方法。
4. **结果与限制**。记录实际输出的脱敏摘要、与预期不符的地方和未验证事项。升级后另记复核结果。

单个问题专用的脚本放在问题目录，多个主题共用的工具放在 `tools/`。简单核对直接给出可执行命令。参见 [RegService 漏列复核](telemetry/carrier/regservice/readme.md#离线复核普通列表漏列)和[离线清点工具](tools/inventory/readme.md)。

## 本地资料

在本机打开 `device/inventory/local/readme.md` 审阅清单。勾选只记录审阅进度。原始设备证据放在权限为 700 的 `private/`。两处均由 Git 忽略，新克隆不含本地资料。分享目录前仍需排除这两处。

处置组件前单独确认目标、依赖、影响和恢复方法。系统升级后按新版本复核。

本机的历史归档位于 `private/clean-my-coloros/`。备份时连同 `device/inventory/local/` 一起保留，并保持两者的相对路径。处理新快照时使用独立的工作副本。
