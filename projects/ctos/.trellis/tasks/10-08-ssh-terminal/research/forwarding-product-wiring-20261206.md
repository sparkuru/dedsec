# 转发产品接线：原生计划层与后续监听器契约

- Date: 2026-12-06
- Status: 计划层（native evaluator + Java 模型 + 主机列表元数据）已实现并通过静态/ JVM 检查；监听器、服务生命周期、UI 暴露确认与设备验证仍未实现。
- Related: `design/ssh-terminal.md`, `design/verification.md#20261206-ssh-forward-plan`,
  `.trellis/spec/backend/ssh-tcp-forwarding.md`, `.trellis/spec/backend/ssh-native.md`

## 已确认的产品决定

- 用户选择：转发监听期间只使用**可复用凭据**（已保存密码、已保存私钥口令、或受管无口令私钥）。
  临时密码/一次性口令/KBI 遇到已声明转发时明确拒绝，不把敏感材料驻留到监听器生命周期。
- 用户选择：本次一并实现非 loopback/通配监听的暴露确认；确认绑定当前请求与配置，不复用。

## 已实现（本轮）

- native direct/profile plan wire 升到 v6，导出：
  - `LocalForward` 固定目标、`DynamicForward`、`RemoteForward` 固定目标；
  - `listen_host`/`listen_port`、`connect_host`/`connect_port`；
  - `ExitOnForwardFailure`、`GatewayPorts`、`ClearAllForwardings`。
- native 只在最终目标允许转发；ProxyJump 中间 hop 出现任何 forward 关键字即拒绝。
- streamlocal 转发、远端动态转发（单参数 `RemoteForward`）继续拒绝，不静默降级。
- Java `SshConfigEvaluator.DirectPlan` 解析 v6；v1–v5 仍兼容。
- `SshForwardPlan` 计算每条的暴露类别（loopback / wildcard / external / remote-server-decided）
  并提供稳定 SHA-256 digest。
- `SshProfilesBridge.profileHostRow` 向 Dart 暴露 `forwards`、`forwardExposure`、
  `exitOnForwardFailure`、`gatewayPorts`、`clearForwardings`；配置错误行给空列表。

## 已实现（续：监听器与产品接线）

- `SshForwardManager`：Local/Dynamic listener、Remote 专用会话 + pump、`ExitOnForwardFailure`、状态记录、Stop 关闭。
- `SshForwardSessions`：每通道新建 connector/session，只接受已保存密码、已保存口令或无口令密钥；host review/KBI/密码提示 fail-closed。
- `SshSessionService`：持有并在 Stop/屏锁/服务释放/Activity 重建时关闭 manager。
- 连接桥：配置连接评估目标 plan、捕获 exposure、校验可复用凭据；终端会话建立后启动 manager。
- Flutter：配置主机显示转发摘要；非 loopback/远端暴露连接前弹窗确认，digest 随请求发送。
- native 直连角色重复检查已放宽；`config-forward` 真实 fixture 验证了终端与两类转发并存。

## 监听器阶段的硬约束

1. **一个转发 TCP 连接 = 一次新的已认证 SSH 会话。** 现有 native client 是单通道状态机，
   `beginForward`/`beginRemoteForward` 要求会话已认证且 shell 阶段为 DISABLED。终端 shell
   不能与转发共用同一 native client。
2. **native 角色层已放宽为允许多个直连（hop 0）角色。**
   原 `ssh_role_bootstrap.c` 拒绝同 `owner_pid` + `hop` 的第二个角色（EEXIST），终端
   会话占用 hop 0 后无法建立转发会话。经用户选择，重复检查改为只拒绝相同 role nonce 或
   同 hop 的相同 connection binding；`ssh-native.md` 合同与 role bootstrap 测试同步更新。
   真实 `config-forward` fixture 现已通过：终端 + LocalForward + DynamicForward 同时
   存在，目标 banner 可达，cleanup=pass。
3. 仍需保留的边界：每个角色仍有独立 nonce/binding/view/期限；转发通道使用新的 connector，
   不共享终端 role；host review 仍 fail-closed。
4. 新建 connector 的 host review 事件必须 **fail-closed**：NEW/CHANGED 不弹旧 UI 票据，
   不能让后台通道静默写信任；返回明确错误并要求重连。
5. 每个通道使用新的请求期限与 vault 检查；后台超时锁定后新通道失败，不延长解锁。
6. `ExitOnForwardFailure yes`：启动监听失败应使整次连接失败；`no`：连接保持，记录转发错误。
7. 非 loopback/通配确认绑定当前 connect 请求：UI 收到 `SSH_FORWARD_EXPOSURE`（含 digest
   与条目）后展示地址/端口/方向/可达范围，用户确认后以同一 digest 重发 connect。
   `RemoteForward` 因服务器策略不可证，纳入确认并标注“由服务器决定”。

## 后续实现顺序

1. `SshForwardManager` + `SshForwardSessions`：Local/Dynamic listener 工厂，Remote 专用
   会话与 pump 线程；Stop 关闭 listener、活动 socket、通道与会话。
2. `SshSessionService` 持有 manager，随 Stop/屏锁/服务释放关闭；Activity 重建不影响监听器。
3. 连接桥在建立终端连接前评估目标 plan，校验暴露 digest 与凭据可复用性；连接成功后在
   service owner 下启动 manager。
4. Flutter：配置页展示转发条目与暴露摘要；`SSH_FORWARD_EXPOSURE` 对话框；终端页显示
   转发状态与错误。
5. 测试：JVM manager 生命周期/失败/并发/Stop；真实 sshd fixture 配置驱动 local/dynamic/
   remote；Android Service 与真实服务器另需当次授权。

## 未验证

- 未构建 APK、未安装设备、未使用真实账号/服务器。
- 未在 Android Service/真实设备上验证后台监听、屏锁、Doze 与通知 Stop；`RemoteForward` 产品路径仍受服务器策略影响。
- 非 loopback 暴露确认由 UI/桥完成，但未做真实路由器/外部主机可达性验证。
