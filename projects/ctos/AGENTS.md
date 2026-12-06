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
- 开发板入口为 `adb connect 192.168.9.14:5555`（用户于2026-10-13更正）；设备操作须符合当前任务范围并显式指定目标。

## Codex 测试交接

- 用户当前安排其他 agent／session 执行 Codex 负责工作的产品测试，主 Codex 负责任务编排、实现、报告审核和项目状态；不得把主 Codex 自己运行的检查冒充独立测试。校验测试单的 JSON、路径和文档属于交接文件检查，不等于产品测试。用户明确另行指定时按新指令执行。
- 此交接机制只针对 Codex 发起的测试交接。其他 agent 处理自己的工作时，可在当前授权范围内直接测试，无须为自己的测试创建或领取交接单、使用本机制的交接锁或等待独立 Codex 审核。其他 agent 接受并执行具体 Codex 测试单时，按该单和模板参与本次交接；独立工作不因本机制受到约束。
- `test/codex-wont-do/` 是共享文件系统上的逻辑 `socks_dir`，不是网络或 Unix socket。接受交接单的测试执行方先读该目录的 `template.json`、具体测试单、本文件和相关设计／规范，再核对前置条件与授权。文件命名、字段、状态、证据和交接操作以模板为准；详见 [测试交接设计](design/agent-test-handoff.md)。
- 测试单由创建方记录目标、资源、测试内容、通过标准与 Codex 审核项；执行方只按授权范围运行，记录实际命令、源码快照、结果和可审计证据，不修改通过标准、擅自修改产品源码或审批自己的报告。无法执行时如实标记阻塞，失败和不确定结果不得写成通过。
- 交接参与者按模板以原子 `mkdir` 获取适用的任务锁和资源锁，并以同目录临时文件原子替换测试单；占锁时不抢占，遗留锁须确认原执行者和子进程均已停止后，由项目管理者记录处理依据。锁只协调交接参与者，不约束其他 agent 的独立工作，也不提供身份认证；无法核实并发操作对受测源码、产物或环境的影响时，不得声称测试通过。
- 对交接报告，只有与执行方独立的 Codex 审核者可以修改审核决定，核对证据和源码身份后再据此更新 `design/` 及适用的 Trellis 项目状态；报告被接受不代表测试通过，也不自动完成项目任务。交接文件及日志不得包含真实凭据、私钥或令牌，设备／真实账号仍需当前明确授权。
- Codex 建立和分发测试需求、跟踪依赖、独立审核报告及将结果用于后续开发和项目状态时，遵循 [Codex 测试分发与成果使用](design/codex-test-management.md)。
