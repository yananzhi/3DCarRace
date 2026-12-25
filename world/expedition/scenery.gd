extends "res://world/drylands/uplands.gd"

const Scrub := preload("res://world/drylands/scrub.gd")
const Daylight := preload("res://world/drylands/daylight.gd")
const FONT := preload("res://art/fonts/BarlowCondensed-BoldItalic.ttf")
const SAVANNA := 0
const ALPINE := 1
const GORGE := 2
const AMBER := Color("#edab37")
const TEAL := Color("#20bad0")
const IRON := Color("#374450")
const STONE := Color("#797d80")
const IVORY := Color("#d6cfbc")

var _region: int
var _kit: Kit
var _rng := RandomNumberGenerator.new()
var _quality: int


func build(track: FourLaneTrack, quality: int, region: int, sky: Texture2D) -> void:
	_track = track
	_region = region
	_quality = quality
	_rng.seed = 630021 + region
	_kit = Kit.new(track)
	_landscape = Node3D.new()
	_landscape.name = "Expedition"
	track.add_child(_landscape)
	match region:
		SAVANNA:
			Daylight.light(track, sky, Vector3(-0.65, 0.28, -0.76), Color("ffdda8"), 1.21,
				Color("c2bbcc"), Color("d5a782"), 0.00125)
		ALPINE:
			Daylight.light(track, sky, Vector3(-0.57, 1.29, 0.81), Color("fff1df"), 0.87,
				Color("c4d8ec"), Color("aabfce"), 0.00132)
		GORGE:
			Daylight.light(track, sky, Vector3(-0.7, 0.78, 0.73), Color("ffedcc"), 0.92,
				Color("b2cbe7"), Color("91babd"), 0.00155)
	_index_road()
	var terrain := Geology.material(preload("res://world/expedition/terrain.gdshader"), quality,
		Geology.SANDSTONE if region == SAVANNA else Geology.GRANITE, Geology.SHALE)
	terrain.set_shader_parameter(&"region", region)
	terrain.set_shader_parameter(&"meadow", Kit.tiled_texture(preload("res://world/drylands/aerial_grass_rock.jpg")))
	var step := 7.0 if quality > 0 else 10.0
	_ground(terrain, Vector2(-1100, -1250 if region == GORGE else -540), ceili(2890.0 / step), ceili((2890.0 if region == GORGE else 2180.0) / step), step)
	_mark_turns()
	match region:
		SAVANNA:
			_savanna(terrain)
		ALPINE:
			_alpine()
		GORGE:
			_viaduct()
			_tunnel(terrain)
			_river_banks(terrain)
	_kit.flush()


func _natural_height(at: Vector2) -> float:
	var relief := _field.get_noise_2dv(at * 0.29)
	var folds := _field.get_noise_2dv(at)
	if _region == SAVANNA:
		var rolling := _field.get_noise_2dv(at * .105)
		return 3.0 + relief * 8.0 + 1.45 * folds + 36.0 * rolling + 18.0 * smoothstep(.16, .48, rolling)
	if _region == ALPINE:
		var grade := 244.0 * smoothstep(-140.0, 1070.0, at.y)
		return grade + 53.0 * relief + 10.0 * folds + 65.0 * sin(at.x * 0.009 + at.y * 0.007)
	var river_x := 332.0 + 87.0 * sin(at.y * .006)
	var walls := smoothstep(104.0, 355.0, absf(at.x - river_x) + maxf(0, at.y - 236.0) * 0.84 + maxf(0, -at.y - 700) * .78 + relief * 44.0)
	return lerpf(-335.0, 76.0 + 72.0 * relief + 19.0 * folds, walls)


func _height(at: Vector2) -> float:
	var road := _road_clearance(at)
	var ground := _natural_height(at)
	var bank := smoothstep(_step * 1.46 + 1.7, 63.0, road.x)
	var surface := lerpf(road.y - 0.62, ground, bank)
	if _region == GORGE and absf(at.y) < 165.0:
		# Keep the river far below the suspended span, with smooth abutments.
		var span := smoothstep(32.0, 128.0, at.x) * (1.0 - smoothstep(532.0, 618.0, at.x))
		return lerpf(surface, minf(ground, -4.0), span * (1.0 - smoothstep(69.0, 165.0, absf(at.y))))
	return surface


