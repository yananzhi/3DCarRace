extends RefCounted

const SKY := preload("res://world/tracks/moonlit_pass/moonlit_sky.gdshader")
const ASPHALT := preload("res://world/tracks/moonlit_pass/road_surface.gdshader")
const REFLECTOR := preload("res://world/tracks/moonlit_pass/reflector.gdshader")
const HILLSIDE := preload("res://world/tracks/moonlit_pass/hillside.gdshader")
const GRAIN := preload("res://world/tracks/moonlit_pass/hillside_grain.png")
const FOREST := preload("res://world/tracks/moonlit_pass/forest_atlas.png")
const Woodland := preload("res://world/tracks/moonlit_pass/moonlit_woodland.gd")
const Landmarks := preload("res://world/tracks/moonlit_pass/moonlit_landmarks.gd")
const MOON_DIRECTION := Vector3(0.76, 0.25, -0.60)
const GROUND_ORIGIN := Vector2(-616.0, -624.0)
const GROUND_STEP := 8.5
const COLUMNS := 142
const ROWS := 137
const FOOTHILLS := [
	# Center, ellipse radii, bearing, rise above the surrounding ground.
	[Vector2(357.0, -431.0), Vector2(76.0, 129.0), 0.48, 39.0],
	[Vector2(430.0, -264.0), Vector2(60.0, 124.0), -0.54, 31.0],
	[Vector2(507.0, -93.0), Vector2(67.0, 111.0), 0.26, 52.0],
	[Vector2(-461.0, -14.0), Vector2(65.0, 130.0), -0.61, 37.0],
	[Vector2(-104.0, -147.0), Vector2(53.0, 92.0), -0.48, 26.0],
	[Vector2(-140.0, 411.0), Vector2(145.0, 53.0), -0.25, 35.0],
	[Vector2(209.0, 376.0), Vector2(100.0, 61.0), 0.43, 22.0],
]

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
	_build_rock_cuts()
	_build_forest(quality)
	Woodland.new().build(_track, quality, _height_at, _clearance_at)
	_build_markers()
	_build_start()
	Landmarks.new().build(_track, quality, _height_at)
	_build_valley_settlement()


func _build_environment(quality: int) -> void:
	var material := ShaderMaterial.new()
	material.shader = SKY
	material.set_shader_parameter("moon_direction", MOON_DIRECTION.normalized())
	var sky := Sky.new()
	sky.sky_material = material
	var env := Environment.new()
	env.sky = sky
	env.background_mode = Environment.BG_SKY
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("#b0c5e0")
	env.ambient_light_energy = 0.25
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.fog_enabled = true
	env.fog_light_color = Color("#2b3949")
	env.fog_density = 0.0012
	env.fog_sky_affect = 0.0
	env.fog_height = 19.0
	env.fog_height_density = 0.0038
	var world := WorldEnvironment.new()
	world.environment = env
	_track.add_child(world)
	var moon := DirectionalLight3D.new()
	moon.basis = Basis.looking_at(-MOON_DIRECTION)
	moon.light_color = Color("#bccde5")
	moon.light_energy = 0.31
	moon.shadow_enabled = quality > 0
	moon.directional_shadow_max_distance = 85.0
	moon.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	_track.add_child(moon)
	_build_horizon()


