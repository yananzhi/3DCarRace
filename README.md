# Dusk Ridge · 暮光公路

用 Godot 4.6.3 打开 `project.godot`，按 F5 从主场景开始。联机时，所有玩家使用同一版本的游戏。

键位可在首页或比赛暂停菜单的「键位设置」里更改，每项可设两个键。

首页点「单人计时」选择赛道。单圈纪录按赛道和车型保存。海港市街是一条约 1.62 公里的城市环线，从高楼之间的主干道出发，经空中连廊和轨道高架进入港区。

月影山道是约 2.55 公里的夜间环线，从谷地爬上山脊，再经过三道发卡弯下山，最高处比最低处高约 72 米。夜间默认开灯，按 `L` 控制车灯。用路肩反光片和弯道箭头判断走向。

晴澜海峡全长 6.98 公里。从大陆半岛的椰林出发，穿过海底隧道，经弯曲引桥和三座桥塔之间的直线主跨登岛。3.21 公里的绕岛公路一侧是青褐色岩壁和植被，另一侧是礁岸与海湾。绕岛后从大桥对向车道返回，沿陆地小圈回到起点。新版路线单独计时。

晨风海岸是 8.70 公里的清晨环道。沿海岸向东出发，左手是沙滩和浅海，右手是十二座风机。经过风场后，公路爬上约 134 米高的山脊，穿过林间弯道，再下坡回到海湾。

各赛道的背景音乐在发车后循环播放。月影山道使用《Rage Your Dream》。比赛中按 `Esc`，进入「设置」可切换背景音乐和调节音乐音量。设置会立即生效并保存在本机。

使用氮气的车辆在有效漂移时会持续补充氮气，右下角显示三格储量。驶过蓝色氮气瓶会直接充满，赛道上的氮气瓶在拾取九秒后刷新。局域网比赛开局恰好有两名真人时，赛道不出现氮气瓶，仍可通过漂移补充氮气。AI 不计入真人人数。喷射时跟车镜头会拉远。

1969 福特 Mustang Boss 429 常态极速 305 km/h，耐久 150。漂移攒满三格或拾取三个瓶子即可自动超频，两种方式可混用。超频后极速升至 380 km/h，耐久上限升至 200，已损失的耐久仍会扣除。转向、抓地、加速和制动也会增强。超频跨圈生效，回检查点不会清空。

进入超频时能量条归零，继续漂移即可积攒「超涡旋航天喷射式氮气」。蓄能速度为普通漂移的 75%，此时氮气瓶不再补充能量。按住氮气键（默认空格）或触屏的「超涡旋」喷射，满三格约 12 秒，车况和温度正常时直线极速可达 450 km/h。夜间喷射会增强前灯亮度。

进入约 14 米的双股尾焰会干扰视线，变道或拉开距离即可避开。开启车身伤害时，连续处在尾焰里每 0.1 秒损失 3 点耐久，堡垒 B6 每次损失 1 点，重叠尾焰不重复扣血。联机时所有真人车手都支持超涡旋才会启用这项能力，混用旧版时保留原有超频规则。

超频时，顶部的 V8 图标显示发动机温度。超过 305 km/h 或高速急转会升温。深绿、浅绿、浅黄阶段动力正常，深黄起动力受限，浅橙和深橙会冒烟。降低车速并减小转向幅度可加快冷却。达到红线会立即报废，即使已关闭碰撞伤害也一样。任何报废都会移除图标并清空蓄能，恢复后重新蓄能。触屏上的“松油”可暂时停止自动加速。

从 0.4.0 开始，比赛界面左下角显示车辆耐久。轻微接触通常不会掉血，重撞其他车或护栏会损伤车辆。耐久低于 72% 和 34% 时，车速和加速能力会逐级下降，车身也会从淡烟变成浓烟。耐久耗尽后，车辆会在 3 秒后从上个检查点恢复。

首页或比赛暂停菜单的「设置」可以开关「车身伤害」。关闭会立即恢复车辆耐久，碰撞仍会使车辆减速和偏转。联机房间由房主统一设置。

进入赛道时，游戏会在发车前准备车内视角、后视镜和碰撞特效。首次进入复杂赛道时，准备时间取决于显卡和画质设置。

联机时一台电脑点「开房」，其他电脑点「快速匹配」。房主在人数一行选择赛道和比赛圈数（1 至 12 圈）。更换赛道会恢复该赛道的默认圈数，换赛道或改圈数后其他玩家需要重新准备。房主可以逐辆设置 AI 难度，也可以用房间底部的「统一难度」设置所有 AI。新增 AI 使用最近一次统一设置，开房时默认为标准。玩家和 AI 合计最多六辆车，所有玩家准备后就可以发车。

