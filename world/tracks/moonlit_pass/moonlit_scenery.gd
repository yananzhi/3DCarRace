extends RefCounted

const SKY := preload("res://world/tracks/moonlit_pass/moonlit_sky.gdshader")
const ASPHALT := preload("res://world/tracks/moonlit_pass/road_surface.gdshader")
const REFLECTOR := preload("res://world/tracks/moonlit_pass/reflector.gdshader")
const HILLSIDE := preload("res://world/tracks/moonlit_pass/hillside.gdshader")
const GRAIN := preload("res://world/tracks/moonlit_pass/hillside_grain.png")
const FOREST := preload("res://world/tracks/moonlit_pass/forest_atlas.png")
const MARK_FONT := preload("res://art/fonts/BarlowCondensed-BoldItalic.ttf")
const GROUND_ORIGIN := Vector2(-616.0, -624.0)
const GROUND_STEP := 8.5
const COLUMNS := 142
const ROWS := 137

var _track: RaceTrack
var _switchbacks: Array[float]
var _tight_bends: Array[float]
var _random := RandomNumberGenerator.new()
var _noise := FastNoiseLite.new()
var _heights := PackedFloat32Array()
var _verge_distances := PackedFloat32Array()
var _road_material: ShaderMaterial
var _reflective: ShaderMaterial
var _earth: StandardMaterial3D
var _ground: ShaderMaterial
var _steel: StandardMaterial3D
var _foliage: StandardMaterial3D


func build(track: RaceTrack, quality: int, switchbacks: Array[float], tight_bends: Array[float]) -> void:
	_track = track
	_switchbacks = switchbacks
	_tight_bends = tight_bends
	_random.seed = 380176
	_noise.seed = 1768
	_noise.frequency = 0.012
	_noise.fractal_octaves = 3
	_road_material = ShaderMaterial.new()
	_road_material.shader = ASPHALT
	_reflective = ShaderMaterial.new()
	_reflective.shader = REFLECTOR
	_earth = _colored(0.97)
	_ground = ShaderMaterial.new()
	_ground.shader = HILLSIDE
	_ground.set_shader_parameter("grain", GRAIN)
	_steel = _colored(0.55, true)
	_steel.metallic = 0.20
	_foliage = _colored(0.98, true)
	_foliage.albedo_texture = FOREST
	_foliage.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	_foliage.alpha_scissor_threshold = 0.42
	_build_environment(quality)
	_build_ground()
	_build_road()
	_build_forest(quality)
	_build_markers()
	_build_start()


func _build_environment(quality: int) -> void:
	var material := ShaderMaterial.new()
	material.shader = SKY
	var sky := Sky.new()
	sky.sky_material = material
	var env := Environment.new()
	env.sky = sky
	env.background_mode = Environment.BG_SKY
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("#a6bdea")
	env.ambient_light_energy = 0.30
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.fog_enabled = true
	env.fog_light_color = Color("#1e2842")
	env.fog_density = 0.0020
	env.fog_sky_affect = 0.07
	var world := WorldEnvironment.new()
	world.environment = env
	_track.add_child(world)
	var moon := DirectionalLight3D.new()
	moon.rotation_degrees = Vector3(-32.0, 33.0, 0.0)
	moon.light_color = Color("#bacffc")
	moon.light_energy = 0.34
	moon.shadow_enabled = quality > 0
	moon.directional_shadow_max_distance = 85.0
	moon.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	_track.add_child(moon)
	_build_horizon()


func _build_horizon() -> void:
	for layer in 3:
		var ridge := _surface()
		var radius := 720.0 + 290.0 * float(layer)
		var color := [Color("#1a2337"), Color("#242e47"), Color("#303a51")][layer] as Color
		var distant := _colored(1.0, true)
		distant.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		for i in 96:
			var a := TAU * float(i) / 96.0
			var b := TAU * float(i + 1) / 96.0
			var va := Vector3(cos(a) * radius, -34.0, sin(a) * radius)
			var vb := Vector3(cos(b) * radius, -34.0, sin(b) * radius)
			var ha := _ridge_height(a, layer)
			var hb := _ridge_height(b, layer)
			_quad(ridge, va, vb, va + Vector3.UP * ha, vb + Vector3.UP * hb, color)
		_mesh("DistantRidge%d" % layer, ridge, distant)


