# SSH 工作入口与共享合同

本文件是 ctOS SSH 工作的统一入口。详细合同仍分散在下列专题文件；新增或修改时优先扩展权威文件，不要为一次增量再写一份重复叙述的 spec，也不要在多个文件里重复同一安全不变量。

## 1. 合同归属

| 领域 | 权威文件 | 负责 |
| --- | --- | --- |
| 原生与配置求值 | [ssh-native.md](./ssh-native.md) | 受管清单、CSCD、readconf、角色、KEX、host proof、PTY、JNI 门禁 |
| 配置导入 | [ssh-detached-config.md](./ssh-detached-config.md)、[ssh-detached-config-managed.md](./ssh-detached-config-managed.md)、[ssh-config-audit.md](./ssh-config-audit.md)、[ssh-config-resources.md](./ssh-config-resources.md)、[ssh-config-identity-selection.md](./ssh-config-identity-selection.md) | SAF 快照、Include、审计、资源、身份选择 |
| 凭据与认证 | [ssh-password-connect.md](./ssh-password-connect.md)、[ssh-encrypted-key-connect.md](./ssh-encrypted-key-connect.md)、[ssh-key-config-connect.md](./ssh-key-config-connect.md)、[ssh-key-association.md](./ssh-key-association.md)、[ssh-private-material.md](./ssh-private-material.md)、[ssh-certificate-facts.md](./ssh-certificate-facts.md)、[ssh-keyboard-interactive.md](./ssh-keyboard-interactive.md)、[ssh-mfa-authentication.md](./ssh-mfa-authentication.md)、[ssh-auth-discovery.md](./ssh-auth-discovery.md)、[ssh-authentication-order.md](./ssh-authentication-order.md) | 密码、私钥、口令、KBI、MFA、方法顺序 |
| 信任 | [ssh-host-trust-management.md](./ssh-host-trust-management.md)、[ssh-trust-commit-ack.md](./ssh-trust-commit-ack.md)、[ssh-manifest.md](./ssh-manifest.md) | known_hosts 查询／写入／回执、清单 |
| 停止与所有权 | [ssh-native-stop-admission.md](./ssh-native-stop-admission.md)、[ssh-terminal-stop-intent.md](./ssh-terminal-stop-intent.md)、[ssh-session-cancellation-ownership.md](./ssh-session-cancellation-ownership.md)、[ssh-shared-view-cancellation.md](./ssh-shared-view-cancellation.md)、[ssh-vault-revocation-ownership.md](./ssh-vault-revocation-ownership.md)、[ssh-connector-unstarted-retirement.md](./ssh-connector-unstarted-retirement.md)、[ssh-started-material-admission.md](./ssh-started-material-admission.md)、[ssh-connection-result-delivery.md](./ssh-connection-result-delivery.md)、[ssh-terminal-output-cancellation.md](./ssh-terminal-output-cancellation.md)、[ssh-view-borrow-ownership.md](./ssh-view-borrow-ownership.md) | STOP、取消、owner、回执 |
| 转发 | [ssh-tcp-forwarding.md](./ssh-tcp-forwarding.md) | Local／Dynamic／Remote、暴露确认、Stop |
| 跳板 | [ssh-proxyjump-declaration.md](./ssh-proxyjump-declaration.md)、[ssh-proxyjump-route.md](./ssh-proxyjump-route.md)、[ssh-proxyjump-channel.md](./ssh-proxyjump-channel.md)、[ssh-proxyjump-relay.md](./ssh-proxyjump-relay.md)、[ssh-proxyjump-child.md](./ssh-proxyjump-child.md)、[ssh-proxyjump-fixture-transfer.md](./ssh-proxyjump-fixture-transfer.md)、[ssh-proxyjump-retained-transport.md](./ssh-proxyjump-retained-transport.md)、[ssh-proxyjump-callback-proof.md](./ssh-proxyjump-callback-proof.md) | 声明、路由、通道、relay、child、retained、callback |
| 生命周期 | [ssh-background-session.md](./ssh-background-session.md) | 前台服务、锁屏、通知 Stop、Activity 重建 |
| 开发流程 | [ssh-development-workflow.md](./ssh-development-workflow.md) | 实现优先、验证预算、独立测试交接 |

## 2. 共享不变量（只在此处陈述一次）

1. 凭据只在精确角色、endpoint、host proof 与 KEX proof 下释放；取消、锁库或祖先撤销后拒绝新效果。
2. 原 owner 未被确认前不得释放或重试；未知结果保留 owner，异常码不推断为成功或可重试。
3. 信任写入必须有实际审阅与回执；保存后旧视图不再认证或开 shell，重新连接需重新读取配置与库绑定。
4. native 会话／通道要求创建线程；STOP 通过发布停止意图、关闭 socket 让 worker 在自身上下文收尾，不跨线程调用 native I/O。
5. 秘密不进入日志、命令历史、普通配置或输出快照；KBI 答案不保存；转发的后台通道只使用可复用凭据。
6. 一个功能状态只有一个权威文档；跨文档只链接，不复制段落；规划、已实现、实测分列。

## 3. 验证预算（去重）

- 每次改动只跑与变化直接相关的最小检查；完整 JVM／Flutter／真实夹具只在集成检查点或最终稳定快照运行。
- 已有证据覆盖同一源码与场景时，不因“再确认”重复运行；只有实现变化、新失败或具体未解问题才重跑。
- 新增证据在 [design/verification.md](../../../design/verification.md) 顶部“当前证据索引”登记一行，详细记录只写一次；不要把同一“未验证”边界复制到 PRD、design 和 verification 多处。
- 未运行的检查不标通过；失败、阻塞、不确定保留原样；历史结果只证明其原有快照。

## 4. 新增与修改规则

- 优先扩展现有权威文件；确有新领域才新建，并在 [index.md](./index.md) 与 [design/README.md](../../../design/README.md) 登记。
- 不新增第二份配置、信任或凭据模型；复用 [app-secrets.md](./app-secrets.md) 的公共合同。
- 合并或删除专题文件前，先核对引用与锚点；被合并的内容必须在新归属中完整保留。
