# 07_gas_station · DRY LAKE FUEL

状态：fuel，已集成，桌面自动验收通过。范围相对于赛道目录（tools/ 位于仓库根）。仅写 twilight_fuel.gd、assets/fuel/、authoring/fuel/ 和本档案。

目标：用 Blender 做本站雨棚、加油机、便利店与招牌；增加灯下亮区、使用痕迹；检查朝向、净空、路面高度。

- [x] 读 AGENTS.md、总计划和美术规范，核对输入、依赖与接线，写入负责人。
- [x] 实现并记录产物路径、调用接口和参数。
- [x] 自检并交主控。
- [x] 主控在两档实际渲染，记录方法、结果和未验证项。

### 制作记录

锚点 26 m、右路肩外 14.3 m，前院标高 -0.08 m；沿路 X、临路 -Z。距路肩至少留 2 m 给路灯，地块宽 28 m。构建入口 twilight_fuel.gd 的 static build(s: RefCounted, detailed: bool)，由主控替换原 _town_fuel_stop。按表面合批，在地坪顶点色制作遮蔽、灯池、油迹，不增加实时灯。

Blender 4.5.17：从仓库根运行 `blender --background --factory-startup --python-exit-code 1 --python world/tracks/twilight_ridge/authoring/fuel/build_fuel.py`，产出 `assets/fuel/dry_lake.glb`。构建脚本无外部资产依赖。小细节节点 PumpDetails 流畅/标准分别裁剪到 42/74 m。

自检：读取 GLB JSON 和二进制索引、位置、法线、颜色。尺寸 28 × 24 m，前院向上表面积 672 m²，距肩 2.3 m，全部三角面属性有限值。剔除文字轮廓的共线三角形后，油价牌文字 421 面均朝向起点。主体 6,821 面、细节 1,416 面，合计 5 个材质批次，646,060 字节。

交接：主控已收到接口，替换 _build_town() 原调用，移除旧方法。现场看 10–20 m 右侧：站牌字向、门店灯色、雨棚下落地、PumpDetails 距离变化。子任务未单独运行 Godot 导入或修改 sidecar。

### 主控验收

两档均找到 DryLakeFuel 与 PumpDetails，9 m 分别隐藏后，主体约影响 10.3 / 11.0 万像素，细节约 2000 / 2172 像素。见 station/ 与 final/ 同机对照。油价牌远读、软管裁剪与地面衔接待人工复核。方法、日志和未测范围见[验收记录](../ACCEPTANCE.md)。
