extends RaceTrack

const CONTROL_POINTS := [
	Vector2(0, 0), Vector2(98, 0), Vector2(182, 0), Vector2(232, -9),
	Vector2(267, -45), Vector2(271, -101), Vector2(264, -164),
	Vector2(234, -218), Vector2(180, -238), Vector2(115, -238),
	Vector2(75, -259), Vector2(49, -313), Vector2(-3, -345),
	Vector2(-72, -346), Vector2(-157, -346), Vector2(-221, -331),
	Vector2(-251, -283), Vector2(-248, -227), Vector2(-265, -185),
	Vector2(-310, -147), Vector2(-325, -103), Vector2(-306, -59),
	Vector2(-270, -19), Vector2(-215, -2), Vector2(-108, 0),
]
const Scenery = preload("res://world/tracks/harbor_city/harbor_scenery.gd")


func _init() -> void:
	_bake_centerline(CONTROL_POINTS)
	flight_zones = [Vector2(22, 556), Vector2(590, length - 125)]
	flight_ceiling = 5.0
	flight_seconds = 6.0
	for gate in range(1, 9):
		checkpoints.append(length * float(gate) / 9.0)


func half_width_at(distance: float) -> float:
	# The start avenue is wider than the service roads in the industrial district.
	var along := fposmod(distance, length)
	var dockside := smoothstep(410.0, 510.0, along) * (1.0 - smoothstep(1040.0, 1180.0, along))
	return lerpf(9.9, 8.5, dockside)


func shoulder_width_at(_distance: float) -> float:
	return 1.55


func _build_visuals(quality: int) -> void:
	Scenery.new().build(self, quality)
