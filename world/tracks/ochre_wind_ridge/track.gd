extends "res://world/four_lane_track.gd"


func _init() -> void:
	_configure({
		"corners": [
			Vector4(198, 0, 75, 32.3), Vector4(280, 135, 64, 32.6),
			Vector4(165, 281, 65, 34), Vector4(310, 400, 79, 34),
			Vector4(169, 588, 75, 34), Vector4(327, 790, 14, 6.3),
			Vector4(88, 711, 75, 21.7), Vector4(-110, 788, 82, 34),
			Vector4(-240, 622, 80, 34), Vector4(-22, 470, 12.8, 5.8),
			Vector4(-235, 363, 72, 20.4), Vector4(-410, 400, 72, 29.7),
			Vector4(-555, 258, 78, 31.1), Vector4(-820, 305, 15, 6.5),
			Vector4(-676, 105, 82, 17.9), Vector4(-500, 25, 81, 28.2),
			Vector4(-335, 95, 72, 26.8), Vector4(-155, 0, 83, 16.9),
		],
		"elevation": PackedVector2Array([Vector2(0, 0), Vector2(125, 0), Vector2(495, 13), Vector2(800, 29), Vector2(1060, 17), Vector2(1300, 8), Vector2(1540, 12), Vector2(1840, 24), Vector2(2160, 18), Vector2(2520, 28), Vector2(2760, 20), Vector2(3050, 6), Vector2(3490, 0), Vector2(-1, 0)]),
		"checkpoints": PackedFloat32Array([265, 415, 775, 1000, 1140, 1370, 1600, 1820, 1980, 2230, 2440, 2630, 2860, 3090, 3290, 3460, 3660]),
		"base_width": 16.4,
		"grid_width": 17.0,
		"hairpin_width": 18.4,
		"shoulder_width": 4.7,
		"hairpins": [Vector2i(6, 6), Vector2i(10, 10), Vector2i(14, 14)],
		"shoulders": [
			{"side": 1, "from": Vector3(6, 0, -18), "to": Vector3(6, 1, 17), "fade_in": 26, "fade_out": 22, "width": 2.6, "cap": true},
			{"side": -1, "from": Vector3(6, 0, -12), "to": Vector3(6, 1, 5), "fade_in": 64, "fade_out": 49, "width": 13.0},
			{"side": -1, "from": Vector3(10, 0, -18), "to": Vector3(10, 1, 20), "fade_in": 25, "fade_out": 26, "width": 2.1, "cap": true},
			{"side": 1, "from": Vector3(10, 0, -12), "to": Vector3(10, 1, 5), "fade_in": 64, "fade_out": 49, "width": 12.5},
			{"side": -1, "from": Vector3(14, 0, -12), "to": Vector3(14, 1, 5), "fade_in": 64, "fade_out": 49, "width": 13.0},
		],
		"brake_zones": [Vector3(6, 903, 943), Vector3(10, 1753, 1793), Vector3(14, 2563, 2603)],
	})


func _build_scenery(quality: int) -> void:
	preload("res://world/tracks/ochre_wind_ridge/scenery.gd").build(self, quality)
