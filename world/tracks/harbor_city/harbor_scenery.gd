extends RefCounted

enum Building { CURVED_TOWER, OFFICE, TERRACES, ROWHOUSES }
enum Shape { BOX, CYLINDER, TAPER, SAWTOOTH, BARREL }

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
const TOWERS := [
	Color("#344a60"), Color("#465969"), Color("#353f56"), Color("#566b77"),
	Color("#3f5c6a"), Color("#555463"), Color("#6a6063"), Color("#343b50"),
]
const AVENUE_TYPES := [
	Building.OFFICE, Building.TERRACES, Building.ROWHOUSES, Building.CURVED_TOWER,
	Building.OFFICE, Building.ROWHOUSES, Building.TERRACES, Building.CURVED_TOWER,
]
const BRICKS := [Color("#905e4f"), Color("#ac8172"), Color("#886766"), Color("#a78161")]
const AWNINGS := [Color("#914d48"), Color("#3d6e71"), Color("#8d714e")]

var _track: RaceTrack
var _quality: int
var _rng := RandomNumberGenerator.new()
var _blocks: Dictionary = {}
var _surfaces: Dictionary = {}
var _materials: Dictionary = {}
var _shapes: Array[Mesh] = []


func build(track: RaceTrack, quality: int) -> void:
	_track = track
	_quality = quality
	_rng.seed = 62389
	_make_shapes()
	_lighting()
	_materials = {
		"stone": _colored_material(0.79),
		"metal": _colored_material(0.41),
		"light": _colored_material(0.6, true),
		"glass": _facade(Vector2(3.15, 3.75), Vector2(0.83, 0.73), 0.32, Color("#283e58")),
		"masonry": _facade(Vector2(2.85, 4.1), Vector2(0.62, 0.64), 0.21, Color("#223746")),
		"ribbon": _facade(Vector2(2.60, 3.5), Vector2(0.95, 0.54), 0.24, Color("#24495d"), 1),
		"brick": _facade(Vector2(2.80, 3.15), Vector2(0.48, 0.72), 0.27, Color("#29353b"), 2),
		"curved": _facade(Vector2(2.40, 3.6), Vector2(0.92, 0.80), 0.19, Color("#24566f"), 3),
		"retail": _facade(Vector2(3.5, 4.1), Vector2(0.86, 0.81), 0.68, Color("#384752")),
		"shed": _facade(Vector2(4.7, 5.15), Vector2(0.68, 0.46), 0.15, Color("#233c49")),
	}
	_build_streets()
	_build_blocks()
	_build_landmarks()
	_flush()


func _lighting() -> void:
	var world := WorldEnvironment.new()
	var environment := Environment.new()
	var sky := Sky.new()
	var sky_material := ProceduralSkyMaterial.new()
	sky_material.sky_top_color = Color("#253554")
	sky_material.sky_horizon_color = Color("#b394a8")
	sky_material.sky_curve = 0.17
	sky_material.ground_horizon_color = Color("#726783")
	sky_material.ground_bottom_color = Color("#262a3e")
	sky_material.sun_angle_max = 8.0
	sky.sky_material = sky_material
	environment.sky = sky
	environment.background_mode = Environment.BG_SKY
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color("#c5d1ea")
	environment.ambient_light_energy = 0.77
	environment.fog_enabled = true
	environment.fog_light_color = Color("#8284a0")
	environment.fog_density = 0.002
	environment.fog_sky_affect = 0.17
	environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	world.environment = environment
	_track.add_child(world)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-29, -102, 0)
	sun.light_color = Color("#ffdda8")
	sun.light_energy = 0.96
	sun.shadow_enabled = _quality > 0
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.directional_shadow_max_distance = 86.0
	_track.add_child(sun)


func _build_streets() -> void:
	_box("stone", Vector3(0, -0.58, -185), Vector3(1180, 1.0, 1010), Color("#343e52"))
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
				_at(from, edge0, 0.88), _at(to, edge1, 0.88), CONCRETE)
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


