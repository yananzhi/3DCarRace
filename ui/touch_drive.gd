class_name RaceTouchDrive
extends Control

signal action(event: String)

enum Pedal { BOOST, BRAKE, COAST, GRIP, DRIFT }

const PEDAL_LABELS := ["氮气", "脚刹"]
const PEDAL_COLORS := [RaceUI.ICE, RaceUI.AMBER]
const PEDAL_SCALE := 2.0
const PEDAL_GAP := 40.0
const PEDAL_TOUCH_PADDING := 7.0 * PEDAL_SCALE
const ACTION_LABELS := ["暂停", "视角", "车灯", "回检查点"]
const ACTIONS := ["toggle_pause", "camera", "lights", "reset"]

var steering := 0.0
var aero := false
var flying := false
var wing_open := false
var pitch := 0.0
var grip := false
var drift := false
var _origin_y := 0.0
var _wing_zone: Rect2
var _drift_zone: Rect2
var _tap_x := 0.0
var _tap_ms := 0
var pedal := -1
var coast_pedal := false
var vortex_unlocked := false:
	set(value):
		if vortex_unlocked != value:
			vortex_unlocked = value
			queue_redraw()
var _coast_zone := Rect2()
var _steering_finger := -1
var _pedal_fingers: Dictionary[int, int] = {}
var _origin_x := 0.0
var _steering_panel := Rect2()
var _steering_travel := 168.0
var _app_focused := true
var _app_paused := false
var _pedal_zones: Array[Rect2] = []
var _action_zones: Array[Rect2] = []
var _pedal_styles: Array[StyleBoxFlat] = []
var _pressed_styles: Array[StyleBoxFlat] = []
var _steering_style := RaceUI.flat(Color("#191620cb"), Color("#705e7280"), 18)
var _rail_style := RaceUI.flat(Color("#0e0d16de"), Color("#6c596e82"), 11)
var _action_style := RaceUI.flat(Color("#1c1a22d3"), Color("#735260"), 12)

func _ready() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	_steering_style.shadow_color = Color("#07040b85")
	_steering_style.shadow_size = 6
	_steering_style.shadow_offset = Vector2(0.0, 5.0)
	for index in PEDAL_LABELS.size():
		var accent: Color = PEDAL_COLORS[index]
		var corner := 24 if index == Pedal.BOOST else 48
		var base := RaceUI.flat(Color("#191720e6").lerp(accent, 0.10), Color(accent, 0.50), corner)
		base.shadow_color = Color("#050308b2")
		base.shadow_size = 6
		base.shadow_offset = Vector2(0.0, 5.0)
		_pedal_styles.append(base)
		_pressed_styles.append(RaceUI.flat(accent, Color(accent.lightened(0.5), 0.9), corner))
	resized.connect(_layout)
	visibility_changed.connect(_update_input_capture)
	_layout()
	_update_input_capture()

func _layout() -> void:
	var margin := 28.0
	var bottom := size.y - margin
	_steering_travel = clampf(size.x * 0.145, 168.0, 225.0)
	_steering_panel = Rect2(margin, bottom - 112.0, _steering_travel * 2.0 + 84.0, 112.0)

	var width := clampf(size.x * 0.103, 112.0, 140.0) * PEDAL_SCALE
	var base_brake_height := clampf(size.y * 0.15, 94.0, 112.0)
	var brake_height := base_brake_height * PEDAL_SCALE
	var boost_height := (base_brake_height - 12.0) * PEDAL_SCALE
	var right := size.x - margin - width
	var brake_y := bottom - brake_height
	_pedal_zones.clear()
	_pedal_zones.append(Rect2(right, brake_y - PEDAL_GAP - boost_height, width, boost_height))
	_pedal_zones.append(Rect2(right, brake_y, width, brake_height))
	_coast_zone = Rect2(right - 164.0, _pedal_zones[0].get_center().y - 55.0, 136.0, 110.0)
	if aero:
		var x := right - 124.0
		var y := _pedal_zones[0].position.y
		_wing_zone = Rect2(x, y, 108, 78)
		_coast_zone = Rect2(x, y + 91, 108, 78)
		_drift_zone = Rect2(x, y + 182, 108, 78)

	_action_zones.clear()
	var gap := 14.0
	var action_width := 102.0
	var actions_width := ACTIONS.size() * action_width + (ACTIONS.size() - 1) * gap
	for index in ACTIONS.size():
		_action_zones.append(Rect2((size.x - actions_width) * 0.5 + index * (action_width + gap),
			18.0, action_width, 62.0))
	_clear_input()

func can_drive() -> bool:
	return is_visible_in_tree() and _app_focused and not _app_paused

func _update_input_capture() -> void:
	set_process_input(can_drive())
	if not can_drive():
		_clear_input()

func _notification(what: int) -> void:
	match what:
		NOTIFICATION_APPLICATION_FOCUS_OUT:
			_app_focused = false
		NOTIFICATION_APPLICATION_FOCUS_IN:
			_app_focused = true
		NOTIFICATION_APPLICATION_PAUSED:
			_app_paused = true
		NOTIFICATION_APPLICATION_RESUMED:
			_app_paused = false
		_:
			return
	_update_input_capture()

