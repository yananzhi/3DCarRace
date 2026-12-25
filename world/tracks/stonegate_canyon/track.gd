extends "res://world/four_lane_track.gd"


func _init() -> void:
	_configure({
		"road_colors": {"sand": Color("#694a38")},
		"corners": [
			Vector4(155, 0, 105, 20.9), Vector4(330, 90, 100, 34),
			Vector4(480, 25, 95, 34), Vector4(650, 120, 75, 14.8),
			Vector4(800, 302, 26, 57), Vector4(525, 259, 27, 56),
			Vector4(745, 443, 27.2, 30.1), Vector4(655, 610, 75, 25.3),
			Vector4(455, 666, 100, 25.7), Vector4(248, 593, 91, 29.3),
			Vector4(36, 665, 26, 50), Vector4(182, 795, 52, 30),
			Vector4(-56, 891, 70, 26), Vector4(-285, 780, 21.5, 19.1),
			Vector4(-310, 550, 88, 24.7), Vector4(-201, 376, 25.5, 27.1),
			Vector4(-315, 225, 90, 34), Vector4(-219, 0, 100, 34),
		],
		"elevation": PackedVector2Array([Vector2(0, 0), Vector2(100, 0), Vector2(550, 10), Vector2(960, 16), Vector2(1325, 20), Vector2(1880, 23), Vector2(2482, 18), Vector2(2843, 19), Vector2(3263, 7), Vector2(3563, 0), Vector2(-1, 0)]),
		"checkpoints": PackedFloat32Array([225, 428, 622, 947, 1124, 1339, 1529, 1752, 2105, 2295, 2529, 2717, 2984, 3149, 3384, 3634]),
		"base_width": 16.0,
		"grid_width": 16.8,
		"hairpin_width": 18.8,
		"shoulder_width": 4.5,
		"hairpins": [Vector2i(5, 5), Vector2i(6, 6), Vector2i(11, 11)],
	})


func _build_scenery(quality: int) -> void:
	preload("res://world/tracks/stonegate_canyon/scenery.gd").build(self, quality)
