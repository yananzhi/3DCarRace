extends RefCounted

enum Building { CURVED_TOWER, OFFICE, TERRACES, ROWHOUSES }
enum Shape { BOX, CYLINDER, TAPER, SAWTOOTH, BARREL, CONTAINER, CARGO }

const Freight := preload("res://world/tracks/harbor_city/freight.gd")
const LIVERIES := [Color("#a45036"), Color("#32718a"), Color("#b0a78d"), Color("#38786c")]
# Align the warm opening in the panorama with the light falling across the avenue.
const SUN := Vector3(-0.93, 0.25, -0.31)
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
const PODIUM := 4.7
const FLOOR_HEIGHT := 3.5
const RIBBON_BAY := 2.6
const BRICK_BAY := Vector2(2.8, 3.15)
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
var _road_bounds: Array[Rect2] = []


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
		"gallery": _facade(Vector2(2.68, 3.32), Vector2(0.96, 0.83), 0.78, Color("#31526a"), 4),
		"masonry": _facade(Vector2(2.85, FLOOR_HEIGHT), Vector2(0.62, 0.64), 0.21, Color("#223746")),
		"ribbon": _facade(Vector2(RIBBON_BAY, FLOOR_HEIGHT), Vector2(0.95, 0.54), 0.24, Color("#24495d"), 1),
		"brick": _facade(BRICK_BAY, Vector2(0.48, 0.72), 0.27, Color("#29353b"), 2),
		"curved": _facade(Vector2(2.40, 3.6), Vector2(0.92, 0.80), 0.19, Color("#24566f"), 3),
		"retail": _facade(Vector2(3.5, 4.1), Vector2(0.86, 0.81), 0.68, Color("#384752")),
		"shed": _facade(Vector2(3.1, 2.5), Vector2(0.84, 0.71), 0.15, Color("#233c49")),
	}
	var shutter := ShaderMaterial.new()
	shutter.shader = preload("res://world/tracks/harbor_city/shutter.gdshader")
	_materials["shutter"] = shutter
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
	sky_material.shader = preload("res://world/tracks/twilight_ridge/twilight_sunset.gdshader")
	sky_material.set_shader_parameter("cloud_sky", preload("res://world/tracks/twilight_ridge/assets/sky/evening.jpg"))
	sky_material.set_shader_parameter("sun_direction", SUN.normalized())
	sky_material.set_shader_parameter("zenith", Color("#19355c"))
	sky_material.set_shader_parameter("high_haze", Color("#547596"))
	sky_material.set_shader_parameter("horizon", Color("#c4acb4"))
	sky_material.set_shader_parameter("sunset_horizon", Color("#ffc494"))
	sky.sky_material = sky_material
	environment.sky = sky
	environment.background_mode = Environment.BG_SKY
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color("#acbfdb")
	environment.ambient_light_energy = 0.76
	environment.fog_enabled = true
	environment.fog_light_color = Color("#8295af")
	environment.fog_density = 0.00235
	environment.fog_sun_scatter = 0.11
	environment.fog_sky_affect = 0.075
	environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	world.environment = environment
	_track.add_child(world)
	var sun := DirectionalLight3D.new()
	sun.basis = Basis.looking_at(-SUN, Vector3.UP)
	sun.light_color = Color("#ffca96")
	sun.light_energy = 1.21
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
	_box("stone", Vector3((west + east) * 0.5, -0.58, (north + south) * 0.5),
		Vector3(east - west, 1.0, south - north), Color("#343e52"))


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
	# Most skyline lots are nowhere near the road. Reject those queries in
	# groups of 24 consecutive segments before the exact nine-point test.
	for start in range(0, _track.points.size(), 24):
		var p: Vector3 = _track.points[start]
		var rect := Rect2(Vector2(p.x, p.z), Vector2.ZERO)
		for index in range(start + 1, mini(start + 24, _track.points.size()) + 1):
			p = _track.points[index % _track.points.size()]
			rect = rect.expand(Vector2(p.x, p.z))
		_road_bounds.append(rect)
	for index in 15:
		var x := -222.0 + index * 29.0
		for side: float in [-1.0, 1.0]:
			var style: Building = AVENUE_TYPES[(index + (3 if side > 0.0 else 0)) % AVENUE_TYPES.size()]
			var setback := 24.0 + _rng.randf_range(-1.3, 2.7)
			if style == Building.CURVED_TOWER:
				setback += 3.4
			var center := Vector3(x, 0, side * setback)
			var footprint := Vector2(_rng.randf_range(20, 25), _rng.randf_range(14, 19))
			if (index == 9 and side < 0) or (index == 12 and side > 0):
				center.z = side * 25.7
				if _clear_lot(center, Vector2(25, 18)):
					_avenue_landmark(center, side, index == 9)
					continue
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
				# Consume the original random draws even on vacant lots: changing
				# the port must not reshuffle the rest of the city.
				if BASIN.grow(16.0).has_point(Vector2(center.x, center.z)):
					continue
				var block := posmod(roundi(x / 34.0) * 7 + roundi(z / 33.0) * 3, 9)
				if block < 3:
					var base := height * 0.65
					_box("masonry", center + Vector3.UP * base * 0.5, Vector3(footprint.x, base, footprint.y), tint)
					_box("glass", center + Vector3(footprint.x * 0.12, (height + base) * 0.5, 0),
						Vector3(footprint.x * 0.62, height - base, footprint.y * 0.73), tint.lightened(0.12))
				elif block == 3:
					_prop("curved", center + Vector3.UP * height * 0.5, Vector3(footprint.x, height, footprint.y),
						tint, Basis.IDENTITY, Shape.TAPER)
				else:
					_box("glass", center + Vector3.UP * height * 0.5, Vector3(footprint.x, height, footprint.y), tint)
				continue
			var style := _rng.randi_range(Building.CURVED_TOWER, Building.ROWHOUSES) as Building
			if x < -171 and z < -50 and _rng.randf() < 0.67:
				style = Building.ROWHOUSES if _rng.randf() < 0.67 else Building.TERRACES
			if x > 192 and z < -40 and posmod(roundi(x / 34.0) + roundi(z / 33.0), 4) == 0:
				_parking_deck(center, footprint)
				continue
			if x < -185 and z < -70 and posmod(roundi(x / 34.0) - roundi(z / 33.0), 4) == 1:
				_market_hall(center, footprint)
				continue
			_build_lot(center, footprint, style)
	for z in range(-326, -197, 28):
		for x in range(-183, 167, 35):
			var center := Vector3(x, 0, z)
			var footprint := Vector2(26, 18)
			if _clear_lot(center, footprint, 15.5) and _outside_factory_lots(center):
				_warehouse(center, footprint, posmod(x + z, 3) == 0)
	for x in range(-203, 174, 31):
		if x > -160 and x < BASIN.end.x:
			continue
		var edge := Vector3(x, 0, -370)
		if _clear_lot(edge, Vector2(24, 13), 14.8):
			_warehouse(edge, Vector2(24, 13), posmod(x, 3) == 0)
		if x < BASIN.position.x or x > BASIN.end.x:
			_container_row(Vector3(x, 0, -389), (posmod(x, 3) + 1) * 2)


