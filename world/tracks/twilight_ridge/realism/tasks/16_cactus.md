# 16 · 仙人掌与荒漠

[第二轮](../ROUND_2.md) · 已接入，两档已拍。同时检查程序生成的 DesertPlants 和实例化的 mojave_Saguaro。主干应有根部木栓化、沟棱、圆冠和弧形分枝，株型应有变化。

范围：twilight_scenery.gd 的沙生植物、twilight_flora.gd、必要时 authoring/flora 与 assets/flora。

验收：两档检查背光轮廓、根部、重复、距离切换，保留草和约书亚树及既有布局随机流。

已做：程序株补弧形弯头、圆顶封口、棱沟、基部木栓色和扁掌边缘色。Blender 4.5.17 用 [08 原命令](08_vegetation.md) 重建 mojave.glb，新增幼株与双叉株，按里程和道路侧别选择，无额外随机抽样。Godot 4.6.3 `--headless --import` 已成功。

证据：`r2_cactus 0` 两档均为幼株 4、双叉 4、成熟 3；Joshua 13，草 298/542。157 m 看幼株，230 m 看程序大株。下一步 17：重烘和整圈联测。
