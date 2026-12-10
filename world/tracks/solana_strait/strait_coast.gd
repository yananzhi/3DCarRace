extends RefCounted

const MeshKit := preload("res://world/tracks/solana_strait/strait_mesh.gd")
const Mainland := preload("res://world/tracks/solana_strait/strait_mainland.gd")
const Layout := preload("res://world/tracks/solana_strait/strait_layout.gd")
const Headland := preload("res://world/tracks/solana_strait/strait_headland.gd")
const Rocks := preload("res://world/tracks/solana_strait/strait_breakers.gd")
const Woodland := preload("res://world/tracks/solana_strait/strait_woodland.gd")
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
	[-326, -235, 84, 28, 26], [-196, 31, 62, 19, 5], [63, 59, 104, 33, 27],
	[158, 94, 31, 17, 7], [-522, 118, 46, 21, 7], [255, -357, 88, 39, 31],
	[355, -395, 39, 15, 11], [1206, 625, 102, 42, 31], [1378, -616, 77, 42, 26],
	[-307, 304, 95, 52, 40], [-509, -395, 74, 37, 26], [1754, 91, 41, 29, 16],
	[-246, -785, 197, 70, 84], [131, -856, 161, 73, 103], [486, -727, 101, 45, 49],
	[955, -945, 144, 95, 90], [1927, -399, 158, 80, 70], [432, 769, 234, 94, 97],
	[-96, 827, 124, 54, 44], [-808, 629, 158, 83, 73],
]

var _geometry: MeshKit
var shoals := Image.create_empty(760, 520, false, Image.FORMAT_RGB8)
var palms := Palms.new()
var rng := RandomNumberGenerator.new()
var noise := FastNoiseLite.new()
var ground := ShaderMaterial.new()
var islet_surface := ShaderMaterial.new()
var woods := Woodland.new()
var rocks := Rocks.new()


func build(kit: MeshKit, quality: int, portals: Vector2, outbound: Vector2, inbound: Vector2, sunlight: Vector3) -> void:
	_geometry = kit
	rng.seed = 71390
	noise.seed = 4811
	noise.frequency = 0.025
	noise.fractal_octaves = 3
	ground.shader = preload("res://world/tracks/solana_strait/coast_ground.gdshader")
	var grain := MeshKit.tiled_texture(GRAIN)
	ground.set_shader_parameter("grain", grain)
	_geometry.materials["coast"] = ground
	var rock := ShaderMaterial.new()
	rock.shader = preload("res://world/tracks/solana_strait/tidal_rock.gdshader")
	var cliff_texture := MeshKit.tiled_texture(preload("res://world/tracks/solana_strait/cliff_face.jpg"))
	rock.set_shader_parameter("rock_face", cliff_texture)
	rock.set_shader_parameter("grain", grain)
	_geometry.materials["rock"] = rock
	islet_surface.shader = preload("res://world/tracks/solana_strait/islet_shore.gdshader")
	islet_surface.set_shader_parameter("rock_face", cliff_texture)
	islet_surface.set_shader_parameter("grain", grain)
	var mountain := ShaderMaterial.new()
	mountain.shader = preload("res://world/tracks/solana_strait/island_massif.gdshader")
	mountain.set_shader_parameter("grain", grain)
	mountain.set_shader_parameter("rock_face", cliff_texture)
	_geometry.materials["mountain"] = mountain
	var surf := ShaderMaterial.new()
	surf.shader = preload("res://world/tracks/solana_strait/reef_surf.gdshader")
	surf.set_shader_parameter("grain", grain)
	_geometry.materials["surf"] = surf
	Mainland.new().build(kit, portals, outbound, inbound, quality, palms, woods, _bungalow, _stamp)
	_mask_bore(portals)
	Headland.new().build(kit, Vector2(outbound.y, inbound.x), quality, rocks, palms, woods, _stamp)
	for i in ISLANDS.size():
		_island(ISLANDS[i], i, quality)
	for s in range(0, int(Layout.SPAN), 4):
		var deck := Layout.on_bridge(s)
		_stamp(deck - sunlight * (deck.y / sunlight.y), 24, true)
	_lighthouse(Vector3(ISLANDS[5][0], _island_height(ISLANDS[5], 0, 0, 5), ISLANDS[5][1]))
	var keeper := _island_point(ISLANDS[5], 5, -1.4, 0.31)
	_bungalow(keeper - Vector3.UP * 0.3, Basis(Vector3.UP, 0.28), 0.89)
	var beach := _island_point(ISLANDS[5], 5, -1.5, 0.95)
	var pier := Vector3(beach.x, 1.24, beach.z - 7)
	_geometry.box(pier, Vector3(2.15, 0.32, 19), Color("#9b8565"))
	for z: float in [-8, -3, 3, 8]:
		for x: float in [-0.89, 0.89]:
			var post := pier + Vector3(x, 0, z)
			_geometry.beam(post - Vector3.UP * 3.2, post + Vector3.UP * 0.61, 0.24, 0.24, Color("#64594a"))
	_sailing_boat(Vector3(-118, 0, -2), 0.65, 1.06, CORAL)
	_sailing_boat(Vector3(164, 0, -285), -0.55, 0.83, TEAL)
	_sailing_boat(Vector3(970, 0, 415), 1.1, 1.12, Color("#dfaa42"))
	_sailing_boat(Vector3(-719, 0, 139), -0.2, 0.95, CORAL)
	palms.flush(_geometry.track)
	woods.flush(_geometry.track)


