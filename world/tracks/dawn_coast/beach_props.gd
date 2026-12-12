extends RefCounted

const MeshKit := preload("res://world/tracks/solana_strait/strait_mesh.gd")
const SIGN_FONT := preload("res://art/fonts/BarlowCondensed-BoldItalic.ttf")

const WOOD := "beach_timber"
const GLAZING := "beach_glazing"
const GRASS := "surf_beach_grass"
const TIMBER := Color("#a99171")
const END_GRAIN := Color("#7b654e")
const TRIM := Color("#e0d9c1")
const CEDAR := Color("#b5a083")
const SEAFOAM := Color("#79a9a0")
const ROOF := Color("#a34e39")
const SIGNAL := Color("#e05a43")
const ENAMEL := Color("#f0e8d5")
const SIGN_BLUE := Color("#254c59")

var _kit: MeshKit
var _ground: Callable
var _quality: int
var _frame: Transform3D
var _rng := RandomNumberGenerator.new()


func build(track: RaceTrack, quality: int, ground: Callable) -> void:
	_kit = MeshKit.new(track)
	_ground = ground
	_quality = quality
	_rng.seed = 741087
	_kit.materials[WOOD] = _beach_material(0.89)
	_kit.materials[GLAZING] = _beach_material(0.27)
	var dune_material := _beach_material(1.0)
	dune_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	_kit.materials[GRASS] = dune_material

	if _find_site(0.053, 29.0, Rect2(-3.0, -2.6, 6.0, 7.8), 2.1, 0.70):
		_lifeguard_tower()
	if _find_site(0.167, 37.0, Rect2(-5.0, -3.6, 10.0, 7.0), 1.5, 0.48):
		_boat_yard()
	if _find_site(0.258, 24.0, Rect2(-6.1, -4.7, 11.6, 7.9), 2.6, 0.30):
		_beach_access()
	_kit.flush()


func _beach_material(roughness: float) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	material.vertex_color_is_srgb = true
	material.roughness = roughness
	return material


func _find_site(lap_fraction: float, setback: float, footprint: Rect2,
		max_relief: float, approach_angle: float) -> bool:
	# Use a few nearby plots if the nominal footprint straddles the surf or an abrupt dune.
	var track := _kit.track
	for along: float in [0.0, -9.0, 12.0, -22.0, 27.0]:
		var station := track.length * lap_fraction + along
		var road := track.position_at(station)
		var forward := track.forward_at(station)
		var right := forward.cross(Vector3.UP)
		var front := (right - forward * approach_angle).normalized()
		var basis := Basis(Vector3.UP.cross(front), Vector3.UP, front)
		for offset: float in [0.0, 4.0, -4.0, 8.0, -8.0, 13.0, -13.0]:
			var distance := setback + offset
			if distance < 17.0 or distance > 55.0:
				continue
			var center := road - right * distance
			center.y = _height(center)
			var lowest := INF
			var highest := -INF
			for u: float in [0.0, 0.5, 1.0]:
				for v: float in [0.0, 0.5, 1.0]:
					var sample := footprint.position + footprint.size * Vector2(u, v)
					var at := center + basis * Vector3(sample.x, 0.0, sample.y)
					at.y = _height(at)
					var road_at := track.project(at, station)
					var road_edge := track.half_width_at(road_at.x) + track.shoulder_width_at(road_at.x)
					lowest = minf(lowest, at.y)
					highest = maxf(highest, at.y)
					if road_at.y > -road_edge - 4.0:
						lowest = -INF
			if lowest > 1.04 and highest < road.y - 0.6 and highest - lowest <= max_relief:
				_frame = Transform3D(basis, center)
				return true
	return false


func _height(at: Vector3) -> float:
	return _ground.call(at.x, at.z)


func _sand(x: float, z: float) -> float:
	return _height(_frame * Vector3(x, 0.0, z)) - _frame.origin.y


func _box(at: Vector3, size: Vector3, tint: Color, basis := Basis.IDENTITY, group := WOOD) -> void:
	_kit.box(_frame * at, size, tint, _frame.basis * basis, group)


func _beam(a: Vector3, b: Vector3, width: float, depth: float, tint: Color,
		side := Vector3.RIGHT, rounded := false) -> void:
	_kit.beam(_frame * a, _frame * b, width, depth, tint, _frame.basis * side, WOOD, rounded)


