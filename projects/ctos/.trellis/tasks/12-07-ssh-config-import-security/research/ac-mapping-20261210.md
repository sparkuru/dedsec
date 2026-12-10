# AC3／AC7／AC8 证据映射（2026-12-10）

本文件对应 [执行计划](../implement.md) 的第一步：把父任务 AC3／AC7／AC8 中属于本子任务的关注点映射到现有代码、夹具与历史结果，并区分可复用证据与缺口。它是规划材料，不代表实现或验收完成；历史条目只证明其记录的源码快照与场景。

分类约定：

- **A 可复用合同／夹具**：当前源码中仍存在的实现与可重跑测试入口，重跑后才计入当前版本。
- **B 历史实测**：当时通过，但版本、产物或环境已变；引用时必须写明其快照边界，不能冒充当前结果。
- **C 缺口**：没有证据，或现有证据不能覆盖该 AC 关注点。

## 1. 现有入口

- Native 配置矩阵（Gradle 编译出 ARM64 静态测试二进制，宿主用 `prlimit --core=0:0 -- qemu-aarch64` 运行）：
  `:app:testSshConfigEvaluatorStaticHost`、`testSshConfigHandleStaticHost`、
  `testSshConfigCatalogStaticHost`、`testSshConfigDetachedStaticHost`、
  `testSshConfigManagedDetachedStaticHost`、`testSshConfigAuditStaticHost`、
  `testSshConfigResourceStaticHost`；对应 `Host` 变体在宿主架构运行。
- JVM：`:app:testReleaseUnitTest`（`SshConfigEvaluatorTest`、`SshConfigCatalogTest`、`SshConfigAuditTest`、
  `SshConfigResourceAuditTest`、`SshDetachedConfigEvaluatorTest`、`SshManifestConfigAuditTest`、
  `SshManifestConfigResourceAuditTest`、`SshManifestConfigInspectorTest`、`SshPreviewValidationTest` 等）。
- Flutter／Dart：`ssh_key_config_test.dart`、`ssh_host_trust_test.dart`、`ssh_password_connect_test.dart`、
  `secrets_ui_test.dart` 等。
- 设备：仅按当前授权与 `BOARD_ADB_SERIAL`；本轮未获设备操作授权。

## 2. 映射

