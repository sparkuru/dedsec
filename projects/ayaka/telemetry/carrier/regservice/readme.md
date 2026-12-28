# RegService

`com.coloros.regservice` 在 PLR110 上有历史本地记录和联网证据。2026-12-28 仅复核包状态，当前采集行为仍待确认。

## 包状态

2026-11-13 和 2026-12-28，普通 `pm list packages -u --user 0` 均漏列此包。后一次通过 `pm path --user 0 com.coloros.regservice` 和 `dumpsys package com.coloros.regservice` 查到版本 16.0.1，用户 0 已安装。漏列原因未确定。

## 离线复核普通列表漏列

同一个包在用户 0 的安装登记与普通列表中是否一致？使用 2026-11-13 的同批次快照，先按精确包名找到当前登记行，再比较安装状态与普通列表标记。这样可以排除系统原版记录和其他用户的干扰。

在项目根目录运行以下命令。需要 Python 3 和本地归档，无需连接手机。若要从原始元数据重建表格，可先在独立副本上运行[离线清点工具](../../../tools/inventory/readme.md)，再替换下方的 CSV 路径。

```sh
python3 - private/clean-my-coloros/task-20261113/app-inventory/index/packages.csv <<'PY'
import csv
import sys

with open(sys.argv[1], encoding="utf-8", newline="") as source:
    rows = [r for r in csv.DictReader(source)
            if r["package"] == "com.coloros.regservice" and r["record_type"] == "active"]
if len(rows) != 1:
    raise SystemExit(f"Expected one active record, found {len(rows)}")
row = rows[0]
print("installed:", row["user_0_installed"], "listed:", row["user_0_pm_list_u"])
PY
```

这份快照输出 `installed: true listed: False`，即用户 0 已安装，普通列表未列出。若两项均为真，该快照没有复现漏列。缺少唯一登记行时，先复核输入范围。这个对照只能验证当时两种查询结果的差异，不能解释漏列原因或证明数据外发。

## 证据边界

| 问题 | 已知情况 |
| --- | --- |
| 是否有权访问 | 本轮未复核权限和 AppOps。授权本身无法证明实际访问。 |
| 本地保存了什么 | 2026 年 11 月的历史核查在数据库中发现应用使用、SIM 和网络记录。 |
| 是否联网 | 历史缓存支持带 IMEI 参数的请求曾得到网络响应。 |
| 具体外发字段 | 未保留 POST 原始请求体，无法确认哪些本地记录随请求上传。 |
| 最终接收方 | 现有证据不足以确认最终接收方及后续转发情况。 |

历史依据见本地归档 `private/clean-my-coloros/` 下的 `checklist.md` 和 `task-20261105/noir-ocr-check/verification.txt`。涉及个人标识的原值留在本地。

[返回隐私检查清单](../../checklist.md)
