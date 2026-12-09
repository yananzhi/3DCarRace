# Dusk Ridge · 暮光公路

用 Godot 4.6.3 打开 `project.godot`，按 F5 从主场景开始。联机时，所有玩家使用同一版本的游戏。

键位可在首页或比赛暂停菜单的「键位设置」里更改，每项可设两个键。

首页点「单人计时」选择赛道。单圈纪录按赛道和车型保存。海港市街是一条约 1.62 公里的城市环线，从高楼之间的主干道出发，经空中连廊和轨道高架进入港区。

月影山道是约 2.55 公里的夜间环线，从谷地爬上山脊，再经过三道发卡弯下山，最高处比最低处高约 72 米。夜间默认开灯，按 `L` 控制车灯。用路肩反光片和弯道箭头判断走向。

各赛道的背景音乐在发车后循环播放。月影山道使用《Rage Your Dream》。比赛中按 `Esc`，进入「设置」可切换背景音乐和调节音乐音量。设置会立即生效并保存在本机。

有效漂移会持续补充氮气，右下角显示三格储量。驶过蓝色氮气瓶会直接充满，赛道上的氮气瓶在拾取九秒后刷新。局域网比赛开局恰好有两名真人时，赛道不出现氮气瓶，仍可通过漂移补充氮气。AI 不计入真人人数。喷射时跟车镜头会拉远。

从 0.4.0 开始，比赛界面左下角显示车辆耐久。轻微接触通常不会掉血，重撞其他车或护栏会损伤车辆。耐久低于 72% 和 34% 时，车速和加速能力会逐级下降，车身也会从淡烟变成浓烟。耐久耗尽后，车辆会在 3 秒后从上个检查点恢复。

进入赛道时，游戏会在发车前准备车内视角、后视镜和碰撞特效。首次进入复杂赛道时，准备时间取决于显卡和画质设置。

联机时一台电脑点「开房」，其他电脑点「快速匹配」。房主在人数一行选择赛道，换图后其他玩家需要重新准备。房主可以逐辆设置 AI 难度，也可以用房间底部的「统一难度」设置所有 AI。新增 AI 使用最近一次统一设置，开房时默认为标准。暮光公路四档高难度的飞驰圈目标分别约为 30、28.5、28 和 27.05 秒。玩家和 AI 合计最多六辆车，所有玩家准备后就可以发车。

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
| 切换视角（跟车、车头、车内） | C |
| 比赛菜单 | Esc |

「车库」里可以在 Luce Spider、Nissan GT-R Nismo、丰田锐志、丰田 Sprinter Trueno AE86 和堡垒 B6 重型装甲运兵车之间切换。AE86 的原厂配色为上白下黑，车内视角采用右舵座舱。堡垒 B6 有 320 点耐久，转向和加速较慢，靠车重在碰撞中占优。车顶炮塔仅为外观。点击车漆色块即可预览并保存这辆车的颜色，进入单人赛和联机都使用该选择。拖动鼠标可以转动车辆，滚轮可以缩放。比赛中可以在右上角看到帧率，画质可在首页「设置」中切换。转向灵敏度可在首页设置或比赛暂停菜单中调节。比赛帧率偏低时会自动降低 3D 画面的分辨率。

## 联机位置日志

排查对手车卡顿时，房主和客机都从命令行加 `-- --lan-trace` 启动。包含此功能的 Windows 构建可用下面的命令启动。

```powershell
.\DuskRidge-Windows.exe -- --lan-trace
```

从源码运行时，将同样的参数放在 Godot 的 `--path .` 之后。开赛后，每台电脑在自己的 `user://lan_traces/` 目录里生成 CSV，文件名包含启动记录的时间和进程号。在 Godot 编辑器的 Project 菜单可以打开用户数据目录。每份快照按车辆记录位置，使用 `race_id`、`tick` 和 `car_peer` 对齐房主与客机的记录。

房主的 `send_us` 是调用发送接口前的本机单调时间。客机的 `recv_us` 是快照进入游戏接收回调时的本机单调时间，CSV 同时保留包里的 `send_us`。分别计算两列相邻快照的间隔，可以查出发送是否规律、接收是否成批到达。两台电脑的时间原点各自独立。客机日志只覆盖 ENet 交给游戏的包。附近的 `frame_us` 记录本机最近两次帧回调的间隔，可与到包空档对照。

