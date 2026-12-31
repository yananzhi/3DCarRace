# 10_details · 接地与生活痕迹

状态：主控，已集成，桌面自动验收通过。负责 authoring/light/、assets/light/、twilight_contact.gdshaderinc、草丛风动及本档案。

目标：补足贴地阴影、静态长影、窗灯和路灯落光；按路段添加生活痕迹和细节，避免贴片重叠。

- [x] 主控已核对边界。
- [x] 实现并记录产物路径、调用接口和参数。
- [x] 自检后交主控在两档实际渲染，记录方法、结果和未验证项。

### 制作记录

方案：按实际场景几何离线投影，按日光方向计算长影，近地轮廓计算软接触，窗和路灯投在同一张地面遮罩。不要新增实时点光或透明叠片。主控同步负责 11，制图工具放在 authoring/light/，着色共用头放在赛道目录，产物放在 assets/light/。

最终收集切换到流畅档，避免只在标准档出现的三组岩壁在流畅档留下悬空影子。twilight_flora.gd 的草簇使用 twilight_grass.gdshader，在顶点阶段按世界位置和时间变形，根部固定，仍用原不透明实例批次。

已用 authoring/light/collect.gd 收集世界空间网格和灯面，bake.py 按 SUN_DIRECTION 投影到赛道路面。assets/light/ground.png 2048×1024，红/绿/蓝分别为静态长影、近地软遮蔽和暖色落光，twilight_contact.gdshaderinc 合成，标准近景关闭静态长影。已在 baked/ 实测，路面、标线、砂地和街区地坪共享。

### 主控验收

已在 06b、10b 接入后重烘：确认采集时两个停车节点、街区网格和岩柱齐全，sun.bin 为 5,153,764 字节，ground.png 三个通道峰值为 255 / 255 / 196。最终导入及两档各七点的遮罩开关测试通过。见 [验收记录](../ACCEPTANCE.md)。人工驾驶留意长影过渡和近景风动。

更改投影物、灯位或太阳方向后，从仓库根目录顺序执行下列命令。先确保模型已由 Godot 导入；Python 需 NumPy、Pillow，采集失败不要沿用旧的 sun.bin。

```powershell
$editor = "./DEPS/godot-4.6.3/Godot_v4.6.3-stable_win64_console.exe"
# 第二轮复核：无窗口渲染器读不到 MultiMesh 的实际位置。采集用图形模式，导入可用无窗口。
& $editor --audio-driver Dummy --script res://world/tracks/twilight_ridge/authoring/light/collect.gd
if ($LASTEXITCODE -ne 0) { throw "未生成有效的阴影几何" }
python world/tracks/twilight_ridge/authoring/light/bake.py
if ($LASTEXITCODE -ne 0) { throw "重烘失败" }
& $editor --headless --import
```
