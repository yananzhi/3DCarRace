# AGENTS.md · Dusk Ridge（暮光公路）项目约定

本文件是**所有 AI Agent 与人类协作者的共同契约**。DeepSeek Harness、ChatGPT Codex 以及其他任何 Agent 在
本仓库改动文件前必须先读完本文。约定与代码冲突时，以本文为准，并把代码改到符合约定——不要反过来改约定
（除非经人类确认后同步更新本文件）。

---

## 0. 当前项目状态（一句话）

Godot 4.6.3、GL Compatibility 渲染器的局域网赛车游戏。当前**只有一辆车 `luce_spider`**，
正在进行「三辆车并行建模 + 多车系统」的扩展，**`art/cars/luce_spider/` 目录结构已经约定但尚未迁移**（见 §6）。

---

## 1. 项目拓扑（先认路）

```
3DCarRace/
├── main.tscn / project.godot      # 入口与工程配置（主场景 main.tscn → game/main.gd）
├── art/                           # 美术资产
│   ├── cars/                      # ★ 车辆 3D 资产（唯一被游戏加载的车辆目录）
│   ├── fonts/  icon.png
├── game/                          # 游戏核心逻辑（.gd）
├── ui/                            # 界面（.gd + .gdshader）
├── net/                           # 局域网联机（net/lan.gd）
├── world/                         # 赛道与场景（.gd + .gdshader）
├── tools/                         # 建模工具及 Windows、Linux、macOS 编译脚本
├── builds/                        # 导出产物（已 gitignore）
├── DEPS/                          # 本机工具链（Godot 编辑器，已 gitignore，不入库，见 README 构建一节）
├── Luce-Spider.blend / .glb       # ★ 原作源文件，暂留在根目录（见 §6.3）
└── AGENTS.md                      # 本文件
```

**车辆关键链路**（改任何一环都要顺着这条链检查）：

```
art/cars/<id>.tres            CarSpec 资源实例（id / 模型 / 手感 / 材质键）
  └─ game/car_catalog.gd:4    CARS 数组 preload 登记 ← 唯一注册入口
       └─ game/car_visual.gd  RoadCarVisual.configure() 实例化并接管轮子/车身/灯
            ├─ game/showroom.gd   车库展示
            └─ game/road_race.gd  比赛
```

---

## 2. 硬性规则（HARD RULES，违者视为破坏构建）

### 2.1 三个 Agent 各自的工作边界

三个人并行，**绝对禁止修改不属于自己的文件**：

| 角色 | 独占可写 |
|---|---|
| Agent A（车 1） | `art/cars/<car_a>/` 整目录（含该车 `.import`） |
| Agent B（车 2） | `art/cars/<car_b>/` 整目录（含该车 `.import`） |
| Agent C（系统/共享） | `game/`、`ui/`、`tools/`、`net/`、`world/`、`AGENTS.md`、`README.md` |

**共享文件清单，任何人不得自行改动**，只有 Agent C（或人类）可以改：

```
game/car_catalog.gd      # 车辆注册表
game/car_spec.gd         # CarSpec 字段定义
game/car_visual.gd       # 车辆运行时装配
game/showroom.gd         # 车库取景
tools/prepare_car.py     # 建模衍生脚本
net/lan.gd               # 车 id 网络校验
game/profile.gd          # 默认车 id
```

需要别人改共享文件时：**不要自己动，在交付说明里写清楚「需要 CarCatalog 追加 X」**。

### 2.2 禁止修改的文件类型

- **任何 `*.uid`、`*.import` 文件**：Godot 自动生成，手改会破坏资源引用。
  `.glb` 改名/移动后对应的 `.import` 由 Godot 重新生成，**不要手工搬运或编辑**。
- **`.godot/` 整个目录**：编辑器缓存，已 gitignore。
- **`builds/`**：导出产物，已 gitignore。
- **根目录 `Luce-Spider.blend` / `Luce-Spider.glb`**：原作输入，见 §6.3。

### 2.3 资源路径

- 必须使用 `res://` 绝对风格路径，**禁止相对路径、禁止反斜杠**、禁止绝对文件系统路径。
- 车辆 `.tres` 里的 `ext_resource` 只允许引 `res://art/cars/<id>/` 下的资源。
- 不要在没有登记进 `CarCatalog` 的情况下把模型放进 `art/cars/` 根目录。

---

## 3. 单车目录结构（约定，按此建设）

每辆车一个目录，**自包含**：

