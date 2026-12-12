extends RefCounted
## Meter-scale silhouettes with modeled bark, layered foliage sprays, and individual grass blades.

const Wind := preload("res://world/tracks/dawn_coast/grove_wind.gdshader")
const GOLDEN_ANGLE := 2.399963
const PINE_BARK := Color("#745e49")
const OAK_BARK := Color("#66594e")
const PINE_INK := Color("#5d7952")
const OAK_INK := Color("#668349")
const SCRUB_INK := Color("#7c8d65")
const SOLID_UV := Vector2(0.5, 0.977)

static var _atlas: ImageTexture


static func make_meshes(standard: bool) -> Array[ArrayMesh]:
	var far_pine := _pine(false)
	var far_oak := _oak(false)
	return [_pine(true) if standard else far_pine, _oak(true) if standard else far_oak,
		far_pine, far_oak, _sapling(standard), _ridge_tree(), _scrub(standard), _grass(standard)]


static func material() -> ShaderMaterial:
	if not _atlas:
		_atlas = _foliage_atlas()
	var result := ShaderMaterial.new()
	result.shader = Wind
	result.set_shader_parameter("foliage", _atlas)
	return result


static func _pine(detail: bool) -> ArrayMesh:
	var surface := _surface()
	var random := RandomNumberGenerator.new()
	random.seed = 89471
	var stem := PackedVector3Array([
		Vector3(-0.06, -0.38, 0.04), Vector3.ZERO, Vector3(0.17, 1.6, -0.04),
		Vector3(0.27, 3.8, 0.35), Vector3(0.92, 6.4, 0.52),
		Vector3(1.35, 8.4, 0.98), Vector3(1.65, 9.45, 1.26),
	])
	_wood(surface, stem, PackedFloat32Array([0.61, 0.44, 0.35, 0.26, 0.17, 0.09, 0.026]),
		PINE_BARK, 8 if detail else 5, 0.36)
	for i in (7 if detail else 6):
		var angle := GOLDEN_ANGLE * i + random.randf_range(-0.45, 0.38)
		var outward := Vector3(cos(angle), 0.0, sin(angle))
		var lateral := outward.cross(Vector3.UP)
		var low := i < 4
		var base := stem[3].lerp(stem[4], random.randf_range(0.09, 0.69)) if low else stem[4].lerp(stem[5], 0.32)
		var width := random.randf_range(2.05, 3.48) if low else random.randf_range(1.13, 2.07)
		var end_height := random.randf_range(1.38, 3.3) if low else random.randf_range(0.69, 1.55)
		var elbow := base + outward * (0.48 * width) + Vector3(width * 0.15, end_height * 0.34, width * 0.14)
		var tip := elbow + outward * width * 0.54 + Vector3(width * 0.18, end_height * 0.66, width * 0.11)
		_wood(surface, PackedVector3Array([base, elbow, tip]),
			PackedFloat32Array([0.156 if low else 0.105, 0.094 if low else 0.06, 0.019]),
			PINE_BARK.darkened(0.05 + (i % 3) * 0.045), 4 if detail else 3, 0.50)
		var color := PINE_INK.lerp(Color("#839862"), random.randf_range(0.02, 0.55))
		var crown := tip + outward * 0.67 + Vector3.UP * 0.45
		_cluster(surface, crown, angle, Vector3(random.randf_range(1.36, 1.78), 0.66, 1.31),
			true, color, 4 if detail else 3)
		var fork := outward.rotated(Vector3.UP, -0.70 if i % 2 else 0.73)
		var fork_tip := elbow + fork * (1.45 if low else 1.03) + Vector3.UP * (end_height * 0.72 + 0.15)
		_cluster(surface, fork_tip + lateral * 0.21 + Vector3.UP * 0.46, angle + 0.79,
			Vector3(1.37, 0.44, 1.02), true, color.darkened(0.07), 3 if detail else 2)
		if detail:
			_wood(surface, PackedVector3Array([elbow, fork_tip]), PackedFloat32Array([0.062, 0.013]),
				PINE_BARK.darkened(0.12), 3, 0.53)
	_cluster(surface, stem[6] + Vector3.UP * 0.37, 0.32,
		Vector3(1.57, 0.55, 1.42), true, PINE_INK.lightened(0.09), 4 if detail else 3)
	surface.index()
	return surface.commit()