func _ridge_height(angle: float, layer: int) -> float:
	return 111.0 + float(layer) * 42.0 + 45.0 * sin(angle * 5.0 + float(layer) * 1.6) \
		+ 22.0 * sin(angle * 9.0) + 16.0 * sin(angle * 19.0 - float(layer))


func _build_ground() -> void:
	var cells := ROWS * COLUMNS
	_heights.resize(cells)
	_verge_distances.resize(cells)
	var center_distances_squared := PackedFloat32Array()
	center_distances_squared.resize(cells)
	center_distances_squared.fill(INF)
	var road_height := PackedFloat32Array()
	road_height.resize(cells)
	var road_extent := PackedFloat32Array()
	road_extent.resize(cells)
	# Carry the width of the nearest road sample through to the terrain cut.
	for meter in range(0, ceili(_track.length), 4):
		var station := float(meter)
		var point := _track.position_at(station)
		var extent := _track.half_width_at(station) + _track.shoulder_width_at(station)
		var p := Vector2(point.x, point.z)
		var cell := Vector2i(((p - GROUND_ORIGIN) / GROUND_STEP).round())
		for z in range(maxi(cell.y - 7, 0), mini(cell.y + 8, ROWS)):
			for x in range(maxi(cell.x - 7, 0), mini(cell.x + 8, COLUMNS)):
				var index := z * COLUMNS + x
				var square := p.distance_squared_to(_ground_xz(x, z))
				if square < center_distances_squared[index]:
					center_distances_squared[index] = square
					road_height[index] = point.y
					road_extent[index] = extent
	for z in ROWS:
		for x in COLUMNS:
			var index := z * COLUMNS + x
			var p := _ground_xz(x, z)
			var north := 1.0 - smoothstep(-460.0, 275.0, p.y)
			var height := 4.0 + 74.0 * north + 22.0 * _noise.get_noise_2d(p.x, p.y)
			height += 55.0 * _hill(p, Vector2(-505.0, -280.0), 175.0)
			height += 44.0 * _hill(p, Vector2(45.0, -515.0), 150.0)
			height += 30.0 * _hill(p, Vector2(470.0, -237.0), 144.0)
			height -= 37.0 * _hill(p, Vector2(109.0, -105.0), 185.0)
			height -= 17.0 * _hill(p, Vector2(-80.0, 127.0), 133.0)
			var gap := sqrt(center_distances_squared[index]) - road_extent[index]
			_verge_distances[index] = minf(gap, 80.0)
			_heights[index] = lerpf(road_height[index] - 0.75, height, smoothstep(4.8, 35.3, gap))
	const TERRAIN_CHUNK := 24
	for start_z in range(0, ROWS - 1, TERRAIN_CHUNK):
		for start_x in range(0, COLUMNS - 1, TERRAIN_CHUNK):
			var batch := _surface()
			for z in range(start_z, mini(start_z + TERRAIN_CHUNK, ROWS - 1)):
				for x in range(start_x, mini(start_x + TERRAIN_CHUNK, COLUMNS - 1)):
					for offset: Vector2i in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(0, 1), Vector2i(0, 1), Vector2i(1, 0), Vector2i(1, 1)]:
						_ground_vertex(batch, x + offset.x, z + offset.y)
			_mesh("Hillside", batch, _ground)


func _hill(point: Vector2, center: Vector2, radius: float) -> float:
	return exp(-point.distance_squared_to(center) / (radius * radius))


func _ground_xz(x: int, z: int) -> Vector2:
	return GROUND_ORIGIN + Vector2(x, z) * GROUND_STEP


func _ground_vertex(batch: SurfaceTool, x: int, z: int) -> void:
	var p := _ground_xz(x, z)
	var index := z * COLUMNS + x
	var dx := _heights[z * COLUMNS + mini(x + 1, COLUMNS - 1)] - _heights[z * COLUMNS + maxi(x - 1, 0)]
	var dz := _heights[mini(z + 1, ROWS - 1) * COLUMNS + x] - _heights[maxi(z - 1, 0) * COLUMNS + x]
	var normal := Vector3(-dx, GROUND_STEP * 2.0, -dz).normalized()
	var mottled := _noise.get_noise_2d(p.x * 2.1, p.y * 2.1) * 0.5 + 0.5
	var grassy := Color("#434637").lerp(Color("#5c6047"), mottled)
	var cliff := Color("#69656a").lerp(Color("#888177"), mottled)
	var color := grassy.lerp(cliff, 1.0 - smoothstep(0.68, 0.96, normal.y))
	_vertex(batch, Vector3(p.x, _heights[index], p.y), normal, color)


