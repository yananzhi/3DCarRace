# 海港市街 · 接手先读

用户授权按[总计划](MASTER_PLAN.md)连续实施海巷市街写实化。基线 4401dcf，main 原本干净；用 git status、git diff 和 git log --oneline 核对所有改动，不覆盖未提交工作。未发现仓库内需配置的自动续接插件。恢复以磁盘为准。

当前：[第二轮 H11–H14](tasks/11_structures.md)，用户要求重做建筑和集装箱骨架。H10 的 cb1015a 为基线，已解出到本机 h10。先加近景对照，再改模型。详见 [进度](PROGRESS.md)。

本机根目录 builds/Temp/harbor 下 lab 是隔离副本，先同步变动的源码再测试，绝不能反向覆盖工作区。复现见 [验收](ACCEPTANCE.md)。每次接手先核对目标文件及临时日志；任务与状态一起提交，下一次回写编号。仅本地 Git，不推送。
