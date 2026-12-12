extends RefCounted
## Hillside groves fade in and out along the route. All clearance tests are horizontal so
## a crown beside one leg of a switchback also clears the road above or below it.

const Models := preload("res://world/tracks/dawn_coast/grove_meshes.gd")
const ROAD_CELL := 32.0
const TREE_CELL := 9.0
const OPEN_COAST_GAP := 26.0
const DENSE_WOODS := [Vector2(0.418, 0.504), Vector2(0.610, 0.708), Vector2(0.750, 0.850)]
const BATCH_SIZES := [88.0, 88.0, 118.0, 118.0, 86.0, 145.0, 64.0, 54.0]
const BATCH_NAMES := ["CoastalPines", "EvergreenOaks", "HillsidePines", "HillsideOaks",
	"GroveSaplings", "RidgeCanopy", "VergeScrub", "VergeGrass"]
const DRAW_STANDARD := [560.0, 550.0, 760.0, 760.0, 440.0, 950.0, 210.0, 140.0]
const DRAW_LOW := [390.0, 390.0, 560.0, 560.0, 320.0, 725.0, 145.0, 84.0]

enum { PINE, OAK, HILL_PINE, HILL_OAK, SAPLING, RIDGE, SCRUB, GRASS }

var _track: RaceTrack
var _ground: Callable
var _random := RandomNumberGenerator.new()
var _patches := FastNoiseLite.new()
var _road_grid: Dictionary[Vector2i, PackedInt32Array] = {}
var _road_points := PackedVector2Array()
var _road_edges := PackedVector2Array()
var _road_widths := PackedFloat32Array()
var _max_road_width := 0.0
var _tree_grid: Dictionary = {}
var _batches: Dictionary = {}
var _meshes: Array[ArrayMesh]
var _radii := PackedFloat32Array()


func build(track: RaceTrack, quality: int, ground: Callable) -> void:
	_track = track
	_ground = ground
	var standard := quality > 0
	_patches.seed = 11939
	_patches.frequency = 0.022
	_patches.fractal_type = FastNoiseLite.FRACTAL_FBM
	_patches.fractal_octaves = 2
	_meshes = Models.make_meshes(standard)
	for mesh in _meshes:
		# Include the whole canopy, including the outer corners of the foliage cards.
		var radius_sq := 0.0
		var vertices: PackedVector3Array = mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		for vertex in vertices:
			radius_sq = maxf(radius_sq, vertex.x * vertex.x + vertex.z * vertex.z)
		_radii.append(sqrt(radius_sq))
	_index_road()
	_random.seed = 713392
	_plant_trees(standard)
	_random.seed = 613789
	_plant_hillsides(standard)
	_random.seed = 522091
	_plant_dense_woods(standard)
	_random.seed = 351890
	_plant_verge(standard)
	_draw_batches(standard)

	_road_grid.clear()
	_road_points.clear()
	_road_edges.clear()
	_road_widths.clear()
	_max_road_width = 0.0
	_tree_grid.clear()
	_batches.clear()
	_radii.clear()
	_meshes.clear()
	_track = null
	_ground = Callable()


func _plant_trees(standard: bool) -> void:
	var s := _track.length * 0.355
	while s < _track.length * 0.915:
		for side: float in [-1.0, 1.0]:
			var station := s + _random.randf_range(-4.1, 4.1)
			var fraction := station / _track.length
			var forest := _forest(fraction)
			var edge := _verge(station, side, 9.0)
			var patch := _grove_density(edge, fraction, side)
			if _random.randf() > forest * patch:
				continue
			var kind := PINE if _random.randf() < _pine_share(fraction) else OAK
			var size := _random.randf_range(0.65, 1.29)
			var spread := size * _random.randf_range(0.80, 1.09)
			var beyond := _radii[kind] * spread + _random.randf_range(3.4, 12.0)
			_plant(_verge(station, side, beyond), kind, Vector3(spread, size, spread))
		s += 8.9 if standard else 11.7