func _stamp(at: Vector3, reach: float, shadow := false) -> void:
	var pixels := shoals.get_width()
	var scale_factor := float(pixels) / Layout.CHART_SIZE.x
	var center := (Vector2(at.x, at.z) - Layout.CHART_CENTER) * scale_factor + Vector2(shoals.get_size()) * 0.5
	var r := reach * scale_factor
	for y in range(maxi(0, floori(center.y - r)), mini(shoals.get_height(), ceili(center.y + r + 1))):
		for x in range(maxi(0, floori(center.x - r)), mini(pixels, ceili(center.x + r + 1))):
			var weight := 1.0 - smoothstep(0.05, 1.0, Vector2(x + 0.5, y + 0.5).distance_to(center) / r)
			var pixel := shoals.get_pixel(x, y)
			if shadow:
				pixel.g = maxf(pixel.g, weight)
			else:
				pixel.r = maxf(pixel.r, weight)
			shoals.set_pixel(x, y, pixel)


func _mask_bore(portals: Vector2) -> void:
	# Blue marks the dry width at the two sea-level crossings. A fully submerged roof
	# still has sea above it. The margin includes the chart's five-metre filter footprint.
	var texels_per_metre := Vector2(shoals.get_size()) / Layout.CHART_SIZE
	var origin := Vector2(shoals.get_size()) * 0.5
	var count := ceili((portals.y - portals.x) / 2.5)
	for i in range(count + 1):
		var p := _geometry.point(lerpf(portals.x, portals.y, float(i) / count))
		if p.y > 1.5 or p.y + Layout.TUNNEL_COVER_HEIGHT < -0.5:
			continue
		var center := (Vector2(p.x, p.z) - Layout.CHART_CENTER) * texels_per_metre + origin
		var radius := Layout.TUNNEL_HALF * texels_per_metre.x + 1.4
		for y in range(maxi(0, floori(center.y-radius)), mini(shoals.get_height(), ceili(center.y+radius+1))):
			for x in range(maxi(0, floori(center.x-radius)), mini(shoals.get_width(), ceili(center.x+radius+1))):
				if Vector2(x + 0.5, y + 0.5).distance_squared_to(center) > radius * radius:
					continue
				var pixel := shoals.get_pixel(x,y)
				pixel.b = 1.0
				shoals.set_pixel(x,y,pixel)


func _outline(angle: float, index: int) -> float:
	var bend := 0.22 * sin(angle * 2.0 + index * 1.71) + 0.12 * cos(angle * 3.0 - index)
	var coves := 0.08 * sin(angle * 5.0 + index) + 0.044 * cos(angle * 9.0 + index * 1.4)
	var spit := 0.62 * pow(maxf(0.0, cos(angle - 0.58)), 8.0) if index % 3 == 1 else 0.0
	return 1.0 + bend + coves + spit


func _island_height(data: Array, u: float, v: float, index: int) -> float:
	var r := Vector2(u, v).length()
	var theta := atan2(v, u)
	var ripple := _outline(theta, index)
	var rho := r / ripple
	var windward := smoothstep(-0.55, 0.60, cos(theta - 0.73 * index))
	var n := noise.get_noise_2d(data[0] + u * data[2], data[1] + v * data[3])
	var steep := windward * (0.22 if index % 3 == 1 else 0.86)
	var table := 1.0 - smoothstep(0.82, 0.96, rho)
	var slope := pow(maxf(0.0, 1.0 - rho), 1.18)
	var spine := 0.48 + 0.37 * exp(-pow((v - 0.20 * sin(u * 5.1 + index)) * 3.2, 2))
	var crests := 0.91 + 0.23 * sin(u * 7.4 + index) + n * 0.30
	var hills := float(data[4]) * spine * crests * lerpf(slope, table, steep)
	if index % 3 == 1:
		hills *= 1.0 - 0.95 * smoothstep(0.35, 0.85, u)
	return hills + lerpf(1.7, -3.1, smoothstep(0.85, 1.06, rho))


