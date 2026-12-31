extends RefCounted

# Work in metres at the foot of the facade, with -Z facing the road on both sides.
const IRON := Color("#353b46")
const GLASS := Color("#465369")
const CREAM := Color("#d7c4a2")
const AMBER := Color("#edb875")
const STOREY := 3.4

var _s: RefCounted
var _front: Transform3D
var _walls: SurfaceTool
var _windows: SurfaceTool
var _lamps: SurfaceTool
var _paving: SurfaceTool
var _body: Color
var _trim: Color
var _variant: int
var _detailed: bool


# Behind the street: different floor plates for the hotel, brick offices,
# apartments and the bank. All use the same two opaque wall batches.
static func build_skyline(s: RefCounted, base: Vector3, size: Vector3, tint: Color, index: int) -> void:
	var building := new()
	building._s = s
	building._walls = s._batch("TownStructures")
	building._windows = s._batch("TownSkyline")
	building._lamps = s._batch("LightsAndReflectors")
	building._variant = [1, 2, 0, 3, 2, 1, 3, 0, 1][index % 9]
	var palette := [Color("#bc926d"), Color("#a16453"), Color("#cead88"), Color("#687786")]
	building._body = tint.lerp(palette[building._variant], 0.38)
	building._trim = building._body.lerp(CREAM, 0.24)
	building._front = Transform3D(Basis(Vector3.UP, 0.11 * sin(index * 2.43)), base)
	building._tower(size.x, size.z, roundi(size.y / STOREY), index)


func _tower(w: float, d: float, floors: int, index: int) -> void:
	var h := STOREY * floors
	var sign_x := 1.0 if index % 2 else -1.0
	var roof := Vector3(0, h, 0)
	match _variant:
		0: # Hotel: a low wing, taller end pavilion and an illuminated blade.
			var wing := maxi(2, floors - 3)
			_wing(Vector2.ZERO, w, d, 0, wing, 1.2)
			roof.x = sign_x * w * 0.16
			_wing(Vector2(roof.x, 0), w * 0.61, d * 0.76, wing, floors, 1.6)
			_box(roof.x, h * .5 + .8, -d * .5, 2.45, h + 1.6, 1.7, _trim)
			for j in [-1, 0, 1]:
				var top := h + 2.5 - absf(j) * 1.1
				_box(roof.x + j * .66, top * .5, -d * .5 - .93, .39, top, .34, IRON)
				_s._box(_lamps, _front * Vector3(roof.x + j * .66, top - 2.4, -d * .5 - 1.12),
					Vector3(.14, 4.1, .10), AMBER, _front.basis)
		1: # Brick lofts step down on one side of the lift shaft.
			var lower := maxi(2, roundi(floors * .65))
			_wing(Vector2.ZERO, w, d, 0, lower, .48)
			roof.x = -sign_x * w * .13
			_wing(Vector2(roof.x, 0), w * .70, d * .90, lower, floors, .48)
			_box(sign_x * w * .24, h * .5 + .8, d * .05, 2.6, h + 1.6, d * .60, _body.darkened(.22))
			_box(sign_x * w * .24, h + 1.6, d * .05, 2.85, .38, d * .63, _trim)
		2: # A stack of deep balconies between solid end walls.
			_wing(Vector2.ZERO, w, d, 0, floors, .85)
			for side: float in [-1.0, 1.0]:
				_box(side * (w * .5 - 1.1), h * .5, -d * .5 - .33, .76, h + .55, 2.55, _trim)
			for i in range(1, floors + 1):
				_box(0, STOREY * i, -d * .5 - .7, w - 2.0, .26, 1.6, _trim)
				if i != floors:
					_box(0, STOREY * i + .55, -d * .5 - 1.41, w - 2.45, .88, .14, GLASS)
		3: # Chamfered office floors and a recessed penthouse.
			_wing(Vector2.ZERO, w, d, 0, floors - 1, minf(w, d) * .23)
			_wing(Vector2.ZERO, w * .73, d * .72, floors - 1, floors, 1.35)
			_box(-sign_x * w * .5, h * .5, 0, 1.28, h + .72, d * .24, _trim)
	_roof_plant(roof, w, d, index)


