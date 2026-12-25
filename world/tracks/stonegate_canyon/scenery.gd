extends "res://world/drylands/uplands.gd"

const SUN := Vector3(-0.84, 0.78, -0.54)
const SURFACE := preload("res://world/tracks/stonegate_canyon/sandstone.gdshader")
const MASSES := [
	[Vector2(856, 155), Vector2(137, 204), 137.0, -0.38],
	[Vector2(962, 386), Vector2(164, 188), 167.0, 0.40],
	[Vector2(490, 332), Vector2(142, 174), 116.0, -0.62],
	[Vector2(467, 469), Vector2(169, 122), 103.0, 0.52],
	[Vector2(156, 263), Vector2(221, 164), 110.0, -0.49],
	[Vector2(-136, 495), Vector2(168, 209), 97.0, 0.19],
	[Vector2(450, 840), Vector2(199, 137), 137.0, -0.37],
	[Vector2(-361, 805), Vector2(131, 155), 132.0, 0.37],
]


static func build(track: FourLaneTrack, quality: int) -> void:
	var scenery := new()
	scenery._track = track
	scenery._landscape = Node3D.new()
	scenery._landscape.name = "CanyonLandscape"
	track.add_child(scenery._landscape)
	scenery._build(quality)


func _build(quality: int) -> void:
	const Daylight := preload("res://world/drylands/daylight.gd")
	const Sky := preload("res://world/tracks/stonegate_canyon/horizon.jpg")
	Daylight.light(_track, Sky, SUN, Color("#ffdfb8"), 0.99, Color("#b3d1f0"), Color("#bea69e"), 0.00114)
	_index_road()
	var rock := Geology.material(SURFACE, quality)
	var step := 5.0 if quality > 0 else 8.0
	_ground(rock, Vector2(-650.0, -280.0), ceili(2000.0 / step), ceili(1590.0 / step), step)
	const Scrub := preload("res://world/drylands/scrub.gd")
	Scrub.new().build(_track, _landscape, _ground_at, _gap, rock, quality, false)
	_wall_figures(rock, quality)


func _natural_height(at: Vector2) -> float:
	var wash_center := 640.0 + 42.0 * sin(at.y * 0.0077 - 0.4) + 19.0 * sin(at.y * 0.022 + 1.1)
	var distance := absf(at.x - wash_center)
	var floor := -9.0 + 2.6 * sin(at.x * 0.038 + at.y * 0.019) + 3.0 * sin(at.y * 0.028)
	floor -= 7.8 * (1.0 - smoothstep(9.0, 32.0, distance))
	var crest := 0.0
	for mesa: Array in MASSES:
		var center: Vector2 = mesa[0]
		var radii: Vector2 = mesa[1]
		var delta := (at - center).rotated(mesa[3])
		if absf(delta.x) > radii.x * 1.3 or absf(delta.y) > radii.y * 1.3:
			continue
		var rim := (delta / radii).length() + _field.get_noise_2dv(at * 0.8) * 0.105
		rim += 0.055 * sin(at.x * 0.070 + at.y * 0.036) + 0.060 * sin(at.y * 0.081 - at.x * 0.021)
		var apron := 0.22 * (1.0 - smoothstep(0.58, 1.23, rim))
		var wall := 0.64 * (1.0 - smoothstep(0.70, 0.93, rim))
		var table := 0.14 * (1.0 - smoothstep(0.34, 0.64, rim))
		var height: float = mesa[2] * (apron + wall + table)
		crest = maxf(crest, height)
	var gullies := _field.get_noise_2dv(at)
	var blocks := _field.get_noise_2dv(at * 2.31)
	return floor + 5.0 * gullies + crest * (0.98 + gullies * 0.14 + blocks * 0.045)


func _wall_figures(material: Material, quality: int) -> void:
	var batch := _surface()
	for form: Array in [
		[Vector2(793, 238), Vector2(18, 11), 68.0, 0.27],
		[Vector2(812, 256), Vector2(15, 13), 88.0, 0.49],
		[Vector2(821, 204), Vector2(16, 11), 59.0, 0.74],
		[Vector2(506, 245), Vector2(17, 15), 71.0, 2.06],
		[Vector2(527, 255), Vector2(11, 13), 58.0, 2.45],
		[Vector2(508, 276), Vector2(14, 10), 51.0, 2.91],
		[Vector2(155, 658), Vector2(12, 16), 55.0, 3.47],
		[Vector2(129, 682), Vector2(15, 12), 64.0, 4.29],
	]:
		var at: Vector2 = form[0]
		var radius: Vector2 = form[1]
		if _road_clearance(at).x > maxf(radius.x, radius.y) * 1.16 + 5.0:
			_spire(batch, Vector3(at.x, _ground_at(at) - 4.0, at.y), radius, form[2], form[3])
	_arch(batch, 578.0, 25.0, 27)
	_arch(batch, 2530.0, 33.0, 40)
	_mesh(batch.commit(), material, quality > 0, "ErodedStoneGate")


