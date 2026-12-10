extends RefCounted

const MeshKit := preload("res://world/tracks/solana_strait/strait_mesh.gd")
const Palms := preload("res://world/tracks/solana_strait/strait_palms.gd")
const SAND := Color("#e7cf9f")
const WET_SAND := Color("#afbfa3")
const MEADOW := Color("#849846")
const JUNGLE := Color("#386e51")
const ROCK := Color("#7a8277")
const CORAL := Color("#cc5638")
const WHITE := Color("#f2e6ce")
const TEAL := Color("#338a87")
const GRAIN := preload("res://world/tracks/solana_strait/coast_grain.png")

# Centre X/Z, two radii and relief in metres. The gaps between groups leave open horizons.
const ISLANDS := [
	[-86, -125, 65, 41, 12], [-32, -101, 24, 12, 4], [117, 16, 71, 49, 22],
	[173, 42, 27, 20, 6], [-199, 138, 55, 35, 11], [455, -187, 57, 32, 12],
	[520, -216, 28, 19, 10], [461, 300, 87, 56, 32], [508, 331, 50, 33, 23],
	[-548, 59, 71, 52, 31], [-662, 136, 68, 39, 19], [-469, -378, 104, 69, 41],
	[-212, -703, 205, 64, 66], [109, -744, 153, 80, 92], [270, -716, 83, 47, 34],
	[749, -210, 103, 234, 106], [817, 75, 140, 149, 84],
	[272, 767, 240, 97, 92], [-19, 819, 108, 68, 42], [-718, 610, 151, 85, 69],
	[-996, -300, 172, 242, 113], [15, -1030, 322, 99, 96],
]

var _geometry: MeshKit
var shoals := Image.create_empty(384, 384, false, Image.FORMAT_RG8)
var palms := Palms.new()
var rng := RandomNumberGenerator.new()
var noise := FastNoiseLite.new()
var ground := ShaderMaterial.new()
var crowns := SphereMesh.new()


func build(kit: MeshKit, quality: int, portals: Vector2, bridge: Vector2, sunlight: Vector3) -> void:
	_geometry = kit
	rng.seed = 71390
	noise.seed = 4811
	noise.frequency = 0.025
	noise.fractal_octaves = 3
	ground.shader = preload("res://world/tracks/solana_strait/coast_ground.gdshader")
	var grain := MeshKit.tiled_texture(GRAIN)
	ground.set_shader_parameter("grain", grain)
	_geometry.materials["coast"] = ground
	var surf := ShaderMaterial.new()
	surf.shader = preload("res://world/tracks/solana_strait/reef_surf.gdshader")
	surf.set_shader_parameter("grain", grain)
	_geometry.materials["surf"] = surf
	crowns.radius = 1.0
	crowns.height = 2.0
	crowns.radial_segments = 9
	crowns.rings = 4
	var leaves := ground.duplicate() as ShaderMaterial
	leaves.set_shader_parameter("treetops", true)
	crowns.material = leaves
	# The land rises over each tube mouth and tapers back under the water at its seaward end.
	var lap := _geometry.track.length
	_landfall(bridge.y - 52, lap + portals.x, false, bridge.y - 52, 1)
	_landfall(portals.x, 254, true, 254, -1)
	_landfall(447, portals.y, true, 447, 1)
	_landfall(portals.y, bridge.x + 53, false, bridge.x + 53, -1)
	for i in ISLANDS.size():
		_island(ISLANDS[i], i, quality)
	# Soft shadows on the sea remain visible from the opposite shore, beyond the shadow map.
	for s in range(int(bridge.x), int(bridge.y), 4):
		var deck := _geometry.point(s)
		_stamp(deck - sunlight * (deck.y / sunlight.y), 14, true)
	_roadside_palms(quality)
	_lighthouse(Vector3(455, _island_height(ISLANDS[5], 0, 0, 5), -187))
	_sailing_boat(Vector3(12, 0, -230), 0.65, 1.06, CORAL)
	_sailing_boat(Vector3(216, 0, -77), -0.55, 0.83, TEAL)
	_sailing_boat(Vector3(384, 0, 169), 1.1, 1.12, Color("#dfaa42"))
	_sailing_boat(Vector3(-228, 0, 260), -0.2, 0.95, CORAL)
	for s: float in [1872, 1924, 2042, 2125, 2174, 2251]:
		var side := 1.0 if int(s) % 2 == 0 else -1.0
		var at := _geometry.point(s, side * 17.2, -0.5)
		_bungalow(at, _geometry.frame(s), 0.86 + 0.19 * rng.randf())
	palms.flush(_geometry.track)


