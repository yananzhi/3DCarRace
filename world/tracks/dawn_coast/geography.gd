extends RefCounted
## The road follows the back of a long beach, turns round the eastern spur,
## then traverses the folds of a second ridge on the way home.

const INLAND := [
	Vector2(1430, -268), Vector2(1510, -186), Vector2(1532, -82),
	Vector2(1493, 34), Vector2(1525, 126), Vector2(1645, 208),
	Vector2(1685, 290), Vector2(1636, 354), Vector2(1490, 398),
	Vector2(1370, 485), Vector2(1338, 584), Vector2(1385, 664),
	Vector2(1361, 726), Vector2(1255, 760), Vector2(1115, 728),
	Vector2(970, 763), Vector2(814, 842), Vector2(691, 820),
	Vector2(610, 706), Vector2(522, 650), Vector2(398, 692),
	Vector2(301, 780), Vector2(165, 792), Vector2(36, 732),
	Vector2(-80, 750), Vector2(-176, 828), Vector2(-293, 854),
	Vector2(-441, 812), Vector2(-506, 727), Vector2(-493, 618),
	Vector2(-533, 553), Vector2(-641, 540), Vector2(-762, 577),
	Vector2(-929, 540), Vector2(-1043, 467), Vector2(-1164, 468),
	Vector2(-1260, 415), Vector2(-1277, 308), Vector2(-1351, 254),
	Vector2(-1452, 224), Vector2(-1504, 153), Vector2(-1486, 65),
	Vector2(-1535, -46), Vector2(-1640, -132), Vector2(-1696, -227),
	Vector2(-1687, -328), Vector2(-1612, -400),
]


static func beach_road_z(x: float) -> float:
	return -465.0 - 65.0 * sin(x * 0.0027 + 0.3) + 40.0 * sin(x * 0.0067 - 1.2) + 13.0 * cos(x * 0.012)


static func shore_z(x: float) -> float:
	return beach_road_z(x) - 66.0 - 12.0 * sin(x * 0.007 - 0.4) - 6.0 * cos(x * 0.018)


static func natural_height(x: float, z: float) -> float:
	var inland := z - shore_z(x)
	if inland < 0.0:
		return maxf(-28.0, inland * 0.12)
	var sand := inland * 0.095 + 1.45 * smoothstep(22.0, 58.0, inland)
	var dune := sin(x * 0.026 + z * 0.072) * 0.65 + sin(x * 0.058 - z * 0.11) * 0.26
	sand += dune * smoothstep(6.0, 30.0, inland)
	var field := 12.0 + 3.8 * sin(x * 0.009 + z * 0.014) + 2.2 * cos(z * 0.027 - x * 0.005)
	var base := lerpf(sand, field, smoothstep(73.0, 155.0, inland))
	var foothills := smoothstep(100.0, 665.0, inland)
	# The coastal ends of the range taper into low headlands. Leave the tallest
	# spurs inland so the climbing road follows a hillside rather than a slot.
	var headland := maxf(smoothstep(1120.0, 1590.0, x), smoothstep(1120.0, 1580.0, -x))
	foothills *= 1.0 - 0.62 * headland * (1.0 - smoothstep(310.0, 740.0, z))
	var spur_axis := 250.0 + 168.0 * sin(x * 0.0033) + 64.0 * sin(x * 0.0081)
	var spur := (z - spur_axis) / 260.0
	var divide := (z - 930.0 - 139.0 * sin(x * 0.004 + 0.5)) / 338.0
	var knolls := 18.0 * sin(x * 0.0053 - z * 0.0033) + 11.0 * cos(x * 0.008 + z * 0.011)
	var folds := 8.0 * sin(x * 0.018 + z * 0.013 + 1.2 * sin(z * 0.03))
	return base + foothills * (45.0 + knolls + folds +
		(94.0 + 22.0 * cos(x * 0.012)) * exp(-spur * spur) +
		(95.0 + 54.0 * sin(x * 0.0045)) * exp(-divide * divide) +
		(130.0 + 59.0 * cos(x * 0.004)) * smoothstep(1100.0, 1700.0, z))


static func knots() -> Array:
	var plan: Array[Vector2] = []
	for x in range(-1360, 1291, 100):
		plan.append(Vector2(x, beach_road_z(x)))
	plan.append(Vector2(1343, -318))
	plan.append_array(INLAND)
	plan.append(Vector2(-1495, beach_road_z(-1495)))
	var levels := PackedFloat32Array()
	for p in plan:
		levels.append(natural_height(p.x, p.y) + 0.75)
	# Grade the alignment through the coastal spurs. Limit knot grades before
	# splining so the crest and both approaches remain driveable at race speed.
	for sweep in 3:
		for i in plan.size():
			var j := (i + 1) % plan.size()
			var rise := 0.082 * plan[i].distance_to(plan[j])
			levels[j] = minf(levels[j], levels[i] + rise)
		for i in range(plan.size() - 1, -1, -1):
			var j := posmod(i - 1, plan.size())
			var rise := 0.082 * plan[i].distance_to(plan[j])
			levels[j] = minf(levels[j], levels[i] + rise)
	var route := []
	for i in plan.size():
		var y := 0.16 * (levels[posmod(i - 1, plan.size())] + levels[(i + 1) % plan.size()]) + 0.68 * levels[i]
		route.append(Vector3(plan[i].x, y, plan[i].y))
	return route
