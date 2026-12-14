# 1969 Ford Mustang Boss 429

[近景外观](Boss%20429.blend)、[比赛外观](Boss%20429%20Race.blend) 和 [左舵驾驶舱](Boss%20429%20Cabin.blend) 可以用 Blender 4.5 LTS 打开。预览目录里有前后侧三张棚拍渲染，以及游戏内车库、座舱、极速、过热、报废与恢复画面。

外形参照[福特 1969 Boss 429 宣传册](https://over-drive-magazine.com/wp-content/uploads/2023/04/1969-Boss-429-Mustang-Foldout-Brochure-1-4C.pdf)和[实车后侧照片](https://journal.classiccars.com/2018/12/16/barrett-jackson-countdown-1969-ford-mustang-boss-429-fastback/)。按 108 英寸轴距生成曲面、轮组、座椅、仪表和装饰件，文字使用项目字体。建模脚本沿用本项目的通用几何生成方法。为配合游戏，速度表量程为 450 km/h，超过 380 km/h 的喷射区间使用红色刻度，中央增设数字车速，镜面按游戏视野布置。

从仓库根目录运行以下命令可重新生成三份 Blender 源文件及 GLB，并渲染外观。重新生成会覆盖同名文件，手动修改的版本请先另存。单独更新驾驶舱可在第一条命令末尾添加 `-- cockpit`。

```sh
blender -b --factory-startup --python-exit-code 1 -P art/cars/ford_mustang_boss_429/authoring/build.py
blender -b "art/cars/ford_mustang_boss_429/authoring/Boss 429.blend" -P art/cars/ford_mustang_boss_429/authoring/render.py -- front back side
```

坐标按右、上、后排列，单位为米。车身以两轴中点的地面投影为原点，驾驶舱以眼点为原点。车身颜色、动力、耐久及超频上限在上级目录的 `car.tres`，热量和蓄能由游戏物理逻辑更新。