func _build_horizon() -> void:
	var foot_colors := [Color("#202c36"), Color("#2b3a47"), Color("#344554")]
	var crest_colors := [Color("#0d1219"), Color("#141d27"), Color("#202d3a")]
	var forest := RandomNumberGenerator.new()
	forest.seed = 72531
	for layer in foot_colors.size():
		var ridge := _surface()
		var distant := _colored(1.0, true)
		distant.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		# The far ridges have their own wash. World fog is still used over the valley.
		distant.disable_fog = true
		var radius := 690.0 + 196.0 * float(layer)
		const SLICES := 360
		for i in SLICES:
			var a := TAU * float(i) / float(SLICES)
			var b := TAU * float(i + 1) / float(SLICES)
			var foot: Color = foot_colors[layer]
			var crest: Color = crest_colors[layer]
			var lower_a := _ridge_point(a, layer, radius, 0.0)
			var lower_b := _ridge_point(b, layer, radius, 0.0)
			var lower_ink_a := foot
			var lower_ink_b := foot
			for band: float in [0.37, 0.66, 0.86, 1.0]:
				var slope_a := band + sin(a * 15.0 + float(layer)) * sin(band * PI) * 0.09
				var slope_b := band + sin(b * 15.0 + float(layer)) * sin(band * PI) * 0.09
				var upper_a := _ridge_point(a, layer, radius, slope_a)
				var upper_b := _ridge_point(b, layer, radius, slope_b)
				var strength := sin(band * PI) * 0.77
				var ink_a := crest.lerp(foot, (1.0 - band) * 0.68 + _ridge_wash(a, layer, band) * strength)
				var ink_b := crest.lerp(foot, (1.0 - band) * 0.68 + _ridge_wash(b, layer, band) * strength)
				_gradient_quad(ridge, lower_a, lower_b, upper_a, upper_b, lower_ink_a, lower_ink_b, ink_a, ink_b)
				lower_a = upper_a
				lower_b = upper_b
				lower_ink_a = ink_a
				lower_ink_b = ink_b

			var canopy := smoothstep(0.25, 0.73, _ridge_wash((a + b) * 0.5 + 0.31, layer, 1.0))
			if forest.randf() < canopy * (0.88 - 0.12 * float(layer)):
				var root := lower_a.lerp(lower_b, forest.randf_range(0.12, 0.88))
				var tangent := Vector3(-sin(a), 0.0, cos(a))
				var height := forest.randf_range(5.0, 11.5) * (1.0 - float(layer) * 0.14)
				_ridge_tree(ridge, root, tangent, height, forest.randf_range(-0.15, 0.15), crest)
				if forest.randf() < 0.47:
					_ridge_tree(ridge, root + tangent * height * 0.37, tangent, height * 0.61, 0.10, crest)
		_mesh("DistantMassif%d" % layer, ridge, distant)


func _ridge_point(angle: float, layer: int, radius: float, altitude: float) -> Vector3:
	var phase := float(layer) * 2.3
	var peak := 124.0 + float(layer) * 65.0
	peak += 38.0 * sin(angle * 3.0 + phase) + 24.0 * sin(angle * 7.0 - phase)
	peak += 20.0 * sin(angle * 13.0 + phase) + 7.2 * sin(angle * 37.0 - phase)
	peak += 3.0 * sin(angle * 83.0 + phase) + 1.0 * sin(angle * 141.0 - phase)
	var distance := radius + altitude * 115.0 + 20.0 * sin(angle * 9.0 + phase)
	distance += 64.0 * (1.0 - altitude) * sin(angle * 17.0 + phase)
	distance += sin(altitude * PI) * (29.0 * sin(angle * 11.0 + phase) + 15.0 * cos(angle * 31.0))
	var fold := sin(angle * 11.0 + phase - altitude * 1.3) * sin(altitude * PI) * 14.0
	return Vector3(cos(angle) * distance, lerpf(-36.0, peak, altitude) + fold, sin(angle) * distance)


func _ridge_wash(angle: float, layer: int, altitude: float) -> float:
	var phase := float(layer) * 2.3
	var shoulder := sin(angle * 11.0 + phase - altitude * 1.3) * 0.26
	var gullies := sin(angle * 31.0 + cos(angle * 8.0 - phase) - altitude * 3.1) * 0.18
	return 0.46 + shoulder + gullies


func _ridge_tree(batch: SurfaceTool, crest: Vector3, tangent: Vector3, height: float, lean: float, ink: Color) -> void:
	# Three overlapping sprays read as a cedar at a few pixels tall.
	var root := crest - Vector3.UP * (height * 0.23)
	var tip := (Vector3.UP + tangent * lean) * height
	_triangle(batch, root - tangent * height * 0.045, root + tangent * height * 0.045, root + tip * 0.62, ink)
	for tier in 3:
		var rise := float(tier) * 0.19
		var center := root + tip * (0.34 + rise)
		var spread := tangent * height * (0.23 - rise * 0.30)
		_triangle(batch, center - spread - Vector3.UP * height * 0.05, center + spread * 0.82,
			root + tip * (0.65 + rise * 0.92), ink)


