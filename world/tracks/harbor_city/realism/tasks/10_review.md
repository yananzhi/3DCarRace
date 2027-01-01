# H10 · 整圈验收和交接

[总计划](../MASTER_PLAN.md) · 前置 [整圈预算与优化](09_perf.md) · ACCEPTANCE.md、PROGRESS.md

验收：两档两画幅、固定视角+实际比赛、对照图、错误日志、路线复核；注明人工和真机边界。

完成。核对 H09（8522f08）与 lab 运行源码、资源和验证脚本一致。review、review43 两档路线均为 4201035742。lap、lap43 两档均跑完，4:3 另以 final43 复跑退出 0。每圈 44.77 s、峰值 187.5 km/h、12 张。

原版比赛用 reference 的 baseline_lap、refdraw43。共 80 组定点、48 组比赛对照，见本机 `builds/Temp/harbor/compare.html` 和 `overview.jpg`。修复验收脚本在窗口被遮挡时等待绘制的问题，最小化窗口两档复跑通过。日志、复现方法、人工与真机边界见[验收](../ACCEPTANCE.md#h10-桌面验收)。
