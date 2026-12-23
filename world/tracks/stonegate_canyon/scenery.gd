extends RefCounted

const TERRAIN_SHADER := """
shader_type spatial;
render_mode diffuse_burley;

varying vec3 world;
varying vec3 face;

float noise2(vec2 p) {
	vec2 i = floor(p), f = fract(p);
	f = f*f*(3.0-2.0*f);
	vec4 h = fract(sin(vec4(dot(i, vec2(19.1, 73.7))) + vec4(0.0, 19.1, 73.7, 92.8))*43758.5453);
	return mix(mix(h.x,h.y,f.x), mix(h.z,h.w,f.x), f.y);
}

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	face = MODEL_NORMAL_MATRIX * NORMAL;
}

void fragment() {
	vec2 p = world.xz;
	float basin = noise2(p * 0.023);
	float fine = noise2(p * 0.18 + vec2(world.y * 0.22, 20.0));
	float bend = 640.0 + 42.0 * sin(p.y * 0.0077 - 0.4) + 19.0 * sin(p.y * 0.022 + 1.1);
	float channel = abs(p.x - bend + 9.0 * (basin - .5));
	float wash = (1.0 - smoothstep(10.0, 31.0, channel)) * (1.0 - smoothstep(5.0, 33.0, world.y));
	float layer = world.y + 1.0 * sin(p.x * 0.015 + p.y * 0.026) + 2.2 * basin;
	float beds = sin(layer * .35) * .42 + sin(layer * .90 + .3) * .27;
	float ledge = 1.0 - smoothstep(.07, .19, abs(fract(layer * .125) - .42));
	float wall = 1.0 - smoothstep(.65, .94, normalize(face).y);
	vec3 rust = mix(vec3(.17,.038,.025), vec3(.43,.130,.058), 0.56 + 0.48 * beds);
	vec3 ash = vec3(.30,.134,.079) * (0.86 + .22 * basin);
	vec3 rock = mix(ash, rust, wall * 0.74 + 0.20);
	rock += ledge * vec3(.092,.041,.023) * (.30 + wall*.55);
	float bars = 0.5 + 0.5 * sin(p.y * .17 + channel * .55 + basin * 3.4);
	vec3 gravel = mix(vec3(.29,.215,.164), vec3(.48,.388,.271), 1.0 - smoothstep(7.0, 26.0, channel));
	gravel *= 0.84 + 0.24 * bars;
	ALBEDO = mix(rock, gravel, wash * .83) * (.89 + fine * .22);
	ROUGHNESS = 0.95;
	SPECULAR = 0.13;
}
"""

const MASSES := [
	[Vector2(856, 155), Vector2(137, 204), 137.0, -0.38],
	[Vector2(962, 386), Vector2(164, 188), 167.0, 0.40],
	[Vector2(490, 332), Vector2(142, 174), 116.0, -0.62],
	[Vector2(467, 469), Vector2(169, 122), 103.0, 0.52],
	[Vector2(156, 263), Vector2(221, 164), 110.0, -0.49],
	[Vector2(-136, 495), Vector2(168, 209), 97.0, 0.19],
	[Vector2(450, 840), Vector2(199, 137), 137.0, -0.37],
	[Vector2(-361, 805), Vector2(131, 155), 132.0, 0.37],
]

var _track: FourLaneTrack
var _landscape: Node3D
var _road_cells: Dictionary = {}


static func build(track: FourLaneTrack, quality: int) -> void:
	var scenery := new()
	scenery._track = track
	scenery._landscape = Node3D.new()
	scenery._landscape.name = "CanyonLandscape"
	track.add_child(scenery._landscape)
	scenery._build(quality)


func _build(quality: int) -> void:
	_environment(quality)
	_index_road()
	var shader := Shader.new()
	shader.code = TERRAIN_SHADER
	var rock := ShaderMaterial.new()
	rock.shader = shader
	var step := 7.0 if quality > 0 else 10.0
	_ground(rock, Vector2(-650.0, -280.0), ceili(2000.0 / step), ceili(1590.0 / step), step)
	_wall_figures(rock, quality)
	_far_ridges()