func _avenue_landmark(center: Vector3, side: float, cinema: bool) -> void:
	var front := Vector3.FORWARD * side
	var wall := center + front * 7.5
	var cream := Color("#e2c79d")
	if cinema:
		var red := Color("#88403f")
		_box("stone", center, Vector3(25, 0.35, 18), cream)
		# Reserve the western bay for the sign tower. Four glazed lobby bays
		# open behind a colonnade; their axes continue into the upper foyer.
		_box("stone", center - front * 0.7 + Vector3.UP * 5.6, Vector3(23.6, 11.2, 13.6), red)
		_box("stone", wall - front * 0.65 + Vector3.UP * 7.76, Vector3(23.6, 6.88, 1.59), red)
		_box("stone", center + Vector3.UP * 11.17, Vector3(24.05, 0.38, 15.58), cream)
		var lobby := wall + Vector3.RIGHT * 2.42
		for bay in 5:
			var pier := lobby + Vector3.RIGHT * (bay - 2) * 4.34
			_box("stone", pier + Vector3.UP * 5.32, Vector3(0.64, 10.64, 1.14), cream)
			_box("stone", pier + Vector3.UP * 0.56, Vector3(0.87, 1.12, 1.38), red.darkened(0.35))
			_box("metal", pier + Vector3.UP * 10.13, Vector3(1.12, 0.58, 1.28), cream)
			if bay == 4:
				continue
			var axis := pier + Vector3.RIGHT * 2.17
			_box("retail", axis - front * 1.14 + Vector3.UP * 1.86, Vector3(4.34, 3.56, 0.42), DARK_STEEL)
			for jamb: float in [-1, 1]:
				_box("metal", axis + Vector3(jamb * 1.07, 1.81, -0.85), Vector3(0.11, 3.4, 0.22), cream)
			_box("retail", axis + Vector3.UP * 7.3, Vector3(2.91, 4.37, 0.39), red.darkened(0.35))
			_box("stone", axis + Vector3.UP * 5.12, Vector3(3.26, 0.34, 0.68), cream)
			for fin in range(-1, 2):
				_box("metal", axis + Vector3(fin * 0.82, 7.66, 0.37), Vector3(0.12, 4.84, 0.36), cream)
		_box("metal", lobby + front * 0.38 + Vector3.UP * 4.1, Vector3(18.76, 1.15, 3.84), cream)
		_box("metal", lobby + front * 2.33 + Vector3.UP * 4.1, Vector3(18.64, 0.95, 0.12), red)
		_label("R I A L T O     /     H A R B O R   C I T Y", lobby + front * 2.41 + Vector3.UP * 4.08,
			Basis(Vector3.UP, PI * 0.5), cream, 112, 0.008)
		for y: float in [3.58, 4.62]:
			_box("light", lobby + front * 2.36 + Vector3.UP * y, Vector3(18.78, 0.11, 0.12), Color("#ffb288"))
		_box("light", wall + front * 0.29 + Vector3.UP * 10.72, Vector3(23, 0.14, 0.12), Color("#ffb288"))
		var blade := wall + Vector3.LEFT * 8.4
		for rib in range(-2, 3):
			var height := 23.0 - absf(rib) * 3.0
			var spine := blade + Vector3.RIGHT * rib * 0.76
			_box("stone", spine + Vector3.UP * height * 0.5, Vector3(0.77, height, 2.5), cream)
			_box("light", spine + front * 1.28 + Vector3.UP * (height + 5) * 0.5,
				Vector3(0.16, height - 5, 0.12), Color("#ff907d"))
		_box("metal", blade + front * 1.2 + Vector3.UP * 11.6, Vector3(1.05, 13.6, 2.8), red)
		for i in 6:
			_label("RIALTO".substr(i, 1), blade + front * 1.2 + Vector3(-0.55, 16.8 - i * 2.0, 0),
				Basis.IDENTITY, cream, 128, 0.015)
	else:
		_box("brick", center + Vector3.UP * 6.0, Vector3(24, 12, 15), Color("#967363"))
		_box("stone", center + Vector3.UP * 12.05, Vector3(24.7, 0.65, 15.7), cream)
		var tower := center + Vector3.LEFT * 7.4
		_box("masonry", tower + Vector3.UP * 15.2, Vector3(7.6, 30.4, 7.6), cream)
		_box("metal", tower + Vector3.UP * 30.3, Vector3(8.4, 0.75, 8.4), DARK_STEEL)
		_prop("metal", tower + Vector3.UP * 32.65, Vector3(7, 4.6, 7),
			Color("#517b75"), Basis.IDENTITY, Shape.TAPER)
		for face: Vector3 in [front, Vector3.LEFT]:
			var clock := tower + face * 3.87 + Vector3.UP * 25.7
			var axis := Vector3.UP.cross(face)
			var dial := Basis(axis, face, axis.cross(face))
			_prop("metal", clock, Vector3(5.6, 0.32, 5.6), DARK_STEEL, dial, Shape.CYLINDER)
			_prop("light", clock + face * 0.19, Vector3(5.0, 0.12, 5.0), cream, dial, Shape.CYLINDER)
			for hour in 12:
				var hand := Vector3.UP.rotated(face, TAU * hour / 12.0)
				var frame := Basis(hand.cross(face), hand, face)
				_box("metal", clock + face * 0.28 + hand * 2.12, Vector3(0.15, 0.40, 0.12), DARK_STEEL, frame)
			for angle: float in [-1.05, 0.79]:
				var hand := Vector3.UP.rotated(face, angle)
				var length := 1.2 if angle < 0 else 1.85
				_box("metal", clock + face * 0.36 + hand * length * 0.5, Vector3(0.20, length, 0.14),
					DARK_STEEL, Basis(hand.cross(face), hand, face))


