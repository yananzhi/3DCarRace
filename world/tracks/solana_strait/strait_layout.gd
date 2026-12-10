extends RefCounted
## The bridge's structural station runs west to east on both carriageways.

const WEST_X := -600.0
const SPAN := 1100.0
const WEST_ANCHOR := 224.0
const EAST_ANCHOR := 876.0
const CHANNEL_Z := -62.0
const TUNNEL_HALF := 9.05
const TUNNEL_COVER_HEIGHT := 9.65
const LANE_OFFSET := 9.10
const ROAD_HALF := 7.2
const SHOULDER := 1.25
const ISLAND_HALF := 5.6
const ISLAND_SHOULDER := 0.95
const CHART_CENTER := Vector2(180, 0)
const CHART_SIZE := Vector2(3800, 2600)
const TUNNEL_ENTRY := Vector3(-1092, 8, 157)
const TUNNEL_EXIT := Vector3(-662, 7.5, 20.5)

# Keep knot spacing close to the bridge samples at the joints, then widen it gradually.
const MAINLAND_OUT := [
	Vector3(-1180, 10, 150), TUNNEL_ENTRY, Vector3(-1024, 3, 147),
	Vector3(-964, -8, 126), Vector3(-900, -19, 103), Vector3(-824, -20, 71),
	Vector3(-761, -10, 44), Vector3(-706, 0, 31), TUNNEL_EXIT,
	Vector3(-638, 11.2, 12.4),
]
const ISLAND_RIM := [
	Vector3(535, 19.5, 10.5), Vector3(556, 21.4, 15), Vector3(578, 25, 26),
	Vector3(599, 30, 45), Vector3(615, 35, 72), Vector3(629, 40, 113), Vector3(648, 46, 163),
	Vector3(677, 51, 210), Vector3(743, 62, 232), Vector3(800, 74, 260), Vector3(852, 68, 321),
	Vector3(940, 57, 346), Vector3(1020, 43, 316), Vector3(1090, 30, 300), Vector3(1172, 18, 335),
	Vector3(1256, 14, 390), Vector3(1350, 17, 378), Vector3(1410, 27, 318), Vector3(1474, 44, 300),
	Vector3(1548, 62, 269), Vector3(1585, 76, 197), Vector3(1572, 84, 127), Vector3(1618, 86, 66),
	Vector3(1652, 72, -10), Vector3(1640, 55, -96), Vector3(1570, 42, -160), Vector3(1563, 31, -238),
	Vector3(1491, 21, -295), Vector3(1395, 15, -291), Vector3(1317, 20, -334), Vector3(1245, 34, -375),
	Vector3(1150, 50, -372), Vector3(1075, 66, -322), Vector3(991, 81, -302), Vector3(895, 89, -333),
	Vector3(799, 78, -311), Vector3(749, 64, -254), Vector3(694, 54, -228), Vector3(640, 46, -202),
	Vector3(609, 37, -163), Vector3(597, 30, -121), Vector3(588, 24.3, -82),
	Vector3(575, 21.1, -51), Vector3(557, 19.6, -28), Vector3(535, 19.1, -13.8),
]
const MAINLAND_BACK := [
	Vector3(-638, 13.2, -12), Vector3(-664, 13.6, -19), Vector3(-697, 14, -31),
	Vector3(-735, 14, -47), Vector3(-776, 14, -66), Vector3(-818, 14, -82),
	Vector3(-922, 12, -101), Vector3(-1067, 11, -98), Vector3(-1194, 12, -74),
	Vector3(-1256, 14, -16), Vector3(-1273, 15, 59), Vector3(-1243, 13, 119),
]


static func _axis(s: float) -> Vector3:
	var t := clampf(s / SPAN, 0.0, 1.0)
	var arch := sin(PI * t)
	# Both anchorages and all three towers share a single horizontal bearing.
	var approach := clampf(minf(s / WEST_ANCHOR, (SPAN - s) / (SPAN - EAST_ANCHOR)), 0.0, 1.0)
	var bend := approach * approach * approach * (approach * (6.0 * approach - 15.0) + 10.0)
	return Vector3(WEST_X + s, lerpf(13, 19, t) + 60 * pow(maxf(arch, 0.0), 1.65), CHANNEL_Z * bend)


static func bridge_frame(s: float) -> Basis:
	var tangent := _axis(s + 0.25) - _axis(s - 0.25)
	return Basis.looking_at(Vector3(tangent.x, 0, tangent.z).normalized(), Vector3.UP)


static func on_bridge(s: float, across := 0.0, rise := 0.0) -> Vector3:
	return _axis(s) + bridge_frame(s).x * across + Vector3.UP * rise


static func knots() -> Array:
	var route := MAINLAND_OUT.duplicate()
	# Include a straight continuation beyond each joint to match the road spline to the deck.
	const STEPS := 64
	for i in range(-1, STEPS + 2):
		route.append(on_bridge(SPAN * i / STEPS, LANE_OFFSET))
	route.append_array(ISLAND_RIM)
	for i in range(STEPS + 1, -2, -1):
		route.append(on_bridge(SPAN * i / STEPS, -LANE_OFFSET))
	route.append_array(MAINLAND_BACK)
	return route


static func rim_weight(s: float, rim: Vector2) -> float:
	return smoothstep(rim.x + 12, rim.x + 75, s) * (1.0 - smoothstep(rim.y - 75, rim.y - 12, s))
