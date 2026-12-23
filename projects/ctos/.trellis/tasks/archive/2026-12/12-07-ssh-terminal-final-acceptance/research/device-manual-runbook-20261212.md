# 剩余设备矩阵手动验收 Runbook（2026-12-12）

用于 AIO-3568J（Android 11／API 30，adb root）。只在用户当次授权下执行。已通过项（连接＋UTF-8、旋转尺寸、LocalForward／SOCKS5／Stop）不再重复。

## 0. 合成环境

```sh
# 目标 sshd：22225（ctosdev/ctos-device-20261211），22226（ctostarget/ctos-target-20261211）
docker run -d --name ctos-device-sshd -p 22225:22225 -p 22226:22226 \
  --mount type=bind,src=/tmp/opencode/device-sshd,dst=/hostkey,readonly \
  --mount type=bind,src=/tmp/opencode/device-sshd/setup.sh,dst=/setup.sh,readonly \
  --entrypoint /bin/sh sha256:30917cc575007b885a8f3fc478e3e2e643a6f52ec82ed33268a1370f7247b382 /setup.sh
```

设备端先安装当前 release APK。秘密库口令由用户提供（测试环境为 0000）。

## 1. 双跳 ProxyJump

准备（应用内）：
1. 终端 → SSH 连接 → 解锁；
2. 连接资料与密码管理 → 私钥与配置 → 编辑配置，写入：
   ```
   Host jump
     HostName 192.168.9.5
     Port 22225
     User ctosdev
   Host target
     HostName 192.168.9.5
     Port 22226
     User ctostarget
     ProxyJump jump
   ```
3. 保存并确认回执。

保存两个 hop 的密码（直连，目标 22226 已发布可达）：
- 手动连接 `192.168.9.5:22225`／`ctosdev`，认证方式“密码”，勾选“连接时保存密码”，连接成功。
- 手动连接 `192.168.9.5:22226`／`ctostarget`，同样保存，连接成功。

双跳：
- 选择配置主机 `target`，保持默认自动认证，连接。
- 首次主机信任（两个 hop）按提示保存；如出现“已中止，请重新连接”，等表单稳定后再次连接。
- 预期：进入终端；执行 `id`，输出 `ctostarget`。
- 记录：主机信任次数、是否需重连、终端输出。

## 2. Doze

1. 用第 1 节的会话（或单跳 `jump` 会话）保持终端打开；
2. `adb shell dumpsys deviceidle force-idle`；
3. 在终端执行写文件命令（如 `date>/tmp/doze-idle`），在容器内检查该文件；
4. `adb shell dumpsys deviceidle unforce`，再执行 `date>/tmp/doze-after`；
5. 记录：idle 期间命令是否送达、会话是否存活、退出 idle 后是否恢复。

## 3. SAF 导入与外部源变化

2026-12-14 环境更新：用户授权在 AIO-3568J（192.168.9.14:5555，Android 11／API 30，arm64）的独立用户 10 执行，当前 APK 为 `879f20ad…`（debug 证书 `8d36c8be…`）。无 root 时 adb shell 不能写 user 10 的 `/sdcard`（跨用户 FUSE 权限），`content write --user 10` 也被 media provider 拒绝；因此第 1 步的 `adb push` 不适用，文件播种须经安装在 user 10 的 helper 应用或应用自身 SAF 保存。该设备 `screencap` 为空白，UI 驱动改用 `uiautomator dump` 加 `input`。实际执行与证据见设备测试单与 `build/codex-wont-do/config-device-20261214/`。

1. 在设备上准备一个合成 config 文件（可经 `adb push` 到 `/sdcard/Download`）；
2. 应用内导入配置（SAF 选择器由人工操作）；
3. 导入成功后修改／删除外部文件，确认主机列表与连接不受影响；
4. 重新导入，确认变化只在主动重导入后出现；
5. 记录：选择器是否可操作、导入前后库内容摘要、外部源修改后的行为。

补充 AC7／AC8。仅使用获准的合成文件，分别记录以下结果。