func _stamp(at: Vector3, reach: float, shadow := false) -> void:
	var pixels := shoals.get_width()
	var scale_factor := float(pixels) / 1800
	var center := Vector2(at.x, at.z) * scale_factor + Vector2.ONE * (0.5 * pixels)
	var r := reach * scale_factor
	for y in range(maxi(0, floori(center.y - r)), mini(pixels, ceili(center.y + r + 1))):
		for x in range(maxi(0, floori(center.x - r)), mini(pixels, ceili(center.x + r + 1))):
			var weight := 1.0 - smoothstep(0.05, 1.0, Vector2(x + 0.5, y + 0.5).distance_to(center) / r)
			var pixel := shoals.get_pixel(x, y)
			if shadow:
				pixel.g = maxf(pixel.g, weight)
			else:
				pixel.r = maxf(pixel.r, weight)
			shoals.set_pixel(x, y, pixel)


func _landfall(start: float, end: float, covered: bool, tip: float, direction: int) -> void:
	var count := ceili((end - start) / 4.8)
	for i in count:
		var a := lerpf(start, end, float(i) / count)
		var b := lerpf(start, end, float(i + 1) / count)
		for side: float in [-1, 1]:
			var row := _bank_row(a, side, covered, tip, direction)
			var next := _bank_row(b, side, covered, tip, direction)
			var inks := [MEADOW, MEADOW, Color("#8c994c"), ROCK, SAND, WET_SAND]
			for j in inks.size():
				var shade: Color = inks[j]
				shade = shade.darkened(0.07 + noise.get_noise_2d(row[j].x, row[j].z) * 0.11)
				_geometry.quad("coast", row[j], row[j + 1], next[j + 1], next[j], shade)
			if i % 3 == 0:
				_stamp(row[5], 43 + 8 * sin(a * 0.077))
			if row[5].y > 0 and next[5].y > 0:
				_surf(row[5], row[6], next[6], next[5])
		if covered:
			var left := _bank_row(a, -1, true, tip, direction)[0]
			var right := _bank_row(a, 1, true, tip, direction)[0]
			var left_b := _bank_row(b, -1, true, tip, direction)[0]
			var right_b := _bank_row(b, 1, true, tip, direction)[0]
			_geometry.quad("coast", left, right, right_b, left_b, MEADOW)
	# Close the end of the landscaped roof around the opening, with two wing walls.
	if covered:
		var s := end if direction > 0 else start
		var facing := _geometry.track.forward_at(s) * float(direction)
		for side: float in [-1, 1]:
			var row := _bank_row(s, side, true, tip, direction)
			for j in range(0, 5):
				var a := row[j]
				var b := row[j + 1]
				_geometry.quad("stone", a, b, Vector3(b.x, -0.8, b.z), Vector3(a.x, -0.8, a.z), WHITE, facing)


func _bank_row(s: float, side: float, covered: bool, tip: float, direction: int) -> PackedVector3Array:
	var phase := fposmod(s, _geometry.track.length)
	var p := _geometry.point(s)
	var land := smoothstep(0.0, 49.0, (s - tip) * direction)
	var top := p.y + 8.74 if covered else p.y - 0.18
	top = lerpf(-3.0, top, land)
	var width := (32.0 + 4.3 * sin(phase * 0.037 + side) + 4.7 * sin(phase * 0.082 - side * 2.0)) * lerpf(0.58, 1.0, land)
	var offsets := [8.42, 12.3, 17.8, width * 0.75, width, width + 5, width + 11]
	var levels := [top, top - 0.05, top - 0.27, top * 0.70, 1.45, 0.46, -1.8]
	var row := PackedVector3Array()
	for j in offsets.size():
		var v := _geometry.point(s, side * float(offsets[j]))
		v.y = minf(levels[j], top + 0.4)
		row.append(v)
	return row


func _island_height(data: Array, u: float, v: float, index: int) -> float:
	var r := Vector2(u, v).length()
	var theta := atan2(v, u)
	var ripple := 1.0 + 0.065 * sin(theta * 3 + index) + 0.045 * cos(theta * 7 + index * 1.4)
	var rho := r / ripple
	if rho > 0.82:
		return lerpf(2.1, -2.6, (rho - 0.82) / 0.23)
	var n := noise.get_noise_2d((data[0] + u * data[2]) * 0.32, (data[1] + v * data[3]) * 0.32)
	var relief := pow(maxf(0.0, 1.0 - pow(rho / 0.82, 1.65)), 0.82)
	return 2.1 + float(data[4]) * relief * (0.83 + n * 0.23 + 0.18 * sin(u * 5 + v * 3 + index))


