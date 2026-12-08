extends RefCounted

const ASPHALT_SHADER = preload("res://world/tracks/twilight_ridge/twilight_asphalt.gdshader")
const SANDSTONE_SHADER = preload("res://world/tracks/twilight_ridge/twilight_sandstone.gdshader")

const WHITE := Color("#eee4cd")
const RED := Color("#c63b38")
const YELLOW := Color("#eeba66")
const CREAM := Color("#ab9587")
const TOWN_DIRT := Color("#846763")
const ROAD_DUST := Color("#a47758")
const CONCRETE := Color("#6e6970")
const NIGHT := Color("#252333")
const RAIL := Color("#8b828b")
const CANOPY := Color("#53634d")
const SMOKY_GLASS := Color("#44495d")

var _track: Node3D
var _batches: Dictionary = {}
var _random := RandomNumberGenerator.new()


func build(track: Node3D) -> void:
	_track = track
	_random.seed = 7051877
	_build_terrain()
	_build_road()
	_build_safety_furniture()
	_build_race_furniture()
	_build_town()
	_build_desert()
	_build_backdrop()
	_flush_batches()


func _build_road() -> void:
	var asphalt := _batch("Asphalt")
	var dust := _batch("RoadShoulders")
	var paint := _batch("RoadPaint")
	var curbs := _batch("BendCurbs")
	var inner_rail := _batch("GuardRails")
	var count: int = _track.points.size()
	var step: float = _track.length / float(count)
	for index in count:
		var s0 := float(index) * step
		var s1 := float(index + 1) * step
		var mid := (s0 + s1) * 0.5
		var w0: float = _track.half_width_at(s0)
		var w1: float = _track.half_width_at(s1)
		var uv0 := Vector2(0.0, s0)
		var uv1 := Vector2(1.0, s1)
		_ribbon(asphalt, s0, s1, Vector2(-w0, w0), Vector2(-w1, w1), 0.0, Color.WHITE, uv0, uv1)
		var shoulder0: float = _track.shoulder_width_at(s0)
		var shoulder1: float = _track.shoulder_width_at(s1)
		for side in [-1.0, 1.0]:
			var shoulder_color := TOWN_DIRT.lerp(ROAD_DUST, _desert_weight(mid))
			_ribbon(dust, s0, s1, Vector2(w0 - 0.05, w0 + shoulder0) * side,
				Vector2(w1 - 0.05, w1 + shoulder1) * side, -0.028, shoulder_color)
			_ribbon(paint, s0, s1, Vector2(w0 - 0.27, w0 - 0.11) * side,
				Vector2(w1 - 0.27, w1 - 0.11) * side, 0.018, WHITE)
			if _has_curb(mid, side):
				var curb_color := RED if floori(mid / 2.6) % 2 == 0 else WHITE
				_ribbon(curbs, s0, s1, Vector2(w0 + 0.02, w0 + 0.90) * side,
					Vector2(w1 + 0.02, w1 + 0.90) * side, 0.025, curb_color)
				_ribbon(curbs, s0, s1, Vector2(w0 + 0.90, w0 + 1.10) * side,
					Vector2(w1 + 0.90, w1 + 1.10) * side, -0.008, curb_color.darkened(0.26))
			if _has_guardrail(mid, side):
				var base: Vector2 = Vector2(w0 + shoulder0, w0 + shoulder0 + 0.16) * side
				var next: Vector2 = Vector2(w1 + shoulder1, w1 + shoulder1 + 0.16) * side
				_ribbon(inner_rail, s0, s1, base, next, 0.79, RAIL.lightened(0.13))
				_ribbon(inner_rail, s0, s1, base, next, 0.53, RAIL.darkened(0.23))
				for lip in [0, 1]:
					_quad(inner_rail,
						_at(s0, base[lip], 0.79), _at(s1, next[lip], 0.79),
						_at(s0, base[lip], 0.53), _at(s1, next[lip], 0.53), RAIL)

	# Three dividers continue through the canyon, while the rightmost one merges.
	var distance := 12.0
	while distance < _track.length - 27.0:
		var finish := distance + 4.8
		var start_taper: float = _track.canyon_taper_at(distance)
		var end_taper: float = _track.canyon_taper_at(finish)
		var start_width: float = _track.half_width_at(distance)
		var end_width: float = _track.half_width_at(finish)
		for lane in range(1, 5):
			if lane == 4 and maxf(start_taper, end_taper) > 0.89:
				continue
			var five_lanes := -1.0 + float(lane) * 0.4
			var four_lanes := -1.0 + float(lane) * 0.5
			var start_x := start_width * lerpf(five_lanes, four_lanes, start_taper)
			var end_x := end_width * lerpf(five_lanes, four_lanes, end_taper)
			_ribbon(paint, distance, finish, Vector2(start_x - 0.07, start_x + 0.07),
				Vector2(end_x - 0.07, end_x + 0.07), 0.017, WHITE.darkened(0.08))
		distance += 12.0

	# Use the same staggered grid positions as the cars.
	for index in 6:
		var start_slot: Vector2 = _track.grid_position(index)
		for side in [-1.0, 1.0]:
			var edge: float = start_slot.y + side * 1.26
			_ribbon(paint, start_slot.x - 2.8, start_slot.x + 1.8,
				Vector2(edge - 0.055, edge + 0.055), Vector2(edge - 0.055, edge + 0.055), 0.018, WHITE)
			_ribbon(paint, start_slot.x + 1.66, start_slot.x + 1.80,
				Vector2(edge, edge - side * 0.62), Vector2(edge, edge - side * 0.62), 0.019, WHITE)
	var grid_half_width: float = _track.half_width_at(0.0) - 0.2
	var tile_width := grid_half_width * 2.0 / 28.0
	for row in 2:
		var start := float(row) * 0.44 - 0.44
		for tile in 28:
			var color := WHITE if (tile + row) % 2 == 0 else NIGHT
			var edge := -grid_half_width + float(tile) * tile_width
			var offsets := Vector2(edge, edge + tile_width)
			_ribbon(paint, start, start + 0.44, offsets, offsets, 0.021, color)


