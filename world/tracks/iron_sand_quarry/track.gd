extends "res://world/four_lane_track.gd"


func _init() -> void:
	_configure({
		"corners": [
			Vector4(145, 0, 80, 19.1), Vector4(295, 96, 73, 32.1),
			Vector4(442, 20, 75, 13.9), Vector4(565, 15.6, 95, 19.9),
			Vector4(845, 155, 10.6, 4.8), Vector4(737, 130, 10.8, 4.9),
			Vector4(730, 323, 96, 34), Vector4(525, 368, 83, 21),
			Vector4(370, 305, 71, 30.4), Vector4(224, 412, 13, 5.9),
			Vector4(440, 495, 71, 34), Vector4(285, 672, 89, 33.9),
			Vector4(73, 660, 89, 17.5), Vector4(-120, 548, 83, 26.3),
			Vector4(-326, 596, 13, 5.9), Vector4(-207, 415, 78, 34),
			Vector4(-299, 270, 90, 34), Vector4(-174, 0, 92, 34),
		],
		"elevation": PackedVector2Array([Vector2(0, 0), Vector2(145, 0), Vector2(650, 6), Vector2(950, 6), Vector2(1275, 11), Vector2(1565, 8), Vector2(2300, 14), Vector2(2600, 11), Vector2(3090, 4), Vector2(3280, 0), Vector2(-1, 0)]),
		"checkpoints": PackedFloat32Array([210, 425, 580, 780, 912, 1160, 1310, 1505, 1618, 1870, 2070, 2250, 2500, 2620, 2850, 3030, 3340]),
		"base_width": 16.2,
		"grid_width": 16.8,
		"hairpin_width": 18.2,
		"shoulder_width": 4.5,
		"hairpins": [Vector2i(5, 6), Vector2i(10, 10), Vector2i(15, 15)],
		"shoulders": [
			{"side": -1, "from": Vector3(5, 0, -39), "to": Vector3(5, 0, -19), "fade_in": 25, "fade_out": 8, "width": 5.8, "cap": true},
			{"side": -1, "from": Vector3(5, 0, -12), "to": Vector3(5, 1, -6), "fade_in": 64, "fade_out": 10, "width": 13.0},
			{"side": 1, "from": Vector3(5, 0, -16), "to": Vector3(6, 0, 3), "fade_in": 38, "fade_out": 20, "width": 0.85, "cap": true},
			{"side": -1, "from": Vector3(6, 0, -1), "to": Vector3(6, 1, 12), "fade_in": 12, "fade_out": 24, "width": 1.0, "cap": true},
			{"side": 1, "from": Vector3(6, 1, 12), "to": Vector3(6, 1, 25), "fade_in": 11, "fade_out": 32, "width": 8.0},
			{"side": 1, "from": Vector3(10, 0, -18), "to": Vector3(10, 1, 15), "fade_in": 25, "fade_out": 28, "width": 2.2, "cap": true},
			{"side": -1, "from": Vector3(10, 0, -12), "to": Vector3(10, 1, 5), "fade_in": 64, "fade_out": 49, "width": 12.5},
			{"side": 1, "from": Vector3(15, 0, -20), "to": Vector3(15, 1, 17), "fade_in": 25, "fade_out": 28, "width": 2.2, "cap": true},
			{"side": -1, "from": Vector3(15, 0, -12), "to": Vector3(15, 1, 5), "fade_in": 64, "fade_out": 49, "width": 12.5},
		],
		"brake_zones": [Vector3(5, 605, 645), Vector3(10, 1420, 1460), Vector3(15, 2398, 2438)],
	})


func _build_scenery(quality: int) -> void:
	preload("res://world/tracks/iron_sand_quarry/scenery.gd").build(self, quality)