```
art/cars/<car_id>/
├── car.tres                    # CarSpec 实例。文件名固定为 car.tres
├── body.glb                    # 车库/近距离高模
├── body.glb.import             # ← Godot 生成，禁止手改
├── body_race.glb               # 比赛远景低模
├── body_race.glb.import        # ← Godot 生成，禁止手改
├── cockpit.glb                 # 本车独立的车内视角模型
├── cockpit.glb.import          # ← Godot 生成，禁止手改
├── paint_albedo.png            # 可选：贴图（albedo / normal / ORM 前缀命名）
└── thumb.png                   # 可选：车库列表缩略图，512×512 透明底
```

**为什么这次切换用 `art/cars/<id>/body.glb` 而不是 `art/cars/<id>.glb`**

理由（需在迁移时一次性用上，见 §6）：
1. 目录本身即命名空间，文件名不含车名也不会冲突；
2. 每辆车「模型 + 贴图 + 缩略图 + 规格」聚合在一处，删除/复制一辆车 = 删除/复制一个目录；
3. `body.glb`、`body_race.glb`、`cockpit.glb` 使用固定文件名，便于导入脚本统一处理。

> 如果你正在建的车**尚未迁移**，请按 §6.2 的「迁移完成前」占位规则操作，不要自创结构。

---

## 4. 模型资产规范

### 4.1 场景节点名（运行时按名字 `find_child` 查找，见 `game/car_visual.gd:25-28`）

模型（`body.glb` 与 `body_race.glb` **都要**）必须包含以下节点，名字**逐字**一致：

```
Body 或任意根节点
├── Shell                     # 车身外壳根节点（做侧倾/俯仰），可为空 Node3D
├── Steer_FL / Steer_FR / Steer_RL / Steer_RR   # 转向枢轴（前轮做转向）
├── Wheel_FL / Wheel_FR / Wheel_RL / Wheel_RR   # 轮子枢轴（做滚动），默认是 Steer_* 的子节点
```

- 缺失的节点 **不会报错，但会静默失效**（轮子不转 / 车身不倾），检查时务必在运行时报确认。
- `Shell` 缺失 → 车身不侧倾；`Wheel_X` 缺失 → 该轮不转；`Steer_F*` 缺失 → 不回正。
- 若某车只有 2 个轮子（如摩托），必须仍提供四个 `Wheel_*` 节点名，可将对侧轮子缩放为 0、置为不可见。
- 可开合大灯的车型在两份外观模型中提供 `PopUp_L` 和 `PopUp_R`。导出时大灯处于升起姿态，游戏绕枢轴本地 +X 转 −62° 收起。每个枢轴下放对应的 `Headlamp_L`、`Headlamp_R` 灯位，局部 −Z 为出光方向。雾灯用可选的 `FogLamp_L` 和 `FogLamp_R`。

### 4.2 轴向约定（来源 `tools/prepare_car.py:82`）

- Blender 里模型**车头朝 +X**，`prepare_car.py` 会把它转到游戏内 **车头朝 -Z**；
- 若不用该脚本（直接用 Blender 导出 GLB），必须自己在 Blender 里把车头转到 **-Z（游戏前向）**，Y 朝上，轮距沿 X；
- 车底的投影面在 **Y=0**；车底最低点应略高于 `-0.05`，否则会卡进地面。

### 4.3 尺寸

以米为单位，1:1 真实比例。Luce Spider 的参考值（来自 `game/car_spec.gd` 默认值与 `tools/prepare_car.py`）：
- 轴距 `wheelbase = 2.72`；轮半径 `wheel_radius = 0.355`；轮毂中心高 `0.355`；
- 前轮毂位置 X ≈ ±0.845（侧向），Z ≈ ±1.36（纵向）。

新车尺寸偏离上述值 >20% 时，必须**在交付说明里注明**，因为车库取景与接地阴影仍是按当前车写死的（见 §5）。

### 4.4 独立驾驶舱

每辆车必须提供自己的 `cockpit.glb`，表现本车型的仪表台、方向盘、挡风玻璃、A 柱和机盖轮廓。`car.tres` 的 `cockpit_model` 指向该车型目录里的模型，`driver_eye` 填实车坐姿对应的车身局部坐标。

