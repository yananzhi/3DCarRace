# 验收与复拍

## 光影复现

移动楼体、灯位、街具或更改日光后，先导入并用图形模式运行。采集只使用流畅档共有的几何。Pillow 与 NumPy 仅为制作依赖。命令在项目根运行：

```sh
DEPS/godot-4.6.3/Godot.app/Contents/MacOS/Godot --audio-driver Dummy --script res://world/tracks/harbor_city/authoring/light/collect.gd
python3 world/tracks/harbor_city/authoring/light/bake.py
```

如果在隔离副本采集，把副本生成的 `builds/Temp/harbor/sun.bin` 路径作为 bake.py 第一参数，仍在主工程执行 Python。图为线性 RGB（投影、接触、暖光），重新导入后测试。图片不随构建重新烘焙。不要手改导入文件。

## 桌面验收

在项目根使用 Godot 4.6.3 GL Compatibility。示例为 macOS，先用编辑器导入。只运行验证，不导出。命令中换新的标签，避免覆盖。

```sh
editor=DEPS/godot-4.6.3/Godot.app/Contents/MacOS/Godot
"$editor" --disable-vsync --audio-driver Dummy --script res://tools/verify_harbor.gd -- review 0
"$editor" --disable-vsync --audio-driver Dummy --script res://tools/verify_harbor.gd -- review43 0 4x3
"$editor" --disable-vsync --audio-driver Dummy --script res://tools/verify_harbor.gd -- lap 0 race
"$editor" --disable-vsync --audio-driver Dummy --script res://tools/verify_harbor.gd -- lap43 0 race 4x3
```

每次跑两档，q0 流畅 0.75、q1 标准 1.0。图在 builds/Temp/harbor/标签/；本机使用 git archive 4401dcf 解出的 builds/Temp/harbor/lab 工程，复制验证脚本和所测地图后运行，因此照片在 lab/builds/Temp/harbor/，日志在 lab 上一级。基线只复制验证脚本。检查退出码及 ERROR、SCRIPT ERROR、SHADER ERROR；固定视角 20 点（22 m 戏院、90 m 侧墙、768 m 吊机、832 m 筒仓、113/741 m 低机位），比赛 12 点含驾驶舱与车头。路线指纹覆盖长度、点列、检查点、飞行区/高度/秒数、6 个车位和逐米路宽/肩宽。实验使用同一系统，跨平台若浮点差异须先对拍原版。

原版 4401dcf：Radeon Pro 5300M，1280×720，1622.00694 m，两档指纹 4201035742，before.log。单轮预热 36 帧再采 360 帧，相机沿全圈运动，不含截图、赛车和 HUD。初测流畅/标准建场 2952/2746 ms，帧间隔中位 1.65/1.66 ms，P95 11.43/6.11 ms，调用 117.3/174.1。复测以交替多轮统计为准，不能用此时间推算真实驾驶帧率。

## H09 同机预算

原版 reference（4401dcf + 同一验证脚本）与新版 lab 先后交替，3 组独立进程。按上面的命令传入 `标签 360 bench`，跳过截图；仍预热 36 帧。下表取各指标的三轮中位数，绘制调用和图元先按每轮平均。日志为 `pairs_reference{1,2,3}.log`、`pairs_lab{1,2,3}.log`。测完仅调整筒仓底色，未改渲染路径。

| 画质 | 建场 ms | 帧间隔中位 ms | P95 ms | 调用 | 图元 |
|---|---:|---:|---:|---:|---:|
| 流畅 旧 → 新 | 2900 → 525 | 1.84 → 1.82 | 24.78 → 21.68 | 117.3 → 116.5 | 70359 → 73179 |
| 标准 旧 → 新 | 2883 → 499 | 1.99 → 2.15 | 24.97 → 23.05 | 174.1 → 201.5 | 73010 → 75731 |

H07 首测慢帧超出早先基线。复测原版流畅 P95 也在 20.71–28.38 ms 之间波动，故用同期原版判断预算，不把差值解读为稳定提帧。标准档帧间隔中位 +8.0%、调用 +15.7%，均未越过 20%。这是关闭垂直同步的桌面采样，不是移动端或实际比赛 FPS。

## H10 桌面验收