func _wing(offset: Vector2, w: float, d: float, first: int, last: int, cut: float) -> void:
	var x := w * .5
	var z := d * .5
	var plan := PackedVector2Array([
		Vector2(-x + cut, -z), Vector2(x - cut, -z), Vector2(x, -z + cut),
		Vector2(x, z - cut), Vector2(x - cut, z), Vector2(-x + cut, z),
		Vector2(-x, z - cut), Vector2(-x, -z + cut),
	])
	var center := _front * Vector3(offset.x, STOREY * first, offset.y)
	var rise := Vector3.UP * (STOREY * (last - first))
	var edge := Vector3.UP * .34
	for i in plan.size():
		var p := plan[i]
		var q := plan[(i + 1) % plan.size()]
		var a := center + _front.basis * Vector3(p.x, 0, p.y)
		var b := center + _front.basis * Vector3(q.x, 0, q.y)
		# The facade shader receives integer storeys and whole bays, even on
		# oblique corner faces. Reserve a range of 32 storeys per style.
		var bays := roundi(p.distance_to(q) / (3.18 if _variant == 2 else 2.62))
		if bays > 0:
			_s._quad(_windows, a, b, a + rise, b + rise, _body,
				Vector2(_variant * 32 + first, 0), Vector2(_variant * 32 + last, bays))
		else:
			_s._quad(_walls, a, b, a + rise, b + rise, _trim)
		var lip_a := a + (a - center).normalized() * .23 + rise + edge * .5
		var lip_b := b + (b - center).normalized() * .23 + rise + edge * .5
		_s._quad(_walls, lip_a - edge, lip_b - edge, lip_a, lip_b, _trim)
		_s._quad(_walls, a + rise - edge * .5, b + rise - edge * .5, lip_a - edge, lip_b - edge, IRON)
		_s._tri_colored(_walls, lip_a, lip_b, center + rise + edge * .5, _trim, _trim, IRON)


func _roof_plant(roof: Vector3, w: float, d: float, index: int) -> void:
	var width := minf(w * .36, 5.2)
	var height := 1.48 + .39 * (index % 4)
	var x := roof.x + .08 * w * sin(index)
	_box(x, roof.y + height * .5, 0, width, height, d * .32, _body.darkened(.2))
	_box(x, roof.y + height, 0, width + .37, .22, d * .32 + .37, _trim)
	_box(x, roof.y + height * .53, -d * .16, width * .71, height * .55, .22, IRON)
	if index % 3 == 0:
		var tip := roof.y + height + 3.65
		_box(x, tip - 1.84, 0, .18, 3.7, .18, IRON)
		_s._box(_lamps, _front * Vector3(x, tip, 0), Vector3(.28, .23, .28), Color("#c63b38"))


static func build_plot(s: RefCounted, distance: float, side: float, style: int,
		width: float, height: float) -> void:
	var building := new()
	building._s = s
	building._detailed = s._detailed
	building._walls = s._batch("TownStructures")
	building._windows = s._batch("TownWindows")
	building._lamps = s._batch("LightsAndReflectors")
	building._paving = s._batch("TownPaving")
	building._build(distance, side, style, width, height)


