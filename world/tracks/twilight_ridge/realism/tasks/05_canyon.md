# 05_canyon · 砂岩峡谷

状态：cliffs，已集成，桌面自动验收通过。范围相对于赛道目录（tools/ 位于仓库根）。仅写 twilight_sandstone.gdshader、twilight_cliffs.gd、assets/cliffs/、authoring/cliffs/ 和本档案。

目标：用 Blender 制作风蚀、裂隙、层理与崩塌模块；融入峡谷和石拱，近处检查重复、背光面和基底。

- [x] 读 AGENTS.md、总计划和美术规范，核对输入、依赖与接线，写入负责人。
- [x] 实现并记录产物路径、调用接口和参数。
- [x] 自检后交主控在两档实际渲染，记录方法、结果和未验证项。
- [x] 主控核对 Godot 导入和两档实拍，再登记验收结果。

### 制作记录

接口：twilight_cliffs.gd 的 static func build(s: RefCounted, detailed: bool) -> void 由主控在地形生成后调用。s 是 twilight_scenery 实例；保持原随机流、原主体岩壁和石拱不变。计划用 Blender 4.5 LTS 制作多组有色顶点风化层、崩落碎石与暗部，定点补缀空旷路缘。

检查点 1：已运行 blender --background --factory-startup --python-exit-code 1 --python world/tracks/twilight_ridge/authoring/cliffs/build_cliffs.py。Blender 4.5.17 导出 assets/cliffs/dry_lake.glb，Shelf 1728 三角面、Spires 1636 三角面，生成时检查封闭流形，读回确认各 1 表面，含 POSITION / NORMAL / COLOR_0。下一步选取放置锚点、测道路净空，原有材质等主控采完分阶段对照。

检查点 2：twilight_cliffs.gd 已写，SHELVES / SPIRES 以里程、横移、缩放、偏转角定位，标准 12 处、流畅去掉缩放 <0.85 的 3 处；共享网格与材质。Python 读 GLB POSITION，按 twilight_track 控制点与 RaceTrack 的 48 段曲线、1.45 m 重采样重建 1799.7295 m 中心线，再每 0.25 m 算距各摆放顶点的距离减半路宽与 4.7 m 路肩，最小余量 3.22 m（567 m 左侧组）。主控负责导入、接线和两档实拍。

检查点 3：主控已采集原版和路面档。twilight_sandstone.gdshader 更新世界坐标岩层、铁质沉积、层间沟槽与近景法线，远处按像素覆盖率衰减。git diff --check 通过。未在子任务中启动 Godot；请主控在 _build_terrain 后调用 build(self, _detailed)，检查 223 m 右侧拱脚、484 m 峡谷入口、540 m 左侧高岩、1185 m 右侧石笋，核对光照、穿插和帧耗；以总体联测结果为准。

### 主控验收

两档均导入 Shelf、Spires 并检查关键网格。隐藏石拱，223 m 约改变 3.6 / 3.8 万像素；隐藏 Spires548，518 m 改变约 3.05 / 3.18 万像素，540 m 已与岩柱并排。1160 m 可见 Spires1197。人工复核背光岩层、坡脚及重复感。方法、日志和未测范围见[验收记录](../ACCEPTANCE.md)。
