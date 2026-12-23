extends RefCounted
## Sculpted benches and ore works are visual only. The full road and its runoff stay clear.

const Plant := preload("res://world/tracks/iron_sand_quarry/plant.gd")
const SurfaceShader := preload("res://world/tracks/iron_sand_quarry/quarry_surface.gdshader")
const SkyShader := preload("res://world/tracks/iron_sand_quarry/quarry_sky.gdshader")
const SUN := Vector3(-0.44, 0.51, -0.73)
const GRID_ORIGIN := Vector2(-672, -384)
const GRID_SIZE := Vector2(2016, 1512)
const CELL := 44.0
const ROAD_SAMPLE := 3.0
const CELL_DIAGONAL := 1.41421356237
const BENCHES := [
	[Vector2(964, 189), Vector2(177, 291), -0.25, 81.0],
	[Vector2(826, -174), Vector2(239, 151), 0.30, 67.0],
	[Vector2(1068, 485), Vector2(253, 280), 0.43, 82.0],
	[Vector2(532, 191), Vector2(155, 124), -0.39, 46.0],
	[Vector2(76, 361), Vector2(139, 182), -0.27, 57.0],
	[Vector2(-425, 281), Vector2(169, 255), 0.16, 67.0],
	[Vector2(-460, 669), Vector2(186, 164), 0.39, 48.0],
	[Vector2(465, 662), Vector2(158, 178), 0.38, 52.0],
	[Vector2(156, 854), Vector2(303, 125), -0.08, 62.0],
	[Vector2(134, -181), Vector2(288, 157), -0.22, 51.0],
]
const SPOIL := [
	[Vector2(280, 159), Vector2(58, 42), 20.0],
	[Vector2(227, 136), Vector2(49, 32), 15.0],
	[Vector2(404, 98), Vector2(61, 31), 18.0],
	[Vector2(606, 280), Vector2(46, 40), 17.0],
	[Vector2(-109, 425), Vector2(75, 48), 21.0],
	[Vector2(-307, 706), Vector2(58, 48), 19.0],
	[Vector2(816, -30), Vector2(61, 40), 24.0],
]

var _track: FourLaneTrack
var _landscape: Node3D
var _quality: int
var _buckets: Dictionary[Vector2i, PackedVector4Array] = {}
var _road_samples := PackedVector4Array()
var _yards: Array[Dictionary] = []
var _heights := PackedFloat32Array()
var _spacing: float
var _columns: int
var _rows: int
var _earth: ShaderMaterial


static func build(track: FourLaneTrack, quality: int) -> void:
	var scene := new()
	scene._assemble(track, quality)


func _assemble(track: FourLaneTrack, quality: int) -> void:
	_track = track
	_quality = quality
	_landscape = Node3D.new()
	_landscape.name = "Quarry"
	_track.add_child(_landscape)
	_earth = ShaderMaterial.new()
	_earth.shader = SurfaceShader
	_earth.set_shader_parameter(&"fine_grain", _quality > 0)
	_light()
	_index_road()
	_yard(&"OreMill", 793.0, -65.0, Vector2(55, 25), 0)
	_yard(&"TipFloor", 1552.0, 73.0, Vector2(30, 17), 1)
	_yard(&"Loadout", 2585.0, -65.0, Vector2(37, 17), 2)
	_yard(&"WeighStation", 43.0, 46.0, Vector2(16, 13), 3)
	_terrain()
	_horizon()
	for yard in _yards:
		var site := Node3D.new()
		site.name = yard.name
		site.transform = yard.transform
		_landscape.add_child(site)
		Plant.new().build(site, yard.kind, _quality, _earth)
	_hook_chevrons()
	_scatter()