func _gradient_quad(batch: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3,
		low_a: Color, low_b: Color, high_a: Color, high_b: Color) -> void:
	var normal := (c - a).cross(b - a).normalized()
	_vertex(batch, a, normal, low_a)
	_vertex(batch, b, normal, low_b)
	_vertex(batch, c, normal, high_a)
	_vertex(batch, c, normal, high_a)
	_vertex(batch, b, normal, low_b)
	_vertex(batch, d, normal, high_b)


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
			var height := 5.0 + 74.0 * north + 21.0 * _noise.get_noise_2d(p.x, p.y)
			height += 88.0 * _hill(p, Vector2(-458.0, -303.0), 107.0)
			height += 86.0 * _hill(p, Vector2(4.0, -519.0), 122.0)
			height += 49.0 * _hill(p, Vector2(470.0, -236.0), 118.0)
			height += 32.0 * _hill(p, Vector2(-300.0, -265.0), 91.0)
			height -= 42.0 * _hill(p, Vector2(20.0, -105.0), 211.0)
			height -= 23.0 * _hill(p, Vector2(-80.0, 127.0), 133.0)
			var gap := sqrt(center_distances_squared[index]) - road_extent[index]
			if gap > 33.0:
				height += _foothill_rise(p) * smoothstep(33.0, 62.0, gap)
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
			batch.index()
			_mesh("Hillside", batch, _ground)


func _hill(point: Vector2, center: Vector2, radius: float) -> float:
	return exp(-point.distance_squared_to(center) / (radius * radius))


func _foothill_rise(point: Vector2) -> float:
	var rise := 0.0
	for hill: Array in FOOTHILLS:
		var center: Vector2 = hill[0]
		var radii: Vector2 = hill[1]
		var offset := point - center
		if offset.length_squared() > maxf(radii.x, radii.y) ** 2 * 7.0:
			continue
		var ellipse := offset.rotated(-float(hill[2])) / radii
		var erosion := _noise.get_noise_2d(point.x * 2.60, point.y * 2.60)
		rise += exp(-ellipse.length_squared() * 1.6) * (1.0 + 0.27 * erosion) * float(hill[3])
	return rise


func _ground_xz(x: int, z: int) -> Vector2:
	return GROUND_ORIGIN + Vector2(x, z) * GROUND_STEP


func _ground_vertex(batch: SurfaceTool, x: int, z: int) -> void:
	var p := _ground_xz(x, z)
	var index := z * COLUMNS + x
	var dx := _heights[z * COLUMNS + mini(x + 1, COLUMNS - 1)] - _heights[z * COLUMNS + maxi(x - 1, 0)]
	var dz := _heights[mini(z + 1, ROWS - 1) * COLUMNS + x] - _heights[maxi(z - 1, 0) * COLUMNS + x]
	var normal := Vector3(-dx, GROUND_STEP * 2.0, -dz).normalized()
	var mottled := _noise.get_noise_2d(p.x * 2.1, p.y * 2.1) * 0.5 + 0.5
	var grassy := Color(0.17, 0.23, 0.19).lerp(Color(0.31, 0.34, 0.25), mottled)
	var cliff := Color(0.24, 0.24, 0.24).lerp(Color(0.37, 0.35, 0.30), mottled)
	var duff := smoothstep(-0.10, 0.22, _noise.get_noise_2d(p.x * 0.53 + 27.0, p.y * 0.61))
	grassy = grassy.lerp(Color(0.30, 0.26, 0.22), duff * 0.58)
	var color := grassy.lerp(cliff, 1.0 - smoothstep(0.68, 0.96, normal.y))
	var canopy_noise := _noise.get_noise_2d(p.x * 0.93 + 31.0, p.y * 0.93 - 54.0)
	var canopy := smoothstep(-0.32, 0.23, canopy_noise)
	var midground := smoothstep(36.0, 75.0, _verge_distances[index])
	color = color.lerp(color * Color("#71867f"), midground * canopy * 0.56)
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
			_asphalt_quad(road, s, t, width_s, width_t)
			var hill := Color("#46463d").lerp(Color("#736957"), 0.5 + 0.5 * sin(s * 0.046))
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
				elif post % 4 == 0 and s > 53.0 and s < _track.length - 46.0:
					_box(steel, _at(s, side * (edge + 0.23), 0.29), heading,
						Vector3(0.095, 0.90, 0.085), Color("#8e9290"))
					_box(eyes, _at(s, side * (edge + 0.23), 0.64), heading,
						Vector3(0.103, 0.14, 0.093), Color("#ddcb9e"))
		_mesh("Asphalt", road, _road_material)
		_mesh("RoadCut", margin, _ground)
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
	_side_strip(batch, s, t, side, Vector2(ditch_s, ditch_s + 0.29), Vector2(ditch_t, ditch_t + 0.29),
		Vector2(-0.46, -0.48), Vector2(-0.46, -0.48), Color("#393d3b"))
	_side_strip(batch, s, t, side, Vector2(ditch_s + 0.29, outer_s), Vector2(ditch_t + 0.29, outer_t),
		Vector2(-0.48, height_s), Vector2(-0.48, height_t), hill.darkened(0.18))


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


