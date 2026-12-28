# 无线 ADB

每次先运行 `adb devices -l`，确认目标 IP、在线状态和型号 PLR110。端口可能变化。将本次确认的完整地址（含端口）设为 `SERIAL`。若无法唯一确定目标，停止操作。

每条设备命令都显式指定目标。只读核对示例如下。

```sh
adb -s "${SERIAL:?}" shell getprop ro.product.model
adb -s "${SERIAL:?}" shell getprop ro.build.display.id
adb -s "${SERIAL:?}" shell getprop ro.build.version.security_patch
```

型号不符时停止。默认不使用 su。提取安装包、修改配置和处置组件均需另行确认。
