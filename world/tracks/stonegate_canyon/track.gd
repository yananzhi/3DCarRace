extends "res://world/four_lane_track.gd"


func _init() -> void:
	_configure({
		"corners": [
			Vector4(155, 0, 105, 20.9), Vector4(330, 90, 100, 34),
			Vector4(480, 25, 95, 34), Vector4(650, 120, 75, 14.8),
			Vector4(784, 320, 14, 6.3), Vector4(540, 252, 12.4, 5.6),
			Vector4(745, 443, 95, 34), Vector4(655, 610, 75, 25.3),
			Vector4(455, 666, 100, 25.7), Vector4(248, 593, 91, 29.3),
			Vector4(44, 686, 13, 5.9), Vector4(173, 785, 66, 34),
			Vector4(-56, 891, 70, 26), Vector4(-285, 780, 99, 34),
			Vector4(-310, 550, 88, 24.7), Vector4(-201, 376, 82, 34),
			Vector4(-315, 225, 90, 34), Vector4(-219, 0, 100, 34),
		],
		"elevation": PackedVector2Array([Vector2(0, 0), Vector2(100, 0), Vector2(550, 10), Vector2(1040, 16), Vector2(1440, 20), Vector2(2000, 23), Vector2(2570, 18), Vector2(2930, 19), Vector2(3350, 7), Vector2(3650, 0), Vector2(-1, 0)]),
		"checkpoints": PackedFloat32Array([225, 428, 620, 964, 1166, 1460, 1630, 1850, 2179, 2385, 2580, 2820, 3030, 3230, 3440, 3690]),
		"base_width": 16.0,
		"grid_width": 16.8,
		"hairpin_width": 18.8,
		"shoulder_width": 4.5,
		"hairpins": [Vector2i(5, 5), Vector2i(6, 6), Vector2i(11, 11)],
		"shoulders": [
			{"side": 1, "from": Vector3(5, 0, -18), "to": Vector3(5, 1, 18), "fade_in": 24, "fade_out": 24, "width": 2.6, "cap": true},
			{"side": -1, "from": Vector3(5, 0, -12), "to": Vector3(5, 1, 5), "fade_in": 64, "fade_out": 49, "width": 12.5},
			{"side": -1, "from": Vector3(6, 0, -22), "to": Vector3(6, 1, 24), "fade_in": 25, "fade_out": 26, "width": 1.8, "cap": true},
			{"side": 1, "from": Vector3(6, 0, -12), "to": Vector3(6, 1, 5), "fade_in": 64, "fade_out": 49, "width": 12.5},
			{"side": -1, "from": Vector3(11, 0, -18), "to": Vector3(11, 1, 16), "fade_in": 26, "fade_out": 24, "width": 2.2, "cap": true},
			{"side": 1, "from": Vector3(11, 0, -12), "to": Vector3(11, 1, 5), "fade_in": 64, "fade_out": 49, "width": 12.5},
		],
		"brake_zones": [Vector3(5, 699, 739), Vector3(6, 951, 991), Vector3(11, 1954, 1994)],
	})


func _build_scenery(quality: int) -> void:
	preload("res://world/tracks/stonegate_canyon/scenery.gd").build(self, quality)