func _plant_hillsides(standard: bool) -> void:
	# Stagger stands across the slopes. The broad depth bands overlap at their edges.
	var depths := [21.0, 39.0, 63.0, 96.0, 137.0]
	for row in depths.size():
		var s := _track.length * 0.375 + _random.randf_range(0.0, 20.0)
		while s < _track.length * 0.91:
			for side: float in [-1.0, 1.0]:
				var station := s + _random.randf_range(-7.0, 7.0)
				var fraction := station / _track.length
				var depth: float = depths[row] + _random.randf_range(-0.18, 0.22) * depths[row]
				var point := _verge(station, side, depth)
				var patch := _grove_density(point, fraction, side)
				if _random.randf() > _forest(fraction) * patch * (1.12 - row * 0.064):
					continue
				var kind := HILL_PINE if _random.randf() < _pine_share(fraction) else HILL_OAK
				var size := _random.randf_range(0.68, 1.46)
				var spread := size * _random.randf_range(0.80, 1.12)
				_plant(point, kind, Vector3(spread, size, spread))
			s += (14.2 if standard else 21.0) + row * 1.27


func _plant_dense_woods(standard: bool) -> void:
	for reach: Vector2 in DENSE_WOODS:
		var s := (reach.x - 0.016) * _track.length
		while s < (reach.y + 0.012) * _track.length:
			var fraction := s / _track.length
			var taper := smoothstep(reach.x - 0.016, reach.x + 0.007, fraction) * (1.0 - smoothstep(reach.y - 0.007, reach.y + 0.012, fraction))
			for side: float in [-1.0, 1.0]:
				_understory(s, side, taper, standard)
				_ridge_woods(s, side, taper, standard)
			s += 13.0 if standard else 18.0


func _understory(station: float, side: float, taper: float, standard: bool) -> void:
	for band: float in [9.0, 19.0, 33.0]:
		var point := _verge(station, side, band)
		var density := clampf(0.91 + _patches.get_noise_2dv(point) * 0.85, 0.38, 0.97)
		if _random.randf() > density * taper:
			continue
		for member in _random.randi_range(3, 5 if standard else 4):
			var p := _verge(station + _random.randf_range(-7.0, 7.0), side, band + _random.randf_range(-3.7, 4.7))
			var kind := SAPLING
			var size := _random.randf_range(0.75, 1.30)
			if (band < 12.0 and _random.randf() < 0.43) or (member % 4 == 3):
				kind = SCRUB
				size = _random.randf_range(1.18, 2.41)
			var span := size * _random.randf_range(0.87, 1.16)
			_plant(p, kind, Vector3(span, size, span))
		# Irregular groups of taller trees behind the saplings close gaps in the canopy.
		if band > 12.0 and _random.randf() < taper * 0.72:
			var kind := HILL_PINE if _random.randf() < 0.47 else HILL_OAK
			var size := _random.randf_range(0.79, 1.26)
			_plant(point, kind, Vector3(size, size, size))


func _ridge_woods(station: float, side: float, taper: float, standard: bool) -> void:
	for band: float in [62.0, 86.0, 119.0, 159.0, 205.0, 260.0, 323.0]:
		var point := _verge(station, side, band)
		var density := clampf(0.89 + _patches.get_noise_2dv(point * 0.63) * 1.18, 0.32, 0.98)
		if _random.randf() > taper * density:
			continue
		var members := 4 if standard or band < 100.0 else 3
		for member in members:
			var p := _verge(station + _random.randf_range(-11.7, 11.7), side,
				band + _random.randf_range(-13.5, 13.5))
			var size := _random.randf_range(0.84, 1.60)
			var span := size * _random.randf_range(0.86, 1.18)
			var kind := RIDGE
			if band < 90.0 and member == 0:
				kind = HILL_PINE if _random.randf() < 0.61 else HILL_OAK
			_plant(p, kind, Vector3(span, size, span))


