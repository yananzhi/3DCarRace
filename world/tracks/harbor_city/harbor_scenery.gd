extends RefCounted

enum Shape { BOX, CYLINDER, TAPER, CONTAINER, CARGO }

const Freight := preload("res://world/tracks/harbor_city/freight.gd")
const LIVERIES := [Color("#a45036"), Color("#32718a"), Color("#b0a78d"), Color("#38786c")]
const CITY := preload("res://world/tracks/harbor_city/bay.glb")
const CLOUDS := preload("res://world/tracks/solana_strait/trade_clouds.png")
const SUN := Vector3(-0.53, 0.84, 0.42)
const ASPHALT := preload("res://world/tracks/harbor_city/harbor_asphalt.gdshader")
const FACADES := preload("res://world/tracks/harbor_city/harbor_facades.gdshader")
const SIGN_FONT := preload("res://art/fonts/BarlowCondensed-BoldItalic.ttf")
const WHITE := Color("#ede5cf")
const CONCRETE := Color("#646e7e")
const DARK_STEEL := Color("#273445")
const BLUE := Color("#3e91a8")
const AMBER := Color("#ffc06b")
const SIGNAL := Color("#eb633f")
const FACTORIES := [Vector3(-65, 0, -302), Vector3(91, 0, -300)]
# Northern inlet, in world XZ. The adjacent lots end at the coping.
const BASIN := Rect2(-187, -690, 178, 307)

var _track: RaceTrack
var _quality: int
var _blocks: Dictionary = {}
var _surfaces: Dictionary = {}
var _materials: Dictionary = {}
var _shapes: Array[Mesh] = []


func build(track: RaceTrack, quality: int) -> void:
	_track = track
	_quality = quality
	_make_shapes()
	_lighting()
	_materials = {
		"stone": _colored_material(0.79),
		"metal": _colored_material(0.41),
		"light": _colored_material(0.6, true),
		"glass": _facade(Vector2(3.15, 3.75), Vector2(0.83, 0.73), 0.32, Color("#283e58")),
		"gallery": _facade(Vector2(2.68, 3.32), Vector2(0.96, 0.83), 0.06, Color("#49889d"), 4),
		"ribbon": _facade(Vector2(2.6, 3.5), Vector2(0.95, 0.54), 0.06, Color("#397293"), 1),
		"shed": _facade(Vector2(3.1, 2.5), Vector2(0.84, 0.71), 0.15, Color("#233c49")),
	}
	var freight := ShaderMaterial.new()
	freight.shader = preload("res://world/tracks/harbor_city/freight.gdshader")
	freight.set_shader_parameter("masks", preload("res://world/tracks/harbor_city/freight_masks.png"))
	_materials["freight"] = freight
	_build_streets()
	_build_blocks()
	_build_landmarks()
	_flush()
	preload("res://world/tracks/harbor_city/harbor_streetlife.gd").new().build(track, quality)


func _lighting() -> void:
	var world := WorldEnvironment.new()
	var environment := Environment.new()
	var sky := Sky.new()
	var sky_material := ShaderMaterial.new()
	sky_material.shader = preload("res://world/tracks/solana_strait/trade_sky.gdshader")
	sky_material.set_shader_parameter("cloud_bank", CLOUDS)
	sky_material.set_shader_parameter("sun_direction", SUN.normalized())
	sky.sky_material = sky_material
	environment.sky = sky
	environment.background_mode = Environment.BG_SKY
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color("#d6e8fa")
	environment.ambient_light_energy = 0.62
	environment.fog_enabled = true
	environment.fog_light_color = Color("#b8dbef")
	environment.fog_density = 0.00108
	environment.fog_sun_scatter = 0.11
	environment.fog_sky_affect = 0.0
	environment.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	world.environment = environment
	_track.add_child(world)
	var sun := DirectionalLight3D.new()
	sun.basis = Basis.looking_at(-SUN, Vector3.UP)
	sun.light_color = Color("#fff5e4")
	sun.light_energy = 0.62
	sun.shadow_enabled = _quality > 0
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.directional_shadow_split_1 = 0.27
	sun.directional_shadow_blend_splits = true
	sun.directional_shadow_fade_start = 0.72
	sun.directional_shadow_max_distance = 94.0
	_track.add_child(sun)


