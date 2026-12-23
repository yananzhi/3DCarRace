extends RefCounted

const GRASSLAND_SHADER := """
shader_type spatial;
render_mode diffuse_burley;

varying vec3 world;
varying vec3 face;

float noise2(vec2 p) {
	vec2 grid = floor(p);
	vec2 f = fract(p);
	f = f*f*(3.0-2.0*f);
	vec4 h = fract(sin(vec4(dot(grid, vec2(17.3, 71.1))) + vec4(0.0, 17.3, 71.1, 88.4))*43758.5453);
	return mix(mix(h.x,h.y,f.x), mix(h.z,h.w,f.x), f.y);
}

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	face = MODEL_NORMAL_MATRIX * NORMAL;
}

void fragment() {
	vec2 p = world.xz;
	float slope = normalize(face).y;
	float fields = noise2(p*.026 + vec2(32.0, 27.0));
	float grit = noise2(p*.21);
	float folded = noise2(vec2(p.x*.032 + p.y*.009, p.y*.071));
	float grass = smoothstep(.45,.88,slope) * (.70 + .30 * fields);
	float dry = smoothstep(-14.0, 43.0, world.y) * .52 + fields * .48;
	vec3 straw = mix(vec3(.24,.274,.120), vec3(.41,.289,.122), dry);
	vec3 chalk = mix(vec3(.213,.199,.163), vec3(.332,.269,.188), .55 + .38 * folded);
	float bands = 1.0 - smoothstep(.10,.28,abs(fract((world.y + folded * 7.0)*.21)-.45));
	chalk *= .92 + .15 * bands;
	ALBEDO = mix(chalk, straw, grass) * (.84 + grit * .22 + .07 * folded);
	ROUGHNESS = .94;
	SPECULAR = .16;
}
"""

const RIDGES := [
	[Vector2(133, 409), Vector2(133, 322), 114.0, 0.08],
	[Vector2(146, 720), Vector2(168, 179), 73.0, -0.22],
	[Vector2(-303, 583), Vector2(230, 330), 147.0, 0.35],
	[Vector2(-547, 231), Vector2(244, 121), 113.0, -0.49],
	[Vector2(-740, 879), Vector2(333, 203), 164.0, 0.12],
	[Vector2(-907, 476), Vector2(309, 279), 127.0, 0.42],
	[Vector2(592, 524), Vector2(230, 440), 128.0, -0.24],
	[Vector2(436, -108), Vector2(192, 240), 75.0, 0.49],
]

var _track: FourLaneTrack
var _landscape: Node3D
var _road_cells: Dictionary = {}


static func build(track: FourLaneTrack, quality: int) -> void:
	var scenery := new()
	scenery._track = track
	scenery._landscape = Node3D.new()
	scenery._landscape.name = "RidgeLandscape"
	track.add_child(scenery._landscape)
	scenery._build(quality)


func _build(quality: int) -> void:
	_environment(quality)
	_index_road()
	var shader := Shader.new()
	shader.code = GRASSLAND_SHADER
	var grassland := ShaderMaterial.new()
	grassland.shader = shader
	var step := 7.0 if quality > 0 else 10.0
	_ground(grassland, Vector2(-1250.0, -350.0), ceili(2200.0 / step), ceili(1570.0 / step), step)
	_weather_stations()
	_grass(quality)
	_far_ridges()


func _natural_height(at: Vector2) -> float:
	var land := -25.5 + 5.0 * sin(at.x * .014 - at.y * .033) + 6.0 * sin(at.y * .012 + at.x * .004)
	var height := 0.0
	for ridge: Array in RIDGES:
		var center: Vector2 = ridge[0]
		var radii: Vector2 = ridge[1]
		var delta := (at - center).rotated(ridge[3])
		if absf(delta.x) > radii.x * 1.25 or absf(delta.y) > radii.y * 1.25:
			continue
		var profile := (delta / radii).length()
		profile += .048 * sin(delta.y*.054 + delta.x*.021) + .086 * sin(delta.y*.016 - delta.x*.019)
		var rounded := 1.0 - smoothstep(0.19, 1.16, profile)
		var crest := rounded * 0.86 + 0.14 * (1.0 - smoothstep(0.65, 0.86, profile))
		height = maxf(height, float(ridge[2]) * crest)
	return land + height


