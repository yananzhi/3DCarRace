# 仰望 U9 Xtreme · Track Test 01

可直接打开 `U9X Track 01.blend` 查看近景车，`U9X Race.blend` 是精简外观，`U9X Cockpit.blend` 是左舵眼点下的驾驶舱。预览图在 `previews/`，其中 `front.jpg`、`back.jpg` 是 Blender 渲染，另外三张是游戏截图。

模型按[仰望 U9X 图集](https://www.yangwangauto.com/u9x-detail-page.html)及[首发车型照片和尺寸](https://www.autohome.com.cn/news/202509/1309156.html)绘制。以 2.9 米轴距、2.029 米车身宽度和 325/35 R20 轮胎为比例基准。车身、轮组、车贴、座舱和碳纤维纹理由此目录的脚本生成，字形沿用游戏的 Barlow Condensed。照片仅用于观察外形。驾驶舱单独调整了屏幕和镜面位置，供游戏的 16:9 与 4:3 视野使用。

使用 Blender 4.5 LTS 从项目根目录重建全部资产会覆盖这三份源文件和对应 GLB。若在 Blender 中手工修改过模型，请保留修改副本。将 `blender` 替换为本机可执行文件即可运行。

```sh
blender --background --factory-startup --python-exit-code 1 --python art/cars/yangwang_u9x/authoring/build.py
```

可在命令末尾加 `-- cockpit` 单独生成驾驶舱，或加 `-- body body_race` 生成两套外观。脚本内坐标依次为右、上、后，单位为米。`studio.py` 统一转换到 Blender 坐标，导出的 GLB 车头朝 −Z。打开 Godot 后由编辑器导入。

游戏数值保存在 `car.tres`。无氮气上限为 305 km/h，氮气增加 20 km/h，满血 125。转向以 Luce Spider 为基准调校，等速 100 km/h、23% 转向输入时，车身转动角速度约低 3.9%。