func _quad(group: String, a: Vector3, b: Vector3, c: Vector3, d: Vector3, tint: Color,
		outward: Vector3) -> void:
	_kit.quad(group, _frame * a, _frame * b, _frame * c, _frame * d, tint, _frame.basis * outward)


func _sign(message: String, at: Vector3, width: float, height: float) -> void:
	_box(at, Vector3(width + 0.05, height + 0.05, 0.052), TRIM)
	_box(at + Vector3.BACK * 0.028, Vector3(width, height, 0.018), SIGN_BLUE)
	var label := Label3D.new()
	label.name = message.to_pascal_case()
	label.text = message
	label.font = SIGN_FONT
	label.font_size = 64
	label.outline_size = 0
	label.pixel_size = height * 0.79 / 64.0
	label.modulate = ENAMEL
	label.double_sided = false
	label.transform = _frame * Transform3D(Basis.IDENTITY, at + Vector3.BACK * 0.041)
	_kit.track.add_child(label)


func _lifeguard_tower() -> void:
	var deck := -INF
	for x: float in [-2.44, 0.0, 2.44]:
		for z: float in [-1.72, 0.0, 2.12]:
			deck = maxf(deck, _sand(x, z) + 1.32)
	for x: float in [-2.32, 2.32]:
		for z: float in [-1.58, 2.00]:
			var foot := Vector3(x, _sand(x, z) - 0.23, z)
			var head := Vector3(x, deck - 0.09, z)
			_beam(foot, head, 0.22, 0.22, END_GRAIN)
			_beam(head - Vector3.UP * 0.71, head - Vector3(signf(x) * 0.92, 0.0, 0.0),
				0.12, 0.13, TIMBER)
			_beam(head - Vector3.UP * 0.71, head - Vector3(0.0, 0.0, signf(z) * 0.81),
				0.12, 0.13, TIMBER)
		_box(Vector3(x, deck - 0.20, 0.25), Vector3(0.22, 0.22, 4.32), END_GRAIN)
	for i in 24:
		var tone := CEDAR.lerp(END_GRAIN, _rng.randf_range(0.02, 0.23))
		_box(Vector3(0.0, deck - 0.052, -1.85 + i * 0.181), Vector3(5.22, 0.104, 0.175), tone)

	# The porch rails stop at the stair opening.
	_railing(Vector3(-2.48, deck, -1.82), Vector3(-2.48, deck, 2.35), 6)
	_railing(Vector3(2.48, deck, -1.82), Vector3(2.48, deck, 2.35), 6)
	_railing(Vector3(-2.48, deck, 2.35), Vector3(0.82, deck, 2.35), 5)
	_railing(Vector3(2.12, deck, 2.35), Vector3(2.48, deck, 2.35), 1)
	_railing(Vector3(-2.48, deck, -1.82), Vector3(2.48, deck, -1.82), 7)
	_stairs(deck)
	_cabin(deck)
	_life_ring(Vector3(-1.58, deck + 0.64, 2.42))

	# A flag on the seawards corner identifies the patrol station from the beach.
	var pole_x := -2.36
	_beam(Vector3(pole_x, deck + 0.12, -1.55), Vector3(pole_x, deck + 3.29, -1.55),
		0.048, 0.048, TRIM, Vector3.RIGHT, true)
	var flag_a := Vector3(pole_x, deck + 3.19, -1.55)
	var flag_b := flag_a + Vector3(-0.42, -0.045, -0.11)
	var flag_c := flag_b + Vector3(-0.44, -0.064, 0.15)
	_quad(WOOD, flag_a, flag_b, flag_b - Vector3.UP * 0.31, flag_a - Vector3.UP * 0.32, SIGNAL, Vector3.BACK)
	_quad(WOOD, flag_b, flag_c, flag_c - Vector3.UP * 0.27, flag_b - Vector3.UP * 0.31, SIGNAL.darkened(0.08), Vector3.BACK)
	_quad(WOOD, flag_a, flag_b, flag_b - Vector3.UP * 0.31, flag_a - Vector3.UP * 0.32, SIGNAL, Vector3.FORWARD)
	_quad(WOOD, flag_b, flag_c, flag_c - Vector3.UP * 0.27, flag_b - Vector3.UP * 0.31, SIGNAL.darkened(0.08), Vector3.FORWARD)


