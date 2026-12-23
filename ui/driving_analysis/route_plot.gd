class_name RoutePlot
extends Control
## Top-down route canvas for segment preview: route polyline, car markers and
## the A/B timing planes. A/B gates can be dragged along the route; pressing
## anywhere else reports the world XZ point (map set-point).

signal point_clicked(world_xz: Vector2)
signal gate_drag_started(which: String)
signal gate_dragged(which: String, world_xz: Vector2)
signal gate_drag_ended(which: String)

const GATE_RADIUS := 11.0
const GATE_HIT_RADIUS := 24.0  # touch-friendly grab radius (>= 44dp target)

var route := PackedVector2Array()  # Vector2(x, z)
var markers: Array = []  # {pos:Vector2(xz), color:Color, radius:float}
var a_point := Vector2.INF
var b_point := Vector2.INF
var _origin := Vector2.ZERO
var _extent := Vector2.ONE
var _drag_gate := ""
var _touch_index := -1

func set_route_points(points: Array) -> void:
	# A new route (track/lap switch) invalidates any drag in progress.
	_cancel_drag()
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
	if route.size() >= 2:
		var points := PackedVector2Array()
		for p in route:
			points.append(to_screen(p))
		draw_polyline(points, Color("#22202a"), 9.0, true)
		draw_polyline(points, Color("#c8aeb8"), 3.5, true)
	for m in markers:
		var pos: Vector2 = m.get("pos", Vector2.INF)
		if pos == Vector2.INF:
			continue
		var sp := to_screen(pos)
		draw_circle(sp, float(m.get("radius", 6.0)) + 2.0, RaceUI.INK)
		draw_circle(sp, float(m.get("radius", 6.0)), m.get("color", RaceUI.HOT))
	# Draw the gates last (dragged one on top) so the preview marker never
	# hides the A/B handle the player is trying to grab.
	var order := ["b", "a"]
	if _drag_gate == "b":
		order = ["a", "b"]
	for gate in order:
		if gate == "a":
			if a_point != Vector2.INF:
				_draw_gate(a_point, RaceUI.AMBER, "A")
		elif b_point != Vector2.INF:
			_draw_gate(b_point, RaceUI.ICE, "B")

func _draw_gate(world: Vector2, color: Color, label: String) -> void:
	# Marker sized for touch (>=20px glyph) so A/B remain grabbable on mobile.
	var sp := to_screen(world)
	draw_circle(sp, GATE_RADIUS + 2.0, RaceUI.INK)
	draw_circle(sp, GATE_RADIUS, color)
	var font := RaceUI.body_font()
	draw_string(font, sp + Vector2(-4, 5), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 16,
		RaceUI.INK)

func _gate_at(pos: Vector2) -> String:
	var best := ""
	var best_d := GATE_HIT_RADIUS
	if a_point != Vector2.INF:
		var d := to_screen(a_point).distance_to(pos)
		if d <= best_d:
			best = "a"
			best_d = d
	if b_point != Vector2.INF:
		var d := to_screen(b_point).distance_to(pos)
		if d < best_d:  # ties go to A
			best = "b"
			best_d = d
	return best

func _is_emulated_mouse(event: InputEvent) -> bool:
	# Touch also produces emulated mouse events (device -1). The screen touch
	# events below drive touch drags, so skip the copies to avoid double work.
	return event is InputEventMouse and (event as InputEventMouse).device < 0

func _begin_drag(which: String) -> void:
	_drag_gate = which
	gate_drag_started.emit(which)
	queue_redraw()

func _end_drag() -> void:
	var which := _drag_gate
	if which.is_empty():
		return
	_drag_gate = ""
	_touch_index = -1
	gate_drag_ended.emit(which)
	queue_redraw()

func _cancel_drag() -> void:
	if _drag_gate.is_empty() and _touch_index < 0:
		return
	_drag_gate = ""
	_touch_index = -1
	queue_redraw()

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_WM_WINDOW_FOCUS_OUT:
		_cancel_drag()
	elif what == NOTIFICATION_VISIBILITY_CHANGED and not is_visible_in_tree():
		_cancel_drag()

func _gui_input(event: InputEvent) -> void:
	if _is_emulated_mouse(event):
		return
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index != MOUSE_BUTTON_LEFT:
			return
		if mb.pressed:
			if not _drag_gate.is_empty() or _touch_index >= 0:
				return
			var gate := _gate_at(mb.position)
			if gate.is_empty():
				point_clicked.emit(to_world(mb.position))
			else:
				_touch_index = -1
				_begin_drag(gate)
			accept_event()
		elif not _drag_gate.is_empty() and _touch_index < 0:
			_end_drag()
			accept_event()
	elif event is InputEventMouseMotion:
		if not _drag_gate.is_empty() and _touch_index < 0:
			gate_dragged.emit(_drag_gate, to_world((event as InputEventMouseMotion).position))
			accept_event()
	elif event is InputEventScreenTouch:
		var st := event as InputEventScreenTouch
		if st.pressed:
			if not _drag_gate.is_empty():
				return  # a second finger must not steal the active drag
			var gate := _gate_at(st.position)
			if gate.is_empty():
				point_clicked.emit(to_world(st.position))
			else:
				_touch_index = st.index
				_begin_drag(gate)
			accept_event()
		elif not _drag_gate.is_empty() and st.index == _touch_index:
			_end_drag()
			accept_event()
	elif event is InputEventScreenDrag:
		var sd := event as InputEventScreenDrag
		if not _drag_gate.is_empty() and sd.index == _touch_index:
			gate_dragged.emit(_drag_gate, to_world(sd.position))
			accept_event()