func _weather_stations() -> void:
	var framework := DuskLighting.material(Color("#28354a"), .39, .64)
	var white := DuskLighting.material(Color("#ddd9cf"), .04, .72)
	var red := DuskLighting.material(Color("#d44d31"), .07, .57)
	var roof := DuskLighting.material(Color("#416270"), .19, .67)
	for marker: Vector3 in [Vector3(963.0, 49.0, 29.0), Vector3(750.0, 55.0, 21.0), Vector3(1750, 51.0, 22.0)]:
		var candidate := _track.road_at(marker.x, marker.y)
		var at := Vector2(candidate.x, candidate.z)
		if _road_clearance(at).x < 22.0:
			continue
		var height := marker.z
		var base := Vector3(at.x, _height(at) - .10, at.y)
		var station := Node3D.new()
		station.name = "WindSurvey"
		station.position = base
		_landscape.add_child(station)
		var feet := [Vector3(-2.4, -2.4, 1.1), Vector3(2.4, -2.4, 1.1), Vector3(0.0, -2.4, -2.0)]
		var top := [Vector3(-.56, height, .32), Vector3(.56, height, .32), Vector3(0.0, height, -.56)]
		for i in 3:
			_beam(station, feet[i], top[i], .24, framework)
		for level in 7:
			var a := float(level) / 7.0
			var b := float(level + 1) / 7.0
			for i in 3:
				var next := (i + 1) % 3
				var from: Vector3 = feet[i].lerp(top[i], a)
				var across: Vector3 = feet[next].lerp(top[next], a)
				var to: Vector3 = feet[next].lerp(top[next], b)
				_beam(station, from, across, .14, red if level >= 5 else white)
				_beam(station, from, to, .13, framework)
		DuskLighting.box(station, Vector3(4.3, .15, .19), Vector3(0, height + .4, 0), white)
		DuskLighting.box(station, Vector3(.10, 1.8, .10), Vector3(1.5, height + 1.35, 0), framework)
		DuskLighting.box(station, Vector3(2.45, .36, .075), Vector3(2.65, height + 2.05, 0), red)
		if height > 26.0:
			var hut := Vector3(-6.4, 1.27, 2.0)
			DuskLighting.box(station, Vector3(5.0, 3.7, 3.9), hut, white)
			DuskLighting.box(station, Vector3(5.6, .39, 4.4), hut + Vector3.UP * 1.85, roof)
			DuskLighting.box(station, Vector3(3.0, .51, .04), hut + Vector3(0, .55, 1.96), framework)


static func _beam(parent: Node3D, a: Vector3, b: Vector3, thickness: float, material: Material) -> void:
	var axis := b - a
	var up := Vector3.UP if absf(axis.normalized().y) < .97 else Vector3.RIGHT
	var beam := DuskLighting.box(parent, Vector3(thickness, thickness, axis.length()), (a + b) * 0.5, material)
	beam.basis = Basis.looking_at(axis.normalized(), up)


