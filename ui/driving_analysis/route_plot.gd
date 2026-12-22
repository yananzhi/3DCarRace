class_name RoutePlot
extends Control
## Top-down route canvas for segment preview: route polyline, car markers and
## the A/B timing lines. Clicking reports the world XZ point (map set-point).

signal point_clicked(world_xz: Vector2)

var route := PackedVector2Array()  # Vector2(x, z)
var markers: Array = []  # {pos:Vector2(xz), color:Color, radius:float}
var a_point := Vector2.INF
var b_point := Vector2.INF
var _origin := Vector2.ZERO
var _extent := Vector2.ONE

func set_route_points(points: Array) -> void:
	route.clear()
	var low := Vector2(INF, INF)
	var high := Vector2(-INF, -INF)
	for pt in points:
		if pt is Array and (pt as Array).size() >= 2:
			var v := Vector2(float(pt[0]), float(pt[1]))
			route.append(v)
			low = low.min(v)
			high = high.max(v)
		elif pt is Vector2:
			route.append(pt)
			low = low.min(pt)
			high = high.max(pt)
		elif pt is Vector3:
			var v2 := Vector2(pt.x, pt.z)
			route.append(v2)
			low = low.min(v2)
			high = high.max(v2)
	if route.size() >= 2:
		route.append(route[0])
	_origin = low
	_extent = (high - low).max(Vector2.ONE)
	queue_redraw()

func _fit() -> Array:
	var fit := minf(maxf(size.x - 24.0, 1.0) / _extent.x, maxf(size.y - 20.0, 1.0) / _extent.y)
	var top_left := (size - _extent * fit) * 0.5
	return [fit, top_left]

func to_screen(world: Vector2) -> Vector2:
	var f := _fit()
	var fit: float = f[0]
	var top_left: Vector2 = f[1]
	return top_left + (world - _origin) * fit

func to_world(screen: Vector2) -> Vector2:
	var f := _fit()
	var fit: float = f[0]
	var top_left: Vector2 = f[1]
	return _origin + (screen - top_left) / maxf(fit, 0.0001)

func _draw() -> void:
	if route.size() < 2:
		return
	var points := PackedVector2Array()
	for p in route:
		points.append(to_screen(p))
	draw_polyline(points, Color("#22202a"), 9.0, true)
	draw_polyline(points, Color("#c8aeb8"), 3.5, true)
	if a_point != Vector2.INF:
		_draw_gate(a_point, RaceUI.AMBER, "A")
	if b_point != Vector2.INF:
		_draw_gate(b_point, RaceUI.ICE, "B")
	for m in markers:
		var pos: Vector2 = m.get("pos", Vector2.INF)
		if pos == Vector2.INF:
			continue
		var sp := to_screen(pos)
		draw_circle(sp, float(m.get("radius", 6.0)) + 2.0, RaceUI.INK)
		draw_circle(sp, float(m.get("radius", 6.0)), m.get("color", RaceUI.HOT))

func _draw_gate(world: Vector2, color: Color, label: String) -> void:
	# Marker sized for touch (>=20px glyph) so A/B remain grabbable on mobile.
	var sp := to_screen(world)
	draw_circle(sp, 13.0, RaceUI.INK)
	draw_circle(sp, 11.0, color)
	var font := RaceUI.body_font()
	draw_string(font, sp + Vector2(-4, 5), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 16,
		RaceUI.INK)

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		point_clicked.emit(to_world(event.position))
		accept_event()
	elif event is InputEventScreenTouch and event.pressed:
		point_clicked.emit(to_world(event.position))
		accept_event()
