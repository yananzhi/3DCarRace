extends RefCounted
## ISO 22G1. Origin at the centre of the floor, double doors facing +Z.
const SIZE := Vector3(2.438, 2.591, 6.058)
const PIN := Vector2(1.13, 2.9265)
const X := Vector3.RIGHT
const Y := Vector3.UP
const Z := Vector3.BACK
const STEEL := 0.72
const RUBBER := 0.13
const PLAIN := Rect2(-1, 0, 0, 0)

var _surface := SurfaceTool.new()


func build(proxy: ArrayMesh = null) -> ArrayMesh:
	_surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	if not proxy:
		_face(Vector3(-1.203, 0, -3.014), X * 2.406, Z * 6.028, 0.48)
		_face(Vector3(-1.203, SIZE.y, 3.014), X * 2.406, -Z * 6.028, 0.94)
		# The deck and remote yards need silhouettes and legible lettering, not
		# thousands of tiny castings. Bake their seam detail in the material.
		for face: float in [-1, 1]:
			_face(Vector3(face * 1.203, 0, face * 3.014), -Z * face * 6.028,
				Y * SIZE.y, 1.0, -2.0, Rect2(0.003, 0, 0.59, 1))
		_face(Vector3(-1.203, 0, 3.014), X * 2.406, Y * SIZE.y, 1.0, -2.0,
			Rect2(0.601, 0, 0.226, 1))
		_face(Vector3(1.203, 0, -3.014), -X * 2.406, Y * SIZE.y, 0.85)
		return _surface.commit()
	# The floor is visible on the suspended box. The roof sits below the castings.
	_face(Vector3(-1.16, 0.04, -2.95), X * 2.32, Z * 5.9, 0.48)
	_face(Vector3(-1.16, 2.55, 2.95), X * 2.32, -Z * 5.9, 0.94)
	for side: float in [-1, 1]:
		_flutes(X * side, -Z * side, 1.205, 5.80, 20, true)
		for end: float in [-1, 1]:
			var corner := Vector3(side * PIN.x, 0, end * PIN.y)
			_beam(corner + Y * 1.29, Vector3(0.146, 2.42, 0.176), 0.85)
			for level: float in [0.059, SIZE.y - 0.059]:
				var block := corner + Y * level
				_beam(block, Vector3(0.178, 0.118, 0.205), 0.69)
				_face(block + Z * end * 0.104 - X * end * 0.033 - Y * 0.03,
					X * end * 0.066, Y * 0.06, 1.0, RUBBER)
				_face(block + X * side * 0.091 + Z * side * 0.042 - Y * 0.025,
					-Z * side * 0.084, Y * 0.05, 1.0, RUBBER)
		for level: float in [0.085, SIZE.y - 0.069]:
			_beam(Vector3(side * 1.166, level, 0), Vector3(0.094, 0.13, 5.88), 0.86)
			_beam(Vector3(0, level, side * 2.948), Vector3(2.25, 0.13, 0.14), 0.80)
		for pocket: float in [-1.025, 1.025]:
			_face(Vector3(side * 1.216, 0.04, pocket + side * 0.18),
				-Z * side * 0.36, Y * 0.09, 1.0, RUBBER)
		_door(side)
	_flutes(-Z, -X, 2.968, 2.16, 8, false)
	_surface.index()
	# Keep both index lists in one surface so each viewport (including the
	# mirrors) chooses its own detail without drawing overlapping shells.
	var arrays := _surface.commit_to_arrays()
	var distant := proxy.surface_get_arrays(0)
	var offset: int = arrays[Mesh.ARRAY_VERTEX].size()
	var indices := PackedInt32Array()
	for i in distant[Mesh.ARRAY_VERTEX].size():
		indices.append(offset + i)
	for attr in [Mesh.ARRAY_VERTEX, Mesh.ARRAY_NORMAL, Mesh.ARRAY_COLOR, Mesh.ARRAY_TEX_UV, Mesh.ARRAY_TEX_UV2]:
		arrays[attr] = arrays[attr] + distant[attr]
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {0.09: indices})
	return mesh