func _clear_input() -> void:
	_steering_finger = -1
	_pedal_fingers.clear()
	steering = 0.0
	pitch = 0.0
	grip = false
	drift = false
	pedal = -1
	queue_redraw()

func _input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		var point := make_input_local(event) as InputEventScreenTouch
		if _touch(point):
			get_viewport().set_input_as_handled()
	elif event is InputEventScreenDrag:
		var drag := make_input_local(event) as InputEventScreenDrag
		if drag.index == _steering_finger:
			steering = clampf((drag.position.x - _origin_x) / _steering_travel, -1.0, 1.0)
			pitch = clampf((_origin_y - drag.position.y) / 95.0, -1, 1)
		elif _pedal_fingers.has(drag.index):
			var next := _pedal_at(drag.position)
			# A finger already coasting when the button changes must lift before firing.
			if _pedal_fingers[drag.index] == Pedal.COAST and next == Pedal.BOOST:
				return
			_pedal_fingers[drag.index] = next
			_update_pedal()
		else:
			return
		queue_redraw()
		get_viewport().set_input_as_handled()

func _touch(event: InputEventScreenTouch) -> bool:
	if not event.pressed or event.canceled:
		if event.index == _steering_finger:
			_steering_finger = -1
			steering = 0.0
			pitch = 0.0
		elif _pedal_fingers.erase(event.index):
			_update_pedal()
		else:
			return false
	else:
		for index in _action_zones.size():
			if _action_zones[index].has_point(event.position):
				action.emit(ACTIONS[index])
				return true
		if aero and _wing_zone.has_point(event.position):
			action.emit("wings")
			return true
		var target := _pedal_at(event.position)
		if target != -1:
			_pedal_fingers[event.index] = target
			_update_pedal()
		elif _steering_finger == -1 and Rect2(0.0, 0.0, size.x * 0.5, size.y).has_point(event.position):
			_steering_finger = event.index
			_origin_x = event.position.x
			_origin_y = event.position.y
			if aero:
				var now := Time.get_ticks_msec()
				if _tap_ms > 0 and now - _tap_ms < 260 and absf(_origin_x - _tap_x) < 55.0:
					action.emit("dash_left" if _origin_x < _rail_center().x else "dash_right")
					_tap_ms = 0
				else:
					_tap_x = _origin_x
					_tap_ms = now
		else:
			return false
	queue_redraw()
	return true

func _pedal_at(point: Vector2) -> int:
	if aero and _coast_zone.has_point(point):
		return Pedal.GRIP
	if aero and _drift_zone.has_point(point):
		return Pedal.DRIFT
	if vortex_unlocked and _coast_zone.grow(PEDAL_TOUCH_PADDING).has_point(point):
		return Pedal.COAST
	for index in _pedal_zones.size():
		if _pedal_zones[index].grow(PEDAL_TOUCH_PADDING).has_point(point):
			if index == Pedal.BOOST and coast_pedal and not vortex_unlocked:
				return Pedal.COAST
			return index
	return -1

func _update_pedal() -> void:
	grip = _pedal_fingers.values().has(Pedal.GRIP)
	drift = _pedal_fingers.values().has(Pedal.DRIFT)
	pedal = -1
	for held in _pedal_fingers.values():
		if held == Pedal.BRAKE:
			pedal = Pedal.BRAKE
			return
		if held == Pedal.COAST:
			pedal = Pedal.COAST
		elif held == Pedal.BOOST and pedal != Pedal.COAST:
			pedal = Pedal.BOOST

func _rail_center() -> Vector2:
	return _steering_panel.get_center() - Vector2(0.0, 72.0 if flying else 8.0)

func _steering_thumb() -> Vector2:
	return _rail_center() + Vector2(steering * _steering_travel, -pitch * 95.0 if flying else 0.0)

func _draw() -> void:
	_draw_steering()
	if aero:
		_aux_button(_wing_zone, "收翼" if wing_open else "展翼", wing_open)
		_aux_button(_coast_zone, "气刹" if flying else "吸附", grip)
		_aux_button(_drift_zone, "漂移", drift)
	for index in _pedal_zones.size():
		_draw_pedal(index)
	if vortex_unlocked:
		var held := pedal == Pedal.COAST
		draw_style_box(_pressed_styles[Pedal.BOOST] if held else _pedal_styles[Pedal.BOOST], _coast_zone)
		_draw_caption("松油", _coast_zone, 32, RaceUI.INK if held else RaceUI.TEXT)
	for index in _action_zones.size():
		draw_style_box(_action_style, _action_zones[index])
		_draw_caption(ACTION_LABELS[index], _action_zones[index], 20, RaceUI.TEXT)

func _aux_button(box: Rect2, title: String, pressed: bool) -> void:
	draw_style_box(_pressed_styles[0] if pressed else _pedal_styles[0], box)
	_draw_caption(title, box, 25, RaceUI.INK if pressed else RaceUI.ICE)