func _build_terrain() -> void:
	var terrain := _batch("DesertFloor")
	var rows: Array[PackedVector3Array] = []
	var colors: Array[PackedColorArray] = []
	for iz in range(39):
		var row := PackedVector3Array()
		var row_colors := PackedColorArray()
		for ix in range(52):
			var x := -465.0 + ix * 18.0
			var z := -542.0 + iz * 18.0
			var point := Vector3(x, 0.0, z)
			var distance_sq := INF
			for index in range(0, _track.points.size(), 8):
				distance_sq = minf(distance_sq, point.distance_squared_to(_track.points[index]))
			var distance := sqrt(distance_sq)
			var relief := smoothstep(28.0, 74.0, distance)
			var town: float = smoothstep(-125.0, -11.0, z)
			town = maxf(town, (1.0 - smoothstep(-254.0, -156.0, x)) * smoothstep(-180.0, -65.0, z))
			var dunes := 3.5 + cos(x / 42.0 + z / 36.0) * 3.0 + sin(z / 18.0 - x / 30.0) * 2.0
			var hills := 17.0 * smoothstep(225.0, 455.0, x) 				+ 18.0 * (1.0 - smoothstep(-460.0, -330.0, z))
			point.y = -0.28 + relief * (dunes + hills) * (1.0 - town * 0.85)
			row.append(point)
			var color := Color("#a17162").lerp(Color("#765862"), town * 0.9)
			var tone := 0.91 + 0.08 * sin(x / 51.0 + z / 25.0) + _random.randf_range(-0.035, 0.035)
			row_colors.append(Color(color.r * tone, color.g * tone, color.b * tone))
		rows.append(row)
		colors.append(row_colors)
	for iz in range(rows.size() - 1):
		for ix in range(rows[iz].size() - 1):
			var a := rows[iz][ix]
			var b := rows[iz][ix + 1]
			var c := rows[iz + 1][ix]
			var d := rows[iz + 1][ix + 1]
			_tri_colored(terrain, a, b, c, colors[iz][ix], colors[iz][ix + 1], colors[iz + 1][ix])
			_tri_colored(terrain, c, b, d, colors[iz + 1][ix], colors[iz][ix + 1], colors[iz + 1][ix + 1])
	# An apron carries the flat ground at road level under the shoulders and keeps terrain edges below them.
	var apron := _batch("GradedRoadbed")
	var count: int = _track.points.size()
	var step: float = _track.length / float(count)
	for index in count:
		var s0 := float(index) * step
		var s1 := float(index + 1) * step
		for side in [-1.0, 1.0]:
			var w0: float = _track.half_width_at(s0)
			var w1: float = _track.half_width_at(s1)
			var inner: Vector2 = Vector2(w0 + 1.0, w0 + _track.shoulder_width_at(s0)) * side
			var outer: Vector2 = Vector2(w1 + 1.0, w1 + _track.shoulder_width_at(s1)) * side
			var color := Color("#7c6162").lerp(Color("#976c5d"), _desert_weight(s0))
			_ribbon(apron, s0, s1, inner, outer, -0.105, color)
			_quad(apron, _at(s0, inner.y, -0.105), _at(s1, outer.y, -0.105),
				_at(s0, (w0 + 12.0) * side, -0.32), _at(s1, (w1 + 12.0) * side, -0.32), color)


func _has_curb(distance: float, side: float) -> bool:
	if distance < 138.0 or distance > 1669.0:
		return false
	var before: Vector3 = _track.forward_at(distance - 6.0)
	var after: Vector3 = _track.forward_at(distance + 6.0)
	return before.cross(after).y * side < -0.115


func _has_guardrail(distance: float, side: float) -> bool:
	if side < 0.0:
		return (distance >= 410.0 and distance <= 674.0) 			or (distance >= 869.0 and distance <= 970.0) or (distance >= 1330.0 and distance <= 1491.0)
	return (distance >= 228.0 and distance <= 370.0) 		or (distance >= 490.0 and distance <= 630.0) 		or (distance >= 726.0 and distance <= 836.0) or (distance >= 1079.0 and distance <= 1169.0)


func _is_town(distance: float) -> bool:
	return distance < 137.0 or distance > 1494.0


func _desert_weight(distance: float) -> float:
	return smoothstep(76.0, 177.0, distance) * (1.0 - smoothstep(1440.0, 1559.0, distance))


func _at(distance: float, lateral: float, height: float = 0.0) -> Vector3:
	var center: Vector3 = _track.position_at(distance)
	var forward: Vector3 = _track.forward_at(distance)
	return center + forward.cross(Vector3.UP) * lateral + Vector3.UP * height


func _road_basis(distance: float) -> Basis:
	var forward: Vector3 = _track.forward_at(distance)
	return Basis(forward, Vector3.UP, forward.cross(Vector3.UP))


func _ribbon(surface: SurfaceTool, from: float, to: float, from_offsets: Vector2,
		to_offsets: Vector2, height: float, color: Color,
		uv0: Vector2 = Vector2.ZERO, uv1: Vector2 = Vector2.ONE) -> void:
	_quad(surface, _at(from, minf(from_offsets.x, from_offsets.y), height),
		_at(to, minf(to_offsets.x, to_offsets.y), height),
		_at(from, maxf(from_offsets.x, from_offsets.y), height),
		_at(to, maxf(to_offsets.x, to_offsets.y), height), color, uv0, uv1)


