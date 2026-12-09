# 联机渲染卡顿排查

暮光公路曾在车辆绕回发车位时出现半秒级停顿。旧赛局 CSV 先把耗时定位到绘制区间，再用同一路线的对照实验缩小触发条件。macOS 主线程采样最终捕捉到 Intel OpenGL 驱动在绘制调用里同步编译像素着色器。复现这一问题的条件是房主前灯首次照到对手车时，所需的着色器变体尚未编译。

## 启动与参数

在仓库根目录启动 Godot。参数前的 `--` 将其交给游戏脚本。

```bash
./DEPS/godot-4.6.3/Godot.app/Contents/MacOS/Godot --path . -- --lan-trace
```

同样的参数可传给打包后的游戏。macOS 可直接运行 App 包内的可执行文件。

```bash
"./builds/Dusk Ridge 0.4.2.app/Contents/MacOS/Luce Spider · 暮光公路" -- --lan-trace
```

| 参数 | 行为 |
| --- | --- |
| `--lan-trace` | 开启联机 CSV。房主记录快照发送，客机记录快照接收。两端都记录赛道准备和慢操作，有图形窗口时还记录绘制耗时。对照时两端都加。 |
| `--skip-opponent-warmup` | 跳过专门摆放和绘制对手车的预热，包括从不同距离绘制真实发车位。常规赛道预热以及赛道指定的预热点仍会执行。比赛中照常显示对手。 |
| `--trace-hide-opponents` | 在已开启联机追踪的进程中隐藏对手车身和相关绘制效果。对手仍在联机、模拟和碰撞中。该进程也跳过对手车的专门预热。 |

## 对照跑法与读数

固定房主机器、GPU、赛道、车型、发车位、画质、窗口大小和视角。让客机停在发车位，房主以相近的路线和速度通过，避免碰撞。每组从新进程开始，至少跑两圈。记录测试顺序和图形缓存状态。必要时交换 A、B 的顺序复跑。客机始终加 `--lan-trace`，下表列出房主参数。

| 组别 | 房主参数 | 比较目的 |
| --- | --- | --- |
| A | `-- --lan-trace --skip-opponent-warmup` | 关闭额外预热，正常绘制对手。 |
| B | `-- --lan-trace` | 对照 A，检查默认预热能否消掉首次经过时的峰值。 |
| C | `-- --lan-trace --skip-opponent-warmup --trace-hide-opponents` | 对照 A，检查对手绘制是否触发尖峰，以及入镜后持续增加多少计算。 |

开赛后，每个进程在 `user://lan_traces/` 下生成带时间和 PID 的 CSV，终端会打印实际路径。默认 Mac 路径是 `~/Library/Application Support/Godot/app_userdata/Luce Spider · 暮光公路/lan_traces/`。记录约每秒写盘一次，正常退出会写完缓冲。若有 `overflow` 行，用 `dropped_rows` 判断丢了多少记录。

1. 先看 `race_ready` 的 `quality`、`graphics`、`opponent_warmup`、`hide_opponents` 和 `track_warmup_stations`，核对组别与画质。`warmup_us` 是预热耗时，实际 GPU 和驱动见房主启动日志。客机首次收到快照前的准备行可能使用本地生成的赛局 ID。
2. 按 `race_id` 和 `tick` 对齐两端。每份快照按车写多行，算包间隔前分别按 tick 去重。房主用相邻 `tx.send_us` 做差，客机用相邻 `rx.recv_us` 做差。两端时间原点各自独立。对照同一对 tick 的两个间隔，可以判断收包空档是否已出现在房主发送侧。`recv_us` 取自游戏的收包回调，`frame_us` 记录本机最近两次帧回调的间隔。
3. 用 `station_m` 和圈次对齐路线。用 `long_frame` 找至少 50 ms 的帧间隔，并查看 `detail` 的 `update_us`、`before_draw_us`、`draw_us`、`after_draw_us`。`draw_us` 是两次绘制信号之间的墙钟时间，可能包含着色器编译、驱动等待及绘制工作。缺少绘制信号时，后三项记为 `-1`。旧版长帧行的 tick 和赛道位置可能来自下一次场景更新。对有绘制信号的旧记录，可用 `sample_us + update_us + before_draw_us` 找绘制开始前最近的房主快照。新版直接写入被测帧的 tick 和位置。
4. 用大约每秒一条的 `render_sample` 比较持续负载。它用 `duration_us` 记录绘制间隔，并和 `long_frame` 一样带有 `opponents_in_frustum`、`nearest_opponent_camera_m`、`draw_calls` 和 `primitives`。视锥计数按对手车的模型原点估算，视口统计也包含赛道。要比较逐帧峰值和分布，可在本地测试入口记录每帧的绘制信号与所在圈次。
5. 查看至少 8 ms 的 `authority_step`、`snapshot_build`、`snapshot_rpc` 和 `snapshot_apply`，确认慢的是哪段工作。如果 `draw_us` 在同一赛道位置重复飙升，另起一趟在尖峰前对房主用 macOS 的 `sample` 采样。比如房主 PID 为 12345 时执行 `sample 12345 4 1 -file /tmp/dusk-ridge-sample.txt`。用帧日志核对采样窗口确实跨过了尖峰，再检查主线程调用栈。

