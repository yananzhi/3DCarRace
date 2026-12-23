class_name FourLaneTrack
extends RaceTrack
## A metered circuit of tangent straights and spiral–arc–spiral turns.

const TURN_INTEGRATION_STEP := 0.05
const TRACK_SAMPLE_STEP := 0.48
const ROAD_CHUNK_METERS := 115.0
const EDGE_PAINT_WIDTH := 0.17
const PAVED_MARGIN := 0.8
const SHOULDER_CURVE_CLEARANCE := 0.45
const SHOULDER_CAP_START := 13.0
const SAND_SHADER := preload("res://world/tracks/twilight_ridge/twilight_dirt.gdshader")
const ASPHALT_SHADER_SOURCE := """
shader_type spatial;
render_mode diffuse_burley;

uniform vec4 asphalt_color : source_color;
varying vec2 world_xz;

float grain(vec2 p) {
	p = fract(p * vec2(0.1031, 0.11369));
	p += dot(p, p.yx + 19.19);
	return fract((p.x + p.y) * p.x);
}

float noise2(vec2 p) {
	vec2 grid = floor(p);
	vec2 at = fract(p);
	at = at * at * (3.0 - 2.0 * at);
	return mix(mix(grain(grid), grain(grid + vec2(1.0, 0.0)), at.x),
		mix(grain(grid + vec2(0.0, 1.0)), grain(grid + vec2(1.0, 1.0)), at.x), at.y);
}

void vertex() {
	world_xz = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
}

void fragment() {
	float cell_width = length(fwidth(world_xz));
	float aggregate = (noise2(world_xz * 14.0) - 0.5) * (1.0 - smoothstep(0.032, 0.19, cell_width));
	float fine = (noise2(world_xz * 35.0 + vec2(9.7, 18.5)) - 0.5) * (1.0 - smoothstep(0.015, 0.075, cell_width));
	float patch = noise2(world_xz * 0.21 + vec2(38.0, 7.0)) - 0.5;
	float lane = fract(UV.x * 4.0 + 0.5) - 0.5;
	float wear = exp(-lane * lane * 30.0);
	ALBEDO = asphalt_color.rgb * (1.0 + 0.18 * aggregate + 0.09 * fine + 0.12 * patch - 0.06 * wear);
	ROUGHNESS = 0.93 - wear * 0.09;
	SPECULAR = 0.20;
}
"""

var _base_width: float
var _grid_width: float
var _hairpin_width: float
var _default_shoulder: float
var _curves: Array[Dictionary] = []
var _widenings: Array[Vector2] = []
var _shoulder_zones: Array[Dictionary] = []
var _brake_zones: Array[Vector3] = []
var _colors: Dictionary = {}


