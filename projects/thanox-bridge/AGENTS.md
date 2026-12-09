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

## 构建环境

本机工作区是源码权威来源；编译和资源密集型检查优先在 `ssh lab-aio` 的隔离工作区运行项目现有 `./hako`，成功后校验并取回所需产物，避免在本机进行大规模编译。远端网络不足时可先在本机下载所需依赖并校验后同步；源码快照、Gradle wrapper、缓存和签名边界见 [远端编译机设计](../../docs/designs/remote-build.md)。统一构建脚本尚未实现，不得假称流程或产物已验证。

## 测试设备说明

用户未明确指定要连接的 Android 设备时，优先使用 `ssh lab-aio` 上 `/opt/android-qemu/` 的 Android 10–16 测试模拟器，并按任务选择版本；使用方法见 [测试 Android 引导](../../bsp/qemu/info.md)。用户指定设备时遵循其要求；测试依赖 Thanox Pro、Google Play 激活、root 或真机硬件时，须核实所选设备是否具备相应能力。

### 可使用的 android 设备说明如下

- android 11 开发板, `product:rk3568_firefly_aioj`, root, 安装了 thanox (pro 激活), 开发板密码为 `0000`, 属于测试密码，可以直接使用，不担心泄露. 需要使用该开发板时尽可能无人值守, 可以通过 adb shell/screenshot 等方式, 确定开发板状态, 自行 `adb tap` 点击开发板屏幕
- android 13 手机, `product:lineage_kugo`, root, 安装 thanox pro, google play 激活
- android 15 手机, `product:xagapro`, root, 安装 thanox pro, google play 激活, 密码为 `0000`

### 通用要求

1. 可用的 android 设备, 见前文
2. `archive/thanox-repo` 是 `https://github.com/Tornaco/Thanox.git` 的官方源码, 供查阅
3. thanox 文档可见 `https://tornaco.github.io/Thanox-Docs/en/`
4. 优先使用 `$browseros-neo` skill + 对应 mcp 展开网络检索, 若不可用再退选 agent 自身的 search 工具

## 项目主线与共享规则

开始或恢复项目任务、准备提交或归档前，读取 `.trellis/mainline.md` 和 `.trellis/spec/trellis-plus/index.md`，再按索引读取适用细则。创建或恢复需要委派的任务时，通过 `python3 .trellis/scripts/task.py add-context` 将主线、共享索引和适用细则分别加入该任务的 implement 与 check 上下文；不要假设加载器会自动展开 Markdown 链接。保持上面的 Trellis 托管区块不变。
