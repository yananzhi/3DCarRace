# 03_asphalt · 沥青与标线

状态：主控，已集成，桌面自动验收通过。范围相对于赛道目录（tools/ 位于仓库根）。仅写 twilight_asphalt.gdshader、twilight_paint.gdshader 和本档案。

目标：分尺度骨料和表面法线，区分车道磨痕、修缝与沙边；检查标线读距、远处抗闪烁和两档成本。

- [x] 主控已核对边界。
- [x] 实现：twilight_asphalt.gdshader 沥青骨料法线、刹车、修缝及沙边，twilight_paint.gdshader 标线磨耗，已接线。
- [x] 验证：verify_twilight.gd 两档 13 机位渲染无报错，见 builds/Temp/twilight/road/。

### 主控验收

两档各 7 点隐藏 RoadPaint 对比。484 m 制动区和 539 m 低眼点均有标线，前者亮度增加超过 0.12 的像素估计为 6030 / 5733（流畅 / 标准）。两档两画幅均有 492、548 m 驾驶舱截图。高速闪烁留待人工连续驾驶复核。方法、日志和未测范围见[验收记录](../ACCEPTANCE.md)。