func _build_streets() -> void:
	_land(-590, 590, BASIN.end.y, 320)
	_land(-590, BASIN.position.x, BASIN.position.y, BASIN.end.y)
	_land(BASIN.end.x, 590, BASIN.position.y, BASIN.end.y)
	var count := _track.points.size()
	var step := _track.length / float(count)
	for i in count:
		var from := i * step
		var to := (i + 1) * step
		var a := _track.half_width_at(from)
		var b := _track.half_width_at(to)
		_ribbon("asphalt", from, to, Vector2(-a, a), Vector2(-b, b), 0.0, Color.WHITE)
		var setback := _track.shoulder_width_at(from)
		var next_setback := _track.shoulder_width_at(to)
		for side: float in [-1.0, 1.0]:
			_ribbon("stone", from, to, Vector2(a, a + setback) * side,
				Vector2(b, b + next_setback) * side, 0.022, CONCRETE.darkened(0.22))
			_ribbon("paint", from, to, Vector2(a - 0.24, a - 0.11) * side,
				Vector2(b - 0.24, b - 0.11) * side, 0.028, WHITE)
			var edge0 := (a + setback) * side
			var edge1 := (b + next_setback) * side
			_quad("stone", _at(from, edge0, 0.0), _at(to, edge1, 0.0),
				_at(from, edge0, 0.88), _at(to, edge1, 0.88), CONCRETE, from, to)
			_ribbon("stone", from, to, Vector2(a + setback - 0.01, a + setback + 0.28) * side,
				Vector2(b + next_setback - 0.01, b + next_setback + 0.28) * side, 0.88, CONCRETE.lightened(0.24))
			_ribbon("paint", from, to, Vector2(a + setback + 0.06, a + setback + 0.19) * side,
				Vector2(b + next_setback + 0.06, b + next_setback + 0.19) * side, 0.893,
				AMBER.darkened(0.2) if floori(from / 5.3) % 2 == 0 else DARK_STEEL)
			_ribbon("stone", from, to, Vector2(a + setback + 0.28, a + setback + 4.35) * side,
				Vector2(b + next_setback + 0.28, b + next_setback + 4.35) * side, 0.12, CONCRETE.darkened(0.27))
	var mark := 13.0
	while mark < _track.length - 28.0:
		for lane: float in [-0.50, 0.0, 0.50]:
			var x0 := _track.half_width_at(mark) * lane
			var x1 := _track.half_width_at(mark + 4.8) * lane
			_ribbon("paint", mark, mark + 4.8, Vector2(x0 - 0.065, x0 + 0.065),
				Vector2(x1 - 0.065, x1 + 0.065), 0.026, AMBER if lane == 0.0 else WHITE.darkened(0.12))
		mark += 13.0
	var half_width := _track.half_width_at(0.0) - 0.32
	for row in 2:
		for tile in 28:
			var left := lerpf(-half_width, half_width, float(tile) / 28.0)
			var strip := Vector2(left, left + half_width / 14.0)
			_ribbon("paint", (row - 1) * 0.48, row * 0.48, strip, strip, 0.030,
				WHITE if (tile + row) % 2 == 0 else DARK_STEEL)
	for slot in 6:
		var start := _track.grid_position(slot)
		for side: float in [-1.0, 1.0]:
			var edge := start.y + side * 1.31
			var line := Vector2(edge - 0.07, edge + 0.07)
			var cap := Vector2(edge, edge - side * 0.62)
			_ribbon("paint", start.x - 2.8, start.x + 1.75, line, line, 0.026, WHITE)
			_ribbon("paint", start.x + 1.61, start.x + 1.75, cap, cap, 0.028, WHITE)
	for s in range(12, floori(_track.length), 24):
		_street_lamp(s, -1.0)
		if s % 48 < 20:
			_street_lamp(s + 8.0, 1.0)
	for s: float in [202.0, 466.0, 681.0, 1006.0, 1364.0, 1518.0]:
		_corner_signs(s)


func _land(west: float, east: float, north: float, south: float) -> void:
	_box("plaza", Vector3((west + east) * 0.5, -0.58, (north + south) * 0.5),
		Vector3(east - west, 1.0, south - north), Color("#728489"))


