# Tesla Roadster · AERO

这辆飞翼版以 [Roadster Rocket](https://www.tesla.com/roadster?lang=en) 的窄灯带、低座舱和冷气喷口为灵感。折叠翼、侧喷机构及布局为《暮光公路》设计。车身和仪表脚本沿用项目仰望 U9X 的曲面工具、轮胎及驾驶舱取景方法，字体来自本项目。

在 Blender 4.5 LTS 打开 [AERO.blend](AERO.blend) 或 [AERO Race.blend](AERO%20Race.blend) 后播放时间轴。第 1 帧收翼，第 13 帧过渡，第 25 帧展开，第 49 帧复位。车身长 4.78 米，轴距 2.84 米，含后视镜宽 2.16 米，展开翼展 6.45 米。车身两侧、车底和后部共十二个冷气喷口的局部 −Z 标记气流喷射方向。两侧襟翼绕各自的局部 +Z 轴旋转。导出的 GLB 仅保留收翼姿态和各部件的变换原点，游戏按模拟进度驱动每个枢轴。

[AERO Cockpit.blend](AERO%20Cockpit.blend) 为独立的左舵单座视角。三面镜、车速、飞行姿态、气压与高度由游戏动态绘制。左右、上下、前后按游戏坐标编写，+X 朝右，+Y 朝上，−Z 朝前。预览在 [previews](previews/) 中。

在项目根目录使用以下命令重新生成源稿与 GLB。命令会覆盖脚本生成的同名文件。只需单个模型时在第一条命令末尾加 `-- body`、`-- body_race` 或 `-- cockpit`。

```sh
blender --background --factory-startup --python-exit-code 1 --python art/cars/tesla_roadster_rocket/authoring/build.py
blender --background art/cars/tesla_roadster_rocket/authoring/AERO.blend --python-exit-code 1 --python art/cars/tesla_roadster_rocket/authoring/render.py -- folded transition flight rear chase side
```
