extends RaceTrack

const AirRoute := preload("res://world/tracks/cloud_isles/air_route.gd")
const Scenery := preload("res://world/tracks/cloud_isles/scenery.gd")
# The first and last knots of each detour have a straight lead-in and runout.
# In particular a pilot who lands at the far threshold need not take a bend.
const KNOTS := [
	Vector3(-1100,12,1100), Vector3(-870,12,1100), Vector3(-650,12,1100),
	Vector3(-500,12,1100), Vector3(-420,12,1100), Vector3(-350,15,1136),
	Vector3(-257,21,1284), Vector3(-160,28,1384), Vector3(-50,30,1410),
	Vector3(60,28,1384), Vector3(157,21,1284), Vector3(250,15,1136),
	Vector3(320,12,1100), Vector3(400,12,1100), Vector3(625,12,1100),
	Vector3(801,15,1060), Vector3(1000,32,980), Vector3(1210,57,990),
	Vector3(1330,73,950), Vector3(1390,82,840), Vector3(1390,82,630),
	Vector3(1390,82,470), Vector3(1390,82,380), Vector3(1460,85,280),
	Vector3(1620,100,200), Vector3(1705,108,113), Vector3(1690,102,-12),
	Vector3(1545,89,-112), Vector3(1510,86,-220), Vector3(1525,83,-308),
	Vector3(1482,82,-379), Vector3(1390,82,-422), Vector3(1390,82,-500),
	Vector3(1390,82,-705), Vector3(1326,75,-888), Vector3(1245,61,-1030),
	Vector3(1130,42,-1115), Vector3(950,23,-1150), Vector3(810,18,-1150),
	Vector3(680,18,-1150), Vector3(568,18,-1150), Vector3(424,22,-1220),
	Vector3(293,33,-1390), Vector3(155,38,-1515), Vector3(-15,37,-1520),
	Vector3(-145,29,-1450), Vector3(-295,21,-1440), Vector3(-458,25,-1435),
	Vector3(-610,22,-1320), Vector3(-695,19,-1196), Vector3(-780,18,-1150),
	Vector3(-880,18,-1150), Vector3(-1070,18,-1150), Vector3(-1205,21,-1105),
	Vector3(-1280,26,-959), Vector3(-1260,23,-735), Vector3(-1240,17,-530),
	Vector3(-1260,12,-260), Vector3(-1330,18,12), Vector3(-1380,25,260),
	Vector3(-1335,26,502), Vector3(-1355,18,766), Vector3(-1320,13,945),
	Vector3(-1258,12,1064), Vector3(-1190,12,1100),
]

func _init() -> void:
	_bake_centerline(KNOTS)
	flight_zones = [Vector2(18, length - 20)]
	flight_ceiling = 9.0
	flight_seconds = 12.0
	flight_bounds = Rect2(-3100, -3000, 6200, 6000)
	var previous := 0.0
	for segment in [Vector2i(3, 13), Vector2i(21, 32), Vector2i(39, 51)]:
		var a: Vector3 = KNOTS[segment.x]
		var b: Vector3 = KNOTS[segment.y]
		var s := project(a).x
		_subdivide(previous, s)
		checkpoints.append(s)
		var path := AirRoute.new(air_routes.size(), a, b, s, project(b).x, checkpoints.size() - 1)
		air_routes.append(path)
		previous = path.exit_s + 78.0
		checkpoints.append(previous)
	_subdivide(previous, length)

func _subdivide(a: float, b: float) -> void:
	var count := ceili((b - a) / 310.0)
	for i in range(1, count):
		checkpoints.append(lerpf(a, b, float(i) / count))

func half_width_at(_distance: float) -> float:
	return 8.0

func shoulder_width_at(_distance: float) -> float:
	return 1.25

func flight_obstructed(at: Vector3, span: float) -> bool:
	# Free flights can approach islands from any direction. Use conservative
	# relief envelopes independent of the selected mesh detail.
	for island in Scenery.LAND:
		if at.y > island[4] * 1.15:
			continue
		var planar := Vector2(at.x - island[0], at.z - island[1])
		var radius := (planar / Vector2(island[2], island[3])).length()
		if radius < 0.91 and at.y < island[4] * (1.0 - smoothstep(0.14, 0.91, radius)) * 0.87:
			return true
	var canyon = air_routes[1]
	var offset: Vector3 = at - canyon.gates[1]
	if absf(offset.z) < 62.5 and absf(offset.x) < 68.0 and offset.y < 42.0:
		return not canyon.cave_clear(at, span)
	return false

func _build_visuals(quality: int) -> void:
	Scenery.new().build(self, quality)
	preload("res://world/tracks/cloud_isles/air_art.gd").new().build(self, quality)