同一个 CSV 也记录赛道准备时间（`race_ready`）、至少 50 毫秒的帧间隔（`long_frame`），以及至少 8 毫秒的房主模拟步、快照构造、RPC 调用和客机快照应用。用 `sample_us` 和 `duration_us` 对齐同一台电脑上的耗时区间。`long_frame` 的 `detail` 将区间分为场景脚本更新、绘制前等待、绘制信号之间、绘制后到下一轮场景更新四段。后三项在缺少绘制信号时记为 -1。绘制段记录的是游戏观测到的时间，具体到 GPU 或着色器编译仍需要性能追踪。客机首次收到带赛局 ID 的快照前，准备记录使用本地生成的 ID。

后台线程约每秒把内存缓冲写入磁盘，正常退出时写完余下记录。`overflow` 行的 `dropped_rows` 表示日志缓冲溢出时漏记的行数。复现后正常退出游戏，再取两端日志。

默认会在赛前让对手车辆从不同方向入镜，提前绘制车身。复现多车卡顿时，在同一台房主上固定赛道、车辆和视角，依次比较 `-- --lan-trace --skip-opponent-warmup`（关闭对手车预热）、`-- --lan-trace`（默认预热），以及 `-- --lan-trace --trace-hide-opponents`（隐藏对手车模型和效果，对手仍参与模拟）。每种设置可各跑两圈，以区分首次和重复经过时的耗时。已有图形缓存可能影响结果，记录测试顺序，比较相同路段的绘制耗时。

长帧和每秒一条的 `render_sample` 会记录相机视锥内的对手车数量、最近对手到相机的距离，以及视口绘制调用数和图元数。对手车数量按车模原点估算，没有检查遮挡。视口统计包含赛道和车辆。

## 车辆和赛道目录

| 内容 | 每项的目录 | 入口资源 | 登记表 |
| --- | --- | --- | --- |
| 车辆 | `art/cars/<car_id>/` | `car.tres` | `game/car_catalog.gd` |
| 赛道 | `world/tracks/<track_id>/` | `track.tres` | `world/track_catalog.gd` |

每辆车的目录包含 `body.glb`（车库）、`body_race.glb`（比赛外观）、独立的 `cockpit.glb`（驾驶舱）和指向它们的 `car.tres`。新车座舱必须按车型舵位提供驾驶员机位、独立仪表和三面实时后视镜。 [驾驶舱建模约定](AGENTS.md#44-独立驾驶舱)

根目录的两份 Luce-Spider 文件是原作。重新导出 Luce Spider 可在 Blender 后台运行 `tools/prepare_car.py`，并在 `--` 后传入项目的绝对路径。锐志的 Blender 文件、生成脚本和实车参考链接在 `art/cars/toyota_reiz/authoring/`。AE86 和堡垒 B6 的 Blender 源文件在各自车辆目录的 `authoring/` 文件夹。

赛道目录包含 `track.tres`、`course.tscn`、路线脚本、场景和专用美术资源。入口场景的根节点继承 `RaceTrack`，提供闭合中心线、路宽、路肩和按行驶方向排列的检查点。选图页使用 `track.tres` 中的名称、描述和预览图，单人和联机都从同一登记表加载。车辆和赛道的 ID 与目录名一致，登记后保持稳定，因为存档和联机都使用这些 ID。

## 构建（Build）

工具链版本锁死：**Godot 4.6.3 stable**（编辑器 + 同版本导出模板），与 `export_presets.cfg` 的三个预设配套：

| 预设 | 产物 | 说明 |
| --- | --- | --- |
| `Windows` | `builds/DuskRidge-Windows.exe` | Windows x64，内嵌 PCK |
| `Linux` | `builds/DuskRidge-Linux.x86_64` | Linux x86_64 |
| `macOS` | Windows 上生成 `builds/Dusk Ridge <版本>.zip`，macOS 上生成同名 `.app` 和 `.dmg` | Intel 和 Apple 芯片通用，产物名称取自 `project.godot` 的版本号 |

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

公路磨胎音效剪辑自 audible-edge（Tom Haigh）的轮胎实录。[原始录音](https://freesound.org/people/audible-edge/sounds/71739/) · [CC0 许可](https://creativecommons.org/publicdomain/zero/1.0/)

氮气音效使用 Iwan Gabovitch 的赛车加速音效，持续喷射混入 NickPeeters 的燃气喷头实录。[音效来源与许可](game/audio/CREDITS.txt)

[玩法与场景升级计划](docs/玩法与场景升级计划.md)