func _street_lamp(distance: float, side: float) -> void:
	var edge := (_track.half_width_at(distance) + 2.7) * side
	var frame := _road_basis(distance)
	_box("metal", _at(distance, edge, 3.65), Vector3(0.21, 7.3, 0.21), DARK_STEEL, frame)
	_box("stone", _at(distance, edge, 0.44), Vector3(0.42, 0.66, 0.42), CONCRETE, frame)
	_box("metal", _at(distance, edge - 0.72 * side, 7.20), Vector3(0.17, 0.14, 1.65), DARK_STEEL, frame)
	_box("metal", _at(distance, edge - 0.51 * side, 6.78), Vector3(0.085, 0.095, 1.34),
		CONCRETE, frame.rotated(frame.x, side * 0.67))
	_box("metal", _at(distance, edge - 1.45 * side, 7.23), Vector3(0.51, 0.17, 0.74), DARK_STEEL, frame)
	_box("light", _at(distance, edge - 1.45 * side, 7.10), Vector3(0.43, 0.13, 0.64), AMBER, frame)


func _corner_signs(distance: float) -> void:
	var bend := _track.forward_at(distance - 10.0).cross(_track.forward_at(distance + 34.0)).y
	var side := -1.0 if bend < 0.0 else 1.0
	for i in 5:
		var mark := distance + i * 5.0
		var edge := (_track.half_width_at(mark) + 2.02) * side
		var frame := _road_basis(mark).rotated(Vector3.UP, side * 0.34)
		var place := _at(mark, edge, 1.55)
		_box("metal", place - Vector3.UP * 0.77, Vector3(0.14, 1.6, 0.14), DARK_STEEL)
		_box("stone", place, Vector3(0.19, 0.82, 1.40), DARK_STEEL, frame)
		for angle: float in [-0.70, 0.70]:
			var arrow := frame.rotated(frame.x, angle * side)
			_box("light", place + Vector3.UP * angle * 0.27 + frame.z * side * 0.12,
				Vector3(0.225, 0.12, 0.52), AMBER, arrow)


func _build_blocks() -> void:
	var city := CITY.instantiate() as Node3D
	city.name = "SunnyBay"
	var finish := ShaderMaterial.new()
	finish.shader = preload("res://world/tracks/harbor_city/bay.gdshader")
	finish.set_shader_parameter("cloud_bank", CLOUDS)
	finish.set_shader_parameter("sun_direction", SUN.normalized())
	for building: MeshInstance3D in city.find_children("*", "MeshInstance3D", true, false):
		building.material_override = finish
		if _quality == 0 or building.name.begins_with("Horizon"):
			building.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_track.add_child(city)


func _build_landmarks() -> void:
	_skybridge(59.0, 17.4, false)
	_skybridge(143.0, 12.7, false)
	_skybridge(483.0, 11.5, true)
	_skybridge(1314.0, 12.4, true)
	_gantry(8.0, "HARBOR CITY", "START  /  FINISH")
	_gantry(572.0, "PORT DISTRICT", "02   /   LOOP")
	_gantry(_track.length - 109.0, "CENTRAL AVENUE", "01   /   GRID")
	for center: Vector3 in FACTORIES:
		_factory(center)
	for x in [76, 107, 138, 169]:
		_container_row(Vector3(x, 0, -389), (posmod(x, 3) + 1) * 2)
	_quayside()
	_station(350.0)
	_station(_track.length - 207.0)
	var palms := preload("res://world/tracks/solana_strait/strait_palms.gd").new()
	for along: float in [30.0, 103.0, 178.0, 270.0, 409.0, 1126.0, 1210.0, 1450.0, 1490.0, 1570.0]:
		for side: float in [-1.0, 1.0]:
			var station := along if side < 0.0 else along + 6.0
			var bed := _sidewalk_planter(station, side)
			palms.plant(bed, 5.9 + 1.25 * sin(station), station * 0.67)
	palms.flush(_track)