static func _oak(detail: bool) -> ArrayMesh:
	var surface := _surface()
	var random := RandomNumberGenerator.new()
	random.seed = 60355
	var stem := PackedVector3Array([
		Vector3(0.0, -0.32, 0.0), Vector3(-0.05, 0.18, 0.06), Vector3(0.16, 1.28, 0.05),
		Vector3(-0.20, 2.77, -0.06), Vector3(0.14, 4.10, 0.38), Vector3(0.44, 6.29, 0.53),
	])
	_wood(surface, stem, PackedFloat32Array([0.66, 0.5, 0.34, 0.286, 0.198, 0.033]),
		OAK_BARK, 8 if detail else 5, 0.28)
	for i in (8 if detail else 6):
		var angle := i * GOLDEN_ANGLE + random.randf_range(-0.27, 0.24)
		var outward := Vector3(cos(angle), 0.0, sin(angle))
		var lateral := outward.cross(Vector3.UP)
		var upper := i >= 5
		var base := stem[3].lerp(stem[4], random.randf()) if upper else stem[2].lerp(stem[3], random.randf_range(0.54, 1.0))
		var width := random.randf_range(0.84, 2.27) if upper else random.randf_range(1.86, 3.16)
		var height := random.randf_range(2.28, 3.93)
		var elbow := base + outward * width * 0.41 + lateral * random.randf_range(-0.41, 0.38) + Vector3.UP * height * 0.47
		var tip := elbow + outward * width * 0.59 + Vector3.UP * height * 0.53
		var split := elbow + outward * width * 0.60 + lateral * (0.87 if i % 2 else -0.88) + Vector3.UP * height * 0.38
		_wood(surface, PackedVector3Array([base, elbow, tip]),
			PackedFloat32Array([0.203 if i < 3 else 0.143, 0.103 if i < 3 else 0.087, 0.026]),
			OAK_BARK.darkened((i % 4) * 0.044), 4 if detail else 3, 0.47)
		var color := OAK_INK.lerp(Color("#87a259"), random.randf_range(0.14, 0.48))
		_cluster(surface, tip + outward * 0.46 + Vector3.UP * 0.68, angle,
			Vector3(1.70, 1.01, 1.44), false, color, 4 if detail else 3)
		_cluster(surface, split + Vector3.UP * 0.40, angle + 0.78,
			Vector3(1.32, 0.82, 1.28), false, color.darkened(0.04), 3 if detail else 2)
		if detail:
			_wood(surface, PackedVector3Array([elbow, split]), PackedFloat32Array([0.068, 0.011]),
				OAK_BARK, 3, 0.52)
	surface.index()
	return surface.commit()


static func _sapling(detail: bool) -> ArrayMesh:
	var surface := _surface()
	var stem := PackedVector3Array([
		Vector3(0.0, -0.30, 0.0), Vector3(0.12, 0.72, -0.04),
		Vector3(-0.16, 1.92, 0.12), Vector3(0.16, 3.20, 0.44),
	])
	_wood(surface, stem, PackedFloat32Array([0.21, 0.15, 0.09, 0.02]), OAK_BARK, 5, 0.16)
	for i in (6 if detail else 5):
		var angle := i * GOLDEN_ANGLE
		var direction := Vector3(cos(angle), 0.0, sin(angle))
		var base := stem[1].lerp(stem[2], 0.26 + 0.23 * sin(i * 1.92))
		var reach := 1.18 + 0.46 * sin(i * 0.84)
		var tip := base + direction * reach + Vector3.UP * (0.97 + 0.63 * cos(i * 2.62))
		_wood(surface, PackedVector3Array([base, tip]), PackedFloat32Array([0.064, 0.016]), OAK_BARK, 3, 0.35)
		var color := Color("#587844").lerp(Color("#789557"), 0.29 + 0.23 * sin(i * 2.79))
		_cluster(surface, tip + Vector3.UP * 0.39, angle, Vector3(1.04, 0.77, 0.81), false, color, 4 if detail else 3)
	_cluster(surface, stem[3] - Vector3.UP * 0.12, 1.16, Vector3(0.90, 0.71, 0.81), false, Color("#7e9857"), 3)
	surface.index()
	return surface.commit()