## Corners are Vector4(PI.x, PI.z, radius, transition), numbered from 1.
## A shoulder zone uses side, from, to, fade_in, fade_out, width and optional cap.
## Each station anchor is Vector3(corner, phase, offset), with phase 0/1/2 for entry/exit/apex.
func _configure(definition: Dictionary) -> void:
	var plan: Array = definition["corners"]
	var elevation: PackedVector2Array = definition.get("elevation", PackedVector2Array())
	_base_width = definition["base_width"]
	_grid_width = definition["grid_width"]
	_hairpin_width = definition["hairpin_width"]
	_default_shoulder = definition["shoulder_width"]
	_colors = definition.get("road_colors", {})
	tire_contact_enabled = true

	var plan_points := PackedVector2Array([Vector2.ZERO])
	for corner: Vector4 in plan:
		plan_points.append(Vector2(corner.x, corner.y))
	plan_points.append(Vector2.ZERO)

	var dense := PackedVector3Array([Vector3.ZERO])
	var arc := PackedFloat32Array([0.0])
	var station := 0.0
	var previous := Vector2.ZERO
	for index in range(1, plan_points.size() - 1):
		var knot := plan_points[index]
		var approach := (knot - plan_points[index - 1]).normalized()
		var departure := (plan_points[index + 1] - knot).normalized()
		var angle := approach.angle_to(departure)
		var setup: Vector4 = plan[index - 1]
		var radius := setup.z
		var transition := setup.w
		var turn_length := radius * absf(angle) + transition
		assert(radius > 0.0 and transition > 0.0 and turn_length >= 2.0 * transition)
		var steps := ceili(turn_length / TURN_INTEGRATION_STEP)
		var stride := turn_length / float(steps)
		var local := PackedVector2Array([Vector2.ZERO])
		var displacement := Vector2.ZERO
		var curve := signf(angle) / radius
		for sample in steps:
			var heading := _turn_heading((float(sample) + 0.5) * stride, turn_length, transition, curve, angle)
			displacement += Vector2.from_angle(heading) * stride
			local.append(displacement)

		var tangent_sum := Vector2.RIGHT + Vector2.from_angle(angle)
		assert(tangent_sum.length_squared() > 0.000001)
		var tangent_length := displacement.dot(tangent_sum) / tangent_sum.length_squared()
		var entry := knot - approach * tangent_length
		var straight := (entry - previous).dot(approach)
		assert(straight > 0.0, "Consecutive turns overlap at corner %d" % index)
		_append_straight(dense, arc, previous, entry, station, straight)
		station += straight
		_curves.append({
			"start": station, "apex": station + turn_length * 0.5, "end": station + turn_length,
			"radius": radius, "angle": angle, "transition": transition,
		})
		var approach_heading := approach.angle()
		for sample in range(1, steps):
			var position := entry + local[sample].rotated(approach_heading)
			dense.append(Vector3(position.x, 0.0, position.y))
			arc.append(station + float(sample) * stride)
		previous = knot + departure * tangent_length
		station += turn_length
		dense.append(Vector3(previous.x, 0.0, previous.y))
		arc.append(station)
	var last_straight := previous.length()
	_append_straight(dense, arc, previous, Vector2.ZERO, station, last_straight)
	station += last_straight
	if not elevation.is_empty():
		has_elevation = _add_elevation(dense, arc, elevation, station)
	_bake_sampled_centerline(dense, arc, station, TRACK_SAMPLE_STEP)

	checkpoints = definition["checkpoints"]
	for turn_range: Vector2i in definition["hairpins"]:
		_widenings.append(Vector2(float(_curves[turn_range.x - 1]["start"]) - 14.0,
			float(_curves[turn_range.y - 1]["end"]) + 16.0))
	for band: Dictionary in definition.get("shoulders", []):
		var zone := band.duplicate()
		zone["start"] = _anchor_station(zone["from"])
		zone["end"] = _anchor_station(zone["to"])
		_shoulder_zones.append(zone)
	for brake_zone: Vector3 in definition.get("brake_zones", []):
		_brake_zones.append(brake_zone)


func curve_at(number: int) -> Dictionary:
	if number < 1 or number > _curves.size():
		return {}
	return _curves[number - 1].duplicate()


func road_at(station: float, offset: float, lift := 0.0) -> Vector3:
	var right := forward_at(station).cross(Vector3.UP)
	return position_at(station) + right * offset + Vector3.UP * lift


func edge_offset(station: float, side: float, include_shoulder := false) -> float:
	var half := half_width_at(station)
	if include_shoulder:
		half += shoulder_width_at_side(station, side)
	return signf(side) * half


func curvature_at(distance: float) -> float:
	var station := fposmod(distance, length)
	var lower := 0
	var upper := _curves.size()
	while lower < upper:
		var index := floori((lower + upper) * 0.5)
		if station > float(_curves[index]["end"]):
			lower = index + 1
		else:
			upper = index
	if lower == _curves.size():
		return 0.0
	var curve := _curves[lower]
	var entered := station - float(curve["start"])
	if entered <= 0.0:
		return 0.0
	var remaining := float(curve["end"]) - station
	var envelope := minf(1.0, minf(entered, remaining) / float(curve["transition"]))
	return envelope * signf(curve["angle"]) / float(curve["radius"])


func half_width_at(distance: float) -> float:
	var station := fposmod(distance, length)
	var grid_s := wrapf(station, -length * 0.5, length * 0.5)
	var width := lerpf(_base_width, _grid_width, _window(grid_s, -64.0, 70.0, 28.0, 48.0))
	for zone in _widenings:
		width = maxf(width, lerpf(_base_width, _hairpin_width, _window(station, zone.x, zone.y, 35.0, 35.0)))
	return width * 0.5


