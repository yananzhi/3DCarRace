extends RefCounted

const ASPHALT_SHADER = preload("res://world/tracks/twilight_ridge/twilight_asphalt.gdshader")
const SANDSTONE_SHADER = preload("res://world/tracks/twilight_ridge/twilight_sandstone.gdshader")
const Geology = preload("res://world/drylands/geology.gd")

# Baked together by authoring/relief. Keep the grid order for _ground().
const FLOOR := preload("res://world/tracks/twilight_ridge/assets/relief/floor.res")
const FLOOR_STEP := 6.0
const FLOOR_STRIDE := 154
const FLOOR_ROWS := 115
const Roadside = preload("res://world/tracks/twilight_ridge/twilight_roadside.gd")
const Town = preload("res://world/tracks/twilight_ridge/twilight_town.gd")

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

var _track: Node3D
var _batches: Dictionary = {}
var _random := RandomNumberGenerator.new()
var _ground_points: PackedVector3Array
var _detailed := true


func build(track: Node3D, quality: int = 1) -> void:
	_track = track
	_detailed = quality > 0
	# Resume the layout stream after the original terrain colours.
	_random.state = -748537503257649749
	var sandstone := Geology.material(SANDSTONE_SHADER, quality)
	_build_terrain(sandstone)
	preload("res://world/tracks/twilight_ridge/twilight_ground.gd").build(self, _detailed)
	preload("res://world/tracks/twilight_ridge/twilight_cliffs.gd").build(self, _detailed, sandstone)
	preload("res://world/tracks/twilight_ridge/twilight_flora.gd").build(self, _detailed)
	_build_road()
	_build_safety_furniture()
	_build_race_furniture()
	_build_town()
	preload("res://world/tracks/twilight_ridge/twilight_parked.gd").build(self, _detailed)
	_build_desert()
	_build_arch()
	_flush_batches(sandstone)


func _build_road() -> void:
	var asphalt := _batch("Asphalt")
	var dust := _batch("RoadShoulders")
	var paint := _batch("RoadPaint")
	var curbs := _batch("BendCurbs")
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
				# Cull the other runs independently of the two-sided canyon section.
				var rail := _batch(Roadside.rail_batch(mid))
				Roadside.beam(self, rail, s0, s1, w0 + shoulder0, w1 + shoulder1, side)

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


func _build_terrain(sandstone: ShaderMaterial) -> void:
	_ground_points = FLOOR.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	_landform("DesertFloor", FLOOR)
	var ridges := preload("res://world/tracks/twilight_ridge/assets/relief/ridges.res")
	var mesas := preload("res://world/tracks/twilight_ridge/assets/relief/mesas.res")
	for mesh: ArrayMesh in [ridges, mesas]:
		var material := ShaderMaterial.new()
		material.shader = preload("res://world/tracks/twilight_ridge/twilight_relief.gdshader")
		material.set_shader_parameter("light_map", mesh.surface_get_material(0).albedo_texture)
		material.set_shader_parameter("sun", preload("res://world/tracks/twilight_ridge/twilight_sunset.gd").SUN_DIRECTION.normalized())
		material.set_shader_parameter("sandstone", sandstone.get_shader_parameter("slab"))
		material.set_shader_parameter("mesas", mesh == mesas)
		_landform("DistantMesas" if mesh == mesas else "DistantRidges", mesh, material)


func _landform(label: String, mesh: ArrayMesh, material: Material = null) -> void:
	var instance := MeshInstance3D.new()
	instance.name = label
	instance.mesh = mesh
	instance.material_override = material
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_track.add_child(instance)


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


