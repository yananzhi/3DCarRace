extends RefCounted
## Three reusable feather-palm meshes; individual leaflet gaps stay visible against the sky.

var _variants: Array[ArrayMesh] = []
var _groves := {}
var _rng := RandomNumberGenerator.new()


func _init() -> void:
	_rng.seed = 20914
	for i in 3:
		_variants.append(_tree())


func plant(at: Vector3, height: float, angle: float) -> void:
	var variant := _rng.randi_range(0, _variants.size() - 1)
	var cell := Vector3i(floori(at.x / 160), floori(at.z / 160), variant)
	if not _groves.has(cell):
		_groves[cell] = []
	var basis := Basis(Vector3.UP, angle).scaled(Vector3.ONE * height)
	_groves[cell].append(Transform3D(basis, at))


func flush(parent: Node3D) -> void:
	for cell: Vector3i in _groves:
		var transforms: Array = _groves[cell]
		var multi := MultiMesh.new()
		multi.transform_format = MultiMesh.TRANSFORM_3D
		multi.mesh = _variants[cell.z]
		multi.instance_count = transforms.size()
		for i in transforms.size():
			multi.set_instance_transform(i, transforms[i])
		var grove := MultiMeshInstance3D.new()
		grove.multimesh = multi
		parent.add_child(grove)


func _tree() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var material := StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	material.roughness = 0.94
	st.set_material(material)
	var lean := _rng.randf_range(0.11, 0.22)
	for j in 12:
		var a := float(j) / 12
		var b := float(j + 1) / 12
		var bark := Color("#97836c").darkened(0.13 * (j % 3))
		for i in 8:
			var lo := Vector3(cos(i * TAU / 8), 0, sin(i * TAU / 8))
			var hi := lo.rotated(Vector3.UP, -TAU / 8)
			var r0 := lerpf(0.031, 0.013, sqrt(a))
			var r1 := lerpf(0.031, 0.013, sqrt(b))
			var p := Vector3(lean * a * a, a, 0)
			var q := Vector3(lean * b * b, b, 0)
			_tri(st, p + lo * r0, p + hi * r0, q + hi * r1, bark, lo)
			_tri(st, p + lo * r0, q + hi * r1, q + lo * r1, bark, lo)
	var crown := Vector3(lean, 1, 0)
	for i in 13:
		var angle := i * 2.40 + _rng.randf_range(-0.16, 0.16)
		var axis := Vector3(cos(angle), 0, sin(angle))
		var side := axis.cross(Vector3.UP)
		var length := _rng.randf_range(0.35, 0.52)
		var arch := _rng.randf_range(0.08, 0.20)
		var droop := _rng.randf_range(-0.20, 0.10)
		var tint := Color("#487e42").lerp(Color("#a4bc53"), _rng.randf_range(0.0, 0.80))
		for j in 10:
			var t := float(j) / 10
			var u := float(j + 1) / 10
			var p := crown + axis * length * t + Vector3.UP * (arch * sin(t * PI) + droop * t)
			var q := crown + axis * length * u + Vector3.UP * (arch * sin(u * PI) + droop * u)
			_tri(st, p - side * 0.008, p + side * 0.008, q + side * 0.005, tint, Vector3.UP)
			_tri(st, p - side * 0.008, q + side * 0.005, q - side * 0.005, tint, Vector3.UP)
			var spread := 0.014 + 0.095 * sin(sqrt(t) * PI)
			for sign_x: float in [-1, 1]:
				var tip := q + side * spread * sign_x + axis * 0.03 - Vector3.UP * spread * 0.58
				_tri(st, p, q, tip, tint.lightened(0.055) if sign_x > 0 else tint, Vector3.UP)
	st.index()
	return st.commit()


func _tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, tint: Color, outward: Vector3) -> void:
	var n := (c - a).cross(b - a).normalized()
	st.set_color(tint)
	st.set_normal(n if n.dot(outward) >= 0 else -n)
	st.add_vertex(a)
	st.add_vertex(b if n.dot(outward) >= 0 else c)
	st.add_vertex(c if n.dot(outward) >= 0 else b)
