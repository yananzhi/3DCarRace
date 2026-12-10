class_name RaceTouchDrive
extends Control

signal action(event: String)

enum Pedal { HANDBRAKE, BOOST, BRAKE, GAS }

const PEDAL_LABELS := ["手刹", "氮气", "脚刹", "油门"]
const PEDAL_COLORS := [RaceUI.AMBER, RaceUI.ICE, RaceUI.HOT, RaceUI.TEXT]
const PEDAL_CORNERS := [10, 16, 34, 16]
const ACTION_LABELS := ["暂停", "视角", "车灯", "回检查点"]
const ACTIONS := ["toggle_pause", "camera", "lights", "reset"]

var steering := 0.0
var pedal := -1
var _steering_finger := -1
var _pedal_finger := -1
var _origin_x := 0.0
var _steering_zone := Rect2()
var _pedal_zones: Array[Rect2] = []
var _action_zones: Array[Rect2] = []
var _pedal_styles: Array[StyleBoxFlat] = []
var _pressed_styles: Array[StyleBoxFlat] = []
var _steering_style := RaceUI.flat(Color("#89191a23"), RaceUI.SUBTLE, 24)
var _action_style := RaceUI.flat(Color("#d31c1a22"), Color("#735260"), 12)

func _ready() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	for index in PEDAL_LABELS.size():
		_pedal_styles.append(RaceUI.flat(Color("#b5181720"), PEDAL_COLORS[index], PEDAL_CORNERS[index]))
		_pressed_styles.append(RaceUI.flat(PEDAL_COLORS[index], Color.TRANSPARENT, PEDAL_CORNERS[index]))
	resized.connect(_layout)
	visibility_changed.connect(_visibility_changed)
	_layout()
	_visibility_changed()

func _layout() -> void:
	var margin := 28.0
	var gap := 14.0
	var width := clampf(size.x * 0.095, 98.0, 128.0)
	var height := clampf(size.y * 0.133, 74.0, 100.0)
	var bottom := size.y - margin
	_steering_zone = Rect2(margin, bottom - 144.0, minf(size.x * 0.26, 320.0), 144.0)
	_pedal_zones.clear()
	var left := size.x - margin - 2.0 * width - gap
	var top := bottom - 2.0 * height - gap
	for index in PEDAL_LABELS.size():
		_pedal_zones.append(Rect2(left + (width + gap) * (index % 2),
			top + (height + gap) * floori(index / 2.0), width, height))
	_action_zones.clear()
	var action_width := 102.0
	var actions_width := ACTIONS.size() * action_width + (ACTIONS.size() - 1) * gap
	for index in ACTIONS.size():
		_action_zones.append(Rect2((size.x - actions_width) * 0.5 + index * (action_width + gap),
			18.0, action_width, 62.0))
	_clear_input()

func _visibility_changed() -> void:
	set_process_input(is_visible_in_tree())
	if not is_visible_in_tree():
		_clear_input()

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_APPLICATION_PAUSED:
		_clear_input()

func _clear_input() -> void:
	_steering_finger = -1
	_pedal_finger = -1
	steering = 0.0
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
			var travel := _steering_zone.size.x * 0.31
			var delta := drag.position.x - _origin_x
			steering = signf(delta) * clampf((absf(delta) - 5.0) / travel, 0.0, 1.0)
		elif drag.index == _pedal_finger:
			pedal = _pedal_at(drag.position)
		else:
			return
		queue_redraw()
		get_viewport().set_input_as_handled()

func _touch(event: InputEventScreenTouch) -> bool:
	if not event.pressed or event.canceled:
		if event.index == _steering_finger:
			_steering_finger = -1
			steering = 0.0
		elif event.index == _pedal_finger:
			_pedal_finger = -1
			pedal = -1
		else:
			return false
	elif _steering_zone.has_point(event.position) and _steering_finger == -1:
		_steering_finger = event.index
		_origin_x = event.position.x
	elif _pedal_finger == -1 and _pedal_at(event.position) != -1:
		_pedal_finger = event.index
		pedal = _pedal_at(event.position)
	else:
		for index in _action_zones.size():
			if _action_zones[index].has_point(event.position):
				action.emit(ACTIONS[index])
				return true
		return false
	queue_redraw()
	return true

func _pedal_at(point: Vector2) -> int:
	for index in _pedal_zones.size():
		# Keep adjacent cells continuous so one swipe can move between pedals.
		if _pedal_zones[index].grow(7.0).has_point(point):
			return index
	return -1

func _draw() -> void:
	draw_style_box(_steering_style, _steering_zone)
	var center := _steering_zone.get_center()
	draw_line(center - Vector2(85.0, 6.0), center + Vector2(85.0, -6.0), RaceUI.SUBTLE, 2.0, true)
	draw_circle(center + Vector2(steering * 84.0, -6.0), 17.0,
		RaceUI.ICE if _steering_finger != -1 else RaceUI.TEXT, false, 3.0, true)
	_draw_caption("转向", Rect2(_steering_zone.position.x, center.y + 24.0, _steering_zone.size.x, 26.0),
		20, RaceUI.TEXT)
	for index in _pedal_zones.size():
		var pressed := index == pedal
		draw_style_box(_pressed_styles[index] if pressed else _pedal_styles[index], _pedal_zones[index])
		_draw_caption(PEDAL_LABELS[index], _pedal_zones[index], 25, RaceUI.INK if pressed else PEDAL_COLORS[index])
	for index in _action_zones.size():
		draw_style_box(_action_style, _action_zones[index])
		_draw_caption(ACTION_LABELS[index], _action_zones[index], 20, RaceUI.TEXT)

func _draw_caption(text: String, bounds: Rect2, font_size: int, color: Color) -> void:
	var font := RaceUI.body_font()
	var baseline := bounds.get_center().y + (font.get_ascent(font_size) - font.get_descent(font_size)) * 0.5
	draw_string(font, Vector2(bounds.position.x, baseline), text, HORIZONTAL_ALIGNMENT_CENTER, bounds.size.x,
		font_size, color)