func _plant_verge(standard: bool) -> void:
	var s := 25.0
	while s < _track.length - 27.0:
		for side: float in [-1.0, 1.0]:
			var station := s + _random.randf_range(-4.0, 4.0)
			var forest := _forest(station / _track.length)
			var base := _verge(station, side, 4.3)
			var patch := clampf(_patches.get_noise_2dv(base) + 0.72, 0.26, 1.0)
			if _random.randf() > (0.12 + forest * 0.84) * patch:
				continue
			if forest > 0.24 and _random.randf() < forest * 0.78:
				var shrub_size := _random.randf_range(0.6, 1.58)
				var shrub := _verge(station, side, _random.randf_range(4.5, 13.0))
				_plant(shrub, SCRUB, Vector3(shrub_size, shrub_size * 0.86, shrub_size))
			var setback := _random.randf_range(1.8, 7.0)
			for clump in _random.randi_range(2, 5 if standard else 3):
				var point := _verge(station + _random.randf_range(-4.3, 4.3), side,
					setback + _random.randf_range(-0.64, 2.0))
				var size := _random.randf_range(0.56, 1.36) * lerpf(0.69, 1.0, forest)
				_plant(point, GRASS, Vector3(size, size, size))
		s += 9.8 if standard else 15.8


func _forest(fraction: float) -> float:
	return smoothstep(0.345, 0.49, fraction) * (1.0 - smoothstep(0.805, 0.919, fraction))


func _pine_share(fraction: float) -> float:
	return 0.46 + 0.39 * smoothstep(0.48, 0.65, fraction) - 0.30 * smoothstep(0.72, 0.85, fraction)


func _grove_density(point: Vector2, fraction: float, side: float) -> float:
	var patch := _patches.get_noise_2dv(point)
	var gap := 0.19 * sin(TAU * (fraction * 6.4 + side * 0.17))
	return clampf(0.73 + patch * 0.82 + gap, 0.14, 0.96)


func _verge(station: float, side: float, beyond: float) -> Vector2:
	var width := _track.half_width_at(station) + _track.shoulder_width_at(station)
	var point := _track.position_at(station) + _track.forward_at(station).cross(Vector3.UP) * side * (width + beyond)
	return Vector2(point.x, point.z)


func _plant(point: Vector2, kind: int, scale: Vector3) -> void:
	var radius := _radii[kind] * maxf(scale.x, scale.z)
	var is_tree := kind <= RIDGE
	var extra_gap := 53.0 if kind == RIDGE else 0.0
	if not _clear_of_road(point, radius + 0.40, is_tree, extra_gap):
		return
	var height := float(_ground.call(point.x, point.y))
	var coast_clearance := 4.6 if is_tree else (2.35 if kind == SCRUB else 0.95)
	if height < coast_clearance:
		return
	if is_tree:
		# Roots need an actual bank. Reject steep cuts and the wet edge of the hillside.
		var root_span := 1.2 * scale.x
		var east := float(_ground.call(point.x + root_span, point.y))
		var west := float(_ground.call(point.x - root_span, point.y))
		var north := float(_ground.call(point.x, point.y - root_span))
		var south := float(_ground.call(point.x, point.y + root_span))
		if minf(minf(east, west), minf(north, south)) < 2.4:
			return
		if Vector2(east - west, north - south).length() > 2.0 * root_span * 1.26:
			return
		if not _reserve_tree(point, radius):
			return
	var sink := 0.18 * scale.y if is_tree else (0.08 if kind == SCRUB else 0.028)
	var bearing := -0.68 + _random.randf_range(-1.45, 1.45) if kind == PINE or kind == HILL_PINE else _random.randf_range(0.0, TAU)
	var fading := _random.randf_range(0.84, 1.0)
	var tint := Color(fading, fading * _random.randf_range(0.92, 1.03), fading * _random.randf_range(0.89, 1.04))
	var cell := Vector2i((point / BATCH_SIZES[kind]).floor())
	var key := Vector3i(cell.x, cell.y, kind)
	if not _batches.has(key):
		_batches[key] = []
	var pose := Transform3D(Basis(Vector3.UP, bearing).scaled_local(scale), Vector3(point.x, height - sink, point.y))
	_batches[key].append([pose, tint])