static func _ridge_tree() -> ArrayMesh:
	# A handful of lobes preserve the same leafy silhouette as the close trees.
	var surface := _surface()
	var fork := Vector3(0.20, 3.42, 0.09)
	_wood(surface, PackedVector3Array([Vector3(0.0, -0.34, 0.0), fork, Vector3(0.72, 5.67, 0.22)]),
		PackedFloat32Array([0.31, 0.16, 0.026]), PINE_BARK, 4, 0.16)
	for i in 4:
		var angle := i * GOLDEN_ANGLE + 0.82
		var direction := Vector3(cos(angle), 0.0, sin(angle))
		var center := fork + direction * (1.40 + 0.54 * sin(i * 2.7)) + Vector3.UP * (1.25 + i * 0.32)
		var branch := center - Vector3.UP * 0.50
		_wood(surface, PackedVector3Array([fork, branch]), PackedFloat32Array([0.108, 0.029]),
			PINE_BARK, 3, 0.22)
		var tint := Color("#637e4c").lerp(Color("#749058"), 0.17 + i * 0.15)
		_cluster(surface, center, angle, Vector3(1.65 + i * 0.14, 0.81, 1.50),
			true, tint, 3)
	_cluster(surface, Vector3(0.53, 6.15, 0.06), 0.61, Vector3(1.90, 0.88, 1.42),
		true, Color("#75925c"), 3)
	surface.index()
	return surface.commit()


static func _scrub(detail: bool) -> ArrayMesh:
	var surface := _surface()
	for i in (11 if detail else 7):
		var angle := GOLDEN_ANGLE * i
		var outward := Vector3(cos(angle), 0.0, sin(angle))
		var spread := 0.68 + 0.23 * sin(i * 1.72 + 1.33)
		var height := 0.52 + 0.31 * cos(i * 1.43)
		var base := outward * 0.08 - Vector3.UP * 0.11
		var joint := outward * spread * 0.62 + Vector3.UP * height * 0.69
		var tip := outward * spread + Vector3.UP * height
		_wood(surface, PackedVector3Array([base, joint, tip]), PackedFloat32Array([0.032, 0.020, 0.004]),
			OAK_BARK, 3, 0.09)
		var ink := SCRUB_INK.lerp(Color("#9ca46b"), 0.41 + 0.22 * sin(i * 1.8))
		_spray(surface, base.lerp(joint, 0.48), tip + outward * 0.52 + Vector3.UP * 0.18,
			0.38, -0.43, false, ink, 0.88)
		if detail or i % 2 == 0:
			_spray(surface, base.lerp(joint, 0.50), tip + Vector3.UP * 0.33,
				0.33, 0.82, false, ink.darkened(0.13), 0.91)
	surface.index()
	return surface.commit()