func _ground_at(point: Vector2, field: PackedFloat32Array) -> float:
	var q := (point - GROUND_ORIGIN) / GROUND_STEP
	var x := clampi(floori(q.x), 0, COLUMNS - 2)
	var z := clampi(floori(q.y), 0, ROWS - 2)
	var u := clampf(q.x - float(x), 0.0, 1.0)
	var v := clampf(q.y - float(z), 0.0, 1.0)
	var index := z * COLUMNS + x
	var a := field[index]
	var b := field[index + 1]
	var c := field[index + COLUMNS]
	var d := field[index + COLUMNS + 1]
	if u + v <= 1.0:
		return a * (1.0 - u - v) + b * u + c * v
	return d * (u + v - 1.0) + b * (1.0 - v) + c * (1.0 - u)


func _build_road() -> void:
	const BATCH_LENGTH := 125.0
	for chunk in ceili(_track.length / BATCH_LENGTH):
		var start := float(chunk) * BATCH_LENGTH
		var finish := minf(start + BATCH_LENGTH, _track.length)
		var road := _surface()
		var margin := _surface()
		var lines := _surface()
		var steel := _surface()
		var eyes := _surface()
		var count := ceili((finish - start) / 1.55)
		for step in count:
			var s := lerpf(start, finish, float(step) / float(count))
			var t := lerpf(start, finish, float(step + 1) / float(count))
			var width_s := _track.half_width_at(s)
			var width_t := _track.half_width_at(t)
			_flat_strip(road, s, t, -width_s, width_s, -width_t, width_t, 0.0, Color.WHITE)
			var hill := Color("#56584a").lerp(Color("#777068"), 0.5 + 0.5 * sin(s * 0.046))
			for side: float in [-1.0, 1.0]:
				_shoulder(margin, s, t, side, width_s, width_t, hill)
				var a := side * (width_s - 0.19)
				var b := side * (width_t - 0.19)
				_flat_strip(lines, s, t, a - 0.056, a + 0.056, b - 0.056, b + 0.056, 0.018, Color("#c1c9c6"))
				if _has_rail((s + t) * 0.5, side):
					_rail(steel, s, t, side)
			if fposmod((s + t) * 0.5, 11.0) < 6.4 or _near_hairpin(s, 50.0):
				_flat_strip(lines, s, t, -0.066, 0.066, -0.066, 0.066, 0.02, Color("#c5a165"))
		for post in range(ceili(start / 4.0), ceili(finish / 4.0)):
			var s := float(post) * 4.0
			var heading := _frame(s)
			var edge := _track.half_width_at(s) + _track.shoulder_width_at(s)
			for side: float in [-1.0, 1.0]:
				if _has_rail(s, side):
					_box(steel, _at(s, side * edge, 0.26), heading, Vector3(0.12, 0.84, 0.13), Color("#858c94"))
					if post % 2 == 0:
						_box(eyes, _at(s, side * (edge - 0.1), 0.61), heading, Vector3(0.09, 0.095, 0.19),
							Color("#f4ba61") if side > 0.0 else Color("#dcf1f3"))
		_mesh("Asphalt", road, _road_material)
		_mesh("RoadCut", margin, _earth)
		_mesh("RoadPaint", lines, _reflective)
		_mesh("Guardrail", steel, _steel)
		_mesh("RoadReflectors", eyes, _reflective)


func _shoulder(batch: SurfaceTool, s: float, t: float, side: float, width_s: float, width_t: float, hill: Color) -> void:
	var edge_s := width_s + _track.shoulder_width_at(s)
	var edge_t := width_t + _track.shoulder_width_at(t)
	_side_strip(batch, s, t, side, Vector2(width_s, edge_s), Vector2(width_t, edge_t),
		Vector2(0.0, -0.035), Vector2(0.0, -0.035), hill)
	var ditch_s := edge_s + 0.69
	var ditch_t := edge_t + 0.69
	_side_strip(batch, s, t, side, Vector2(edge_s, ditch_s), Vector2(edge_t, ditch_t),
		Vector2(-0.035, -0.46), Vector2(-0.035, -0.46), Color("#666665"))
	var outer_s := edge_s + 3.15
	var outer_t := edge_t + 3.15
	var a := _at(s, side * outer_s)
	var b := _at(t, side * outer_t)
	var height_s := _ground_at(Vector2(a.x, a.z), _heights) - a.y - 0.06
	var height_t := _ground_at(Vector2(b.x, b.z), _heights) - b.y - 0.06
	_side_strip(batch, s, t, side, Vector2(ditch_s, outer_s), Vector2(ditch_t, outer_t),
		Vector2(-0.46, height_s), Vector2(-0.46, height_t), hill.darkened(0.12))