func _batch(batch_name: String) -> SurfaceTool:
	if _batches.has(batch_name):
		return _batches[batch_name]
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	_batches[batch_name] = surface
	return surface


func _quad(surface: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3,
		color: Color, uv0: Vector2 = Vector2.ZERO, uv1: Vector2 = Vector2.ONE) -> void:
	var normal := (c - a).cross(b - a).normalized()
	_vertex(surface, a, normal, color, uv0)
	_vertex(surface, b, normal, color, Vector2(uv0.x, uv1.y))
	_vertex(surface, c, normal, color, Vector2(uv1.x, uv0.y))
	_vertex(surface, c, normal, color, Vector2(uv1.x, uv0.y))
	_vertex(surface, b, normal, color, Vector2(uv0.x, uv1.y))
	_vertex(surface, d, normal, color, uv1)


func _tri_colored(surface: SurfaceTool, a: Vector3, b: Vector3, c: Vector3,
		ca: Color, cb: Color, cc: Color) -> void:
	var normal := (c - a).cross(b - a).normalized()
	_vertex(surface, a, normal, ca)
	_vertex(surface, b, normal, cb)
	_vertex(surface, c, normal, cc)


func _vertex(surface: SurfaceTool, point: Vector3, normal: Vector3, color: Color,
		uv: Vector2 = Vector2.ZERO) -> void:
	surface.set_normal(normal)
	surface.set_color(color)
	surface.set_uv(uv)
	surface.add_vertex(point)


func _box(surface: SurfaceTool, center: Vector3, size: Vector3, color: Color,
		frame: Basis = Basis.IDENTITY) -> void:
	var e := size * 0.5
	var a := center + frame * Vector3(-e.x, -e.y, -e.z)
	var b := center + frame * Vector3(e.x, -e.y, -e.z)
	var c := center + frame * Vector3(-e.x, e.y, -e.z)
	var d := center + frame * Vector3(e.x, e.y, -e.z)
	var e0 := center + frame * Vector3(-e.x, -e.y, e.z)
	var f := center + frame * Vector3(e.x, -e.y, e.z)
	var g := center + frame * Vector3(-e.x, e.y, e.z)
	var h := center + frame * Vector3(e.x, e.y, e.z)
	_quad(surface, a, b, c, d, color)
	_quad(surface, f, e0, h, g, color.darkened(0.04))
	_quad(surface, e0, a, g, c, color.darkened(0.07))
	_quad(surface, b, f, d, h, color.darkened(0.03))
	_quad(surface, c, d, g, h, color.lightened(0.07))
	_quad(surface, e0, f, a, b, color.darkened(0.11))


func _flush_batches() -> void:
	var stone := StandardMaterial3D.new()
	stone.vertex_color_use_as_albedo = true
	stone.roughness = 0.89
	stone.cull_mode = BaseMaterial3D.CULL_DISABLED
	var glow := StandardMaterial3D.new()
	glow.vertex_color_use_as_albedo = true
	glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	glow.cull_mode = BaseMaterial3D.CULL_DISABLED
	var metal := stone.duplicate() as StandardMaterial3D
	metal.roughness = 0.55
	metal.metallic = 0.28
	var tar := ShaderMaterial.new()
	tar.shader = ASPHALT_SHADER
	var soil := ShaderMaterial.new()
	soil.shader = preload("res://world/tracks/twilight_ridge/twilight_dirt.gdshader")
	var sandstone := ShaderMaterial.new()
	sandstone.shader = SANDSTONE_SHADER
	for batch_name in _batches:
		var surface: SurfaceTool = _batches[batch_name]
		surface.index()
		var instance := MeshInstance3D.new()
		instance.name = batch_name
		instance.mesh = surface.commit()
		# Reserve shadow passes for the structures that cast a readable shadow from the car.
		var casts_shadow: bool = batch_name in ["GuardRails", "RoadsidePosts", "TownStructures",
			"TownPalms", "CanyonCliffs"]
		if not casts_shadow:
			instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if batch_name == "Asphalt":
			instance.material_override = tar
		elif batch_name in ["RoadShoulders", "DesertFloor", "GradedRoadbed"]:
			instance.material_override = soil
		elif batch_name in ["LightsAndReflectors", "DistantRidges"]:
			instance.material_override = glow
		elif batch_name == "GuardRails":
			instance.material_override = metal
		elif batch_name in ["CanyonCliffs", "RoadsideRocks", "SandstoneArch"]:
			instance.material_override = sandstone
		else:
			instance.material_override = stone
		_track.add_child(instance)
	_batches.clear()


