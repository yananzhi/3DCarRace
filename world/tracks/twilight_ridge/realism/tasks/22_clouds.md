# 22 · 暮色云层

[第三轮](../ROUND_3.md) · 已接入，桌面专项取景完成。查 twilight_sunset.gd 与对应 shader。关注日盘附近、荒漠背光和不同高度的云形、明暗、透视与接缝。固定日光，兼顾两档开销。

素材选用 [Qwantani Sunset (Pure Sky)](https://polyhaven.com/a/qwantani_sunset_puresky)，摄影 Greg Zaal，处理 Jarod Guest，Poly Haven CC0。4K Radiance 源文件已放本机 builds/Temp/twilight/qwantani_sunset_puresky_4k.hdr（16,890,545 字节）。下一步测太阳中心与亮度，离线制成赛道专用半球云图；保留 SUN_DIRECTION 和日盘。

选片修订：第一张中高空几乎无云。比较 12 张 Pure Sky 小样的分高度对比度，选用 [Evening Road 01](https://polyhaven.com/a/evening_road_01_puresky) 的 4K HDR，摄影 Sergej Majboroda，天空编辑 Jarod Guest。Qwantani 仅为候选，未入项目。

接入：`authoring/sky/grade.py` 仅需 NumPy 和 Pillow，读取 builds/Temp/twilight/evening_road_01_puresky_4k.hdr，输出 assets/sky/evening.jpg，再用 Godot `--headless --import`。保留原日光和雾，按视线与太阳的夹角采样半球，地平线和天顶淡出。初版 `r3_sky 0` 两档无错误，116 m 上部 190 行中位亮度从 174 升至 210，偏白。已降低曝光、增加局部对比与地平线暖雾，待核查最终图。

最终版：`r3_grade_import`、`r3_final 0` 退出 0。4096×1024 半球 JPEG 746,023 字节；左右边界通道差中位 1/255、P99 6/255。116 m 同区中位亮度改为 192，957 m 背光为 145。天空为静态全景；没有引入每帧天气模拟。下一步 23 补拍接缝、日盘与天顶，复核比赛。

补拍完成：本机 `builds/Temp/twilight-r3-ab/sky_views.gd` 对第二、三轮分别调用 Sunset.build，1280×720、竖直视野 64°，仅显示天空，两档各 3 张无损图，见 `builds/Temp/twilight/r3_atmos_{before,after}/`。灯光方向校验通过。日盘全白区域重心距画面中心均不足 0.3 像素。背阳抬头 32°，拼接线两侧相邻列逐通道绝对差 P99 为 5 / 6（流畅 / 标准，满值 255），附近 40 列为 4 / 5。天顶中心 8×8 像素各通道极差为 0。这些是静帧检查，不能据此判断高速转向时的闪烁。