func _street_lamp(distance: float, side: float) -> void:
	var edge := (_track.half_width_at(distance) + 2.7) * side
	var frame := _road_basis(distance)
	_box("metal", _at(distance, edge, 3.65), Vector3(0.21, 7.3, 0.21), DARK_STEEL, frame)
	_box("metal", _at(distance, edge - 0.72 * side, 7.20), Vector3(0.17, 0.14, 1.65), DARK_STEEL, frame)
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
	for index in 15:
		var x := -222.0 + index * 29.0
		for side: float in [-1.0, 1.0]:
			var style: Building = AVENUE_TYPES[(index + (3 if side > 0.0 else 0)) % AVENUE_TYPES.size()]
			var setback := 24.0 + _rng.randf_range(-1.3, 2.7)
			if style == Building.CURVED_TOWER:
				setback += 3.4
			var center := Vector3(x, 0, side * setback)
			var footprint := Vector2(_rng.randf_range(20, 25), _rng.randf_range(14, 19))
			if _clear_lot(center, footprint):
				_build_lot(center, footprint, style)
	# Extend the skyline beyond the street frontage. Western blocks favor shorter brick buildings.
	for z in range(-470, 190, 33):
		for x in range(-471, 489, 34):
			if absf(z) < 47.0 and x > -254 and x < 244:
				continue
			if z < -227 and z >= -396 and x >= -200 and x <= 164:
				continue
			var center := Vector3(x + _rng.randf_range(-2, 2), 0, z + _rng.randf_range(-2, 2))
			var footprint := Vector2(_rng.randf_range(18, 27), _rng.randf_range(16, 24))
			if not _clear_lot(center, footprint):
				continue
			if absf(x) > 359.0 or z > 112.0 or z < -402.0:
				var height := _rng.randf_range(18.0, 76.0)
				var tint: Color = TOWERS[_rng.randi_range(0, TOWERS.size() - 1)]
				_box("glass", center + Vector3.UP * height * 0.5, Vector3(footprint.x, height, footprint.y), tint)
				continue
			var style := _rng.randi_range(Building.CURVED_TOWER, Building.ROWHOUSES) as Building
			if x < -171 and z < -50 and _rng.randf() < 0.67:
				style = Building.ROWHOUSES if _rng.randf() < 0.67 else Building.TERRACES
			_build_lot(center, footprint, style)
	for z in range(-326, -197, 28):
		for x in range(-183, 167, 35):
			var center := Vector3(x, 0, z)
			var footprint := Vector2(26, 18)
			if _clear_lot(center, footprint, 15.5) and _outside_factory_lots(center):
				_warehouse(center, footprint, posmod(x + z, 3) == 0)
	for x in range(-203, 174, 31):
		var edge := Vector3(x, 0, -370)
		if _clear_lot(edge, Vector2(24, 13), 14.8):
			_warehouse(edge, Vector2(24, 13), posmod(x, 3) == 0)
		_container_row(Vector3(x, 0, -389), (posmod(x, 3) + 1) * 2)


func _outside_factory_lots(center: Vector3) -> bool:
	for plant: Vector3 in FACTORIES:
		var local := center - plant
		if local.x > -32.0 and local.x < 55.0 and absf(local.z) < 30.0:
			return false
	return true


func _clear_lot(center: Vector3, footprint: Vector2, setback: float = 14.8) -> bool:
	for x: float in [-0.5, 0.0, 0.5]:
		for z: float in [-0.5, 0.0, 0.5]:
			if absf(_track.project(center + Vector3(footprint.x * x, 0, footprint.y * z)).y) < setback:
				return false
	return true


func _build_lot(center: Vector3, footprint: Vector2, style: Building) -> void:
	_box("stone", center + Vector3.UP * 0.09, Vector3(footprint.x + 0.9, 0.2, footprint.y + 0.9),
		CONCRETE.darkened(0.28))
	match style:
		Building.CURVED_TOWER:
			_curved_tower(center, footprint, _rng.randf_range(48.0, 94.0))
		Building.OFFICE:
			_office(center, footprint, _rng.randf_range(30.0, 77.0))
		Building.TERRACES:
			_terraced_block(center, footprint, _rng.randf_range(22.0, 43.0))
		Building.ROWHOUSES:
			_rowhouses(center, footprint, _rng.randf_range(12.0, 22.0))


