# 海港市街 · 接手先读

用户授权按[总计划](MASTER_PLAN.md)连续实施海巷市街写实化。基线 4401dcf，main 原本干净；用 git status、git diff 和 git log --oneline 核对所有改动，不覆盖未提交工作。未发现仓库内需配置的自动续接插件。恢复以磁盘为准。

当前：H04 [街沟与防撞墙](tasks/04_edge.md)。已完成 H00–H03，详见 [进度](PROGRESS.md)。接下来处理防撞墙、排水与标线。harbor_ground.gdshaderinc 是共用噪声入口，后面 H07 将加地面遮罩。

本机根目录 builds/Temp/harbor 下 lab 是隔离副本，先同步变动的源码再测试，绝不能反向覆盖工作区。复现见 [验收](ACCEPTANCE.md)。每次接手先核对目标文件及临时日志；任务与状态一起提交，下一次回写编号。仅本地 Git，不推送。
