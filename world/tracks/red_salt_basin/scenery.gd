extends RefCounted
## Salt beds, pumping works and mesas follow the existing track. The scenery has no physics.

const SaltShader := preload("res://world/tracks/red_salt_basin/salt_flat.gdshader")
const SkyShader := preload("res://world/tracks/red_salt_basin/basin_sky.gdshader")
const MesaShader := preload("res://world/tracks/red_salt_basin/mesa.gdshader")
const BaseShoulderShader := preload("res://world/tracks/twilight_ridge/twilight_dirt.gdshader")
const CLOUDS := preload("res://world/tracks/solana_strait/trade_clouds.png")
const CLIFF := preload("res://world/tracks/solana_strait/cliff_face.jpg")
const DISPLAY_FONT := preload("res://art/fonts/BarlowCondensed-BoldItalic.ttf")
const SUN := Vector3(-0.61, 0.39, -0.69)

var _track: RaceTrack
var _root: Node3D
var _quality: int
var _boxes: Dictionary = {}
var _round: Dictionary = {}
var _gypsum: StandardMaterial3D
var _concrete: StandardMaterial3D
var _iron: StandardMaterial3D
var _pipe: StandardMaterial3D
var _roof: StandardMaterial3D
var _shade: StandardMaterial3D
var _glass: StandardMaterial3D
var _gravel: StandardMaterial3D
var _mesa: ShaderMaterial


func build(track: RaceTrack, quality: int) -> void:
	_track = track
	_quality = quality
	_root = Node3D.new()
	_root.name = "SaltBasinScenery"
	_track.add_child(_root)
	_gypsum = _material(Color("#eadcc0"))
	_concrete = _material(Color("#aca192"))
	_iron = _material(Color("#794432"))
	_pipe = _material(Color("#d58a52"))
	_roof = _material(Color("#527d78"))
	_shade = _material(Color("#303839"))
	_glass = _material(Color("#526867"), 0.32)
	_gravel = _material(Color.WHITE)
	_gravel.vertex_color_use_as_albedo = true
	_mesa = ShaderMaterial.new()
	_mesa.shader = MesaShader
	_mesa.set_shader_parameter("rock_face", CLIFF)

	_light()
	_ground()
	_saltern(Vector3(423, 0, -96), Vector2(210, 92), 0.045)
	_saltern(Vector3(1050, 0, 142), Vector2(142, 97), 0.13)
	_saltern(Vector3(428, 0, 583), Vector2(160, 104), -0.14)
	_saltern(Vector3(-34, 0, 626), Vector2(128, 76), 0.11)
	_pump_house()
	_salt_works()
	_outfall()
	_horizon()
	_roadside()


func _light() -> void:
	var atmosphere := ShaderMaterial.new()
	atmosphere.shader = SkyShader
	atmosphere.set_shader_parameter("cloud_bank", CLOUDS)
	atmosphere.set_shader_parameter("sun_direction", SUN.normalized())
	for child in _track.get_children():
		if child is WorldEnvironment:
			var air: Environment = child.environment
			air.sky.sky_material = atmosphere
			air.ambient_light_color = Color("#bed4da")
			air.ambient_light_energy = 0.46
			air.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
			air.tonemap_mode = Environment.TONE_MAPPER_FILMIC
			air.fog_density = 0.00079
			air.fog_light_color = Color("#a8b4b9")
			air.fog_sun_scatter = 0.08
			air.fog_sky_affect = 0.0
		elif child is DirectionalLight3D:
			child.basis = Basis.looking_at(-SUN.normalized(), Vector3.UP)
			child.light_color = Color("#ffedcd")
			child.light_energy = 0.82
			child.directional_shadow_max_distance = 182.0 if _quality > 0 else 65.0
			child.directional_shadow_blend_splits = true


func _ground() -> void:
	var mesh := PlaneMesh.new()
	mesh.size = Vector2(5700, 5700)
	_mesh(_root, "SaltFlat", mesh, _salt_surface(), Vector3(310, -0.31, 370), false)
	var shoulder := _salt_surface()
	shoulder.set_shader_parameter("shoulder", true)
	for child in _track.get_children():
		if child is MeshInstance3D:
			var material := child.material_override as ShaderMaterial
			if material and material.shader == BaseShoulderShader:
				child.material_override = shoulder