func _side_strip(batch: SurfaceTool, s: float, t: float, side: float, a: Vector2, b: Vector2, ah: Vector2, bh: Vector2, color: Color) -> void:
	var q0 := _at(s, side * a.x, ah.x)
	var q1 := _at(t, side * b.x, bh.x)
	var q2 := _at(s, side * a.y, ah.y)
	var q3 := _at(t, side * b.y, bh.y)
	if side > 0.0:
		_quad(batch, q0, q1, q2, q3, color)
	else:
		_quad(batch, q2, q3, q0, q1, color)


func _has_rail(s: float, side: float) -> bool:
	var along := fposmod(s, _track.length)
	if along < 31.0 or along > _track.length - 34.0:
		return false
	if side > 0.0 or _near_hairpin(along, 75.0):
		return true
	for apex: float in _tight_bends:
		if absf(along - apex) < 62.0:
			return true
	return along > 719.0 and along < 1125.0


func _rail(batch: SurfaceTool, s: float, t: float, side: float) -> void:
	var a := side * (_track.half_width_at(s) + _track.shoulder_width_at(s))
	var b := side * (_track.half_width_at(t) + _track.shoulder_width_at(t))
	for pair: Vector4 in [Vector4(0.39, 0.48, -0.055, 0.018), Vector4(0.48, 0.60, 0.018, -0.055), Vector4(0.60, 0.66, -0.055, 0.018)]:
		_quad(batch, _at(s, a + pair.z * side, pair.x), _at(t, b + pair.z * side, pair.x),
			_at(s, a + pair.w * side, pair.y), _at(t, b + pair.w * side, pair.y), Color("#b8bdc3"))


func _near_hairpin(distance: float, radius: float) -> bool:
	for apex: float in _switchbacks:
		if absf(distance - apex) < radius:
			return true
	return false


func _at(s: float, lateral: float = 0.0, height: float = 0.0) -> Vector3:
	return _track.position_at(s) + _track.forward_at(s).cross(Vector3.UP) * lateral + Vector3.UP * height


func _frame(s: float) -> Basis:
	var f := _track.forward_at(s)
	return Basis(f.cross(Vector3.UP), Vector3.UP, -f)


func _flat_strip(batch: SurfaceTool, s: float, t: float, left_s: float, right_s: float, left_t: float, right_t: float,
		height: float, color: Color) -> void:
	_quad(batch, _at(s, left_s, height), _at(t, left_t, height), _at(s, right_s, height), _at(t, right_t, height), color)


func _build_forest(quality: int) -> void:
	var trees: Array[ArrayMesh] = [_tree(false), _tree(true)]
	var cliff := _rock_mesh()
	var patches: Dictionary = {}
	var count := 4900 if quality > 0 else 3150
	for i in count:
		var point := Vector2(_random.randf_range(-537.0, 535.0), _random.randf_range(-580.0, 511.0))
		var clearance := _ground_at(point, _verge_distances)
		if clearance < 7.3 or _under_start(point):
			continue
		var clustered := _noise.get_noise_2d(point.x * 0.74, point.y * 0.74)
		if clustered < -0.20 and _random.randf() < 0.82:
			continue
		var kind := 1 if clustered > 0.19 or _random.randf() < 0.21 else 0
		var height := _random.randf_range(0.59, 1.43)
		_scatter(patches, point, kind, Vector3(height, height, height))
	# Trees and split stones in the verge stay visible even on the lower quality preset.
	for meter in range(48, floori(_track.length) - 53, 7):
		var distance := float(meter) + _random.randf_range(-2.8, 2.8)
		var road_edge := _track.half_width_at(distance) + _track.shoulder_width_at(distance)
		for side: float in [-1.0, 1.0]:
			var at := _at(distance, side * (road_edge + _random.randf_range(6.3, 18.3)))
			var point := Vector2(at.x, at.z)
			if _ground_at(point, _verge_distances) < 4.3:
				continue
			if _random.randf() < 0.20:
				_scatter(patches, point, 2, Vector3(_random.randf_range(1.5, 4.3), _random.randf_range(0.75, 2.6), _random.randf_range(1.2, 3.4)))
			elif _random.randf() < 0.69:
				var height := _random.randf_range(0.66, 1.29)
				_scatter(patches, point, int(_random.randf() < 0.28), Vector3(height, height, height))
	for key: Vector3i in patches:
		var transforms: Array = patches[key]
		var instances := MultiMesh.new()
		instances.transform_format = MultiMesh.TRANSFORM_3D
		instances.mesh = cliff if key.z == 2 else trees[key.z]
		instances.instance_count = transforms.size()
		for index in transforms.size():
			instances.set_instance_transform(index, transforms[index])
		var node := MultiMeshInstance3D.new()
		node.name = "VergeRocks" if key.z == 2 else "Forest"
		node.multimesh = instances
		node.material_override = _earth if key.z == 2 else _foliage
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_track.add_child(node)