func _flush_batches(sandstone: ShaderMaterial) -> void:
	var stone := StandardMaterial3D.new()
	stone.vertex_color_use_as_albedo = true
	stone.roughness = 0.89
	stone.cull_mode = BaseMaterial3D.CULL_DISABLED
	var glow := StandardMaterial3D.new()
	glow.vertex_color_use_as_albedo = true
	glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	glow.cull_mode = BaseMaterial3D.CULL_DISABLED
	var metal := ShaderMaterial.new()
	metal.shader = preload("res://world/tracks/twilight_ridge/twilight_rail.gdshader")
	var tar := ShaderMaterial.new()
	tar.shader = ASPHALT_SHADER
	var paint := ShaderMaterial.new()
	paint.shader = preload("res://world/tracks/twilight_ridge/twilight_paint.gdshader")
	var soil := FLOOR.surface_get_material(0).duplicate() as ShaderMaterial
	soil.set_shader_parameter("scree", Geology.Kit.tiled_texture(preload("res://world/drylands/red_dirt_mud_01.jpg")))
	_track.get_node("DesertFloor").material_override = soil
	for mat: ShaderMaterial in [soil, paint, tar]:
		mat.set_shader_parameter("ground_light", preload("res://world/tracks/twilight_ridge/assets/light/ground.png"))
		mat.set_shader_parameter("realtime_shadows", _detailed)
	var plaster := ShaderMaterial.new()
	plaster.shader = preload("res://world/tracks/twilight_ridge/twilight_facades.gdshader")
	var skyline := plaster.duplicate() as ShaderMaterial
	skyline.set_shader_parameter("skyline", true)
	var glazing := plaster.duplicate() as ShaderMaterial
	glazing.set_shader_parameter("glazing", true)
	for batch_name in _batches:
		var surface: SurfaceTool = _batches[batch_name]
		surface.index()
		var instance := MeshInstance3D.new()
		instance.name = batch_name
		instance.mesh = surface.commit()
		# Reserve shadow passes for the structures that cast a readable shadow from the car.
		var is_rail := String(batch_name).begins_with("GuardRails")
		var casts_shadow: bool = _detailed and (is_rail or batch_name in ["RoadsidePosts",
			"TownStructures", "TownPalms", "CanyonCliffs", "SandstoneArch"])
		if not casts_shadow:
			instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if batch_name == "Asphalt":
			instance.material_override = tar
		elif batch_name in ["RoadPaint", "BendCurbs", "TownPaving"]:
			instance.material_override = paint
		elif batch_name in ["RoadShoulders", "GradedRoadbed"]:
			instance.material_override = soil
		elif batch_name == "LightsAndReflectors":
			instance.material_override = glow
		elif is_rail:
			instance.material_override = metal
		elif batch_name == "TownStructures":
			instance.material_override = plaster
		elif batch_name == "TownSkyline":
			instance.material_override = skyline
		elif batch_name in ["TownWindows", "TownLitWindows"]:
			instance.material_override = glazing
		elif batch_name in ["CanyonCliffs", "SandstoneArch"] or String(batch_name).begins_with("RoadsideRocks"):
			instance.material_override = sandstone
		else:
			instance.material_override = stone
		if String(batch_name).begins_with("RoadsideRocks") or String(batch_name).begins_with("DesertPlants"):
			instance.visibility_range_end = 225.0 if _detailed else 170.0
			instance.visibility_range_end_margin = 18.0
		_track.add_child(instance)
	_batches.clear()


func _build_safety_furniture() -> void:
	var posts := _batch("RoadsidePosts")
	Roadside.build(self, _detailed)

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
	label.visibility_range_end = 190.0 if _detailed else 145.0
	label.visibility_range_end_margin = 10.0
	var forward: Vector3 = _track.forward_at(distance)
	label.transform = Transform3D(Basis.looking_at(forward, Vector3.UP), point)
	_track.add_child(label)