| AC 关注点 | 现有实现／夹具 | 现有证据 | 分类 | 缺口或下一步 |
| --- | --- | --- | --- | --- |
| AC3 多个明确 Host、`Host *`、通配、否定、首值优先、重复 `IdentityFile` | 固定 OpenSSH 10.6p1 解析器 + Java 求值器 | [ProxyJump 声明求值](../../../../design/verification.md#20261118-ssh-proxyjump-declaration)（4,399 checks，含优先级／IPv6／`none`／`-W`）、[catalog 历史](../../../../design/verification.md#20261019-config-catalog) | A/B | 当前快照重跑；逐项结果按套件记录 |
| AC3 Include 嵌套／通配／条件／相对路径／缺失／上限 | AUDIT／DETACHED／MANAGED-DETACHED | [静态引用与审计](../../../../design/verification.md#20261023-config-audit)、[显式资源](../../../../design/verification.md#20261023-config-resources)、[受管 detached](../../../../design/verification.md#20261023-detached-managed) | B | 当前快照重跑；保留原配额／owner／取消边界 |
| AC3 与受控 OpenSSH 参考客户端比较 | `SshProductReferenceTest`：同一容器内产品有效计划 vs `ssh -G` | [参考对照](../../../../design/verification.md#20261210-ssh-config-reference-compare)：78 项比较、0 差异（含 Include） | A | 已覆盖 user／hostname／port／ConnectTimeout／IdentityFile／ProxyJump／三类转发／ExitOnForwardFailure／GatewayPorts；设备与 SAF 导入后配置仍缺 |
| AC7 单 config 多 Host、私钥独立导入、缺失引用诊断 | Java 清单／预览／身份选择 | [身份选择修正](../../../../design/verification.md#20261102-ssh-config-identity-selection)（当时设备人工反馈通过）、[设备导入部分](../../../../design/verification.md#20261209-ssh-device-config-import) | B | 当前 APK 的 SAF／编辑器导入路径需设备复测 |
| AC7 外部源修改／SAF 撤销不影响已导入副本；重新导入才生效 | 受管密文快照（不引用外部路径） | [清单正式主线](../../../../design/ssh-manifest.md) 结构上只保存导入时字节 | A/C | 结构可核；设备上做一次“改外部源→原连接不受影响”的实测仍缺 |
| AC7 取消／失败不替换有效状态、不删除源；冲突需明确选择 | 预览／提交事务 | `SshPreviewValidationTest`、`SshPreviewHandoffTest`、`SshUncertainPreviewTest`（JVM） | A/B | 当前快照 JVM 重跑；设备 SAF 取消／冲突路径未验 |
| AC7 受管副本密文持久化、无长期明文、锁定／失败回收 | `SshVaultAdapter`／公共库 | [公开读](../../../../design/verification.md#20261022-ssh-public-read)、[秘密读](../../../../design/verification.md#20261022-ssh-secret-read)、[受管 detached](../../../../design/verification.md#20261023-detached-managed) | B | 与公共库子任务协调；当前适配器重跑 |
| AC8 根／Include／跳板中的执行型声明被定位阻断 | AUDIT 有限政策 + `ProxyCommand`／`LocalCommand`／`Match exec` 等 | [静态引用与审计](../../../../design/verification.md#20261023-config-audit)（含 `Match all "" exec` 余参缺陷修复） | B | 当前快照重跑；设备级负例未重复 |
| AC8 信任绕过选项（`StrictHostKeyChecking no` 等）被拒绝并定位 | 同上 | [静态引用与审计](../../../../design/verification.md#20261023-config-audit) | B | 同上 |
| AC8 合法 `none`／`no` 不误报 | 原样 `none` 语义、`ProxyJump none` | [审计](../../../../design/verification.md#20261023-config-audit)、[产品 profiles](../../../../design/verification.md#20261202-ssh-proxyjump-per-hop-auth) | A/B | 当前快照重跑 |
| AC8 导入／预览／连接不产生夹具标记或额外网络请求 | native 副作用计数器 `effects=0`；产品 profiles `sockets=0` | 各 native 矩阵、[产品多跳](../../../../design/verification.md#20261204-ssh-proxyjump-product-ui) | B | 设备侧无标记／无请求证明仍缺 |
| AC3／AC7／AC8 设备与真实 SAF 汇总 | 设备导入 | [2026-12-09 设备导入](../../../../design/verification.md#20261209-ssh-device-config-import)：编辑器追加成功，DocumentsUI 自动化受阻 | B/C | 需要设备授权或人工 SAF 操作；不在本轮自行扩大授权 |

## 3. 缺口优先级

1. **G1 当前快照基线**：已重跑七套 native 静态矩阵与完整 JVM，全部通过；计数与产物身份见 [验证](../../../../design/verification.md#20261210-ssh-config-import-baseline)。未发现需要新实现的行为缺口。
2. **G2 参考对照**：已完成有界对照（78 项、0 差异，见[验证](../../../../design/verification.md#20261210-ssh-config-reference-compare)）；参考客户端为夹具镜像 OpenSSH 9.2p1，产品解析器为 10.6p1，不代表所有默认值一致，也不替代设备／SAF 验收。
3. **G3 设备导入与外部源变化**：真实 SAF 选择／取消、外部源修改后旧副本不受影响、冲突替换。需要设备授权。
4. **G4 设备执行边界**：根／Include／跳板的执行型与信任绕过负例、无标记文件、无额外网络。需要设备授权。
5. **G5 交接审核**：Codex 发起的产品测试按 [测试管理](../../../../design/codex-test-management.md) 独立执行与审核；其他 agent 的独立工作按自身授权。

## 4. 方法与边界

- 所有 native 结果必须标明是宿主 QEMU 执行还是 Android 运行；JVM 结果不替代 Android／SAF。
- 计数含测试循环的套件不相加冒充独立用例数。
- 旧证据的临时目录可能已消失；引用时只保留已记录的事实，不声称仍可复核原始日志。
- 本轮不恢复整目录导入／路径迁移，不新增执行开关。
