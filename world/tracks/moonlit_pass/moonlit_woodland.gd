extends RefCounted
## Roadside geometry. Distant trees are handled separately by the hillside scenery.

const CELL_SIZE := 96.0
const GOLDEN_ANGLE := 2.39996
const BARK := Color("#57443d")
const FERN := Color("#607344")
const GRASS := Color("#7c8053")
const BATCH_NAMES := ["RoadsideSugi", "RoadsideYoungSugi", "VergeFerns", "VergeGrass"]
const SOLID_UV := Vector2(0.027, 0.055)

static var _needle_atlas: ImageTexture

var _track: RaceTrack
var _height_at: Callable
var _clearance_at: Callable
var _rng := RandomNumberGenerator.new()
var _batches: Dictionary = {}


func build(track: RaceTrack, quality: int, ground_height: Callable, verge_clearance: Callable) -> void:
	_track = track
	_height_at = ground_height
	_clearance_at = verge_clearance
	_batches.clear()
	_rng.seed = 818279
	_plant_cedars()
	_rng.seed = 797363
	_plant_verge()
	_rng.seed = 591760
	_plant_grove(147, 241, -1.0, 0.94)
	_plant_grove(263, 395, 1.0, 1.08)
	_plant_grove(1774, 1910, 1.0, 0.86)
	var material := StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	material.vertex_color_is_srgb = true
	material.roughness = 0.96
	material.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	var undergrowth := material.duplicate() as StandardMaterial3D
	material.albedo_texture = _cedar_atlas()
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	material.alpha_scissor_threshold = 0.34
	material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	var detailed := quality > 0
	var meshes: Array[ArrayMesh] = [
		_cedar_mesh(83913, false, detailed),
		_cedar_mesh(96321, true, detailed),
		_fern_mesh(detailed),
		_grass_mesh(detailed),
	]
	for key: Vector3i in _batches:
		var batch: Array[Transform3D] = _batches[key]
		var instances := MultiMesh.new()
		instances.transform_format = MultiMesh.TRANSFORM_3D
		instances.mesh = meshes[key.z]
		instances.instance_count = batch.size()
		for index in batch.size():
			instances.set_instance_transform(index, batch[index])
		var grove := MultiMeshInstance3D.new()
		grove.name = BATCH_NAMES[key.z]
		grove.multimesh = instances
		grove.material_override = material if key.z < 2 else undergrowth
		grove.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if key.z >= 2:
			grove.visibility_range_end = 158.0
		_track.add_child(grove)


func _plant_cedars() -> void:
	for meter in range(59, 2457, 11):
		for side: float in [-1.0, 1.0]:
			var s := float(meter) + _rng.randf_range(-3.7, 3.7)
			var density := _tree_density(s, side)
			var grove := 0.61 + 0.39 * sin(s * 0.077 + side * 1.4) * sin(s * 0.016 - side)
			if _rng.randf() > density * grove:
				continue
			var beyond := _rng.randf_range(4.7, 12.0)
			if s < 90.0:
				beyond += 3.0
			var center := _verge_point(s, side, beyond)
			var size := _rng.randf_range(0.72, 1.25)
			if _try_plant(center, int(_rng.randf() < 0.32), Vector3(size, size, size), 3.7, 0.19):
				# Stagger a second row behind the first. Gaps between groups remain long enough
				# to read rock, slope and distant terrain while driving.
				if _rng.randf() < density * 0.74:
					var deep := _verge_point(s + _rng.randf_range(-4.0, 5.0), side, beyond + _rng.randf_range(5.1, 10.4))
					var taller := _rng.randf_range(0.84, 1.32)
					_try_plant(deep, int(_rng.randf() < 0.26), Vector3(taller, taller, taller), 4.5, 0.24)


func _tree_density(s: float, side: float) -> float:
	if s < 90.0:
		return 0.48 if side > 0.0 else 0.20
	if s < 663.0:
		return 0.30 if side < 0.0 and s > 375.0 and s < 568.0 else 0.92
	if s < 1150.0:
		return 0.53 if side < 0.0 else 0.0
	if s < 1760.0:
		return 0.09 if side < 0.0 and s > 1240.0 and s < 1395.0 else 0.32
	return 0.78 if s > 1925.0 else 0.57