func _sign(point: Vector3, frame: Basis, caption: String, color: Color, width: float) -> void:
	_kit.box(point, Vector3(width, 1.76, 0.17), IRON, frame, "metal")
	_kit.box(point + Vector3.UP * 0.83 + frame.z * 0.1, Vector3(width, 0.1, 0.08), color, frame, "lamp")
	var sign := Label3D.new()
	sign.font = FONT
	sign.font_size = 86
	sign.pixel_size = 0.013
	sign.modulate = color
	sign.text = caption
	sign.outline_size = 0
	sign.double_sided = false
	sign.visibility_range_end = 245.0
	sign.transform = Transform3D(frame, point + frame.z * 0.105)
	_landscape.add_child(sign)


func _mark_turns() -> void:
	var slots := PackedVector2Array()
	for s in _track.nitro_gates:
		var frame := _kit.frame(s)
		var crossbar := _kit.point(s, 0, 6.8)
		var reach := _track.edge_offset(s, 1, true) + 0.75
		_kit.box(crossbar, Vector3(2 * reach + 0.6, 0.68, 0.62), IRON, frame, "metal")
		for side: float in [-1, 1]:
			_kit.box(_kit.point(s, side * reach, 2.94), Vector3(0.54, 8.1, 0.6), IRON, frame, "metal")
			_kit.box(_kit.point(s, side * reach, 3.8), Vector3(0.65, 4.9, 0.71), TEAL, frame, "lamp")
			var approach := s - 92.0
			var post := _kit.point(approach, _track.edge_offset(approach, side, true) + side * 1.5)
			_kit.box(post + Vector3.UP, Vector3(.14, 4.2, .14), IRON)
			_sign(post + Vector3.UP * 3.1, _kit.frame(approach), "N2O   90 m", TEAL, 5.4)
		_sign(crossbar + frame.z * 0.45, frame, "N2O    /    PICK UP", TEAL, 10.0)
		for lane: float in RaceTrack.REFILL_LANES:
			slots.append(Vector2(s, lane))
			for j in 4:
				var p := s - 6.0 - j * 4.0
				for side: float in [-1, 1]:
					_kit.beam(_kit.point(p, lane, .035), _kit.point(p - 1.5, lane + side * .85, .035),
						.18, .035, TEAL, Vector3.UP, "lamp")
	for index in _track._chevron_corners:
		var bend := _track.curve_at(index + 1)
		var s: float = bend.start - 29.0
		var side := -signf(bend.angle)
		var edge := _track.edge_offset(s, side, true)
		var point := _kit.point(s, edge + side * 1.6)
		_kit.box(point + Vector3.UP, Vector3(.18, 4.1, .18), IRON)
		_sign(point + Vector3.UP * 2.9, _kit.frame(s), "DRIFT", AMBER, 4.1)
	var bottles := NitroPickups.new()
	bottles.name = "PersonalRefills"
	_landscape.add_child(bottles)
	bottles.setup(_track, slots, true)
	bottles.update_visuals(0, 0)


func _savanna(material: Material) -> void:
	Scrub.new().build(_track, _landscape, _ground_at, _gap, material, _quality, true)
	var wood := Color("#39271c")
	for s in range(20, int(_track.length), 16 if _quality > 0 else 24):
		var side := -1 if _rng.randf() < 0.5 else 1
		var p := _kit.point(s, side * _rng.randf_range(23.0, 163.0))
		var xz := Vector2(p.x, p.z)
		if _gap(xz) < 12.0:
			continue
		p.y = _ground_at(xz) - 0.26
		var h := _rng.randf_range(5.8, 13.3)
		var fork := p + Vector3(.6, h * .45, -.52)
		_kit.beam(p, fork, .065*h, .062*h, wood, Vector3.RIGHT, "stone", true)
		for j in 7:
			var dir := Vector3.RIGHT.rotated(Vector3.UP, j * 2.4 + s)
			var crown := p + (dir * _rng.randf_range(.26, .61) + Vector3.UP * _rng.randf_range(.81, .94)) * h
			_kit.beam(fork, crown, .022*h, .024*h, wood)
			var tint := Color("#47502a").lerp(Color("#888146"), _rng.randf())
			for k in 9:
				var a := dir.rotated(Vector3.UP, k * TAU / 9.0)
				var b := dir.rotated(Vector3.UP, (k+1) * TAU / 9.0)
				var rim := crown + a * (.34 + .051*sin(k*7+j))*h
				var next := crown + b * (.34 + .051*sin(((k+1)%9)*7+j))*h
				_kit.tri("leaf", rim, next, crown + Vector3.UP * h * .105, tint)
				_kit.tri("leaf", rim, next, crown - Vector3.UP * h * .065, tint.darkened(.27), Vector3.DOWN)
	for s in [120, 362, 823, 1694, 2340, 2868, 3694]:
		for i in 3:
			var at := _kit.point(s + i * 8, (-1 if s % 2 else 1) * (20.0 + 4.6 * i))
			var pos := Vector2(at.x, at.z)
			if _gap(pos) > 6.0:
				at.y = _ground_at(pos)
				_giraffe(at, .88 + i * .12)


