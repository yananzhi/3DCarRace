extends RaceTrack

const CONTROL_POINTS := [
	Vector2(0, 0), Vector2(118, 0), Vector2(205, -14), Vector2(272, -63),
	Vector2(305, -140), Vector2(315, -226), Vector2(286, -286), Vector2(254, -288),
	Vector2(232, -258), Vector2(231, -204), Vector2(207, -174), Vector2(158, -161),
	Vector2(115, -176), Vector2(75, -222), Vector2(23, -247), Vector2(-34, -227),
	Vector2(-82, -176), Vector2(-145, -160), Vector2(-213, -174), Vector2(-269, -143),
	Vector2(-286, -87), Vector2(-260, -29), Vector2(-203, -6), Vector2(-119, 0),
]
const MAP_SCALE := 1.1
const Scenery = preload("res://world/tracks/twilight_ridge/twilight_scenery.gd")
const Sunset = preload("res://world/tracks/twilight_ridge/twilight_sunset.gd")


func _init() -> void:
	_bake_centerline(CONTROL_POINTS, MAP_SCALE)
	flight_zones = [Vector2(18.0, length - 24.0)]
	flight_ceiling = 5.0
	flight_seconds = 5.0
	checkpoints = PackedFloat32Array([152.0, 368.0, 582.0, 795.0, 994.0, 1227.0, 1452.0, 1638.0])


func canyon_taper_at(distance: float) -> float:
	var distance_in_lap := fposmod(distance, length)
	return smoothstep(399.0, 481.0, distance_in_lap) * (1.0 - smoothstep(638.0, 714.0, distance_in_lap))


func half_width_at(distance: float) -> float:
	return lerpf(9.5, 7.7, canyon_taper_at(distance))


func shoulder_width_at(distance: float) -> float:
	var distance_in_lap := fposmod(distance, length)
	var open_country := smoothstep(82.0, 181.0, distance_in_lap) \
		* (1.0 - smoothstep(1440.0, 1559.0, distance_in_lap))
	return lerpf(4.0, 4.7, open_country)


func _build_visuals(quality: int) -> void:
	Sunset.build(self, quality)
	Scenery.new().build(self, quality)