游戏会在单人计时和房主开房的比赛中记录玩家跑完的有效单圈。每张赛道最多保留 50 条，满了以后从中间随机淘汰一条，总是保留最快和最慢两条。发车时从房主本机的前 25 条成绩分五组，为各档 AI 选参考路线，最高档固定取最快纪录。记录不足时，缺少参考的档位使用内置驾驶设置。AI 会按段调整速度，撞车后追回时间时，每段的目标速度最多比参考段的平均速度高 10%。

| 操作 | 默认按键 |
| --- | --- |
| 加速、转向、刹车和倒车 | WASD 或方向键 |
| 刹车 | K |
| 刹车漂移 | 入弯时转向并点一下 K，松开后轻点方向键续漂 |
| 漂移换边 | 轻点反方向修角度，持续按反方向就切换甩尾方向 |
| 收漂 | 松开方向约半秒，车身开始摆正。也可以点一下氮气 |
| 手刹漂移 | 转向时按住 Shift |
| 氮气 | Space |
| 车灯 | L |
| 回到上个检查点 | R |
| 主动自毁，6 秒后在上个检查点满血重生 | 快速按两次 T |
| 切换视角（跟车、车头、车内） | C |
| 比赛菜单 | Esc |

「如何漂移」有起漂、续漂和收漂三段慢放。菜单右上角和单人比赛里都能打开。单人比赛会在观看期间暂停，联机玩家可在开赛前从房间打开。

「车库」里可以在 Luce Spider、Nissan GT-R Nismo、丰田锐志、丰田 Sprinter Trueno AE86、堡垒 B6 重型装甲运兵车、兰博基尼 Countach、保时捷 911、仰望 U9X 和福特 Mustang Boss 429 之间切换。AE86 的原厂配色为上白下黑，车内视角采用右舵座舱。堡垒 B6 有 320 点耐久，转向和加速较慢，靠车重在碰撞中占优。车顶炮塔仅为外观。Countach 原厂为经典红色，转向灵敏，耐久为 80 点。普通油门超过 300 km/h 后加速很慢，最高 310 km/h，使用氮气可达 350 km/h。点击车漆色块即可预览并保存这辆车的颜色，进入单人赛和联机都使用该选择。拖动鼠标可以转动车辆，滚轮可以缩放。比赛中可以在右上角看到帧率，画质可在首页「设置」中切换。转向灵敏度可在首页设置或比赛暂停菜单中调节。比赛帧率偏低时会自动降低 3D 画面的分辨率。

## 联机位置日志

排查联机卡顿时，房主和客机都从命令行加 `-- --lan-trace` 启动。在 Windows 构建上可用下面的命令。

```powershell
.\DuskRidge-Windows.exe -- --lan-trace
```

开赛后，每个进程把 CSV 写到自己的 `user://lan_traces/`。调试参数、收发包与长帧的对齐方法，以及暮光公路对照实验的结果见 [联机渲染卡顿排查](net/DEBUG.md)。

## 车辆和赛道目录

| 内容 | 每项的目录 | 入口资源 | 登记表 |
| --- | --- | --- | --- |
| 车辆 | `art/cars/<car_id>/` | `car.tres` | `game/car_catalog.gd` |
| 赛道 | `world/tracks/<track_id>/` | `track.tres` | `world/track_catalog.gd` |