func _build_town() -> void:
	var structure := _batch("TownStructures")
	var trees := _batch("TownPalms")
	preload("res://world/tracks/twilight_ridge/twilight_fuel.gd").build(self, _detailed)
	for plot: Vector4 in [
			Vector4(-211, -1, 1, 15), Vector4(-174, -1, 0, 20), Vector4(-165, 1, 2, 16),
			Vector4(-135, -1, 2, 13), Vector4(-126, 1, 1, 18), Vector4(-102, -1, 1, 14),
			Vector4(-78, 1, 0, 20), Vector4(-58, -1, 2, 17), Vector4(-35, 1, 1, 17),
			Vector4(-24, -1, 0, 23), Vector4(19, -1, 1, 17), Vector4(57, -1, 2, 18),
			Vector4(62, 1, 0, 19), Vector4(91, -1, 0, 18), Vector4(106, 1, 2, 16)]:
		var style := int(plot.z)
		var height := 9.4 if style == 0 else 4.15 + fposmod(plot.x * 0.79, 2.25)
		Town.build_plot(self, plot.x, plot.y, style, plot.w, height)
	for i in 11:
		var tree_distance := -202.0 + float(i) * 31.2
		var tree_edge: float = _track.half_width_at(tree_distance) + _track.shoulder_width_at(tree_distance)
		var side := -1.0 if i % 3 != 2 else 1.0
		_palm(trees, _at(tree_distance, (tree_edge + 1.85) * side, -0.24), _random.randf_range(4.6, 6.7))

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
		Town.build_skyline(self, base, size, color, index)
		# Windows now live in the material. Keep the original layout RNG sequence.
		for floor_index in range(2, floori(size.y / 3.5)):
			if (floor_index + index) % 3 != 0 and _random.randf() > 0.6:
				_random.randf_range(-2.5, 2.5)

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
	# Resume the original roadside sequence after the old horizon meshes.
	_random.state = -9095864200220830121
	var cliffs := _batch("CanyonCliffs")
	# A discontinuous escarpment behind the north loop breaks up the smooth dune crest.
	# Its overlapping tilted slabs leave open saddles between the three headlands.
	var rim_rng := RandomNumberGenerator.new()
	rim_rng.seed = 47113
	var saved_state := _random.state
	for headland in [Vector2(-240, -357), Vector2(-22, -389), Vector2(218, -428)]:
		var width: float = rim_rng.randf_range(25, 36)
		for j in 8:
			var shelf := Vector3(headland.x + (j - 3.5) * 12.0, 0, headland.y + sin(j * 0.7) * 9.0)
			var height := 9.0 + 23.0 * sin((j + 1) * PI / 10.0)
			var size := Vector3(width * rim_rng.randf_range(0.56, 1.12), height, width * 0.65)
			var shade := Color("#835e60").lerp(Color("#9b716c"), rim_rng.randf())
			_mesa(cliffs, _ground(shelf, -2.0), size, shade, 11, 3 if j < 5 else 1)
	_random.state = saved_state

	# The surrounding formations sit outside the escape shoulder and follow the back of the canyon.
	for i in 28:
		var distance := 418.0 + i * 13.6
		var side := -1.0 if i % 5 != 1 else 1.0
		var radius := _random.randf_range(4.9, 12.2)
		var edge: float = _track.half_width_at(distance) + _track.shoulder_width_at(distance)
		var lateral := (edge + radius * 1.55 + _random.randf_range(1.8, 8.5)) * side
		var location := _ground(_at(distance, lateral), -0.45)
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
			var lateral: float = (edge + radius * 1.5 + _random.randf_range(1.2, 16.0)) * corner.y
			var shade := Color("#97685c").lerp(Color("#b7826b"), _random.randf())
			_mesa(cliffs, _at(distance, lateral, -0.35),
				Vector3(radius * 1.1, _random.randf_range(4.0, 12.0), radius * 0.9), shade, 9)

	# Jointed fins on the pass and a group of capped spires overlooking the return straight.
	for i in 7:
		var s := 814.0 + i * 10.0
		_mesa(cliffs, _ground(_at(s, -41.0 - i * 1.6), -0.8),
			Vector3(3.0 + i * 0.44, 10.0 + 9.0 * sin(i * 0.44), 10.0), Color("#aa725e"), 11, 1)
	for i in 5:
		var s := 1180.0 + i * 10.0
		_mesa(cliffs, _ground(_at(s, 47.0 + 6.0 * sin(i * 1.7)), -0.7),
			Vector3(5.8, 11.0 + 11.0 * absf(sin(i * 1.2)), 5.0), Color("#b8856a"), 12, 2)

	var distance := 136.0
	while distance < 1482.0:
		# Each short stretch can be frustum-culled independently around the switchbacks.
		var sector := floori((distance - 136.0) / 110.0)
		var suffix := "" if sector == 0 else str(sector)
		var rocks := _batch("RoadsideRocks" + suffix)
		var plants := _batch("DesertPlants" + suffix)
		for side in [-1.0, 1.0]:
			var edge: float = _track.half_width_at(distance) + _track.shoulder_width_at(distance)
			var location := _ground(_at(distance, side * (edge + _random.randf_range(5.5, 16.0))))
			var geology := distance > 408.0 and distance < 835.0
			var size := _random.randf_range(0.62, 1.5)
			if _random.randf() < (0.75 if geology else 0.28):
				for j in _random.randi_range(3, 8):
					var r := size * (1.35 if j == 0 else _random.randf_range(0.13, 0.66))
					var stone := _ground(location + Vector3(_random.randf_range(-3, 3), 0, _random.randf_range(-3, 3)), -0.12 * r)
					_mesa(rocks, stone, Vector3(r * 1.3, r * _random.randf_range(0.38, 1.02), r),
						Color("#ac806d").lerp(Color("#685257"), _random.randf()), 6 + j % 3)
			else:
				var species := _random.randf()
				if species < (0.48 if distance < 408.0 else 0.21):
					_saguaro(plants, location, size * _random.randf_range(2.6, 4.6))
				elif species < 0.65:
					_prickly_pear(plants, location, size)
				else:
					_barrel(plants, location, size * 0.45)
				for j in _random.randi_range(2, 5):
					var rosette := _ground(location + Vector3(_random.randf_range(-3.5, 3.5), 0, _random.randf_range(-3.5, 3.5)))
					_scrub(plants, rosette, size * _random.randf_range(0.35, 0.90))
		distance += _random.randf_range(7.5, 15.5)