func _plant_grove(begin: int, end: int, side: float, scale: float) -> void:
	for meter in range(begin, end, 9):
		var s := float(meter) + _rng.randf_range(-3.7, 3.7)
		var depth := _rng.randf_range(4.8, 11.0)
		var point := _verge_point(s, side, depth)
		var height := _rng.randf_range(0.64, 1.43) * scale
		var width := height * _rng.randf_range(0.82, 1.12)
		if _tree_spacing(point, 4.4):
			_try_plant(point, int(_rng.randf() < 0.45), Vector3(width, height, width), 4.0, 0.21)
		var back := _verge_point(s + _rng.randf_range(-5.5, 5.5), side, depth + _rng.randf_range(5.2, 11.3))
		if _rng.randf() < 0.75 and _tree_spacing(back, 4.7):
			var young := _rng.randf_range(0.66, 1.06) * scale
			_try_plant(back, int(_rng.randf() < 0.61), Vector3(young, young * 1.14, young), 4.5, 0.19)
		for tuft in _rng.randi_range(2, 4):
			var edge := _verge_point(s + _rng.randf_range(-4.2, 4.2), side, _rng.randf_range(2.6, 6.5))
			var span := _rng.randf_range(0.67, 1.56)
			_try_plant(edge, 3 if tuft % 3 != 0 else 2, Vector3(span, span * 0.74, span), 2.4, 0.06)


func _tree_spacing(point: Vector2, minimum_distance: float) -> bool:
	var cell := Vector2i((point / CELL_SIZE).floor())
	for z in range(cell.y - 1, cell.y + 2):
		for x in range(cell.x - 1, cell.x + 2):
			for variant in 2:
				var key := Vector3i(x, z, variant)
				if not _batches.has(key):
					continue
				for pose: Transform3D in _batches[key]:
					if point.distance_squared_to(Vector2(pose.origin.x, pose.origin.z)) < minimum_distance * minimum_distance:
						return false
	return true


func _plant_verge() -> void:
	for meter in range(55, 2491, 11):
		for side: float in [-1.0, 1.0]:
			var station := float(meter) + _rng.randf_range(-5.0, 5.0)
			var density := _tree_density(station, side)
			if _rng.randf() > 0.31 + density * 0.46:
				continue
			var setback := _rng.randf_range(3.0, 7.7)
			var use_fern := _rng.randf() < 0.09 + density * 0.64
			var kind := 2 if use_fern else 3
			for clump in _rng.randi_range(2, 5):
				var s := station + _rng.randf_range(-2.7, 3.8)
				var point := _verge_point(s, side, setback + _rng.randf_range(-1.1, 1.8))
				var size := _rng.randf_range(0.64, 1.5)
				_try_plant(point, kind, Vector3(size, size, size), 2.0, 0.06)


func _verge_point(station: float, side: float, beyond: float) -> Vector2:
	var width := _track.half_width_at(station) + _track.shoulder_width_at(station)
	var point := _track.position_at(station) + _track.forward_at(station).cross(Vector3.UP) * side * (width + beyond)
	return Vector2(point.x, point.z)


func _try_plant(point: Vector2, kind: int, scale: Vector3, clearance: float, sink: float) -> bool:
	# The clearance field also rejects intrusions from any nearby leg of a hairpin.
	if float(_clearance_at.call(point)) < clearance:
		return false
	var height := float(_height_at.call(point))
	var position := Vector3(point.x, height - sink, point.y)
	var basis := Basis(Vector3.UP, _rng.randf_range(0.0, TAU)).scaled_local(scale)
	var key := Vector3i(floori(point.x / CELL_SIZE), floori(point.y / CELL_SIZE), kind)
	if not _batches.has(key):
		var batch: Array[Transform3D] = []
		_batches[key] = batch
	_batches[key].append(Transform3D(basis, position))
	return true