func _build_safety_furniture() -> void:
	var rails := _batch("GuardRails")
	var posts := _batch("RoadsidePosts")
	var lamps := _batch("LightsAndReflectors")
	var distance := 18.0
	while distance < _track.length - 31.0:
		var width: float = _track.half_width_at(distance)
		var frame := _road_basis(distance)
		for side in [-1.0, 1.0]:
			var lateral: float = (width + _track.shoulder_width_at(distance) + 0.07) * side
			if _has_guardrail(distance, side):
				_box(rails, _at(distance, lateral + 0.1 * side, 0.30), Vector3(0.14, 0.79, 0.16),
					RAIL.darkened(0.19), frame)
			elif floori(distance / 6.0) % 4 == 0 and not _is_town(distance):
				_box(posts, _at(distance, lateral + 0.11 * side, 0.40), Vector3(0.15, 0.86, 0.15),
					CREAM, frame)
			if _has_guardrail(distance, side) or floori(distance / 6.0) % 4 == 0 and not _is_town(distance):
				_box(lamps, _at(distance - 0.08, lateral, 0.69), Vector3(0.025, 0.10, 0.12),
					Color("#f49a5b") if side > 0.0 else Color("#ffe0a5"), frame)
		distance += 6.0

	for distance_to_sign in [276.0, 293.0, 523.0, 539.0, 556.0, 573.0, 583.0, 747.0,
			766.0, 928.0, 950.0, 968.0, 1088.0, 1111.0, 1355.0, 1374.0, 1401.0]:
		var before: Vector3 = _track.forward_at(distance_to_sign)
		var ahead: Vector3 = _track.forward_at(distance_to_sign + 21.0)
		var turn := -before.cross(ahead).y
		if absf(turn) > 0.075:
			var direction := signf(turn)
			_chevron(distance_to_sign, -direction, direction)

	var braking_target := 551.0
	for meters in [150, 100, 50]:
		var s: float = braking_target - float(meters)
		var width: float = _track.half_width_at(s)
		var lateral: float = width + _track.shoulder_width_at(s) + 1.35
		_box(posts, _at(s, lateral, 0.73), Vector3(0.11, 1.62, 0.11), RAIL, _road_basis(s))
		_box(posts, _at(s, lateral, 1.60), Vector3(0.10, 0.64, 0.77), NIGHT, _road_basis(s))
		_label(str(meters), _at(s - 0.061, lateral, 1.60), s, 0.0025, 160, WHITE)


func _chevron(distance: float, sign_side: float, arrow_direction: float) -> void:
	var surface := _batch("RoadsidePosts")
	var lamps := _batch("LightsAndReflectors")
	var lateral: float = (_track.half_width_at(distance) + _track.shoulder_width_at(distance) + 1.17) * sign_side
	var frame := _road_basis(distance)
	var center := _at(distance, lateral, 1.46)
	_box(surface, _at(distance, lateral, 0.61), Vector3(0.12, 1.46, 0.15), RAIL.darkened(0.17), frame)
	_box(surface, center, Vector3(0.12, 0.74, 1.60), NIGHT, frame)
	_box(lamps, center + frame * Vector3(-0.067, 0.0, 0.0), Vector3(0.01, 0.62, 1.48),
		Color("#e2a353"), frame)
	var face := center - frame.x * 0.083
	for offset in [-0.48, 0.0, 0.48]:
		var start: float = offset - 0.15 * arrow_direction
		var tip: float = start + 0.27 * arrow_direction
		var thickness := -0.106 * arrow_direction
		_quad(lamps, face + frame * Vector3(0.0, 0.25, start),
			face + frame * Vector3(0.0, 0.25, start + thickness),
			face + frame * Vector3(0.0, 0.0, tip),
			face + frame * Vector3(0.0, 0.0, tip + thickness), NIGHT)
		_quad(lamps, face + frame * Vector3(0.0, 0.0, tip),
			face + frame * Vector3(0.0, 0.0, tip + thickness),
			face + frame * Vector3(0.0, -0.25, start),
			face + frame * Vector3(0.0, -0.25, start + thickness), NIGHT)


func _build_race_furniture() -> void:
	var posts := _batch("RoadsidePosts")
	var lamps := _batch("LightsAndReflectors")
	var frame := _road_basis(0.0)
	var arch_half_span: float = _track.half_width_at(0.0) + _track.shoulder_width_at(0.0) + 0.85
	for side in [-1.0, 1.0]:
		var lateral: float = side * arch_half_span
		_box(posts, _at(0.0, lateral, 0.38), Vector3(1.44, 0.99, 1.58), CONCRETE, frame)
		_box(posts, _at(0.0, lateral, 3.22), Vector3(0.78, 6.40, 0.83), NIGHT, frame)
		_box(lamps, _at(-0.406, lateral - side * 0.12, 3.24), Vector3(0.014, 5.42, 0.065),
			Color("#e9a06f"), frame)
		_box(lamps, _at(-0.406, lateral + side * 0.09, 4.46), Vector3(0.014, 1.75, 0.046),
			Color("#d36b4b"), frame)
	_box(posts, _at(0.0, 0.0, 5.92), Vector3(0.86, 1.60, arch_half_span * 2.0 + 0.88), NIGHT, frame)
	_box(posts, _at(-0.454, 0.0, 5.90), Vector3(0.055, 1.25, arch_half_span * 2.0 - 4.50), Color("#332f46"), frame)
	for y in [5.30, 6.53]:
		_box(lamps, _at(-0.497, 0.0, y), Vector3(0.016, 0.045, arch_half_span * 2.0 - 0.1), Color("#ef9c69"), frame)
	for side in [-1.0, 1.0]:
		for block in 5:
			var lateral: float = side * (arch_half_span - 2.25 + float(block) * 0.40)
			var color := Color("#e8cab0") if block % 2 == 0 else Color("#a54a45")
			_box(lamps, _at(-0.475, lateral, 6.18), Vector3(0.017, 0.25, 0.27), color, frame)
			_box(lamps, _at(-0.475, lateral + 0.20 * side, 5.90), Vector3(0.017, 0.25, 0.27), color, frame)
	_label("DUSK RIDGE", _at(-0.52, 0.0, 6.06), 0.0, 0.0052, 220, Color("#fff0d9"))
	_label("MOTOR CIRCUIT", _at(-0.52, 0.0, 5.52), 0.0, 0.00215, 132, Color("#eab88e"))

	_box(posts, _at(-0.13, 0.0, 4.95), Vector3(0.49, 0.42, 2.15), Color("#211e2b"), frame)
	for index in 5:
		_box(lamps, _at(-0.385, (index - 2) * 0.36, 4.95),
			Vector3(0.012, 0.16, 0.16), Color("#a23b41"), frame)

	for sight in [Vector3(119, 1, 1), Vector3(691, -1, 2), Vector3(1489, 1, 3)]:
		var distance: float = sight.x
		var lateral: float = (_track.half_width_at(distance) + _track.shoulder_width_at(distance) + 2.7) * sight.y
		var basis := _road_basis(distance)
		_box(posts, _at(distance, lateral, 1.63), Vector3(0.21, 3.7, 0.22), RAIL, basis)
		_box(posts, _at(distance, lateral, 2.64), Vector3(0.25, 1.27, 3.53), NIGHT, basis)
		_box(lamps, _at(distance - 0.136, lateral, 3.21), Vector3(0.017, 0.065, 3.48), RED, basis)
		var districts := ["DRY LAKE", "RED CANYON", "DUSK RIDGE"]
		_label(districts[int(sight.z) - 1], _at(distance - 0.146, lateral, 2.72),
			distance, 0.0036, 120, WHITE)