func _ground(point: Vector3, sink: float = -0.035) -> Vector3:
	# Use the actual triangle under the instance, including relief on the far shoulder.
	var grid := (point - _ground_points[0]) / FLOOR_STEP
	var x := clampf(grid.x, 0.0, FLOOR_STRIDE - 1.0)
	var z := clampf(grid.z, 0.0, FLOOR_ROWS - 1.0)
	var ix := mini(floori(x), FLOOR_STRIDE - 2)
	var iz := mini(floori(z), FLOOR_ROWS - 2)
	var i := iz * FLOOR_STRIDE + ix
	var u := x - ix
	var v := z - iz
	var b := _ground_points[i + 1].y
	var c := _ground_points[i + FLOOR_STRIDE].y
	if u + v < 1.0:
		point.y = _ground_points[i].y * (1.0 - u - v) + b * u + c * v
	else:
		var d := _ground_points[i + FLOOR_STRIDE + 1].y
		point.y = d * (u + v - 1.0) + b * (1.0 - v) + c * (1.0 - u)
	point.y += sink
	return point


func _build_arch() -> void:
	# The arch is off the road and frames one side of the dry lake as drivers enter the desert.
	var overlook := 257.0
	var bank := _road_basis(overlook)
	_stone_arch(_batch("SandstoneArch"), _at(overlook, 62.0, -1.0), bank.z, 38.0, 24.0)