func _surf(inner: Vector3, outer: Vector3, next_outer: Vector3, next_inner: Vector3) -> void:
	inner.y = 0.08
	outer.y = 0.08
	next_outer.y = 0.08
	next_inner.y = 0.08
	_geometry.quad("surf", inner, outer, next_outer, next_inner, Color.WHITE)


func _island_point(data: Array, index: int, angle: float, radius: float) -> Vector3:
	var rim := _outline(angle, index)
	var u := cos(angle) * radius * rim
	var v := sin(angle) * radius * rim
	return Vector3(data[0] + u * data[2], _island_height(data, u, v, index), data[1] + v * data[3])


func _island(data: Array, index: int, quality: int) -> void:
	var segments := 84 if quality > 0 else 56
	var rings := [0.0, 0.07, 0.14, 0.21, 0.28, 0.35, 0.42, 0.49, 0.56, 0.63, 0.70, 0.76, 0.82, 0.87, 0.94, 1.06]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_material(islet_surface)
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
			var forest := JUNGLE.lerp(MEADOW, clampf(0.37 + 0.66 * n, 0.0, 1.0))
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
		if index % 3 != 1 or cos(a - index * 0.73) > 0.25:
			continue
		_surf(_island_point(data, index, a, 0.92), _island_point(data, index, a, 1.12),
			_island_point(data, index, b, 1.12), _island_point(data, index, b, 0.92))
	var island := MeshInstance3D.new()
	island.mesh = st.commit()
	_geometry.track.add_child(island)
	_woodland(data, index, quality)
	if index > 11:
		return
	if index == 0 or index == 8:
		var point := _island_point(data, index, 0.72, 1.26)
		point.y = 0
		var axis := Vector3(0.95, 0, 0.31).normalized()
		rocks.sea_arch(_geometry, point, axis, 1.20 if index == 0 else 0.87)
	elif index == 2 or index == 6:
		for tooth in 3:
			var point := _island_point(data, index, 2.86 + tooth * 0.13, 1.13 + tooth * 0.26)
			point.y = 0
			rocks.rock(_geometry, point, Vector3.BACK, 7 - tooth * 0.9, 5.2, 22 - tooth * 4.7)
			_stamp(point, 22)
	var bearing := index * 0.73
	for j in 12:
		var theta := bearing + (j - 5.5) * 0.125
		var foot := _island_point(data, index, theta, 0.95 + 0.09 * sin(j * 2.7))
		foot.y = -0.4
		var out := Vector3(cos(theta), 0, sin(theta))
		var radius := 2.8 + 2.4 * (1.0 + sin(j * 2.1 + index))
		rocks.rock(_geometry, foot, out, radius * 1.3, radius * 0.76, radius * (1.18 if index % 3 == 1 else 1.92))
	for i in range(12 if quality > 0 else 7):
		var a := rng.randf() * TAU
		var p := _island_point(data, index, a, rng.randf_range(0.40, 0.79))
		palms.plant(p - Vector3.UP * 0.5, rng.randf_range(6.2, 12.0), rng.randf() * TAU)


func _woodland(data: Array, index: int, quality: int) -> void:
	if index > 11:
		return
	var groves := clampi(int(data[2] * data[3] * (0.0045 if quality > 0 else 0.0028)), 4, 24)
	for i in groves:
		var angle := rng.randf() * TAU
		if cos(angle - index * 0.73) > 0.70:
			continue
		var core := _island_point(data, index, angle, rng.randf_range(0.18, 0.74))
		for j in rng.randi_range(3, 6):
			var q := core + Vector3(rng.randf_range(-6.0, 6.0), 0, rng.randf_range(-4.0, 4.0))
			q.y = _island_height(data, (q.x - data[0]) / data[2], (q.z - data[1]) / data[3], index)
			if q.y > 2.8:
				woods.plant(q - Vector3.UP * 0.15, rng.randf_range(4.6, 9.4), rng.randf() * TAU)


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
