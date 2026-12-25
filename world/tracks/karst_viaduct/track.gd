extends "res://world/four_lane_track.gd"

const Scenery := preload("res://world/expedition/scenery.gd")


func _init() -> void:
	_configure({
		"road_colors": {"sand": Color("#736f60")},
		"corners": [
			Vector4(1050, 0, 120.0, 23.0),
			Vector4(1240, 171, 59.0, 23.0),
			Vector4(1045, 307, 39.0, 23.0),
			Vector4(1298, 451, 59.0, 23.0),
			Vector4(1110, 655, 120.0, 23.0),
			Vector4(902, 564, 120.0, 23.0),
			Vector4(733, 713, 59.0, 23.0),
			Vector4(985, 883, 59.0, 23.0),
			Vector4(775, 1081, 88.5, 23.0),
			Vector4(617, 952, 101.0, 23.0),
			Vector4(440, 1080, 111.8, 23.0),
			Vector4(213, 904, 119.5, 23.0),
			Vector4(22, 1077, 120.0, 23.0),
			Vector4(-213, 910, 120.0, 23.0),
			Vector4(-418, 1028, 120.0, 23.0),
			Vector4(-658, 851, 59.0, 23.0),
			Vector4(-435, 656, 59.0, 23.0),
			Vector4(-669, 481, 59.0, 23.0),
			Vector4(-499, 277, 59.0, 23.0),
			Vector4(-300, 433, 103.0, 23.0),
			Vector4(-133, 293, 59.0, 23.0),
			Vector4(-360, 0, 39.0, 23.0),
		],
		"elevation": PackedVector2Array([Vector2(0, 0), Vector2(970, 0), Vector2(1574, 38), Vector2(2204, 88), Vector2(3275, 41), Vector2(4345, -16), Vector2(5479, 39), Vector2(6090, 0), Vector2(-1, 0)]),
		"checkpoints": PackedFloat32Array([185, 475, 798, 1047, 1279, 1399, 1718, 1962, 2170, 2364, 2623, 2876, 2968, 3249, 3508, 3733, 3997, 4216, 4398, 4738, 4995, 5234, 5461, 5654, 5975]),
		"base_width": 15.6,
		"grid_width": 17.2,
		"hairpin_width": 18.2,
		"shoulder_width": 3.5,
		"hairpins": [Vector2i(2, 2), Vector2i(4, 4), Vector2i(5, 5), Vector2i(7, 7), Vector2i(8, 8), Vector2i(13, 13), Vector2i(17, 17), Vector2i(18, 18), Vector2i(19, 19), Vector2i(21, 21), Vector2i(22, 22)],
	})
	nitro_gates = PackedFloat32Array([1399, 2968, 4398])


func _build_scenery(quality: int) -> void:
	Scenery.new().build(self, quality, 2, preload("res://world/tracks/karst_viaduct/horizon.jpg"))
