extends RefCounted
## Fixed-seed colonies with separate visibility bounds per hillside.

const Kit := preload("res://world/tracks/solana_strait/strait_mesh.gd")
const FOLIAGE := preload("res://world/drylands/scrub.png")
enum { TREE, SAGE, THORN, GRASS, STONE }

var _rng := RandomNumberGenerator.new()
var _plants := {}
var _stones := {}
var _ground: Callable
var _gap: Callable


const HEIGHTS := [1.0, 0.61, 0.54, 0.91, 0.82]


func build(track: FourLaneTrack, parent: Node3D, ground: Callable, gap: Callable,
		material: Material, quality: int, meadow: bool) -> void:
	_ground = ground
	_gap = gap
	_rng.seed = 714209 if meadow else 500109
	var step := 5 if quality > 0 else 10
	for s in range(0, int(track.length), step):
		for side: float in [-1.0, 1.0]:
			var bank := track.edge_offset(s, side, true)
			var cover := _rng.randf()
			var near := track.road_at(s, bank + side * _rng.randf_range(2.4, 10.0))
			var p := Vector2(near.x, near.z)
			if cover < (0.84 if meadow else 0.46):
				_colony(p, GRASS, 1.46 if meadow else 0.94, 7)
			if cover < 0.34:
				_colony(p, SAGE if meadow else THORN, _rng.randf_range(1.1, 2.5), 4)
			if (not meadow and cover > 0.24) or cover > 0.76:
				_colony(p, STONE, _rng.randf_range(0.4, 2.2 if meadow else 3.0), 4)
			if _rng.randf() < 0.42:
				var far := track.road_at(s, bank + side * _rng.randf_range(12.0, 82.0))
				var site := Vector2(far.x, far.z)
				if meadow and _rng.randf() < 0.71:
					_colony(site, TREE, _rng.randf_range(5.0, 11.0), 6)
				else:
					_colony(site, STONE, _rng.randf_range(2.0, 6.5 if meadow else 10.0), 6)
					_colony(site, SAGE, 2.8, 7)

	var leaves := ShaderMaterial.new()
	leaves.shader = preload("res://world/drylands/scrub.gdshader")
	leaves.set_shader_parameter(&"atlas", Kit.tiled_texture(FOLIAGE))
	_flush(parent, _plants, _cards(), leaves, "Scrub", 410.0 if quality > 0 else 235.0)
	_flush(parent, _stones, _rock(), material, "Outcrop", 565.0 if quality > 0 else 335.0)


func _colony(at: Vector2, kind: int, size: float, count: int) -> void:
	if _gap.call(at) < 2.0:
		return
	for i in count:
		var width := size * (1.0 if i == 0 else _rng.randf_range(0.28, 0.89))
		var p := at + Vector2.from_angle(_rng.randf() * TAU) * size * sqrt(float(i)) * 0.86
		if p.distance_to(at) + width > 1.6 and _gap.call(p) < width * 0.74 + 1.8:
			continue
		var y: float = _ground.call(p)
		var h: float = width * HEIGHTS[kind] * _rng.randf_range(0.72, 1.3)
		if kind != STONE:
			var rise := absf(float(_ground.call(p + Vector2.RIGHT)) - y)
			rise += absf(float(_ground.call(p + Vector2.DOWN)) - y)
			if rise > 0.89:
				continue
		var rotation := Basis(Vector3.UP, _rng.randf() * TAU)
		var root := Vector3(p.x, y - h * (0.22 if kind == STONE else 0.09), p.y)
		var pose := Transform3D(rotation.scaled_local(Vector3(width, h, width)), root)
		var cell := Vector2i((p / 154.0).floor())
		var groups := _stones if kind == STONE else _plants
		if not groups.has(cell):
			groups[cell] = []
		var atlas_cell := Vector2(kind % 2, kind >> 1)
		groups[cell].append([pose, Color(atlas_cell.x, atlas_cell.y, _rng.randf_range(0.69, 1.08))])


static func _flush(parent: Node3D, groups: Dictionary, mesh: Mesh, surface: Material,
		label: String, distance: float) -> void:
	for batch: Array in groups.values():
		var multi := MultiMesh.new()
		multi.transform_format = MultiMesh.TRANSFORM_3D
		multi.mesh = mesh
		multi.use_custom_data = true
		multi.instance_count = batch.size()
		for i in batch.size():
			multi.set_instance_transform(i, batch[i][0])
			multi.set_instance_custom_data(i, batch[i][1])
		var node := MultiMeshInstance3D.new()
		node.name = label
		node.multimesh = multi
		node.material_override = surface
		node.visibility_range_end = distance
		node.visibility_range_end_margin = 28.0
		parent.add_child(node)


static func _cards() -> ArrayMesh:
	var batch := SurfaceTool.new()
	batch.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 3:
		var along := Vector3.RIGHT.rotated(Vector3.UP, i * PI / 3.0)
		for uv: Vector2 in [Vector2.ZERO, Vector2.RIGHT, Vector2.ONE,
				Vector2.ZERO, Vector2.ONE, Vector2.DOWN]:
			batch.set_uv(uv)
			batch.set_normal(Vector3.UP)
			batch.add_vertex(along * (uv.x - 0.5) + Vector3.UP * (1.0 - uv.y))
	return batch.commit()


static func _rock() -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = 2109
	var batch := SurfaceTool.new()
	batch.begin(Mesh.PRIMITIVE_TRIANGLES)
	var previous := PackedVector3Array()
	for section: Vector2 in [Vector2(0, 0.6), Vector2(0.52, 0.46), Vector2(0.76, 0.32), Vector2(0.87, 0.23)]:
		var ring := PackedVector3Array()
		for j in 8:
			var v := Vector3.RIGHT.rotated(Vector3.DOWN, float(j) * TAU / 8.0)
			v *= section.y * rng.randf_range(0.80, 1.13)
			v.x += section.x * 0.14
			v.y = section.x + v.z * 0.24 + rng.randf_range(-0.065, 0.065)
			ring.append(v)
		if not previous.is_empty():
			for j in 8:
				var k := (j + 1) % 8
				_face(batch, previous[j], previous[k], ring[j])
				_face(batch, ring[j], previous[k], ring[k])
		previous = ring
	for j in 8:
		_face(batch, previous[j], previous[(j + 1) % 8], Vector3(0.08, 0.9, 0))
	return batch.commit()


static func _face(batch: SurfaceTool, a: Vector3, b: Vector3, c: Vector3) -> void:
	batch.set_normal((c - a).cross(b - a).normalized())
	batch.add_vertex(a)
	batch.add_vertex(b)
	batch.add_vertex(c)