func _salt_surface() -> ShaderMaterial:
	var surface := ShaderMaterial.new()
	surface.shader = SaltShader
	surface.set_shader_parameter("fine_detail", _quality > 0 and not OS.has_feature("android"))
	surface.set_shader_parameter("sun_direction", SUN.normalized())
	return surface


func _saltern(center: Vector3, size: Vector2, yaw: float) -> void:
	var yard := Node3D.new()
	yard.name = "EvaporationCells"
	yard.position = center
	yard.rotation.y = yaw
	_root.add_child(yard)
	var unit := size / Vector2(3, 2)
	var pool_colors := [Color("#397f82"), Color("#4b9793"), Color("#6c9c8f"), Color("#767b88"),
		Color("#6e9e93"), Color("#54928c")]
	var pool := PlaneMesh.new()
	pool.size = unit - Vector2(4, 4)
	for i in 6:
		var x := (i % 3 - 1) * unit.x
		var z := (float(i >= 3) - 0.5) * unit.y
		var surface := _salt_surface()
		surface.set_shader_parameter("saltern", true)
		surface.set_shader_parameter("brine_tint", pool_colors[i])
		_mesh(yard, "Brine", pool, surface, Vector3(x, -0.25, z), false)
	for i in 4:
		var x := (i - 1.5) * unit.x
		_box(_concrete, Vector3(x, -0.095, 0), Vector3(3.9, 0.48, size.y + 4.1))
		_box(_gypsum, Vector3(x + 0.85, 0.15, 0), Vector3(1.65, 0.12, size.y + 3.9))
	for i in 3:
		var z := (i - 1.0) * unit.y
		_box(_concrete, Vector3(0, -0.095, z), Vector3(size.x + 4.0, 0.48, 3.9))
		_box(_gypsum, Vector3(0, 0.15, z + 0.85), Vector3(size.x + 3.9, 0.13, 1.60))
	_flush(yard)


func _pump_house() -> void:
	var pump := _site("PumpStation", 1024, -56)
	_box(_concrete, Vector3(0, -0.21, 1), Vector3(54, 0.63, 36))
	_shed(Vector3(-9, 0, 7), Vector3(25, 6.8, 14), "BRINE PUMPHOUSE")
	_tank(Vector3(8, 0, -6), 5.35, 15.0)
	_tank(Vector3(21, 0, -4), 4.15, 20.5)
	_cylinder(_iron, Vector3(-22, 0.0, -6), Vector3(-22, 23.5, -6), 1.10)
	_cylinder(_concrete, Vector3(-22, 0.0, -6), Vector3(-22, 4.9, -6), 1.56)
	_cylinder(_shade, Vector3(-22, 22.6, -6), Vector3(-22, 23.7, -6), 1.24)
	for top in [7.8, 14.4, 20.0]:
		_cylinder(_gypsum, Vector3(-22, top, -6), Vector3(-22, top + 0.85, -6), 1.126)
	var pipe_points := [Vector3(-18, 3.1, 16.5), Vector3(9, 3.1, 16.5), Vector3(12, 5.6, 15.4),
		Vector3(12, 11.6, 4), Vector3(12, 11.6, -5), Vector3(23, 11.6, -5)]
	_pipe_run(pipe_points, 0.82)
	_pipe_run([Vector3(9, 16.6, -6), Vector3(9, 16.6, -15),
		Vector3(21, 19.2, -15), Vector3(21, 19.2, -4)], 0.67)
	for x in [-14, -4, 7]:
		_box(_shade, Vector3(x, 1.25, 16.5), Vector3(1.1, 2.5, 1.32))
	for x in [-25, 20]:
		_box(_iron, Vector3(x, 1.25, 11), Vector3(1.8, 2.5, 3))
	_flush(pump)
	var access := Node3D.new()
	access.name = "PumpAccessCauseway"
	_root.add_child(access)
	var first := pump.transform * Vector3(0.8, 0.0, -15.6)
	var junction := Vector3(1004, 0, 201)
	var last := Vector3(1062, 0, 195)
	_raised_link(first, junction)
	_raised_link(junction, last)
	_pipe_run([first + Vector3(0, 1.2, -2.8), junction + Vector3(0, 1.2, -2.8),
		last + Vector3(0, 1.2, -2.8)], 0.27)
	_flush(access)

