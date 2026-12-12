extends RefCounted
## A continuous height field. The same triangles support the landscape, roadside
## objects and vegetation. The outermost tiles stretch into the distant hills.

const Geo := preload("res://world/tracks/dawn_coast/geography.gd")
const CELL := 10.0
const TILE := 24
const ORIGIN := Vector2(-2400, -720)
const SIZE := Vector2i(20 * TILE + 1, 10 * TILE + 1)

var heights := PackedFloat32Array()
var xs := PackedFloat32Array()
var zs := PackedFloat32Array()


func _axis(v: float, low: float, high: float) -> float:
	var inner := clampf(v, low, high)
	return inner + (v - inner) * 4.0


func bake(track: RaceTrack) -> void:
	for i in SIZE.x:
		xs.append(_axis(ORIGIN.x + i * CELL, -1920.0, 1920.0))
	for i in SIZE.y:
		zs.append(_axis(ORIGIN.y + i * CELL, -720.0, 1200.0))
	heights.resize(SIZE.x * SIZE.y)
	for z in SIZE.y:
		for x in SIZE.x:
			heights[z * SIZE.x + x] = Geo.natural_height(xs[x], zs[z])

	# Stamp the nearest piece of alignment into each affected grid vertex. A
	# flat bed wider than the grid diagonal keeps whole triangles below the
	# pavement, including triangles spanning the inside of a bend.
	var closest := PackedFloat32Array()
	closest.resize(heights.size())
	closest.fill(INF)
	var raw := heights.duplicate()
	const REACH := 67.0
	var spans := ceili(track.length / 8.0)
	for i in spans:
		var a := track.position_at(track.length * i / spans)
		var b := track.position_at(track.length * (i + 1) / spans)
		var start := Vector2(a.x, a.z)
		var edge := Vector2(b.x - a.x, b.z - a.z)
		var inv_length := 1.0 / edge.length_squared()
		var x0 := xs.bsearch(minf(a.x, b.x) - REACH)
		var x1 := xs.bsearch(maxf(a.x, b.x) + REACH)
		var z0 := zs.bsearch(minf(a.z, b.z) - REACH)
		var z1 := zs.bsearch(maxf(a.z, b.z) + REACH)
		for z in range(z0, z1):
			for x in range(x0, x1):
				var offset := Vector2(xs[x], zs[z]) - start
				var along := clampf(offset.dot(edge) * inv_length, 0.0, 1.0)
				var d2 := (offset - along * edge).length_squared()
				var k := z * SIZE.x + x
				if d2 < REACH * REACH and d2 < closest[k]:
					closest[k] = d2
					var level := lerpf(a.y, b.y, along) - 0.72
					heights[k] = lerpf(level, raw[k], smoothstep(19.0, REACH, sqrt(d2)))


func height_at(x: float, z: float) -> float:
	var ix := clampi(xs.bsearch(x) - 1, 0, SIZE.x - 2)
	var iz := clampi(zs.bsearch(z) - 1, 0, SIZE.y - 2)
	var u := clampf(inverse_lerp(xs[ix], xs[ix + 1], x), 0, 1)
	var v := clampf(inverse_lerp(zs[iz], zs[iz + 1], z), 0, 1)
	var k := iz * SIZE.x + ix
	var a := heights[k]
	var d := heights[k + SIZE.x + 1]
	if v <= u:
		return a * (1.0 - u) + heights[k + 1] * (u - v) + d * v
	return a * (1.0 - v) + heights[k + SIZE.x] * (v - u) + d * u


func draw(parent: Node3D, material: Material) -> void:
	var group := Node3D.new()
	group.name = "CoastalTerrain"
	parent.add_child(group)
	var indices := PackedInt32Array()
	for z in TILE:
		for x in TILE:
			var a := z * (TILE + 1) + x
			var c := a + TILE + 1
			indices.append_array(PackedInt32Array([a, a + 1, c + 1, a, c + 1, c]))
	for tz in range(0, SIZE.y - 1, TILE):
		for tx in range(0, SIZE.x - 1, TILE):
			var verts := PackedVector3Array()
			var normals := PackedVector3Array()
			var coords := PackedVector2Array()
			for z in range(tz, tz + TILE + 1):
				for x in range(tx, tx + TILE + 1):
					var l := maxi(0, x - 1)
					var r := mini(SIZE.x - 1, x + 1)
					var n := maxi(0, z - 1)
					var s := mini(SIZE.y - 1, z + 1)
					var grad_x := (heights[z * SIZE.x + r] - heights[z * SIZE.x + l]) / (xs[r] - xs[l])
					var grad_z := (heights[s * SIZE.x + x] - heights[n * SIZE.x + x]) / (zs[s] - zs[n])
					verts.append(Vector3(xs[x], heights[z * SIZE.x + x], zs[z]))
					normals.append(Vector3(-grad_x, 1.0, -grad_z).normalized())
					coords.append(Vector2(zs[z] - Geo.shore_z(xs[x]), zs[z] - Geo.beach_road_z(xs[x])))
			var arrays := []
			arrays.resize(Mesh.ARRAY_MAX)
			arrays[Mesh.ARRAY_VERTEX] = verts
			arrays[Mesh.ARRAY_NORMAL] = normals
			arrays[Mesh.ARRAY_TEX_UV] = coords
			arrays[Mesh.ARRAY_INDEX] = indices
			var mesh := ArrayMesh.new()
			mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
			var tile := MeshInstance3D.new()
			tile.mesh = mesh
			tile.material_override = material
			group.add_child(tile)