func _light() -> void:
	var atmosphere := ShaderMaterial.new()
	atmosphere.shader = SkyShader
	atmosphere.set_shader_parameter(&"break_in_cloud", SUN.normalized())
	var runoff := _earth.duplicate() as ShaderMaterial
	runoff.set_shader_parameter(&"runoff", true)
	for child in _track.get_children():
		if child is WorldEnvironment:
			var air: Environment = child.environment
			air.sky.sky_material = atmosphere
			air.ambient_light_color = Color("#c4d0de")
			air.ambient_light_energy = 0.59
			air.fog_light_color = Color("#99a7b4")
			air.fog_density = 0.00076
			air.fog_sun_scatter = 0.0
			air.fog_sky_affect = 0.0
		elif child is DirectionalLight3D:
			child.basis = Basis.looking_at(-SUN.normalized(), Vector3.UP)
			child.light_color = Color("#f3ece3")
			child.light_energy = 0.79
			child.directional_shadow_max_distance = 140.0
			child.directional_shadow_blend_splits = true
		elif child is MeshInstance3D:
			var surface := child.material_override as ShaderMaterial
			if surface and surface.shader == FourLaneTrack.SAND_SHADER:
				child.material_override = runoff


func _index_road() -> void:
	var station := 0.0
	while station < _track.length:
		var point := _track.position_at(station)
		var shoulder := maxf(-_track.edge_offset(station, -1, true), _track.edge_offset(station, 1, true))
		var sample := Vector4(point.x, point.y, point.z, shoulder)
		var key := _cell(Vector2(point.x, point.z))
		var bucket: PackedVector4Array = _buckets.get(key, PackedVector4Array())
		bucket.append(sample)
		_buckets[key] = bucket
		_road_samples.append(sample)
		station += ROAD_SAMPLE


static func _cell(p: Vector2) -> Vector2i:
	return Vector2i(floori(p.x / CELL), floori(p.y / CELL))


# The pad covers the whole triangle and the space between road samples.
# A second road branch can lower the ceiling even if it is not the closest branch.
func _road_profile(p: Vector2, pad: float) -> Vector3:
	var nearest_gap := INF
	var grade := 0.0
	var ceiling := INF
	var key := _cell(p)
	for dz in range(-2, 3):
		for dx in range(-2, 3):
			var bucket: PackedVector4Array = _buckets.get(key + Vector2i(dx, dz), PackedVector4Array())
			for sample in bucket:
				var gap := p.distance_to(Vector2(sample.x, sample.z)) - sample.w
				if gap < nearest_gap:
					nearest_gap = gap
					grade = sample.y
				if gap < pad:
					ceiling = minf(ceiling, sample.y - 0.47)
	return Vector3(nearest_gap, grade, ceiling)


func _yard(label: StringName, station: float, offset: float, half: Vector2, kind: int) -> void:
	var forward := _track.forward_at(station) * -signf(offset)
	var basis := Basis(forward, Vector3.UP, forward.cross(Vector3.UP))
	for extra: float in [0, 14, 30, 52]:
		var center := _track.road_at(station, offset + extra * signf(offset), -0.65)
		var transform := Transform3D(basis, center)
		var inverse := transform.affine_inverse()
		var clear := true
		for sample in _road_samples:
			var local := inverse * Vector3(sample.x, sample.y, sample.z)
			var gap := (Vector2(absf(local.x), absf(local.z)) - half).max(Vector2.ZERO).length()
			if gap < sample.w + ROAD_SAMPLE * 0.5 + 3.2:
				clear = false
				break
		if clear:
			_yards.append({"name": label, "transform": transform, "inverse": inverse, "half": half, "kind": kind})
			return
	push_warning("Quarry scenery could not place %s outside the shoulders." % label)


func _terrain() -> void:
	_spacing = 7.0 if _quality > 0 else 12.0
	_columns = roundi(GRID_SIZE.x / _spacing) + 1
	_rows = roundi(GRID_SIZE.y / _spacing) + 1
	_heights.resize(_columns * _rows)
	for z in _rows:
		for x in _columns:
			var p := GRID_ORIGIN + Vector2(x, z) * _spacing
			_heights[z * _columns + x] = _earth_height(p)
	var chunk := 32 if _quality > 0 else 24
	for z in range(0, _rows - 1, chunk):
		for x in range(0, _columns - 1, chunk):
			_ground_chunk(x, z, mini(x + chunk, _columns - 1), mini(z + chunk, _rows - 1))
	var plain := PlaneMesh.new()
	plain.size = Vector2(4700, 4700)
	_add_mesh(&"BasinFloor", plain, _earth, Vector3(290, -2.02, 350))