func _raised_link(a: Vector3, b: Vector3) -> void:
	var midpoint := (a + b) * 0.5
	var size := a.distance_to(b)
	var yaw := atan2(a.x - b.x, a.z - b.z)
	var floor := Basis(Vector3.UP, yaw)
	_store(_boxes, _concrete, Transform3D(floor.scaled_local(Vector3(7.6, 0.68, size + 1.1)),
		midpoint + Vector3.DOWN * 0.13))
	_store(_boxes, _iron, Transform3D(floor.scaled_local(Vector3(5.9, 0.16, size + 0.9)),
		midpoint + Vector3.UP * 0.255))
	for side: float in [-1.0, 1.0]:
		_store(_boxes, _gypsum, Transform3D(floor.scaled_local(Vector3(0.7, 0.20, size + 0.95)),
			midpoint + floor.x * side * 3.25 + Vector3.UP * 0.26))

func _salt_works() -> void:
	var works := _site("SettlingWorks", 1875, 62)
	_box(_concrete, Vector3(0, -0.23, 0), Vector3(66, 0.72, 39))
	_shed(Vector3(-12, 0, -3), Vector3(28, 7.6, 15.5), "SALT WORKS")
	for x in [7.5, 14.8, 22.4]:
		_cylinder(_iron, Vector3(x, 3.5, -8), Vector3(x, 10.3, -8), 2.8)
		_cylinder(_gypsum, Vector3(x, 9.85, -8), Vector3(x, 10.55, -8), 2.92)
		for dx in [-2.0, 2.0]:
			_box(_shade, Vector3(x + dx, 1.90, -8), Vector3(0.72, 3.8, 2.6))
		_pipe_run([Vector3(x, 0.8, -4), Vector3(x, 2.8, -4), Vector3(x, 4.5, -7)], 0.48)
	var belt := [Vector3(1, 3.9, -0.3), Vector3(18.7, 13.8, 11.7)]
	for offset in [-1.1, 1.1]:
		var span := Vector3(0, 0, offset)
		_cylinder(_iron, belt[0] + span, belt[1] + span, 0.39)
	_cylinder(_roof, belt[0], belt[1], 1.05)
	_box(_concrete, Vector3(15.7, 5.3, 9.8), Vector3(1.1, 10.6, 1.1))
	for entry in [[Vector3(20, -0.08, 11), 9.0, 5.1], [Vector3(8, -0.08, 15.2), 7.2, 3.9],
			[Vector3(-13, -0.08, 16), 6.4, 3.4]]:
		_landform(works, entry[0], Vector2(float(entry[1]), float(entry[1]) * 0.75),
			float(entry[2]), 1, (_quality + 1) * 9 + 10)
	_flush(works)


func _outfall() -> void:
	var outfall := _site("SaltOutfall", 2909, -53)
	_box(_concrete, Vector3(0, 0.46, 0), Vector3(29, 1.4, 18))
	_shed(Vector3(-7, 0.80, -3), Vector3(16.6, 5.1, 9.5), "WEST SLUICE")
	for x in [3.5, 10.4]:
		_box(_concrete, Vector3(x, 2.7, 5.9), Vector3(4.8, 5.4, 3.3))
		_box(_shade, Vector3(x, 1.2, 7.59), Vector3(2.6, 2.4, 0.13))
		_cylinder(_iron, Vector3(x, 4.45, 7.65), Vector3(x, 4.45, 10.55), 1.35)
		_cylinder(_gypsum, Vector3(x, 4.45, 10.51), Vector3(x, 4.45, 10.77), 1.5)
		_cylinder(_shade, Vector3(x, 4.45, 10.76), Vector3(x, 4.45, 10.82), 0.96)
	_pipe_run([Vector3(-12, 2.2, 3.0), Vector3(-12, 2.2, 11.0),
		Vector3(14.0, 2.2, 11.0), Vector3(19.4, 0.32, 16.0)], 0.58)
	_flush(outfall)