func _giraffe(p: Vector3, size: float) -> void:
	var coat := Color("#ac6729")
	var spot := Color("#512811")
	var head := Color("#c79d5e")
	var basis := Basis(Vector3.UP, .43 + sin(p.x) * 1.19).scaled(Vector3.ONE * size)
	var body := p + basis * Vector3(0, 2.33, 0)
	var shoulder := body + basis * Vector3(.78, .23, 0)
	var rump := body + basis * Vector3(-.82, -.09, 0)
	_kit.beam(rump, shoulder, .73*size, 1.02*size, coat, basis.z, "stone", true)
	var top := shoulder + basis * Vector3(.81, 2.54, 0)
	_kit.beam(shoulder, top, .32*size, .41*size, coat, basis.z, "stone", true)
	for i in 6:
		var from := shoulder.lerp(top, i / 6.0)
		_kit.beam(from, shoulder.lerp(top, (i+.44)/6.0), .335*size, .42*size, spot, basis.z, "stone", true)
	_kit.beam(top - basis.x*.13, top + basis*Vector3(.57,-.19,0), .38*size, .37*size, head, basis.z, "stone", true)
	_kit.beam(rump, rump - basis * Vector3(.41, 1.19, 0), .055, .06, spot)
	for side: float in [-1,1]:
		for hip: Vector3 in [rump,shoulder]:
			var foot := hip + basis * Vector3(side*.14, 0, .23*side)
			foot.y = _ground_at(Vector2(foot.x, foot.z)) - .05
			var knee := hip.lerp(foot, .52) - basis.x*.07
			_kit.beam(hip + basis.z*.23*side, knee, .21*size, .25*size, coat, basis.z, "stone", true)
			_kit.beam(knee, foot, .11*size, .12*size, head, basis.z, "stone", true)
		for j in 6:
			var center := rump.lerp(shoulder, .08 + .16*j)
			_kit.box(center + basis*Vector3(0,.14*sin(j*4),.35*side),
				Vector3(.18,.33,.05)*size, spot, basis.orthonormalized()*Basis(Vector3.BACK, j*2.4))
		_kit.beam(top, top + basis*Vector3(-.08,.38,.11*side), .07, .07, spot)
		_kit.beam(top, top + basis*Vector3(-.18,.1,.42*side), .08, .16, head)
		_kit.box(top + basis*Vector3(.14,.008,.19*side), Vector3.ONE*.074*size, spot)


func _alpine() -> void:
	_forest()
	for s in range(94, int(_track.length), 357):
		var home := _kit.point(s, 26 if s%2 else -26)
		var xz := Vector2(home.x,home.z)
		if _gap(xz) < 9:
			continue
		home.y = _ground_at(xz)
		var frame := _kit.frame(s)
		_kit.box(home, Vector3(13, 7.2, 8), IVORY, frame)
		_kit.box(home + Vector3.UP*4.56, Vector3(13.2, 2.45, 8.15), Color("#63402f"), frame)
		for side: float in [-1,1]:
			_kit.box(home + frame.z*side*2.44 + Vector3.UP*6.5, Vector3(15, .48, 6), Color("#643326"),
				frame * Basis(Vector3.RIGHT, side*.48))
			for x in range(-5,6,3):
				for y: float in [1.8, 4.54]:
					_kit.box(home + frame*Vector3(x, y, side * 4.1), Vector3(1.53, 1.38, .18), IRON, frame)
		_kit.box(home + frame*Vector3(-4,7,0), Vector3(.9,4,.9), STONE, frame)
	for i in _track._chevron_corners:
		var bend := _track.curve_at(i+1)
		var side := signf(bend.angle)
		for j in range(-8, ceili((bend.end-bend.start) / 3.0) + 6):
			var s: float = bend.start + j * 3.0
			var p := _kit.point(s, _track.edge_offset(s, side, true) + side * 2.2)
			_kit.box(p, Vector3(1.2, 4.5, 3.4), STONE, _kit.frame(s))
			_kit.box(p + Vector3.UP*2.28, Vector3(1.34, .18, 3.5), IVORY, _kit.frame(s))