- 驾驶舱模型以本车型驾驶员眼点为原点，Y 朝上，−Z 朝前，按米制导出。左舵车眼点在车身左侧，日规 AE86 等右舵车眼点在车身右侧（`driver_eye.x > 0`）。模型挂在车内相机下。以 16:9、约 64° 的竖直视野取景，并在 4:3 窗口检查一遍。方向盘和仪表从对应驾驶位一侧的画面下方进入，中控靠另一侧，方向盘只露出上半部，不建驾驶员双手。
- 封闭车型要建车顶内衬和风挡上沿，让上边缘遮住一部分天空。敞篷车型保留本车的风挡上框和敞开的车顶。A 柱两侧各留出可看到外后视镜的侧窗，风挡下方只露出少量机盖，前方道路要保留足够视野。
- `SteeringWheel` 的原点在转轴上，本地 +Z 朝驾驶员。`SpeedDisplay` 放在数字速度显示区，+Y 朝上，+Z 朝驾驶员。需要动态指针时可另提供 `TachNeedle` 与 `SpeedNeedle`，零刻度取模型初始姿态，满刻度绕本地 Z 轴转 −240°，车速表满刻度为 240 km/h。
- 露出机盖的网格使用名为 `Cockpit Hood Paint` 的材质，游戏会应用当前选择的车漆。
- `MirrorCenter`、`MirrorLeft`、`MirrorRight` 是三个必填的独立镜面网格，分别放在车内、左门、右门。原点在镜面中心，镜面位于本地 XY 平面，+Z 是朝向驾驶员的法线。镜面 UV 覆盖 0–1，U 从左到右，导出时不翻转。镜壳和支架另建，避免被实时画面替换材质。
- 镜面的摆角决定反射方向。游戏用眼点、镜面中心和 +Z 法线求反射方向，再把当前赛道画面贴进镜面并水平翻转。调镜时让中镜看正后方，左镜看左后方，右镜看右后方，并略向下照到路面。保持三面镜在画面内，新增车型无需修改镜头脚本。
- 在比赛中按 C 切到车内，检查高速过弯时的道路范围、方向盘和仪表动画，以及三面镜能否跟随本车转向、显示正确一侧的后车。切离车内视角后，镜面停止刷新。

---

## 5. 已知的硬编码（多车时必须参数化，重要）

以下数值目前写在共享代码里，**按 Luce Spider 的尺寸写死**。新增车辆时如果车更宽/更重，这些会出问题：

| 位置 | 内容 | 影响 | 状态 |
|---|---|---|---|
| `game/car_visual.gd:37` | 前照灯 `lamp_offset` | 大车灯位错 | **已参数化**到 `CarSpec.lamp_offset`，照此模式继续 |
| `game/car_visual.gd:54` | 氮气喷口 `Vector3(±0.59, 0.36, 2.54)` | 长车/宽车的喷口位置错位 | 待参数化 |
| `game/showroom.gd:67-68` | 取景 `framing`（-1.68 / 1.22） | 长轴距车车库画面裁切 | 待参数化 |
| `game/showroom.gd:120` | 接地阴影平面 `4.7 × 7.0` | 大车阴影露边、小车阴影过宽 | 待参数化 |

**当 Agent A/B 需要改动这些值给新车适配时**：不要改 `showroom.gd` / `car_visual.gd` 里的常数，
改为在 `CarSpec` 增加导出字段（Agent C 负责），然后由该车的 `car.tres` 填写。**这是本项目多车能力的核心任务，优先级最高。**

### 5.1 静默回退（比上面更隐蔽的坑）

`CarCatalog.get_car(id)` 在找不到 id 时**不报错，直接返回 `CARS[0]`**（`game/car_catalog.gd:10-14`）。
影响最大的一处是 `game/profile.gd:20`：玩家本地存档里保存着 `car_id`，如果这个 id 在当前构建里不存在，
玩家会**静默地开上 luce_spider**，且没有任何提示。

- 新增车辆时：**保持 `CARS[0]` 永远是 `luce_spider`，只往数组尾部追加**，不要插到前面或调换顺序。
- 联机时版本不一致也会踩这个坑：旧客户端收到新车的 `car_id` 会回退到 `CARS[0]`，观感上「对手开错车」。
- 如需报错提示，属于 Agent C 的改进项（在 `get_car` 里 `push_warning`），**不要在车辆目录里自己绕开**。

---

## 6. 迁移状态与占位规则（必须读清楚）

### 6.1 当前状态

`art/cars/` 仍是**平铺结构**，尚未迁移：

```
art/cars/
├── luce_spider.glb        # = 未来的 luce_spider/body.glb
├── luce_spider.glb.import
├── luce_spider_race.glb   # = 未来的 luce_spider/body_race.glb
├── luce_spider_race.glb.import
└── luce_spider.tres       # = 未来的 luce_spider/car.tres
```

### 6.2 迁移完成前（现在）——新车请用「目录名 = 车 id」的平行结构

