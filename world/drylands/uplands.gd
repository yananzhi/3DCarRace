extends RefCounted
## Shared terrain mesh for the two elevated courses. Sample the actual triangles
## for the feet of plants, rocks and structures, including at low detail.

const Geology := preload("res://world/drylands/geology.gd")
const Kit := preload("res://world/tracks/solana_strait/strait_mesh.gd")

var _track: FourLaneTrack
var _landscape: Node3D
var _road_cells: Dictionary = {}
var _field := FastNoiseLite.new()
var _heights := PackedFloat32Array()
var _origin: Vector2
var _step: float
var _stride: int


func _natural_height(_at: Vector2) -> float:
	return 0.0


func _ground_at(at: Vector2) -> float:
	var grid := (at - _origin) / _step
	var x := clampi(floori(grid.x), 0, _stride - 2)
	var z := clampi(floori(grid.y), 0, _heights.size() / _stride - 2)
	var u := clampf(grid.x - x, 0.0, 1.0)
	var v := clampf(grid.y - z, 0.0, 1.0)
	var i := z * _stride + x
	if u + v < 1.0:
		return _heights[i] * (1.0 - u - v) + _heights[i + 1] * u + _heights[i + _stride] * v
	return _heights[i + 1 + _stride] * (u + v - 1.0) + _heights[i + 1] * (1.0 - v) + _heights[i + _stride] * (1.0 - u)


func _index_road() -> void:
	for meter in range(0, ceili(_track.length), 4):
		var s := float(meter)
		var at := _track.position_at(s)
		var right := _track.forward_at(s).cross(Vector3.UP)
		var key := _cell(Vector2(at.x, at.z))
		var batch: Array = _road_cells.get(key, [])
		batch.append([at, Vector2(right.x, right.z),
			-_track.edge_offset(s, -1.0, true), _track.edge_offset(s, 1.0, true)])
		_road_cells[key] = batch


func _road_clearance(at: Vector2) -> Vector2:
	var key := _cell(at)
	var result := Vector2(80.0, 0.0)
	for z in range(-1, 2):
		for x in range(-1, 2):
			var bucket: Array = _road_cells.get(key + Vector2i(x, z), [])
			for sample: Array in bucket:
				var point: Vector3 = sample[0]
				var delta := at - Vector2(point.x, point.z)
				var right: Vector2 = sample[1]
				var width: float = sample[2] if delta.dot(right) < 0.0 else sample[3]
				var separation := delta.length() - width
				if separation < result.x:
					result = Vector2(separation, point.y)
	return result


func _gap(at: Vector2) -> float:
	return _road_clearance(at).x


func _height(at: Vector2) -> float:
	var ground := _natural_height(at)
	var road := _road_clearance(at)
	return lerpf(road.y - 0.66, ground, smoothstep(_step * 1.45 + 1.4, 54.0, road.x))


static func _cell(at: Vector2) -> Vector2i:
	return Vector2i(floori(at.x / 67.0), floori(at.y / 67.0))


func _ground(material: Material, origin: Vector2, columns: int, rows: int, step: float) -> void:
	_origin = origin
	_step = step
	_field.frequency = 0.024
	_field.fractal_octaves = 4
	_stride = columns + 1
	var heights := _heights
	var stride := columns + 1
	heights.resize(stride * (rows + 1))
	for z in rows + 1:
		for x in stride:
			heights[z * stride + x] = _height(origin + Vector2(x, z) * step)

	for start_z in range(0, rows, 36):
		for start_x in range(0, columns, 36):
			var end_x := mini(start_x + 36, columns)
			var end_z := mini(start_z + 36, rows)
			var tile_width := end_x - start_x + 1
			var vertices := PackedVector3Array()
			var normals := PackedVector3Array()
			var indices := PackedInt32Array()
			for z in range(start_z, end_z + 1):
				for x in range(start_x, end_x + 1):
					var p := origin + Vector2(x, z) * step
					var h := heights[z * stride + x]
					var dx := heights[z * stride + mini(x + 1, columns)] - heights[z * stride + maxi(x - 1, 0)]
					var dz := heights[mini(z + 1, rows) * stride + x] - heights[maxi(z - 1, 0) * stride + x]
					vertices.append(Vector3(p.x, h, p.y))
					normals.append(Vector3(-dx, step * 2.0, -dz).normalized())
					if x < end_x and z < end_z:
						var i := tile_width * (z - start_z) + x - start_x
						indices.append_array(PackedInt32Array([i, i + 1, i + tile_width, i + tile_width, i + 1, i + tile_width + 1]))
			var arrays := []
			arrays.resize(Mesh.ARRAY_MAX)
			arrays[Mesh.ARRAY_VERTEX] = vertices
			arrays[Mesh.ARRAY_NORMAL] = normals
			arrays[Mesh.ARRAY_INDEX] = indices
			var mesh := ArrayMesh.new()
			mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
			_mesh(mesh, material, true, "Terrain")


func _mesh(mesh: Mesh, material: Material, shadow: bool, label: String) -> void:
	var instance := MeshInstance3D.new()
	instance.name = label
	instance.mesh = mesh
	instance.material_override = material
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_landscape.add_child(instance)


static func _triangle(batch: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, color: Color) -> void:
	var normal := (c - a).cross(b - a).normalized()
	for point: Vector3 in [a, b, c]:
		batch.set_normal(normal)
		batch.set_color(color)
		batch.add_vertex(point)


static func _quad(batch: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, color: Color) -> void:
	_triangle(batch, a, b, c, color)
	_triangle(batch, c, b, d, color)


static func _surface() -> SurfaceTool:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	return surface
