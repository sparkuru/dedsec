# 设计决策与边界

依赖 [父任务](../../../10-26-app-detail-fixes/prd.md) R4 的全局主题方向。已确认 Light 暖浅色和 Dark 深色薄荷。在设置页提供两项单选，首次沿用 Dark，切换即时生效并在本机记住选择。

由 CtosApp 管理 ThemeMode，统一注入两套 ThemeData。迁移页面直接引用的固定色，终端按主题更新背景、前景、光标、选择和 ANSI 色，保留会话实例。

- [设计规范](../../../../../design/DESIGN.md) 维护视觉角色。[审计表](../../../../../design/ui-audit.md) 维护问题、页面及验收编号。
- 由 lib/ui/ctos_theme.dart 管颜色、控件状态和形状，ctos_components.dart 管阅读列和分组行。统一 main.dart 与 workbench/controls.dart 的宽度计算。页面仍拥有路由、异步状态和业务回调。
- 首批覆盖设置、终端选择和 SSH。入口复用连续分组行，SSH 表单区分目标、登录认证、进度和资料管理，验证禁用、忙碌和长文案，再推广。图表、终端和验证码保持各自内容布局。
- 增加独立 ctos/preferences 通道，getThemeMode 和 setThemeMode 仅读写应用私有 appearance/theme_mode，值为 light 或 dark。既有业务通道、数据和权限时序保持不变。不采集真实口令与验证码。受保护界面通过公开夹具验证。