func _surf(inner: Vector3, outer: Vector3, next_outer: Vector3, next_inner: Vector3) -> void:
	inner.y = 0.08
	outer.y = 0.08
	next_outer.y = 0.08
	next_inner.y = 0.08
	_geometry.quad("surf", inner, outer, next_outer, next_inner, Color.WHITE)


func _island_point(data: Array, index: int, angle: float, radius: float) -> Vector3:
	var rim := 1.0 + 0.065 * sin(angle * 3 + index) + 0.045 * cos(angle * 7 + index * 1.4)
	var u := cos(angle) * radius * rim
	var v := sin(angle) * radius * rim
	return Vector3(data[0] + u * data[2], _island_height(data, u, v, index), data[1] + v * data[3])


func _island(data: Array, index: int, quality: int) -> void:
	var segments := 64 if quality > 0 else 40
	var rings := [0.0, 0.07, 0.14, 0.21, 0.28, 0.35, 0.42, 0.49, 0.56, 0.63, 0.70, 0.76, 0.82, 0.87, 0.94, 1.06]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_material(ground)
	for j in rings.size():
		for i in segments:
			var angle := float(i) * TAU / segments
			var a := _island_point(data, index, angle, rings[j])
			var u: float = (a.x - data[0]) / data[2]
			var v: float = (a.z - data[1]) / data[3]
			var dx := _island_height(data, u - 1.5 / data[2], v, index) - _island_height(data, u + 1.5 / data[2], v, index)
			var dz := _island_height(data, u, v - 1.5 / data[3], index) - _island_height(data, u, v + 1.5 / data[3], index)
			var normal := Vector3(dx, 3, dz).normalized()
			var n := noise.get_noise_2d(a.x, a.z)
			var forest := JUNGLE.lerp(MEADOW, clampf(0.27 + 0.66 * n, 0.0, 1.0))
			forest = forest.lerp(ROCK, (1 - smoothstep(0.52, 0.83, normal.y)) * 0.84)
			var tone := WET_SAND.lerp(SAND, smoothstep(-0.5, 1.25, a.y))
			tone = tone.lerp(forest, smoothstep(1.3, 3.0 + n * 1.2, a.y))
			st.set_normal(normal)
			st.set_color(tone)
			st.add_vertex(a)
			if j == 13 and i % 3 == 0:
				_stamp(a, minf(76.0, 27.0 + float(data[2]) * 0.41))
	for j in rings.size() - 1:
		for i in segments:
			var a := j * segments + i
			var b := j * segments + (i + 1) % segments
			var c := b + segments
			var d := a + segments
			for idx: int in [a, d, c]:
				st.add_index(idx)
			if j > 0:
				for idx: int in [a, c, b]:
					st.add_index(idx)
	for i in segments:
		var a := i * TAU / segments
		var b := (i + 1) * TAU / segments
		_surf(_island_point(data, index, a, 0.92), _island_point(data, index, a, 1.12),
			_island_point(data, index, b, 1.12), _island_point(data, index, b, 0.92))
	var island := MeshInstance3D.new()
	island.mesh = st.commit()
	_geometry.track.add_child(island)
	_woodland(data, index, quality)
	if index > 11:
		return
	for i in range(12 if quality > 0 else 7):
		var a := rng.randf() * TAU
		var p := _island_point(data, index, a, rng.randf_range(0.40, 0.79))
		palms.plant(p - Vector3.UP * 0.5, rng.randf_range(6.2, 12.0), rng.randf() * TAU)


func _woodland(data: Array, index: int, quality: int) -> void:
	var canopy := MultiMesh.new()
	canopy.transform_format = MultiMesh.TRANSFORM_3D
	canopy.use_colors = true
	canopy.mesh = crowns
	canopy.instance_count = clampi(int(data[2] * data[3] * (0.041 if quality > 0 else 0.022)), 8, 520)
	for i in canopy.instance_count:
		var a := rng.randf() * TAU
		var p := _island_point(data, index, a, 0.82 * sqrt(rng.randf()))
		var radius := rng.randf_range(2.8, 5.8) * (1.20 if index > 11 else 0.88)
		var dims := Vector3(radius, radius * rng.randf_range(0.52, 0.82), radius * rng.randf_range(0.72, 1.36))
		var basis := Basis(Vector3.UP, a).scaled_local(dims)
		canopy.set_instance_transform(i, Transform3D(basis, p - Vector3.UP * radius * 0.05))
		canopy.set_instance_color(i, Color("#335f4c").lerp(Color("#778b50"), rng.randf_range(0.0, 0.76)))
	var thicket := MultiMeshInstance3D.new()
	thicket.multimesh = canopy
	_geometry.track.add_child(thicket)


