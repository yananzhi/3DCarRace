# 09_roadside · 公路设施

状态：roadside，已集成，桌面自动验收通过。范围相对于赛道目录（tools/ 位于仓库根）。仅写 twilight_roadside.gd、twilight_rail.gdshader、assets/roadside/、authoring/roadside/ 和本档案。

目标：改进波形钢护栏、立柱及反光件，增加小镇电线杆、垂落电缆，保持弯向标识清晰。

- [x] 读 AGENTS.md、总计划和美术规范，核对输入、依赖与接线，写入负责人。
- [x] 实现并记录产物路径、调用接口和参数。
- [x] 离线净空自检并交主控。
- [x] 主控在两档实际渲染，记录方法、结果和未验证项。

### 制作记录

检查点 1：原护栏是高 26 cm 的箱梁，每 6 m 一个支柱，反光片部分嵌入箱梁。拟改为双面金属 W 截面，沿用 GuardRails、RoadsidePosts、LightsAndReflectors 三个批次；在左侧街区增加木杆横担、变压器与有垂度的架空线，避开右侧加油站与标牌。保持原地形、路线、灯位、弯向及制动牌。已通知主控接线：在 _build_road() 原 _has_guardrail 分支调用 Roadside.beam(self, inner_rail, s0, s1, w0 + shoulder0, w1 + shoulder1, side)；在 _build_safety_furniture() 仅保留 posts 的声明与弯向、制动牌，用 Roadside.build(self, _detailed) 替换旧立柱循环。

检查点 2：twilight_roadside.gd 已完成，接口与检查点 1 一致。钢梁以原采样点建四折面，首尾都有支柱；反光片为一片双面四边形，避免嵌入。镇左侧电杆在路肩外 3.1 m，-225 至 154 m 共 10 根，流畅 / 标准分别以 6 / 10 段细分架空线。未使用随机函数和额外材质、灯源或脚本节点。

检查点 3：Python 离线按每段 48 点、最大间隔 1.45 m 重采样曲线（全长 1799.72946 m），7 段护栏合计 695 格、187 支柱。按每格 5 点抽样，钢梁内缘距路肩边界最小约 3.1 cm。电杆扣除杆径后距路肩约 2.93 m；每跨 41 点抽样，临路侧导线中心距路肩约 1.69 m 以上，最低点高约 8.57 m。尚未运行 Godot，由主控检查 -18、55、1640 m 木杆电线，以及 223、484、540、957 m 反光和弯向提示。

### 主控验收

在 484、540 m 隐藏 GuardRails 两档均约改变 1.3–1.5 万像素；957 m 也测到变化。-18、55、1640 m 有两档两画幅实拍，电杆与架空线共用 RoadsidePosts。人工驾驶再看弯向提示、反光片和细线闪烁。方法、日志和未测范围见[验收记录](../ACCEPTANCE.md)。
