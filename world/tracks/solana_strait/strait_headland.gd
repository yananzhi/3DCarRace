extends RefCounted

const MeshKit := preload("res://world/tracks/solana_strait/strait_mesh.gd")
const Layout := preload("res://world/tracks/solana_strait/strait_layout.gd")
const Rocks := preload("res://world/tracks/solana_strait/strait_breakers.gd")
const Woodland := preload("res://world/tracks/solana_strait/strait_woodland.gd")
const Palms := preload("res://world/tracks/solana_strait/strait_palms.gd")
const GRASS := Color("#718849")
const BASALT := Color("#a8b3af")
const PEAKS := [
	Vector4(991, 70, 196, 158), Vector4(1196, -78, 235, 166), Vector4(1380, 86, 161, 113),
	Vector4(828, -66, 135, 122),
]

var noise := FastNoiseLite.new()
var rng := RandomNumberGenerator.new()


func build(kit: MeshKit, rim: Vector2, quality: int, rocks: Rocks, palms: Palms, woods: Woodland, shore_stamp: Callable) -> void:
	noise.seed = 68291
	noise.frequency = 0.012
	rng.seed = 378101
	var steps := ceili((rim.y - rim.x) / (5.6 if quality > 0 else 8.0))
	var last := PackedVector3Array()
	var mountain_edge := PackedVector3Array()
	for i in range(steps + 1):
		var s := lerpf(rim.x, rim.y, float(i) / steps)
		var edge := kit.track.half_width_at(s) + kit.track.shoulder_width_at(s)
		var p := kit.point(s)
		var right := kit.frame(s).x
		var from_bridge := minf(s - rim.x, rim.y - s)
		# Keep the cut low and narrow until the two carriageways have separated.
		var gate := smoothstep(32.0, 110.0, from_bridge)
		var row := _section(p, right, edge, gate, s)
		mountain_edge.append(row[-1])
		if i > 0:
			for j in row.size() - 1:
				var group := "coast"
				var tint := BASALT.lerp(GRASS, smoothstep(10.0, 48.0, from_bridge))
				var outside := Vector3.UP
				if j <= 4:
					group = "rock"
					tint = BASALT
					outside = right + Vector3.UP * 0.12
				elif j == 8 or j == 9:
					group = "rock"
					tint = Color("#afbbac")
					outside = right + Vector3.UP * 0.28
				kit.quad(group, last[j], last[j + 1], row[j + 1], row[j], tint, outside)
		if i % 4 == 0:
			shore_stamp.call(row[1], 30 + 8 * sin(s * 0.037))
		if gate > 0.6 and i % 3 == 0 and p.y < 54 and rng.randf() < 0.53:
			palms.plant(row[10] - Vector3.UP * 0.4, rng.randf_range(6.2, 11), rng.randf() * TAU)
		if gate > 0.5 and sin(s * 0.021) + 0.57 * cos(s * 0.049) > -0.30:
			_fronds(kit, row[9].lerp(row[10], 0.68), right, rng.randf_range(1.5, 2.8))
			if i % 2 == 0:
				_fronds(kit, row[8], -right, rng.randf_range(0.72, 1.55))
			if i % 7 == 0:
				woods.plant(row[10] - Vector3.UP * 0.40, rng.randf_range(3.6,5.6), rng.randf()*TAU)
		last = row
	_mountain(kit, mountain_edge, quality, woods)
	# The outer shelves carry the same rock outcrops at both quality levels.
	var site_rng := RandomNumberGenerator.new()
	site_rng.seed = 61352
	var s := rim.x + 115.0
	while s < rim.y - 92:
		var right := kit.frame(s).x
		var tangent := kit.track.forward_at(s)
		var foot := kit.point(s, site_rng.randf_range(28, 46))
		foot.y = -0.3
		var height := site_rng.randf_range(4.4, 12.5)
		var radius := site_rng.randf_range(5.0, 11.0)
		rocks.rock(kit, foot, right, radius, radius * 0.67, height)
		for j in site_rng.randi_range(2, 4):
			var tooth := foot + tangent * site_rng.randf_range(-22, 24) + right * site_rng.randf_range(1, 15)
			rocks.rock(kit, tooth, right, radius * 0.54, radius * 0.42, height * site_rng.randf_range(0.27, 0.74))
		shore_stamp.call(foot, radius * 2.9)
		s += site_rng.randf_range(48, 99)


