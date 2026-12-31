extends RefCounted

## Pairs of offsets (outward from the shoulder, above the road) on a pressed steel W-beam.
const PROFILE: Array[Vector2] = [
	Vector2(0.152, 0.508), Vector2(0.132, 0.49), Vector2(0.052, 0.553),
	Vector2(0.045, 0.585), Vector2(0.119, 0.65), Vector2(0.045, 0.715),
	Vector2(0.052, 0.747), Vector2(0.132, 0.81), Vector2(0.152, 0.792)]
const ZINC := Color("#a8a7a2")
const WEB := Color("#6c6967")
const POLES := [-225.0, -186.0, -142.0, -104.0, -64.0, -9.0, 33.0, 72.0, 114.0, 154.0]
const WOOD := Color("#745445")
const CABLE := Color("#302d37")


static func rail_batch(station: float) -> String:
	if station < 400.0:
		return "GuardRailsArch"
	if station < 700.0:
		return "GuardRails"
	if station < 1000.0:
		return "GuardRailsPass"
	if station < 1200.0:
		return "GuardRailsLake"
	return "GuardRailsReturn"


static func beam(s: RefCounted, rails: SurfaceTool, start: float, end: float,
		edge0: float, edge1: float, side: float) -> void:
	var a: Vector3 = s._at(start, edge0 * side)
	var b: Vector3 = s._at(end, edge1 * side)
	var f0: Basis = s._road_basis(start)
	var f1: Basis = s._road_basis(end)
	var out0 := f0.z * side
	var out1 := f1.z * side
	var step := end - start
	var index := roundi(start / step)
	var first: bool = not s._has_guardrail(start - step * 0.5, side)
	var last: bool = not s._has_guardrail(end + step * 0.5, side)
	# The second UV coordinate counts panel lengths. Both verges share the same
	# stationing as the supports, including through the lane-width transition.
	var p := a + out0 * PROFILE[0].x + Vector3.UP * PROFILE[0].y
	var q := b + out1 * PROFILE[0].x + Vector3.UP * PROFILE[0].y
	for i in range(1, PROFILE.size()):
		var fold: Vector2 = PROFILE[i]
		var u := a + out0 * fold.x + Vector3.UP * fold.y
		var v := b + out1 * fold.x + Vector3.UP * fold.y
		s._quad(rails, p, q, u, v, ZINC,
			Vector2(2.0 + PROFILE[i - 1].y, index * 0.25), Vector2(2.0 + fold.y, (index + 1) * 0.25))
		p = u
		q = v
	if index % 2 == 0 or first:
		_support(s, rails, a, f0, side, not first and index % 4 == 0)
	if first:
		_terminal(s, rails, a, f0, side, -1.0)
	if last:
		_support(s, rails, b, f1, side, false)
		_terminal(s, rails, b, f1, side, 1.0)


static func _support(s: RefCounted, surface: SurfaceTool, edge: Vector3, frame: Basis,
		side: float, marker: bool) -> void:
	var out := frame.z * side
	var foot := edge + out * 0.30 - Vector3.UP * 0.24
	var rise := Vector3.UP * 1.055
	var web := out * 0.074
	var flange := frame.x * 0.053
	# Rolled I-post and the spacer block behind the pressed sheet.
	s._quad(surface, foot - web, foot + web, foot - web + rise, foot + web + rise, WEB)
	for lip: Vector3 in [foot - web, foot + web]:
		s._quad(surface, lip - flange, lip + flange, lip - flange + rise, lip + flange + rise, ZINC)
	s._box(surface, edge + out * 0.175 + Vector3.UP * 0.65, Vector3(0.14, 0.20, 0.114), WEB, frame)
	if marker:
		var plate := foot + Vector3.UP * 1.115
		s._box(surface, plate, Vector3(0.048, 0.17, 0.115), WEB, frame)
		_reflector(s, plate - frame.x * 0.027, frame, side)