func _parking_deck(center: Vector3, footprint: Vector2) -> void:
	var span := Vector3(footprint.x, 0.58, footprint.y)
	var concrete := Color("#b2a799")
	var floors := 4 + posmod(roundi(center.z), 3)
	for level in range(floors + 1):
		var deck := center + Vector3.UP * (0.34 + level * 3.25)
		_box("stone", deck, span, concrete)
		for side: float in [-1, 1]:
			_box("metal", deck + Vector3(0, 0.74, side * (span.z - 0.25) * 0.5),
				Vector3(span.x, 0.67, 0.24), Color("#629797"))
			if level < floors:
				for bay in range(-1, 2):
					_box("stone", deck + Vector3(bay * span.x * 0.43, 1.7, side * span.z * 0.39),
						Vector3(0.72, 3.3, 0.72), concrete)
	var core := center + Vector3(span.x * 0.35, 0, -span.z * 0.27)
	var height := floors * 3.25 + 3.4
	_box("masonry", core + Vector3.UP * height * 0.5, Vector3(4.7, height, 4.4), Color("#a46b51"))


func _market_hall(center: Vector3, footprint: Vector2) -> void:
	var span := footprint.x
	var depth := footprint.y
	var patina := Color("#42786e")
	_box("stone", center + Vector3.UP * 0.33, Vector3(span, 0.66, depth), Color("#aa9179"))
	_box("retail", center + Vector3.UP * 2.4, Vector3(span * 0.72, 4.6, depth * 0.58), Color("#ac745d"))
	_prop("metal", center + Vector3.UP * 7.65, Vector3(span, 5.3, depth), patina, Basis.IDENTITY, Shape.BARREL)
	for end: float in [-1, 1]:
		for bay in range(-2, 3):
			_box("metal", center + Vector3(span * bay * 0.225, 2.65, end * depth * 0.48),
				Vector3(0.36, 5.3, 0.36), Color("#896954"))
		_box("stone", center + Vector3(0, 4.95, end * depth * 0.48), Vector3(span, 0.55, 0.45), WHITE)
	_box("ribbon", center + Vector3.UP * 10.15, Vector3(span * 0.20, 1.85, depth * 0.82), WHITE)
	_box("metal", center + Vector3.UP * 11.05, Vector3(span * 0.25, 0.4, depth * 0.88), patina)