static func _spire(batch: SurfaceTool, base: Vector3, radius: Vector2, height: float, phase: float) -> void:
	var sections := [
		Vector2(0.0, 1.0), Vector2(0.15, 0.84), Vector2(0.30, 0.59), Vector2(0.40, 0.60),
		Vector2(0.44, 0.48), Vector2(0.59, 0.44), Vector2(0.68, 0.51), Vector2(0.78, 0.36),
		Vector2(0.86, 0.36), Vector2(0.95, 0.25), Vector2(1.0, 0.14),
	]
	var rings: Array[PackedVector3Array] = []
	for layer: Vector2 in sections:
		var ring := PackedVector3Array()
		for vertex in 13:
			var angle := TAU * float(vertex) / 13.0
			var wave := 1.0 + 0.13 * sin(angle * 3.0 + phase) + 0.09 * cos(angle * 7.0 - phase)
			var offset := Vector2.from_angle(angle + layer.x * 0.25 + phase) * radius * (wave * layer.y)
			var lean := Vector2.from_angle(phase) * height * layer.x * 0.055
			var y := (layer.x + (layer.x * 0.018) * sin(angle * 3.0 + phase)) * height
			ring.append(base + Vector3(offset.x + lean.x, y, offset.y + lean.y))
		rings.append(ring)
	for layer in rings.size() - 1:
		for vertex in 13:
			var next := (vertex + 1) % 13
			_quad(batch, rings[layer][vertex], rings[layer][next], rings[layer + 1][vertex],
				rings[layer + 1][next], Color.WHITE)
	var top := rings[-1]
	var tip := base + Vector3.UP * height * 1.005
	for vertex in 13:
		_triangle(batch, tip, top[vertex], top[(vertex + 1) % 13], Color.WHITE)


func _arch(batch: SurfaceTool, station: float, span: float, crown: float) -> void:
	var basis := Basis.looking_at(_track.forward_at(station), Vector3.UP)
	var anchor := _track.position_at(station)
	var previous := PackedVector3Array()
	const SIDES := 24
	for i in range(-40, 41):
		var u := i / 40.0
		var x := u * span * 1.9
		var end := absf(u) * 1.9
		var rise := sqrt(maxf(0.0, 1.0 - end * end))
		# Pin the abutments below grade and keep the full shoulder under the opening.
		var floor_y := lerpf(3.0, crown * 0.70, rise) - 14.0 * smoothstep(0.97, 1.16, end)
		var roof := crown * (1.03 + 0.12 * sin(u * 5.0) + 0.05 * sin(u * 16.2 + crown))
		roof += crown * 0.38 * smoothstep(0.5, 1.18, end)
		roof = lerpf(roof, -9.0, smoothstep(1.42, 1.9, end))
		var ring := PackedVector3Array()
		for j in SIDES:
			var a := TAU * j / SIDES
			var y := lerpf(floor_y, roof, 0.5 + 0.5 * signf(cos(a)) * pow(absf(cos(a)), 0.56))
			var width := span * (0.36 + 0.31 * smoothstep(0.55, 1.52, end))
			var fold := _field.get_noise_2d(x * 4.6, y * 3.7 + j * 2.4)
			var depth := signf(sin(a)) * pow(absf(sin(a)), 0.54) * width
			depth += 1.2 * sin(y * 0.86) + fold * 3.5 + sin(u * 5.6) * 3.2
			var local := Vector3(x + fold, y + fold * 1.9, depth)
			ring.append(anchor + basis * local)
		if not previous.is_empty():
			for j in SIDES:
				var k := (j + 1) % SIDES
				_quad(batch, previous[j], ring[j], previous[k], ring[k], Color.WHITE)
		previous = ring
	for side: float in [-1.0, 1.0]:
		var base := anchor + basis * Vector3(side * span * 1.38, -11.0, side * 5.0)
		_spire(batch, base, Vector2(14, 17), crown * (1.74 + side * 0.27), station * side)