func _build(distance: float, side: float, style: int, width: float, height: float) -> void:
	var frame: Basis = _s._road_basis(distance)
	var edge: float = _s._track.half_width_at(distance) + _s._track.shoulder_width_at(distance)
	var depth := 9.8 if style == 0 else 8.1
	var setback := 1.4 if style == 0 else 2.6
	var plot: Vector3 = _s._at(distance, side * (edge + 12.2), -0.24)
	var foot := plot + frame.z * side * (setback - depth * 0.5) + Vector3.UP * 0.12
	_front = Transform3D(Basis(frame.x * side, Vector3.UP, frame.z * side), foot)
	_variant = posmod(int(distance) + int(side) * 3, 7)
	_body = [Color("#b38871"), Color("#c4ad8a"), Color("#999396")][style]
	_body = _body.lerp(CREAM, _variant * 0.057)
	_trim = [Color("#406461"), Color("#914d42"), Color("#5f5555")][style]
	if _variant % 2 == 0:
		_trim = _trim.lerp(Color("#4c576b"), 0.72)
	_s._box(_paving, plot, Vector3(width + 4.8, 0.24, 23.0), Color("#867378"), frame)
	if style == 2:
		# Leave real openings under the lifted shutters. The apron extends into the bays.
		_box(0, height * 0.5, depth * 0.5 + 1.2, width, height, depth - 2.4, _body)
		_box(0, (height + 3.12) * 0.5, 1.2, width, height - 3.12, 2.4, _body)
		for bank: float in [-1.0, 1.0]:
			_box(bank * width * 0.467, 1.56, 1.2, width * 0.066, 3.12, 2.4, _body)
			_box(bank * width * 0.1525, 1.56, 1.2, width * 0.047, 3.12, 2.4, _body)
	else:
		_box(0, height * 0.5, depth * 0.5, width, height, depth, _body)
		_panel(_walls, 0, 0, 0.025, width, 0.65, _body.darkened(0.4), _body)
	if style == 0:
		_motel(width, height)
		if distance == 62.0 or distance == -174.0:
			_motel_sign(width, side)
	elif style == 1:
		_shop(width, height)
	else:
		_garage(width, height)
	if style != 2:
		_box(0, height, 0, width + 0.42, 0.21, 0.51, CREAM)
		_box(0, height - 0.26, -0.05, width, 0.18, 0.17, _trim)
		_rooftop(width, height)
	# End-wall clerestories catch the eye before the storefront turns into view.
	var lateral := -side * (width * 0.5 + 0.05)
	_service_wall(lateral, side, depth, height, style)
	for level in (3 if style == 0 else 1):
		var y := 2.23 + level * 2.93
		_box(lateral, y, depth - 2.0, 0.13, 0.85, 3.1, IRON)
		for j in 3:
			var corner := _front * Vector3(lateral - side * 0.1, y - 0.35, depth - 3.0 + j - 0.44 * side)
			var far_corner := corner + _front.basis.z * (0.88 * side)
			_s._quad(_windows, corner, corner + Vector3.UP * 0.7, far_corner,
				far_corner + Vector3.UP * 0.7, GLASS.lightened(0.16))


func _service_wall(x: float, side: float, depth: float, height: float, style: int) -> void:
	# Street approaches show the ends of the buildings before the fronts.
	var drain := depth - 0.29
	_box(x, height * 0.5, drain, 0.16, height, 0.15, _trim)
	_box(x, 0.14, drain, 0.34, 0.27, 0.24, IRON)
	_box(x, 0.38, depth * 0.5, 0.13, 0.76, depth, _body.darkened(0.29))
	_box(x, height - 0.23, depth * 0.5, 0.17, 0.23, depth, _trim)
	if _detailed:
		_box(x, 0.86, depth - 2.6, 0.26, 0.61, 0.52, IRON)
		_box(x - side * 0.14, 0.86, depth - 2.6, 0.05, 0.51, 0.44, _body)
		_box(x, 1.26, depth - 2.25, 0.12, 0.12, 0.91, IRON)
	if style == 0:
		for floor_index in 3:
			_box(x, 2.82 + 2.93 * floor_index, depth * 0.5, 0.19, 0.13, depth, CREAM)
		return
	# Faded paint on the end wall: a rising sun on the grocery, a tyre on the workshop.
	var center := _front * Vector3(x, 2.32, 2.39)
	var across := _front.basis.z * side
	var ink := Color("#b7603b") if style == 1 else IRON
	var ring := 0.85 if style == 1 else 0.65
	for i in 24:
		var a := TAU * i / 24.0
		var b := TAU * (i + 1) / 24.0
		var u := across * cos(a) + Vector3.UP * sin(a)
		var v := across * cos(b) + Vector3.UP * sin(b)
		_s._quad(_walls, center + u * ring, center + v * ring, center + u * 1.21, center + v * 1.21, ink)
		var fill := CREAM if style == 2 else (Color("#dd9954") if i < 12 else _trim)
		_s._tri_colored(_walls, center, center + u * ring, center + v * ring, fill, fill, fill)
	for stripe in 3:
		_box(x - side * 0.012, 1.95 + 0.24 * stripe, 2.4, 0.025, 0.092, 3.8, _body)


