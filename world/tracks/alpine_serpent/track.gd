extends "res://world/four_lane_track.gd"

const Scenery := preload("res://world/expedition/scenery.gd")


func _init() -> void:
	_configure({
		"road_colors": {"sand": Color("#777365")},
		"corners": [
			Vector4(188, 0, 105.0, 18.0),
			Vector4(359, 119, 105.0, 18.0),
			Vector4(582, 30, 105.0, 18.0),
			Vector4(811, 185, 34.0, 18.0),
			Vector4(621, 317, 105.0, 18.0),
			Vector4(318, 230, 105.0, 18.0),
			Vector4(128, 357, 34.0, 18.0),
			Vector4(335, 455, 105.0, 18.0),
			Vector4(636, 404, 105.0, 18.0),
			Vector4(833, 570, 59.0, 18.0),
			Vector4(628, 715, 105.0, 18.0),
			Vector4(278, 605, 105.0, 18.0),
			Vector4(83, 732, 34.0, 18.0),
			Vector4(273, 882, 105.0, 18.0),
			Vector4(560, 818, 105.0, 18.0),
			Vector4(732, 1020, 59.0, 18.0),
			Vector4(496, 1162, 105.0, 18.0),
			Vector4(204, 1050, 105.0, 18.0),
			Vector4(-47, 1154, 105.0, 18.0),
			Vector4(-272, 984, 59.0, 18.0),
			Vector4(-114, 833, 59.0, 18.0),
			Vector4(-370, 653, 34.0, 18.0),
			Vector4(-180, 513, 59.0, 18.0),
			Vector4(-385, 349, 34.0, 18.0),
			Vector4(-158, 238, 59.0, 18.0),
			Vector4(-316, 0, 34.0, 18.0),
		],
		"elevation": PackedVector2Array([Vector2(0, 0), Vector2(100, 0), Vector2(855, 69), Vector2(1841, 153), Vector2(2828, 234), Vector2(3552, 248), Vector2(4538, 154), Vector2(5525, 52), Vector2(6400, 0), Vector2(-1, 0)]),
		"checkpoints": PackedFloat32Array([186, 389, 538, 875, 1085, 1394, 1595, 1798, 2099, 2331, 2476, 2915, 3129, 3352, 3636, 3876, 4129, 4436, 4701, 4876, 5138, 5416, 5613, 5833, 6048, 6289]),
		"base_width": 14.4,
		"grid_width": 17.2,
		"hairpin_width": 17.2,
		"shoulder_width": 3.2,
		"hairpins": [Vector2i(4, 4), Vector2i(5, 5), Vector2i(7, 7), Vector2i(8, 8), Vector2i(10, 10), Vector2i(13, 13), Vector2i(16, 16), Vector2i(17, 17), Vector2i(21, 21), Vector2i(22, 22), Vector2i(23, 23), Vector2i(24, 24), Vector2i(25, 25), Vector2i(26, 26)],
	})
	nitro_gates = PackedFloat32Array([538, 2476, 4876])


func _build_scenery(quality: int) -> void:
	Scenery.new().build(self, quality, 1, preload("res://world/tracks/alpine_serpent/horizon.jpg"))