func _outside_factory_lots(center: Vector3) -> bool:
	for plant: Vector3 in FACTORIES:
		var local := center - plant
		if local.x > -32.0 and local.x < 55.0 and absf(local.z) < 30.0:
			return false
	return true


func _clear_lot(center: Vector3, footprint: Vector2, setback: float = 14.8) -> bool:
	var lot := Rect2(Vector2(center.x, center.z) - footprint * 0.5, footprint)
	# One extra sample covers the interpolated tangent used by project().
	var padded := lot.grow(setback + RaceTrack.SAMPLE_STEP)
	for section in _road_bounds:
		if section.intersects(padded, true):
			return _check_setback(center, footprint, setback)
	return true


func _check_setback(center: Vector3, footprint: Vector2, setback: float) -> bool:
	for x: float in [-0.5, 0.0, 0.5]:
		for z: float in [-0.5, 0.0, 0.5]:
			if absf(_track.project(center + Vector3(footprint.x * x, 0, footprint.y * z)).y) < setback:
				return false
	return true


func _build_lot(center: Vector3, footprint: Vector2, style: Building) -> void:
	_box("stone", center + Vector3.UP * 0.09, Vector3(footprint.x + 0.9, 0.2, footprint.y + 0.9),
		CONCRETE.darkened(0.28))
	var nearest := _track.project(center)
	var frame := _street_frame(center, nearest)
	var width := footprint.x if frame.z.z != 0 else footprint.y
	var depth := footprint.y if frame.z.z != 0 else footprint.x
	var close := absf(nearest.y) < 43.0
	if style == Building.ROWHOUSES:
		_rowhouses(center, frame, width, depth, _rng.randf_range(12.0, 22.0), close)
		return
	_podium(center, frame, width, depth, style, close)
	match style:
		Building.CURVED_TOWER:
			_curved_tower(center, footprint, _rng.randf_range(48.0, 94.0))
		Building.OFFICE:
			_office(center, frame, width, depth, _rng.randf_range(30.0, 77.0), close)
		Building.TERRACES:
			_terraced_block(center, frame, width, depth, _rng.randf_range(22.0, 43.0), close)


