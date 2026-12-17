class_name RaceSteeringEditor
extends Control

signal closed

const PRESET_LABELS := ["低灵敏度", "中灵敏度", "高灵敏度"]

var _profile: DriverProfile
var _presets: Array[Button] = []
var _graph: CurveGraph
var _full_time: Label

func setup(profile: DriverProfile, during_race := false) -> void:
	_profile = profile
	mouse_filter = Control.MOUSE_FILTER_STOP
	if during_race:
		var shade := ColorRect.new()
		shade.color = Color(0.04, 0.028, 0.055, 0.72)
		shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(shade)
		shade.set_anchors_and_offsets_preset(PRESET_FULL_RECT)

	var bounds := Rect2(0.18, 0.097, 0.64, 0.0) if during_race else Rect2(0.075, 0.097, 0.60, 0.0)
	var pane := RaceUI.card(self, bounds, Vector4.ZERO, 0.96, 24)
	pane.add_theme_constant_override("separation", 13)
	var heading := RaceUI.box_horizontal()
	pane.add_child(heading)
	heading.add_child(RaceUI.label("键盘转向", 32))
	RaceUI.space(heading, 0, true, true)
	_full_time = RaceUI.label("", 17, RaceUI.AMBER)
	_full_time.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	heading.add_child(_full_time)
	RaceUI.line(pane)

	var presets := RaceUI.box_horizontal(8)
	pane.add_child(presets)
	for index in PRESET_LABELS.size():
		var button := RaceUI.button(PRESET_LABELS[index], false, 44)
		button.toggle_mode = true
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.pressed.connect(_select_preset.bind(index))
		presets.add_child(button)
		_presets.append(button)

	_graph = CurveGraph.new()
	_graph.profile = profile
	_graph.changed.connect(_refresh)
	pane.add_child(_graph)

	var actions := RaceUI.box_horizontal()
	pane.add_child(actions)
	var hint := RaceUI.label("上下拖动圆点  ·  %.2f 秒" % DriverProfile.KEYBOARD_STEER_INTERVAL, 15, RaceUI.SUBTLE)
	hint.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	actions.add_child(hint)
	RaceUI.space(actions, 0, true, true)
	var done := RaceUI.button("完成", true, 44)
	done.pressed.connect(closed.emit)
	actions.add_child(done)
	_refresh()

func _select_preset(index: int) -> void:
	_graph.finish_drag()
	_profile.use_keyboard_steer_preset(index)
	_refresh()

func _refresh() -> void:
	var curve := _profile.keyboard_steer_curve
	_full_time.text = "%.2f 秒打满" % _profile.keyboard_steer_full_time()
	_graph.queue_redraw()
	for index in _presets.size():
		_presets[index].set_pressed_no_signal(curve == DriverProfile.keyboard_steer_preset(index))