func _label(words: String, point: Vector3, distance: float, pixel_size: float, font_size: int,
		color: Color) -> void:
	var label := Label3D.new()
	label.text = words
	label.font_size = font_size
	label.outline_size = 0
	label.pixel_size = pixel_size
	label.modulate = color
	label.shaded = false
	var forward: Vector3 = _track.forward_at(distance)
	label.transform = Transform3D(Basis.looking_at(forward, Vector3.UP), point)
	_track.add_child(label)


func _build_town() -> void:
	var structure := _batch("TownStructures")
	var glass := _batch("TownWindows")
	var lamps := _batch("LightsAndReflectors")
	var plazas := _batch("TownPaving")
	var trees := _batch("TownPalms")
	for base in [-211.0, -176.0, -141.0, -106.0, -71.0, -36.0, 16.0, 50.0, 84.0, 119.0]:
		var distance: float = base
		var side := -1.0 if int(base) % 2 == 0 else 1.0
		for bank in [-1.0, 1.0]:
			var road_edge: float = _track.half_width_at(distance) + _track.shoulder_width_at(distance)
			var lateral: float = (road_edge + _random.randf_range(4.1, 6.9)) * bank
			var frame := _road_basis(distance)
			var height := _random.randf_range(4.2, 10.0)
			var street_length := _random.randf_range(12.0, 18.0)
			var street_depth := _random.randf_range(7.0, 10.0)
			var body := Color("#806977").lerp(Color("#bb9381"), _random.randf())
			if _random.randf() < 0.28:
				body = body.darkened(0.22)
			var center := _at(distance, lateral + street_depth * 0.5 * bank, -0.25)
			_box(plazas, center, Vector3(street_length + 5.7, 0.24, street_depth + 6.0), Color("#8a7272"), frame)
			_box(structure, center + Vector3.UP * height * 0.5, Vector3(street_length, height, street_depth), body, frame)
			_box(structure, center + Vector3.UP * height, Vector3(street_length + 0.25, 0.31, street_depth + 0.32),
				body.lightened(0.16), frame)
			_box(structure, center + Vector3.UP * (height + 0.58) + frame.z * 2.5 * bank,
				Vector3(street_length * 0.54, 1.06, street_depth * 0.42), body.darkened(0.13), frame)
			var floors := floori(height / 2.3)
			var bays := floori(street_length / 2.5)
			for floor_index in floors:
				for bay in bays:
					var x := (bay - float(bays - 1) / 2.0) * 2.38
					var y := 1.44 + floor_index * 2.06
					var front := center + frame * Vector3(x, y, -bank * (street_depth * 0.5 + 0.023))
					_box(glass, front, Vector3(1.47, 1.01, 0.07), SMOKY_GLASS, frame)
					if _random.randf() < 0.38:
						_box(lamps, front - frame.z * (0.041 * bank), Vector3(1.28, 0.79, 0.01),
							Color("#deb382").lerp(Color("#f2c18a"), _random.randf()), frame)
				if floor_index > 0:
					_box(structure, center + frame * Vector3(0.0, 0.64 + floor_index * 2.06, -bank * street_depth * 0.50),
						Vector3(street_length + 0.08, 0.13, 0.23), body.lightened(0.11), frame)
			_box(structure, center + frame * Vector3(0.0, 2.31, -bank * (street_depth * 0.5 + 0.58)),
				Vector3(street_length * 0.72, 0.19, 1.32), NIGHT.lerp(body, 0.22), frame)
		var tree_distance := distance + 13.0
		var tree_edge: float = _track.half_width_at(tree_distance) + _track.shoulder_width_at(tree_distance)
		_palm(trees, _at(tree_distance, (tree_edge + 1.6) * side, -0.24), _random.randf_range(4.6, 6.7))

	for bridge_distance in [-178.0, -146.0, -114.0, -82.0, -50.0, -24.0, 24.0, 53.0, 82.0, 111.0, 143.0]:
		for side in [-1.0, 1.0]:
			if bridge_distance < -80.0 and side < 0.0:
				continue
			_streetlight(float(bridge_distance), side)

	# Towers on the far side of the district create a stepped skyline behind the low street frontage.
	for index in 20:
		var x := -302.0 + 25.0 * index + _random.randf_range(-6.0, 5.0)
		var z := 57.0 + _random.randf_range(-4.0, 75.0)
		var base := Vector3(x, -0.14, z)
		var size := Vector3(_random.randf_range(13.0, 25.0), _random.randf_range(14.0, 52.0),
			_random.randf_range(12.0, 26.0))
		var color := Color("#39364c").lerp(Color("#665263"), _random.randf())
		_box(structure, base + Vector3.UP * size.y * 0.5, size, color)
		_box(structure, base + Vector3.UP * (size.y + 1.1), Vector3(size.x * 0.72, 2.2, size.z * 0.76), color)
		if index % 3 == 0:
			_box(structure, base + Vector3.UP * (size.y + 3.55), Vector3(0.21, 4.0, 0.21), NIGHT)
			_box(lamps, base + Vector3.UP * (size.y + 5.57), Vector3(0.28, 0.22, 0.28), RED)
		for floor_index in range(2, floori(size.y / 3.5)):
			if (floor_index + index) % 3 != 0:
				var center := base + Vector3(0.0, floor_index * 3.4, -size.z * 0.5 - 0.045)
				_box(glass, center, Vector3(size.x * 0.82, 0.44, 0.08), Color("#857080"))
				if _random.randf() > 0.6:
					_box(lamps, center + Vector3(_random.randf_range(-2.5, 2.5), 0.0, -0.055),
						Vector3(size.x * 0.19, 0.32, 0.02), Color("#a88b83"))

	for segment in range(14):
		var distance := 1392.0 + float(segment) * 10.8
		var side := -1.0
		var width: float = _track.half_width_at(distance)
		var lateral: float = (width + _track.shoulder_width_at(distance) + 0.82) * side
		var wall_height := 0.97 + segment * 0.046
		var frame := _road_basis(distance)
		_box(structure, _at(distance, lateral, wall_height * 0.5 - 0.25),
			Vector3(10.77, wall_height, 0.66), Color("#807381"), frame)
		_box(structure, _at(distance, lateral, wall_height - 0.22), Vector3(10.77, 0.15, 0.77), CREAM, frame)
		if segment % 3 == 0:
			_streetlight(distance, 1.0)
			var tree_distance := distance + 2.4
			var tree_edge: float = _track.half_width_at(tree_distance) + _track.shoulder_width_at(tree_distance)
			_palm(trees, _at(tree_distance, -tree_edge - 1.9, -0.27), _random.randf_range(5.0, 7.0))