func _stone_arch(surface: SurfaceTool, center: Vector3, across: Vector3, span: float, height: float) -> void:
	var depth := across.cross(Vector3.UP)
	var rings: Array[PackedVector3Array] = []
	var face := Color("#b67d60")
	# Outer skyline and inner opening of a breached sandstone fin, in metres.
	# The resistant top bed bridges two unequal shoulders; it isn't a bent tube.
	var section := [
		Vector4(-26, -3, -12, -3), Vector4(-25, 7, -11, 5), Vector4(-23, 9, -12, 9),
		Vector4(-22, 16, -10, 13), Vector4(-18, 18, -9, 14), Vector4(-17, 24, -8, 17),
		Vector4(-14, 25, -6, 18), Vector4(-13, 27, -5, 20), Vector4(-9, 26.7, -3, 20.6),
		Vector4(-8, 25.5, -2, 21), Vector4(-3, 25.8, 1, 21.8), Vector4(1, 25, 3, 21.6),
		Vector4(5, 25.3, 6, 21.3), Vector4(6, 24.8, 7, 20), Vector4(11, 25.7, 9, 19),
		Vector4(15, 24.5, 10, 17), Vector4(16, 21, 13, 15), Vector4(20, 20, 12, 12),
		Vector4(22, 15, 14, 9), Vector4(22, 12, 13, 6), Vector4(26, 9, 12, 2),
		Vector4(28, -3, 11, -3),
	]
	for i in section.size():
		var cut: Vector4 = section[i]
		var lower := center + across * cut.z * span / 38.0 + Vector3.UP * cut.w * height / 24.0
		var upper := center + across * cut.x * span / 38.0 + Vector3.UP * cut.y * height / 24.0
		var shift := 1.7 * sin(i * 0.32) + 0.32 * sin(i * 3.71)
		var width := 6.1 - 3.4 * smoothstep(3.0, 22.0, cut.w) + 0.56 * sin(i * 1.62)
		var ring := PackedVector3Array()
		for v in [Vector2(1, -0.64), Vector2(1, 0.71), Vector2(.89, 1.04), Vector2(.74, .96),
				Vector2(.67, 1.08), Vector2(.19, .94), Vector2(0, .62), Vector2(0, -.49),
				Vector2(.16, -.92), Vector2(.66, -1.08), Vector2(.76, -.91), Vector2(.88, -1.0)]:
			ring.append(lower.lerp(upper, v.x) + depth * (shift + width * v.y))
		rings.append(ring)
	for i in range(rings.size() - 1):
		for j in rings[i].size():
			var next := (j + 1) % rings[i].size()
			var shade := 0.28 if j in [3, 9] else 0.18 if j in [5, 6, 7] else 0.0
			_rock_panel(surface, rings[i][j], rings[i + 1][j], rings[i][next],
				rings[i + 1][next], face.darkened(shade), face.darkened(shade))
	for bank in [-1.0, 1.0]:
		var toe: Vector3 = center + across * span * 0.54 * bank
		for j in 4:
			var foot := _ground(toe + depth * (j - 1.5) * 3.4 + across * bank * j * 1.8, -0.7)
			_mesa(surface, foot, Vector3(6.7, height * (0.58 - j * 0.09), 5.9), face, 10, 1)


