# 暮光公路 · 地形烘焙

游戏只读取 `assets/relief/{ridges,mesas,floor}.res`。高程、道路采样和中间网格放在本机 `builds/Temp/twilight/relief/`，不随游戏分发。网格和带 mipmap 的贴图保存在同一资源里。

## 来源

美国地质调查局（USGS）[3D Elevation Program](https://www.usgs.gov/3d-elevation-program) 公共领域高程数据。帕纳明特山脉的山脊、冲沟和纪念碑谷的岩台经缩放、重排和光照处理，用于虚构赛道，不按现实地理位置连接。

首次制作时把以下完整 GeoTIFF 放进上述临时目录，保留原文件名：

- [USGS_1_n37w118.tif](https://prd-tnm.s3.amazonaws.com/StagedProducts/Elevation/1/TIFF/current/n37w118/USGS_1_n37w118.tif)：1 角秒，3612 × 3612。截取帕纳明特山脉，缓存为 `range.npy`。
- [USGS_13_n37w111.tif](https://prd-tnm.s3.amazonaws.com/StagedProducts/Elevation/13/TIFF/current/n37w111/USGS_13_n37w111.tif)：1/3 角秒，10812 × 10812。两个相邻取景分别缓存为 `valley.npy`、`mittens.npy`。

像素窗口见 [bake.py](bake.py) 的入口。已有相应缓存时不再读取整幅 TIFF；更换数据源时换用干净的临时目录。`current` 可能更新，本次三个裁片按行排列、小端 float32 高程值的 SHA-256 依次为：

```text
range    a28c8361090906f8ab02239bd55f3baeef053328e61ad9d061d8d3805374daea
valley   35ab33463244c38e4f3af89e18bb60343256a25e2fac278aa0c8565ffdb82488
mittens  7c121dea9476d59304ce28af5653bf7d71788bc4e781bee5b177d54223efe44e
```

## 生成

使用已导入的项目和现有三份场景资源。从仓库根目录运行，Python 需 NumPy、Pillow、pydelatin（本次为 2.5.2、13.0.0、0.4.0）。每步退出码为 0 才进行下一步。

```powershell
$editor = "./DEPS/godot-4.6.3/Godot_v4.6.3-stable_win64_console.exe"
$pack = "res://world/tracks/twilight_ridge/authoring/relief/pack.gd"
& $editor --headless --path . --script $pack -- sample
python world/tracks/twilight_ridge/authoring/relief/bake.py
& $editor --headless --path . --script $pack
```

第一步每 0.125 m 记录道路 X、外缘半宽、Z；生成坡面时每 2 m 取样一次，中心线两边 29 m 内的网格顶点保持在基准地平面。第二步烘焙两层山脊、两块岩台及坡面细节。第三步保存 Godot 资源。改变地形后，按[地面光照说明](../../realism/tasks/10_details.md)重新收集并烘焙投影，再按[验收步骤](../../realism/ACCEPTANCE.md)检查道路与两档画质。

改变网格时同步检查 `twilight_scenery.gd` 中的 `FLOOR_*`、`_ground`、`_seat_cliff` 和 `twilight_dirt.gdshader` 的坐标映射。地面原点 XZ = (−465, −542)，154 × 115 顶点，间距 6 m；坡面图为 1225 × 913，间距 0.75 m。改变太阳方向时同步更新 `bake.py` 的 `SUN` 和赛道 `SUN_DIRECTION`。