## 暮光公路的实测证据

旧赛局 `b90abf84af42a952` 第一次绕回起点时，绘制耗时 561 ms，房主两个快照之间隔了 581 ms。紧接着一帧绘制用了 190 ms。房主的模拟步、快照构造和 RPC 均未触发 8 ms 的打点。

初始 A/B/C 在 Intel UHD 630 上使用 Godot 4.6.3、GL Compatibility、1280×720、低画质和跟车视角。房主驾驶 Luce Spider，headless 客机的 AE86 停在发车位，两进程通过 `127.0.0.1` 联机。每组都跑了两圈，赛道预热点保持开启，且全程没有超过 50 ms 的绘制帧。A 的接近段两圈绘制中位分别为 9.10 和 8.73 ms，C 为 5.33 和 5.24 ms。绘制调用中位数由 114 降到 52，说明对手入镜会持续增加负载。这组基线还不足以解释半秒级尖峰。

随后用旧 CSV 的 30 Hz 坐标回放房主路线，朝向由速度方向估算。旧 CSV 没有车型字段，回放选用 Bastion B6 和 AE86。前几个对照在同一 Intel OpenGL 驱动上进行，保留常规赛道预热，临时移除赛道资源里为旧尖峰补上的三个预热点。

| 旧路线回放条件 | 接近段最大绘制 | 观察 |
| --- | ---: | --- |
| 关对手预热，前灯照常 | 744.52 ms | 首圈 45.82 秒，赛道 1751.09 米，对手距相机 49.2 米。对应房主发包、客机收包间隔分别为 768.68 和 766.54 ms。 |
| 关对手预热，隐藏对手 | 5.90 ms | 同一段赛道继续绘制，对手继续参与模拟。 |
| 关对手预热，只让前灯避开对手车身 | 10.66 ms | 用临时测试入口改灯光遮罩。对手仍正常显示，房主前灯照常照到赛道。 |
| 关对手预热，只运行房主进程 | 642.56 ms | 保留两辆车和同一条路线。在 1751.09 米处仍出现长帧。 |
| 先跑有预热的 B，再启动关预热的 A | 8.97 / 636.13 ms | B 保持平稳，紧接着的 A 在同一位置再次卡顿。 |

慢帧期间的主线程采样经过 `RenderingServerDefault::_draw`、`RasterizerSceneGLES3::render_scene` 和 `glDrawElements_ACC_GL3Exec`，落在 `AppleIntelKBLGraphicsGLDriver` 的 `USC::CompilePixelShaderOpenGL`。因此绘制阶段的判断有调用栈支持，隐藏与灯光遮罩对照则把触发条件缩小到前灯照亮对手车身时的着色器组合。

原有默认预热在旧路线对照中已将接近段峰值降至 9.07 ms。改动保留原有预热，并在倒数前从本车发车位后方 50、42、34、24 米绘制真实的发车阵列，让这类光照变体在加载期间就有机会完成编译。修改后的完整默认设置在 Radeon Pro 5300M 上自动驾驶两圈，绘制峰值 41.9 ms。旧路线回放的接近段峰值 22.4 ms，全程峰值 46.4 ms。旧赛局另一次发车后约 452 ms 的尖峰仍缺少稳定复现，成因待查。

追踪入口和记录格式见 [联机流程](lan.gd)、[CSV 写入](lan_trace.gd) 和 [比赛渲染](../game/road_race.gd)。