func _mesa(surface: SurfaceTool, base: Vector3, scale: Vector3, color: Color, facets: int, form: int = -1) -> void:
	# Sparse, irregular profiles are shared between the sandstone cliffs and small shoulder rocks.
	var radii := PackedFloat32Array()
	var wobble := PackedFloat32Array()
	for i in facets:
		radii.append(_random.randf_range(0.78, 1.17))
		wobble.append(_random.randf_range(-0.11, 0.10))
	var rotation := _random.randf_range(0.0, TAU)
	var is_cliff := scale.y > 3.3
	var jointed := is_cliff and scale.x < 25.0
	var lean := Vector3(cos(rotation), 0.0, sin(rotation)) * 0.16
	var levels := [
		Vector2(1.0, 0.0), Vector2(0.84, 0.24), Vector2(0.63, 0.38),
		Vector2(0.69, 0.44), Vector2(0.67, 0.69), Vector2(0.48, 0.78), Vector2(0.42, 1.0),
	] if is_cliff else [Vector2(.96, -.16), Vector2(1.04, .41), Vector2(.68, .91)]
	if is_cliff:
		if form == -1:
			form = _random.randi_range(0, 3)
		if form == 1: # Fins split along nearly vertical joints.
			levels = [Vector2(1, 0), Vector2(.83, .22), Vector2(.66, .38), Vector2(.64, .79), Vector2(.51, .98), Vector2(.34, 1)]
		elif form == 2: # A resistant slab protects the narrower column underneath.
			levels = [Vector2(1, 0), Vector2(.71, .24), Vector2(.51, .44), Vector2(.48, .74), Vector2(.60, .79), Vector2(.58, .91), Vector2(.48, 1)]
		elif form == 3:
			levels = [Vector2(1, 0), Vector2(.94, .18), Vector2(.77, .31), Vector2(.80, .39), Vector2(.79, .82), Vector2(.86, .86), Vector2(.78, .97), Vector2(.64, 1)]
	var rings: Array[PackedVector3Array] = []
	for ring_index in levels.size():
		var level: Vector2 = levels[ring_index]
		var ring := PackedVector3Array()
		var drift := lean * level.y
		for point in facets:
			var angle := TAU * float(point) / float(facets) + rotation
			var radius := radii[point] * level.x * _random.randf_range(0.94, 1.06)
			var y := level.y + wobble[point] * smoothstep(0.0, 0.32, level.y)
			var ray := Vector3(cos(angle), 0, sin(angle))
			var fault := sin(angle * 2.0 + rotation)
			if is_cliff:
				# Bedding dips across the whole face. Individual spalls run vertically
				# through several ledges, but die away in the rubble at the foot.
				var chip := smoothstep(0.32, 0.93, sin(angle * 3.0 - rotation))
				radius *= 1.0 - (0.08 + 0.08 * fault) * sin(PI * level.y)
				radius *= 1.0 - chip * 0.26 * smoothstep(0.12, 0.39, level.y)
				y += (0.09 * fault - 0.11 * chip) * level.y
			else:
				# Broken slabs tilt as a unit instead of tapering to a little cone.
				y += 0.19 * sin(angle + rotation) * level.y
			var vertex := base + (ray * radius + Vector3.UP * y + drift) * scale
			if is_cliff and ring_index == 0:
				vertex.y = minf(vertex.y, _ground(vertex, -0.3).y)
			ring.append(vertex)
		if is_cliff and ring_index == 0:
			_seat_cliff(ring)
		rings.append(ring)
	for ring in range(rings.size() - 1):
		for point in facets:
			var next := (point + 1) % facets
			var undercut: bool = levels[ring + 1].x > levels[ring].x + 0.04 and is_cliff
			var shade := (0.22 if undercut else 0.04) + wobble[point] * 0.33
			var tone := color.darkened(shade)
			var a := rings[ring][point]
			var b := rings[ring][next]
			var c := rings[ring + 1][point]
			var d := rings[ring + 1][next]
			var contrast := tone.darkened(_random.randf_range(0.0, 0.065))
			if jointed and (point + int(rotation * 2.0)) % 3 == 0:
				# Expose two lips and a dark fault plane, with one side set back.
				var t := 0.48 + wobble[point]
				var radial := rotation + TAU * (point + t) / float(facets)
				var gouge := Vector3(-cos(radial), 0.0, -sin(radial)) * minf(scale.x, scale.z)
				var foot := gouge * _joint_depth(levels[ring].y)
				var head := gouge * _joint_depth(levels[ring + 1].y)
				var left := a.lerp(b, t - 0.12) - foot * 0.04
				var right := a.lerp(b, t + 0.11) + foot * 0.18
				var lip := c.lerp(d, t - 0.12) - head * 0.04
				var notch := c.lerp(d, t + 0.11) + head * 0.18
				var dark := tone.darkened(0.39)
				_rock_panel(surface, a, left, c, lip, tone, tone)
				_rock_panel(surface, left, right, lip, notch, tone, dark)
				_rock_panel(surface, right, b, notch, d, dark, contrast)
			else:
				_rock_panel(surface, a, b, c, d, tone, contrast)
	for point in facets:
		var top := base + (lean + Vector3.UP * 0.99) * scale
		var color_top := color.lightened(0.05)
		var outer := rings[rings.size() - 1]
		_tri_colored(surface, outer[point], outer[(point + 1) % facets], top,
			color_top, color_top, color_top)


# A wide ledge can bridge a gully even with both corners underground. Lower
# only the skirt, leaving the crest and all the overlying beds in place.
func _seat_cliff(ring: PackedVector3Array) -> void:
	for i in ring.size():
		var j := (i + 1) % ring.size()
		var a := (ring[i] - _ground_points[0]) / FLOOR_STEP
		var b := (ring[j] - _ground_points[0]) / FLOOR_STEP
		var gap := 0.0
		# The gap is linear between crossings of x, z or x+z grid lines.
		for axis: Vector3 in [Vector3.RIGHT, Vector3.BACK, Vector3(1, 0, 1)]:
			var start := a.dot(axis)
			var end := b.dot(axis)
			for k in range(floori(minf(start, end)) + 1, ceili(maxf(start, end))):
				var point := ring[i].lerp(ring[j], inverse_lerp(start, end, k))
				gap = maxf(gap, point.y - _ground(point, -0.3).y)
		ring[i].y -= gap
		ring[j].y -= gap