func _roadside_palms(quality: int) -> void:
	for interval: Vector2 in [Vector2(1809, _geometry.track.length + 91.0), Vector2(604, 638)]:
		var s := interval.x
		while s < interval.y:
			var side := -1.0 if rng.randf() > 0.50 else 1.0
			var across := rng.randf_range(12.8, 16.8)
			palms.plant(_geometry.point(s, side * across, -0.53), rng.randf_range(8.0, 14.1), rng.randf() * TAU)
			if rng.randf() < 0.63:
				palms.plant(_geometry.point(s + 4.4, side * (across + 1.4), -0.6), rng.randf_range(5.9, 9.2), rng.randf() * TAU)
			s += rng.randf_range(7.7, 15.0) * (1.0 if quality > 0 else 1.45)


func _lighthouse(base: Vector3) -> void:
	for i in 6:
		var width := 5.2 - i * 0.41
		_geometry.beam(base + Vector3.UP * i * 3.1, base + Vector3.UP * (i + 1) * 3.1,
			width, width, WHITE if i % 2 == 0 else CORAL, Vector3.RIGHT, "stone", true)
	_geometry.beam(base + Vector3.UP * 18.5, base + Vector3.UP * 19.1, 4.4, 4.4, TEAL, Vector3.RIGHT, "metal", true)
	_geometry.beam(base + Vector3.UP * 19.1, base + Vector3.UP * 21.4, 2.6, 2.6, Color("#e9dc9f"), Vector3.RIGHT, "lamp", true)
	_geometry.beam(base + Vector3.UP * 21.4, base + Vector3.UP * 22.2, 3.7, 3.7, CORAL, Vector3.RIGHT, "metal", true)
	_geometry.beam(base + Vector3.UP * 22.2, base + Vector3.UP * 24.2, 0.16, 0.16, TEAL)


func _bungalow(at: Vector3, frame: Basis, size: float) -> void:
	_geometry.box(at + Vector3.UP * (1.75 * size), Vector3(6.4, 3.5, 4.3) * size, WHITE, frame)
	var ridge := at + Vector3.UP * (4.75 * size)
	for side: float in [-1, 1]:
		var eave := at + (Vector3.UP * 3.22 + frame.z * (2.96 * side)) * size
		_geometry.quad("leaf", ridge - frame.x * 4.2 * size, ridge + frame.x * 4.2 * size,
			eave + frame.x * 4.2 * size, eave - frame.x * 4.2 * size, TEAL)
		for x: float in [-1.8, 1.8]:
			_geometry.box(at + (Vector3.UP * 1.9 + frame.z * side * 2.18 + frame.x * x) * size,
				Vector3(1.3, 1.4, 0.13) * size, Color("#476975"), frame)


func _sailing_boat(at: Vector3, angle: float, size: float, ink: Color) -> void:
	var frame := Basis(Vector3.UP, angle)
	var bow := at - frame.z * 5.6 * size + Vector3.UP * 0.96 * size
	var stern := at + frame.z * 4.0 * size + Vector3.UP * 0.80 * size
	for side: float in [-1, 1]:
		var beam := at + frame.x * 1.55 * side * size + Vector3.UP * 0.9 * size
		var corner := stern + frame.x * 1.19 * side * size
		_geometry.quad("stone", bow, beam, corner, stern, WHITE)
		_geometry.tri("metal", bow, at - Vector3.UP * 0.28, beam, ink, frame.x * side)
		_geometry.quad("metal", beam, at - Vector3.UP * 0.28, stern - Vector3.UP, corner, ink, frame.x * side)
	var mast := at + Vector3.UP * 1.0
	_geometry.beam(mast, mast + Vector3.UP * 11.4 * size, 0.14, 0.14, WHITE)
	var head := mast + Vector3.UP * 10.9 * size
	var foot := mast + Vector3.UP * 1.1 * size
	var clew := foot + (frame.z * 4.2 + frame.x * 1.1) * size
	var belly := head.lerp(clew, 0.60) + frame.x * 0.46 * size
	_geometry.tri("leaf", head, foot, belly, WHITE, frame.x)
	_geometry.tri("leaf", belly, foot, clew, ink, frame.x)
	_geometry.tri("leaf", head - Vector3.UP * 1.7 * size, foot - frame.z * 0.27, bow + Vector3.UP, WHITE, frame.x)