class CurveGraph extends Control:
	signal changed

	const GRID := Color("#3a303e")
	const MINOR_GRID := Color("#241e2a")
	const AXIS := Color("#786471")
	const HANDLE_BACKGROUND := Color("#17131d")
	const HIT_RADIUS := 13.0

	var profile: DriverProfile
	var _hover := -1
	var _selected := -1
	var _drag_offset := 0.0
	var _dragging := false
	var _before_drag: PackedFloat64Array
	var _panel := RaceUI.flat(HANDLE_BACKGROUND, Color("#554454"), 7)

	func _ready() -> void:
		custom_minimum_size = Vector2(430.0, 336.0)
		focus_mode = Control.FOCUS_ALL
		accessibility_name = "键盘转向"
		mouse_exited.connect(_clear_hover)
		focus_entered.connect(func() -> void:
			_selected = maxi(_selected, 0)
			queue_redraw()
		)
		focus_exited.connect(queue_redraw)

	func _plot() -> Rect2:
		return Rect2(68.0, 46.0, size.x - 96.0, size.y - 111.0)

	func _point(plot: Rect2, tick: int, percent: float) -> Vector2:
		return Vector2(plot.position.x + plot.size.x * tick / DriverProfile.KEYBOARD_STEER_POINTS,
			plot.end.y - plot.size.y * percent * 0.01)

	func _draw() -> void:
		draw_style_box(_panel, Rect2(Vector2.ZERO, size))
		var plot := _plot()
		var font := RaceUI.body_font()
		var curve := profile.keyboard_steer_curve
		var samples := PackedVector2Array([_point(plot, 0, 0)])
		for index in curve.size():
			samples.append(_point(plot, index + 1, curve[index]))

		draw_string(font, Vector2(18.0, 26.0), "转向百分比", HORIZONTAL_ALIGNMENT_LEFT, -1, 15, RaceUI.SUBTLE)
		for percent in [0, 25, 50, 75, 100]:
			var left := _point(plot, 0, percent)
			draw_line(left, Vector2(plot.end.x, left.y), GRID, 1.0)
			draw_string(font, left + Vector2(0.0, 5.0) - Vector2(56.0, 0.0), "%d%%" % percent,
				HORIZONTAL_ALIGNMENT_RIGHT, 44.0, 14, RaceUI.SUBTLE)
		for tick in samples.size():
			var top := _point(plot, tick, 100)
			var bottom := _point(plot, tick, 0)
			var major := tick % DriverProfile.KEYBOARD_STEER_POINTS_PER_TENTH == 0
			draw_line(top, bottom, GRID if major else MINOR_GRID, 1.0)
			if major:
				var label := "%.1f" % (tick * DriverProfile.KEYBOARD_STEER_INTERVAL) if tick > 0 else "0"
				draw_string(font, bottom + Vector2(-18.0, 23.0), label,
					HORIZONTAL_ALIGNMENT_CENTER, 36.0, 14, RaceUI.SUBTLE)
		draw_string(font, Vector2(0.0, size.y - 14.0), "按住时间 / 秒",
			HORIZONTAL_ALIGNMENT_RIGHT, plot.end.x, 15, RaceUI.SUBTLE)

		var first := 0
		while first + 1 < samples.size() - 1 and is_equal_approx(samples[first + 1].y, plot.end.y):
			first += 1
		var fill := samples.slice(first)
		fill.append(plot.end)
		draw_colored_polygon(fill, Color("#ef634a22"))
		draw_line(plot.position, Vector2(plot.position.x, plot.end.y), AXIS, 1.0, true)
		draw_line(Vector2(plot.position.x, plot.end.y), plot.end, AXIS, 1.0, true)
		draw_polyline(samples, Color(0.94, 0.39, 0.29, 0.13), 7.0, true)
		draw_polyline(samples, RaceUI.AMBER, 2.5, true)

		var active := _selected if _dragging or (_hover < 0 and has_focus()) else _hover
		if active >= 0:
			var point := samples[active + 1]
			draw_line(Vector2(point.x, plot.position.y), Vector2(point.x, plot.end.y), AXIS, 1.0, true)
			var percent := ("%.1f" % curve[active]).trim_suffix(".0")
			var readout := "%.2f 秒  ·  %s%%" % [(active + 1) * DriverProfile.KEYBOARD_STEER_INTERVAL, percent]
			draw_string(font, Vector2(0.0, 26.0), readout, HORIZONTAL_ALIGNMENT_RIGHT, plot.end.x, 16, RaceUI.AMBER)
		draw_circle(samples[0], 3.0, RaceUI.SUBTLE, true, -1.0, true)
		draw_circle(samples[-1], 3.0, RaceUI.SUBTLE, true, -1.0, true)
		for index in curve.size() - 1:
			var point := samples[index + 1]
			var major := (index + 1) % DriverProfile.KEYBOARD_STEER_POINTS_PER_TENTH == 0
			var radius := 3.3 if major else 2.3
			draw_circle(point, radius + 0.8, HANDLE_BACKGROUND, true, -1.0, true)
			draw_circle(point, radius, RaceUI.AMBER, false, 1.2, true)
		if active >= 0:
			draw_circle(samples[active + 1], 6.8, HANDLE_BACKGROUND, true, -1.0, true)
			draw_circle(samples[active + 1], 5.0, RaceUI.AMBER, true, -1.0, true)

	func _point_near(position: Vector2) -> int:
		var plot := _plot()
		var tick := roundi((position.x - plot.position.x) * DriverProfile.KEYBOARD_STEER_POINTS / plot.size.x)
		if tick <= 0 or tick >= DriverProfile.KEYBOARD_STEER_POINTS:
			return -1
		var point := _point(plot, tick, profile.keyboard_steer_curve[tick - 1])
		return tick - 1 if position.distance_to(point) <= HIT_RADIUS else -1

	func _gui_input(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
			if event.pressed:
				var index := _point_near(event.position)
				if index < 0:
					return
				_selected = index
				_dragging = true
				_before_drag = profile.keyboard_steer_curve.duplicate()
				_drag_offset = event.position.y - _point(_plot(), index + 1, _before_drag[index]).y
				grab_focus()
			elif _dragging:
				finish_drag()
			accept_event()
			queue_redraw()
		elif event is InputEventMouseMotion:
			if _dragging:
				var plot := _plot()
				var percent := roundi((plot.end.y - event.position.y + _drag_offset) * 100.0 / plot.size.y)
				_set_percent(clampi(percent, 0, 100))
			else:
				_hover = _point_near(event.position)
				mouse_default_cursor_shape = CURSOR_VSIZE if _hover >= 0 else CURSOR_ARROW
				queue_redraw()
		elif event is InputEventKey and event.pressed and not _dragging:
			_edit_with_keys(event)

	func _edit_with_keys(event: InputEventKey) -> void:
		var index := maxi(_selected, 0)
		match event.keycode:
			KEY_LEFT, KEY_RIGHT:
				var offset := -1 if event.keycode == KEY_LEFT else 1
				_selected = clampi(index + offset, 0, DriverProfile.KEYBOARD_STEER_POINTS - 2)
			KEY_UP, KEY_DOWN:
				_selected = index
				var offset := 1 if event.keycode == KEY_UP else -1
				_set_percent(clampf(profile.keyboard_steer_curve[index] + offset, 0.0, 100.0))
				profile.save_local()
			_:
				return
		_hover = -1
		accept_event()
		queue_redraw()

	func _set_percent(percent: float) -> void:
		if profile.keyboard_steer_curve[_selected] == percent:
			return
		if _dragging:
			profile.keyboard_steer_curve = _before_drag.duplicate()
		profile.set_keyboard_steer_point(_selected, percent)
		changed.emit()

	func finish_drag() -> void:
		if not _dragging:
			return
		_dragging = false
		if profile.keyboard_steer_curve != _before_drag:
			profile.save_local()
		queue_redraw()

	func _clear_hover() -> void:
		_hover = -1
		queue_redraw()

	func _notification(what: int) -> void:
		if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
			finish_drag()

	func _exit_tree() -> void:
		finish_drag()
