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
