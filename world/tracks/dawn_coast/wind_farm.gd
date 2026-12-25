extends Node3D
## A common upwind rotor and nacelle sit on tapered towers of different heights.
## Rotate only the rotors: all bases, access equipment and service lanes are static.

const Kit := preload("res://world/tracks/solana_strait/strait_mesh.gd")
# Station, offset to the driver's right, scale relative to a 67 m tower.
const SITES := [
	Vector3(186, 64, 0.92), Vector3(463, 202, 1.08), Vector3(674, 88, 1.02),
	Vector3(904, 286, 1.05), Vector3(1090, 99, 0.93), Vector3(1345, 216, 1.10),
	Vector3(1508, 71, 0.99), Vector3(1760, 318, 1.12), Vector3(1940, 128, 1.03),
	Vector3(2165, 253, 1.00), Vector3(2360, 83, 1.04), Vector3(2588, 175, 0.96),
]
const HEIGHT := 67.0
const MAST := Color("#e0e4df")
const WHITE := Color("#f1f0e7")
const TIP := Color("#ce6648")

var rotors: Array[Node3D] = []
var rates := PackedFloat32Array()


func build(kit: Kit, ground: Callable, sites := SITES, service_lanes := true) -> void:
	var enamel := StandardMaterial3D.new()
	enamel.vertex_color_use_as_albedo = true
	enamel.roughness = 0.54
	var tower := _tower(enamel)
	var blades := _rotor(enamel)
	var nacelle := _housing(enamel)
	var cap := SphereMesh.new()
	cap.radius = 1.68
	cap.height = 3.36
	cap.radial_segments = 20
	cap.rings = 10
	cap.material = DuskLighting.material(WHITE, 0.04, 0.46)
	var foot := CylinderMesh.new()
	foot.top_radius = 4.55
	foot.bottom_radius = 4.9
	foot.height = 1.15
	foot.radial_segments = 32
	foot.rings = 0
	foot.material = DuskLighting.material(Color("#bbb9aa"))
	for i in sites.size():
		var site: Vector3 = sites[i]
		var base := kit.point(site.x, site.y)
		base.y = ground.call(base.x, base.z)
		var direction := Vector3(-0.78, 0, -0.63).rotated(Vector3.UP, 0.10 * sin(i * 1.72))
		var face := Basis.looking_at(-direction, Vector3.UP)
		var turbine := Node3D.new()
		turbine.name = "Turbine_%02d" % (i + 1)
		turbine.transform = Transform3D(face.scaled_local(Vector3.ONE * site.z), base)
		add_child(turbine)
		_part(turbine, tower, Vector3.ZERO)
		_part(turbine, foot, Vector3(0, 0.02, 0))
		_part(turbine, nacelle, Vector3(0, HEIGHT, 0))
		var rotor := _part(turbine, blades, Vector3(0, HEIGHT, 3.05))
		rotor.name = "Rotor"
		rotor.rotation.z = fmod(i * 2.27 + 0.42, TAU)
		var nose := _part(turbine, cap, rotor.position + Vector3.BACK * 0.34)
		nose.scale = Vector3(1.0, 1.0, 1.48)
		rotors.append(rotor)
		# Geared for a leisurely 7–9 rpm, with independent initial azimuths.
		rates.append(0.76 + 0.09 * sin(i * 0.94))
		var scale_factor := site.z
		var door := base + face.z * 2.41 * scale_factor + Vector3.UP * 1.58 * scale_factor
		kit.box(door, Vector3(1.19, 2.28, 0.14) * scale_factor, Color("#899c96"), face, "metal")
		kit.box(door + face.z * 0.11, Vector3(1.02, 2.10, 0.12) * scale_factor,
			Color("#c3cec7"), face, "metal")
		# A slim red aviation beacon and a row of cooling louvres on the housing.
		kit.box(base + Vector3.UP * (HEIGHT + 2.13) * scale_factor - face.z * scale_factor * 3.3,
			Vector3(0.27, 0.30, 0.27), Color("#f58464"), face, "lamp")
		for j in 9:
			var p := base + (Vector3.UP * (HEIGHT + 0.11) + face.x * 1.48 + face.z * (-3.35 + j * 0.28)) * scale_factor
			kit.box(p, Vector3(0.06, 0.69, 0.12) * scale_factor, Color("#7e8b88"), face, "metal")
		if service_lanes and site.y < 150:
			_service_lane(kit, ground, site)


func _process(delta: float) -> void:
	for i in rotors.size():
		rotors[i].rotate_z(-rates[i] * delta)


func _part(parent: Node3D, mesh: Mesh, at: Vector3) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	part.mesh = mesh
	part.position = at
	parent.add_child(part)
	return part


func _triangle(tool: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, outward: Vector3, tint: Color) -> void:
	var n := (c - a).cross(b - a)
	if n.length_squared() < 0.000000001:
		return
	tool.set_color(tint)
	if n.dot(outward) < 0.0:
		tool.set_normal(-n.normalized())
		tool.add_vertex(a)
		tool.add_vertex(c)
		tool.add_vertex(b)
	else:
		tool.set_normal(n.normalized())
		tool.add_vertex(a)
		tool.add_vertex(b)
		tool.add_vertex(c)


