extends RaceTrack

const Scenery := preload("res://world/tracks/dawn_coast/scenery.gd")
const Geography := preload("res://world/tracks/dawn_coast/geography.gd")


func _init() -> void:
	_bake_centerline(Geography.knots())
	flight_zones = [Vector2(15, length - 15)]
	flight_ceiling = 10.0
	flight_seconds = 10.0
	var gates := ceili(length / 300.0)
	for i in range(1, gates):
		checkpoints.append(length * float(i) / gates)


func half_width_at(distance: float) -> float:
	var t := fposmod(distance, length) / length
	var mountain := smoothstep(0.32, 0.42, t) * (1.0 - smoothstep(0.86, 0.96, t))
	return lerpf(6.1, 5.05, mountain)


func shoulder_width_at(_distance: float) -> float:
	return 1.15


func _build_visuals(quality: int) -> void:
	Scenery.new().build(self, quality)