func _podium(center: Vector3, frame: Basis, width: float, depth: float, style: Building, close: bool) -> void:
	var canopy := Color("#548987") if style == Building.CURVED_TOWER else Color("#986b53")
	var slab := center + Vector3.UP * PODIUM
	_box("stone", slab, Vector3(width + 0.32, 0.42, depth + 0.32), CONCRETE.lightened(0.21), frame)
	var recess := 1.5 if close else 0.0
	_box("retail", center - frame.z * recess * 0.5 + Vector3.UP * PODIUM * 0.5,
		Vector3(width, PODIUM, depth - recess), DARK_STEEL, frame)
	if not close:
		return
	var front := center + frame.z * depth * 0.5
	var steel := CONCRETE.lightened(0.32)
	var bays := 5 if width > 18.0 else 3
	var pitch := (width - 0.56) / bays
	_box("stone", front - frame.z * 0.52 + Vector3.UP * 0.15, Vector3(width, 0.22, 2.12), steel, frame)
	_box("metal", front + Vector3.UP * 3.53, Vector3(width + 0.2, 0.34, 3.25), canopy, frame)
	for i in range(bays + 1):
		var pier := front + frame.x * pitch * (i - bays * 0.5)
		_box("stone", pier + Vector3.UP * 2.4, Vector3(0.54, 4.4, 0.65), steel, frame)
		_box("metal", pier + Vector3.UP * 0.56, Vector3(0.61, 0.62, 0.72), DARK_STEEL, frame)
		if i == bays:
			continue
		var entry := pier + frame.x * pitch * 0.5
		var door := i == (bays >> 1)
		var pane := entry - frame.z * (1.29 if door else 0.55)
		_box("retail", pane + Vector3.UP * 1.78, Vector3(pitch - 0.23, 3.14, 0.31), DARK_STEEL, frame)
		if door:
			for side: float in [-1, 1]:
				_box("metal", pane + frame.x * side * (pitch * 0.5 - 0.26) + frame.z * 0.55 + Vector3.UP * 1.8,
					Vector3(0.14, 3.1, 1.13), DARK_STEEL, frame)
		_box("light", entry + Vector3.UP * 3.33, Vector3(pitch * 0.62, 0.08, 0.15), WHITE, frame)


func _curved_tower(center: Vector3, footprint: Vector2, height: float) -> void:
	var tint: Color = [Color("#5b909d"), Color("#638ba4"), Color("#688d87")][_rng.randi_range(0, 2)]
	var width := footprint.x * 0.98
	var depth := footprint.y * 0.97
	_prop("curved", center + Vector3.UP * (height + PODIUM) * 0.5,
		Vector3(width, height - PODIUM, depth), tint, Basis.IDENTITY, Shape.TAPER)
	# The sloping curtain wall ends in a lit elliptical crown and a smaller mechanical penthouse.
	_prop("metal", center + Vector3.UP * (height - 1.34), Vector3(width * 0.70, 2.7, depth * 0.70),
		tint.darkened(0.26), Basis.IDENTITY, Shape.CYLINDER)
	_prop("light", center + Vector3.UP * (height + 0.03), Vector3(width * 0.72, 0.21, depth * 0.72),
		Color("#a9dbe0"), Basis.IDENTITY, Shape.CYLINDER)
	_prop("metal", center + Vector3.UP * (height + 0.91), Vector3(width * 0.50, 1.8, depth * 0.47),
		DARK_STEEL, Basis.IDENTITY, Shape.CYLINDER)
	_box("metal", center + Vector3(0, height + 3.3, 0), Vector3(0.25, 4.2, 0.25), DARK_STEEL)
	_box("light", center + Vector3(0, height + 5.4, 0), Vector3(0.32, 0.24, 0.32), SIGNAL)


func _office(center: Vector3, frame: Basis, width: float, depth: float, height: float, close: bool) -> void:
	var tint: Color = TOWERS[_rng.randi_range(0, TOWERS.size() - 1)]
	var floors := roundi((height - PODIUM) / FLOOR_HEIGHT)
	var top := PODIUM + floors * FLOOR_HEIGHT
	var levels := floors - maxi(1, roundi(floors * 0.1))
	var rise := levels * FLOOR_HEIGHT
	var span := width * 0.72
	var wing := center + frame * Vector3(-width * 0.14, PODIUM, depth * 0.035)
	var core := center + frame * Vector3(width * 0.35, PODIUM, -depth * 0.03)
	# The lift core extends above the curtain wall; both start on the transfer slab.
	_box("masonry", core + Vector3.UP * (top - PODIUM) * 0.5,
		Vector3(width * 0.30, top - PODIUM, depth * 0.92), tint.lightened(0.22), frame)
	_box("metal", core + Vector3.UP * (top - PODIUM), Vector3(width * 0.32, 0.52, depth * 0.94), DARK_STEEL, frame)
	_box("ribbon", wing + Vector3.UP * rise * 0.5, Vector3(span, rise, depth * 0.91), tint, frame)
	var trim := tint.lightened(0.38)
	for level in range(1, levels + 1):
		if not close and level != levels:
			continue
		var roof := level == levels
		_box("stone", wing + Vector3.UP * level * FLOOR_HEIGHT,
			Vector3(span + 0.46, 0.48 if roof else 0.23, depth * 0.91 + 0.46), trim, frame)
	if not close:
		return
	var bays := roundi(span / RIBBON_BAY)
	var wall := wing + frame.z * depth * 0.455
	for i in range(bays + 1):
		var rib := wall + frame.x * span * (float(i) / bays - 0.5)
		_box("metal", rib + Vector3.UP * rise * 0.5 + frame.z * 0.13,
			Vector3(0.18, rise, 0.54), tint.lightened(0.29), frame)
	_box("metal", wing + Vector3.UP * (rise + 1.15),
		Vector3(span * 0.53, 2.3, depth * 0.47), DARK_STEEL, frame)


