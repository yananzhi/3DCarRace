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
"$editor" --disable-vsync --audio-driver Dummy --script res://tools/verify_harbor.gd -- review 360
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