func _under_start(point: Vector2) -> bool:
	var start := _at(-8.0, -13.0)
	return point.distance_squared_to(Vector2(start.x, start.z)) < 32.0 * 32.0


func _scatter(patches: Dictionary, point: Vector2, kind: int, size: Vector3) -> void:
	var key := Vector3i(floori(point.x / 170.0), floori(point.y / 170.0), kind)
	if not patches.has(key):
		patches[key] = []
	var y := _ground_at(point, _heights) - 0.35
	var facing := Basis(Vector3.UP, _random.randf_range(0.0, TAU)).scaled_local(size)
	patches[key].append(Transform3D(facing, Vector3(point.x, y, point.y)))


func _tree(broadleaf: bool) -> ArrayMesh:
	var batch := _surface()
	var u0 := 0.504 if broadleaf else 0.004
	var u1 := u0 + 0.492
	var top := Vector3.UP * (10.4 if broadleaf else 13.8)
	for sheet in 3:
		var yaw := PI * float(sheet) / 3.0
		var side := Vector3(cos(yaw), 0.0, sin(yaw)) * (4.1 if broadleaf else 3.5)
		var normal := side.cross(Vector3.UP).normalized()
		_vertex(batch, -side, normal, Color.WHITE, Vector2(u0, 1.0))
		_vertex(batch, top - side, normal, Color.WHITE, Vector2(u0, 0.0))
		_vertex(batch, side, normal, Color.WHITE, Vector2(u1, 1.0))
		_vertex(batch, side, normal, Color.WHITE, Vector2(u1, 1.0))
		_vertex(batch, top - side, normal, Color.WHITE, Vector2(u0, 0.0))
		_vertex(batch, top + side, normal, Color.WHITE, Vector2(u1, 0.0))
	return batch.commit()


func _rock_mesh() -> ArrayMesh:
	var batch := _surface()
	var base := [Vector3(-0.59, -0.22, -0.44), Vector3(0.38, -0.26, -0.56),
		Vector3(0.61, -0.14, 0.02), Vector3(0.24, -0.27, 0.54), Vector3(-0.49, -0.23, 0.44)]
	var middle := [Vector3(-0.43, 0.54, -0.35), Vector3(0.26, 0.49, -0.43),
		Vector3(0.49, 0.62, 0.13), Vector3(0.02, 0.71, 0.32), Vector3(-0.46, 0.39, 0.40)]
	for i in base.size():
		var j := (i + 1) % base.size()
		var c := Color("#6f6b6c").lerp(Color("#8c8378"), float(i) / 4.0)
		_quad(batch, base[i], middle[i], base[j], middle[j], c)
		_triangle(batch, middle[i], Vector3(-0.11, 0.88, -0.09), middle[j], c.lightened(0.09))
	return batch.commit()