func _earth_height(p: Vector2) -> float:
	var profile := _road_profile(p, _spacing * CELL_DIAGONAL + ROAD_SAMPLE * 0.5 + 0.7)
	var relief := (sin(p.x * 0.033 + p.y * 0.013) + sin(p.y * 0.069 - p.x * 0.029)) * 0.55
	var base := lerpf(0.50 + relief, profile.y - 0.62, 1.0 - smoothstep(19.0, 68.0, profile.x))
	var rock := 0.0
	for bench in BENCHES:
		var q: Vector2 = p - bench[0]
		if absf(q.x) > 360.0 or absf(q.y) > 360.0:
			continue
		var ellipsoid: Vector2 = q.rotated(bench[2]) / bench[1]
		var cut := ellipsoid.length()
		var angle := ellipsoid.angle()
		cut += 0.052 * sin(angle * 5.0 + float(bench[0].x)) + 0.027 * sin(angle * 11.0)
		var lifts := clampf((1.0 - cut) * 5.7 + relief * 0.075, 0.0, 5.7)
		var rock_face := floorf(lifts) + smoothstep(0.10, 0.49, fposmod(lifts, 1.0))
		rock = maxf(rock, lerpf(lifts, rock_face, 0.84) * float(bench[3]) / 5.7)
	for pile in SPOIL:
		var q: Vector2 = (p - pile[0]) / pile[1]
		if absf(q.x) > 1.1 or absf(q.y) > 1.1:
			continue
		var edge := q.length() + 0.053 * sin(q.angle() * 5.0)
		rock = maxf(rock, pow(maxf(0.0, 1.0 - edge), 0.72) * float(pile[2]))
	var y := base + rock * smoothstep(16.0, 64.0, profile.x)
	for yard in _yards:
		var inverse: Transform3D = yard.inverse
		var local := inverse * Vector3(p.x, 0.0, p.y)
		var half: Vector2 = yard.half
		var outside := (Vector2(absf(local.x), absf(local.z)) - half - Vector2.ONE * _spacing).max(Vector2.ZERO)
		var transform: Transform3D = yard.transform
		y = lerpf(transform.origin.y - 0.045, y, smoothstep(0.0, 21.0, outside.length()))
	var from_origin := p - GRID_ORIGIN
	var from_end := GRID_SIZE - from_origin
	var border := minf(minf(from_origin.x, from_origin.y), minf(from_end.x, from_end.y))
	return minf(profile.z, lerpf(-2.0, y, smoothstep(0.0, 112.0, border)))


func _ground_chunk(x0: int, z0: int, x1: int, z1: int) -> void:
	var width := x1 - x0 + 1
	var depth := z1 - z0 + 1
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	vertices.resize(width * depth)
	normals.resize(width * depth)
	for z in depth:
		for x in width:
			var gx := x0 + x
			var gz := z0 + z
			var p := GRID_ORIGIN + Vector2(gx, gz) * _spacing
			var i := z * width + x
			vertices[i] = Vector3(p.x, _height(gx, gz), p.y)
			normals[i] = Vector3(_height(gx - 1, gz) - _height(gx + 1, gz),
				2.0 * _spacing, _height(gx, gz - 1) - _height(gx, gz + 1)).normalized()
	var indices := PackedInt32Array()
	indices.resize((width - 1) * (depth - 1) * 6)
	var cursor := 0
	for z in depth - 1:
		for x in width - 1:
			var a := z * width + x
			indices[cursor] = a
			indices[cursor + 1] = a + 1
			indices[cursor + 2] = a + width
			indices[cursor + 3] = a + width
			indices[cursor + 4] = a + 1
			indices[cursor + 5] = a + width + 1
			cursor += 6
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	_add_mesh(&"MiningBenches", mesh, _earth)


func _height(x: int, z: int) -> float:
	return _heights[clampi(z, 0, _rows - 1) * _columns + clampi(x, 0, _columns - 1)]


func _ground_at(p: Vector2) -> float:
	var at := (p - GRID_ORIGIN) / _spacing
	var x := floori(at.x)
	var z := floori(at.y)
	var u := at.x - x
	var v := at.y - z
	if u + v <= 1.0:
		return _height(x, z) * (1.0 - u - v) + _height(x + 1, z) * u + _height(x, z + 1) * v
	return _height(x + 1, z + 1) * (u + v - 1.0) + _height(x + 1, z) * (1.0 - v) + _height(x, z + 1) * (1.0 - u)


