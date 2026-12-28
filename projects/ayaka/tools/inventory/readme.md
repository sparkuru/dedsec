# 离线应用清点

这两个脚本使用 Python 3.10 及以上版本的标准库，只处理已有快照，不调用 ADB。请先将同一批次的 `metadata/` 和 `index/` 复制到受信任的私有工作目录，保留原件。以下命令在项目根目录执行，参数指向包含这两个子目录的工作副本。

```sh
python3 tools/inventory/build_app_index.py private/work/app-inventory
python3 tools/inventory/build_review_views.py private/work/app-inventory
```

1. `build_app_index.py` 读取 `metadata/` 下的 `packages.xml`、`apex-info-list.xml`、`dumpsys-package.txt`、用户 0 和 999 的 `pm-user-*.txt`、`pm-apex-user-*.txt`、`user-*-restrictions.xml`，以及文件扫描结果（含 `system-all-files.nul`、`system-extra-files.nul`）。扫描记录以制表符分隔字节数与路径，以 NUL 结尾。脚本更新包、APEX、路径等 CSV 索引。
2. `build_review_views.py` 还需要 `metadata/usage-package-names.txt` 及 `index/` 中已有的 `apk-manifests.csv`、`manifest-components.csv`、`manifest-permissions.csv`。它更新分类 CSV 和 `review-summary.json`，仅在文件不存在时创建 `app-review.md` 和 `unmatched-review.md`。已有勾选、备注与重点标记保留，新增条目不会自动合入旧表。

## 适用范围

- 格式按 Android 16 的历史快照验证。其他用户编号、时区（安装时间按 UTC+8 转换）或系统输出格式可能需要调整。清点按用户、应用、APEX 和文件路径分别计数。摘要包含 SystemHelper 的精确包名及路径关键词统计，无法判断代码是否运行或数据是否外发。
- 不分发采集数据。输出可能包含应用包名、安装时间、使用线索与路径。仅在私有目录内处理，不要把生成物加入 Git。需要重新生成完整审阅表时使用新的工作副本，单独保留手工审阅表。