func _shed(center: Vector3, size: Vector3, sign_text: String) -> void:
	var half_width := size.x * 0.5
	var half_depth := size.z * 0.5
	var front := center + Vector3(0, 0, half_depth)
	_box(_concrete, center + Vector3.UP * 0.32, Vector3(size.x + 0.95, 0.64, size.z + 0.95))
	_box(_gypsum, center + Vector3.UP * (size.y * 0.5 + 0.36), size)
	_box(_iron, front + Vector3(0, 0.96, 0.07), Vector3(size.x + 0.08, 0.52, 0.13))
	for side: float in [-1.0, 1.0]:
		var roof := center + Vector3(0, size.y + 1.15, side * half_depth * 0.50)
		_box(_roof, roof, Vector3(size.x + 1.5, 0.27, (half_depth + 1.0) * 1.03), -side * 0.17)
		var eave := center + Vector3(0, size.y + 0.45, side * (half_depth + 0.65))
		_box(_shade, eave, Vector3(size.x + 1.50, 0.18, 0.21))
	_box(_roof, center + Vector3(0, size.y + 1.89, 0), Vector3(size.x + 1.4, 0.24, 0.37))
	for side: float in [-1.0, 1.0]:
		var wall := center + Vector3(side * (half_width + 0.08), size.y * 0.51, 0)
		_box(_concrete, wall, Vector3(0.15, size.y * 0.94, size.z - 0.18))
	for i in range(1, floori(size.x / 0.89)):
		var x := -half_width + i * 0.89
		if absf(x) > 2.5:
			_box(_concrete, front + Vector3(x, size.y * 0.50 + 0.36, 0.098), Vector3(0.035, size.y * 0.93, 0.13))
	_box(_shade, front + Vector3(0, 2.0, 0.20), Vector3(4.3, 3.73, 0.16))
	_box(_roof, front + Vector3(0, 1.94, 0.29), Vector3(3.80, 3.50, 0.19))
	for i in 4:
		var band_height := 0.55 + i * 0.71
		_box(_shade, front + Vector3(0, band_height, 0.395), Vector3(3.75, 0.022, 0.02))
	for side: float in [-1.0, 1.0]:
		var window := front + Vector3(side * size.x * 0.29, size.y * 0.59, 0.16)
		_box(_shade, window, Vector3(2.89, 1.26, 0.26))
		_box(_glass, window + Vector3(0, 0, 0.145), Vector3(2.64, 1.04, 0.06))
		_box(_concrete, window + Vector3(0, 0, 0.184), Vector3(0.07, 1.1, 0.024))
	var nameplate := front + Vector3(0, size.y - 0.48, 0.32)
	_box(_iron, nameplate, Vector3(size.x * 0.63, 1.17, 0.29))
	_label(nameplate + Vector3(0, 0, 0.16), sign_text)


func _tank(at: Vector3, radius: float, height: float) -> void:
	_cylinder(_concrete, at, at + Vector3.UP * 1.12, radius + 0.64)
	_cylinder(_gypsum, at + Vector3.UP * 0.94, at + Vector3.UP * height, radius)
	_cylinder(_roof, at + Vector3.UP * height, at + Vector3.UP * (height + 0.68), radius + 0.15)
	for ratio in [0.19, 0.46, 0.75]:
		var seam := at + Vector3.UP * (height * float(ratio))
		_cylinder(_iron, seam, seam + Vector3.UP * 0.205, radius + 0.045)
	_cylinder(_shade, at + Vector3.UP * (height + 0.55), at + Vector3.UP * (height + 1.7), radius * 0.27)
	_box(_shade, at + Vector3(0.0, height * 0.51, radius + 0.14), Vector3(0.14, height * 0.94, 0.16))
	for i in range(2, floori(height * 1.6)):
		if _quality == 0 and i % 2 == 0:
			continue
		_box(_iron, at + Vector3(0.0, 0.45 + i * 0.57, radius + 0.17), Vector3(0.72, 0.072, 0.16))


func _pipe_run(points: Array, radius: float) -> void:
	for i in range(1, points.size()):
		_cylinder(_pipe, points[i - 1], points[i], radius)
		var line: Vector3 = (points[i] - points[i - 1]).normalized()
		_cylinder(_iron, points[i - 1] - line * 0.07, points[i - 1] + line * 0.42, radius * 1.26)