static func _grass(detail: bool) -> ArrayMesh:
	var surface := _surface()
	var ink := Color("#7e914c")
	var straw := Color("#b9ab68")
	for i in (19 if detail else 11):
		var angle := GOLDEN_ANGLE * i
		var outward := Vector3(cos(angle), 0.0, sin(angle))
		var across := outward.cross(Vector3.UP)
		var height := 0.36 + 0.28 * sin(i * 2.92 + 0.75)
		var base := outward * (0.065 + 0.059 * cos(i * 2.33)) - Vector3.UP * 0.12
		var middle := base + outward * (height * 0.36) + Vector3.UP * height * 0.67
		var tip := base + outward * (0.18 + height * 0.96) + Vector3.UP * height
		var up := (outward + Vector3.UP * 0.72).normalized()
		var width := 0.039 + 0.013 * sin(i * 2.23 + 1.22)
		var low := across * width
		var high := across * width * 0.53
		var color := ink.lerp(straw, 0.23 + 0.21 * sin(i * 3.13 + 0.94))
		_solid_triangle(surface, base - low, middle - high, base + low, up, color.darkened(0.15), 1.0)
		_solid_triangle(surface, middle - high, middle + high, base + low, up, color, 1.0)
		_solid_triangle(surface, middle - high, tip, middle + high, up, color.lightened(0.08), 1.0)
		if i % 6 == 0:
			var plume := tip + Vector3.UP * (height * 0.48)
			var neck := middle.lerp(tip, 0.42) + Vector3.UP * 0.10
			_solid_triangle(surface, neck - across * 0.009, neck + across * 0.009, plume, up, straw.darkened(0.16), 1.0)
			for seed in 3:
				var center := plume + Vector3.UP * (0.045 * seed - 0.06)
				var seed_side := across * (0.038 - seed * 0.008)
				_solid_triangle(surface, center - seed_side, center + seed_side,
					center + Vector3.UP * 0.077, up, straw.lightened(0.065 * seed), 1.0)
	surface.index()
	return surface.commit()


static func _surface() -> SurfaceTool:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	return surface


static func _wood(surface: SurfaceTool, path: PackedVector3Array, radii: PackedFloat32Array,
		color: Color, sides: int, flex: float) -> void:
	var axis := (path[-1] - path[0]).normalized()
	var reference := Vector3.UP if absf(axis.y) < 0.92 else Vector3.FORWARD
	var right := reference.cross(axis).normalized()
	for segment in path.size() - 1:
		var from := path[segment]
		var to := path[segment + 1]
		for i in sides:
			var angle := i * TAU / sides
			var a := right.rotated(axis, angle)
			var b := right.rotated(axis, (i + 1) * TAU / sides)
			var r0 := 1.10 if i % 2 == 0 else 0.89
			var r1 := 1.10 if ((i + 1) % sides) % 2 == 0 else 0.89
			var a0 := from + a * radii[segment] * r0
			var a1 := to + a * radii[segment + 1] * r0
			var b0 := from + b * radii[segment] * r1
			var b1 := to + b * radii[segment + 1] * r1
			var shade := 0.04 + 0.065 * (0.5 + 0.5 * sin(angle * 3.0 + 1.4))
			var ink := color.darkened(shade)
			var u0 := float(i) / sides
			var u1 := float(i + 1) / sides
			var v0 := lerpf(0.48, 0.937, float(segment) / (path.size() - 1))
			var v1 := lerpf(0.48, 0.937, float(segment + 1) / (path.size() - 1))
			_bark_vertex(surface, a0, a, ink, Vector2(u0, v0), flex)
			_bark_vertex(surface, a1, a, ink, Vector2(u0, v1), flex)
			_bark_vertex(surface, b0, b, ink, Vector2(u1, v0), flex)
			_bark_vertex(surface, b0, b, ink, Vector2(u1, v0), flex)
			_bark_vertex(surface, a1, a, ink, Vector2(u0, v1), flex)
			_bark_vertex(surface, b1, b, ink, Vector2(u1, v1), flex)


static func _bark_vertex(surface: SurfaceTool, position: Vector3, normal: Vector3,
		color: Color, uv: Vector2, flex: float) -> void:
	var wind := flex * 0.48 * smoothstep(0.05, 5.8, position.y)
	_foliage_vertex(surface, position, normal, color, uv, wind)