func _grass(quality: int) -> void:
	var batch := _surface()
	for blade in 7:
		var angle := float(blade) * 2.39996
		var forward := Vector3(cos(angle), 0.0, sin(angle))
		var right := forward.cross(Vector3.UP)
		var foot := forward * (.035 + float(blade) * .022)
		var tip := forward * (.29 + .045 * sin(float(blade)*3.1)) + Vector3.UP * (.40 + .26 * cos(float(blade)*1.69))
		_triangle(batch, foot - right * .042, foot + right * .042, tip,
			Color("#ab874f").lerp(Color("#e2bb72"), (sin(float(blade)*2.5) + 1.0) * .5))
	var mesh := batch.commit()
	var material := StandardMaterial3D.new()
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	material.vertex_color_use_as_albedo = true
	material.vertex_color_is_srgb = true
	material.roughness = .96
	var rng := RandomNumberGenerator.new()
	rng.seed = 714209
	for band in 7:
		var transforms: Array[Transform3D] = []
		var count := 750 if quality > 0 else 250
		for i in count:
			var s := (float(band) + rng.randf()) * _track.length / 7.0
			var side := -1.0 if rng.randf() < 0.5 else 1.0
			var distance := rng.randf_range(19.0, 97.0)
			var point := _track.road_at(s, distance * side)
			var at := Vector2(point.x, point.z)
			if _road_clearance(at).x < 7.0:
				continue
			var height := _height(at)
			var steep := absf(_height(at + Vector2(3.0, 0.0)) - height) + absf(_height(at + Vector2(0.0, 3.0)) - height)
			if steep > 2.2:
				continue
			var scale := rng.randf_range(.52, 1.68)
			var pose := Basis(Vector3.UP, rng.randf_range(0.0, TAU)).scaled(Vector3(scale, scale, scale))
			transforms.append(Transform3D(pose, Vector3(at.x, height - .13, at.y)))
		var patches := MultiMesh.new()
		patches.transform_format = MultiMesh.TRANSFORM_3D
		patches.mesh = mesh
		patches.instance_count = transforms.size()
		for i in transforms.size():
			patches.set_instance_transform(i, transforms[i])
		var tuft := MultiMeshInstance3D.new()
		tuft.name = "DryGrass"
		tuft.multimesh = patches
		tuft.material_override = material
		tuft.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_landscape.add_child(tuft)


func _environment(quality: int) -> void:
	for child in _track.get_children():
		if child is WorldEnvironment:
			var env: Environment = child.environment
			var sky := env.sky.sky_material as ProceduralSkyMaterial
			sky.sky_top_color = Color("#437c91")
			sky.sky_horizon_color = Color("#d2dfd3")
			sky.ground_horizon_color = Color("#aebeb0")
			sky.ground_bottom_color = Color("#5d736d")
			env.fog_light_color = Color("#b8d1cc")
			env.fog_density = 0.00072
			env.fog_sky_affect = 0.21
			env.ambient_light_color = Color("#d5e6e8")
			env.ambient_light_energy = 0.53
		elif child is DirectionalLight3D:
			child.light_color = Color("#fff0c5")
			child.light_energy = 1.09
			child.rotation_degrees = Vector3(-35.0, 69.0, 0.0)
			child.directional_shadow_max_distance = 135.0 if quality > 0 else 68.0


func _far_ridges() -> void:
	for layer in 3:
		var batch := _surface()
		var radius := 1020.0 + float(layer) * 275.0
		var color: Color = [Color("#688681"), Color("#83a19f"), Color("#9ab3b0")][layer]
		for i in 120:
			var a := _skyline(float(i) * TAU / 120.0, radius, layer)
			var b := _skyline(float(i + 1) * TAU / 120.0, radius, layer)
			_quad(batch, Vector3(a.x, -35.0, a.z), a, Vector3(b.x, -35.0, b.z), b, color)
		var material := StandardMaterial3D.new()
		material.vertex_color_use_as_albedo = true
		material.vertex_color_is_srgb = true
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		material.cull_mode = BaseMaterial3D.CULL_DISABLED
		_mesh(batch.commit(), material, false, "DistantHills")


static func _skyline(angle: float, radius: float, layer: int) -> Vector3:
	var shift := float(layer) * 2.0
	var peak := 62.0 * sin(angle * 4.0 + shift) + 29.0 * sin(angle * 9.0 - shift)
	peak += 15.0 * sin(angle * 18.0 + shift) + 7.0 * cos(angle * 41.0)
	var distance := radius + cos(angle * 7.0 + shift) * 74.0
	return Vector3(-180.0 + cos(angle) * distance, 143.0 + layer * 42.0 + peak,
		390.0 + sin(angle) * distance)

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