func _natural_height(at: Vector2) -> float:
	var wash_center := 640.0 + 42.0 * sin(at.y * 0.0077 - 0.4) + 19.0 * sin(at.y * 0.022 + 1.1)
	var distance := absf(at.x - wash_center)
	var floor := -9.0 + 2.6 * sin(at.x * 0.038 + at.y * 0.019) + 3.0 * sin(at.y * 0.028)
	floor -= 7.8 * (1.0 - smoothstep(9.0, 32.0, distance))
	var crest := 0.0
	for mesa: Array in MASSES:
		var center: Vector2 = mesa[0]
		var radii: Vector2 = mesa[1]
		var delta := (at - center).rotated(mesa[3])
		if absf(delta.x) > radii.x * 1.3 or absf(delta.y) > radii.y * 1.3:
			continue
		var rim := (delta / radii).length()
		rim += 0.055 * sin(at.x * 0.070 + at.y * 0.036) + 0.060 * sin(at.y * 0.081 - at.x * 0.021)
		var apron := 0.22 * (1.0 - smoothstep(0.58, 1.23, rim))
		var wall := 0.64 * (1.0 - smoothstep(0.66, 0.99, rim))
		var table := 0.14 * (1.0 - smoothstep(0.34, 0.64, rim))
		var height: float = mesa[2] * (apron + wall + table)
		crest = maxf(crest, height)
	return floor + crest


func _wall_figures(material: Material, quality: int) -> void:
	var batch := _surface()
	for form: Array in [
		[Vector2(793, 238), Vector2(18, 11), 68.0, 0.27],
		[Vector2(812, 256), Vector2(15, 13), 88.0, 0.49],
		[Vector2(821, 204), Vector2(16, 11), 59.0, 0.74],
		[Vector2(506, 245), Vector2(17, 15), 71.0, 2.06],
		[Vector2(527, 255), Vector2(11, 13), 58.0, 2.45],
		[Vector2(508, 276), Vector2(14, 10), 51.0, 2.91],
		[Vector2(155, 658), Vector2(12, 16), 55.0, 3.47],
		[Vector2(129, 682), Vector2(15, 12), 64.0, 4.29],
	]:
		var at: Vector2 = form[0]
		var radius: Vector2 = form[1]
		if _road_clearance(at).x > maxf(radius.x, radius.y) * 1.16 + 5.0:
			_spire(batch, Vector3(at.x, _height(at) - 4.0, at.y), radius, form[2], form[3])
	_mesh(batch.commit(), material, quality > 0, "ErodedStoneGate")


static func _spire(batch: SurfaceTool, base: Vector3, radius: Vector2, height: float, phase: float) -> void:
	var sections := [
		Vector2(0.0, 1.0), Vector2(0.15, 0.84), Vector2(0.30, 0.59), Vector2(0.40, 0.60),
		Vector2(0.44, 0.48), Vector2(0.59, 0.44), Vector2(0.68, 0.51), Vector2(0.78, 0.36),
		Vector2(0.86, 0.36), Vector2(0.95, 0.25), Vector2(1.0, 0.14),
	]
	var rings: Array[PackedVector3Array] = []
	for layer: Vector2 in sections:
		var ring := PackedVector3Array()
		for vertex in 13:
			var angle := TAU * float(vertex) / 13.0
			var wave := 1.0 + 0.13 * sin(angle * 3.0 + phase) + 0.09 * cos(angle * 7.0 - phase)
			var offset := Vector2.from_angle(angle + layer.x * 0.25 + phase) * radius * (wave * layer.y)
			var lean := Vector2.from_angle(phase) * height * layer.x * 0.055
			var y := (layer.x + (layer.x * 0.018) * sin(angle * 3.0 + phase)) * height
			ring.append(base + Vector3(offset.x + lean.x, y, offset.y + lean.y))
		rings.append(ring)
	for layer in rings.size() - 1:
		for vertex in 13:
			var next := (vertex + 1) % 13
			_quad(batch, rings[layer][vertex], rings[layer][next], rings[layer + 1][vertex],
				rings[layer + 1][next], Color.WHITE)
	var top := rings[-1]
	var tip := base + Vector3.UP * height * 1.005
	for vertex in 13:
		_triangle(batch, tip, top[vertex], top[(vertex + 1) % 13], Color.WHITE)