func _skybridge(distance: float, deck: float, rail: bool) -> void:
	var frame := _road_basis(distance)
	var width := 45.0 if not rail else 62.0
	var depth := 5.1 if not rail else 7.3
	_box("metal", _at(distance, 0, deck - 0.29), Vector3(depth + 0.54, 0.90, width),
		DARK_STEEL if not rail else CONCRETE, frame)
	for i in range(-9, 10):
		var along := i * width / 19.7
		_box("light", _at(distance, along, deck - 0.77),
			Vector3(1.2, 0.047, 1.10), AMBER if rail else Color("#a5d4df"), frame)
	if rail:
		for side: float in [-1.0, 1.0]:
			_box("metal", _at(distance + side * depth * 0.47, 0, deck + 0.35),
				Vector3(0.28, 0.57, width), DARK_STEEL, frame)
		for lane in range(-1, 2):
			_box("metal", _at(distance + lane * 1.8, 0, deck + 0.18),
				Vector3(0.24, 0.15, width), DARK_STEEL, frame)
	else:
		_box("gallery", _at(distance, 0, deck + 1.64), Vector3(depth, 3.32, width), Color("#3b6277"), frame)
		_box("metal", _at(distance, 0, deck + 3.42), Vector3(depth + 0.44, 0.43, width), DARK_STEEL, frame)
		for side: float in [-1.0, 1.0]:
			for rib in range(-8, 9):
				var center := _at(distance, rib * 2.68, deck + 1.64) + frame.x * depth * 0.508 * side
				_box("metal", center, Vector3(0.17, 3.37, 0.14), CONCRETE, frame)
			_box("light", _at(distance, 0, deck + 3.16) + frame.x * depth * 0.514 * side,
				Vector3(0.12, 0.085, width - 0.6), BLUE.lightened(0.38), frame)
	for side: float in [-1.0, 1.0]:
		var offset := (_track.half_width_at(distance) + 6.0) * side
		_box("stone", _at(distance, offset, deck * 0.47), Vector3(2.2, deck * 0.94, 2.0), CONCRETE.darkened(0.26), frame)
		_box("stone", _at(distance, offset, deck - 1.28), Vector3(depth * 0.91, 1.6, 2.84), CONCRETE, frame)
		_box("stone", _at(distance, offset, 0.61), Vector3(2.68, 1.22, 2.47), CONCRETE, frame)
		for end: float in [-1, 1]:
			var haunch := _at(distance, offset, deck - 2.61) + frame.x * end * 1.42
			_box("stone", haunch, Vector3(0.62, 2.44, 1.82), CONCRETE.darkened(0.12),
				frame.rotated(frame.z, -end * 0.79))
		# Drain on the road-facing side, fixed to the pier with two clips.
		var pipe := offset - 1.09 * side
		_box("metal", _at(distance, pipe, deck * 0.45), Vector3(0.19, deck * 0.9, 0.18), DARK_STEEL, frame)
		for height: float in [1.86, deck - 2.8]:
			_box("metal", _at(distance, pipe, height), Vector3(0.27, 0.13, 0.23), CONCRETE.lightened(0.28), frame)


func _gantry(distance: float, heading: String, caption: String) -> void:
	var frame := _road_basis(distance)
	var offset := _track.half_width_at(distance) + 3.55
	for side: float in [-1.0, 1.0]:
		_box("metal", _at(distance, side * offset, 4.05), Vector3(0.58, 8.1, 0.55), DARK_STEEL, frame)
	_box("metal", _at(distance, 0, 7.95), Vector3(0.72, 0.52, offset * 2.05), DARK_STEEL, frame)
	_box("stone", _at(distance, 0, 7.66), Vector3(0.8, 2.08, 11.3), Color("#172e43"), frame)
	_box("light", _at(distance - 0.435, 0, 8.62), Vector3(0.07, 0.105, 11.0), AMBER, frame)
	_label(heading, _at(distance - 0.495, 0, 7.99), frame, WHITE, 86, 0.0085)
	_label(caption, _at(distance - 0.503, 0, 7.14), frame, AMBER, 37, 0.009)


func _station(distance: float) -> void:
	var frame := _road_basis(distance)
	var edge := _track.half_width_at(distance) + 4.65
	_box("glass", _at(distance, edge, 1.45), Vector3(11.0, 2.9, 2.15), BLUE.darkened(0.46), frame)
	_box("metal", _at(distance, edge, 3.02), Vector3(11.4, 0.31, 2.56), DARK_STEEL, frame)
	_box("light", _at(distance, edge - 1.23, 2.97), Vector3(11.2, 0.115, 0.12), BLUE.lightened(0.38), frame)


