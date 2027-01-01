# 海港市街 · 接手先读

用户授权按[总计划](MASTER_PLAN.md)连续实施海巷市街写实化。基线 4401dcf，main 原本干净；用 git status、git diff 和 git log --oneline 核对所有改动，不覆盖未提交工作。未发现仓库内需配置的自动续接插件。恢复以磁盘为准。

当前：H09 [整圈预算与优化](tasks/09_perf.md)。reference 为 4401dcf 的隔离副本。交替测量与优化后再跑比赛。 详见 [进度](PROGRESS.md)。

本机根目录 builds/Temp/harbor 下 lab 是隔离副本，先同步变动的源码再测试，绝不能反向覆盖工作区。复现见 [验收](ACCEPTANCE.md)。每次接手先核对目标文件及临时日志；任务与状态一起提交，下一次回写编号。仅本地 Git，不推送。