func _environment(quality: int) -> void:
	for child in _track.get_children():
		if child is WorldEnvironment:
			var env: Environment = child.environment
			var sky := env.sky.sky_material as ProceduralSkyMaterial
			sky.sky_top_color = Color("#315c77")
			sky.sky_curve = 0.21
			sky.sky_horizon_color = Color("#e0a886")
			sky.ground_horizon_color = Color("#a66e62")
			sky.ground_bottom_color = Color("#453b45")
			env.fog_light_color = Color("#ab9694")
			env.fog_density = 0.00066
			env.fog_sky_affect = 0.26
			env.ambient_light_color = Color("#bbd1e8")
			env.ambient_light_energy = 0.52
		elif child is DirectionalLight3D:
			child.light_color = Color("#ffd5ae")
			child.light_energy = 1.15
			child.rotation_degrees = Vector3(-31.0, -118.0, 0.0)
			child.directional_shadow_max_distance = 145.0 if quality > 0 else 68.0


func _far_ridges() -> void:
	for layer in 2:
		var batch := _surface()
		var radius := 1090.0 + 355.0 * float(layer)
		var color := Color("#8d666d") if layer == 0 else Color("#9395a6")
		for i in 102:
			var a := _skyline(float(i) * TAU / 102.0, radius, layer)
			var b := _skyline(float(i + 1) * TAU / 102.0, radius, layer)
			_quad(batch, Vector3(a.x, -19.0, a.z), a, Vector3(b.x, -19.0, b.z), b, color)
		var material := StandardMaterial3D.new()
		material.vertex_color_use_as_albedo = true
		material.vertex_color_is_srgb = true
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		material.cull_mode = BaseMaterial3D.CULL_DISABLED
		_mesh(batch.commit(), material, false, "DistantStone")


static func _skyline(angle: float, radius: float, layer: int) -> Vector3:
	var shift := float(layer) * 1.71
	var peak := sin(angle * 3.0 + shift) * 39.0 + sin(angle * 7.0 - shift) * 34.0
	peak += 11.0 * cos(angle * 19.0) + sin(angle * 30.0 + shift) * 7.0
	var distance := radius + cos(angle * 8.0 + shift) * 95.0
	return Vector3(280.0 + cos(angle) * distance, 137.0 + float(layer) * 43.0 + peak,
		360.0 + sin(angle) * distance)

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


func _height(at: Vector2) -> float:
	var ground := _natural_height(at)
	var road := _road_clearance(at)
	return lerpf(road.y - 0.66, ground, smoothstep(6.5, 41.0, road.x))


static func _cell(at: Vector2) -> Vector2i:
	return Vector2i(floori(at.x / 67.0), floori(at.y / 67.0))


func _ground(material: Material, origin: Vector2, columns: int, rows: int, step: float) -> void:
	var heights := PackedFloat32Array()
	var stride := columns + 1
	heights.resize(stride * (rows + 1))
	for z in rows + 1:
		for x in stride:
			heights[z * stride + x] = _height(origin + Vector2(x, z) * step)

	for start_z in range(0, rows, 24):
		for start_x in range(0, columns, 24):
			var end_x := mini(start_x + 24, columns)
			var end_z := mini(start_z + 24, rows)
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
			_mesh(mesh, material, false, "Terrain")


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