func _factory(center: Vector3) -> void:
	if center.x < 0:
		# The western elevator's gallery links five grain bins to its tall loading head.
		var silo := center + Vector3(-12, 0, -15)
		for bin in 5:
			var base := silo + Vector3.RIGHT * 6.3 * bin
			# Leave some headroom for the sunlit flank of each cylinder.
			var cement := Color("#7c7567").darkened(0.035 * (bin % 3))
			_prop("stone", base + Vector3.UP * 12.8, Vector3(6.8, 25.6, 6.8),
				cement, Basis.IDENTITY, Shape.CYLINDER)
			_prop("metal", base + Vector3.UP * 26.35, Vector3(7, 1.5, 7),
				Color("#5a7976"), Basis.IDENTITY, Shape.TAPER)
			for y: float in [7.6, 22.4]:
				_prop("metal", base + Vector3.UP * y, Vector3(6.94, 0.28, 6.94),
					Color("#806f63"), Basis.IDENTITY, Shape.CYLINDER)
		_box("ribbon", silo + Vector3(12.5, 27.8, 0), Vector3(29.5, 2.4, 2.4), Color("#819c96"))
		_box("shed", silo + Vector3(28.4, 18.2, 0), Vector3(5.7, 36.4, 7.1), Color("#a58b69"))
		_box("metal", silo + Vector3(28.4, 36.5, 0), Vector3(6.1, 0.5, 7.5), DARK_STEEL)
		_container_row(center + Vector3(22, 0, 7), 5)
		return
	for i in 3:
		var stack := center + Vector3(-9.0 + 8.0 * i, 0, -12.0)
		var height := 30.0 + 6.0 * i
		_prop("stone", stack + Vector3.UP * height * 0.5, Vector3(3.3, height, 3.3),
			Color("#77717b"), Basis.IDENTITY, Shape.CYLINDER)
		for band in 4:
			var color := Color("#98585a") if band % 2 == 0 else Color("#a9a7a8")
			_prop("stone", stack + Vector3.UP * (height - 1.1 - 2.4 * band), Vector3(3.36, 1.45, 3.36),
				color, Basis.IDENTITY, Shape.CYLINDER)
		_prop("metal", stack + Vector3.UP * height, Vector3(3.7, 0.47, 3.7), DARK_STEEL, Basis.IDENTITY, Shape.CYLINDER)
		_box("light", stack + Vector3(1.62, height + 0.3, 0), Vector3(0.42, 0.32, 0.42), SIGNAL)
	for i in 2:
		var tank := center + Vector3(21 + 12.0 * i, 0, -3.5)
		_prop("metal", tank + Vector3.UP * 3.2, Vector3(9.2, 6.4, 9.2),
			Color("#a59ba0"), Basis.IDENTITY, Shape.CYLINDER)
		_prop("stone", tank + Vector3.UP * 6.47, Vector3(9.42, 0.46, 9.42),
			Color("#b5a99d"), Basis.IDENTITY, Shape.CYLINDER)
		_box("metal", tank + Vector3(0, 3, 4.64), Vector3(0.63, 6.0, 0.20), DARK_STEEL)
	_container_row(center + Vector3(20.0, 0, 10.1), 6)


func _container_row(origin: Vector3, units: int) -> void:
	# The apron is 8 cm below the track datum. Stack from the castings, not the skin.
	var close := origin.z > -380
	for i in units:
		var base := origin + Vector3((Freight.SIZE.x + 0.23) * (i % 3),
			floorf(i / 3.0) * Freight.SIZE.y - 0.08, 0)
		_container(base, i + roundi(absf(origin.x)), close)


func _container(base: Vector3, index: int, close: bool, frame := Basis.IDENTITY) -> void:
	var strip := posmod(index, LIVERIES.size())
	var tint: Color = LIVERIES[strip]
	tint.a = strip / 3.0
	_prop("freight", base, Vector3.ONE, tint, frame, Shape.CONTAINER if close else Shape.CARGO)


