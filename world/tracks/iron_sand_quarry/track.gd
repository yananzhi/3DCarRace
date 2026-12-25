extends "res://world/four_lane_track.gd"


func _init() -> void:
	_configure({
		"road_colors": {"sand": Color("#624a3b")},
		"corners": [
			Vector4(145, 0, 80, 19.1), Vector4(295, 96, 22.5, 20.7),
			Vector4(442, 20, 75, 13.9), Vector4(565, 15.6, 95, 19.9),
			Vector4(882, 156, 26.5, 54), Vector4(735, 216, 36, 27),
			Vector4(730, 361, 87, 33), Vector4(525, 368, 83, 21),
			Vector4(370, 305, 21, 18.8), Vector4(224, 412, 26.5, 50),
			Vector4(440, 495, 71, 34), Vector4(285, 672, 89, 33.9),
			Vector4(73, 660, 89, 17.5), Vector4(-120, 548, 83, 26.3),
			Vector4(-326, 596, 26.5, 55.5), Vector4(-207, 415, 78, 34),
			Vector4(-299, 270, 90, 34), Vector4(-174, 0, 24, 24),
		],
		"elevation": PackedVector2Array([Vector2(0, 0), Vector2(145, 0), Vector2(650, 6), Vector2(1068, 6), Vector2(1360, 11), Vector2(1604, 8), Vector2(2358, 14), Vector2(2649, 11), Vector2(3092, 4), Vector2(3282, 0), Vector2(-1, 0)]),
		"checkpoints": PackedFloat32Array([223, 418, 586, 807, 1064, 1265, 1414, 1563, 1723, 1938, 2138, 2318, 2533, 2689, 2862, 3052, 3337]),
		"base_width": 16.2,
		"grid_width": 16.8,
		"hairpin_width": 18.2,
		"shoulder_width": 4.5,
		"hairpins": [Vector2i(5, 6), Vector2i(10, 10), Vector2i(15, 15)],
	})


func _build_scenery(quality: int) -> void:
	preload("res://world/tracks/iron_sand_quarry/scenery.gd").build(self, quality)