func _streetlight(distance: float, side: float) -> void:
	var posts := _batch("RoadsidePosts")
	var lamps := _batch("LightsAndReflectors")
	var width: float = _track.half_width_at(distance)
	var lateral: float = (width + _track.shoulder_width_at(distance) + 0.96) * side
	var frame := _road_basis(distance)
	_box(posts, _at(distance, lateral, 0.12), Vector3(0.43, 0.54, 0.49), CONCRETE, frame)
	_box(posts, _at(distance, lateral, 2.79), Vector3(0.13, 6.1, 0.13), Color("#454051"), frame)
	_box(posts, _at(distance, lateral - side * 0.77, 5.72), Vector3(0.11, 0.105, 1.66),
		Color("#454051"), frame)
	_box(posts, _at(distance, lateral - side * 1.65, 5.68), Vector3(0.64, 0.15, 0.47),
		NIGHT, frame)
	_box(lamps, _at(distance, lateral - side * 1.65, 5.598), Vector3(0.55, 0.016, 0.36),
		Color("#ffdb9d"), frame)


func _palm(surface: SurfaceTool, base: Vector3, height: float) -> void:
	var leaned := Vector3(_random.randf_range(-0.54, 0.54), 0.0, _random.randf_range(-0.45, 0.45))
	var crown := base + Vector3.UP * height + leaned
	var bend := base + Vector3.UP * height * 0.48 + leaned * 0.22
	_stem(surface, base, bend, 0.24, 0.165, Color("#7d6761"), 7)
	_stem(surface, bend, crown, 0.167, 0.11, Color("#997967"), 7)
	var heading := _random.randf_range(0.0, TAU)
	for i in 8:
		var angle := heading + i * TAU / 8.0
		var direction := Vector3(cos(angle), 0.0, sin(angle))
		var cross := Vector3(-direction.z, 0.0, direction.x)
		var stem := crown + direction * 0.77 + Vector3.UP * (0.47 + 0.16 * (i % 2))
		var tip := crown + direction * _random.randf_range(1.65, 2.69) + Vector3.UP * _random.randf_range(-0.72, -0.18)
		var shade := CANOPY.lerp(Color("#8d9770"), _random.randf_range(0.05, 0.52))
		_tri_colored(surface, crown, stem, stem - cross * 0.37, CANOPY, shade, CANOPY)
		_tri_colored(surface, stem, tip, stem - cross * 0.37, shade, CANOPY, CANOPY)
		_tri_colored(surface, crown, stem + cross * 0.37, stem, CANOPY, shade.darkened(0.15), shade)
		_tri_colored(surface, stem, stem + cross * 0.37, tip, shade, shade.darkened(0.15), CANOPY)


func _stem(surface: SurfaceTool, base: Vector3, top: Vector3, base_radius: float, top_radius: float,
		color: Color, sides: int) -> void:
	var axis := (top - base).normalized()
	var one := axis.cross(Vector3.FORWARD).normalized()
	if one.length_squared() < 0.1:
		one = axis.cross(Vector3.RIGHT).normalized()
	var two := axis.cross(one)
	for side in sides:
		var start := TAU * float(side) / float(sides)
		var finish := TAU * float(side + 1) / float(sides)
		var a := one * cos(start) + two * sin(start)
		var b := one * cos(finish) + two * sin(finish)
		_quad(surface, base + a * base_radius, base + b * base_radius, top + a * top_radius,
			top + b * top_radius, color.lightened(0.035 * sin(start)))
		_tri_colored(surface, top + a * top_radius, top + b * top_radius, top, color, color, color)


