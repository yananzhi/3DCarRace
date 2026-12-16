# Dusk Ridge · 暮光公路 — 宣传片制作说明

成片：`promo/DuskRidge_Promo_1080p.mp4`
（1920×1080 · 30 fps · H.264 High / yuv420p / BT.709 · AAC 48 kHz 立体声 · 158.4 秒 · 约 204 MB）

> 所有宣传片代码、素材和产物都只放在 `promo/` 下，未改动任何游戏 / 共享文件。

## 成片结构（158.4 秒，全车库 9 辆车）

| 时间 | 内容 | 说明 |
|---|---|---|
| 0:00–0:05.4 | 片头标题卡 | 暗化的 Luce Spider 展台背景 + 标题「暮光公路 / DUSK RIDGE」+「九款车型 · 两条赛道 · 一个夜晚」 |
| 0:05.4–1:31.8 | **9 车 360° 转台展示** | 每车 9.6 秒完整一圈，左下角 `0X / 09` 车型铭牌，每车一句旁白：<br>① Luce Spider（红）② Lamborghini Countach（红，翻灯升起）③ Porsche 911（白）④ GT-R NISMO（白）⑤ AE86 Trueno（白）⑥ Ford Mustang Boss 429（蓝）⑦ Toyota Reiz（银）⑧ Yangwang U9X（红/碳纤）⑨ Bastion B6 APC 装甲车（军绿） |
| 1:31.8–2:02.8 | 第一场：暮光公路（6 车） | 9 个机位：追尾、侧跟、航拍、低机位迎面、路肩、城市段、并排、收尾 |
| 2:02.8–2:27.8 | 第二场：晨风海岸（6 车） | 8 个机位：海岸航拍、追尾、侧跟、前导、低机位、路肩、末段航拍 |
| 2:27.8–2:38.4 | 片尾卡 | 「带上朋友，现在发车。」+ 9 款车型阵容 + LAN 6 人联机信息 |

两场赛道为 6 车发车阵容（Luce Spider、Countach、911、GT-R NISMO、Mustang Boss 429、U9X，
其中晨风海岸以 911 为玩家主车），转台段完整介绍全部 9 辆车。

配音为 `edge-tts` 中文男声 `zh-CN-YunjianNeural`（rate -6%，pitch -3 Hz），共 16 句，
配乐取自游戏内 `twilight_ridge.ogg` 与 `harbor_city.ogg`，人声自动闪避（sidechain ducking），
整体响度约 -14.8 LUFS。

## 目录

```
promo/
├── DuskRidge_Promo_1080p.mp4   # 最终成片
├── assemble.py                 # 阶段 1 裁切/叠层/淡入淡出；阶段 2 混音 + 输出成片
├── make_overlays.py            # 用 PIL 生成标题 / 9 张铭牌 / 赛道卡 / 片尾卡 PNG
├── shots.json                  # 两场比赛的镜头表（机型、起始帧、长度、机位参数）
├── promo_studio.gd             # 暗色转台摄影棚（灯光、余烬背景、转台）
├── capture_showcase.gd         # 转台展示 Movie Maker 录制
├── promo_race_setup.gd         # 启动真实比赛场景、关闭处理与 HUD、提升 AI 模型精度
├── promo_roster.gd             # 两场比赛的固定发车阵容
├── promo_timeline.gd           # DRT1 时间线读取与逐帧回放
├── promo_shots.gd              # 追尾 / 侧跟 / 前导 / 路肩 / 低机位 / 航拍 机位预设
├── capture_race.gd             # 按镜头表分段回放比赛时间线并用 Movie Maker 录制
├── sim_race.gd                 # 确定性比赛模拟（headless），写出 DRT1 时间线
├── race_preview.gd             # 每个赛车镜头中点的取景静帧
├── studio_preview.gd           # 全部车辆展台静帧
└── build/
    ├── overlays/               # 字幕叠层 PNG（title / car_1..9 / sec_* / end）
    ├── vo/                     # 16 句中文配音 MP3（title、luce、countach、porsche、
    │                           #   gtr、ae86、mustang、reiz、u9x、bastion、lineup、
    │                           #   sunset、coast、push、end1、end2）
    ├── sim/                    # 两场比赛的确定性时间线（sim_sunset.bin / sim_coast.bin）
    └── clips/                  # 加了叠层与淡入淡出的分段中间片（c00_intro、c01..c09 车、
                                #   c10_sunset、c11_coast、c12_end）
```