# Blend across the triangulation diagonal but keep the real fracture edges sharp.
func _rock_panel(surface: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3,
		left: Color, right: Color) -> void:
	var lower := (d - a).cross(b - a).normalized()
	var upper := (c - a).cross(d - a).normalized()
	var shared := (lower + upper).normalized()
	_vertex(surface, a, shared, left)
	_vertex(surface, b, lower, right)
	_vertex(surface, d, shared, right)
	_vertex(surface, a, shared, left)
	_vertex(surface, d, shared, right)
	_vertex(surface, c, upper, left)


func _joint_depth(y: float) -> float:
	return smoothstep(0.0, 0.42, y) * (1.0 - smoothstep(0.82, 1.0, y))


func _saguaro(surface: SurfaceTool, base: Vector3, height: float) -> void:
	var green := Color("#486452").lerp(Color("#8e9d67"), _random.randf() * 0.76)
	var radius := height * _random.randf_range(0.044, 0.064)
	var lean := Vector3(_random.randf_range(-0.22, 0.22), 0, _random.randf_range(-0.14, 0.14))
	var top := base + Vector3.UP * height + lean
	_ribbed(surface, [base - Vector3.UP * 0.08, base.lerp(top, 0.12), base.lerp(top, 0.52),
		top - Vector3.UP * radius, top - Vector3.UP * radius * 0.29, top],
		[radius * 0.74, radius * 0.95, radius, radius * 0.83, radius * 0.62, radius * 0.19], green, true)
	var heading := _random.randf_range(0, TAU)
	for i in _random.randi_range(1, 4):
		var angle := heading + i * 2.4
		var out := Vector3(cos(angle), 0, sin(angle))
		var start := base.lerp(top, _random.randf_range(0.29, 0.64))
		var reach := height * _random.randf_range(0.135, 0.23)
		var rise := height * _random.randf_range(0.22, 0.43)
		var upright := start + out * reach + Vector3.UP * reach * 0.62
		var tip := start + out * (reach + 0.4 * radius * sin(angle)) + Vector3.UP * rise
		var r := radius * (0.62 + 0.09 * cos(angle))
		var branch := [start + out * radius * 0.47, start + out * reach * 0.58,
			start + out * reach * 0.89 + Vector3.UP * reach * 0.22, upright,
			tip - Vector3.UP * r, tip - Vector3.UP * r * 0.25, tip]
		_ribbed(surface, branch, [r * 0.79, r, r * 1.07, r, r * 0.89, r * 0.64, r * 0.18], green)


func _ribbed(surface: SurfaceTool, path: Array, radii: Array, green: Color, trunk := false) -> void:
	var last := PackedVector3Array()
	var axis: Vector3 = path[1] - path[0]
	var reference := Vector3.FORWARD if absf(axis.normalized().dot(Vector3.FORWARD)) < 0.86 else Vector3.RIGHT
	var previous_normal := axis.cross(reference).normalized()
	var sides := (20 if trunk else 14) if _detailed else 10
	var previous := Color("#796044") if trunk else green.darkened(0.38)
	for j in path.size():
		var tangent: Vector3 = (path[mini(j + 1, path.size() - 1)] - path[maxi(j - 1, 0)]).normalized()
		var side := (previous_normal - tangent * tangent.dot(previous_normal)).normalized()
		previous_normal = side
		var other := tangent.cross(side)
		var ring := PackedVector3Array()
		for k in sides:
			var a := TAU * k / float(sides)
			ring.append(path[j] + (side * cos(a) + other * sin(a)) * radii[j] * (0.91 if k % 2 else 1.0))
		var growth := float(j) / float(path.size() - 1)
		var pigment := green.lerp(Color("#b4b475"), pow(growth, 3.0) * 0.53)
		if trunk and j == 1:
			pigment = green.lerp(Color("#846544"), 0.51)
		if j > 0:
			var old_groove := previous.darkened(0.26)
			var groove := pigment.darkened(0.26)
			for k in sides:
				var n := (k + 1) % sides
				var a := old_groove if n % 2 else previous
				var b := old_groove if k % 2 else previous
				var c := groove if n % 2 else pigment
				var d := groove if k % 2 else pigment
				_tri_colored(surface, last[n], last[k], ring[n], a, b, c)
				_tri_colored(surface, ring[n], last[k], ring[k], c, b, d)
		last = ring
		previous = pigment
	for k in sides:
		_tri_colored(surface, last[(k + 1) % sides], last[k], path.back(), previous, previous, previous)