func shoulder_width_at(distance: float) -> float:
	# A symmetric reach query such as the centerline lookup needs the wider side.
	return maxf(shoulder_width_at_side(distance, -1.0), shoulder_width_at_side(distance, 1.0))


func shoulder_width_at_side(distance: float, side: float) -> float:
	var station := fposmod(distance, length)
	var width := _default_shoulder
	var cap := INF
	for zone in _shoulder_zones:
		if float(zone["side"]) != signf(side):
			continue
		var amount := _window(station, zone["start"], zone["end"], zone["fade_in"], zone["fade_out"])
		if zone.get("cap", false):
			cap = minf(cap, lerpf(SHOULDER_CAP_START, zone["width"], amount))
		else:
			width = maxf(width, lerpf(_default_shoulder, zone["width"], amount))
	var curvature := curvature_at(station)
	if curvature * side > 0.0:
		cap = minf(cap, 1.0 / absf(curvature) - half_width_at(station) - SHOULDER_CURVE_CLEARANCE)
	return maxf(0.0, minf(width, cap))


static func _turn_heading(distance: float, total: float, transition: float, curve: float, angle: float) -> float:
	if distance < transition:
		return curve * distance * distance / (2.0 * transition)
	var remaining := total - distance
	if remaining < transition:
		return angle - curve * remaining * remaining / (2.0 * transition)
	return curve * (distance - transition * 0.5)


static func _append_straight(dense: PackedVector3Array, arc: PackedFloat32Array, from: Vector2,
		to: Vector2, start: float, distance: float) -> void:
	# Include the end of the straight to share the exact tangent with the spiral.
	var count := ceili(distance / TRACK_SAMPLE_STEP)
	for sample in range(1, count + 1):
		var fraction := float(sample) / float(count)
		var point := from.lerp(to, fraction)
		dense.append(Vector3(point.x, 0.0, point.y))
		arc.append(start + fraction * distance)


static func _add_elevation(dense: PackedVector3Array, arc: PackedFloat32Array,
		profile: PackedVector2Array, total: float) -> bool:
	var knots := profile.duplicate()
	if knots[0].x > 0.0:
		knots.insert(0, Vector2.ZERO)
	if knots[-1].x < 0.0:
		knots[-1] = Vector2(total, knots[-1].y)
	elif knots[-1].x < total:
		knots.append(Vector2(total, knots[0].y))
	var varied := false
	var segment := 1
	for index in dense.size():
		var station := arc[index]
		while segment + 1 < knots.size() and station > knots[segment].x:
			segment += 1
		var from := knots[segment - 1]
		var to := knots[segment]
		var point := dense[index]
		point.y = lerpf(from.y, to.y, smoothstep(from.x, to.x, station))
		dense[index] = point
		varied = varied or not is_zero_approx(point.y)
	return varied


func _anchor_station(anchor: Vector3) -> float:
	var curve := _curves[int(anchor.x) - 1]
	var phase: StringName = [&"start", &"end", &"apex"][int(anchor.y)]
	return float(curve[phase]) + anchor.z


static func _window(station: float, start: float, finish: float, fade_in: float, fade_out: float) -> float:
	return smoothstep(start - fade_in, start, station) * (1.0 - smoothstep(finish, finish + fade_out, station))


func _build_visuals(quality: int) -> void:
	_build_environment(quality)
	_build_road()
	_build_brake_boards()
	_build_scenery(quality)


func _build_environment(quality: int) -> void:
	DuskLighting.environment(self, false, quality)


func _build_scenery(_quality: int) -> void:
	pass