static func _terminal(s: RefCounted, surface: SurfaceTool, edge: Vector3, frame: Basis,
		side: float, facing: float) -> void:
	var center := edge + frame.z * side * 0.245 + Vector3.UP * 0.644
	s._box(surface, center, Vector3(0.21, 0.44, 0.395), ZINC, frame)
	var face := center + frame.x * facing * 0.113
	s._box(surface, face, Vector3(0.018, 0.40, 0.35), CABLE, frame)
	for row in 3:
		var low := face + frame.x * facing * 0.012 + Vector3.UP * (-0.184 + row * 0.115)
		var across := frame.z * side * 0.16
		var high := low + Vector3.UP * 0.082
		s._quad(surface, low - across, high + across, low - across + Vector3.UP * 0.062,
			high + across + Vector3.UP * 0.062, Color("#e8ac42"))


static func _reflector(s: RefCounted, face: Vector3, frame: Basis, side: float) -> void:
	var across := frame.z * 0.042
	var up := Vector3.UP * 0.046
	s._quad(s._batch("LightsAndReflectors"), face - across - up, face + across - up,
		face - across + up, face + across + up, Color("#f49a5b") if side > 0 else Color("#ffe0a5"))


static func build(s: RefCounted, detailed: bool) -> void:
	var track: RaceTrack = s._track
	var posts: SurfaceTool = s._batch("RoadsidePosts")
	for station in range(24, int(track.length) - 31, 24):
		if s._is_town(station):
			continue
		var edge := track.half_width_at(station) + track.shoulder_width_at(station)
		for side: float in [-1.0, 1.0]:
			if not s._has_guardrail(station, side):
				var frame: Basis = s._road_basis(station)
				var base: Vector3 = s._at(station, (edge + 0.20) * side)
				s._box(posts, base + Vector3.UP * 0.36, Vector3(0.10, 1.22, 0.12), Color("#c3b7a1"), frame)
				s._box(posts, base + Vector3.UP * 0.84, Vector3(0.11, 0.18, 0.13), CABLE, frame)
				_reflector(s, base + Vector3.UP * 0.84 - frame.x * 0.059, frame, side)

	# Set the distribution line behind the lamps on the left, clear of the forecourt.
	var previous := PackedVector3Array()
	for i in POLES.size():
		var station: float = POLES[i]
		var edge := track.half_width_at(station) + track.shoulder_width_at(station)
		var base: Vector3 = s._at(station, -edge - 3.10)
		var frame: Basis = s._road_basis(station)
		s._stem(posts, base - Vector3.UP * 0.34, base + Vector3.UP * 10.6, 0.165, 0.105, WOOD, 7)
		s._box(posts, base + Vector3.UP * 9.85, Vector3(0.16, 0.18, 2.94), WOOD, frame)
		if i % 3 == 2:
			var tank := base + frame * Vector3(0, 7.85, 0.46)
			s._box(posts, tank + Vector3.UP * 0.07, Vector3(0.32, 0.14, 0.86), CABLE, frame)
			s._stem(posts, tank + Vector3.UP * 0.14, tank + Vector3.UP * 1.05, 0.33, 0.33, Color("#918f84"), 9)
			s._stem(posts, tank + Vector3.UP * 1.05, tank + Vector3.UP * 1.12, 0.36, 0.36, CABLE, 9)
		var anchors := PackedVector3Array()
		for slot in 3:
			var pin := base + frame * Vector3(0.0, 10.8 if slot == 1 else 10.15, (slot - 1) * 1.28)
			s._box(posts, pin - Vector3.UP * 0.10, Vector3(0.13, 0.27, 0.13), Color("#586362"), frame)
			if i > 0:
				_wire(s, posts, previous[slot], pin, 10 if detailed else 6)
			anchors.append(pin)
		previous = anchors


static func _wire(s: RefCounted, surface: SurfaceTool, a: Vector3, b: Vector3, steps: int) -> void:
	# The span is nearly horizontal. A diagonal strip stays legible both below and beside it.
	var span := b - a
	var sag := span.length_squared() * 0.00052
	var half := (Vector3.UP + span.cross(Vector3.UP).normalized()) * 0.021
	var p := a
	for i in range(1, steps + 1):
		var t := float(i) / float(steps)
		var q := a.lerp(b, t) - Vector3.UP * (4.0 * sag * t * (1.0 - t))
		s._quad(surface, p - half, q - half, p + half, q + half, CABLE)
		p = q