func _terraced_block(center: Vector3, frame: Basis, width: float, depth: float, height: float, close: bool) -> void:
	var tint: Color = [Color("#a9947b"), Color("#878b88"), Color("#a38e91")][_rng.randi_range(0, 2)]
	var floors := roundi((height - PODIUM) / FLOOR_HEIGHT)
	var base := PODIUM
	for tier in 3:
		var levels := floori((floors + 2 - tier) / 3.0)
		var span := width * (1.0 - tier * 0.14)
		var run := depth * (1.0 - tier * 0.18)
		var rise := levels * FLOOR_HEIGHT
		# Keep the rear wall plumb above the service core. The entire setback
		# becomes a usable terrace facing the street.
		var block := center + frame * Vector3(0, base, (run - depth) * 0.5)
		_box("ribbon", block + Vector3.UP * rise * 0.5, Vector3(span, rise, run), tint, frame)
		var roof := block + Vector3.UP * rise
		_box("stone", roof, Vector3(span + 0.52, 0.4, run + 0.56), tint.lightened(0.27), frame)
		var edge := roof + frame.z * (run * 0.5 - 0.08)
		_box("stone", edge + Vector3.UP * 0.49, Vector3(span, 0.62, 0.34), tint.lightened(0.1), frame)
		if close:
			var bays := roundi(span / RIBBON_BAY)
			_box("metal", edge + Vector3.UP * 1.19, Vector3(span, 0.084, 0.12), DARK_STEEL, frame)
			for i in range(bays + 1):
				var pier := edge + frame.x * span * (float(i) / bays - 0.5)
				_box("metal", pier + Vector3.UP * 0.96, Vector3(0.083, 0.47, 0.09), DARK_STEEL, frame)
				if i % 2 == 0 or i == bays:
					_box("stone", pier - Vector3.UP * rise * 0.5 + frame.z * 0.22,
						Vector3(0.32, rise, 0.4), tint.lightened(0.18), frame)
			for side: float in [-1, 1]:
				_box("stone", edge + frame * Vector3(span * side * 0.32, 0.81, -0.73),
					Vector3(span * 0.28, 1.22, 0.87), Color("#4d6956"), frame)
		base += rise
	_box("metal", center + frame * Vector3(0, base + 1.2, -depth * 0.24),
		Vector3(width * 0.32, 2.4, depth * 0.33), tint.darkened(0.35), frame)


func _rowhouses(center: Vector3, frame: Basis, width: float, depth: float, height: float, close: bool) -> void:
	var lot := width / 3.0
	var span := lot - 0.37
	for house in range(-1, 2):
		var place := center + frame.x * house * lot
		# Preserve all three random draws per house, including distant lots.
		var top := height * _rng.randf_range(0.71, 1.09)
		var tint: Color = BRICKS[_rng.randi_range(0, BRICKS.size() - 1)]
		var front := depth * _rng.randf_range(0.42, 0.47)
		var levels := maxi(2, roundi((top - 4.0) / BRICK_BAY.y))
		var rise := levels * BRICK_BAY.y
		var roof := 4.0 + rise
		_box("brick", place + Vector3.UP * (4.0 + rise * 0.5), Vector3(span, rise, front * 2.0), tint, frame)
		_box("stone", place + Vector3.UP * roof, Vector3(span + 0.15, 0.38, front * 2.0 + 0.52),
			tint.lightened(0.3), frame)
		_box("retail", place + Vector3.UP * 2.0 - frame.z * 0.45, Vector3(span, 4, front * 2.0 - 0.9),
			tint.darkened(0.38), frame)
		if not close:
			continue
		var wall := place + frame.z * front
		var trim := tint.lightened(0.32)
		var bays := roundi(span / BRICK_BAY.x)
		var pitch := span / bays
		var awning: Color = AWNINGS[posmod(house, AWNINGS.size())]
		for i in range(bays + 1):
			var pier := wall + frame.x * (i * pitch - span * 0.5)
			var corner := i == 0 or i == bays
			_box("stone", pier + Vector3.UP * (roof * 0.5) - frame.z * 0.33,
				Vector3(0.32 if corner else 0.23, roof, 1.01), tint.lightened(0.09), frame)
			_box("stone", pier + Vector3.UP * 0.47 - frame.z * 0.14, Vector3(0.35, 0.93, 0.77), trim, frame)
			if i == bays:
				continue
			var opening := pier + frame.x * pitch * 0.5
			var entry := i == posmod(house, bays)
			var glazing := opening - frame.z * (0.67 if entry else 0.17)
			_box("retail", glazing + Vector3.UP * 1.78, Vector3(pitch - 0.26, 3.17, 0.25), DARK_STEEL, frame)
			if not entry:
				_box("stone", opening + Vector3.UP * 0.47, Vector3(pitch - 0.22, 0.54, 0.36), trim, frame)
			else:
				_box("stone", opening + Vector3.UP * 0.18, Vector3(pitch, 0.24, 1.34), trim, frame)
		for i in levels:
			var sill := wall + Vector3.UP * (4.0 + i * BRICK_BAY.y + 0.41)
			_box("stone", sill, Vector3(span, 0.16, 0.43), trim, frame)
		_box("stone", wall + Vector3.UP * (roof + 0.38), Vector3(span, 0.61, 0.34), tint, frame)
		_box("stone", wall + Vector3.UP * (roof + 0.71), Vector3(span + 0.09, 0.14, 0.51), trim, frame)
		_box("metal", wall + Vector3.UP * 3.71, Vector3(span, 0.65, 0.51), awning.darkened(0.38), frame)
		_box("metal", wall + frame * Vector3(0, 3.19, 0.63),
			Vector3(span - 0.26, 0.13, 1.55), awning, frame.rotated(frame.x, 0.34))
		_box("metal", wall + frame * Vector3(0, 2.84, 1.34), Vector3(span - 0.26, 0.25, 0.12), awning, frame)
		_box("light", wall + frame * Vector3(0, 3.15, 0.27), Vector3(span * 0.78, 0.07, 0.12), AMBER, frame)