func _curved_tower(center: Vector3, footprint: Vector2, height: float) -> void:
	var tint: Color = [Color("#5b909d"), Color("#638ba4"), Color("#688d87")][_rng.randi_range(0, 2)]
	var podium_height := 6.4
	var width := footprint.x * 0.98
	var depth := footprint.y * 0.97
	_box("retail", center + Vector3.UP * podium_height * 0.5, Vector3(width, podium_height, depth), tint.darkened(0.24))
	_box("metal", center + Vector3.UP * podium_height, Vector3(width, 0.48, depth), tint.lightened(0.24))
	_prop("curved", center + Vector3.UP * (height + podium_height) * 0.5,
		Vector3(width, height - podium_height, depth), tint, Basis.IDENTITY, Shape.TAPER)
	# The sloping curtain wall ends in a lit elliptical crown and a smaller mechanical penthouse.
	_prop("metal", center + Vector3.UP * (height - 1.34), Vector3(width * 0.70, 2.7, depth * 0.70),
		tint.darkened(0.26), Basis.IDENTITY, Shape.CYLINDER)
	_prop("light", center + Vector3.UP * (height + 0.03), Vector3(width * 0.72, 0.21, depth * 0.72),
		Color("#a9dbe0"), Basis.IDENTITY, Shape.CYLINDER)
	_prop("metal", center + Vector3.UP * (height + 0.91), Vector3(width * 0.50, 1.8, depth * 0.47),
		DARK_STEEL, Basis.IDENTITY, Shape.CYLINDER)
	_box("metal", center + Vector3(0, height + 3.3, 0), Vector3(0.25, 4.2, 0.25), DARK_STEEL)
	_box("light", center + Vector3(0, height + 5.4, 0), Vector3(0.32, 0.24, 0.32), SIGNAL)


func _office(center: Vector3, footprint: Vector2, height: float) -> void:
	var tint: Color = TOWERS[_rng.randi_range(0, TOWERS.size() - 1)]
	var width := footprint.x
	var depth := footprint.y
	_box("retail", center + Vector3.UP * 3.0, Vector3(width, 6.0, depth), tint.darkened(0.15))
	_box("metal", center + Vector3.UP * 5.95, Vector3(width, 0.45, depth), tint.lightened(0.25))
	# A narrow offset core runs higher than the two ribbon-window wings.
	var core := center + Vector3(width * 0.22, 0, -depth * 0.16)
	_box("masonry", core + Vector3.UP * (height + 6.0) * 0.5, Vector3(width * 0.49, height - 6.0, depth * 0.64),
		tint.darkened(0.16))
	var wing := center + Vector3(-width * 0.14, 0, depth * 0.08)
	var upper := height * 0.91
	_box("ribbon", wing + Vector3.UP * (upper + 5.8) * 0.5, Vector3(width * 0.69, upper - 5.8, depth * 0.78),
		tint.lightened(0.13))
	for level: float in [0.38, 0.69, 1.0]:
		_box("stone", wing + Vector3.UP * (5.8 + (upper - 5.8) * level),
			Vector3(width * 0.71, 0.47, depth * 0.80), tint.lightened(0.27))
	for side: float in [-1.0, 1.0]:
		_box("metal", wing + Vector3(-width * 0.35, (upper + 6.0) * 0.5, depth * 0.38 * side),
			Vector3(0.36, upper - 6.0, 0.36), tint.lightened(0.38))
	_box("metal", core + Vector3.UP * height, Vector3(width * 0.49, 0.55, depth * 0.64), DARK_STEEL)