func _cedar_mesh(seed_number: int, young: bool, detailed: bool) -> ArrayMesh:
	var batch := _surface()
	var random := RandomNumberGenerator.new()
	random.seed = seed_number
	var height := 10.7 if young else 14.6
	var ring_count := 7 if young else 8
	var lean := Vector2(-0.42, 0.58) if young else Vector2(0.18, -0.23)
	var width := 0.232 if young else 0.32
	var leaf_color := Color("#d0d6b2") if young else Color("#c8d3c2")
	var stem_points := PackedVector3Array([
		Vector3(0.0, -0.55, 0.0), Vector3(0.06, 0.35, 0.06),
		_stem_at(height * 0.22, height, lean), _stem_at(height * 0.52, height, lean),
		_stem_at(height * 0.82, height, lean), _stem_at(height, height, lean),
	])
	var stem_widths := PackedFloat32Array([1.52, 0.91, 0.66, 0.37, 0.17, 0.005])
	_trunk(batch, stem_points, stem_widths, width, 7 if detailed else 6)
	for level in ring_count:
		var level_t := float(level) / float(ring_count - 1)
		var y := height * lerpf(0.32, 0.94, level_t)
		var branch_count := 4 if level < ring_count - 2 and detailed else 3
		var first_angle := float(level) * GOLDEN_ANGLE + (1.8 if young else 0.0)
		for branch in branch_count:
			var angle := first_angle + TAU * (float(branch) / float(branch_count) + random.randf_range(-0.075, 0.075))
			var axis := Vector3(cos(angle), 0.0, sin(angle))
			var reach := (2.55 if young else 3.35) * pow(1.0 - 0.83 * level_t, 0.78) * random.randf_range(0.78, 1.15)
			var origin := _stem_at(y + random.randf_range(-0.38, 0.39), height, lean)
			var branch_end := origin + axis * reach * 0.83 + Vector3.UP * reach * random.randf_range(-0.19, 0.09)
			if level < 4:
				_twig(batch, origin, branch_end, (0.090 if young else 0.118) * (1.0 - level_t), 0.016, BARK.darkened(0.17))
			var color := leaf_color.darkened(random.randf_range(0.01, 0.23))
			_spray(batch, branch_end, axis, reach, color, random)
			if detailed and level < ring_count - 1:
				var fork := axis.rotated(Vector3.UP, random.randf_range(0.38, 0.94) * (-1.0 if branch % 2 == 0 else 1.0))
				var inside := origin.lerp(branch_end, random.randf_range(0.41, 0.61)) + fork * reach * 0.27 + Vector3.UP * reach * 0.15
				_spray(batch, inside, fork, reach * random.randf_range(0.54, 0.77), color.lightened(0.06), random)
	var crown := _stem_at(height * 0.936, height, lean)
	_spray(batch, crown, Vector3(0.38, 0.88, 0.18).normalized(), height * 0.081, leaf_color, random)
	return batch.commit()


func _stem_at(height_at: float, height: float, lean: Vector2) -> Vector3:
	var amount := pow(height_at / height, 1.23)
	return Vector3(lean.x * amount + 0.12 * sin(amount * 6.0), height_at, lean.y * amount)


func _trunk(batch: SurfaceTool, centers: PackedVector3Array, widths: PackedFloat32Array, width: float, sides: int) -> void:
	for ring in centers.size() - 1:
		for side in sides:
			var angle := TAU * float(side) / float(sides)
			var next_angle := TAU * float(side + 1) / float(sides)
			var a := Vector3(cos(angle), 0.0, sin(angle))
			var b := Vector3(cos(next_angle), 0.0, sin(next_angle))
			var shade := 0.15 + 0.15 * sin(angle * 2.0 + 0.8) + 0.03 * float(side % 3)
			var color := BARK.darkened(shade)
			var rough_a := 1.13 if side % 2 == 0 else 0.92
			var rough_b := 1.13 if (side + 1) % 2 == 0 else 0.92
			var a0 := centers[ring] + a * width * widths[ring] * rough_a
			var a1 := centers[ring + 1] + a * width * widths[ring + 1] * rough_a
			var b0 := centers[ring] + b * width * widths[ring] * rough_b
			var b1 := centers[ring + 1] + b * width * widths[ring + 1] * rough_b
			var outward := (a + b).normalized()
			_triangle(batch, a0, a1, b0, outward, color, 0.49)
			_triangle(batch, b0, a1, b1, outward, color, 0.49)


