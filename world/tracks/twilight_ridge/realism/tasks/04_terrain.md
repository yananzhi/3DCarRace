# 04_terrain · 地表和路缘

状态：terrain，已集成，桌面自动验收通过。范围相对于赛道目录（tools/ 位于仓库根）。仅写 twilight_dirt.gdshader、twilight_ground.gd 和本档案。

目标：路肩碎砂过渡、冲刷沟与沉积、坡脚起伏，路外贴地；检查接缝和车道净空。

- [x] 读 AGENTS.md、总计划和美术规范，核对输入、依赖与接线，写入负责人。
- [x] 实现并记录产物路径、调用接口和参数。
- [x] 已自检并交主控。
- [x] 主控在两档实际渲染，记录方法、结果和未验证项。

### 制作记录

输入：肩面高度 -0.028 m 与外覆坡顶 -0.105 m 相差 7.7 cm。计划沿原采样缝补斜坡沙舌，少量有体积的坡脚砾石共用 GradedRoadbed 批次；低地、风纹、细石由泥土材质表现。只读原路基与肩宽。由主控在 _build_terrain 后调用 twilight_ground.gd 的 static func build(s: RefCounted, detailed: bool) -> void。

接口确认：主控移除 _build_terrain 末尾旧 GradedRoadbed 生成段，新 build 直接生成这一批次，复用原来藏在肩面下的三角形数量来收口。泥土着色器提供 varying vec2 world_position，供主控接入 10 的遮蔽。旧坡面在路肩外 1 m 以外保持原斜率，匹配 twilight_flora.gd 的高度插值。

完成：twilight_ground.gd 把坡口做成沿路肩外侧起伏 0.26–0.88 m 的沙缘。153–1440 m 布置砾石簇（独立种子 879615），峡谷密度更高、流畅档只保留每簇最大一枚。几何沿用 GradedRoadbed 批次。twilight_dirt.gdshader 用原地形的冲刷沟公式表现低处积土及两侧浅色沉积，细砂、风纹和有暗边的碎石随屏幕覆盖率衰减。

离线验证：按 RaceTrack 48 点/段重建曲线，1.45 m 步距重采样 1242 个断面，复算两侧坡口、坡脚四条带。9936 个三角形水平方向投影均无翻折，最小投影面积 0.135 m²，首尾用世界坐标确定坡口宽度。git diff --check 检查泥土材质通过。未在子任务中运行 Godot；由主控检查 55 m 低眼点、116 m 出镇、540 m 峡谷、957 m 与 1185 m 荒漠坡脚、植被接地及两档帧耗。

### 主控验收

两档均核对 GradedRoadbed、DesertFloor 和遮罩绑定，54、539 m 实测眼高 1.12 m；116、957、1185 m 两画幅复拍成功。中心线和每米肩宽校验与原版一致。人工贴肩查看碎石、坡脚与草基接缝。方法、日志和未测范围见[验收记录](../ACCEPTANCE.md)。