func _terraced_block(center: Vector3, footprint: Vector2, height: float) -> void:
	var tint: Color = [Color("#a9947b"), Color("#878b88"), Color("#a38e91")][_rng.randi_range(0, 2)]
	var width := footprint.x
	var depth := footprint.y
	var nearest := _track.project(center)
	var roadward := _track.forward_at(nearest.x).cross(Vector3.UP) * -signf(nearest.y)
	var step_axis := Vector3.FORWARD if roadward.z < 0.0 else Vector3.BACK
	if absf(roadward.x) > absf(roadward.z):
		step_axis = Vector3.LEFT if roadward.x < 0.0 else Vector3.RIGHT
	_box("retail", center + Vector3.UP * 2.35, Vector3(width, 4.7, depth), tint.darkened(0.25))
	var base_height := 4.7
	for tier in 3:
		var scale := 1.0 - tier * 0.19
		var roof := lerpf(5.0, height, float(tier + 1) / 3.0)
		var tier_center := center - step_axis * tier * minf(width, depth) * 0.07
		var span := Vector3(width * scale, roof - base_height, depth * scale)
		_box("ribbon", tier_center + Vector3.UP * (roof + base_height) * 0.5, span, tint)
		_box("stone", tier_center + Vector3.UP * roof, Vector3(span.x + 0.25, 0.46, span.z + 0.25), tint.lightened(0.27))
		var garden := tier_center + step_axis * (absf(step_axis.x) * span.x + absf(step_axis.z) * span.z) * 0.442
		var hedge := Vector3(span.x * 0.77, 0.66, 0.8) if step_axis.x == 0.0 else Vector3(0.8, 0.66, span.z * 0.77)
		_box("stone", garden + Vector3.UP * (roof + 0.50), hedge, Color("#4c6d5f"))
		base_height = roof
	_box("metal", center - step_axis * 3.1 + Vector3.UP * (height + 1.2), Vector3(width * 0.32, 2.4, depth * 0.33),
		tint.darkened(0.35))


func _rowhouses(center: Vector3, footprint: Vector2, height: float) -> void:
	var nearest := _track.project(center)
	var forward := _track.forward_at(nearest.x)
	var along_x := absf(forward.x) > absf(forward.z)
	var frame := Basis.IDENTITY if along_x else Basis(Vector3.UP, PI * 0.5)
	var width := footprint.x if along_x else footprint.y
	var depth := footprint.y if along_x else footprint.x
	var house_width := width / 3.0
	for house in range(-1, 2):
		var place := center + frame.x * house * house_width
		var roof := height * _rng.randf_range(0.71, 1.09)
		var tint: Color = BRICKS[_rng.randi_range(0, BRICKS.size() - 1)]
		var front := depth * _rng.randf_range(0.42, 0.47)
		_box("brick", place + Vector3.UP * roof * 0.5, Vector3(house_width - 0.32, roof, front * 2.0), tint, frame)
		_box("stone", place + Vector3.UP * roof, Vector3(house_width - 0.11, 0.55, front * 2.0 + 0.2),
			tint.lightened(0.28), frame)
		for side: float in [-1.0, 1.0]:
			var wall := place + frame.z * front * side
			_box("retail", wall + Vector3.UP * 1.65, Vector3(house_width - 0.77, 3.3, 0.09), tint.darkened(0.22), frame)
			var awning: Color = AWNINGS[posmod(house, AWNINGS.size())]
			var angled := frame.rotated(frame.x, side * 0.14)
			_box("metal", wall + frame.z * side * 0.55 + Vector3.UP * 3.40,
				Vector3(house_width - 0.5, 0.24, 1.14), awning, angled)
			_box("light", wall + frame.z * side * 1.09 + Vector3.UP * 3.27,
				Vector3(house_width * 0.68, 0.10, 0.08), WHITE.darkened(0.27), frame)
			_box("stone", wall + Vector3.UP * (roof - 0.74),
				Vector3(house_width - 0.32, 0.27, 0.22), tint.lightened(0.18), frame)