func _quayside() -> void:
	var pool := MeshInstance3D.new()
	pool.name = "TidalBasin"
	var plane := PlaneMesh.new()
	plane.size = BASIN.size
	pool.mesh = plane
	var water := ShaderMaterial.new()
	water.shader = preload("res://world/tracks/harbor_city/harbor_water.gdshader")
	pool.material_override = water
	pool.position = Vector3(BASIN.get_center().x, -0.82, BASIN.get_center().y)
	pool.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_track.add_child(pool)
	var quay := Vector3(BASIN.get_center().x, 0, BASIN.end.y)
	_box("stone", quay, Vector3(BASIN.size.x, 0.52, 1.22), CONCRETE)
	for i in range(-8, 9):
		var base := quay + Vector3.RIGHT * i * 10.0
		_box("metal", base + Vector3(0, -0.35, -0.68), Vector3(1.35, 1.66, 0.51), DARK_STEEL)
		_box("metal", base + Vector3(0, 0.56, 0), Vector3(0.38, 0.64, 0.38), AMBER)
		_box("metal", base + Vector3(0, 0.89, 0), Vector3(0.72, 0.15, 0.44), AMBER)
	for x: float in [-143, -51]:
		_port_crane(Vector3(x, 0, -374))
	for x: float in [-126, -84, -28]:
		_container_row(Vector3(x, 0, -370), 5)
	# Low coastal freighter across the berth, with stacked loads and a wheelhouse.
	var hull := quay + Vector3(0, 1.04, -34)
	_box("metal", hull, Vector3(91, 4.1, 13), Color("#314055"))
	_box("metal", hull + Vector3.UP * 1.78, Vector3(91.2, 0.43, 13.2), Color("#b4523c"))
	# Hatch covers run fore and aft. Leave the central hatch one tier lower.
	var frame := Basis(Vector3.UP, PI * 0.5)
	for bay in 10:
		var hatch := hull + Vector3(-40.0 + 6.55 * bay, 2.14, 0)
		_box("metal", hatch, Vector3(6.3, 0.18, 11.4), DARK_STEEL)
		for slot in 4:
			var base := hatch + Vector3(0, 0.09, (slot - 1.5) * 2.64)
			for tier in (1 if bay in [4, 5] else 2):
				_container(base + Vector3.UP * tier * Freight.SIZE.y,
					bay * 7 + slot * 3 + tier * 2 + floori(bay * 0.5), false, frame)
	var bridge := hull + Vector3.RIGHT * 34
	_box("stone", bridge + Vector3.UP * 5.3, Vector3(12, 6.6, 10), WHITE)
	_box("ribbon", bridge + Vector3.UP * 9.9, Vector3(13, 2.7, 12), WHITE)
	_box("metal", bridge + Vector3.UP * 14.4, Vector3(0.27, 6.7, 0.27), DARK_STEEL)
	_box("light", bridge + Vector3.UP * 17.8, Vector3(0.38, 0.33, 0.38), SIGNAL)


