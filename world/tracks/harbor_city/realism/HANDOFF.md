# 海港市街 · 接手先读

用户授权按[总计划](MASTER_PLAN.md)连续实施海巷市街写实化。基线 4401dcf，main 原本干净；用 git status、git diff 和 git log --oneline 核对所有改动，不覆盖未提交工作。未发现仓库内需配置的自动续接插件。恢复以磁盘为准。

当前：H00–H10 全部完成。先看本机 `builds/Temp/harbor/overview.jpg` 或 `compare.html`。两档两画幅、比赛和最小化窗口复测均通过，详见 [进度](PROGRESS.md) 和 [H10 验收](ACCEPTANCE.md#h10-桌面验收)。人工连续驾驶、Android 真机及跨版本联机未测。收到新反馈从 H11 开始，保留本轮基线。

本机根目录 builds/Temp/harbor 下 lab 是隔离副本，先同步变动的源码再测试，绝不能反向覆盖工作区。复现见 [验收](ACCEPTANCE.md)。每次接手先核对目标文件及临时日志；任务与状态一起提交，下一次回写编号。仅本地 Git，不推送。
