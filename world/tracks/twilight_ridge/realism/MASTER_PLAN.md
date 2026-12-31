# 暮光公路写实化 · 工程入口

**当前从[第四轮地形记录](tasks/24_relief.md)接手**，看[进度](PROGRESS.md)第一段。以下是首轮历史。

目标是在低角度夕阳下看清干燥路面、真实尺度和有生活痕迹的公路小镇，驶入冷暖交替的砂岩峡谷，再经开阔荒漠回城。只改 twilight_ridge 美术。保留中心线、可驾驶宽度、发车点、检查点、飞行、物理、网络协议与画质默认值。

当前状态见[进度与接续](PROGRESS.md)。[验收与复现](ACCEPTANCE.md)收录同机位对照、两档性能、整圈检查和未验证项。

## 工作顺序
0. 阅读根 AGENTS.md、[进度](PROGRESS.md)、[美术规范](ART_DIRECTION.md)、[验收](ACCEPTANCE.md)。主控先拍两个画质基线。
1. 同镜头只换日光与天空，再加路面，观察天空、车道、阴影变化。
2. 起点 0–150 m 样板：26 m 右侧油站、两侧街面、路灯、路缘。确认比例和读路。
3. 在 Blender 生成可复用资产，保留制作脚本，Godot 管理导入。分组实例化或合并静态网格。
4. 推广至全圈：约 257 m 石拱，399–714 m 收窄峡谷，开放荒漠和 1494 m 后回城。
5. 补落光、贴地、风化与使用痕迹，检查动态视角。
6. 复测同机同档对照、帧耗和可驾驶性；记录限制。禁止用重新打包代替验证。

## 任务与所有权
- [01_lighting · 光照与投影](tasks/01_lighting.md)
- [02_sky · 天空与大气](tasks/02_sky.md)
- [03_asphalt · 沥青与标线](tasks/03_asphalt.md)
- [04_terrain · 地表和路缘](tasks/04_terrain.md)
- [05_canyon · 砂岩峡谷](tasks/05_canyon.md)
- [06_town · 公路小镇](tasks/06_town.md)
- [06b_facades · 街面与远楼](tasks/06b_facades.md)
- [07_gas_station · DRY LAKE FUEL](tasks/07_gas_station.md)
- [08_vegetation · 荒漠植物](tasks/08_vegetation.md)
- [09_roadside · 公路设施](tasks/09_roadside.md)
- [10_details · 接地与生活痕迹](tasks/10_details.md)
- [10b_parked · 小镇停放车辆道具](tasks/10b_parked.md)
- [11_optimization · 集成与性能](tasks/11_optimization.md)

按 Agent C 的系统范围拆工，主控独占共享接线。并发子 Agent ≤ min(7, 实际空槽)，本轮 3；每人只领一个短任务，目标 20–40 轮以内。短任务交接后复用槽位。只有主控运行项目级 Godot 导入与联测，避免并发写缓存。严禁手改 sidecar、动其他未提交改动。
