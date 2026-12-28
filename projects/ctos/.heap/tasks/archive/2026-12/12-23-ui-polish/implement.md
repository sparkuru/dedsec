# 实施顺序与检查

用户已确认实施，2026-12-24 按用户确认归档，未覆盖项见验证记录。编号对应 [逐页审计](../../../../../design/ui-audit.md)。

- [x] A1–A5 与 D2–D4 同批交付。先贯通全应用 Light / Dark 切换，检查冷启动、切换往返和活动会话，再统一宽度和分组控件，交付设置、终端选择及 SSH 连接、配置与信任流程对照图。受保护界面使用合成数据渲染。覆盖 ssh_*、theme_layout、settings_navigation、home_exit_guard、terminal_interaction。
- [x] B1–B5 依赖 A 的阅读列和状态样式。调整摘要、四分类及详情。覆盖 overview_polish、observatory、interface_diagnostic、connection_state。
- [x] C1–C6 依赖 A 的分组行和表单主题，可与 B 分开交付。覆盖 workbench_layout、workbench_feedback、workbench_usability、hftp_feedback、secondary_layout。
- [ ] D1、D5、D6 依赖 A 的布局和 C 的表单状态约定。先用公开夹具复核，再做授权范围内的设备体验。覆盖 terminal_interaction、ssh_*、secrets_ui、authenticator。
- [ ] 各批均在两种主题下验收，执行对应 test/*_test.dart 和 ./hako flutter analyze。共享模块改变时运行 ./hako flutter test。优先使用 lab-aio 独立快照。检查 320 dp 两倍字、普通手机、横屏、899/900 dp 切换、键盘、减少动效和滚动返回。记录安装版本、哈希、通过与未覆盖项到 design/verification.md。

父任务 R1–R3 若先落地，重新核对入口文案、快捷键数量和主题状态，避免恢复旧交互。

## 2026-12-23 实施分工

用户已确认开始实施。catrice 任务 ui1223 由 Master 独立审查和验证。ui1223-theme 负责全局主题、持久化、设置与共享组件，ui1223-home 负责概览和终端，ui1223-ssh 负责 SSH 连接及资料和信任流程，ui1223-tools 负责工作台、导出及安全页面。
ui1223-render 负责双主题合成数据渲染验收工具。

[独立验收结果](../../../../../design/verification.md#ui1223)。五项作业通过代码和自动化检查。D 组已实施，剩余设备验证和逐页人工验收未勾选。