func _horizon() -> void:
	var count := 114 if _quality > 0 else 76
	for band in 2:
		var surface := SurfaceTool.new()
		surface.begin(Mesh.PRIMITIVE_TRIANGLES)
		var foot := PackedVector3Array()
		var crest := PackedVector3Array()
		for i in count + 1:
			var a := TAU * float(i) / count
			var radius := 895.0 + float(band) * 390.0 + sin(a * 3.0 + band) * 74.0
			var y := 55.0 + band * 69.0
			y += (28.0 + band * 14.0) * sin(a * 4.0 + 0.65 + band)
			y += 13.0 * sin(a * 9.0 - 0.5) + 4.2 * cos(a * 25.0)
			var direction := Vector2(cos(a), sin(a))
			var p := Vector2(270, 243) + direction * radius
			crest.append(Vector3(p.x, y, p.y))
			p -= direction * 165.0
			foot.append(Vector3(p.x, -2.05, p.y))
		for i in count:
			surface.set_normal(Vector3.UP)
			for vertex in [foot[i], crest[i], foot[i + 1], foot[i + 1], crest[i], crest[i + 1]]:
				surface.add_vertex(vertex)
		var material := DuskLighting.material(Color("#656a71") if band == 0 else Color("#7e8490"), 0.0, 1.0, true)
		material.cull_mode = BaseMaterial3D.CULL_DISABLED
		_add_mesh(&"DistantRidge", surface.commit(), material)


func _hook_chevrons() -> void:
	var frame := DuskLighting.material(Color("#775945"))
	var panel := DuskLighting.material(Color("#242a32"), 0.0, 0.87, true)
	var reflector := DuskLighting.material(Color("#f0d99f"), 0.0, 0.87, true)
	for number: int in [5, 6]:
		var bend := _track.curve_at(number)
		var turn := signf(bend.angle)
		var station: float = bend.apex
		if number == 6:
			# The apex itself is next to the inbound arm. Set the left guide a few meters farther along.
			station = lerpf(station, float(bend.end), 0.30)
		var shoulder := absf(_track.edge_offset(station, -turn, true))
		for setback: float in [7.5, 10.5, 14.0, 18.0]:
			var p := _track.road_at(station, -turn * (shoulder + setback))
			var xz := Vector2(p.x, p.z)
			if _road_profile(xz, 0.0).x < 6.0:
				continue
			var approach := _track.position_at(float(bend.start) - 13.0)
			var direction := p - approach
			direction.y = 0.0
			p.y = _ground_at(xz)
			var guide := Node3D.new()
			guide.name = "HookRight" if turn > 0.0 else "HookLeft"
			guide.transform = Transform3D(Basis.looking_at(direction, Vector3.UP), p)
			_landscape.add_child(guide)
			for x: float in [-1.92, 1.92]:
				DuskLighting.box(guide, Vector3(0.16, 2.64, 0.16), Vector3(x, 1.31, 0), frame)
			DuskLighting.box(guide, Vector3(5.75, 1.49, 0.15), Vector3(0, 2.35, 0), frame)
			DuskLighting.box(guide, Vector3(5.58, 1.34, 0.07), Vector3(0, 2.35, 0.083), panel)
			var chevrons := SurfaceTool.new()
			chevrons.begin(Mesh.PRIMITIVE_TRIANGLES)
			for x: float in [-1.77, 0.0, 1.77]:
				_fold_arrow(chevrons, x, turn)
			var arrows := MeshInstance3D.new()
			arrows.mesh = chevrons.commit()
			reflector.cull_mode = BaseMaterial3D.CULL_DISABLED
			arrows.material_override = reflector
			arrows.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			guide.add_child(arrows)
			break