static func _cluster(surface: SurfaceTool, center: Vector3, bearing: float, shape: Vector3,
		needle: bool, color: Color, sheets: int) -> void:
	# Overlapping small lobes round the silhouette instead of tracing a single flat branch.
	for i in sheets:
		var angle := bearing + i * 1.37
		var axis := Vector3(cos(angle), 0.0, sin(angle))
		var across := axis.cross(Vector3.UP)
		var tilt := (0.36 if needle else 0.72) * (-1.0 if i % 2 else 1.0)
		var shelf := center + across * (0.18 * sin(angle * 2.9)) + Vector3.UP * shape.y * (i * 0.22 - 0.30)
		var start := shelf - axis * shape.x
		var end := shelf + axis * (shape.x * (0.90 + 0.18 * cos(angle * 1.6)))
		end.y += shape.y * (0.49 + 0.27 * cos(i * 2.4 + bearing))
		var tint := color.darkened(0.10 - i * 0.028)
		_spray(surface, start, end, shape.z, tilt, needle, tint, 0.75 + i * 0.068)


static func _spray(surface: SurfaceTool, start: Vector3, finish: Vector3, span: float,
		tilt: float, needle: bool, color: Color, flex: float) -> void:
	var axis := (finish - start).normalized()
	var across := axis.cross(Vector3.UP).normalized()
	var ribbon := (across * cos(tilt) + Vector3.UP * sin(tilt)).normalized() * span
	var top := (Vector3.UP + across * (tilt * 0.43) + axis * 0.21).normalized()
	var a := start - ribbon * 0.70
	var b := start + ribbon * 0.70
	var c := finish - ribbon
	var d := finish + ribbon
	var first := 0.0085 if needle else 0.2345
	var last := 0.222 if needle else 0.448
	var near_left := Vector2(0.014, first)
	var near_right := Vector2(0.014, last)
	var far_left := Vector2(0.985, first)
	var far_right := Vector2(0.985, last)
	_foliage_vertex(surface, a, top, color.darkened(0.14), near_left, flex * 0.46)
	_foliage_vertex(surface, c, top, color, far_left, flex)
	_foliage_vertex(surface, b, top, color.darkened(0.14), near_right, flex * 0.46)
	_foliage_vertex(surface, c, top, color, far_left, flex)
	_foliage_vertex(surface, d, top, color, far_right, flex)
	_foliage_vertex(surface, b, top, color.darkened(0.14), near_right, flex * 0.46)


static func _solid_triangle(surface: SurfaceTool, a: Vector3, b: Vector3, c: Vector3,
		outward: Vector3, color: Color, flex: float) -> void:
	# Clockwise winding faces out. Smooth normals only enough to avoid hard bark stripes.
	var normal := (c - a).cross(b - a).normalized()
	if normal.dot(outward) < 0.0:
		var swap := b
		b = c
		c = swap
		normal = -normal
	normal = normal.lerp(outward, 0.48).normalized()
	for vertex: Vector3 in [a, b, c]:
		var wind := flex * smoothstep(-0.055, 0.66, vertex.y)
		_foliage_vertex(surface, vertex, normal, color, SOLID_UV, wind)


static func _foliage_vertex(surface: SurfaceTool, position: Vector3, normal: Vector3,
		color: Color, uv: Vector2, flex: float) -> void:
	surface.set_normal(normal)
	surface.set_color(color)
	surface.set_uv(uv)
	surface.set_uv2(Vector2(flex, 0.0))
	surface.add_vertex(position)


static func _foliage_atlas() -> ImageTexture:
	var image := Image.create_empty(256, 512, false, Image.FORMAT_RGBA8)
	image.fill(Color(0.66, 0.69, 0.62, 0.0))
	image.fill_rect(Rect2i(0, 486, 256, 26), Color.WHITE)
	_paint_foliage(image, 0, true)
	_paint_foliage(image, 116, false)
	_paint_bark(image)
	image.generate_mipmaps()
	return ImageTexture.create_from_image(image)


