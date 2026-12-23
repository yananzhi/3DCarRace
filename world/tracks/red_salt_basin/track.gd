extends "res://world/four_lane_track.gd"


func _init() -> void:
	_configure({
		"corners": [
			Vector4(180, 0, 130, 27.5), Vector4(380, 110, 125, 34),
			Vector4(570, 22, 110, 34), Vector4(765, 110, 94, 20),
			Vector4(925, 325, 15, 6.5), Vector4(660, 285, 95, 34),
			Vector4(530, 430, 95, 34), Vector4(342, 397, 86, 27.3),
			Vector4(108, 551, 13, 5.9), Vector4(310, 640, 72, 34),
			Vector4(187, 792, 85, 34), Vector4(-80, 775, 110, 19.7),
			Vector4(-305, 655, 95, 34), Vector4(-340, 455, 14, 6.3),
			Vector4(-152, 545, 82, 34), Vector4(-145, 315, 85, 31.1),
			Vector4(-285, 190, 82, 34), Vector4(-210, 0, 105, 34),
		],
		"checkpoints": PackedFloat32Array([240, 520, 890, 1120, 1410, 1585, 1810, 2010, 2412, 2615, 2875, 3030, 3390, 3780]),
		"base_width": 16.8,
		"grid_width": 17.2,
		"hairpin_width": 18.6,
		"shoulder_width": 4.7,
		"hairpins": [Vector2i(5, 5), Vector2i(9, 9), Vector2i(14, 14)],
		"shoulders": [
			{"side": -1, "from": Vector3(5, 0, -12), "to": Vector3(5, 1, 5), "fade_in": 64, "fade_out": 49, "width": 12.5},
			{"side": -1, "from": Vector3(9, 0, -20), "to": Vector3(9, 1, 22), "fade_in": 25, "fade_out": 28, "width": 2.0, "cap": true},
			{"side": 1, "from": Vector3(9, 0, -12), "to": Vector3(9, 1, 5), "fade_in": 64, "fade_out": 49, "width": 12.0},
			{"side": 1, "from": Vector3(14, 0, -20), "to": Vector3(14, 1, 19), "fade_in": 25, "fade_out": 25, "width": 2.6, "cap": true},
			{"side": -1, "from": Vector3(14, 0, -12), "to": Vector3(14, 1, 5), "fade_in": 64, "fade_out": 49, "width": 12.5},
		],
		"brake_zones": [Vector3(5, 820, 860), Vector3(9, 1695, 1735), Vector3(14, 2823, 2863)],
	})

func _build_scenery(quality: int) -> void:
	preload("res://world/tracks/red_salt_basin/scenery.gd").new().build(self, quality)