在本机打开 `builds/Temp/harbor/compare.html`，拖动分界线看左侧原版、右侧新版；也可选单图或打开原图。三处总览 `overview.jpg` 选用标准档 16:9 的戏院（22 m）、泊位（768 m）和回城高架（1279 m）。网页要与 lab、reference 目录放在一起。图、网页、日志均为本机产物，不入库。

| 用途 | 4401dcf 原版标签 | 8522f08 新版标签 | 同机位对照 |
|---|---|---|---:|
| 定点 1280×720 | lab/before | lab/review | 40 组 |
| 定点 960×720 | lab/before43 | lab/review43 | 40 组 |
| 比赛 1280×720 | reference/baseline_lap | lab/lap | 24 组 |
| 比赛 960×720 | reference/refdraw43 | lab/lap43 | 24 组 |

表中第一段是隔离工程名，第二段是该工程 `builds/Temp/harbor/` 下的拍摄标签。before 系列拍于 lab 更新地图前。复拍原版须从 4401dcf 解出工程并复制当前验证脚本，沿用上方命令、换标签；性能另用 `360 bench`，须保持窗口可见。

- 原版和新版四组定点均为 1622.00694 m、路线指纹 4201035742。比赛使用 RoadRace、Luce Spider 与 RaceAI，以 60 Hz 逐步模拟，跟车 6 张、车头 2 张、车内 4 张。两版各四圈均为 44.77 s、峰值 187.5 km/h，比例流畅 0.75、标准 1.00。圈速是模拟时间。
- 以上八份日志无脚本、着色器或资源错误。共解码 256 张 JPEG，名称、尺寸、组内唯一性通过。Chrome 实测 128 组图、拖动分割、单图、键盘切换、首尾循环和窄屏布局。
- 标准档 4:3 的 1550 m 画面，灰度 ≥250 占比从 0.97% 左右升至 6.15%，集中在上半幅；中央下方（x=240–719、y=315–719）从 0.38% 降至 0.25%。人工试驾时重点看回城逆光、桥下明暗变化和港区低机位的远处闪烁。
- 未做人工连续驾驶、Android 真机帧耗与发热、跨版本联机。对照 4401dcf，路线、发车、碰撞、检查点和联机逻辑无改动，保留协议号。未重新打包。

### 窗口遮挡复测

macOS 遮挡窗口时可停止提交图像，等待 `frame_post_draw` 的比赛会停住。新版 lap43 恢复后跑完，final43 另复跑退出 0。原版 baseline_lap43 只拍到第 10 张，补拍成功后已终止原进程，不作为验收样本。refdraw43 以临时子类在窗口不可绘制时调用 `RenderingServer.force_draw(false, RacerSim.STEP)`，两档退出 0；与先前重叠 10 张的单图平均绝对通道差最大 3.55/255。

此处理已放进 `tools/verify_harbor.gd` 的 race 分支，仅在窗口不可绘制时生效。用 lab/minimized_lap.gd 启动比赛后最小化窗口，minimized43 日志记录 5442 帧离屏绘制，退出 0。24 张图均为 960×720、可解码，结果与 lap43 的圈数、时间、峰值、比例一致。复测可在运行 race 后最小化窗口，看日志末尾的 offscreen_frames。仍需图形模式。

## H14 · 建筑与货运结构

这轮比较的是上次交付的 cb1015a（H10）和本轮结构重建。使用同一台 Mac、同一 GL Compatibility 渲染器。用当前验证脚本在两个工程复拍，地图只在新版更新。复拍近景的命令如下，定点与比赛沿用上文参数：

```sh
"$editor" --disable-vsync --audio-driver Dummy --script res://tools/verify_harbor.gd -- detail 0 structures
"$editor" --disable-vsync --audio-driver Dummy --script res://tools/verify_harbor.gd -- detail43 0 structures 4x3
```

结构近景使用 46° 竖直视野、固定世界坐标。机位涵盖箱门、堆场、吊运、泊位、两种库房、老街、办公楼、退台楼和戏院。定点与比赛的旧图直接复用 H10 成片。下表标签加 `43` 即为 4:3 版本，例如 `drive243`。

| 机位 | 上一版 | 本轮 | 两档、两画幅合计 |
|---|---|---|---:|
| 结构近景 | h10/structure_old | lab/structure_new | 40 组 |
| 赛道定点 | lab/review | lab/street2 | 80 组 |
| 比赛 | lab/lap | lab/drive2 | 48 组 |