func _twig(batch: SurfaceTool, start: Vector3, finish: Vector3, wide: float, narrow: float, color: Color) -> void:
	var axis := (finish - start).normalized()
	var right := axis.cross(Vector3.UP).normalized()
	var up := right.cross(axis)
	for side in 3:
		var a := right.rotated(axis, TAU * float(side) / 3.0)
		var b := right.rotated(axis, TAU * float(side + 1) / 3.0)
		var outward := (a + b + up * 0.02).normalized()
		_triangle(batch, start + a * wide, finish + a * narrow, start + b * wide, outward, color)
		_triangle(batch, start + b * wide, finish + a * narrow, finish + b * narrow, outward, color)


func _spray(batch: SurfaceTool, center: Vector3, forward: Vector3, reach: float, color: Color, random: RandomNumberGenerator) -> void:
	# The two cards leave a feathery profile when viewed either from the road or
	# from the opposite hillside. Each is attached along the bough's axis.
	var across := forward.cross(Vector3.UP).normalized()
	for sheet: float in [-1.0, 1.0]:
		var axis := (forward + Vector3.UP * random.randf_range(-0.10, 0.31)).normalized()
		var crosswise := (across * sheet + Vector3.UP * random.randf_range(0.55, 1.42)).normalized()
		var start := center - axis * reach * (0.69 + 0.13 * sheet)
		var finish := center + axis * reach * random.randf_range(0.53, 0.78)
		var width := crosswise * reach * random.randf_range(0.34, 0.49)
		var normal := (Vector3.UP + across * sheet * 0.36).normalized()
		var a := start - width
		var b := start + width
		var c := finish - width * 0.87
		var d := finish + width * 0.87
		_leaf_vertex(batch, a, normal, color, Vector2(0.090, 0.0))
		_leaf_vertex(batch, b, normal, color, Vector2(0.090, 1.0))
		_leaf_vertex(batch, c, normal, color, Vector2(0.999, 0.0))
		_leaf_vertex(batch, c, normal, color, Vector2(0.999, 0.0))
		_leaf_vertex(batch, b, normal, color, Vector2(0.090, 1.0))
		_leaf_vertex(batch, d, normal, color, Vector2(0.999, 1.0))


func _cedar_atlas() -> ImageTexture:
	if _needle_atlas:
		return _needle_atlas
	var image := Image.create_empty(256, 128, false, Image.FORMAT_RGBA8)
	image.fill(Color(0.27, 0.38, 0.30, 0.0))
	image.fill_rect(Rect2i(0, 0, 15, 15), Color.WHITE)
	var random := RandomNumberGenerator.new()
	random.seed = 71929
	var shoot := Color("#425748")
	var brown := Color("#624c3d")
	var stem_a := Vector2(24.0, 70.0)
	var stem_b := Vector2(250.0, 62.0)
	_atlas_stroke(image, stem_a, stem_b, brown, 1)
	for twig in 43:
		var age := (float(twig) + 0.6) / 43.0
		var side := -1.0 if twig % 2 == 0 else 1.0
		var base := stem_a.lerp(stem_b, age)
		var envelope := pow(sin(PI * age * 0.88), 0.48) * (1.0 - age * 0.59)
		var limb := Vector2(random.randf_range(13.0, 40.0), side * random.randf_range(34.0, 64.0)) * envelope
		var finish := base + limb
		var dark := shoot.darkened(random.randf_range(0.0, 0.23))
		_atlas_stroke(image, base, finish, dark, 1)
		for bud in 22:
			var maturity := (float(bud) + 0.38) / 22.0
			var root := base.lerp(finish, maturity)
			var offset := Vector2(random.randf_range(-7.0, 8.0), side * random.randf_range(1.0, 8.0))
			var leaf := root + offset * (1.1 - maturity * 0.44) + Vector2(6.0, 0.0)
			var color := dark.lerp(Color("#869985"), random.randf_range(0.04, 0.47))
			_atlas_stroke(image, root, leaf, color, int(bud % 3 != 0))
	image.generate_mipmaps()
	_needle_atlas = ImageTexture.create_from_image(image)
	return _needle_atlas