func _flutes(normal: Vector3, right: Vector3, depth: float, width: float, count: int, marked: bool) -> void:
	# Bent sheet, with continuous printing measured in the plane of the wall.
	var profile := [Vector2(0, 0), Vector2(0.35, 0), Vector2(0.49, 0.047),
		Vector2(0.86, 0.047), Vector2(1.0, 0)]
	for rib in count:
		for j in range(profile.size() - 1):
			var a: Vector2 = profile[j]
			var b: Vector2 = profile[j + 1]
			var u := (rib + a.x) / count
			var du := (b.x - a.x) / count
			var p := normal * (depth - a.y) + right * ((u - 0.5) * width) + Y * 0.135
			var uv := Rect2(0.59 * u + 0.003, 0, du * 0.59, 1) if marked else PLAIN
			_face(p, right * (du * width) + normal * (a.y - b.y), Y * 2.35,
				1.0 - 3.4 * (a.y + b.y), -1, uv)


func _door(side: float) -> void:
	var left := -1.06 if side < 0 else 0.02
	_face(Vector3(left - 0.02, 0.135, 2.886), X * 1.08, Y * 2.35, 1.0, RUBBER)
	var u := 0.601 if side < 0 else 0.714
	_face(Vector3(left, 0.167, 2.9), X * 1.04, Y * 2.28, 0.96, -1, Rect2(u, 0, 0.113, 1))
	for y: float in [0.19, 0.76, 1.33, 1.90, 2.42]:
		_beam(Vector3(side * 0.54, y, 2.909), Vector3(1.04, 0.043, 0.04), 0.84)
	for y: float in [0.36, 0.94, 1.62, 2.28]:
		_beam(Vector3(side * 0.998, y, 2.955), Vector3(0.23, 0.077, 0.11), 0.76)
		_beam(Vector3(side * 1.077, y, 3.004), Vector3(0.048, 0.13, 0.045), 1.0, STEEL)
	for x: float in [0.20, 0.86]:
		var rod := X * side * x + Z * 2.964
		_beam(rod + Y * 1.30, Vector3(0.037, 2.37, 0.04), 1.0, STEEL)
		for y: float in [0.16, 0.75, 1.92, 2.44]:
			_beam(rod + Y * y, Vector3(0.086, 0.089, 0.11), 1.0, 0.44)
		var grip := 0.17 if x < 0.5 else -0.17
		_beam(rod + Vector3(side * grip, 0.88 if x < 0.5 else 1.0, 0.027),
			Vector3(0.37, 0.043, 0.038), 1.0, STEEL)


func _beam(center: Vector3, size: Vector3, shade: float, metal := -1.0) -> void:
	var lo := center - size * 0.5
	var hi := center + size * 0.5
	var x := X * size.x
	var y := Y * size.y
	var z := Z * size.z
	_face(lo, z, y, shade, metal)
	_face(lo, x, z, shade, metal)
	_face(lo, y, x, shade, metal)
	_face(hi, -y, -z, shade, metal)
	_face(hi, -z, -x, shade, metal)
	_face(hi, -x, -y, shade, metal)


func _face(start: Vector3, right: Vector3, up: Vector3, shade: float, metal := -1.0, uv := PLAIN) -> void:
	var normal := right.cross(up).normalized()
	for i in [0, 2, 1, 1, 2, 3]:
		var u: int = i & 1
		var v: int = i >> 1
		_surface.set_normal(normal)
		_surface.set_color(Color(shade, shade, shade))
		_surface.set_uv(uv.position + Vector2(u, 1 - v) * uv.size)
		_surface.set_uv2(Vector2(1 if metal >= 0 else 0, metal))
		_surface.add_vertex(start + right * u + up * v)