func _draw_steering() -> void:
	var center := _rail_center()
	var thumb := _steering_thumb()
	var active := _steering_finger != -1
	var accent := RaceUI.AMBER if active else RaceUI.TEXT
	if flying:
		draw_circle(center, 105, Color("#19162099"))
		draw_line(center - Vector2(0, 95), center + Vector2(0, 95), RaceUI.ICE, 2)
	draw_style_box(_steering_style, _steering_panel)
	draw_style_box(_rail_style, Rect2(center - Vector2(_steering_travel + 13.0, 11.0),
		Vector2((_steering_travel + 13.0) * 2.0, 22.0)))
	if active:
		draw_line(center, thumb, RaceUI.AMBER, 5.0, true)
	for tick in range(-8, 9):
		var major := tick % 4 == 0
		var mark := center + Vector2(tick * _steering_travel / 8.0, 19.0)
		var mark_color := RaceUI.AMBER if tick == 0 else Color(RaceUI.SUBTLE, 0.76 if major else 0.4)
		draw_line(mark, mark + Vector2(0.0, 8.0 if major else 4.0), mark_color, 2.0, true)
	draw_circle(thumb + Vector2(0.0, 3.0), 26.0, Color("#06050ab1"), true, -1.0, true)
	draw_circle(thumb, 25.0, Color("#252430"), true, -1.0, true)
	draw_circle(thumb, 24.0, accent, false, 2.0, true)
	draw_circle(thumb, 18.0, Color("#493b4a"), false, 1.5, true)
	draw_arc(thumb, 21.0, 3.7, 5.65, 18, Color(accent, 0.45), 2.0, true)
	for offset: float in [-6.0, 0.0, 6.0]:
		draw_line(thumb + Vector2(offset, -6.0), thumb + Vector2(offset, 6.0), accent, 2.0, true)
	_draw_caption("转向 / 升降" if flying else "转向", Rect2(_steering_panel.position.x, center.y + 28.0,
		_steering_panel.size.x, 24.0), 17, RaceUI.SUBTLE)

func _draw_pedal(index: int) -> void:
	var coast := index == Pedal.BOOST and coast_pedal and not vortex_unlocked
	var pressed := pedal == Pedal.COAST if coast else index == pedal
	var box := _pedal_zones[index]
	if pressed:
		box.position.y += 4.0 * PEDAL_SCALE
		box.size.y -= 4.0 * PEDAL_SCALE
	var accent: Color = PEDAL_COLORS[index]
	var ink := RaceUI.INK if pressed else accent
	draw_style_box(_pressed_styles[index] if pressed else _pedal_styles[index], box)
	var center := Vector2(box.get_center().x, box.position.y + box.size.y * 0.36)
	draw_set_transform(center, 0.0, Vector2.ONE * PEDAL_SCALE)
	draw_line(Vector2(-46.0, 0.0), Vector2(-35.0, 0.0), Color(ink, 0.65), 2.0, true)
	draw_line(Vector2(35.0, 0.0), Vector2(46.0, 0.0), Color(ink, 0.65), 2.0, true)
	if coast:
		for y in [-9, 4]:
			draw_polyline(PackedVector2Array([Vector2(-15,y), Vector2(0,y+9), Vector2(15,y)]), ink, 3.0, true)
	elif index == Pedal.BOOST:
		var bolt := PackedVector2Array([
			Vector2(3.0, -19.0), Vector2(-16.0, 3.0), Vector2(-3.0, 3.0), Vector2(-7.0, 19.0),
			Vector2(15.0, -4.0), Vector2(3.0, -4.0), Vector2(8.0, -19.0),
		])
		draw_colored_polygon(bolt, ink)
	else:
		var pad := PackedVector2Array([Vector2(-10.0, -17.0), Vector2(16.0, -17.0),
			Vector2(10.0, 17.0), Vector2(-16.0, 17.0), Vector2(-10.0, -17.0)])
		draw_polyline(pad, ink, 2.5, true)
		for groove: float in [-8.0, 0.0, 8.0]:
			var x := -groove * 0.17
			draw_line(Vector2(x - 7.0, groove), Vector2(x + 7.0, groove), ink, 2.0, true)
	draw_set_transform(Vector2.ZERO)
	var caption: String = "松油" if coast else PEDAL_LABELS[index]
	if index == Pedal.BOOST and aero:
		caption = "喷气"
	if index == Pedal.BOOST and vortex_unlocked:
		caption = "超涡旋"
	_draw_caption(caption, Rect2(box.position.x, box.position.y + box.size.y * 0.61,
		box.size.x, box.size.y * 0.29), roundi(22.0 * PEDAL_SCALE), RaceUI.INK if pressed else RaceUI.TEXT)

func _draw_caption(text: String, bounds: Rect2, font_size: int, color: Color) -> void:
	var font := RaceUI.body_font()
	var baseline := bounds.get_center().y + (font.get_ascent(font_size) - font.get_descent(font_size)) * 0.5
	draw_string(font, Vector2(bounds.position.x, baseline), text, HORIZONTAL_ALIGNMENT_CENTER, bounds.size.x,
		font_size, color)