func _port_crane(center: Vector3) -> void:
	var paint := Color("#cb6840")
	for side: float in [-1.0, 1.0]:
		var x := side * 13.0
		_box("metal", center + Vector3(x, 16.5, 0), Vector3(1.22, 33.0, 1.25), paint)
		_box("stone", center + Vector3(x, 0.95, 0), Vector3(3.2, 1.90, 5.9), DARK_STEEL)
		_box("metal", center + Vector3(x - side * 2.3, 29.0, 0), Vector3(0.72, 6.8, 0.66),
			paint, Basis(Vector3.BACK, side * 0.68))
		for foot: float in [-1, 1]:
			_box("metal", center + Vector3(x, 8.9, foot * 1.21), Vector3(0.79, 14.8, 0.83),
				paint, Basis(Vector3.RIGHT, -foot * 0.17))
		_box("light", center + Vector3(x, 33.98, 0), Vector3(0.42, 0.48, 0.42), SIGNAL)
	for height: float in [30.0, 33.4]:
		_box("metal", center + Vector3(0, height, 0), Vector3(34.5, 0.66, 1.10), paint)
	for bay in range(-6, 7):
		_box("metal", center + Vector3(bay * 2.64, 31.7, 0), Vector3(0.27, 4.30, 0.46), paint,
			Basis(Vector3.BACK, 0.66 if bay % 2 else -0.66))
	var trolley := center + Vector3(5.4, 29.32, 0)
	_box("metal", trolley, Vector3(6.6, 0.95, 3.1), DARK_STEEL)
	_box("glass", trolley + Vector3(-1.7, -1.83, 2.58), Vector3(2.56, 2.79, 2.48), AMBER)
	# The head beam runs along the box. Both end beams lock into the four sockets.
	var drop := 14.0 if center.x < -100 else 18.0
	var lift := trolley - Vector3.UP * drop
	_box("metal", lift + Vector3.UP * 0.42, Vector3(5.8, 0.52, 0.87), AMBER)
	for end: float in [-1, 1]:
		var head := lift + Vector3.RIGHT * end * Freight.PIN.y
		_box("metal", head + Vector3.UP * 0.32, Vector3(0.32, 0.4, Freight.SIZE.x), AMBER)
		for side: float in [-1, 1]:
			var lock := head + Vector3.BACK * side * Freight.PIN.x
			_box("metal", lock + Vector3.UP * 0.08, Vector3(0.19, 0.16, 0.17), DARK_STEEL)
			_box("metal", lock + Vector3.UP * (drop * 0.5), Vector3(0.063, drop - 0.94, 0.063), DARK_STEEL)
			_box("light", lock + Vector3(0, 0.35, side * 0.1), Vector3(0.19, 0.12, 0.06), AMBER)
	if center.x > -100:
		_container(lift - Vector3.UP * Freight.SIZE.y, 0, true, Basis(Vector3.UP, PI * 0.5))


func _sidewalk_planter(distance: float, side: float) -> Vector3:
	var frame := _road_basis(distance)
	var lane := (_track.half_width_at(distance) + 4.14) * side
	_box("stone", _at(distance, lane, 0.31), Vector3(4.1, 0.55, 1.68), CONCRETE.darkened(0.23), frame)
	_box("stone", _at(distance, lane, 0.69), Vector3(3.88, 0.45, 1.51), Color("#45584c"), frame)
	return _at(distance, lane, 0.86)


func _label(text: String, place: Vector3, frame: Basis, tint: Color, font_size: int, pixel: float) -> void:
	var sign := Label3D.new()
	sign.text = text
	sign.font = SIGN_FONT
	sign.font_size = font_size
	sign.pixel_size = pixel
	sign.outline_size = 0
	sign.modulate = tint
	_track.add_child(sign)
	sign.transform = Transform3D(Basis(frame.z, frame.y, -frame.x), place)


func _at(distance: float, lateral: float, height: float) -> Vector3:
	return _track.position_at(distance) + _track.forward_at(distance).cross(Vector3.UP) * lateral + Vector3.UP * height


func _road_basis(distance: float) -> Basis:
	var forward := _track.forward_at(distance)
	return Basis(forward, Vector3.UP, forward.cross(Vector3.UP))


func _ribbon(group: String, from: float, to: float, from_edges: Vector2, to_edges: Vector2,
		height: float, tint: Color) -> void:
	_quad(group, _at(from, minf(from_edges.x, from_edges.y), height),
		_at(to, minf(to_edges.x, to_edges.y), height),
		_at(from, maxf(from_edges.x, from_edges.y), height),
		_at(to, maxf(to_edges.x, to_edges.y), height), tint, from, to, from_edges.x > from_edges.y)


func _quad(group: String, a: Vector3, b: Vector3, c: Vector3, d: Vector3, tint: Color,
		from: float, to: float, flip := false) -> void:
	if not _surfaces.has(group):
		var tool := SurfaceTool.new()
		tool.begin(Mesh.PRIMITIVE_TRIANGLES)
		_surfaces[group] = tool
	var surface: SurfaceTool = _surfaces[group]
	_write_quad(surface, a, b, c, d, tint, from, to, flip)