func _railing(a: Vector3, b: Vector3, bays: int) -> void:
	_beam(a + Vector3.UP, b + Vector3.UP, 0.09, 0.11, TRIM)
	_beam(a + Vector3.UP * 0.53, b + Vector3.UP * 0.53, 0.078, 0.074, TRIM)
	for i in bays + 1:
		var base := a.lerp(b, float(i) / bays)
		_beam(base, base + Vector3.UP * 1.02, 0.095, 0.095, TRIM)


func _stairs(deck: float) -> void:
	var x := 1.47
	var upper_z := 2.41
	var lower_z := 4.95
	var landing := maxf(_sand(x - 0.54, lower_z), _sand(x + 0.54, lower_z))
	var count := maxi(4, ceili((deck - landing) / 0.173))
	var run := (lower_z - upper_z) / count
	for i in count:
		var top := lerpf(deck, landing + 0.035, float(i + 1) / count)
		_box(Vector3(x, top - 0.05, upper_z + run * (i + 0.5)), Vector3(1.21, 0.10, run + 0.034),
			CEDAR.lerp(TIMBER, float(i % 3) * 0.34))
	for side: float in [-1.0, 1.0]:
		var rail_x := x + 0.60 * side
		var bottom := Vector3(rail_x, landing, lower_z)
		var top := Vector3(rail_x, deck, upper_z)
		_beam(bottom - Vector3.UP * 0.12, top - Vector3.UP * 0.14, 0.12, 0.18, END_GRAIN)
		for fraction: float in [0.0, 0.5, 1.0]:
			var foot := top.lerp(bottom, fraction)
			_beam(foot - Vector3.UP * 0.12, foot + Vector3.UP * 0.95, 0.09, 0.09, TRIM)
		_beam(bottom + Vector3.UP * 0.95, top + Vector3.UP * 0.95, 0.10, 0.10, TRIM)


func _cabin(deck: float) -> void:
	var width := 3.73
	var depth := 2.62
	var center_z := -0.36
	var eaves := deck + 2.36
	var peak := deck + 3.23
	for sign_x: float in [-1.0, 1.0]:
		for sign_z: float in [-1.0, 1.0]:
			_box(Vector3(width * sign_x * 0.5, deck + 1.21, center_z + depth * sign_z * 0.5),
				Vector3(0.13, 2.42, 0.13), TRIM)

	# Stacked weatherboards wrap around the darker window band.
	for i in 10:
		var y := deck + 0.065 + i * 0.111
		var paint := SEAFOAM.lerp(TRIM, float(i % 4) * 0.055)
		for sign_x: float in [-1.0, 1.0]:
			_box(Vector3(sign_x * width * 0.5, y, center_z), Vector3(0.108, 0.106, depth), paint)
		_box(Vector3(0.0, y, center_z - depth * 0.5), Vector3(width, 0.106, 0.108), paint)
		_box(Vector3(-0.54, y, center_z + depth * 0.5), Vector3(2.66, 0.106, 0.108), paint)
	for side: float in [-1.0, 1.0]:
		_window(Vector3(width * side * 0.5, deck + 1.58, center_z), depth - 0.16, 0.91,
			Vector3.FORWARD * side, 3)
		_box(Vector3(width * side * 0.5, eaves - 0.15, center_z), Vector3(0.115, 0.32, depth), TRIM)
	_window(Vector3(0.0, deck + 1.58, center_z - depth * 0.5), width - 0.15, 0.91, Vector3.LEFT, 4)
	_window(Vector3(-0.55, deck + 1.58, center_z + depth * 0.5), 2.62, 0.91, Vector3.RIGHT, 3)
	_box(Vector3(1.31, deck + 1.04, 0.96), Vector3(0.99, 2.08, 0.10), TRIM)
	_box(Vector3(1.31, deck + 1.04, 1.018), Vector3(0.79, 1.93, 0.055), SEAFOAM.darkened(0.15))
	_window(Vector3(1.31, deck + 1.58, 1.052), 0.62, 0.72, Vector3.RIGHT, 1)
	_box(Vector3(1.05, deck + 1.00, 1.059), Vector3(0.09, 0.036, 0.065), END_GRAIN)
	for z: float in [0.95, -1.67]:
		_box(Vector3(0.0, eaves - 0.15, z), Vector3(width, 0.32, 0.115), TRIM)
		_kit.tri(WOOD, _frame * Vector3(-width * 0.5, eaves, z),
			_frame * Vector3(width * 0.5, eaves, z), _frame * Vector3(0, peak - 0.08, z),
			TRIM, _frame.basis.z * signf(z))
	_sign("LIFEGUARD", Vector3(-0.41, eaves - 0.145, 1.037), 1.39, 0.245)
	_roof(eaves, peak)