## 复现流程

1. **模拟比赛时间线**（headless，已保存到 `promo/build/sim/`）：
   ```
   Godot --headless --path . --script res://promo/sim_race.gd -- twilight_ridge sunset 40 <out>/sim_sunset.bin 3
   Godot --headless --path . --script res://promo/sim_race.gd -- dawn_coast coast 35 <out>/sim_coast.bin 3
   ```
2. **录制 1080p 素材**。`project.godot` 里有窗口覆盖尺寸 1280×720，Movie Maker 的
   `--resolution` 会被它覆盖。录制前在仓库根目录临时放一个 `override.cfg`（录完删除）：
   ```ini
   [display]
   window/size/viewport_width=1920
   window/size/viewport_height=1080
   window/size/window_width_override=1920
   window/size/window_height_override=1080
   ```
   然后用 Movie Maker 录制到 `PROMO_CLIPS` 目录（默认
   `C:/Users/HONOR/AppData/Local/Temp/opencode/promo_clips`）：
   ```
   # 转台展示（每车 9.6 s；车序与起转角度）
   #   luce_spider factory 9.6 172 / lamborghini_countach factory 9.6 170 popup
   #   porsche_911 pearl_white 9.6 172 / nissan_gtr_nismo factory 9.6 172
   #   toyota_ae86 factory 9.6 170 / ford_mustang_boss_429 factory 9.6 171
   #   toyota_reiz factory 9.6 172 / yangwang_u9x factory 9.6 172
   #   bastion_apc factory 9.6 172
   Godot --path . --write-movie <clips>/show_<car>.avi --fixed-fps 30 \
         --script res://promo/capture_showcase.gd -- <car> <paint> 9.6 <yaw> [popup]
   # 两场赛车（按 shots.json 全部镜头）
   Godot --path . --write-movie <clips>/final_sunset.avi --fixed-fps 30 \
         --script res://promo/capture_race.gd -- sunset <out>/sim_sunset.bin
   Godot --path . --write-movie <clips>/final_coast.avi --fixed-fps 30 \
         --script res://promo/capture_race.gd -- coast <out>/sim_coast.bin
   ```
   Movie Maker 会把加载帧也录进去，`capture_*.gd` 会打印 `CAPTURE_START <帧号>`；
   `assemble.py` 已按日志里的起始帧（转台 16、sunset 33、coast 37）做了裁切。
3. **叠层、配音**：`python promo/make_overlays.py`；配音用 `edge-tts` 生成到 `promo/build/vo/`。
4. **组装成片**：
   ```
   python promo/assemble.py stage1   # 裁切、叠层与淡入淡出 -> promo/build/clips/
   python promo/assemble.py stage2   # 拼接 + 配乐/人声闪避混音 + loudnorm -> promo/DuskRidge_Promo_1080p.mp4
   python promo/assemble.py          # 两步一起跑
   ```

## 设计要点

- **展示**：暗色转台 + 余烬背景 + 暖色主光 / 冷色轮廓光，固定 3/4 机位，车辆自转一整圈 360°
  （`start_yaw + 360°·u`），Countach 在转到一半时升起翻灯；装甲车通过 `showroom_camera_scale = 1.70`
  自动拉远机位，保持整车入画。
- **比赛**：AI 以 `PROFESSIONAL` 等级在 headless 模式确定性模拟 40 s / 35 s，把每帧车辆快照存成 `DRT1`
  时间线；回放时逐帧套用到真实比赛场景（`promo_race_setup.gd` 把 6 台车全部换成高精度 `body.glb`），
  所有机位只由回放快照驱动，因此同一个镜头从时间线任意帧开始都能得到一致的画面。
- **镜头表**（`shots.json`）：暮光公路 9 镜 930 帧（31.0 s），晨风海岸 8 镜 751 帧（25.03 s），
  每次换镜在绘制画面上直接切到下一镜的起始帧。
- **音轨**：`twilight_ridge.ogg`（51.9 s）覆盖片头与前五台转台车，`harbor_city.ogg`（57.4 s）
  在 AE86 段淡入并覆盖后四台车与两场比赛，第二遍从 104.5 s 处重叠淡入直到片尾淡出；
  配音经 `sidechaincompress` 对配乐闪避后统一做 `loudnorm I=-14 LUFS`。
- **总帧数**：162（片头）+ 9×288（转台）+ 930（暮光公路）+ 751（晨风海岸）+ 317（片尾）= 4752 帧。
