# 隐私与系统遥测

从[隐私检查清单](checklist.md)选择问题，结合[设备清单](../device/inventory/readme.md)核对版本和用户范围。重点标记只表示审阅顺序，勾选仅记录进度。

| 研究方向 | 入口 |
| --- | --- |
| 运营商相关 | [RegService 的本地记录与历史联网](carrier/regservice/readme.md) |
| 厂商服务 | [系统遥测与安全服务](oplus/readme.md) |
| 第三方组件 | [应用与嵌入式 SDK](third-party/readme.md) |

目录按功能线索归类，接收方需要独立证据。优先采用有代码、抓包或可复现步骤的独立研究，注明设备、版本和日期。厂商声明、通报及报道只作背景，缺少通报也不能证明安全。这里只保存脱敏结论。

## 独立研究索引

从历史检查清单保留的参考资料，尚未在本轮重新核验。复核时先比对机型、系统构建号和组件版本，再查找可重现的代码路径或网络证据。

- ColorOS 相关线索见 [RegService 遥测研究](https://github.com/poppis-xin/coloros-regservice-telemetry) 和 [ColorOS 隐私审计](https://github.com/tomac4t/coloros-privacy-audit)。
- 跨设备比较可参考 [HyperOS DM 报告](https://github.com/acxun/hyperos-dm-report) 和 [Android 手机隐私研究](https://arxiv.org/abs/2302.01890)。其他设备的观察结果不能直接推定到 PLR110。
- 输入法问题可参照 [Citizen Lab 键盘应用研究](https://citizenlab.ca/research/vulnerabilities-across-keyboard-apps-reveal-keystrokes-to-network-eavesdroppers/) 确定需要核对的版本和网络行为。