func _window(at: Vector3, width: float, height: float, across: Vector3, panes: int) -> void:
	var outward := across.cross(Vector3.UP)
	var basis := Basis(across, Vector3.UP, outward)
	_box(at, Vector3(width, height, 0.102), TRIM, basis)
	for i in panes:
		var span := width / panes
		var center := at + across * (-width * 0.5 + span * (i + 0.5)) + outward * 0.057
		var pane_tint := Color("#4d7582").lerp(Color("#638991"), float(i % 3) * 0.33)
		_box(center, Vector3(span - 0.052, height - 0.100, 0.025), pane_tint, basis, GLAZING)
		var x := across * (span - 0.062) * 0.5
		var upper := center + Vector3.UP * (height - 0.10) * 0.48 + outward * 0.014
		_quad(GLAZING, upper - x, upper + x, upper + x - Vector3.UP * height * 0.36,
			upper - x - Vector3.UP * height * 0.50, pane_tint.lightened(0.17), outward)
	_box(at + outward * 0.053 - Vector3.UP * height * 0.5,
		Vector3(width + 0.08, 0.07, 0.17), TRIM, basis)


func _roof(eaves: float, peak: float) -> void:
	var front := 1.65
	var rear := -2.03
	var half := 2.22
	for side: float in [-1.0, 1.0]:
		var outer_x := half * side
		var normal := Vector3(side * (peak - eaves), half, 0.0).normalized()
		_quad(WOOD, Vector3(0, peak, rear), Vector3(outer_x, eaves, rear),
			Vector3(outer_x, eaves, front), Vector3(0, peak, front), ROOF, normal)
		_quad(WOOD, Vector3(0, peak, rear), Vector3(outer_x, eaves, rear),
			Vector3(outer_x, eaves, front), Vector3(0, peak, front), ROOF.darkened(0.18), -normal)
		for i in 12:
			var z := lerpf(rear + 0.05, front - 0.05, float(i) / 11.0)
			_beam(Vector3(0.015 * side, peak + 0.022, z), Vector3(outer_x, eaves + 0.022, z),
				0.031, 0.039, ROOF.lightened(0.15), Vector3.BACK)
		for z: float in [front, rear]:
			_beam(Vector3(0, peak - 0.057, z), Vector3(outer_x, eaves - 0.057, z),
				0.095, 0.137, TRIM, Vector3.BACK)
		_box(Vector3(outer_x, eaves - 0.07, (rear + front) * 0.5),
			Vector3(0.10, 0.14, front - rear), ROOF.darkened(0.17))
	_beam(Vector3(0, peak + 0.025, rear - 0.03), Vector3(0, peak + 0.025, front + 0.03),
		0.14, 0.075, ROOF.lightened(0.12))


func _life_ring(center: Vector3) -> void:
	for i in 24:
		var a := TAU * float(i) / 24.0
		var b := TAU * float(i + 1) / 24.0
		var tint := ENAMEL if i % 6 < 2 else SIGNAL
		for j in 6:
			var c := TAU * float(j) / 6.0
			var d := TAU * float(j + 1) / 6.0
			var normal := Vector3(cos((a + b) * 0.5) * cos((c + d) * 0.5),
				sin((a + b) * 0.5) * cos((c + d) * 0.5), sin((c + d) * 0.5))
			_quad(WOOD, center + _ring_point(a, c), center + _ring_point(b, c),
				center + _ring_point(b, d), center + _ring_point(a, d), tint, normal)


func _ring_point(a: float, b: float) -> Vector3:
	var r := 0.29 + 0.067 * cos(b)
	return Vector3(r * cos(a), r * sin(a), 0.055 * sin(b))


func _boat_yard() -> void:
	_skiff(Vector2(-2.12, 0.53), -0.46, Color("#609aa2"), false)
	_skiff(Vector2(1.66, -0.34), 0.72, Color("#ddbb74"), true)
	for at: Vector2 in [Vector2(-4.18, -1.67), Vector2(-3.60, 2.46), Vector2(3.69, -1.40),
			Vector2(3.92, -0.59), Vector2(3.42, 2.64), Vector2(1.50, 2.75)]:
		_grass_clump(at, 0.62)


