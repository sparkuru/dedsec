# Android QEMU 环境

系统使用 Google 的 Android Emulator（基于 QEMU）和官方 AOSP x86_64 镜像，实际运行位置是 `lab-aio:/opt/android-qemu/`。Android 8.0、8.1 和 9–16 均已在远端通过 KVM 启动，并通过 ADB 核对版本和 API。镜像均为 `userdebug`，不包含 Google Play，也不能视为真实 ARM 手机或厂商系统。

本仓库只保留下载引导和启动脚本，不存放 Android 镜像、共享模拟器或运行数据。镜像、模拟器及各版本的 `runtime/` 均保存在 `lab-aio`。2026-12-11 安装 Magisk 和受支持版本的 Vector 后，在远端使用 `du` 测得的占用如下，单位为 GiB，包含运行数据：

| 目录 | Android API | lab-aio |
| --- | ---: | ---: |
| `android-8.0/` | 26 | 4.0 |
| `android-8.1/` | 27 | 4.0 |
| `android-9/` | 28 | 3.1 |
| `android-10/` | 29 | 1.9 |
| `android-11/` | 30 | 1.9 |
| `android-12/` | 31 | 1.9 |
| `android-13/` | 33 | 2.0 |
| `android-14/` | 34 | 2.0 |
| `android-15/` | 35 | 2.2 |
| `android-16/` | 36 | 2.3 |

远端共享 `_sdk/` 约 866 MiB，root 安装包与修补脚本约 20 MiB，保留的 AVD 和脚本备份约 3.8 GiB；整个远端目录约 30 GiB。远端使用稀疏文件，运行数据会随安装应用和使用增长。Android 12 为 API 31，不含 12L/API 32。

本仓库的每个 `android-版本/` 保留 `run.sh` 启动入口。远端对应目录还包含 `image/` 和 `runtime/`：前者有内核、ramdisk、system/vendor 镜像及构建元数据，后者保存 AVD 配置、可写数据和运行日志。远端 `_sdk/` 中的模拟器及 platform-tools 由十个版本共享。

## 通过 SSH 使用

```sh
ssh lab-aio 'cd /opt/android-qemu && ./lab.sh start 16'
ssh lab-aio 'cd /opt/android-qemu && ./lab.sh status 16'
ssh lab-aio 'cd /opt/android-qemu && ./lab.sh adb 16 shell getprop ro.build.version.release'
ssh lab-aio 'cd /opt/android-qemu && ./lab.sh logs 16'
ssh lab-aio 'cd /opt/android-qemu && ./lab.sh stop 16'
```

把 `16` 换成 `8.0`、`8.1` 或 `9`–`15` 可操作其他版本。启动是异步的，`status` 显示 `running` 后再运行 ADB。`lab.sh` 使用普通用户的隔离网络命名空间，模拟器和独立 ADB 的监听留在该命名空间内，通过 SSH 进入；宿主机不新增监听。该命名空间没有外部网络，虚拟机内也不能访问互联网。

按照用户授权，远端 `lsf` 已持久加入 `kvm` 组；已有 SSH 会话需要重新登录才能获得新的组权限。启动配置默认使用两颗虚拟 CPU、4 GiB 数据分区和 2 GiB 内存；模拟器可能自动提高分区或内存的最低值。已关闭快照，用户数据会保留。需要通过 ADB 控制时使用 `lab.sh adb`，不要在宿主机启动共享 ADB 服务。

若本机系统级 SSH 配置存在权限错误，可以使用 `ssh -F ~/.ssh/config lab-aio`，保留用户配置中的别名和密钥。

## Root、Magisk 和 Vector