func _forest() -> void:
	var mesh := _surface()
	for j in 3:
		var x := Vector3.RIGHT.rotated(Vector3.UP, j*PI/3)
		for uv: Vector2 in [Vector2.ZERO, Vector2.RIGHT, Vector2.ONE, Vector2.ZERO, Vector2.ONE, Vector2.DOWN]:
			mesh.set_color(Color.WHITE)
			mesh.set_normal(Vector3.UP)
			mesh.set_uv(Vector2(.015+uv.x*.465, .014+uv.y*.971))
			mesh.add_vertex(x*(uv.x-.5)*.54 + Vector3.UP*(1-uv.y))
	var leaf := StandardMaterial3D.new()
	leaf.albedo_texture = Kit.tiled_texture(preload("res://world/tracks/moonlit_pass/forest_atlas.png"))
	leaf.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	leaf.alpha_scissor_threshold = .39
	leaf.cull_mode = BaseMaterial3D.CULL_DISABLED
	leaf.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	leaf.vertex_color_use_as_albedo = true
	var model := mesh.commit()
	var cells := {}
	for i in (7000 if _quality > 0 else 3400):
		var s := _rng.randf() * _track.length
		var p := _kit.point(s, (1 if i%2 else -1) * _rng.randf_range(19.0, 205.0))
		var xz := Vector2(p.x,p.z)
		if _gap(xz) < 6.4 or _field.get_noise_2dv(xz*.38) < -.20:
			continue
		p.y = _ground_at(xz)
		if absf(_ground_at(xz + Vector2.RIGHT) - p.y) > 1.1:
			continue
		var h := _rng.randf_range(7, 19)
		var key := Vector2i((xz / 174).floor())
		if not cells.has(key):
			cells[key] = []
		cells[key].append(Transform3D(Basis(Vector3.UP,s).scaled(Vector3.ONE*h), p - Vector3.UP*h*.12))
	for group: Array in cells.values():
		var trees := MultiMesh.new()
		trees.mesh = model
		trees.transform_format = MultiMesh.TRANSFORM_3D
		trees.use_colors = true
		trees.instance_count = group.size()
		for i in group.size():
			trees.set_instance_transform(i,group[i])
			trees.set_instance_color(i,Color("#989576").lerp(Color("#ebd699"),_rng.randf()))
		var patch := MultiMeshInstance3D.new()
		patch.name = "Pines"
		patch.multimesh = trees
		patch.material_override = leaf
		patch.visibility_range_end = 625
		_landscape.add_child(patch)


func _river_banks(material: Material) -> void:
	# Avoid suspended road and enclosed sections when scattering roadside foliage.
	var is_clear := func(at: Vector2) -> float:
		if at.x > 20 and at.x < 955 and absf(at.y) < 82:
			return 0.0
		return _gap(at)
	Scrub.new().build(_track, _landscape, _ground_at, is_clear, material, _quality, true)


func _viaduct() -> void:
	var river := PlaneMesh.new()
	river.size = Vector2(690, 2810)
	_mesh(river, DuskLighting.material(Color("#1a565d"), .08, .42), false, "River")
	_landscape.get_child(-1).position = Vector3(350, -312, 60)
	var steel := Color("#963823")
	_kit.box(Vector3(338, -1.79, 0), Vector3(632, 3.48, 23.35), STONE)
	for side: float in [-1,1]:
		_kit.box(Vector3(338, -1.37, side*11.67), Vector3(632, 2.54, .54), steel)
		for x in range(60,621,16):
			_kit.box(Vector3(x,.69,side*12.49), Vector3(.15,2.68,.16), steel)
		_kit.box(Vector3(340,1.92,side*12.49), Vector3(566,.16,.16), steel)
		for x: float in [195, 487]:
			var p := Vector3(x,0,side*15.0)
			_kit.box(Vector3(x,-5.0,side*7.85), Vector3(11.2,5.2,15.7), STONE)
			_kit.box(p + Vector3.DOWN*160, Vector3(9.8,326,7.0), STONE)
			_kit.beam(p, Vector3(x,98,side*14.0),5.8,5.4,steel)
			_kit.box(Vector3(x,90,side*6.35), Vector3(4.8,5.2,12.7), steel)
			_kit.box(Vector3(x,28,side*7.1), Vector3(4.8,3.4,14.2), steel)
			for band in [21, 48, 73, 95]:
				var cross_y := float(band)
				var z := side * (15.0 - cross_y/98.0)
				_kit.box(Vector3(x, cross_y, z), Vector3(5.6, 1.25, 6.05), IVORY)
			for sign_x: float in [-1,1]:
				for j in range(1,11):
					var cable := Vector3(x+sign_x*(11.5+j*11.9),-.16,side*11.86)
					_kit.beam(p + Vector3(0,45+j*4.8,-side*1.6),cable,.22,.22,IVORY,Vector3.BACK,"metal")
	for x in [88,587]:
		_kit.box(Vector3(x,-160,0), Vector3(7,314,16), STONE)