func _box(x: float, y: float, z: float, w: float, h: float, d: float, color: Color) -> void:
	_s._box(_walls, _front * Vector3(x, y, z), Vector3(w, h, d), color, _front.basis)


# Doors, glazing, slats and paint are flush with the wall; keep them to two triangles.
func _panel(surface: SurfaceTool, x: float, bottom: float, offset: float, width: float,
		height: float, low: Color, high: Color) -> void:
	var a := _front * Vector3(x - width * 0.5, bottom, -offset)
	var b := a + _front.basis.x * width
	var c := a + Vector3.UP * height
	var d := b + Vector3.UP * height
	_s._tri_colored(surface, a, b, c, low, low, high)
	_s._tri_colored(surface, c, b, d, high, low, high)


func _pane(x: float, y: float, width: float, height: float, lit: bool, shop: bool) -> void:
	var a := _front * Vector3(x - width * 0.5, y, -0.098)
	var b := a + _front.basis.x * width
	# Reserve UV.x > 1 for glass. Doors and vents also use the window batch.
	var u := 4.0 if shop else 2.0
	var room := float(posmod(roundi(x * 2.0 + y * 5.0) + _variant, 13)) * 2.0
	var batch: SurfaceTool = _s._batch("TownLitWindows") if lit else _windows
	_s._quad(batch, a, a + Vector3.UP * height, b, b + Vector3.UP * height,
		AMBER if lit else GLASS, Vector2(u, room), Vector2(u + 1.0, room + 1.0))


func _rooftop(width: float, height: float) -> void:
	var x := (0.24 if _variant < 3 else -0.21) * width
	_box(x, height + 0.12, 2.0, 3.2, 0.24, 2.55, IRON)
	_box(x, height + 0.76, 2.0, 2.89, 1.05, 2.23, _body.darkened(0.18))
	_box(x, height + 1.34, 2.0, 3.02, 0.12, 2.38, CREAM)
	_panel(_windows, x - 0.44, height + 0.36, -0.85, 1.65, 0.77, IRON, GLASS)
	if _detailed:
		for slat in 4:
			_panel(_walls, x - 0.44, height + 0.46 + slat * 0.17, -0.81, 1.65, 0.047, _body, _body)
	if _variant > 2:
		_box(-x, height + 0.79, 3.15, 0.42, 1.58, 0.42, IRON)
		_box(-x, height + 1.61, 3.15, 0.67, 0.15, 0.67, _trim)


func _motel(width: float, height: float) -> void:
	var rooms := floori(width / 3.3)
	var pitch := width / rooms
	_box(0, height - 0.58, -0.8, width + 0.6, 0.21, 1.96, _trim)
	for floor_index in 3:
		var y := floor_index * 2.93
		if floor_index > 0:
			_box(0, y - 0.1, -0.81, width + 0.18, 0.2, 1.7, _body.darkened(0.2))
			for rail in [0.34, 0.98]:
				_box(0, y + rail, -1.6, width, 0.075, 0.085, _trim)
		for bay in rooms:
			var x := (bay + 0.5) * pitch - width * 0.5
			_panel(_walls, x, y + 2.22, 0.032, pitch, 0.5, _body, _body.darkened(0.28))
			_panel(_walls, x - 0.91, y, 0.06, 1.01, 2.22, IRON, IRON)
			_panel(_windows, x - 0.91, y + 0.04, 0.09, 0.87, 2.08, _trim, _trim.darkened(0.22))
			_panel(_windows, x + 0.66, y + 0.79, 0.06, 1.57, 1.31, IRON, GLASS)
			_pane(x + 0.66, y + 0.87, 1.39, 1.13, (bay + _variant + floor_index * 3) % 4 == 0, false)
			if _detailed:
				_box(x - 0.56, y + 1.02, -0.135, 0.067, 0.18, 0.081, CREAM)
				_panel(_walls, x + 0.66, y + 0.8, 0.13, 0.078, 1.28, _trim, _trim)
				_box(x + 0.66, y + 0.74, -0.12, 1.72, 0.11, 0.3, CREAM)
				if floor_index > 0:
					_box(x, y + 0.49, -1.6, 0.06, 0.98, 0.06, IRON)
	for column in rooms + 1:
		_box(column * pitch - width * 0.5, 4.37, -1.6, 0.14, 8.74, 0.15, _trim)
	# Stair towers break up the end walls, which are visible before the facades.
	var end := -1.0 if _variant < 3 else 1.0
	var tower := end * (width * 0.5 + 0.34)
	_box(tower, height * 0.5 + 0.38, 2.45, 1.95, height + 0.76, 5.38, _body.darkened(0.17))
	_box(tower, height + 0.81, 2.45, 2.13, 0.14, 5.6, CREAM)
	_panel(_windows, tower, 1.27, 0.29, 0.72, 7.31, IRON, GLASS)
	for y in [2.93, 5.86]:
		_box(tower, y, -0.28, 1.95, 0.25, 0.18, _trim)