func _skiff(at: Vector2, yaw: float, tint: Color, inverted: bool) -> void:
	var yard_frame := _frame
	_frame = yard_frame * Transform3D(Basis(Vector3.UP, yaw), Vector3(at.x, 0.0, at.y))
	var cradle_top := -INF
	for z: float in [-0.81, 0.91]:
		for x: float in [-0.66, 0.66]:
			cradle_top = maxf(cradle_top, _sand(x, z) + 0.20)
	for z: float in [-0.81, 0.91]:
		_box(Vector3(0, cradle_top - 0.058, z), Vector3(1.52, 0.116, 0.20), TIMBER)
		for x: float in [-0.62, 0.62]:
			_beam(Vector3(x, _sand(x, z) - 0.11, z), Vector3(x, cradle_top - 0.03, z),
				0.15, 0.16, END_GRAIN)
	_frame.origin.y += cradle_top
	if inverted:
		_frame = _frame * Transform3D(Basis(Vector3.BACK, PI), Vector3.UP * 0.40)
	_hull(tint, not inverted)
	_frame = yard_frame


func _hull(tint: Color, fitted: bool) -> void:
	# Each section gives the longitudinal station, half beam, and height of the gunwale.
	var sections: Array[Vector3] = [
		Vector3(-1.97, 0.039, 0.52), Vector3(-1.58, 0.38, 0.44),
		Vector3(-0.87, 0.64, 0.37), Vector3(0.02, 0.71, 0.33),
		Vector3(0.85, 0.67, 0.36), Vector3(1.61, 0.52, 0.42),
	]
	for i in sections.size() - 1:
		var a := sections[i]
		var b := sections[i + 1]
		for side: float in [-1.0, 1.0]:
			var rail_a := Vector3(a.y * side, a.z, a.x)
			var rail_b := Vector3(b.y * side, b.z, b.x)
			var chine_a := Vector3(a.y * 0.67 * side, 0.10 + (a.z - 0.33) * 0.76, a.x + 0.10)
			var chine_b := Vector3(b.y * 0.67 * side, 0.10 + (b.z - 0.33) * 0.76, b.x + 0.10)
			var keel_a := Vector3(0.0, chine_a.y - 0.093, chine_a.z)
			var keel_b := Vector3(0.0, chine_b.y - 0.093, chine_b.z)
			_quad(WOOD, rail_a, rail_b, chine_b, chine_a, tint, Vector3.RIGHT * side)
			_quad(WOOD, chine_a, chine_b, keel_b, keel_a, tint.darkened(0.18), Vector3.DOWN)
			_beam(rail_a, rail_b, 0.052, 0.041, ENAMEL, Vector3.UP)
			if fitted:
				_quad(WOOD, rail_a.lerp(chine_a, 0.08), rail_b.lerp(chine_b, 0.08),
					chine_b + Vector3.UP * 0.024, chine_a + Vector3.UP * 0.024,
					tint.lightened(0.24), Vector3.LEFT * side)
				_quad(WOOD, chine_a + Vector3.UP * 0.024, chine_b + Vector3.UP * 0.024,
					keel_b + Vector3.UP * 0.13, keel_a + Vector3.UP * 0.13, CEDAR, Vector3.UP)
	for i: int in [0, sections.size() - 1]:
		var end := sections[i]
		var cap := Vector3(0.0, end.z, end.x)
		var a := cap + Vector3.LEFT * end.y
		var b := cap + Vector3.RIGHT * end.y
		var lower := Vector3(0.0, 0.10 + (end.z - 0.33) * 0.76, end.x + 0.10)
		var c := lower + Vector3.RIGHT * end.y * 0.67
		var d := lower + Vector3.LEFT * end.y * 0.67
		var facing := Vector3.FORWARD if i == 0 else Vector3.BACK
		_quad(WOOD, a, b, c, d, tint.darkened(0.08), facing)
		_kit.tri(WOOD, _frame * d, _frame * c, _frame * (lower - Vector3.UP * 0.093),
			tint.darkened(0.17), _frame.basis * facing)
		_beam(a, b, 0.052, 0.041, ENAMEL, Vector3.UP)
	if fitted:
		for z: float in [-0.61, 0.58]:
			_box(Vector3(0.0, 0.24, z), Vector3(1.19, 0.048, 0.24), CEDAR)
		_beam(Vector3(-0.30, 0.31, -1.06), Vector3(0.28, 0.26, 1.28), 0.038, 0.038,
			TIMBER, Vector3.RIGHT, true)
		_box(Vector3(-0.24, 0.30, -0.83), Vector3(0.15, 0.027, 0.44),
			CEDAR, Basis(Vector3.UP, 0.24))