func _asphalt_quad(batch: SurfaceTool, s: float, t: float, width_s: float, width_t: float) -> void:
	var a := _at(s, -width_s)
	var b := _at(t, -width_t)
	var c := _at(s, width_s)
	var d := _at(t, width_t)
	var normal := (c - a).cross(b - a).normalized()
	_vertex(batch, a, normal, Color.WHITE, Vector2(0.0, s))
	_vertex(batch, b, normal, Color.WHITE, Vector2(0.0, t))
	_vertex(batch, c, normal, Color.WHITE, Vector2(1.0, s))
	_vertex(batch, c, normal, Color.WHITE, Vector2(1.0, s))
	_vertex(batch, b, normal, Color.WHITE, Vector2(0.0, t))
	_vertex(batch, d, normal, Color.WHITE, Vector2(1.0, t))


func _build_rock_cuts() -> void:
	_rock_cut(365.0, 450.0, -1.0, 9.8)
	_rock_cut(481.0, 546.0, 1.0, 9.0)
	_rock_cut(673.0, 743.0, -1.0, 7.4)
	_rock_cut(1274.0, 1355.0, -1.0, 11.4)
	_rock_cut(1666.0, 1710.0, 1.0, 5.2)


func _rock_cut(start: float, end: float, side: float, height: float) -> void:
	var cut := _surface()
	var steps := ceili((end - start) / 2.25)
	var last := PackedVector3Array()
	for i in range(steps + 1):
		var s := lerpf(start, end, float(i) / steps)
		var edge := _track.half_width_at(s) + _track.shoulder_width_at(s) + 1.34
		var taper := smoothstep(0.0, 14.0, minf(s - start, end - s))
		var crest := _noise.get_noise_1d(s * 17.3)
		var buttress := 0.45 + 0.55 * sin(s * 0.34 + crest * 1.8)
		var peak := height * taper * (0.79 + 0.19 * crest + 0.15 * sin(s * 0.15))
		var shelf := PackedVector3Array()
		for level in 9:
			var fraction := float(level) / 7.0
			var uneven := _noise.get_noise_2d(s * 17.0, level * 35.0)
			var ledge := 0.29 if level in [2, 5] else -0.14
			var offset := edge + fraction * (2.0 + peak * 0.49)
			offset += (uneven * 1.12 + buttress + ledge) * taper
			var station := clampf(s + (fraction * peak * 0.17 + uneven * 0.75) * taper, start, end)
			var point := _at(station, side * offset, -0.84 + fraction * peak + uneven * taper * 1.84)
			var ground := _height_at(Vector2(point.x, point.z))
			if level == 8:
				point = _at(s, side * (offset + 8.0))
				point.y = _height_at(Vector2(point.x, point.z)) - 0.12
			else:
				point.y = lerpf(ground - 0.12, maxf(point.y, ground - 0.06), taper)
			shelf.append(point)
		if not last.is_empty():
			for level in 8:
				var tone := 0.5 + 0.5 * _noise.get_noise_2d(s * 7.2, float(level) * 41.7)
				var shale := Color(0.23, 0.23, 0.23).lerp(Color(0.43, 0.39, 0.33), tone)
				if level == 7:
					shale = shale.lerp(Color(0.31, 0.33, 0.25), 0.45)
				if side > 0.0:
					_quad(cut, last[level], shelf[level], last[level + 1], shelf[level + 1], shale)
				else:
					_quad(cut, shelf[level], last[level], shelf[level + 1], last[level + 1], shale)
		last = shelf
	_mesh("ExposedSchist", cut, _ground)