func _label(at: Vector3, words: String) -> void:
	var plaque := Label3D.new()
	plaque.text = words
	plaque.font = DISPLAY_FONT
	plaque.font_size = 68
	plaque.pixel_size = 0.0134
	plaque.modulate = Color("#ffebc8")
	plaque.outline_size = 0
	plaque.double_sided = false
	plaque.shaded = true
	plaque.visibility_range_end = 280.0
	plaque.position = at
	_active_site.add_child(plaque)


var _active_site: Node3D

func _site(title: String, station: float, offset: float) -> Node3D:
	var marker := Node3D.new()
	marker.name = title
	marker.position = _road(station, offset)
	var toward_road := _track.position_at(station) - marker.position
	marker.basis = Basis.looking_at(-toward_road, Vector3.UP)
	_root.add_child(marker)
	_active_site = marker
	return marker


func _horizon() -> void:
	var ridges := [
		[Vector3(-130, -0.31, -505), Vector2(232, 117), 132.0, 29],
		[Vector3(150, -0.31, -498), Vector2(202, 120), 83.0, 31],
		[Vector3(425, -0.31, -481), Vector2(166, 105), 69.0, 42],
		[Vector3(675, -0.31, -445), Vector2(194, 120), 93.0, 53],
		[Vector3(988, -0.31, -375), Vector2(162, 171), 133.0, 64],
		[Vector3(1194, -0.31, -161), Vector2(150, 186), 72.0, 85],
		[Vector3(1406, -0.31, 94), Vector2(192, 145), 119.0, 96],
		[Vector3(1240, -0.31, 412), Vector2(137, 125), 78.0, 91],
		[Vector3(1180, -0.31, 654), Vector2(161, 194), 96.0, 34],
		[Vector3(822, -0.31, 940), Vector2(219, 135), 125.0, 79],
		[Vector3(492, -0.31, 1071), Vector2(169, 134), 73.0, 83],
		[Vector3(91, -0.31, 1165), Vector2(365, 155), 136.0, 17],
		[Vector3(-369, -0.31, 971), Vector2(196, 122), 103.0, 23],
		[Vector3(-638, -0.31, 683), Vector2(188, 203), 106.0, 40],
		[Vector3(-599, -0.31, 260), Vector2(130, 154), 76.0, 71],
		[Vector3(-558, -0.31, -49), Vector2(148, 128), 86.0, 72],
	]
	for entry in ridges:
		_landform(_root, entry[0], entry[1], entry[2], 0, entry[3])


func _landform(parent: Node3D, at: Vector3, extent: Vector2, height: float, kind: int, seed: int) -> void:
	var random := RandomNumberGenerator.new()
	random.seed = seed
	var form := SurfaceTool.new()
	form.begin(Mesh.PRIMITIVE_TRIANGLES)
	var sides := 38 if _quality > 0 else 22
	var levels := [0.0, 0.16, 0.34, 0.48, 0.58, 0.76, 0.86, 1.0]
	var radius := [1.0, 0.84, 0.62, 0.55, 0.51, 0.48, 0.385, 0.365]
	var strata := [Color("#73402f"), Color("#925238"), Color("#976247"), Color("#9e6c50"),
		Color("#7c4335"), Color("#9d6146"), Color("#8f503b"), Color("#a0654c")]
	if kind == 1:
		levels = [0.0, 0.12, 0.46, 0.75, 1.0]
		radius = [1.0, 0.90, 0.59, 0.32, 0.09]
		strata = [Color("#b7ab93"), Color("#dfdac6"), Color("#e7dec3"), Color("#e8e1d3"), Color("#fff2d7")]
	elif seed % 3 == 0:
		radius = [1.0, 0.72, 0.54, 0.45, 0.39, 0.29, 0.21, 0.14]
	elif seed % 3 == 1:
		radius = [1.0, 0.86, 0.69, 0.62, 0.58, 0.56, 0.50, 0.47]
	var strip := random.randf_range(0.0, TAU)
	var outline := PackedFloat32Array()
	var crests := PackedFloat32Array()
	for i in sides:
		outline.append(random.randf_range(0.906, 1.094))
		crests.append(random.randf_range(-0.035, 0.042))
	var rings: Array[PackedVector3Array] = []
	for level in levels.size():
		var vertices := PackedVector3Array()
		for i in sides:
			var angle := strip + TAU * i / sides
			var lip := 1.0 + sin(angle * 3.0 + strip) * 0.16
			lip += sin(angle * 9.0 + level * 0.27) * 0.049 + sin(angle * 4.0 + level * 0.51) * 0.075
			var scale: float = outline[i] * lip * radius[level]
			var y: float = height * (levels[level] + crests[i] * levels[level]
				+ sin(angle * 3.0 + strip) * float(levels[level]) * 0.045)
			vertices.append(Vector3(extent.x * cos(angle) * scale + levels[level] * extent.x * 0.09,
				y, extent.y * sin(angle) * scale - levels[level] * extent.y * 0.066))
		rings.append(vertices)
	var normals: Array[PackedVector3Array] = []
	for level in rings.size():
		var row := PackedVector3Array()
		for i in sides:
			var flat := rings[level][(i + 1) % sides] - rings[level][posmod(i - 1, sides)]
			var slope := rings[mini(level + 1, rings.size() - 1)][i] - rings[maxi((level - 1), 0)][i]
			row.append(slope.cross(flat).normalized())
		normals.append(row)
	for level in range(1, rings.size()):
		for i in sides:
			var next := (i + 1) % sides
			var lower := rings[level - 1]
			var upper := rings[level]
			var color: Color = strata[level].darkened(random.randf_range(0.0, 0.055))
			var low_n := normals[level - 1]
			var high_n := normals[level]
			_face(form, lower[i], lower[next], upper[i], color, [low_n[i], low_n[next], high_n[i]])
			_face(form, lower[next], upper[next], upper[i], color, [low_n[next], high_n[next], high_n[i]])
	for i in sides:
		var cap: PackedVector3Array = rings.back()
		_face(form, cap[i], cap[(i + 1) % sides], Vector3(extent.x * 0.09, height * 0.99, -extent.y * 0.066), strata.back())
	_mesh(parent, "Mesa" if kind == 0 else "SaltPile", form.commit(), _mesa if kind == 0 else _gravel, at, kind != 0)