func _build_markers() -> void:
	var posts := _surface()
	var boards := _surface()
	var stripes := _surface()
	for apex: float in _switchbacks:
		var turn := _track.forward_at(apex - 10.0).cross(_track.forward_at(apex + 10.0)).y
		var outer := signf(turn)
		_lantern(apex - 21.0, outer, 3.9, 2.15)
		for advance: float in [-46.0, -21.0, -8.0, 6.0, 20.0]:
			var s := apex + advance
			var edge := _track.half_width_at(s) + _track.shoulder_width_at(s)
			var base := _at(s, outer * (edge + 0.43))
			var facing := _frame(s - 12.0)
			_box(posts, base + Vector3.UP * 0.88, facing, Vector3(0.095, 2.22, 0.095), Color("#bbc2c9"))
			var face := base + Vector3.UP * 1.89 + facing.z * 0.063
			_box(boards, base + Vector3.UP * 1.89, facing, Vector3(1.33, 0.55, 0.10), Color("#393d4c"))
			_sign_panel(stripes, face, facing, Vector2(1.21, 0.45), Color("#efd29a"))
			_arrow(boards, face + facing.z * 0.006, facing, -outer)
	_mesh("SignPosts", posts, _steel)
	_mesh("CurveBoards", boards, _colored(0.92, true))
	_mesh("ReflectiveSigns", stripes, _reflective)


func _sign_panel(batch: SurfaceTool, origin: Vector3, frame: Basis, size: Vector2, color: Color) -> void:
	var x := frame.x * size.x * 0.5
	var y := frame.y * size.y * 0.5
	_quad(batch, origin - x - y, origin - x + y, origin + x - y, origin + x + y, color)


func _arrow(batch: SurfaceTool, origin: Vector3, frame: Basis, direction: float) -> void:
	var x := frame.x * direction
	var y := frame.y
	var peak := origin + x * 0.25
	var valley := origin + x * 0.02
	var left := origin - x * 0.28
	_triangle(batch, left + y * 0.15, left + x * 0.21 + y * 0.15, peak, Color("#252735"))
	_triangle(batch, left + y * 0.15, peak, valley, Color("#252735"))
	_triangle(batch, left - y * 0.15, peak, left + x * 0.21 - y * 0.15, Color("#252735"))
	_triangle(batch, left - y * 0.15, valley, peak, Color("#252735"))


func _lantern(s: float, side: float, pole_height: float, energy: float) -> void:
	var frame := _frame(s)
	var lateral := _track.half_width_at(s) + 1.75
	var pole := _at(s, lateral * side)
	var lens := pole + Vector3.UP * (pole_height - 0.04) - frame.x * side * 0.68
	var metal := DuskLighting.material(Color("#535969"), 0.30, 0.54)
	DuskLighting.box(_track, Vector3(0.11, pole_height, 0.11), pole + Vector3.UP * pole_height * 0.5, metal)
	var arm := DuskLighting.box(_track, Vector3(1.41, 0.115, 0.135), (pole + lens) * 0.5 + Vector3.UP * (pole_height * 0.5), metal)
	arm.basis = frame
	var housing := DuskLighting.box(_track, Vector3(0.45, 0.12, 0.32), lens, metal)
	housing.basis = frame
	var bulb := DuskLighting.box(_track, Vector3(0.34, 0.055, 0.22), lens - Vector3.UP * 0.06,
		DuskLighting.material(Color("#f2ba74"), 0.0, 0.55, true))
	bulb.basis = frame
	var pool := SpotLight3D.new()
	pool.position = lens - Vector3.UP * 0.14
	pool.rotation_degrees.x = -90.0
	pool.light_color = Color("#ffcb8e")
	pool.light_energy = energy
	pool.spot_range = 22.0
	pool.spot_angle = 69.0
	pool.spot_angle_attenuation = 0.72
	pool.spot_attenuation = 0.80
	_track.add_child(pool)