func _section(p: Vector3, right: Vector3, edge: float, gate: float, s: float) -> PackedVector3Array:
	var row := PackedVector3Array()
	var ledge := 1.7 + 1.5 * sin(s * 0.043) + 0.8 * sin(s * 0.091)
	var toe := 14.0 + 4.5 * sin(s * 0.034) + 3.0 * cos(s * 0.067)
	var rock_cut := gate * (13.0 + 10.0 * sin(s * 0.014) + 3.0 * cos(s * 0.051))
	var bank := 0.5 + 0.5 * sin(s * 0.021)
	var offsets := [edge + toe + 11, edge + toe + 3, edge + toe, edge + toe * 0.6, edge + ledge + 3,
		edge + ledge, edge - 0.12, -edge + 0.12, -edge - lerpf(0.18, 1.5, gate),
		-edge - lerpf(0.36, 4.0 + 4.7 * bank, gate), -edge - lerpf(0.52, 12.2 + 6.4 * bank, gate)]
	var levels := [-4.4, 0.12, 2.5, p.y * 0.38, p.y * 0.74, p.y - 0.58, p.y - 0.16,
		p.y - 0.16, p.y - 0.06, p.y - 0.22 + rock_cut * 0.68, p.y - 0.32 + rock_cut]
	for i in offsets.size():
		var v := p + right * float(offsets[i])
		v.y = levels[i]
		row.append(v)
	return row


func _fronds(kit: MeshKit, root: Vector3, wind: Vector3, size: float) -> void:
	var phase := rng.randf() * TAU
	for i in 7:
		var direction := wind.rotated(Vector3.UP, phase + 2.40 * i)
		var width := direction.cross(Vector3.UP) * size * 0.14
		var joint := root + (direction * 0.35 + Vector3.UP * 0.54) * size
		var tip := root + (direction * 0.84 + Vector3.UP * rng.randf_range(0.23,0.64)) * size
		var ink := Color("#3b684d").lerp(Color("#889952"),rng.randf())
		kit.tri("leaf", root - Vector3.UP * 0.13, joint - width, joint + width, ink, Vector3.UP)
		kit.tri("leaf", joint + width, joint - width, tip, ink.lightened(0.025), Vector3.UP)


func _mountain(kit: MeshKit, edge: PackedVector3Array, quality: int, woods: Woodland) -> void:
	var outline := PackedVector2Array()
	for v: Vector3 in edge:
		outline.append(Vector2(v.x, v.z))
	var coords := outline.duplicate()
	var verts := edge.duplicate()
	var pitch := 18 if quality > 0 else 25
	for z in range(-400, 416, pitch):
		for x in range(510, 1660, pitch):
			var xy := Vector2(x, z) + Vector2(rng.randf_range(-0.26, 0.26), rng.randf_range(-0.26, 0.26)) * pitch
			if not Geometry2D.is_point_in_polygon(xy, outline):
				continue
			var closest := 0
			var dist_sq := INF
			for i in outline.size():
				var ds := xy.distance_squared_to(outline[i])
				if ds < dist_sq:
					dist_sq = ds
					closest = i
			if dist_sq < 36.0:
				continue
			var peak := 0.0
			for summit: Vector4 in PEAKS:
				var delta := Vector2(xy.x - summit.x, (xy.y - summit.y) * 1.28) / summit.w
				peak += summit.z * exp(-delta.length_squared() * 0.97)
			var ridge := 19 * sin(xy.x * 0.022 + xy.y * 0.017) + noise.get_noise_2dv(xy) * (28.0 + 0.13 * peak)
			var y := lerpf(edge[closest].y, 63 + peak + ridge, smoothstep(0, 120, sqrt(dist_sq)))
			coords.append(xy)
			verts.append(Vector3(xy.x, y, xy.y))
	var triangles := Geometry2D.triangulate_delaunay(coords)
	var indices := PackedInt32Array()
	var normals := PackedVector3Array()
	normals.resize(verts.size())
	for i in range(0, triangles.size(), 3):
		var a := triangles[i]
		var b := triangles[i + 1]
		var c := triangles[i + 2]
		if not Geometry2D.is_point_in_polygon((coords[a] + coords[b] + coords[c]) / 3, outline):
			continue
		var normal := (verts[c] - verts[a]).cross(verts[b] - verts[a])
		if normal.y < 0:
			var tmp := b
			b = c
			c = tmp
			normal = -normal
		indices.append_array(PackedInt32Array([a, b, c]))
		for v: int in [a, b, c]:
			normals[v] += normal
	for i in normals.size():
		normals[i] = normals[i].normalized()
	for i in range(edge.size(), verts.size()):
		var p := verts[i]
		var cover := noise.get_noise_2d(p.x * 0.54, p.z * 0.54)
		if normals[i].y < 0.70 or cover < 0.06 or p.y > 220 or rng.randf() > (0.63 if quality > 0 else 0.50):
			continue
		woods.plant(p - Vector3.UP * 0.5, rng.randf_range(6.1, 13.2), rng.randf() * TAU)
		if quality > 0 and cover > 0.21:
			var offset := Vector3(rng.randf_range(-5.5, 5.5), 0, rng.randf_range(-4, 4))
			offset.y = -offset.dot(normals[i]) / normals[i].y
			woods.plant(p + offset - Vector3.UP * 0.5, rng.randf_range(4.2, 8.1), rng.randf() * TAU)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = kit.materials["mountain"]
	node.name = "IslandRidgeline"
	kit.track.add_child(node)