func _roadside() -> void:
	var row := Node3D.new()
	row.name = "RoadsideUtilities"
	_root.add_child(row)
	var last := Vector3(INF, 0, INF)
	for meter in [25, 113, 213, 302, 394, 496, 596, 700, 792, 891, 1181, 1275, 1380,
			1478, 1577, 1672, 1770, 2245, 2330, 2428, 2526, 2627, 2737, 3115, 3230, 3343, 3500, 3617, 3732]:
		var side := -1.0
		if meter > 1140 and meter < 2200:
			side = 1.0
		var p := _road(meter, side * (_track.half_width_at(meter) + _track.shoulder_width_at_side(meter, side) + 4.7))
		if _clearance(p) < 14.3:
			continue
		var right := _track.forward_at(meter).cross(Vector3.UP)
		_cylinder(_iron, p + Vector3.DOWN * 0.16, p + Vector3.UP * 6.55, 0.20)
		_cylinder(_shade, p + Vector3.UP * 5.86 - right * 1.03, p + Vector3.UP * 5.86 + right * 1.03, 0.10)
		for arm in [-0.78, 0.0, 0.78]:
			var insulator := p + Vector3.UP * 5.86 + float(arm) * right
			_cylinder(_gypsum, insulator, insulator + Vector3.UP * 0.28, 0.14)
		if _quality > 0 and p.distance_to(last) < 112:
			var high := Vector3.UP * 6.15
			_cylinder(_shade, last + high, (p + last) * 0.5 + Vector3.UP * 4.9, 0.044)
			_cylinder(_shade, (p + last) * 0.5 + Vector3.UP * 4.9, p + high, 0.044)
		last = p
	_flush(row)
	_gravel_banks()