在本机打开 `builds/Temp/harbor/structures.html`，保留同级的 h10、lab 文件夹。并排图为 `structures.jpg`、`quay.jpg` 和 `avenue.jpg`。第一轮对照页仍为 `compare.html`。

- 货箱近景使用折板、门扇、角柱与锁杆几何。远处和船上用 12 个三角形的简模及带折纹的材质。四套涂装的遮罩由 `world/tracks/harbor_city/authoring/freight.py` 生成。共有几何重新采集了 178 处灯位、417042 个投影顶点，重新烘焙并导入 harbor_light.png。
- 路线指纹 4201035742，赛道长 1622.00694 m。新版四组比赛均跑完一圈，模拟用时 44.77 s，峰值 187.5 km/h，每圈 12 张。跟车、车头与车内使用相同的切换里程。未改路线、碰撞、发车、检查点和协议。
- 168 组共 336 张 JPEG，逐张解码、画幅和组内唯一性通过。Chrome 在 1360、390 像素宽度各打开全部组，核对分割线拖动、单图、原图地址、按键和循环。标准档 4:3 回城 1550 m 中央下方灰度 ≥250 占比从 0.25% 降至 0.21%；16:9 戏院 22 m 同一区域从 3.55% 升至 5.26%，留作人工逆光检查。
- 截图允许在窗口被遮挡时继续绘制。性能采样要求窗口可绘制，若受遮挡导致无法绘制，验证脚本报错退出，整次作废，换标签复跑。比赛截图和计时使用独立进程。
- 计时后完善了异常退出流程。主动最小化复测时，occluded_detail 拍齐 20 张 4:3 近景；abort_perf 按预期退出 1，没有输出帧间隔或资源泄漏警告。恢复窗口后 resume_perf 两档各 60 帧，退出 0。以上均不纳入预算。

### H14 同机预算

流畅档初测三轮帧间隔中位由 2.90 升至 4.16 ms。给岸边货箱增加按屏幕尺寸切换的简模后，两档平均图元从 84496 / 87030 降到 74965 / 77499。与未简化的 blocks2 近景对比，标准档 16:9 的箱门、吊具平均灰度绝对差分别为 0.01、0.05（满量程 255，期间也更新了地面投影）。

简化后与 H10 同期交替跑三轮，1280×720，每档预热 36 帧、沿全圈采样 360 帧。下表为各项的三轮中位数，日志 `visible_h10{1,2,3}.log` 和 `visible_lab{1,2,3}.log`。先前停在窗口遮挡的 lod_h101 没有完整数据，不纳入统计。

| 画质 | 建场 ms | 帧间隔中位 ms | P95 ms | 平均调用 | 平均图元 |
|---|---:|---:|---:|---:|---:|
| 流畅 H10 → H14 | 951 → 974 | 5.52 → 5.40 | 25.41 → 20.18 | 116.5 → 118.5 | 73179 → 74965 |
| 标准 H10 → H14 | 894 → 804 | 5.39 → 6.16 | 27.09 → 22.42 | 201.5 → 205.0 | 75731 → 77499 |

标准档帧间隔中位增加 14.3%，各耗时指标的三轮中位均在 +20% 预算内。H10 流畅档单轮中位在 2.89–15.81 ms 之间，H14 为 4.10–16.24 ms。轮间波动大，不能据此推断稳定提帧或与上一轮不同时间的采样直接比较。仍未做人工连续驾驶、Android 真机性能与发热、跨版本联机测试，未重新打包。

## H17 晴湾城

基线 f781a18（H14），新版接续 f7031a6。使用 Godot 4.6.3 GL Compatibility。在 `builds/Temp/harbor/` 下，`lab` 留作 H14，`bay` 是测试新版的隔离工程。两边的截图均写入各自的 `builds/Temp/harbor/标签/`。所有新版画面和这次重新拍摄的旧版建筑机位均使用 Intel UHD Graphics 630。旧版赛道定点、比赛沿用 H14 成片，显卡为 Radeon Pro 5300M；帧耗另用同一显卡交替测。

在已导入的工程中，按本文开头的命令运行，定点与比赛沿用原参数。用于地标、低楼、街区全景的附加命令为：