每辆车的目录包含 `body.glb`（车库）、`body_race.glb`（比赛外观）、独立的 `cockpit.glb`（驾驶舱）和指向它们的 `car.tres`。新车座舱必须按车型舵位提供驾驶员机位、独立仪表和三面实时后视镜。 [驾驶舱建模约定](AGENTS.md#44-独立驾驶舱)

九辆车共用一名戴头盔的赛车手。比赛中按 `C` 切到车内，双手会握住本车方向盘并随转向移动，双膝按各车转向柱的位置放置。驾驶员的可编辑模型见 [Blender 源文件](tools/driver_art/Ridge%20Driver.blend)。

根目录的两份 Luce-Spider 文件是原作。重新导出 Luce Spider 可在 Blender 后台运行 `tools/prepare_car.py`，并在 `--` 后传入项目的绝对路径。锐志的 Blender 文件、生成脚本和实车参考链接在 `art/cars/toyota_reiz/authoring/`。AE86 和堡垒 B6 的 Blender 源文件在各自车辆目录的 `authoring/` 文件夹。

赛道目录包含 `track.tres`、`course.tscn`、路线脚本、场景和专用美术资源。入口场景的根节点继承 `RaceTrack`，提供闭合中心线、路宽、路肩和按行驶方向排列的检查点。选图页使用 `track.tres` 中的名称、描述和预览图，单人和联机都从同一登记表加载。车辆和赛道的 ID 与目录名一致，登记后保持稳定，因为存档和联机都使用这些 ID。

## 构建（Build）

工具链使用 **Godot 4.6.3 stable**（编辑器和同版本导出模板），与 `export_presets.cfg` 中的预设配套。

| 预设 | 产物 | 说明 |
| --- | --- | --- |
| `Windows` | `builds/DuskRidge-Windows.exe` | Windows x64，内嵌 PCK |
| `Linux` | `builds/DuskRidge-Linux.x86_64` | Linux x86_64 |
| `macOS` | Windows 上生成 `builds/Dusk Ridge <版本>.zip`，macOS 上生成同名 `.app` 和 `.dmg` | Intel 和 Apple 芯片通用，产物名称取自 `project.godot` 的版本号 |
| `Android` | `builds/DuskRidge-Android.apk` | ARM64 调试包，支持 Android 7.0 及以上 |

依赖来源（全部可自动下载，无需手动装）：
- 编辑器：`https://github.com/godotengine/godot/releases/download/4.6.3-stable/` 下的 `Godot_v4.6.3-stable_win64.exe.zip` / `Godot_v4.6.3-stable_linux.x86_64.zip` / `Godot_v4.6.3-stable_macos.universal.zip`
- 导出模板：同一地址下的 `Godot_v4.6.3-stable_export_templates.tpz`
- 本地落点：仓库的 `DEPS/` 目录（已 gitignore，不入库）：
  `DEPS/godot-4.6.3/` 放编辑器，导出模板放各系统的 Godot 用户目录

编译方法（缺依赖会自动下载，失败会直接报错退出）：

```powershell
# 默认只导出 Windows
powershell -ExecutionPolicy Bypass -File tools/build_windows.ps1

# 导出 Windows，并额外生成 macOS 通用版 ZIP
powershell -ExecutionPolicy Bypass -File tools/build_windows.ps1 -MacZip

# 导出 Android 调试 APK
powershell -ExecutionPolicy Bypass -File tools/build_windows.ps1 -Preset Android
```

```bash
# Linux
bash tools/build_linux.sh

# macOS
bash tools/build_macos.sh

# 在 macOS 上用 PowerShell 7 导出 Windows x64
pwsh -NoProfile -File tools/build_windows.ps1 -Output builds/DuskRidge-0.4.2-Windows-x64.exe

# macOS 自定义产物路径，同时生成 Dusk Ridge.app 和 Dusk Ridge.dmg
bash tools/build_macos.sh 4.6.3 macOS "builds/Dusk Ridge.dmg"
```

在 Mac 上解压 Windows 生成的 ZIP 即可得到 `.app`。macOS 构建脚本的第三个参数接受 `.app` 或 `.dmg` 路径，两个产物使用同一目录和文件名主体。

需要走代理时设环境变量 `GODOT_PROXY`（或沿用 `HTTPS_PROXY` / `HTTP_PROXY`）：
`$env:GODOT_PROXY="http://127.0.0.1:18889"` / `GODOT_PROXY=http://127.0.0.1:18889`。

注意：编译全程不调用 Blender。`tools/prepare_car.py` 与 `art/cars/*/authoring/build_reiz.py`
都是建模用的离线脚本（在 Blender 内手动跑），导出时已被 `exclude_filter` 排除；
`authoring/*.blend` 有 `.gdignore`，根目录两份 Luce-Spider 原作是 `importer="skip"`，
都不会触发 Blender。

安卓所需的 JDK、SDK、导出模板和真机调试步骤见[安卓开发环境](docs/安卓开发环境.md)。

公路磨胎音效剪辑自 audible-edge（Tom Haigh）的轮胎实录。[原始录音](https://freesound.org/people/audible-edge/sounds/71739/) · [CC0 许可](https://creativecommons.org/publicdomain/zero/1.0/)

氮气音效使用 Iwan Gabovitch 的赛车加速音效，持续喷射混入 NickPeeters 的燃气喷头实录。[音效来源与许可](game/audio/CREDITS.txt)

[玩法与场景升级计划](docs/玩法与场景升级计划.md)
