extends RaceTrack

# A long western climb, an exposed ridge, and three descending switchbacks in the east.
const KNOTS := [
	Vector3(-230, 5, 190), Vector3(-320, 9, 115), Vector3(-370, 19, 25),
	Vector3(-370, 28, -65), Vector3(-326, 38, -139), Vector3(-262, 45, -195),
	Vector3(-281, 52, -275), Vector3(-235, 61, -328), Vector3(-146, 68, -350),
	Vector3(-70, 75, -312), Vector3(30, 81, -334), Vector3(122, 83, -344),
	Vector3(216, 80, -323), Vector3(274, 74, -261), Vector3(262, 69, -201),
	Vector3(187, 64, -176), Vector3(104, 60, -185), Vector3(71, 55, -159),
	Vector3(93, 51, -125), Vector3(181, 47, -107), Vector3(273, 42, -98),
	Vector3(307, 37, -66), Vector3(286, 34, -32), Vector3(207, 30, -22),
	Vector3(122, 27, -35), Vector3(79, 24, 2), Vector3(106, 22, 41),
	Vector3(192, 19, 55), Vector3(238, 17, 84), Vector3(220, 16, 143),
	Vector3(150, 13, 198), Vector3(59, 10, 245), Vector3(-41, 7, 265),
	Vector3(-134, 5, 245),
]
const SWITCHBACKS: Array[float] = [1354.0, 1607.0, 1854.0]
const TIGHT_BENDS: Array[float] = [448.0, 521.0, 2031.0]
const SWITCHBACK_EXTRA_HALF_WIDTH := 2.25
const Scenery = preload("res://world/tracks/moonlit_pass/moonlit_scenery.gd")


func _init() -> void:
	_bake_centerline(KNOTS, 0.92)
	flight_zones = [Vector2(15, 1280), Vector2(1915, length - 15)]
	flight_ceiling = 4.0
	flight_seconds = 6.0
	for gate in range(1, 10):
		checkpoints.append(length * float(gate) / 10.0)


func half_width_at(distance: float) -> float:
	var along := fposmod(distance, length)
	var staging := 1.0 - smoothstep(20.0, 100.0, minf(along, length - along))
	return 4.65 + 0.90 * staging + _bend_widening(along)


func shoulder_width_at(distance: float) -> float:
	var widening := _bend_widening(fposmod(distance, length))
	return 1.05 + 0.25 * widening / SWITCHBACK_EXTRA_HALF_WIDTH


func _bend_widening(along: float) -> float:
	var widening := 0.0
	for apex: float in SWITCHBACKS:
		var blend := 1.0 - smoothstep(22.0, 72.0, absf(along - apex))
		widening = maxf(widening, SWITCHBACK_EXTRA_HALF_WIDTH * blend)
	for apex: float in TIGHT_BENDS:
		widening = maxf(widening, 1.35 * (1.0 - smoothstep(19.0, 59.0, absf(along - apex))))
	return widening


func grid_position(slot: int) -> Vector2:
	var row := floori(float(slot) / 2.0)
	var side := slot % 2
	return Vector2(-7.4 - float(row) * 7.8 - float(side) * 1.5, -1.95 if side == 0 else 1.95)


func _build_visuals(quality: int) -> void:
	Scenery.new().build(self, quality, SWITCHBACKS, TIGHT_BENDS)