func _build_start() -> void:
	var stripes := _surface()
	var width := _track.half_width_at(0.0) - 0.25
	for row in 2:
		for column in 18:
			if (row + column) % 2 == 0:
				var x := lerpf(-width, width, float(column) / 18.0)
				var next := lerpf(-width, width, float(column + 1) / 18.0)
				_flat_strip(stripes, 0.49 * row - 0.49, 0.49 * row, x, next, x, next, 0.025, Color("#d7dfdf"))
	for slot in 6:
		var grid := _track.grid_position(slot)
		_flat_strip(stripes, grid.x + 1.7, grid.x + 1.81, grid.y - 1.18, grid.y + 1.18,
			grid.y - 1.18, grid.y + 1.18, 0.021, Color("#b2b4b2"))
	_mesh("GridAndTimingLine", stripes, _reflective)
	_lantern(-25.0, 1.0, 6.2, 3.1)
	_lantern(8.0, -1.0, 6.2, 3.1)
	var s := -9.0
	var frame := _frame(s)
	var home := _at(s, -13.8, 0.10)
	var structure := _surface()
	var olive := Color("#636c69")
	var wood := Color("#65534a")
	var plaster := Color("#a39b8f")
	_box(structure, home - Vector3.UP * 0.32, frame, Vector3(12.8, 0.60, 16.2), Color("#555756"))
	_box(structure, home + Vector3.UP * 1.42, frame, Vector3(3.7, 3.31, 7.3), plaster)
	for i in 13:
		var z := (float(i) - 6.0) * 0.56
		_box(structure, home + Vector3.UP * 0.80 + frame.z * z + frame.x * 1.87, frame, Vector3(0.105, 1.97, 0.51), wood.darkened(float(i % 3) * 0.09))
	_box(structure, home + Vector3.UP * 3.07, frame, Vector3(4.48, 0.28, 7.81), olive)
	_box(structure, home + Vector3.UP * 3.31, frame, Vector3(3.82, 0.25, 7.40), olive.darkened(0.24))
	_box(structure, home + frame.x * 1.91 + Vector3.UP * 1.47 + frame.z * 2.51, frame, Vector3(0.12, 1.96, 1.03), olive)
	var panes := _surface()
	for i in 5:
		_box(panes, home + frame.x * 1.93 + Vector3.UP * 1.94 + frame.z * (float(i - 2) * 0.48),
			frame, Vector3(0.065, 0.77, 0.40), Color("#eabd81"))
	_mesh("ValleyMaintenanceHut", structure, _earth)
	var luminous := _colored(1.0, true)
	luminous.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_mesh("LitHutWindows", panes, luminous)
	var placard := Label3D.new()
	placard.text = "MOONLIT PASS"
	placard.font = MARK_FONT
	placard.font_size = 48
	placard.pixel_size = 0.011
	placard.modulate = Color("#e9d9c2")
	placard.outline_size = 3
	placard.position = home + frame.x * 1.945 + Vector3.UP * 2.74
	placard.basis = Basis(-frame.z, Vector3.UP, frame.x)
	_track.add_child(placard)


func _colored(roughness: float, double_sided := false) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	material.vertex_color_is_srgb = true
	material.roughness = roughness
	if double_sided:
		material.cull_mode = BaseMaterial3D.CULL_DISABLED
	return material


func _surface() -> SurfaceTool:
	var batch := SurfaceTool.new()
	batch.begin(Mesh.PRIMITIVE_TRIANGLES)
	return batch


func _mesh(name: String, batch: SurfaceTool, material: Material) -> void:
	var mesh := batch.commit()
	if not mesh or mesh.get_surface_count() == 0:
		return
	var node := MeshInstance3D.new()
	node.name = name
	node.mesh = mesh
	node.material_override = material
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_track.add_child(node)


func _vertex(batch: SurfaceTool, position: Vector3, normal: Vector3, color: Color, uv := Vector2.ZERO) -> void:
	batch.set_normal(normal)
	batch.set_color(color)
	batch.set_uv(uv)
	batch.add_vertex(position)


func _triangle(batch: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, color: Color) -> void:
	var normal := (c - a).cross(b - a).normalized()
	_vertex(batch, a, normal, color)
	_vertex(batch, b, normal, color)
	_vertex(batch, c, normal, color)


func _quad(batch: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, color: Color) -> void:
	var normal := (c - a).cross(b - a).normalized()
	_vertex(batch, a, normal, color, Vector2.ZERO)
	_vertex(batch, b, normal, color, Vector2(0.0, 1.0))
	_vertex(batch, c, normal, color, Vector2(1.0, 0.0))
	_vertex(batch, c, normal, color, Vector2(1.0, 0.0))
	_vertex(batch, b, normal, color, Vector2(0.0, 1.0))
	_vertex(batch, d, normal, color, Vector2.ONE)


func _box(batch: SurfaceTool, at: Vector3, frame: Basis, size: Vector3, color: Color) -> void:
	var half := size * 0.5
	for axis in 3:
		var across := (axis + 1) % 3
		var up := (axis + 2) % 3
		for sign_face: float in [-1.0, 1.0]:
			var midpoint := at + frame[axis] * half[axis] * sign_face
			var x := frame[across] * half[across] * sign_face
			var y := frame[up] * half[up]
			_quad(batch, midpoint - x - y, midpoint - x + y, midpoint + x - y, midpoint + x + y, color)