func _tunnel(terrain: Material) -> void:
	var lining := Color("#404951")
	for x in range(630,931,6):
		for side: float in [-1,1]:
			_kit.box(Vector3(x,2.88,side*12.85),Vector3(6.02,7.7,1.16),lining)
			_kit.box(Vector3(x,7.16,side*10.31),Vector3(6.02,1.11,5.75),lining,Basis(Vector3.RIGHT,side*.55))
			_kit.box(Vector3(x,1.18,side*12.2),Vector3(6.02,.13,.084),AMBER,Basis.IDENTITY,"lamp")
			if x%12 == 6:
				_kit.box(Vector3(x,8.17,side*5.8),Vector3(3.8,.10,.39),Color("#ffe7b1"),Basis.IDENTITY,"lamp")
				_kit.box(Vector3(x,3.4,side*12.14),Vector3(.25,6.8,.21),STONE)
		_kit.box(Vector3(x,8.82,0),Vector3(6.02,1.12,16.5),lining)
		if x % 24 == 6:
			for side: float in [-1, 1]:
				_kit.box(Vector3(x, 3.7, side*12.12), Vector3(.38, 2.44, .17), IVORY)
				_kit.box(Vector3(x, 4.05, side*12.01), Vector3(.40, .84, .13), TEAL, Basis.IDENTITY, "lamp")
	for x in [627,933]:
		for side: float in [-1,1]:
			_kit.box(Vector3(x,2.7,side*14.5),Vector3(4,10,4.6),STONE)
		_kit.box(Vector3(x,9.55,0),Vector3(4,4.7,33.6),STONE)
	_sign(Vector3(624.85,9.5,0), _kit.frame(625), "YUNJIANG   /   01", IVORY, 12)
	# Use the same world-space rock and grass as the hillside above the portals.
	var rock := _surface()
	for x in range(630,930,10):
		var rise := _roof_rise(x)
		for j in range(-7,7):
			var a := _bore_point(x,j,rise)
			var b := _bore_point(x,j+1,rise)
			var next := _roof_rise(x + 10)
			var c := _bore_point(x+10,j,next)
			var d := _bore_point(x+10,j+1,next)
			var tint := Color("#455641").lerp(Color("#70765c"), .47 + .31*sin(x + j*7))
			_quad(rock, a, c, b, d, tint)
			if x == 630 or x == 920:
				var start := a if x == 630 else c
				var end := b if x == 630 else d
				var floor_y := 9.3 if j >= -2 and j < 2 else -3.0
				var left := Vector3(start.x, floor_y, start.z)
				var right := Vector3(end.x, floor_y, end.z)
				if x == 630:
					_quad(rock, start, end, left, right, tint)
				else:
					_quad(rock, end, start, right, left, tint)
	_mesh(rock.commit(), terrain, true, "BoreCliffs")


func _roof_rise(x: float) -> float:
	return 15.0 + maxf(0, sin((x - 630.0) * PI / 300.0)) * (61.0 + _field.get_noise_2d(x, 5) * 38.0)


func _bore_point(x: float, j: float, rise: float) -> Vector3:
	var z := j * 7.0
	var end_y := _ground_at(Vector2(x, z)) - 2.0
	var ridge := 11.5 + rise * (1.0 - absf(j)/8.0) + _field.get_noise_2d(x, z)*rise*.36
	return Vector3(x, lerpf(ridge, end_y, smoothstep(2.0, 7.0, absf(j))), z)