func _tower(enamel: Material) -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	tool.set_material(enamel)
	var rings := PackedFloat32Array([0, 2, 4.5, 6, 7.5, 19.9, 20, 20.15, 41.2, 41.35, 41.5, HEIGHT])
	for h in range(rings.size() - 1):
		var tint := Color("#a8b9ab").lerp(MAST, clampf(rings[h] / 7.5, 0, 1))
		if h in [6, 9]:
			tint = Color("#b3c1b9")
		for j in 28:
			var a := TAU * j / 28.0
			var b := TAU * (j + 1) / 28.0
			for corner: Vector2 in [Vector2(a, rings[h]), Vector2(b, rings[h + 1]), Vector2(a, rings[h + 1]),
					Vector2(a, rings[h]), Vector2(b, rings[h]), Vector2(b, rings[h + 1])]:
				var radial := Vector3(cos(corner.x), 0, sin(corner.x))
				tool.set_color(tint)
				tool.set_normal((radial + 0.021 * Vector3.UP).normalized())
				tool.add_vertex(radial * lerpf(2.52, 1.26, corner.y / HEIGHT) + Vector3.UP * corner.y)
	tool.index()
	return tool.commit()


func _housing(enamel: Material) -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	tool.set_material(enamel)
	var previous := PackedVector3Array()
	# Lengthwise stations with bevelled corners and a rounded tail behind the tower.
	for section: Vector3 in [Vector3(-5.15, 0.57, 0.88), Vector3(-4.78, 1.31, 1.50),
			Vector3(-3.82, 1.51, 1.69), Vector3(1.24, 1.52, 1.64), Vector3(2.67, 1.17, 1.26)]:
		var row := PackedVector3Array()
		for corner: Vector2 in [Vector2(-0.78, -1), Vector2(0.78, -1), Vector2(1, -0.76), Vector2(1, 0.76),
				Vector2(0.78, 1), Vector2(-0.78, 1), Vector2(-1, 0.76), Vector2(-1, -0.76)]:
			row.append(Vector3(corner.x * section.y, corner.y * section.z + 0.26, section.x))
		for j in row.size():
			var k := (j + 1) % row.size()
			if previous.is_empty():
				_triangle(tool, row[j], row[k], Vector3(0, 0.26, section.x), Vector3.FORWARD, MAST)
			else:
				var out := (row[j] + row[k]) * 0.5 - Vector3(0, 0.26, section.x)
				_triangle(tool, previous[j], previous[k], row[k], out, MAST)
				_triangle(tool, previous[j], row[k], row[j], out, MAST)
		previous = row
	for j in previous.size():
		_triangle(tool, previous[j], previous[(j + 1) % previous.size()], Vector3(0, 0.26, 2.67), Vector3.BACK, MAST)
	tool.index()
	return tool.commit()


func _rotor(enamel: Material) -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	tool.set_material(enamel)
	# Span, airfoil chord and sweep. The root is thick and twisted, the tip
	# very thin, swept backwards and slightly pre-bent away from the mast.
	const SECTIONS := [Vector3(0.6, 1.62, 0.0), Vector3(3.5, 1.78, 0.02),
		Vector3(7.6, 3.74, -0.30), Vector3(11.5, 3.59, -0.62),
		Vector3(20.0, 2.78, -0.48), Vector3(28, 1.87, -0.03), Vector3(32.8, 1.42, 0.62),
		Vector3(34.6, 1.15, 0.98), Vector3(36.7, 0.77, 1.55), Vector3(38.0, 0.12, 2.15)]
	for blade in 3:
		var frame := Basis(Vector3.BACK, TAU * blade / 3.0)
		var previous := PackedVector3Array()
		for section: Vector3 in SECTIONS:
			var u := section.x / 38.0
			var chord := section.y
			var twist := Basis(Vector3.UP, lerpf(0.68, 0.035, sqrt(u)))
			var centre := Vector3(section.z, section.x, 0.75 * u * u)
			var row := PackedVector3Array()
			for j in 12:
				var phi := TAU * j / 12.0
				var along := cos(phi)
				var thickness := 0.40 * (1.0 - smoothstep(0.06, 0.32, u)) + 0.14
				var cross_section := Vector3(along * chord * 0.5, 0, sin(phi) * chord * thickness * (0.65 - 0.24 * along))
				row.append(twist * cross_section + centre)
			if not previous.is_empty():
				for j in 12:
					var k := (j + 1) % 12
					var out := frame * ((row[j] + row[k]) * 0.5 - centre)
					var tint := TIP if section.x >= 36.7 else WHITE
					_triangle(tool, frame * previous[j], frame * previous[k], frame * row[k], out, tint)
					_triangle(tool, frame * previous[j], frame * row[k], frame * row[j], out, tint)
			previous = row
	tool.index()
	return tool.commit()


func _service_lane(kit: Kit, ground: Callable, site: Vector3) -> void:
	var left := Vector3.ZERO
	var right := Vector3.ZERO
	for i in 23:
		var u := i / 22.0
		var s := site.x - (1.0 - u) * 43.0 + sin(u * PI) * 12.0
		var across := lerpf(kit.track.half_width_at(s) + 2.9, site.y, u)
		var p := kit.point(s, across)
		var lateral := kit.track.forward_at(s)
		var width := lerpf(1.65, 5.7, smoothstep(0.78, 1.0, u))
		var a := p - lateral * width
		var b := p + lateral * width
		a.y = ground.call(a.x, a.z) + 0.09
		b.y = ground.call(b.x, b.z) + 0.09
		if i > 0:
			kit.quad("stone", left, right, b, a, Color("#afa78d"))
		left = a
		right = b
