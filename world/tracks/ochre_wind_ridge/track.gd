extends "res://world/four_lane_track.gd"


func _init() -> void:
	_configure({
		"road_colors": {"sand": Color("#64513a")},
		"corners": [
			Vector4(198, 0, 75, 32.3), Vector4(280, 135, 64, 32.6),
			Vector4(165, 281, 27.5, 37.5), Vector4(310, 400, 79, 34),
			Vector4(169, 588, 75, 34), Vector4(327, 790, 26.5, 60),
			Vector4(88, 711, 75, 21.7), Vector4(-110, 788, 26, 29.2),
			Vector4(-240, 622, 80, 34), Vector4(-22, 470, 26, 49.5),
			Vector4(-235, 363, 72, 20.4), Vector4(-410, 400, 19.8, 17.1),
			Vector4(-555, 258, 78, 31.1), Vector4(-820, 305, 26.5, 54.5),
			Vector4(-676, 105, 82, 17.9), Vector4(-500, 25, 81, 28.2),
			Vector4(-335, 95, 72, 26.8), Vector4(-155, 0, 83, 16.9),
		],
		"elevation": PackedVector2Array([Vector2(0, 0), Vector2(125, 0), Vector2(495, 13), Vector2(800, 29), Vector2(993, 17), Vector2(1217, 8), Vector2(1457, 12), Vector2(1745, 24), Vector2(2049, 18), Vector2(2409, 28), Vector2(2598, 20), Vector2(2890, 6), Vector2(3330, 0), Vector2(-1, 0)]),
		"checkpoints": PackedFloat32Array([265, 429, 788, 976, 1142, 1308, 1515, 1747, 1935, 2154, 2341, 2533, 2770, 2958, 3158, 3328, 3528]),
		"base_width": 16.4,
		"grid_width": 17.0,
		"hairpin_width": 18.4,
		"shoulder_width": 4.7,
		"hairpins": [Vector2i(6, 6), Vector2i(10, 10), Vector2i(14, 14)],
	})


func _build_scenery(quality: int) -> void:
	preload("res://world/tracks/ochre_wind_ridge/scenery.gd").build(self, quality)