func _height_at(point: Vector2) -> float:
	return _ground_at(point, _heights)


func _clearance_at(point: Vector2) -> float:
	return _ground_at(point, _verge_distances)


func _build_forest(quality: int) -> void:
	var trees: Array[ArrayMesh] = [_tree(false), _tree(true)]
	var cliff := _rock_mesh()
	var patches: Dictionary = {}
	var count := 4900 if quality > 0 else 3150
	for i in count:
		var point := Vector2(_random.randf_range(-537.0, 535.0), _random.randf_range(-580.0, 511.0))
		var clearance := _ground_at(point, _verge_distances)
		if clearance < 24.0 or _open_scenery(point):
			continue
		var clustered := _noise.get_noise_2d(point.x * 0.74, point.y * 0.74)
		if clustered < -0.20 and _random.randf() < 0.82:
			continue
		var kind := 1 if clustered > 0.19 or _random.randf() < 0.21 else 0
		var height := _random.randf_range(0.59, 1.43)
		_scatter(patches, point, kind, Vector3(height, height, height))
	# Scree sits below the tree line. Keep the outside of the ridge open over the valley.
	for meter in range(54, floori(_track.length) - 65, 10):
		var distance := float(meter) + _random.randf_range(-2.8, 2.8)
		var road_edge := _track.half_width_at(distance) + _track.shoulder_width_at(distance)
		for side: float in [-1.0, 1.0]:
			var at := _at(distance, side * (road_edge + _random.randf_range(6.3, 18.3)))
			var point := Vector2(at.x, at.z)
			if _clearance_at(point) < 4.3 or _open_scenery(point):
				continue
			if _random.randf() < 0.55:
				_scatter(patches, point, 2, Vector3(_random.randf_range(1.5, 4.3), _random.randf_range(0.75, 2.6), _random.randf_range(1.2, 3.4)))
	_scatter_foothill_groves(patches, quality)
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


func _scatter_foothill_groves(patches: Dictionary, quality: int) -> void:
	var forest := RandomNumberGenerator.new()
	forest.seed = 172011
	var bounds := Rect2(GROUND_ORIGIN + Vector2.ONE * 12.0, Vector2(COLUMNS - 1, ROWS - 1) * GROUND_STEP - Vector2.ONE * 24.0)
	for hill: Array in FOOTHILLS:
		var center: Vector2 = hill[0]
		var radii: Vector2 = hill[1]
		# Separate clumps along the slopes let the folds show through the trees.
		for grove in 5:
			var angle := float(hill[2]) + forest.randf_range(0.0, TAU)
			var anchor := center + (Vector2.from_angle(angle) * radii * forest.randf_range(0.22, 0.65))
			for tree in 21:
				var offset := Vector2(forest.randfn(0.0, 16.5), forest.randfn(0.0, 24.0))
				var point := anchor + offset.rotated(angle)
				var scale := forest.randf_range(0.58, 0.98)
				var kind := int(forest.randf() < 0.21)
				if quality == 0 and tree % 3 == 0:
					continue
				if not bounds.has_point(point) or _clearance_at(point) < 45.0 or _open_scenery(point):
					continue
				_scatter(patches, point, kind, Vector3.ONE * scale)