func _warehouse(center: Vector3, bounds: Vector2, barrel := false) -> void:
	var walls := Color("#5f7678") if barrel else Color("#966f58")
	var length := bounds.x
	var width := bounds.y
	_box("shed", center + Vector3.UP * 3.65, Vector3(length, 7.3, width), walls)
	_box("metal", center + Vector3.UP * 7.30, Vector3(length + 0.5, 0.32, width + 0.5), walls.lightened(0.23))
	var count := 3 if barrel else 4
	var spacing := length / float(count)
	for bay in count:
		var x := (bay - (count - 1) * 0.5) * spacing
		for side: float in [-1, 1]:
			var wall := center + Vector3(x, 0, (width * 0.5 + 0.06) * side)
			_box("metal", wall + Vector3.UP * 2.51, Vector3(spacing * 0.68, 5.02, 0.16),
				walls.darkened(0.48))
			_box("stone", wall + Vector3.UP * 4.8, Vector3(spacing * 0.72, 0.30, 0.27), walls.lightened(0.28))
			_box("light", wall + Vector3.UP * 5.27 + Vector3.BACK * side * 0.13,
				Vector3(0.75, 0.13, 0.22), AMBER)
	if barrel:
		var side_frame := Basis(Vector3.UP, PI * 0.5)
		var roof := center + Vector3.UP * 9.75
		_prop("metal", roof, Vector3(width + 0.5, 4.7, length + 0.6), Color("#52737a"), side_frame, Shape.BARREL)
		for x: float in [-0.5, -0.27, 0.0, 0.27, 0.5]:
			_prop("metal", roof + Vector3.RIGHT * length * x, Vector3(width + 0.72, 4.80, 0.38),
				Color("#81949b"), side_frame, Shape.BARREL)
	else:
		var pitch := length / 3.0
		for bay in range(-1, 2):
			var roof := center + Vector3(pitch * bay, 9.28, 0)
			_prop("metal", roof, Vector3(pitch + 0.02, 3.7, width + 0.6), Color("#68717e"),
				Basis.IDENTITY, Shape.SAWTOOTH)
			_box("ribbon", roof + Vector3(pitch * 0.497, -0.13, 0), Vector3(0.17, 2.65, width + 0.24),
				Color("#779394"))
			_box("metal", roof + Vector3(pitch * 0.48, 1.67, 0), Vector3(0.33, 0.25, width + 0.85),
				walls.lightened(0.35))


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
	for x: float in [-154.0, -46.0, 83.0]:
		_port_crane(Vector3(x, 0, -405))
	_station(350.0)
	_station(_track.length - 207.0)
	for along: float in [30.0, 103.0, 178.0, 270.0, 1450.0, 1490.0, 1570.0]:
		_sidewalk_planter(along, -1.0)
		_sidewalk_planter(along + 6.0, 1.0)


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
		_box("glass", _at(distance, 0, deck + 1.64), Vector3(depth, 3.32, width), Color("#3b6277"), frame)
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
	_warehouse(center, Vector2(31, 16), center.x > 0.0)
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
	var colors := [Color("#a45847"), Color("#4c7988"), Color("#8a8073")]
	for i in units:
		var shell := origin + Vector3(3.8 * (i % 3), 1.28 + floorf(i / 3.0) * 2.55, 0)
		var tint: Color = colors[(i + floori(absf(origin.x))) % colors.size()]
		_box("stone", shell, Vector3(3.55, 2.48, 9.1), tint)
		for rib in range(-5, 6):
			_box("metal", shell + Vector3(1.79, 0, rib * 0.81), Vector3(0.09, 2.38, 0.105), tint.darkened(0.28))
		_box("metal", shell + Vector3(0, 1.22, 4.58), Vector3(3.52, 0.15, 0.16), DARK_STEEL)


func _port_crane(center: Vector3) -> void:
	var paint := Color("#b8784b")
	for side: float in [-1.0, 1.0]:
		var x := side * 13.0
		_box("metal", center + Vector3(x, 16.5, 0), Vector3(1.22, 33.0, 1.25), paint)
		_box("stone", center + Vector3(x, 0.95, 0), Vector3(3.2, 1.90, 5.9), DARK_STEEL)
		_box("metal", center + Vector3(x - side * 2.3, 29.0, 0), Vector3(0.72, 6.8, 0.66),
			paint, Basis(Vector3.BACK, -side * 0.68))
	for height: float in [30.0, 33.4]:
		_box("metal", center + Vector3(0, height, 0), Vector3(34.5, 0.66, 1.10), paint)
	for bay in range(-5, 6):
		_box("metal", center + Vector3(bay * 2.64, 31.7, 0), Vector3(0.20, 4.25, 0.46), paint,
			Basis(Vector3.BACK, 0.52 if bay % 2 else -0.52))
	_box("metal", center + Vector3(5.4, 23.0, 0), Vector3(0.085, 14.0, 0.085), DARK_STEEL)
	_box("stone", center + Vector3(5.4, 15.4, 0), Vector3(4.9, 0.75, 2.03), paint)
	_box("light", center + Vector3(5.4, 15.0, 0), Vector3(3.9, 0.06, 0.32), AMBER)