# Exposed neon tubes. Draw the strokes into the existing light batch rather than
# spawning text nodes; each sign faces approaching traffic on its side of the road.
func _motel_sign(width: float, side: float) -> void:
	var x := -side * (width * 0.5 - 0.85)
	var face := Basis(-_front.basis.z * side, Vector3.UP, _front.basis.x * side)
	var base := _front * Vector3(x, 0, -3.63)
	var tube := Color("#ff8960") if side > 0 else Color("#9be5cd")
	_s._box(_walls, base + Vector3.UP * 1.86, Vector3(0.24, 3.72, 0.24), IRON, face)
	_s._box(_walls, base + Vector3.UP * 6.21, Vector3(1.7, 5.72, 0.39), IRON, face)
	_s._box(_walls, base + Vector3.UP * 6.21, Vector3(1.55, 5.54, 0.43), _trim, face)
	for offset in [-0.7, 0.7]:
		_s._box(_lamps, base + face * Vector3(offset, 6.21, -0.25), Vector3(0.06, 5.41, 0.06), tube, face)
	const LETTERS := [
		[Vector2(0,1), Vector2(0,0), Vector2(0.5,0.61), Vector2(1,0), Vector2(1,1)],
		[Vector2(0,0), Vector2(1,0), Vector2(1,1), Vector2(0,1), Vector2(0,0)],
		[Vector2(0,0), Vector2(1,0), Vector2(0.5,0), Vector2(0.5,1)],
		[Vector2(1,0), Vector2(0,0), Vector2(0,0.5), Vector2(0.8,0.5), Vector2(0,0.5), Vector2(0,1), Vector2(1,1)],
		[Vector2(0,0), Vector2(0,1), Vector2(1,1)],
	]
	for i in LETTERS.size():
		# The approach camera looks along face.z, so screen right is -face.x.
		var origin := base + face * Vector3(0.39, 8.73 - i * 1.07, -0.26)
		var letter: Array = LETTERS[i]
		var last := origin
		for j in letter.size():
			var p: Vector2 = letter[j]
			var point := origin + face * Vector3(-p.x * 0.78, -p.y * 0.8, 0)
			if j > 0:
				var radius := face.z.cross(point - last).normalized() * 0.065
				_s._quad(_lamps, last - radius, last + radius, point - radius, point + radius, tube)
			last = point