func _barrel(surface: SurfaceTool, base: Vector3, radius: float) -> void:
	var up := Vector3.UP * radius
	_ribbed(surface, [base, base + up * 0.43, base + up * 1.1, base + up * 1.53, base + up * 1.63],
		[radius * 0.62, radius * 0.97, radius, radius * 0.65, radius * 0.13], Color("#81915b"))
	for j in 5:
		var a := j * TAU / 5.0
		var bloom := base + up * 1.55 + Vector3(cos(a), 0, sin(a)) * radius * 0.36
		_stem(surface, bloom, bloom + up * 0.19, radius * 0.11, radius * 0.06, Color("#c78e4d"), 5)


func _prickly_pear(surface: SurfaceTool, base: Vector3, size: float) -> void:
	var phase := _random.randf_range(0, TAU)
	for j in _random.randi_range(4, 7):
		var a := phase + j * 2.4
		var direction := Vector3(cos(a), 0, sin(a))
		var stem := base + direction * size * 0.12
		var green := Color("#66826b").lerp(Color("#8b9a71"), _random.randf())
		for k in _random.randi_range(2, 4):
			var length := size * _random.randf_range(0.36, 0.59)
			var tip := stem + (direction * _random.randf_range(0.22, 0.81) + Vector3.UP) * length
			var axis := (tip - stem).normalized()
			var wide := axis.cross(direction.rotated(Vector3.UP, 0.74 + 0.52 * sin(a + k * 1.77))).normalized()
			var thin := axis.cross(wide)
			var middle := stem.lerp(tip, 0.54)
			var ridge := middle + thin * length * 0.09
			var back := middle - thin * length * 0.09
			var sides := 12 if _detailed else 8
			for n in sides:
				var angle := TAU * n / float(sides)
				var end := angle + TAU / float(sides)
				var x := middle + (axis * cos(angle) * 0.54 + wide * sin(angle) * 0.34) * length
				var y := middle + (axis * cos(end) * 0.54 + wide * sin(end) * 0.34) * length
				var rim_x := green.lerp(Color("#c6b677"), 0.18 + 0.16 * cos(angle))
				var rim_y := green.lerp(Color("#c6b677"), 0.18 + 0.16 * cos(end))
				_tri_colored(surface, x, y, ridge, rim_x, rim_y, green.darkened(0.07))
				_tri_colored(surface, y, x, back, rim_y, rim_x, green.darkened(0.12))
			stem = tip
		if j % 3 == 0:
			_stem(surface, stem, stem + Vector3.UP * size * 0.14, size * 0.08, size * 0.065, Color("#a85256"), 7)


func _scrub(surface: SurfaceTool, base: Vector3, radius: float) -> void:
	var color := Color("#697a65").lerp(Color("#a29765"), _random.randf())
	var phase := _random.randf_range(0, TAU)
	for i in (14 if _detailed else 8):
		var a := phase + i * 2.4
		var direction := Vector3(cos(a), 0, sin(a))
		var side := direction.cross(Vector3.UP)
		var inner := i > (8 if _detailed else 4)
		var tip := base + (direction * (0.44 if inner else 0.98) + Vector3.UP * (1.24 if inner else 0.46)) * radius
		var middle := base.lerp(tip, 0.48) + Vector3.UP * radius * 0.13
		var rib := middle + Vector3.UP * radius * 0.062
		var width := side * radius * 0.092
		_quad(surface, base, middle - width, rib, tip, color)
		_quad(surface, base, rib, middle + width, tip, color.darkened(0.17))