func _gravel_banks() -> void:
	var random := RandomNumberGenerator.new()
	random.seed = 945
	var stones: Array[Transform3D] = []
	var colors := PackedColorArray()
	var stone := SphereMesh.new()
	stone.radial_segments = 6
	stone.rings = 2
	for i in range(0, int(_track.length), 23 if _quality > 0 else 42):
		var meter := i + random.randf_range(0.0, 16.0)
		var side := -1.0 if (i * 7) % 4 > 1 else 1.0
		var bank := _track.half_width_at(meter) + _track.shoulder_width_at_side(meter, side)
		for j in (4 if _quality > 0 else 2):
			var p := _road(meter + random.randf_range(-3.0, 3.0), side * (bank + random.randf_range(1.1, 8.2)), -0.25)
			if _clearance(p) < bank + 0.35:
				continue
			var span := random.randf_range(0.28, 1.37)
			p.y += span * 0.12
			var pose := Basis(Vector3.UP, random.randf_range(0.0, TAU)).scaled_local(Vector3(span, span * 0.47, span * 0.79))
			stones.append(Transform3D(pose, p))
			var color := Color("#8e674f").lerp(Color("#d5c6a3"), random.randf())
			colors.append(color)
	if stones.is_empty():
		return
	var instances := MultiMesh.new()
	instances.transform_format = MultiMesh.TRANSFORM_3D
	instances.use_colors = true
	instances.mesh = stone
	instances.instance_count = stones.size()
	for i in stones.size():
		instances.set_instance_transform(i, stones[i])
		instances.set_instance_color(i, colors[i])
	var gravel := MultiMeshInstance3D.new()
	gravel.name = "SaltBankStone"
	gravel.multimesh = instances
	gravel.material_override = _gravel
	gravel.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_root.add_child(gravel)


func _road(station: float, offset: float, lift := 0.0) -> Vector3:
	return _track.position_at(station) + _track.forward_at(station).cross(Vector3.UP) * offset + Vector3.UP * lift


func _clearance(point: Vector3) -> float:
	var best := INF
	var flat := Vector2(point.x, point.z)
	for i in range(0, _track.points.size(), 11):
		var sample := _track.points[i]
		best = minf(best, flat.distance_squared_to(Vector2(sample.x, sample.z)))
	return sqrt(best)


func _face(batch: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, color: Color, normals := []) -> void:
	var normal := (c - a).cross(b - a).normalized()
	var points := [a, b, c]
	for i in 3:
		batch.set_normal(normal if normals.is_empty() else normal.lerp(normals[i], 0.76).normalized())
		batch.set_color(color)
		batch.add_vertex(points[i])


func _box(material: Material, at: Vector3, size: Vector3, pitch := 0.0) -> void:
	var basis := Basis(Vector3.RIGHT, pitch).scaled_local(size)
	_store(_boxes, material, Transform3D(basis, at))


func _cylinder(material: Material, a: Vector3, b: Vector3, radius: float) -> void:
	var span := b - a
	var direction := Basis(Quaternion(Vector3.UP, span.normalized()))
	var basis := direction.scaled_local(Vector3(radius * 2.0, span.length(), radius * 2.0))
	_store(_round, material, Transform3D(basis, (a + b) * 0.5))


func _store(batches: Dictionary, material: Material, pose: Transform3D) -> void:
	if not batches.has(material):
		batches[material] = []
	batches[material].append(pose)


func _flush(parent: Node3D) -> void:
	_emit(parent, _boxes, BoxMesh.new())
	var round_mesh := CylinderMesh.new()
	round_mesh.top_radius = 0.50
	round_mesh.bottom_radius = 0.50
	round_mesh.height = 1.0
	round_mesh.rings = 1
	round_mesh.radial_segments = 16 if _quality > 0 else 10
	_emit(parent, _round, round_mesh)
	_boxes.clear()
	_round.clear()


func _emit(parent: Node3D, batches: Dictionary, shape: Mesh) -> void:
	for material in batches:
		var poses: Array = batches[material]
		var instances := MultiMesh.new()
		instances.transform_format = MultiMesh.TRANSFORM_3D
		instances.mesh = shape
		instances.instance_count = poses.size()
		for i in poses.size():
			instances.set_instance_transform(i, poses[i])
		var batch := MultiMeshInstance3D.new()
		batch.multimesh = instances
		batch.material_override = material
		parent.add_child(batch)


func _material(color: Color, roughness := 0.92) -> StandardMaterial3D:
	var surface := StandardMaterial3D.new()
	surface.albedo_color = color
	surface.roughness = roughness
	return surface


func _mesh(parent: Node3D, title: String, shape: Mesh, material: Material, at: Vector3, shadows: bool) -> void:
	var model := MeshInstance3D.new()
	model.name = title
	model.mesh = shape
	model.material_override = material
	model.position = at
	if not shadows:
		model.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(model)