func _street_frame(center: Vector3, nearest: Vector2) -> Basis:
	var delta := _track.position_at(nearest.x) - center
	var face := Vector3.RIGHT * signf(delta.x) if absf(delta.x) > absf(delta.z) else Vector3.BACK * signf(delta.z)
	return Basis(Vector3.UP.cross(face), Vector3.UP, face)


func _warehouse(center: Vector3, bounds: Vector2, barrel := false) -> void:
	var walls := Color("#577876") if barrel else Color("#98604a")
	var near := _track.project(center)
	var frame := _street_frame(center, near)
	var front := frame.z
	var span := bounds.x if front.z != 0 else bounds.y
	var depth := bounds.y if front.z != 0 else bounds.x
	var bays := maxi(2, roundi(span / 6.4))
	var pitch := span / bays
	var detailed := absf(near.y) < 50
	var dock := center + front * depth * 0.5
	var steel := Color("#405966")
	# One loading face. The door plane is recessed behind the bearing piers;
	# clerestories sit above the lintel on all four sides.
	_box("stone", center + Vector3.UP * 0.51, Vector3(span, 1.18, depth), CONCRETE, frame)
	_box("stone", center - front * 0.26 + Vector3.UP * 3.27,
		Vector3(span, 4.34, depth - 0.52), walls, frame)
	_box("stone", center + Vector3.UP * 5.54, Vector3(span, 0.4, depth), steel, frame)
	_box("shed", center + Vector3.UP * 6.46, Vector3(span, 1.44, depth),
		walls.lightened(0.16), frame)
	_box("metal", center + Vector3.UP * 7.28, Vector3(span + 0.6, 0.24, depth + 0.6), steel, frame)
	var apron := dock + front * 0.84
	_box("stone", apron + Vector3.UP * 0.51, Vector3(span, 1.18, 1.68), CONCRETE, frame)
	_box("metal", apron + Vector3.UP * 5.24, Vector3(span + 0.3, 0.18, 2.72), steel, frame)
	_box("metal", dock + front * 2.17 + Vector3.UP * 5.23,
		Vector3(span + 0.36, 0.31, 0.13), walls.lightened(0.32), frame)
	for i in range(bays + 1):
		var pier := dock + frame.x * (i * pitch - span * 0.5)
		_box("stone", pier - front * 0.19 + Vector3.UP * 3.59,
			Vector3(0.42, 7.18, 0.82), walls.lightened(0.19), frame)
		if detailed:
			# Brackets transmit the canopy load back to the same piers.
			_box("metal", pier + front * 0.9 + Vector3.UP * 4.56,
				Vector3(0.14, 0.16, 2.16), steel, frame.rotated(frame.x, -0.62))
			_box("metal", pier + front * 0.28 + Vector3.UP * 2.52, Vector3(0.11, 5.05, 0.12), steel, frame)
		if i == bays:
			continue
		var entry := pier + frame.x * pitch * 0.5
		var door := minf(3.86, pitch - 1.24)
		for side: float in [-1, 1]:
			var jamb := entry + frame.x * side * (pitch + door) * 0.25
			_box("stone", jamb - front * 0.27 + Vector3.UP * 3.25,
				Vector3((pitch - door) * 0.5, 4.3, 0.55), walls, frame)
		_box("shutter", entry - front * 0.40 + Vector3.UP * 3.02, Vector3(door, 3.84, 0.16),
			Color("#859196") if i % 3 else Color("#63747d"), frame)
		_box("metal", entry - front * 0.15 + Vector3.UP * 5.0,
			Vector3(door + 0.36, 0.46, 0.72), steel, frame)
		_box("light", entry + front * 1.54 + Vector3.UP * 5.12,
			Vector3(1.35, 0.085, 0.24), AMBER, frame)
		if detailed:
			_box("metal", entry + front * 0.68 + Vector3.UP * 1.12,
				Vector3(2.65, 0.06, 2.03), DARK_STEEL, frame)
			for side: float in [-1, 1]:
				var edge := entry + frame.x * side * (door * 0.5 - 0.06)
				_box("metal", edge + Vector3.UP * 2.95, Vector3(0.22, 3.7, 0.42), DARK_STEEL, frame)
				_box("metal", edge + front * 1.79 + Vector3.UP * 0.78, Vector3(0.32, 0.6, 0.28), DARK_STEEL, frame)
				_box("metal", edge + front * 1.44 + Vector3.UP * 1.63, Vector3(0.16, 1.08, 0.16), AMBER, frame)
	if barrel:
		var arch := frame.rotated(Vector3.UP, PI * 0.5)
		var crown := center + Vector3.UP * 9.64
		_prop("metal", crown, Vector3(depth + 0.4, 4.56, span + 0.35), Color("#4d7076"), arch, Shape.BARREL)
		for i in range(bays + 1):
			var rib := crown + frame.x * (i * pitch - span * 0.5)
			_prop("metal", rib, Vector3(depth + 0.66, 4.78, 0.28), Color("#93a4a1"), arch, Shape.BARREL)
	else:
		var rise := pitch * 0.45
		for i in bays:
			var rafter := center + frame.x * ((i + 0.5) * pitch - span * 0.5) + Vector3.UP * 7.39
			_prop("metal", rafter + Vector3.UP * rise * 0.5, Vector3(pitch, rise, depth + 0.52),
				Color("#627380"), frame, Shape.SAWTOOTH)
			var ridge := rafter + frame.x * pitch * 0.5
			_box("shed", ridge + Vector3.UP * rise * 0.48,
				Vector3(0.13, rise * 0.86, depth + 0.19), steel, frame)
			_box("metal", ridge + Vector3.UP * rise, Vector3(0.29, 0.18, depth + 0.74),
				walls.lightened(0.33), frame)
			_box("metal", rafter + front * (depth * 0.5 + 0.26) + Vector3.UP * rise * 0.5,
				Vector3(Vector2(pitch, rise).length(), 0.24, 0.26), steel, frame.rotated(front, atan2(rise, pitch)))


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
	_quayside()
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
	_warehouse(center, Vector2(31, 16), center.x > 0.0)
	if center.x < 0:
		# The western elevator's gallery links five grain bins to its tall loading head.
		var silo := center + Vector3(-12, 0, -15)
		for bin in 5:
			var base := silo + Vector3.RIGHT * 6.3 * bin
			# These convex walls face the low sun; leave room for the lit flank.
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
	var sawtooth := PackedVector2Array([Vector2(-0.5, -0.5), Vector2(0.5, -0.5), Vector2(0.5, 0.5)])
	var barrel := PackedVector2Array()
	var segments := 10 if _quality > 0 else 6
	for i in range(segments + 1):
		var angle := PI * float(i) / float(segments)
		barrel.append(Vector2(cos(angle) * 0.5, sin(angle) - 0.5))
	var cargo := Freight.new().build()
	_shapes = [BoxMesh.new(), cylinder, taper, _roof_mesh(sawtooth), _roof_mesh(barrel),
		Freight.new().build(cargo), cargo]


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
	var verge := ShaderMaterial.new()
	verge.shader = preload("res://world/tracks/harbor_city/harbor_verge.gdshader")
	var paint := verge.duplicate() as ShaderMaterial
	paint.set_shader_parameter("paint", true)
	var ribbons := {"asphalt": asphalt, "stone": verge, "paint": paint}
	for material: ShaderMaterial in ribbons.values():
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