func _beach_access() -> void:
	_rope_wing([Vector2(-1.18, 2.57), Vector2(-1.06, 0.76), Vector2(-1.34, -0.91),
		Vector2(-1.47, -2.70), Vector2(-1.82, -4.40)])
	_rope_wing([Vector2(1.05, 2.25), Vector2(1.21, 0.88), Vector2(1.31, -1.01), Vector2(1.59, -2.96)])
	var sign_y := maxf(_sand(-2.62, 2.32), _sand(-2.03, 2.32)) + 0.95
	for x: float in [-2.62, -2.03]:
		_beam(Vector3(x, _sand(x, 2.32) - 0.13, 2.32), Vector3(x, sign_y + 0.19, 2.32),
			0.078, 0.078, TIMBER)
	_sign("BEACH ACCESS", Vector3(-2.32, sign_y, 2.37), 1.02, 0.23)
	for at: Vector2 in [Vector2(-5.65, -2.13), Vector2(-4.67, -1.78), Vector2(-4.40, -2.17),
			Vector2(-3.47, 0.10), Vector2(-2.61, -3.14), Vector2(-3.27, -3.58),
			Vector2(3.35, 1.10), Vector2(4.11, 0.25), Vector2(4.84, 0.68), Vector2(4.54, -1.68),
			Vector2(3.02, -2.52), Vector2(3.26, -3.23)]:
		_grass_clump(at, _rng.randf_range(0.58, 1.05))


func _rope_wing(posts: Array[Vector2]) -> void:
	var previous := Vector3.ZERO
	var rope := Color("#cab698")
	for i in posts.size():
		var at := posts[i]
		var base := Vector3(at.x, _sand(at.x, at.y), at.y)
		var anchor := base + Vector3.UP * _rng.randf_range(0.68, 0.77)
		var tone := TIMBER.lerp(END_GRAIN, _rng.randf_range(0.11, 0.43))
		_beam(base - Vector3.UP * 0.16, anchor + Vector3.UP * 0.10, 0.119, 0.119,
			tone, Vector3.RIGHT, true)
		_beam(anchor - Vector3.UP * 0.025, anchor + Vector3.UP * 0.028, 0.132, 0.132,
			rope, Vector3.RIGHT, true)
		if i > 0:
			var point := previous
			var segments := 4 if _quality > 0 else 3
			for segment in range(1, segments + 1):
				var t := float(segment) / segments
				var next := previous.lerp(anchor, t) - Vector3.UP * (0.60 * t * (1.0 - t))
				_beam(point, next, 0.031, 0.031, rope, Vector3.UP, true)
				point = next
		previous = anchor


func _grass_clump(at: Vector2, scale: float) -> void:
	var blades := 12 if _quality > 0 else 7
	for i in blades:
		var offset := Vector2.from_angle(_rng.randf() * TAU) * _rng.randf_range(0.015, 0.30) * scale
		var base_x := at.x + offset.x
		var base_z := at.y + offset.y
		var base := Vector3(base_x, _sand(base_x, base_z) - 0.028, base_z)
		var blade_height := _rng.randf_range(0.22, 0.67) * scale
		var lean := Vector3(0.19, 0.0, 0.10) * scale + Vector3(offset.x, 0.0, offset.y) * 1.34
		var angle := _rng.randf() * TAU
		var width := Vector3(cos(angle), 0.0, sin(angle)) * _rng.randf_range(0.014, 0.038) * scale
		var knee := base + lean * 0.29 + Vector3.UP * blade_height * 0.65
		var tip := base + lean + Vector3.UP * blade_height
		var tint := Color("#6b744a").lerp(Color("#a7975d"), _rng.randf())
		var facing := width.cross(Vector3.UP).normalized()
		_quad(GRASS, base - width, base + width, knee + width * 0.60, knee - width * 0.60, tint, facing)
		_kit.tri(GRASS, _frame * (knee - width * 0.60), _frame * (knee + width * 0.60), _frame * tip,
			tint.lerp(Color("#c7ad71"), 0.28), _frame.basis * facing)
