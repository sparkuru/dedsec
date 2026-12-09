# 无线 ADB 程序化开启与端口获取：桌面调研

日期：2026-12-07
状态：桌面资料调研，未在目标设备实测；不构成实现、兼容性或验收结论。

## 结论摘要

1. 无线调试的开关是 `Settings.Global.ADB_WIFI_ENABLED`（键名 `adb_wifi_enabled`）。`AdbService` 注册 ContentObserver，值变化时启停 adbd 的 TLS server；写入该设置需要 `WRITE_SECURE_SETTINGS`（signature|privileged），以 root 执行 `settings put` 可满足，普通 App 直接写会被拒绝。
2. 实际调试连接端口的权威来源是 adbd 写入的系统属性 `service.adb.tls.port`；framework 自己也轮询该属性（最长 10 秒，`-1` 表示 adbd 启动失败），随后通过 mDNS 发布 `_adb-tls-connect._tcp`。
3. 端口是随机选择的，不能假定 5555；关闭／重开无线调试、Wi-Fi 状态变化后端口可能改变。
4. 启用时 framework 会校验当前 Wi-Fi 的 BSSID／SSID 是否已信任；未连接 Wi-Fi 或网络未信任时会把 `adb_wifi_enabled` 复位为 0。因此“写入设置成功”不等同于“无线调试已开启”，必须读回设置并读到有效端口。
5. 普通 App 无法调用 `IAdbManager.getAdbWirelessPort()`（需要 `MANAGE_DEBUGGING`，signature|privileged）；root 读系统属性是可行替代。
6. 配对服务端口与调试连接端口不是同一个；本任务只需要连接端口，配对由用户自行完成。

## 证据

| 结论 | 证据 | 来源 |
| --- | --- | --- |
| 设置键与监听路径 | `AdbService` 注册 `Settings.Global.ADB_WIFI_ENABLED` 的 ContentObserver，变化后调用 `setAdbEnabled(..., WIFI)` | [AdbService.java](https://android.googlesource.com/platform/frameworks/base/+/master/services/core/java/com/android/server/adb/AdbService.java) |
| 未连接 Wi-Fi／网络未信任会复位设置 | `MSG_ADBDWIFI_ENABLE` 中 `getCurrentWifiApInfo()` 为空或 `verifyWifiNetwork()` 失败时执行 `putInt(ADB_WIFI_ENABLED, 0)` | [AdbDebuggingManager.java](https://android.googlesource.com/platform/frameworks/base/+/master/services/core/java/com/android/server/adb/AdbDebuggingManager.java) |
| adbd 端口写入属性、framework 轮询 | `AdbConnectionPortPoller` 轮询 `service.adb.tls.port`，最多 10 秒；`-1` 表示失败；随后发布 mDNS `_adb-tls-connect` | [AdbDebuggingManager.java (android-16.0.0_r1)](https://raw.githubusercontent.com/aosp-mirror/platform_frameworks_base/android-16.0.0_r1/services/core/java/com/android/server/adb/AdbDebuggingManager.java)、[adb_wifi.md](https://android.googlesource.com/platform/packages/modules/adb/+/HEAD/docs/dev/adb_wifi.md) |
| 属性含义 | `persist.adb.tls_server.enable` 随开关变化；`service.adb.tls.port` 由 adbd 设置为实际端口；`_adb-tls-connect`／`_adb-tls-pairing` 通过 mDNS 发布 | [adb_wifi.md](https://android.googlesource.com/platform/packages/modules/adb/+/HEAD/docs/dev/adb_wifi.md) |
| 普通 App 取端口需系统权限 | `IAdbManager.getAdbWirelessPort()` 要求 `MANAGE_DEBUGGING` | [IAdbManager.aidl](https://android.googlesource.com/platform/frameworks/base/+/refs/heads/main/core/java/android/debug/IAdbManager.aidl) |
| shell/root 实测路径 | `settings put global adb_wifi_enabled 1` 可开启；root 下用 `netstat` 找到 adbd 监听端口 | [XDA 指南](https://xdaforums.com/t/guide-how-to-enable-adb-via-wifi.4651610)（社区验证，非 AOSP 保证） |
| App 侧读取端口 | `settings put --user current global adb_wifi_enabled`；root 下 `getprop service.adb.tls.port` | [wireless-adb-switch](https://github.com/Smooth-E/wireless-adb-switch/blob/main/app/src/main/java/moe/smoothie/wadbs/WirelessDebugging.kt)（第三方实现，非官方） |

## 建议的探测顺序（待实测）

1. 确认 Wi-Fi 已连接；未连接时无线调试无法保持开启。
2. 若 `settings get global adb_wifi_enabled` 已为 `1` 且 `getprop service.adb.tls.port` 是有效端口，可直接复用，不必重新开关。
3. 否则以 root 执行 `settings put --user current global adb_wifi_enabled 1`。
4. 轮询 `getprop service.adb.tls.port`，上限参考 framework 的约 10 秒；区分：属性为空（尚未写入）、`-1`（adbd 启动失败）、`1..65535`（有效端口）。
5. 读回 `settings get global adb_wifi_enabled` 复核是否仍为 `1`；若被系统复位，按“Wi-Fi 未连接或当前网络未信任”类失败反馈，不返回端口。

## 风险与未验证项

- 目标设备／ROM 未确定；社区验证覆盖 OmniROM、ASUS 等，不代表所有 OEM 实现一致。
- SELinux 策略、root 管理器（如 Magisk／KernelSU）差异及 `settings` 命令可用性未验证。
- 开发者选项是否必须开启、`adb_enabled`（USB 调试）是否为无线调试的前置条件，未在 AOSP 文档中确认，需实测。
- “当前 Wi-Fi 未信任”时系统是否弹出对话框、对话框是否阻塞、ctOS 能否感知，取决于设备 Settings 实现；ctOS 不应假设能自动完成首次信任。
- 开启无线调试本身扩大了设备攻击面：TLS server 在局域网监听，端口可被 mDNS 发现。授权门槛、开启时长与自动关闭／恢复原设置的策略需产品确认，符合项目对新增后台能力和系统状态修改的约束。
- 读到有效端口只说明本机系统已监听；不代表发送端可达、已配对或已连接，回执措辞须与此一致。
- 无线调试开关是否跨重启保持、Wi-Fi 断开后如何变化，需以目标设备实测为准，本调研不作断言。

## 参考

- [AOSP adb_wifi.md](https://android.googlesource.com/platform/packages/modules/adb/+/HEAD/docs/dev/adb_wifi.md)
- [AdbService.java](https://android.googlesource.com/platform/frameworks/base/+/master/services/core/java/com/android/server/adb/AdbService.java)
- [AdbDebuggingManager.java](https://android.googlesource.com/platform/frameworks/base/+/master/services/core/java/com/android/server/adb/AdbDebuggingManager.java)
- [IAdbManager.aidl](https://android.googlesource.com/platform/frameworks/base/+/refs/heads/main/core/java/android/debug/IAdbManager.aidl)
- [XDA：How to enable adb via WiFi](https://xdaforums.com/t/guide-how-to-enable-adb-via-wifi.4651610)
- [wireless-adb-switch](https://github.com/Smooth-E/wireless-adb-switch)