func _atlas_stroke(image: Image, start: Vector2, finish: Vector2, color: Color, radius: int) -> void:
	var samples := maxi(ceili(start.distance_to(finish)), 1)
	for step in samples + 1:
		var at := Vector2i(start.lerp(finish, float(step) / float(samples)).round())
		for y in range(-radius, radius + 1):
			for x in range(-radius, radius + 1):
				var p := at + Vector2i(x, y)
				if p.x >= 21 and p.x < 255 and p.y >= 1 and p.y < 127:
					image.set_pixelv(p, color)


func _leaf_vertex(batch: SurfaceTool, position: Vector3, normal: Vector3, color: Color, uv: Vector2) -> void:
	batch.set_normal(normal)
	batch.set_color(color)
	batch.set_uv(uv)
	batch.add_vertex(position)


func _fern_mesh(detailed: bool) -> ArrayMesh:
	var batch := _surface()
	var frond_count := 8 if detailed else 6
	var leaf_count := 6 if detailed else 4
	for frond in frond_count:
		var angle := float(frond) * GOLDEN_ANGLE
		var out := Vector3(cos(angle), 0.0, sin(angle))
		var across := out.cross(Vector3.UP)
		var spread := 0.55 + 0.27 * sin(float(frond) * 2.9 + 1.3)
		var height := 0.43 + 0.23 * sin(float(frond) * 4.2)
		for leaf in leaf_count:
			var t := (float(leaf) + 0.7) / float(leaf_count)
			var root := _frond_at(t, out, spread, height)
			var next := _frond_at(minf(t + 1.12 / float(leaf_count), 1.0), out, spread, height)
			_triangle(batch, root + across * 0.014, root - across * 0.014, next + across * 0.009, Vector3.UP, FERN.darkened(0.22))
			var blade_width := 0.17 * sin(PI * (t * 0.9 + 0.1))
			var blade_color := FERN.lightened(t * 0.13).darkened(float(frond % 3) * 0.10)
			for side: float in [-1.0, 1.0]:
				var tip := root + across * blade_width * side + out * (0.061 + t * 0.035) + Vector3.UP * (0.04 - t * 0.025)
				_triangle(batch, root - out * 0.045, tip, root + out * 0.055, Vector3.UP, blade_color, 0.68)
	return batch.commit()


func _frond_at(t: float, out: Vector3, spread: float, height: float) -> Vector3:
	return out * spread * pow(t, 1.25) + Vector3.UP * height * sin(t * 2.36)


func _grass_mesh(detailed: bool) -> ArrayMesh:
	var batch := _surface()
	for blade in (13 if detailed else 9):
		var angle := float(blade) * GOLDEN_ANGLE
		var out := Vector3(cos(angle), 0.0, sin(angle))
		var across := out.cross(Vector3.UP)
		var scale := 0.33 + 0.24 * sin(float(blade) * 3.32 + 1.8)
		var middle := out * scale * 0.36 + Vector3.UP * scale * 0.99
		var tip := out * scale * 1.15 + Vector3.UP * scale * 1.24
		var color := GRASS.lerp(FERN, 0.5 + 0.37 * cos(float(blade) * 2.7))
		var foot := out * 0.07
		var half_width := (0.035 + 0.027 * sin(float(blade) * 3.05))
		_triangle(batch, foot - across * half_width, middle + across * half_width * 0.64,
			foot + across * half_width, out, color.darkened(0.22))
		_triangle(batch, foot - across * half_width, middle - across * half_width * 0.64,
			middle + across * half_width * 0.64, out, color.darkened(0.19))
		_triangle(batch, middle - across * half_width * 0.64, tip, middle + across * half_width * 0.64,
			out, color, 0.50)
	return batch.commit()


func _surface() -> SurfaceTool:
	var batch := SurfaceTool.new()
	batch.begin(Mesh.PRIMITIVE_TRIANGLES)
	return batch


func _triangle(batch: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, outward: Vector3, color: Color, smoothness := 0.0) -> void:
	# Godot uses clockwise winding for front faces.
	var normal := (c - a).cross(b - a).normalized()
	if normal.dot(outward) < 0.0:
		var vertex := b
		b = c
		c = vertex
		normal = -normal
	normal = normal.lerp(outward.normalized(), smoothness).normalized()
	for vertex: Vector3 in [a, b, c]:
		_leaf_vertex(batch, vertex, normal, color, SOLID_UV)
