# 执行与验证
- [x] 记录 du -sh build、df 及工作树状态。用 rg -n 'stock-run|build/|BUILD_ROOT' android hako 和全项目引用核对间接依赖、忽略文件、挂载和活跃进程。逐组登记删除和保留理由。
- [x] 核对 design/dependencies.md 和原生构建脚本，提取必需输入与重建规则，更新所有受影响调用方。检查 git diff --check 和改动脚本的 bash -n。
- [x] 优先在 lab-aio 隔离快照使用 ./hako flutter pub get、./hako flutter analyze、./hako current 验证。按实际变更核对原生基线摘要、执行受影响的原生构建与 host 测试，记录具体命令。共享模块变更时运行 ./hako flutter test。不得带入旧 build、签名私钥或未授权设备。
- [x] 确认隔离测试修改有完整副本。按已核准清单清理历史工具链、重复测试环境和可再生中间文件。任何无法重建的必需输入保留原位，记录阻塞项。
- [x] 核对清理后路径、实际占用和工作树差异。同步 design 索引、依赖说明、变更与验证记录。

## 归档结果

工作提交 `84ff872`。build 从 19.47 GiB 降至 6.74 GiB。无旧 build 的隔离打包和宿主测试通过。固定编译对象仍依赖约 103 MiB 的校验副本，未验证仅凭上游源码重建。详见项目 design/verification.md 的 cleanup1228 和 design/dependencies.md 的 baseline1228。