func _sidewalk_planter(distance: float, side: float) -> void:
	var frame := _road_basis(distance)
	var lane := (_track.half_width_at(distance) + 4.14) * side
	_box("stone", _at(distance, lane, 0.31), Vector3(4.1, 0.55, 1.68), CONCRETE.darkened(0.23), frame)
	_box("stone", _at(distance, lane, 0.69), Vector3(3.88, 0.45, 1.51), Color("#45584c"), frame)
	_box("stone", _at(distance, lane, 1.80), Vector3(0.16, 2.95, 0.17), Color("#5d5150"), frame)
	_box("stone", _at(distance, lane, 3.09), Vector3(1.56, 1.86, 1.43), Color("#465f56"),
		frame.rotated(Vector3.UP, 0.53))
	_box("stone", _at(distance + 0.4, lane + 0.19 * side, 3.42), Vector3(1.08, 1.42, 1.20),
		Color("#546c5d"), frame.rotated(Vector3.UP, 0.91))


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
		_at(to, maxf(to_edges.x, to_edges.y), height), tint)


func _quad(group: String, a: Vector3, b: Vector3, c: Vector3, d: Vector3, tint: Color) -> void:
	if not _surfaces.has(group):
		var tool := SurfaceTool.new()
		tool.begin(Mesh.PRIMITIVE_TRIANGLES)
		_surfaces[group] = tool
	var surface: SurfaceTool = _surfaces[group]
	_write_quad(surface, a, b, c, d, tint)


func _write_quad(surface: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, tint: Color) -> void:
	var normal := (c - a).cross(b - a).normalized()
	var corners := [a, b, c, d]
	var uv := [Vector2.ZERO, Vector2.DOWN, Vector2.RIGHT, Vector2.ONE]
	for i in [0, 1, 2, 2, 1, 3]:
		surface.set_normal(normal)
		surface.set_color(tint)
		surface.set_uv(uv[i])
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
	var sawtooth := PackedVector2Array([Vector2(-0.5, -0.5), Vector2(0.5, -0.5), Vector2(0.5, 0.5)])
	var barrel := PackedVector2Array()
	var segments := 10 if _quality > 0 else 6
	for i in range(segments + 1):
		var angle := PI * float(i) / float(segments)
		barrel.append(Vector2(cos(angle) * 0.5, sin(angle) - 0.5))
	_shapes = [BoxMesh.new(), cylinder, taper, _roof_mesh(sawtooth), _roof_mesh(barrel)]


func _roof_mesh(outline: PackedVector2Array) -> ArrayMesh:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in outline.size():
		var a := outline[i]
		var b := outline[(i + 1) % outline.size()]
		_write_quad(surface, Vector3(a.x, a.y, -0.5), Vector3(a.x, a.y, 0.5),
			Vector3(b.x, b.y, -0.5), Vector3(b.x, b.y, 0.5), Color.WHITE)
	var caps := Geometry2D.triangulate_polygon(outline)
	for i in range(0, caps.size(), 3):
		for side: float in [-1.0, 1.0]:
			for k in ([0, 1, 2] if side < 0.0 else [2, 1, 0]):
				var point := outline[caps[i + k]]
				surface.set_normal(Vector3.BACK * side)
				surface.set_color(Color.WHITE)
				surface.add_vertex(Vector3(point.x, point.y, side * 0.5))
	return surface.commit()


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
	var double_sided := _colored_material(0.82)
	double_sided.cull_mode = BaseMaterial3D.CULL_DISABLED
	for key: String in _surfaces:
		var tool: SurfaceTool = _surfaces[key]
		tool.set_material(asphalt if key == "asphalt" else double_sided)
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
			_quality > 0 and bucket[0] != "light" else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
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