static func _fold_arrow(surface: SurfaceTool, x: float, turn: float) -> void:
	var tail_high := Vector3(x - turn * 0.54, 2.85, 0.13)
	var tip := Vector3(x + turn * 0.54, 2.35, 0.13)
	var tail_low := Vector3(x - turn * 0.54, 1.85, 0.13)
	var shift := Vector3(turn * 0.51, 0, 0)
	_facet(surface, tail_high, tip, tail_high + shift)
	_facet(surface, tip, tail_high + shift, tip + shift)
	_facet(surface, tail_low, tip, tail_low + shift)
	_facet(surface, tip, tail_low + shift, tip + shift)


func _scatter() -> void:
	var random := RandomNumberGenerator.new()
	random.seed = 56174
	var rock := _slate_chip()
	var transforms: Array[Array] = [[], []]
	var step := 47.0 if _quality > 0 else 93.0
	var s := 13.0
	while s < _track.length:
		for side: float in [-1, 1]:
			var scaffold := absf(_track.edge_offset(s, side, true))
			for _piece in 3 if _quality > 0 else 1:
				var p := _track.road_at(s + random.randf_range(-10.0, 10.0),
					side * (scaffold + random.randf_range(6.0, 30.0)))
				var radius := random.randf_range(0.40, 2.25)
				var xz := Vector2(p.x, p.z)
				if _road_profile(xz, 0.0).x < radius + ROAD_SAMPLE * 0.5 + 1.2 or _inside_yard(p, radius):
					continue
				p.y = _ground_at(xz) - radius * 0.12
				var basis := Basis(Vector3.UP, random.randf_range(-PI, PI)).rotated(
					Vector3.RIGHT, random.randf_range(-0.20, 0.20))
				var scale := Vector3(radius * 2.0, radius * random.randf_range(0.42, 0.96), radius * 1.38)
				var transform := Transform3D(Basis(basis.x * scale.x, basis.y * scale.y, basis.z * scale.z), p)
				transforms[random.randi_range(0, 1)].append(transform)
		s += step
	for i in transforms.size():
		var multi := MultiMesh.new()
		multi.transform_format = MultiMesh.TRANSFORM_3D
		multi.mesh = rock
		multi.instance_count = transforms[i].size()
		for j in multi.instance_count:
			multi.set_instance_transform(j, transforms[i][j])
		var node := MultiMeshInstance3D.new()
		node.name = "Scree"
		node.multimesh = multi
		node.material_override = DuskLighting.material(Color("#302e33") if i == 0 else Color("#593a34"))
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_landscape.add_child(node)


func _inside_yard(p: Vector3, margin: float) -> bool:
	for yard in _yards:
		var local: Vector3 = yard.inverse * p
		var half: Vector2 = yard.half
		if absf(local.x) < half.x + margin and absf(local.z) < half.y + margin:
			return true
	return false


static func _slate_chip() -> ArrayMesh:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var foot := PackedVector3Array([
		Vector3(-0.51, 0.0, -0.03), Vector3(-0.16, 0.0, -0.50), Vector3(0.30, 0.0, -0.38),
		Vector3(0.49, 0.0, 0.14), Vector3(0.11, 0.0, 0.45), Vector3(-0.36, 0.0, 0.31),
	])
	var rim := PackedVector3Array([
		Vector3(-0.36, 0.35, -0.02), Vector3(-0.10, 0.55, -0.30), Vector3(0.22, 0.42, -0.29),
		Vector3(0.34, 0.26, 0.14), Vector3(0.08, 0.64, 0.38), Vector3(-0.22, 0.43, 0.27),
	])
	for i in foot.size():
		var j := (i + 1) % foot.size()
		_facet(surface, foot[i], foot[j], rim[i])
		_facet(surface, rim[i], foot[j], rim[j])
		_facet(surface, rim[i], rim[j], Vector3(-0.06, 0.71, 0.05))
	return surface.commit()


static func _facet(surface: SurfaceTool, a: Vector3, b: Vector3, c: Vector3) -> void:
	surface.set_normal((c - a).cross(b - a).normalized())
	surface.add_vertex(a)
	surface.add_vertex(b)
	surface.add_vertex(c)


func _add_mesh(label: StringName, mesh: Mesh, material: Material, p := Vector3.ZERO) -> void:
	var node := MeshInstance3D.new()
	node.name = label
	node.mesh = mesh
	node.material_override = material
	node.position = p
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_landscape.add_child(node)