func _build_desert() -> void:
	var cliffs := _batch("CanyonCliffs")
	var rocks := _batch("RoadsideRocks")
	var plants := _batch("DesertPlants")
	var horizon := _batch("DistantMesas")
	for i in 27:
		var x := -558.0 + i * 48.0 + _random.randf_range(-14.0, 14.0)
		var z := -550.0 - _random.randf_range(3.0, 141.0)
		var height := _random.randf_range(13.0, 62.0)
		var shade := Color("#78596a").lerp(Color("#9b6e73"), _random.randf() * 0.61)
		_mesa(horizon, Vector3(x, -2.0, z), Vector3(_random.randf_range(27.0, 56.0), height,
			_random.randf_range(23.0, 52.0)), shade, 10)
	for i in 13:
		var z := -545.0 + i * 58.0
		var x := 535.0 + _random.randf_range(-36.0, 56.0)
		_mesa(horizon, Vector3(x, 0.0, z), Vector3(_random.randf_range(26.0, 57.0),
			_random.randf_range(17.0, 55.0), _random.randf_range(29.0, 44.0)), Color("#88626d"), 9)

	# The surrounding formations sit outside the escape shoulder and follow the back of the canyon.
	for i in 28:
		var distance := 418.0 + i * 13.6
		var side := -1.0 if i % 5 != 1 else 1.0
		var radius := _random.randf_range(4.9, 12.2)
		var edge: float = _track.half_width_at(distance) + _track.shoulder_width_at(distance)
		var lateral := (edge + radius + _random.randf_range(0.8, 8.5)) * side
		var location := _at(distance, lateral, -0.27)
		var height := _random.randf_range(6.3, 13.6) + maxf(0.0, 14.0 - absf(i - 12.0) * 1.5)
		var shade := Color("#9b655c").lerp(Color("#c39074"), _random.randf())
		_mesa(cliffs, location, Vector3(radius * 1.25, height, radius * 0.85), shade, 7 + i % 4)
		if i % 3 != 0:
			var radius2 := _random.randf_range(3.4, 5.6)
			var path_distance := distance + _random.randf_range(-12.0, 11.0)
			var farther: float = lateral + side * 10.2
			_mesa(cliffs, _at(path_distance, farther, -0.5),
				Vector3(radius2 * 1.7, height * 1.20, radius2 * 1.60), shade.darkened(0.15), 7)

	for corner in [Vector2(260.0, 1.0), Vector2(915.0, -1.0), Vector2(1040.0, 1.0),
			Vector2(1137.0, -1.0), Vector2(1260.0, 1.0)]:
		for i in 5:
			var distance: float = corner.x + float(i) * 12.0
			var radius := _random.randf_range(5.0, 14.0)
			var edge: float = _track.half_width_at(distance) + _track.shoulder_width_at(distance)
			var lateral: float = (edge + radius + _random.randf_range(0.8, 16.0)) * corner.y
			var shade := Color("#97685c").lerp(Color("#b7826b"), _random.randf())
			_mesa(cliffs, _at(distance, lateral, -0.35),
				Vector3(radius * 1.1, _random.randf_range(4.0, 12.0), radius * 0.9), shade, 9)

	var distance := 136.0
	while distance < 1482.0:
		for side in [-1.0, 1.0]:
			var width: float = _track.half_width_at(distance)
			var offset: float = side * (width + _track.shoulder_width_at(distance) + _random.randf_range(1.65, 9.8))
			var location := _at(distance + _random.randf_range(-1.2, 2.3), offset, -0.36)
			if _random.randf() < 0.55:
				var r := _random.randf_range(0.37, 1.65)
				var shade := Color("#a87767").lerp(Color("#72555a"), _random.randf())
				_mesa(rocks, location, Vector3(r * 1.4, r * _random.randf_range(0.61, 1.02), r), shade, 5)
			elif _random.randf() < 0.19:
				_saguaro(plants, location, _random.randf_range(1.38, 3.1))
			else:
				_scrub(plants, location, _random.randf_range(0.35, 0.95))
		distance += _random.randf_range(6.1, 10.6)


func _build_backdrop() -> void:
	var terrain := _batch("DistantRidges")
	var center := Vector3(0.0, -12.0, -155.0)
	var layers := [Color("#664f6b"), Color("#735c7b")]
	for layer in layers.size():
		var radius := 570.0 + 335.0 * layer
		var base := PackedVector3Array()
		var crown := PackedVector3Array()
		var back := PackedVector3Array()
		for index in 120:
			var angle := float(index) * TAU / 120.0
			var direction := Vector3(cos(angle), 0.0, sin(angle))
			var ripple := sin(angle * 11.0 + float(layer)) * 12.0 + cos(angle * 21.0) * 5.5
			var crest := 29.0 + layer * 25.0 + sin(angle * 3.0 - layer) * 12.0 + ripple
			# A saddle on the eastern edge lets the setting sun show between the far ridges.
			var saddle := smoothstep(0.90, 0.997, direction.dot(Vector3(0.823, 0.0, -0.568)))
			var height := maxf(13.0, crest - saddle * (21.0 + layer * 12.0))
			var offset := cos(angle * 5.0) * 51.0 + sin(angle * 17.0) * 12.0
			base.append(center + direction * (radius + offset - 185.0))
			crown.append(center + direction * (radius + offset) + Vector3.UP * height)
			back.append(center + direction * (radius + offset + 118.0))
		var ground: Color = layers[layer]
		var summit := ground.lightened(0.15)
		for index in base.size():
			var next := (index + 1) % base.size()
			_tri_colored(terrain, base[index], crown[index], base[next], ground, summit, ground)
			_tri_colored(terrain, base[next], crown[index], crown[next], ground, summit, summit)
			_tri_colored(terrain, crown[index], back[index], crown[next], summit, ground, summit)
			_tri_colored(terrain, crown[next], back[index], back[next], summit, ground, ground)

	# The arch is off the road and frames one side of the dry lake as drivers enter the desert.
	var overlook := 257.0
	var bank := _road_basis(overlook)
	_stone_arch(_batch("SandstoneArch"), _at(overlook, 62.0, -1.0), bank.z, 38.0, 24.0)


