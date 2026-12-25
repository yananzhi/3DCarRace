extends "res://world/four_lane_track.gd"

const Scenery := preload("res://world/expedition/scenery.gd")


func _init() -> void:
	_configure({
		"road_colors": {"sand": Color("#8c5535")},
		"corners": [
			Vector4(230, 0, 125.0, 24.0),
			Vector4(430, 126, 118.3, 24.0),
			Vector4(597, 18, 125.0, 24.0),
			Vector4(775, 92, 125.0, 24.0),
			Vector4(900, 310, 59.0, 24.0),
			Vector4(685, 398, 43.0, 24.0),
			Vector4(922, 573, 117.1, 24.0),
			Vector4(808, 800, 122.0, 24.0),
			Vector4(562, 736, 125.0, 24.0),
			Vector4(422, 910, 59.0, 24.0),
			Vector4(233, 772, 117.4, 24.0),
			Vector4(52, 910, 125.0, 24.0),
			Vector4(-167, 847, 59.0, 24.0),
			Vector4(-35, 644, 59.0, 24.0),
			Vector4(-269, 490, 117.3, 24.0),
			Vector4(-442, 687, 82.4, 24.0),
			Vector4(-602, 572, 85.2, 24.0),
			Vector4(-494, 371, 101.4, 24.0),
			Vector4(-675, 235, 59.0, 24.0),
			Vector4(-514, 57, 100.4, 24.0),
			Vector4(-331, 160, 86.0, 24.0),
			Vector4(-212, 0, 125.0, 24.0),
		],
		"elevation": PackedVector2Array([Vector2(0, 0), Vector2(110, 0), Vector2(766, 14), Vector2(1388, -6), Vector2(2345, 18), Vector2(2920, 9), Vector2(3782, 25), Vector2(4500, 0), Vector2(-1, 0)]),
		"checkpoints": PackedFloat32Array([228, 455, 556, 826, 1059, 1241, 1487, 1709, 1938, 2140, 2241, 2350, 2560, 2758, 2962, 3211, 3441, 3610, 3710, 3809, 4004, 4216, 4399, 4580]),
		"base_width": 16.2,
		"grid_width": 17.2,
		"hairpin_width": 18.4,
		"shoulder_width": 3.8,
		"hairpins": [Vector2i(5, 5), Vector2i(6, 6), Vector2i(8, 8), Vector2i(10, 10), Vector2i(13, 13), Vector2i(14, 14), Vector2i(17, 17), Vector2i(19, 19)],
	})
	nitro_gates = PackedFloat32Array([556, 2241, 3710])


func _build_scenery(quality: int) -> void:
	Scenery.new().build(self, quality, 0, preload("res://world/tracks/mara_savanna/horizon.jpg"))
