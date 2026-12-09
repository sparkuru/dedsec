<!-- TRELLIS:START -->
# Trellis Instructions

These instructions are for AI assistants working in this project.

This project is managed by Trellis. The working knowledge you need lives under `.trellis/`:

- `.trellis/workflow.md` — development phases, when to create tasks, skill routing
- `.trellis/spec/` — package- and layer-scoped coding guidelines (read before writing code in a given layer)
- `.trellis/workspace/` — per-developer journals and session traces
- `.trellis/tasks/` — active and archived tasks (PRDs, research, jsonl context)

If a Trellis command is available on your platform (e.g. `/trellis:finish-work`, `/trellis:continue`), prefer it over manual steps. Not every platform exposes every command.

If you're using Codex or another agent-capable tool, additional project-scoped helpers may live in:
- `.agents/skills/` — reusable Trellis skills
- `.codex/agents/` — optional custom subagents

Managed by Trellis. Edits outside this block are preserved; edits inside may be overwritten by a future `trellis update`.

<!-- TRELLIS:END -->

# ctOS 工作约定

- 工作范围限于 `projects/ctos`，遵守用户当前授权，不修改相邻项目或仓库顶层资源。
- 开始工作先读 [design/README.md](design/README.md)、[规划](design/plan.md)、[约束](design/constraints.md)，再读相关领域文档。
- `design/` 是 ctOS 项目各种信息的统一 landing。规划、设计、决策、兼容性、验证、依赖和变更历史均在此维护，并更新索引；不在其他目录建立平行文档体系。
- 根 README 保留简介和使用入口；本文件保留 agent 执行约定。实现变更后同步相关设计、变更历史及实际验证结果。
- 本机工作区是源码权威来源；编译和资源密集型检查优先在 `ssh lab-aio` 的隔离工作区运行项目现有 `./hako`，成功后校验并取回所需产物，避免在本机进行大规模编译。远端网络不足时可先在本机下载所需依赖并校验后同步；源码快照、固定原生基线、缓存和签名边界见 [远端编译机设计](../../docs/designs/remote-build.md)。统一构建脚本尚未实现，不得假称流程或产物已验证。
- 严格区分规划、已实现行为和实测结果。历史设备连接及授权不视为当前已验证或已授权。
- 用户未明确指定要连接的 Android 设备时，优先使用 `ssh lab-aio` 上 `/opt/android-qemu/` 的 Android 10–16 测试模拟器，并按任务选择版本；使用方法见 [测试 Android 引导](../../bsp/qemu/info.md)。用户指定设备时遵循其要求；若测试依赖真机硬件或模拟器未提供的能力，应核实并说明所选设备。
- 开发板入口为 `adb connect 192.168.9.14:5555`；设备操作须符合当前任务范围并显式指定目标。