- 分别导入 config、Include 与私钥，记录受管版本和源摘要。修改外部源与失去读取权限分开验证。先证明原 URI 已不可读，再锁库重开，核对列表、有效配置和受控连接仍使用旧副本。未取得长期授权时记录实际授权类型，不以删除文件代替权限撤销。
- 分别取消选择和预览，拒绝冲突替换，模拟读取失败。旧版本和外部源均保持不变。主动重导并确认后才使用新版本。
- 根、嵌套 Include、跳板分别核对执行型及信任绕过项的来源诊断，保留无执行作用的 none／no 对照。分阶段记录导入、预览、连接的标记和请求增量，确认拒绝后无直连。缺观察能力记未验证。
- 用合成标识检查持久文件、普通日志与输出，记录锁定、失败、取消后的临时访问回收。仅保存脱敏结果，不记录私钥或口令。

## 4. 搜索／复制

1. 终端产生多行输出；
2. 打开“选择输出”，搜索一个唯一字符串，确认是否过滤或仅高亮；
3. 点“复制全部输出”，粘贴到终端输入框，确认内容一致；
4. 记录：是否过滤、复制内容长度与首行。

## 5. 记录方式

每项在 `design/verification.md` 的 `#20261211-ssh-device-acceptance-current` 下追加：
- 日期、设备与 APK 身份；
- 实际步骤与命令；
- 通过／失败／未确认及原始证据（截图名、日志片段、文件内容）；
- 未覆盖项与原因。

## 6. P3 跨设备恢复与两业务联合（2026-12-15 追加；2026-12-16 P3a／P3c 部分执行）

详细范围与验收标准见 [P3 基线](p3-cross-device-baseline-20261215.md)。只在当次授权下执行；只用合成数据。

2026-12-16：步骤 1–3（导出、错误口令、取消、空／非空目标提交与重开）、TOTP 覆盖 SSH 目标的审阅与提交（步骤 6 的库部分）以及步骤 6–7 的两业务设置／会话可执行部分已执行；随后在既有隔离用户 10 与合成 sshd 上执行步骤 4–5（恢复后实际 SSH 连接、KNOWN 通过、CHANGED 审阅与拒绝／接受）。步骤 8（生命周期／Doze）未执行。结果见 [验证记录](../../../../../../design/verification.md#20261216-p3a-cross-install-restore) 与 [P3b 记录](../../../../../../design/verification.md#20261216-p3b-post-restore-ssh)，不在此重复。

前置：
- 冻结同一 arm64 候选 APK（记录 SHA-256／签名／源码 commit），A／B 两个独立安装环境；B 必须能运行 SSH native。
- 合成混合库：SSH CONFIG／私钥／known_hosts／保存凭据＋TOTP。
- 合成 sshd（容器内临时账号）与用户提供的合成库口令；不记录口令。

步骤：
1. 在 A 创建混合库，经 SAF 导出备份；读回文件，确认磁盘只有密文信封。
2. 在 B 安装同一候选 APK；用正确和错误来源口令分别导入，正确口令进入预览并核对 SSH／TOTP coverage、文件级信任说明和 metadata 行；错误口令／取消保持目标不变。
3. 明确覆盖并提交；锁定后重开：内容与来源一致，旧目标口令拒绝，旧快捷包装失效；需要时重新登记快捷。
4. 在 B 打开恢复的 SSH Host，使用恢复的保存密码／私钥连接合成 sshd；执行 `id` 等命令；记录 KNOWN 主机键结果。
5. 改变合成 sshd 主机键后再连：必须出现 CHANGED 审阅；拒绝不写入、不认证，保存后按“停止并重连”处理。
6. 打开 TOTP，确认恢复条目生成正确当前码；从 TOTP 和 SSH 分别进入秘密库设置，核对同一后台秒数／快捷状态；前台切换不重复解锁。
7. 手动锁库、锁屏、0 秒后台到期或 `am kill` 后核对两业务均锁定；已建立 SSH transport 不被主动断开，但新凭据请求被拒。
8. 页面导航／Activity 重建后核对同一 session、通知 Stop、Service owner 释放、无 fd／socket 残留；Doze 按 D4 单独记录。

记录：A／B 设备与用户、APK 身份、库 UUID／代次摘要、每步通过／失败／未确认、截图或日志路径、未覆盖项。测试后销毁一次性库并卸载 fixture／测试包（保留正式应用由用户决定）。

## 已知约束

- `flutter test integration_test/...` 结束会卸载主包并清空库；设备验收应使用安装的 release／候选 APK，不要再跑 integration test。
- 1080 端口被 Clash Meta 占用，动态转发请用 11080 等空闲端口。
