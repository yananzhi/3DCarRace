extends RaceTrack

const Scenery := preload("res://world/tracks/solana_strait/strait_scenery.gd")

# Metres above mean sea level. The southern island carries the start and the return.
const KNOTS := [
	Vector3(-372, 11, 320), Vector3(-374, 9, 245), Vector3(-376, 4, 193),
	Vector3(-377, -7, 120), Vector3(-371, -19, 34), Vector3(-345, -21, -51),
	Vector3(-297, -15, -123), Vector3(-246, -4, -174), Vector3(-199, 8, -222),
	Vector3(-139, 20, -281), Vector3(-54, 34, -321), Vector3(43, 49, -323),
	Vector3(145, 60, -291), Vector3(244, 68, -225), Vector3(313, 73, -137),
	Vector3(348, 74, -38), Vector3(352, 70, 53), Vector3(319, 60, 156),
	Vector3(259, 47, 223), Vector3(192, 33, 254), Vector3(116, 22, 268),
	Vector3(68, 17, 306), Vector3(52, 15, 368), Vector3(8, 14, 414),
	Vector3(-49, 12, 423), Vector3(-107, 10, 396), Vector3(-165, 9, 372),
	Vector3(-223, 9, 383), Vector3(-299, 10, 410), Vector3(-350, 12, 391),
]
const PORTALS := Vector2(112.0, 599.0)
const BRIDGE := Vector2(635.0, 1790.0)
const ROAD_HALF := 7.2
const SHOULDER := 1.25


func _init() -> void:
	_bake_centerline(KNOTS)
	checkpoints = PackedFloat32Array([95, 340, 603, 853, 1134, 1413, 1660, 1885, 2100, 2300])


func half_width_at(_distance: float) -> float:
	return ROAD_HALF


func shoulder_width_at(_distance: float) -> float:
	return SHOULDER


func _build_visuals(quality: int) -> void:
	Scenery.new().build(self, quality, PORTALS, BRIDGE)