func _build_road() -> void:
	var asphalt_shader := Shader.new()
	asphalt_shader.code = ASPHALT_SHADER_SOURCE
	var asphalt := ShaderMaterial.new()
	asphalt.shader = asphalt_shader
	asphalt.set_shader_parameter(&"asphalt_color", _colors.get("asphalt", Color("#474852")))
	var sand := ShaderMaterial.new()
	sand.shader = SAND_SHADER
	var sand_color: Color = _colors.get("sand", Color("#ab7e5a"))
	var edge_color: Color = _colors.get("line", Color("#eee4d0"))
	var paint_color: Color = _colors.get("marking", edge_color.darkened(0.1))
	var rail_color: Color = _colors.get("rail", Color("#858692"))
	var paint := _vertex_material(0.76)
	var rails := _vertex_material(0.60)
	rails.cull_mode = BaseMaterial3D.CULL_DISABLED

	var chunk_count := floori(ROAD_CHUNK_METERS / _step)
	for first in range(0, points.size(), chunk_count):
		var last := mini(first + chunk_count, points.size())
		var road := _surface()
		var shoulders := _surface()
		var markings := _surface()
		var rail := _surface()
		for index in range(first, last):
			var s := float(index) * _step
			var t := float(index + 1) * _step
			var width_s := half_width_at(s)
			var width_t := half_width_at(t)
			_strip(road, s, t, Vector2(-width_s, width_s), Vector2(-width_t, width_t), 0.0, Color.WHITE)
			for side: float in [-1.0, 1.0]:
				var outer_s := absf(edge_offset(s, side, true))
				var outer_t := absf(edge_offset(t, side, true))
				_strip(shoulders, s, t, _on_side(width_s, outer_s, side), _on_side(width_t, outer_t, side),
					0.0, sand_color)
				_strip(markings, s, t, _on_side(width_s - EDGE_PAINT_WIDTH, width_s, side),
					_on_side(width_t - EDGE_PAINT_WIDTH, width_t, side), 0.014, edge_color)
				_rail_section(rail, s, t, side * outer_s, side * outer_t, rail_color)
			var middle := (s + t) * 0.5
			if middle >= 3.5 and middle <= length - 27.0 and fposmod(middle, 11.5) < 5.4:
				for fraction: float in [-0.5, 0.0, 0.5]:
					var a := (width_s - PAVED_MARGIN) * fraction
					var b := (width_t - PAVED_MARGIN) * fraction
					_strip(markings, s, t, Vector2(a - 0.067, a + 0.067), Vector2(b - 0.067, b + 0.067),
						0.013, paint_color)
		_finish_surface("Asphalt", road, asphalt)
		_finish_surface("SandShoulder", shoulders, sand)
		_finish_surface("RoadPaint", markings, paint)
		_finish_surface("Guardrail", rail, rails)

	var grid := _surface()
	for row in 2:
		var s := -0.48 + float(row) * 0.48
		var width := half_width_at(s) - EDGE_PAINT_WIDTH
		for tile in 32:
			var a := lerpf(-width, width, float(tile) / 32.0)
			var b := lerpf(-width, width, float(tile + 1) / 32.0)
			var color := edge_color if (row + tile) % 2 == 0 else Color("#2c2930")
			_strip(grid, s, s + 0.48, Vector2(a, b), Vector2(a, b), 0.019, color)
	for slot in 6:
		var start := grid_position(slot)
		for side: float in [-1.0, 1.0]:
			var edge := start.y + side * 1.25
			var rail_bounds := Vector2(edge - 0.055, edge + 0.055)
			_strip(grid, start.x - 2.5, start.x + 1.7, rail_bounds, rail_bounds, 0.018, edge_color)
	_finish_surface("StartingGrid", grid, paint)


