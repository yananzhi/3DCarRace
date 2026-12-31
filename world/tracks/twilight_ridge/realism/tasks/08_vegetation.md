# 08_vegetation · 荒漠植物

状态：flora，已集成，桌面自动验收通过。范围相对于赛道目录（tools/ 位于仓库根）。仅写 twilight_flora.gd、assets/flora/、authoring/flora/ 和本档案。

目标：制作可复用的仙人掌和沙生植物，按地貌成簇布置，控制重复、透明开销与视距。

- [x] 读 AGENTS.md、总计划和美术规范，核对输入、依赖与接线，写入负责人。
- [x] 实现并记录产物路径、调用接口和参数。
- [x] 自检后交主控在两档实际渲染，记录方法、结果和未验证项。
- [x] 主控整合验收：Godot 导入与两档画面、图元、运行日志。

### 制作记录

输入：已确认 Blender 4.5.17 LTS。先生成双面不透明顶点色模型，再按道路距离和地貌布置。由主控在地表生成后调用 twilight_flora.gd 的 static func build(s: RefCounted, detailed: bool) -> void；s 为现有场景构建器。项目导入及运行均交主控。

里程碑一：在仓库根目录以 Blender 4.5 执行 `blender -b --factory-startup --python-exit-code 1 --python world/tracks/twilight_ridge/authoring/flora/mojave.py`，输出 `assets/flora/mojave.glb`（106828 字节）。原型 Joshua 741、Saguaro 604、Grama 78 三角面；GLB 解析自检通过，三网格均单表面、带 COLOR_0 与 NORMAL、无退化面。

里程碑二：`twilight_flora.gd` 采用独立种子 310276，153–1390 m 区间按冲刷沟和路肩跨度布置。高植被避开收窄段，用全路投影复核净空；草和树分别按 104、190 m 分块。流畅档草簇每处最多两丛，视距草 109 m / 树 220 m；标准档草 158 m / 树 310 m，仅树和仙人掌开投影。材质为不透明双面顶点色，基部明度降低。

自检：由控制点按 48/段重建中心线，沿路每米抽样两侧最近种植带；结合 GLB 顶点最大水平半径（草 0.77 m、树 3.28 m），距路肩边界估算余量草约 0.78 m、树约 1.32 m。仅为离线检查。下一步由主控在地形后调用 `preload("res://world/tracks/twilight_ridge/twilight_flora.gd").build(self, _detailed)`，检查 170–385 m、820–1380 m 两档接地、背光和裁剪。若路基包边高度改变，需同步 _place() 里的 -0.105 至 -0.32 m 插值。

### 主控验收

实际加载两档均为 13 株 Joshua、11 株 Saguaro，Grama 草丛为 298 / 542 个实例。223、484、539、957、1185 m 隐藏植被复测，全部有像素变化。最终裁剪距离草 100 / 125 m，树 200 / 255 m，取代初版参数。人工复核高速裁剪和根部接地。方法、日志和未测范围见[验收记录](../ACCEPTANCE.md)。