static func _paint_foliage(image: Image, top: int, needle: bool) -> void:
	var random := RandomNumberGenerator.new()
	random.seed = 92331 if needle else 13163
	var center := Vector2(127, top + 57)
	for i in (67 if needle else 57):
		var angle := i * GOLDEN_ANGLE
		var radius := sqrt((i + 0.5) / (67.0 if needle else 57.0))
		var edge := Vector2(cos(angle) * 105.0, sin(angle) * 46.0)
		var base := center + edge * radius + Vector2(random.randf_range(-6, 6), random.randf_range(-6, 6))
		var bearing := random.randf_range(0.0, TAU)
		var direction := Vector2.from_angle(bearing)
		var tip := base + direction * random.randf_range(6.0, 23.0)
		var ink := Color("#abb69a").lerp(Color("#e0e7cb"), random.randf_range(0.0, 0.77))
		_ink_line(image, base, tip, ink.darkened(0.19), 1)
		for j in (16 if needle else 9):
			var t := (j + 0.25) / (16.0 if needle else 9.0)
			var start := base.lerp(tip, t) + Vector2(random.randf_range(-2.7, 2.7), random.randf_range(-2.9, 2.9))
			var delta := random.randf_range(0.28, 1.94) * (-1.0 if j % 2 else 1.0)
			var leaf_length := random.randf_range(5.0, 13.0) if needle else random.randf_range(4.0, 9.0)
			var leaf := start + direction.rotated(delta) * leaf_length * (1.12 - t * 0.35)
			var shade := ink.darkened(random.randf_range(0.0, 0.18))
			if needle:
				_ink_line(image, start, leaf, shade, 1 if j % 3 == 0 else 0)
			else:
				_ink_leaf(image, start, leaf, random.randf_range(1.8, 3.7), shade, top)


static func _paint_bark(image: Image) -> void:
	var noise := FastNoiseLite.new()
	noise.seed = 7581
	noise.frequency = 0.09
	noise.fractal_octaves = 3
	for y in range(237, 486):
		for x in 256:
			var warp := noise.get_noise_2d(x * 0.6, y * 0.21)
			var line := noise.get_noise_2d(x * 4.4 + warp * 3.5, y * 0.11)
			var fissure := smoothstep(0.20, 0.54, line)
			var ridges := noise.get_noise_2d(x * 0.87, y * 0.16)
			var value := clampf(0.81 + 0.19 * ridges - 0.33 * fissure, 0.45, 0.98)
			image.set_pixel(x, y, Color(value, value * 0.97, value * 0.94))


static func _ink_line(image: Image, start: Vector2, finish: Vector2, ink: Color, size: int) -> void:
	var steps := maxi(ceili(start.distance_to(finish)), 1)
	for i in steps + 1:
		var pixel := Vector2i(start.lerp(finish, i / float(steps)).round())
		for y in range(-size, size + 1):
			for x in range(-size, size + 1):
				var p := pixel + Vector2i(x, y)
				if p.x >= 4 and p.x < 252 and p.y >= 4 and p.y < 228:
					image.set_pixelv(p, ink)


static func _ink_leaf(image: Image, start: Vector2, end: Vector2, width: float, ink: Color, top: int) -> void:
	var direction := (end - start).normalized()
	var tangent := Vector2(-direction.y, direction.x)
	var mid := (start + end) * 0.5
	var half_length := maxf(start.distance_to(end) * 0.59, 0.9)
	var radius := ceili(half_length + width)
	var cell := Vector2i(mid)
	for y in range(maxi(cell.y - radius, top + 5), mini(cell.y + radius + 1, top + 112)):
		for x in range(maxi(cell.x - radius, 4), mini(cell.x + radius + 1, 252)):
			var delta := Vector2(x, y) - mid
			var axial := delta.dot(direction) / half_length
			var lateral := delta.dot(tangent) / width
			if axial * axial + lateral * lateral < 1.0:
				image.set_pixel(x, y, ink.darkened(0.12 * absf(lateral)))
