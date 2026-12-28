# ctOS

个人自用 机器人 操作终端

## features

```text
ctOS
├── 概览
│   ├── 设备信息, 看系统版本, 内存, 电量, 温度和存储
│   ├── 网络概览, 按接口看实时流量, IP, DNS 和路由
│   ├── 网络接口, 查地址, MTU, 收发包和丢包, 诊断指定接口
│   └── 连接检索, 按 IP, 端口, UID 或包名查 TCP / UDP 连接
├── 工作台
│   ├── Authenticator, 离线生成验证码
│   ├── 密码生成, 编码与哈希, 文件加解密
│   ├── IP 查询, 支持 IP 和域名
│   ├── HFTP 文件服务, 共享本机目录
│   └── Python 3 环境, 运行脚本, 查看任务历史
├── 终端
│   ├── 应用 Shell, 用应用权限执行本机命令
│   ├── Root PTY, 授权后用 Root 权限执行本机命令
│   └── SSH, 连接远端主机
└── 设置
    ├── 外观, 跟随系统或手动切换深浅色
    ├── 数据导出, 预览并保存设备, 网络和连接快照
    ├── 安全, 管理秘密库, 主口令, 快捷解锁和加密备份
    └── 关于, 查看版本, 检查更新
```

## usage

首次启动会申请一次 Root, 拒绝了也能用, 部分接口计数和连接信息需要 Root

## build

新工作区打包前先准备 [SSH 原生基线](design/dependencies.md#baseline1228)。保留 `.devhome/ctos-baseline/`，清理构建输出用 `./hako flutter clean`。

装好 Docker, 在项目目录下跑

```sh
./hako flutter pub get
./hako flutter analyze
./hako flutter test
./hako current
```

第一次会把工具链放到 `.devhome/`, 需要联网\
从宿主机切到容器碰到旧路径报错, 先跑 `./hako flutter clean`, 再从 `pub get` 开始

`./hako current` 生成 arm64 的 APK 和 `dist/SHA256SUMS`\
这里用的是 debug 签名, 和正式包签名不同, 不能互相覆盖安装

```sh
(cd dist && sha256sum -c SHA256SUMS)
adb install -r dist/ctos-current-arm64.apk
```

本机有 Flutter 和 Android SDK 也可以直接编译

```sh
flutter pub get
flutter build apk --release --target-platform android-arm64
```

APK 在 `build/app/outputs/flutter-apk/app-release.apk`

## manual

- [设计索引](design/README.md)
- [兼容性](design/compatibility.md)
- [验证记录](design/verification.md)
- [变更历史](design/changelog.md)
- [工作台扩展](design/portable-workbench.md)
- [文件服务](design/portable-tools.md)
- [SSH](design/ssh-terminal.md)
- [依赖](design/dependencies.md)