func _write_quad(surface: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, tint: Color,
		from := 0.0, to := 1.0, flip := false) -> void:
	var normal := (c - a).cross(b - a).normalized()
	var corners := [a, b, c, d]
	# UV.x spans a ribbon; UV.y is continuous chainage. Store the changing
	# cross-section in metres so wheel spacing stays fixed through the port.
	var uv := [Vector2(0, from), Vector2(0, to), Vector2(1, from), Vector2(1, to)]
	var width := Vector2(a.distance_to(c), b.distance_to(d))
	for i in [0, 1, 2, 2, 1, 3]:
		surface.set_normal(normal)
		surface.set_color(tint)
		var coord: Vector2 = uv[i]
		if flip:
			coord.x = 1.0 - coord.x
		surface.set_uv(coord)
		surface.set_uv2(Vector2(width[i % 2], 0.0))
		surface.add_vertex(corners[i])


func _make_shapes() -> void:
	var cylinder := CylinderMesh.new()
	cylinder.height = 1.0
	cylinder.top_radius = 0.5
	cylinder.bottom_radius = 0.5
	cylinder.radial_segments = 20 if _quality > 0 else 12
	cylinder.rings = 0
	var taper := cylinder.duplicate() as CylinderMesh
	taper.top_radius = 0.35
	var cargo := Freight.new().build()
	_shapes = [BoxMesh.new(), cylinder, taper, Freight.new().build(cargo), cargo]


func _box(group: String, center: Vector3, size: Vector3, tint: Color, basis := Basis.IDENTITY) -> void:
	_prop(group, center, size, tint, basis, Shape.BOX)


func _prop(group: String, center: Vector3, size: Vector3, tint: Color, basis: Basis, shape: Shape) -> void:
	var cell := Vector2i(floori(center.x / 150.0), floori(center.z / 150.0))
	var key := "%s/%s/%d" % [group, str(cell), shape]
	if not _blocks.has(key):
		_blocks[key] = [group, shape, [], []]
	var block: Array = _blocks[key]
	block[2].append(Transform3D(basis.scaled_local(size), center))
	block[3].append(tint)


func _flush() -> void:
	var asphalt := ShaderMaterial.new()
	asphalt.shader = ASPHALT
	var verge := ShaderMaterial.new()
	verge.shader = preload("res://world/tracks/harbor_city/harbor_verge.gdshader")
	var paint := verge.duplicate() as ShaderMaterial
	paint.set_shader_parameter("paint", true)
	var plaza := verge.duplicate() as ShaderMaterial
	plaza.set_shader_parameter("plaza", true)
	_materials["plaza"] = plaza
	var ribbons := {"asphalt": asphalt, "stone": verge, "paint": paint}
	for material: ShaderMaterial in [asphalt, verge, paint, plaza]:
		material.set_shader_parameter("ground_light", preload("res://world/tracks/harbor_city/harbor_light.png"))
		material.set_shader_parameter("realtime_shadows", _quality > 0)
	for key: String in _surfaces:
		var tool: SurfaceTool = _surfaces[key]
		tool.set_material(ribbons[key])
		var instance := MeshInstance3D.new()
		instance.mesh = tool.commit()
		instance.name = key.capitalize()
		instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_track.add_child(instance)
	for bucket: Array in _blocks.values():
		var multi := MultiMesh.new()
		multi.transform_format = MultiMesh.TRANSFORM_3D
		multi.use_colors = true
		multi.mesh = _shapes[bucket[1]]
		multi.instance_count = bucket[2].size()
		for i in multi.instance_count:
			multi.set_instance_transform(i, bucket[2][i])
			multi.set_instance_color(i, bucket[3][i])
		var instance := MultiMeshInstance3D.new()
		instance.multimesh = multi
		instance.material_override = _materials[bucket[0]]
		instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if \
			_quality > 0 and bucket[0] not in ["light", "plaza"] else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_track.add_child(instance)


func _colored_material(roughness: float, unlit := false) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	material.roughness = roughness
	if unlit:
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	return material


func _facade(bay: Vector2, window: Vector2, lit: float, tint: Color, style := 0) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = FACADES
	material.set_shader_parameter("bay", bay)
	material.set_shader_parameter("window_size", window)
	material.set_shader_parameter("lit_fraction", lit)
	material.set_shader_parameter("glass_color", tint)
	material.set_shader_parameter("facade_style", style)
	return material