```sh
"$editor" --disable-vsync --audio-driver Dummy --script res://tools/verify_harbor.gd -- bayView 0 bay
"$editor" --disable-vsync --audio-driver Dummy --script res://tools/verify_harbor.gd -- bayView43 0 bay 4x3
```

旧版近景用隔离工程 `lab/tools/before_bay.gd`，只移入新机位及选择逻辑，保留 H14 对场景的检查。新版另检查四个地标、两个桥端低楼和装卸厅的网格与材质。下表的标签再加 `43` 即为 4:3，例如 `bayRace43`。每个标签均含流畅档和标准档。

| 机位 | H14 / lab | H17 / bay | 同机位对照 |
|---|---|---|---:|
| 14 处城市建筑 | beforeView | bayView | 56 组 |
| 20 处赛道定点 | street2 | sunnyStreet | 80 组 |
| 12 处比赛 | drive2 | bayRace | 48 组 |

- 最终 GLB 复测为 138 个节点、59,206 个三角形，近景组团最小净距 16.45 m，最近模型距中心线 15.97 m。另按赛道采样切线，在 59 m、143 m 两座人行连廊的四个端部，沿桥跨方向向对应楼体的三角面投射射线。相对桥面高度 −0.29、1.64、3.42 m 各取沿行车方向偏移 −2.5、0、2.5 m 三点；36 条射线都在半跨 22.5 m 内命中，最小搭接约 0.93 m。
- 赛道长 1622.00694 m，两档、两画幅指纹均为 4201035742。四圈 RoadRace 使用 Luce Spider 和 RaceAI，60 Hz 模拟，每圈 44.77 s，峰值 187.5 km/h，截图 12 张，渲染比例保持 0.75 / 1.00。比赛视角包括 6 张跟车、2 张车头和 4 张驾驶舱。日志 baySetB、baySetC 与各标签同名日志可查。16:9 比赛启动时隔离副本的选图简介曾临时改写，已恢复基线原文；工作区和测试工程的 track.tres 均与 H14 一致。
- 标准档 16:9 复拍，按 RGB 三通道均值 ≥250 统计：俯瞰 district 在首次复拍、铺装换材质、白檐调光后分别为 36.05%、7.32%、0.02%（bayClose2、bayPlaza、bayView）。路边 183 m / 1100 m 从 4.70% / 4.81% 降到 0.00% / 0.02%（bayStudy2、sunnyStreet）。这是同机位排查高光的指标。
- 本机打开 `builds/Temp/harbor/sunny.html`，同层保留 lab、bay 目录。静态图为 sunnyBeforeAfter.jpg、sunny.jpg 和 sunnyLap.jpg。共 184 组、368 张截图，解码、尺寸、同档同组唯一性和对照脚本语法通过。新比赛截图中央下方（画面中间一半宽、y ≥315）灰度 ≥250 的最高占比：16:9 为 0.005%，4:3 为 0.004%。日志未见脚本、着色器和资源错误。
- Playwright 在无头 Chromium 148 直接打开本机对照页。1440 × 960 下实测分界线拖动、三档对照按钮、首尾循环、方向键、建筑 / 定点 / 比赛切换、画质和画幅切换；390 × 844 下复测拖动，页面无横向溢出。两侧原图链接对应当前图片，未出现页面异常或资源请求失败。

### H17 同机预算

Intel UHD Graphics 630，1280×720。沿用 `360 bench`，每档预热 36 帧、沿完整赛道采样 360 帧，H14 与 H17 交替三轮，表内各项取三轮中位数。日志 `sunnyPerflab{1,2,3}.log`、`sunnyPerfbay{1,2,3}.log`。

| 画质 | 建场 ms | 帧间隔中位 ms | P95 ms | 平均调用 | 平均图元 |
|---|---:|---:|---:|---:|---:|
| 流畅 H14 → H17 | 432 → 202 | 8.26 → 6.53 | 12.13 → 9.03 | 118.5 → 76.4 | 74965 → 58344 |
| 标准 H14 → H17 | 419 → 198 | 11.57 → 8.80 | 15.92 → 11.76 | 205.0 → 105.3 | 77499 → 58927 |

两档均在预算内。这里测的是沿线移动相机，关闭垂直同步，不含车与 HUD，不能推算实际比赛 FPS。未做连续人工驾驶、Android 真机性能与发热、跨版本联机。路线、碰撞、发车、检查点与协议未改，未打包。
