# ProxyJump 子任务设计边界

需求权威为 [父 PRD](../10-08-ssh-terminal/prd.md)；产品边界和已有证据见 [ProxyJump 设计](../../../design/ssh-proxyjump.md) 与 [逐跳路线合同](../../spec/backend/ssh-proxyjump-route.md)。本文件不预先选定未研究的写入或认证实现。

- 每跳独立绑定实际 endpoint、账号、配置快照、host key 证明、认证材料和原请求；目标及祖先角色的存活不得互相冒充。
- 新／变化信任审阅、持久化回执和重连在原 owner 下结算；祖先撤销与写入的共同顺序由信任／Stop 子任务共同约束。
- 临时材料按已有生命周期擦除；长期保存必须显式选中并依目标或密钥身份绑定，KBI 挑战不默认可保存。
- 覆盖三跳以上、组合失败和逆序释放时区分已确认、明确未开始、未知状态；旧证据只证明其原有快照和场景。

## 2026-12-09 进展：逐跳私钥口令保存

- 跳板私钥行新增显式保存口令；桥接严格校验 `save` 与 `useSavedPassphrase`／空口令互斥。
- 连接器在打开视图前按该跳精确受管密钥身份写入口令，刷新 epoch/revision 与配置绑定后重新解析路线；转发会话把待保存口令的跳板私钥视为保存后可复用。
- 复用／忘记沿用既有密钥口令入口。真实 sshd `jump-save-passphrase` 夹具已验证“保存→以已保存口令重连→目标 PTY”；设备、KBI 保存与 KBI PARTIAL／取消仍开放。证据见 [验证](../../../design/verification.md#20261209-ssh-jump-passphrase-save)。