func _shop(width: float, height: float) -> void:
	var pitch := width / 4.0
	var entrance := 1 if _variant < 3 else 2
	for bay in 4:
		var x := (bay - 1.5) * pitch
		if bay == entrance:
			_panel(_windows, x, 0, 0.08, 1.59, 2.34, IRON, IRON)
			_panel(_windows, x, 0.23, 0.13, 1.31, 1.94, GLASS.darkened(0.24), GLASS)
			_box(x, 1.04, -0.16, 1.46, 0.08, 0.08, CREAM)
		else:
			_panel(_windows, x, 0.47, 0.06, pitch * 0.85, 1.84, IRON, GLASS)
			_pane(x, 0.53, pitch * 0.8, 1.64, (bay + _variant) % 3 != 0, true)
			for jamb: float in [-1.0, 1.0]:
				_box(x + jamb * pitch * 0.418, 1.37, -0.16, 0.13, 1.83, 0.32, _trim)
			_box(x, 0.45, -0.12, pitch * 0.9, 0.11, 0.35, _body)
			_panel(_walls, x, 0.47, 0.14, 0.08, 1.85, _trim, _trim)
			_panel(_walls, x, 1.91, 0.14, pitch * 0.85, 0.08, _trim, _trim)
	for bay in 5:
		_box((bay - 2) * pitch, height * 0.5, -0.07, 0.27, height, 0.39, _body.darkened(0.12))
	var stripes := 23 if _variant != 3 else 1
	var span := width / stripes
	var tilt := _front.basis * Basis(Vector3.RIGHT, -0.25)
	for strip in stripes:
		var tone := _trim if strip % 2 == 0 else CREAM
		var x := (strip + 0.5) * span - width * 0.5
		_s._box(_walls, _front * Vector3(x, 2.84, -1.0), Vector3(span, 0.09, 2.09), tone, tilt)
		_panel(_walls, x, 2.36, 2.01, span, 0.25, tone.darkened(0.19), tone)
	# A bench against the display, outside the doorway.
	var bench := pitch * (1.5 if entrance == 1 else -1.5)
	_box(bench, 0.5, -0.65, 2.15, 0.11, 0.54, _trim)
	_box(bench, 0.76, -0.44, 2.15, 0.47, 0.09, _trim)
	for leg in [-0.83, 0.83]:
		_box(bench + leg, 0.24, -0.64, 0.1, 0.48, 0.41, IRON)


func _garage(width: float, height: float) -> void:
	var door_width := width * 0.258
	var slats := 16 if _detailed else 8
	for bay in 3:
		var x := (bay - 1) * width * 0.305
		var lift := 1.15 if bay == _variant % 3 else 0.0
		_panel(_windows, x, 0, -2.38, door_width, 3.12, Color("#17151c"), Color("#282631"))
		for jamb: float in [-1.0, 1.0]:
			_box(x + jamb * door_width * 0.5, 1.57, -0.054, 0.13, 3.14, 0.16, IRON)
		_box(x, 3.09, -0.054, door_width, 0.16, 0.19, IRON)
		if lift > 0.0:
			_box(x, 0.017, 1.16, door_width, 0.034, 2.32, Color("#54494a"))
			_box(x - 0.7, 0.42, 1.53, 1.1, 0.81, 0.58, Color("#903f31"))
			for drawer in 3:
				_box(x - 0.7, 0.31 + drawer * 0.2, 1.22, 0.94, 0.045, 0.07, IRON)
			_box(x + 0.75, 0.42, 1.91, 0.82, 0.84, 0.70, IRON)
		var paint := _trim.lerp(_body, 0.35)
		for i in slats:
			var y := i * 3.01 / slats
			if y >= lift:
				_panel(_walls, x, y, 0.08, door_width, 3.01 / slats, paint.darkened(0.27), paint)
		for j in 4:
			_panel(_windows, x + (j - 1.5) * door_width * 0.23, 2.1, 0.12,
				door_width * 0.19, 0.37, IRON, GLASS.lightened(0.22))
		_box(x, 3.41, -0.23, 0.78, 0.14, 0.49, IRON)
		_panel(_lamps, x, 3.28, 0.46, 0.65, 0.09, AMBER, CREAM)
		if _detailed:
			for post: float in [-1.0, 1.0]:
				var px: float = x + post * (door_width * 0.5 + 0.22)
				_box(px, 0.42, -0.54, 0.14, 0.84, 0.14, Color("#c88240"))
				_box(px, 0.62, -0.54, 0.15, 0.15, 0.15, IRON)
	# Close the triangular ends of the pitched roof, including the side facing traffic.
	for bank: float in [-1.0, 1.0]:
		_s._box(_walls, _front * Vector3(0, height + 0.41, 4.05 + bank * 2.13),
			Vector3(width + 0.66, 0.14, 4.38), _trim, _front.basis * Basis(Vector3.RIGHT, bank * 0.2))
		var end := _front * Vector3(bank * width * 0.5, height, 4.05)
		var half: Vector3 = _front.basis.z * 4.05 * bank
		_s._tri_colored(_walls, end - half, end + half, end + Vector3.UP * 0.83,
			_body, _body, _body.darkened(0.26))
