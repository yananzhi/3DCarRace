# 验收与复拍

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