func _stone_arch(surface: SurfaceTool, center: Vector3, across: Vector3, span: float, height: float) -> void:
	var depth := across.cross(Vector3.UP)
	var rings: Array[PackedVector3Array] = []
	var palette := [Color("#a86852"), Color("#b67960"), Color("#91564f")]
	for step in 17:
		var angle := float(step) * PI / 16.0
		var crest := sin(angle)
		var lean := sin(angle * 2.0) * 0.13
		var arch_point := center - across * (cos(angle) - lean) * span * 0.5
		arch_point += Vector3.UP * crest * height + depth * 2.4 * sin(angle * 2.0)
		var normal := (-across * cos(angle) + Vector3.UP * sin(angle)).normalized()
		var thickness := lerpf(4.6, 2.05, crest) * (1.0 + sin(angle * 7.0) * 0.15)
		var ring := PackedVector3Array()
		for side in 8:
			var winding := float(side) * TAU / 8.0
			var wobble := 1.0 + 0.14 * sin(float(step * 3 + side * 5))
			ring.append(arch_point + (normal * cos(winding) + depth * sin(winding) * 1.15)
				* thickness * wobble)
		rings.append(ring)
	for step in range(rings.size() - 1):
		for side in 8:
			var next := (side + 1) % 8
			_quad(surface, rings[step][side], rings[step][next], rings[step + 1][side],
				rings[step + 1][next], palette[(side + floori(float(step) / 3.0)) % palette.size()])


func _mesa(surface: SurfaceTool, base: Vector3, scale: Vector3, color: Color, facets: int) -> void:
	# Sparse, irregular profiles are shared between the sandstone cliffs and small shoulder rocks.
	var radii := PackedFloat32Array()
	var wobble := PackedFloat32Array()
	for i in facets:
		radii.append(_random.randf_range(0.78, 1.17))
		wobble.append(_random.randf_range(-0.11, 0.10))
	var rotation := _random.randf_range(0.0, TAU)
	var is_cliff := scale.y > 3.3
	var levels := [
		Vector2(1.0, 0.0), Vector2(0.82, 0.23), Vector2(0.74, 0.42),
		Vector2(0.67, 0.46), Vector2(0.55, 0.73), Vector2(0.46, 0.94), Vector2(0.37, 1.0),
	] if is_cliff else [Vector2(1.0, 0.0), Vector2(1.04, 0.34), Vector2(0.48, 0.94)]
	var strata := [0.15, 0.03, 0.16, -0.025, 0.07, -0.08] if is_cliff else [0.16, -0.04]
	var rings: Array[PackedVector3Array] = []
	for ring_index in levels.size():
		var level: Vector2 = levels[ring_index]
		var ring := PackedVector3Array()
		var drift := Vector3(0.18, 0.0, -0.16) * level.y
		for point in facets:
			var angle := TAU * float(point) / float(facets) + rotation
			var radius := radii[point] * level.x * _random.randf_range(0.94, 1.06)
			var y := level.y + wobble[point] * smoothstep(0.0, 0.32, level.y)
			ring.append(base + (Vector3(radius * cos(angle), y, radius * sin(angle)) + drift) * scale)
		rings.append(ring)
	for ring in range(rings.size() - 1):
		for point in facets:
			var next := (point + 1) % facets
			var light: float = strata[ring] + wobble[point] * 0.9
			var tone := color.lightened(light) if light >= 0.0 else color.darkened(-light)
			var a := rings[ring][point]
			var b := rings[ring][next]
			var c := rings[ring + 1][point]
			var d := rings[ring + 1][next]
			_tri_colored(surface, b, a, d, tone, tone, tone)
			var contrast := tone.darkened(_random.randf_range(0.0, 0.065))
			_tri_colored(surface, a, c, d, contrast, contrast, contrast)
	for point in facets:
		var top := base + Vector3(scale.x * 0.205, scale.y * 1.01, scale.z * -0.182)
		var color_top := color.lightened(0.12)
		var outer := rings[rings.size() - 1]
		_tri_colored(surface, outer[point], outer[(point + 1) % facets], top,
			color_top, color_top, color_top)


func _saguaro(surface: SurfaceTool, base: Vector3, height: float) -> void:
	var color := Color("#5d6d50")
	var top := base + Vector3.UP * height
	var core_radius := height * 0.064
	_stem(surface, base, top, core_radius, core_radius * 0.77, color, 6)
	for sign in [-1.0, 1.0]:
		var start: Vector3 = base + Vector3.UP * (height * (0.51 + sign * 0.07))
		var bend: Vector3 = start + Vector3(height * 0.22 * sign, 0.16 * height, height * 0.13 * sign)
		var branch: Vector3 = bend + Vector3.UP * height * _random.randf_range(0.18, 0.29)
		_stem(surface, start, bend, core_radius * 0.56, core_radius * 0.61, color, 6)
		_stem(surface, bend, branch, core_radius * 0.61, core_radius * 0.48, color, 6)


func _scrub(surface: SurfaceTool, base: Vector3, radius: float) -> void:
	var color := Color("#8d865f").lerp(Color("#615f4e"), _random.randf())
	for i in 5:
		var angle := TAU * float(i) / 5.0 + _random.randf_range(-0.49, 0.49)
		var direction := Vector3(cos(angle), 0.0, sin(angle))
		var side := direction.cross(Vector3.UP)
		var tip := base + (direction * 0.89 + Vector3.UP * _random.randf_range(0.40, 0.91)) * radius
		var center := base + direction * 0.27 * radius
		_tri_colored(surface, center - side * 0.14 * radius, tip,
			center + side * 0.14 * radius, color.darkened(0.22), color.lightened(0.10), color)