**不要**在 `art/cars/` 根目录下平铺放新的 `<id>.glb`，**也不要在迁移前擅自把 luce_spider 搬进目录**。
（原因：`art/cars/luce_spider/` 这个目录名一旦被占据，之后迁移合并会发生路径冲突；迁移由 Agent C 统一执行。）

新车按下面建：

```
art/cars/<new_car_id>/
├── body.glb
├── body_race.glb
├── cockpit.glb
└── car.tres
```

此时 `car.tres` 的 `ext_resource` 写：
```gdscript
[ext_resource type="PackedScene" path="res://art/cars/<new_car_id>/body.glb" id="2"]
[ext_resource type="PackedScene" path="res://art/cars/<new_car_id>/body_race.glb" id="3"]
[ext_resource type="PackedScene" path="res://art/cars/<new_car_id>/cockpit.glb" id="4"]
```
这与迁移后的写法完全一致，因此迁移不需要改动您的 `car.tres`。

**`<new_car_id>` 命名规范**：
- 全小写、`snake_case`、ASCII 字母数字 + 下划线，不得以数字开头；
- 必须与 `CarSpec.id` 一致；
- 一旦定下，**永久不可修改**（车辆 id 会出现在联机数据包中，改名会导致跨版本联机失败）。

### 6.3 根目录原作文件

`Luce-Spider.blend` / `.glb` 暂留根目录不动。**这是已知问题**（Godot 会扫描导入，白吃打包体积），
Agent C 的后续任务之一，但不属于本文件规定的当前执行范围。**任何人不得擅自移动或删除它。**

---

## 7. 新增一辆车的标准流程（Checklist）

1. **确定 id**，例如 `kestrel_gt`，记入本文件的 §8 车辆登记表（只加行，不改别人行）。
2. **建模**，按 §4 的节点名、轴向、尺寸规范导出 `body.glb`、`body_race.glb` 和独立的 `cockpit.glb`。
3. **放文件**到 `art/cars/<id>/`，等 Godot 重新导入生成 `.import`。
4. **写 `car.tres`**（复制 `art/cars/luce_spider/car.tres` 改路径），至少填齐：
   - `id` —— **必填**，`CarSpec` 默认值是 `"luce_spider"`，漏填会让这辆车「冒充」另一辆；
   - `display_name`；
   - `model`、`race_model`、`cockpit_model` 三个 `ext_resource` 及本车的 `driver_eye`；
   - `paint_material_key` / `headlight_material_key` / `taillight_material_key` ——
     按本车材质名调整（`car_visual.gd` 是**子串匹配**，不匹配就不喷漆/不亮灯）；
   - 手感字段与 `handling_rating` / `drift_rating`。
5. **登记**：在交付说明中请 Agent C 在 `game/car_catalog.gd:4` 的 `CARS` 数组追加一行
   `preload("res://art/cars/<id>/car.tres")`。**自己不要改这个文件**。
6. **自测**：运行游戏 → 车库左右切换能看到本车 → 轮子转动、前轮转向、车身侧倾、灯光/刹车灯、
   车漆能随 PAINTS 变色。在比赛中用 C 按 §4.4 检查车内构图、速度表、机盖车漆和三面实时后视镜。缺座舱资源或任何必填节点的车型不得登记。
7. **不要**修改 `net/lan.gd` 的 `selected` 默认值，也不要改 `game/profile.gd` 的默认 `car_id`。

---

## 8. 车辆登记表（三个 Agent 各写自己的行）

| id | 目录 | 状态 | 负责人 | 说明 |
|---|---|---|---|---|
| `luce_spider` | `art/cars/`（平铺，待迁移） | 已存在、在售 | — | 原始车辆，稳固不动 |
| `<car_b_id>` | `art/cars/<car_b_id>/` | 建模中 | Agent B | 待填 |
| `<car_c_id>` | `art/cars/<car_c_id>/` | 建模中 | Agent A | 待填 |
| `toyota_reiz` | `art/cars/toyota_reiz/` | 已接入 | — | 2013 款丰田锐志 |
| `toyota_ae86` | `art/cars/toyota_ae86/` | 已接入 | Agent A | 日规右舵 Sprinter Trueno GT-APEX 三门版 |
| `lamborghini_countach` | `art/cars/lamborghini_countach/` | 已接入 | Agent A | 经典红色 Countach，左舵，氮气极速 350 km/h，80 点耐久 |
| `yangwang_u9x` | `art/cars/yangwang_u9x/` | 已接入 | Agent A | 仰望 U9 Xtreme，左舵，极速 305 km/h，氮气极速 325 km/h，125 点耐久 |
| `ford_mustang_boss_429` | `art/cars/ford_mustang_boss_429/` | 已接入 | Agent C | 1969 福特 Mustang Boss 429，左舵，无氮气，常态 305 km/h、150 点耐久，超频 380 km/h、200 点耐久 |
| `tesla_roadster_rocket` | `art/cars/tesla_roadster_rocket/` | 已接入 | Agent C | Tesla Roadster 飞翼版，左舵单座，压缩空气推进、强力吸附、折叠翼，云海群岛开放飞行近道 |
| `lamborghini_huracan` | `art/cars/lamborghini_huracan/` | 已接入 | Agent B | 兰博基尼 Huracán Performante，左舵，1382 kg，零百 1.75 秒，极速 315 km/h，90 点耐久 |

