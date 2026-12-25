extends "res://world/four_lane_track.gd"


func _init() -> void:
	_configure({
		"road_colors": {"sand": Color("#845849")},
		"corners": [
			Vector4(180, 0, 130, 27.5), Vector4(380, 110, 125, 34),
			Vector4(570, 22, 110, 34), Vector4(765, 110, 94, 20),
			Vector4(925, 325, 26.5, 55.5), Vector4(660, 285, 95, 34),
			Vector4(530, 430, 20.5, 18.3), Vector4(342, 397, 86, 27.3),
			Vector4(108, 551, 26.5, 50), Vector4(310, 640, 72, 34),
			Vector4(187, 792, 85, 34), Vector4(-80, 775, 110, 19.7),
			Vector4(-305, 655, 95, 34), Vector4(-340, 455, 27, 48.5),
			Vector4(-152, 545, 55, 31), Vector4(-145, 315, 85, 31.1),
			Vector4(-285, 190, 24.5, 26.3), Vector4(-210, 0, 105, 34),
		],
		"checkpoints": PackedFloat32Array([240, 520, 876, 1119, 1396, 1513, 1745, 1956, 2337, 2540, 2795, 2968, 3320, 3710]),
		"base_width": 16.8,
		"grid_width": 17.2,
		"hairpin_width": 18.6,
		"shoulder_width": 4.7,
		"hairpins": [Vector2i(5, 5), Vector2i(9, 9), Vector2i(14, 14)],
	})

func _build_scenery(quality: int) -> void:
	preload("res://world/tracks/red_salt_basin/scenery.gd").new().build(self, quality)