func _index_road() -> void:
	var step := _track.length / float(_track.points.size())
	for point in _track.points:
		_road_points.append(Vector2(point.x, point.z))
	for index in _road_points.size():
		var start := _road_points[index]
		var finish := _road_points[(index + 1) % _road_points.size()]
		var s := index * step
		var end := s + step
		var width := maxf(_track.half_width_at(s) + _track.shoulder_width_at(s),
			_track.half_width_at(end) + _track.shoulder_width_at(end)) + 0.45
		_road_edges.append(finish - start)
		_road_widths.append(width)
		_max_road_width = maxf(_max_road_width, width)
		var cell_start := Vector2i((start.min(finish) / ROAD_CELL).floor())
		var cell_end := Vector2i((start.max(finish) / ROAD_CELL).floor())
		for z in range(cell_start.y, cell_end.y + 1):
			for x in range(cell_start.x, cell_end.x + 1):
				var key := Vector2i(x, z)
				if not _road_grid.has(key):
					_road_grid[key] = PackedInt32Array()
				var entries: PackedInt32Array = _road_grid[key]
				entries.append(index)
				_road_grid[key] = entries


func _clear_of_road(point: Vector2, radius: float, is_tree: bool, extra_gap: float) -> bool:
	var search := Vector2.ONE * (_max_road_width + radius + maxf(extra_gap, OPEN_COAST_GAP if is_tree else 0.0))
	var first := Vector2i(((point - search) / ROAD_CELL).floor())
	var last := Vector2i(((point + search) / ROAD_CELL).floor())
	for z in range(first.y, last.y + 1):
		for x in range(first.x, last.x + 1):
			var key := Vector2i(x, z)
			if not _road_grid.has(key):
				continue
			for i in _road_grid[key]:
				var along := float(i) / _road_points.size()
				var open_coast := is_tree and (along < 0.345 or along > 0.933)
				var limit := _road_widths[i] + radius + maxf(extra_gap, OPEN_COAST_GAP if open_coast else 0.0)
				var delta := point - _road_points[i]
				if maxf(absf(delta.x), absf(delta.y)) > limit + RaceTrack.SAMPLE_STEP:
					continue
				var edge := _road_edges[i]
				var fraction := clampf(delta.dot(edge) / edge.length_squared(), 0.0, 1.0)
				if (delta - edge * fraction).length_squared() < limit * limit:
					return false
	return true


func _reserve_tree(point: Vector2, radius: float) -> bool:
	var cell := Vector2i((point / TREE_CELL).floor())
	for z in range(cell.y - 1, cell.y + 2):
		for x in range(cell.x - 1, cell.x + 2):
			var key := Vector2i(x, z)
			if not _tree_grid.has(key):
				continue
			for tree: Vector3 in _tree_grid[key]:
				var distance := maxf(3.4, (radius + tree.z) * 0.55)
				if point.distance_squared_to(Vector2(tree.x, tree.y)) < distance * distance:
					return false
	if not _tree_grid.has(cell):
		_tree_grid[cell] = []
	_tree_grid[cell].append(Vector3(point.x, point.y, radius))
	return true


func _draw_batches(standard: bool) -> void:
	var root := Node3D.new()
	root.name = "CoastalGroves"
	_track.add_child(root)
	var material := Models.material()
	for key: Vector3i in _batches:
		var list: Array = _batches[key]
		var multimesh := MultiMesh.new()
		multimesh.transform_format = MultiMesh.TRANSFORM_3D
		multimesh.use_colors = true
		multimesh.mesh = _meshes[key.z]
		multimesh.instance_count = list.size()
		for i in list.size():
			multimesh.set_instance_transform(i, list[i][0])
			multimesh.set_instance_color(i, list[i][1])
		var batch := MultiMeshInstance3D.new()
		batch.name = "%s_%d_%d" % [BATCH_NAMES[key.z], key.x, key.y]
		batch.multimesh = multimesh
		batch.material_override = material
		batch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if standard and key.z <= OAK else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		batch.visibility_range_end = DRAW_STANDARD[key.z] if standard else DRAW_LOW[key.z]
		batch.visibility_range_end_margin = 15.0 if key.z >= SCRUB else 32.0
		batch.extra_cull_margin = 0.25
		root.add_child(batch)