这些是 AOSP `userdebug` 镜像。原生 ADB shell 可通过 `adb root` 或系统 `su` 获得 root；普通应用的授权管理及 Zygisk 则由 Magisk 提供。远端使用 [Magisk 31.1](https://github.com/topjohnwu/Magisk/releases/tag/v31.1)，并在 Android 8.1–16 安装 [Vector 2.2（3080）](https://github.com/JingMatrix/Vector/releases/tag/v2.2)，启用 Zygisk，保持 SELinux Enforcing。[Vector 的支持范围从 Android 8.1 开始](https://github.com/JingMatrix/Vector/blob/v2.2/README.md#compatibility)，因此 Android 8.0 只安装 Magisk，不包含 Vector。隔离 ADB shell（UID 2000）已单独获得 Magisk `su` 授权，其他应用需各自授权。Magisk 31.1 已移除应用请求 root 时的弹窗，应用首次使用前必须在管理器的 Superuser 页或使用下方脚本预先授权。Vector 自报 libxposed API 102；各项目的实际模块仍需单独验证，特别是针对 API 100/101 编写的模块。

```sh
ssh lab-aio 'cd /opt/android-qemu && ./lab.sh start 16'
ssh lab-aio 'cd /opt/android-qemu && ./lab.sh status 16'
ssh lab-aio 'cd /opt/android-qemu && ./lab.sh adb 16 root'
ssh lab-aio 'cd /opt/android-qemu && ./lab.sh adb 16 shell id'
ssh lab-aio 'cd /opt/android-qemu && ./lab.sh adb 16 shell /data/adb/lspd/cli --json status'
ssh lab-aio 'cd /opt/android-qemu && ./lab.sh adb 16 unroot'
ssh lab-aio 'cd /opt/android-qemu && ./lab.sh adb 16 shell su -c id'
ssh lab-aio 'cd /opt/android-qemu && ./lab.sh stop 16'
```

`lab.sh stop` 在已启动的系统关闭前执行 `sync`；若系统已无响应，`stop 版本 --force` 可以跳过同步，但可能丢失尚未落盘的数据。Vector 状态为 `success: true` 说明守护进程响应，并不代表已经验证具体应用或 Xposed 模块的功能。

为已安装的应用授权，或在测试结束后撤销：

```sh
ssh lab-aio 'cd /opt/android-qemu && ./root-access.sh grant 16 com.example.app'
ssh lab-aio 'cd /opt/android-qemu && ./root-access.sh revoke 16 com.example.app'
```

先启动模拟器并安装应用，再将包名替换为实际包名。脚本只处理 Android 用户 0 的普通应用，检查包名与 UID 的对应关系并拒绝共享 UID；授权会持续生效，直到撤销。请在卸载应用前撤销授权，避免 UID 被后续安装的应用复用。Android 8.0 已用系统计算器验证授权和撤销；Android 10 和 16 已用独立测试应用验证授权、获得 root 和撤销流程。

需要在全新 AVD 上重建时，先停止对应实例，再在远端执行 `./root.sh 16`，将版本号替换为 `8.0`、`8.1` 或 `9`–`15` 可处理其他实例。脚本从官方发布页下载并按固定 SHA-256 校验文件，备份已有 AVD，修补单独的 `runtime/ramdisk-magisk.img`，安装 Magisk 管理器，并在 Android 8.1 及以上安装 Vector；冷启动自检后关闭实例。已有 Magisk、Vector 或修补 ramdisk 时脚本会停止，避免覆盖；启动前请先检查已有数据。下载缓存位于远端 `_downloads/root-stack/`，备份位于 `_backups/`。如果远端下载受限，可以在本机临时下载官方文件并同步到该缓存目录，脚本仍会校验摘要；不要将下载内容放进本仓库。

原始 `image/ramdisk.img` 保持不变。要临时使用原始 ramdisk，可在 AVD 停止时将对应的 `runtime/ramdisk-magisk.img` 改名，重新启用时再改回；`run.sh --stock` 也可显式选择原始 ramdisk。切换 ramdisk 不会自动撤销用户数据分区中的 Magisk 文件；恢复旧 AVD 备份会丢弃备份之后写入的数据，应先检查并另行备份当前数据。

Android 9 的镜像默认使用 system-as-root，会跳过修补后的 ramdisk；使用 Magisk ramdisk 启动时，脚本会关闭该模拟器选项，使用 `--stock` 时保持镜像默认设置。初次修补还会用 `blkid` 核对远端 AVD 缓存镜像与虚拟设备的 UUID，临时挂载该缓存分区供 Magisk 识别 preinit 设备，随后卸载；核对失败时安装会停止。

这些 AVD 是 x86_64。当前 ctOS 发布包为 arm64，不能假定它可在模拟器运行；需要验证 ARM 转译能力，或另行构建 x86_64 版本、使用 ARM 测试设备。Magisk 和 Vector 本身不会解决 ABI 不匹配或 Google Play / Thanox Pro 授权问题。

## 重新下载

`image/`、`runtime/` 和 `_sdk/` 不进入 Git。需要重新准备时，通过 SSH 在目标机器的 `/opt/android-qemu/` 执行 `./install.sh` 下载全部版本，或执行 `./install.sh 8.0`、`./install.sh 8.1`、`./install.sh 9` 等命令下载单个版本和共享工具。不要在本仓库执行下载或启动。安装脚本根据 Google SDK 软件包清单中的 SHA-1 校验压缩包，不覆盖已有目录；全部下载需要数 GiB，解压还需要 `/tmp` 临时空间。

来源：[Google Android 镜像清单](https://dl.google.com/android/repository/sys-img/android/sys-img2-1.xml)、[SDK 工具清单](https://dl.google.com/android/repository/repository2-1.xml)、[Android Emulator 命令行文档](https://developer.android.com/studio/run/emulator-commandline)。