func _build_brake_boards() -> void:
	var panel := DuskLighting.material(Color("#312c36"), 0.0, 0.72)
	var trim := DuskLighting.material(Color("#e5a268"), 0.0, 0.62, true)
	var pole := DuskLighting.material(Color("#777781"), 0.0, 0.75)
	for zone in _brake_zones:
		var curve := _curves[int(zone.x) - 1]
		var entry: float = curve["start"]
		var turn := signf(curve["angle"])
		var arrow := "→" if turn > 0.0 else "←"
		for station: float in [zone.y, zone.z, lerpf(zone.z, entry, 0.60)]:
			var anchor := road_at(station, edge_offset(station, -turn, true) - turn * 0.65)
			var facing := forward_at(station)
			var board := Node3D.new()
			board.name = "BrakeBoard"
			board.transform = Transform3D(Basis(facing.cross(Vector3.UP), Vector3.UP, -facing), anchor)
			add_child(board)
			DuskLighting.box(board, Vector3(0.12, 3.3, 0.13), Vector3(0.0, 1.65, 0.0), pole)
			DuskLighting.box(board, Vector3(3.40, 1.74, 0.10), Vector3(0.0, 2.58, 0.0), trim)
			DuskLighting.box(board, Vector3(3.23, 1.57, 0.11), Vector3(0.0, 2.58, 0.03), panel)
			_board_label(board, "%s  %d" % [arrow, roundi(entry - station)], 2.58, 180)
		# Short chevrons follow the rail through the entry of the bend.
		for mark in 3:
			var station := lerpf(entry, float(curve["apex"]), float(mark) / 3.0)
			var near := road_at(station, edge_offset(station, -turn, true) + turn * 0.04)
			var tangent := forward_at(station)
			var chevron := Node3D.new()
			chevron.name = "BendChevron"
			chevron.transform = Transform3D(Basis(tangent.cross(Vector3.UP), Vector3.UP, -tangent), near)
			add_child(chevron)
			DuskLighting.box(chevron, Vector3(1.10, 0.62, 0.10), Vector3(0.0, 1.12, 0.0), panel)
			_board_label(chevron, arrow, 1.12, 105)


static func _board_label(board: Node3D, caption: String, height: float, font_size: int) -> void:
	var label := Label3D.new()
	label.text = caption
	label.font_size = font_size
	label.pixel_size = 0.006
	label.outline_size = 0
	label.modulate = Color("#fff2ca")
	label.position = Vector3(0.0, height, 0.091)
	board.add_child(label)


static func _on_side(inner: float, outer: float, side: float) -> Vector2:
	return Vector2(inner, outer) if side > 0.0 else Vector2(-outer, -inner)


static func _vertex_material(roughness: float) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	material.vertex_color_is_srgb = true
	material.roughness = roughness
	return material


static func _surface() -> SurfaceTool:
	var batch := SurfaceTool.new()
	batch.begin(Mesh.PRIMITIVE_TRIANGLES)
	return batch


func _strip(batch: SurfaceTool, s: float, t: float, at_s: Vector2, at_t: Vector2, lift: float, color: Color) -> void:
	_quad(batch, road_at(s, at_s.x, lift), road_at(t, at_t.x, lift),
		road_at(s, at_s.y, lift), road_at(t, at_t.y, lift), color, s, t)


func _rail_section(batch: SurfaceTool, s: float, t: float, first: float, last: float, color: Color) -> void:
	_quad(batch, road_at(s, first, 0.48), road_at(t, last, 0.48),
		road_at(s, first, 0.81), road_at(t, last, 0.81), color, s, t)
	var side := signf(first)
	_strip(batch, s, t, _on_side(absf(first), absf(first) + 0.095, side),
		_on_side(absf(last), absf(last) + 0.095, side), 0.81, color.lightened(0.23))
	if floori(s / 5.0) != floori(t / 5.0):
		_quad(batch, road_at(s, first, -0.035), road_at(t, last, -0.035),
			road_at(s, first, 0.50), road_at(t, last, 0.50), color.darkened(0.26), s, t)


static func _quad(batch: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, color: Color,
		start: float, finish: float) -> void:
	var normal := (c - a).cross(b - a).normalized()
	batch.set_normal(normal)
	batch.set_color(color)
	batch.set_uv(Vector2(0.0, start))
	batch.add_vertex(a)
	batch.set_uv(Vector2(0.0, finish))
	batch.add_vertex(b)
	batch.set_uv(Vector2(1.0, start))
	batch.add_vertex(c)
	batch.set_uv(Vector2(1.0, start))
	batch.add_vertex(c)
	batch.set_uv(Vector2(0.0, finish))
	batch.add_vertex(b)
	batch.set_uv(Vector2(1.0, finish))
	batch.add_vertex(d)


func _finish_surface(label: String, batch: SurfaceTool, material: Material) -> void:
	var mesh := batch.commit()
	if mesh == null or mesh.get_surface_count() == 0:
		return
	var node := MeshInstance3D.new()
	node.name = label
	node.mesh = mesh
	node.material_override = material
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)