func _open_scenery(point: Vector2) -> bool:
	# Broad clearing on the valley side of the ridge, feathered by its shape.
	var x := (point.x - 62.0) / 207.0
	var z := (point.y + 255.0) / 77.0
	if x * x + z * z < 1.0 + 0.20 * _noise.get_noise_2d(point.x * 2.0, point.y * 2.0):
		return true
	var starter := _at(24.0, -14.0)
	return point.distance_squared_to(Vector2(starter.x, starter.z)) < 25.0 * 25.0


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
	for apex: float in _tight_bends:
		var outer := signf(_track.forward_at(apex - 10.0).cross(_track.forward_at(apex + 10.0)).y)
		var s := apex - 32.0
		var edge := _track.half_width_at(s) + _track.shoulder_width_at(s)
		var base := _at(s, outer * (edge + 0.48))
		var facing := _frame(s - 13.0)
		_box(posts, base + Vector3.UP * 0.87, facing, Vector3(0.078, 2.09, 0.085), Color("#a7a9a6"))
		var face := base + Vector3.UP * 1.86 + facing.z * 0.048
		_box(boards, face - facing.z * 0.048, facing, Vector3(0.91, 0.47, 0.085), Color("#343943"))
		_sign_panel(stripes, face, facing, Vector2(0.85, 0.40), Color("#ead2a1"))
		_arrow(boards, face + facing.z * 0.009, facing, -outer)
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


func _build_valley_settlement() -> void:
	var houses := _surface()
	var windows := _surface()
	for i in 16:
		var x := -23.0 + float((i * 43) % 127) * 0.93
		var z := -99.0 + float((i * 31) % 110) * 1.11
		var wherever := Vector2(x, z)
		if _clearance_at(wherever) < 13.0:
			continue
		var p := Vector3(x, _height_at(wherever) - 0.18, z)
		var frame := Basis(Vector3.UP, float(i % 5 - 2) * 0.17)
		var width := 2.3 + float(i % 4) * 0.55
		var length := 6.0 + float(i % 5)
		var wall_height := 3.1 + float(i % 3) * 0.8
		var wall := Color("#3d4240").lerp(Color("#736654"), float(i % 7) / 6.0)
		var roof := Color("#2c3741").lerp(Color("#4b4140"), float(i % 5) / 4.0)
		_box(houses, p + Vector3.UP * (wall_height * 0.5), frame, Vector3(width * 2.0, wall_height, length), wall)
		var eaves := p + Vector3.UP * wall_height
		var crest := eaves + Vector3.UP * (1.2 + float(i % 3) * 0.3)
		for side: float in [-1.0, 1.0]:
			var overhang := frame.x * (width + 0.36) * side
			var gable := frame.z * (length * 0.5 + 0.38)
			if side > 0.0:
				_quad(houses, crest - gable, crest + gable, eaves + overhang - gable, eaves + overhang + gable, roof)
			else:
				_quad(houses, crest + gable, crest - gable, eaves + overhang + gable, eaves + overhang - gable, roof)
			var gable_end := frame.z * (length * 0.5) * side
			_triangle(houses, eaves + gable_end - frame.x * width, crest + gable_end,
				eaves + gable_end + frame.x * width, wall)
			var glow := Color("#b27c50").lerp(Color("#f4c991"), float((i * 7) % 9) / 8.0)
			var mid := p + frame.x * (width + 0.018) * side + Vector3.UP * 1.7
			_box(windows, mid - frame.z * (length * 0.24), frame, Vector3(0.045, 0.76, 1.10), glow)
			_box(windows, mid + frame.z * (length * 0.24), frame, Vector3(0.045, 0.69, 0.98), glow.darkened(0.25))
			var end := p + frame.z * (length * 0.5 + 0.019) * side + Vector3.UP * 1.7
			_box(windows, end, frame, Vector3(1.15, 0.69, 0.045), glow)
	_mesh("ValleyRoofs", houses, _colored(0.91, true))
	var interior := _colored(1.0, true)
	interior.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_mesh("ValleyWindowLights", windows, interior)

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
