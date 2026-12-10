extends RefCounted
## Wind-shaped broadleaf trees. Separate forks and crowns keep gaps in the skyline.

var _rng := RandomNumberGenerator.new()
var _mesh: ArrayMesh
var _cells := {}


func _init() -> void:
	_rng.seed = 17233
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.roughness = 0.97
	mat.metallic_specular = 0.05
	st.set_material(mat)
	_branch(st, Vector3.ZERO, Vector3(0.08, 0.62, -0.03), 0.062, 0.030)
	for j in 7:
		var a := j * 2.40
		var limb := Vector3(cos(a), 0, sin(a)) * (0.28 + 0.10 * sin(j * 1.8))
		var apex := limb + Vector3(0.15, 0.67 + 0.16 * sin(j), -0.03)
		_branch(st, Vector3(0.06, 0.31 + j * 0.025, 0), apex, 0.03, 0.011)
		_crown(st, apex, 0.29 + 0.065 * cos(j * 1.3), a)
	_crown(st, Vector3(0.12, 0.95, 0.02), 0.30, 0.5)
	st.index()
	_mesh = st.commit()


func _branch(st: SurfaceTool, a: Vector3, b: Vector3, r: float, taper: float) -> void:
	for i in 5:
		var x := Vector3(cos(i * TAU / 5), 0, sin(i * TAU / 5))
		var y := x.rotated(Vector3.UP, -TAU / 5)
		_tri(st, a + x*r, a + y*r, b + y*taper, Color("#796b52"), x)
		_tri(st, a + x*r, b + y*taper, b + x*taper, Color("#796b52"), x)


func _crown(st: SurfaceTool, at: Vector3, size: float, angle: float) -> void:
	var rim := PackedVector3Array()
	var high := PackedVector3Array()
	for i in 12:
		var a := angle + i * TAU / 12
		var radius := size * _rng.randf_range(0.78, 1.23)
		var xz := Vector3(cos(a) * radius, 0, sin(a) * radius * 0.83)
		rim.append(at + xz + Vector3.UP * size * _rng.randf_range(-0.24, 0.17))
		high.append(at + xz * 0.67 + Vector3.UP * size * _rng.randf_range(0.33, 0.63))
	var tip := at + Vector3.UP * size * 0.76
	var under := at - Vector3.UP * size * 0.45
	for i in rim.size():
		var j := (i + 1) % rim.size()
		var hue := Color("#426b43").lerp(Color("#7e964f"), _rng.randf())
		_tri(st, under, rim[i], rim[j], Color("#365a41"), Vector3.DOWN)
		_tri(st, rim[i], high[i], high[j], hue, rim[i]-at)
		_tri(st, rim[i], high[j], rim[j], hue, rim[i]-at)
		_tri(st, high[i], tip, high[j], hue.lightened(0.035), Vector3.UP)


func _tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, ink: Color, outward: Vector3) -> void:
	var n := (c-a).cross(b-a).normalized()
	var front := n.dot(outward) > 0
	st.set_normal(n if front else -n)
	st.set_color(ink)
	st.add_vertex(a)
	st.add_vertex(b if front else c)
	st.add_vertex(c if front else b)


func plant(at: Vector3, height: float, bearing: float) -> void:
	var cell := Vector2i(floori(at.x / 165), floori(at.z / 165))
	if not _cells.has(cell):
		_cells[cell] = []
	var dims := Vector3(1.05, 0.88 + _rng.randf() * 0.19, 1) * height
	_cells[cell].append(Transform3D(Basis(Vector3.UP, bearing).scaled_local(dims), at))


func flush(parent: Node3D) -> void:
	for cell: Vector2i in _cells:
		var list: Array = _cells[cell]
		var multi := MultiMesh.new()
		multi.transform_format = MultiMesh.TRANSFORM_3D
		multi.mesh = _mesh
		multi.instance_count = list.size()
		for i in list.size():
			multi.set_instance_transform(i, list[i])
		var trees := MultiMeshInstance3D.new()
		trees.multimesh = multi
		parent.add_child(trees)
