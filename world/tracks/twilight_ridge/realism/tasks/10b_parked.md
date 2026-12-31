# 10b · 旧皮卡与临街停车

状态：parked，已集成，桌面自动验收通过。独占本档案、twilight_parked.gd、authoring/parked/、assets/parked/。道具与可驾驶车型相互独立，禁止改动共享脚本或注册表。

- [x] 与主控约定在 _build_town 后调用 twilight_parked.gd 的 static func build(s: RefCounted, detailed: bool)。
- [x] Blender 生成单一不透明网格，复核尺寸、颜色和面数。
- [x] 定位 2–3 个店前车位，复核头尾、车轮与电杆净空。
- [x] 交主控导入、两档实拍、地面光照图验收。

接续 1：复核地坪标高为 -0.12 m，选择 19 m 左商店前与 -165 m 右车库前，分别微斜平行停车与车头朝外。沿用地块坐标系，绕开路灯、棕榈、电杆与防撞柱。预定运行时节点 ShopPickup、GaragePickup，共享 assets/parked/pickup.glb 的单一顶点色网格。由主控负责 Godot 导入和联测。

接续 2：在工程根运行 `blender -b --factory-startup --python-exit-code 1 --python world/tracks/twilight_ridge/authoring/parked/build_pickup.py`。Blender 4.5.17 生成 assets/parked/pickup.glb，5.181 × 2.374（含外镜）× 1.806 m，实轮拱、轮毂、内凹车斗、双色车顶、保险杠、圆灯，车头沿街区局部 +X。读回单个 Pickup 网格，1 个表面、24 种不透明顶点色、1990 个非退化三角形，136348 字节。两车共用网格，流畅 / 标准档可见距离 102 / 155 m。

接续 3：用 Python 按 RaceTrack 48 段曲线与 1.45 m 重采样重建 1799.72946 m 中心线。每 5 cm 采样附近道路，按含外镜的旋转包围盒复算两处车位，距路肩余量约 2.93 / 2.38 m，距地坪边缘最少 1.66 m，距长凳或防撞柱最少 2.40 m，距电杆、路灯、棕榈树干分别至少 15.95、7.63、1.56 m。四轮最低点共面，贴合 -0.12 m 地坪。请主控在 5 m 左移 9 m 看 ShopPickup、1630 m 右移 9 m 看 GaragePickup，重烘后检查两档。子任务未运行 Godot。

### 主控验收

两辆皮卡已导入并纳入最终光影采集。5 m、1630 m 机位各横移 9 m，眼高 1.6 m。两档分别隐藏 ShopPickup、GaragePickup，前者改变约 1.05 / 0.96 万像素，后者约 1.18 / 3.44 万像素。两种画幅均已实拍，车轮接地与停车角度可从「新增机位」人工复查。见[验收记录](../ACCEPTANCE.md)。