---

## 9. 通用工程约定

- **引擎**：Godot 4.6.3，`gl_compatibility` 渲染器；不要引入 Forward+/Vulkan 专有特性。
- **语言**：GDScript 用 TAB 缩进（与现有代码一致）；Python 工具用 4 空格。
- **不改动无关格式**：不要顺手重排没改动的代码、不要批量替换引号风格。
- **构建**：唯一的编译入口是 `tools/build_windows.ps1`（Windows，使用 `-Preset Android` 可导出安卓调试 APK）、`tools/build_linux.sh`（Linux）与
  `tools/build_macos.sh`（macOS），
  不许用自己现拼的命令行导出。工具链（Godot 4.6.3 编辑器）收归在仓库 `DEPS/` 下（已 gitignore），
  缺依赖脚本会自动下载。`builds/` 与 `DEPS/` 都是导出产物/工具链，不要让它们进 git，
  也不要在任务中无必要地重新导出。新增导出预设时必须同步更新对应脚本与本条。详见 `README.md` 的构建一节。
- **`builds/` 目录整理**：根目录只保留 Windows `.exe`、安卓 `.apk` 和 macOS 发布包（`.zip`，包内含 `.app`）这三类可交付二进制；日志、诊断脚本、截图、导入 sidecar、签名 sidecar、Linux 产物及其他临时文件统一放在 `builds/Temp/`，不要散落在根目录。
- **提交**：改动完成前 `git status` 应为干净或仅提示你的文件；不要把整棵 `art/cars/` 的 `.import` 一次性提交。
- **文档同步**：若你的改动改变了本文中的任何事实（路径、字段名、流程），新内容写进你的交付说明，
  不要擅自改 AGENTS.md——由 Agent C 或人类统一改，避免三方互相覆盖。

### 9.1 局域网协议版本

**默认保留 `net/lan.gd` 中的 `VERSION`。** 这个常量同时用于局域网发现和加入握手，升号会让旧版和新版互相搜不到房间。单纯重新打包或更新游戏发布版本号时，沿用现有协议号。

- **本机改动**（如菜单、按键、镜头、音效、单机玩法、日志）和纯美术更新保留协议号。联机代码的重构或修复，只要新旧版本仍能正确发现、加入并完成比赛，也保留协议号。
- **不兼容的联机改动**需要升号，例如不再支持旧版的发现或握手格式，改动联机调用的参数，或让旧版无法正确读写玩家输入、比赛状态和结果。如果新旧两端有兼容处理，仍可保留协议号。
- **新增赛道或车辆**先检查旧版能否在双方共有的内容上正常联机。若能在使用新内容前识别并明确拒绝不支持该内容的版本，可以保留协议号。现有赛道检查会识别客户端缺少赛道 ID，适用于新增赛道。
- **修改已有赛道**时，贴图、灯光和装饰等纯视觉调整保留协议号。路线、碰撞、发车点、检查点等改动要检查新旧两端是否还能正确比赛。双方拥有相同赛道 ID 只代表能找到资源。如果同 ID 的不同布局无法正确联机，又没有办法单独识别并阻止该组合，再升协议号。

升号时在交付说明里写明哪一项联机行为失去兼容。兼容性不明确时，可让新旧构建轮流担任房主，检查发现、加入和比赛流程。

---

## 10. 三条最容易犯的错（自查清单）

1. 新的 `car.tres` 忘了写 `id`，或写成了 `luce_spider` → 两辆车 id 撞车，`CarCatalog.get_car` 返错车。
2. 模型里节点叫 `Wheel_FrontLeft` 而不是 `Wheel_FL`，或漏了 `Shell` → 运行时**静默**失效，不报错。
3. 为了让自己的车好看，直接改了 `showroom.gd` 里的取景常数 → 把 luce_spider 的车库画面搞坏了。

## 11. 协作语气

- **最终汇报**：语气可以轻松、活泼一点，也可以少量卖萌。
