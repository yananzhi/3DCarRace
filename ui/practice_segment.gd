extends Control
## Pause-menu A/B editor. Selection is measured along the live route, so it
## works before a lap has been recorded and does not mutate the racing car.

signal back_requested
signal start_requested(a: float, b: float, countdown: float)
signal end_requested

const Preview := preload("res://ui/driving_analysis/segment_preview.gd")

var _track: RaceTrack
var _map: RoutePlot
var _timeline: TimelineScrub
var _preview: Preview
var _countdown: SpinBox
var _range_label: Label
var _start: Button
var _stations := PackedFloat64Array()
var _a := 0.0
var _b := 0.0
var _which := "a"
var _preview_station := 0.0
var _gate_buttons: Dictionary = {}

func setup(track: RaceTrack, spec: TrackSpec, quality: int, a: float, b: float,
		seconds: float, active: bool) -> void:
	_track = track
	_a = fposmod(a, track.length)
	_b = fposmod(b, track.length)
	mouse_filter = Control.MOUSE_FILTER_STOP
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var background := ColorRect.new()
	background.color = RaceUI.PAGE
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(background)
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 22)
	add_child(margin)
	var column := RaceUI.box_vertical(10)
	margin.add_child(column)
	var header := RaceUI.box_horizontal(8)
	column.add_child(header)
	header.add_child(RaceUI.label("赛段循环练习", 28))
	RaceUI.space(header, 0, true, true)
	var back := _button(header, "← 返回比赛菜单")
	back.pressed.connect(func() -> void: back_requested.emit())
	var help := RaceUI.label("拖动地图或进度条上的 A（起点）、B（终点），在右侧确认路面位置。", 17, RaceUI.SUBTLE)
	help.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(help)
	var body := HBoxContainer.new()
	body.add_theme_constant_override("separation", 16)
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(body)
	var map_card := RaceUI.surface()
	map_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	map_card.size_flags_stretch_ratio = 1.3
	body.add_child(map_card)
	_map = RoutePlot.new()
	_map.custom_minimum_size = Vector2(260, 180)
	_map.size_flags_vertical = Control.SIZE_EXPAND_FILL
	map_card.add_child(_map)
	var points: Array = []
	for station in range(0, ceili(track.length), 4):
		var pos := track.position_at(float(station))
		points.append(Vector2(pos.x, pos.z))
		_stations.append(float(station))
	_map.set_route_points(points)
	_map.point_clicked.connect(func(point: Vector2) -> void:
		_set_gate(_which, _station_at(point)))
	_map.gate_dragged.connect(func(which: String, point: Vector2) -> void:
		_set_gate(which, _station_at(point)))
	var side := RaceUI.box_vertical(10)
	side.custom_minimum_size.x = 320
	side.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_child(side)
	_preview = Preview.new()
	_preview.preview_height = 216.0
	side.add_child(_preview)
	_preview.configure(spec, quality, track.get_world_3d())
	var choices := RaceUI.box_horizontal(8)
	side.add_child(choices)
	var group := ButtonGroup.new()
	for which in ["a", "b"]:
		var pick := _button(choices, "选择起点 A" if which == "a" else "选择终点 B")
		pick.toggle_mode = true
		pick.button_group = group
		pick.set_pressed_no_signal(which == "a")
		_gate_buttons[which] = pick
		pick.pressed.connect(func() -> void:
			_which = which
			_show_station(_a if which == "a" else _b, which))
	_range_label = RaceUI.label("", 17, RaceUI.SUBTLE)
	_range_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	side.add_child(_range_label)
	var note := RaceUI.label("从 A 点静止起步，到达 B 点后自动返回。\n按复位键（默认 R）回到 A 点重新练习。\n按 ESC 调整或结束练习。", 16, RaceUI.MUTED)
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	side.add_child(note)
	_timeline = TimelineScrub.new()
	_timeline.range_min_us = 0
	_timeline.range_max_us = roundi(track.length * 1000.0) - 1
	_timeline.has_a = true
	_timeline.has_b = true
	_timeline.a_us = roundi(_a * 1000.0)
	_timeline.b_us = roundi(_b * 1000.0)
	_timeline.point_previewed.connect(func(which: String, value: int) -> void:
		_set_gate(which, float(value) / 1000.0))
	_timeline.playhead_changed.connect(func(value: int) -> void:
		var station := float(value) / 1000.0
		if not is_equal_approx(_preview_station, station):
			_show_station(station, ""))
	column.add_child(_timeline)
	var footer := RaceUI.flow(10)
	column.add_child(footer)
	footer.add_child(RaceUI.label("每轮开始倒计时", 18))
	_countdown = SpinBox.new()
	_countdown.min_value = 0
	_countdown.max_value = 30
	_countdown.step = 1
	_countdown.suffix = "秒"
	_countdown.value = seconds
	_countdown.custom_minimum_size = Vector2(120, 44)
	_countdown.add_theme_font_override("font", RaceUI.body_font())
	_countdown.add_theme_font_size_override("font_size", 18)
	footer.add_child(_countdown)
	footer.add_child(RaceUI.label("0 秒直接开始 · 每次回到 A 点均生效", 15, RaceUI.MUTED))
	_start = _button(footer, "开始练习", true)
	_start.pressed.connect(func() -> void:
		_countdown.apply()
		start_requested.emit(_a, _b, _countdown.value))
	if active:
		var end := _button(footer, "结束赛段练习")
		end.pressed.connect(func() -> void: end_requested.emit())
	_refresh_selection()
	_show_station(_a, "a")
	back.grab_focus()

func _button(parent: Container, text: String, primary := false) -> Button:
	var button := RaceUI.button(text, primary, 44)
	button.add_theme_font_size_override("font_size", 17)
	parent.add_child(button)
	return button

func _station_at(point: Vector2) -> float:
	var closest := INF
	var result := 0.0
	for i in _stations.size():
		var a := _map.route[i]
		var b := _map.route[i + 1]
		var delta := b - a
		var weight := clampf((point - a).dot(delta) / maxf(delta.length_squared(), 0.0001), 0.0, 1.0)
		var distance := point.distance_squared_to(a + delta * weight)
		if distance < closest:
			closest = distance
			var end := _stations[i + 1] if i + 1 < _stations.size() else _track.length
			result = lerpf(_stations[i], end, weight)
	return fposmod(result, _track.length)

func _set_gate(which: String, station: float) -> void:
	if which == "a":
		_a = station
	else:
		_b = station
	_which = which
	for key: String in _gate_buttons:
		(_gate_buttons[key] as Button).set_pressed_no_signal(key == which)
	_timeline.a_us = roundi(_a * 1000.0)
	_timeline.b_us = roundi(_b * 1000.0)
	_refresh_selection()
	_show_station(station, which)

func _refresh_selection() -> void:
	var a := _track.position_at(_a)
	var b := _track.position_at(_b)
	_map.a_point = Vector2(a.x, a.z)
	_map.b_point = Vector2(b.x, b.z)
	_map.queue_redraw()
	_timeline.queue_redraw()
	var span := fposmod(_b - _a, _track.length)
	_range_label.text = "A 起点 %.0f m → B 终点 %.0f m\n赛段长度 %.0f m%s" % [
		_a, _b, span, " · 经过起终线" if _b < _a else ""]
	_start.disabled = span < 5.0 or _track.length - span < 5.0
	if _start.disabled:
		_range_label.text += "\nA/B 太近，请至少拉开 5 m。"

func _show_station(station: float, which: String) -> void:
	_preview_station = station
	_timeline.playhead_us = roundi(station * 1000.0)
	_timeline.queue_redraw()
	var position := _track.position_at(station)
	var forward := _track.forward_at(station)
	var yaw := atan2(-forward.x, -forward.z)
	_preview.show_pose({"ok": true, "pos": position, "basis": _track.surface_basis_at(station, yaw)},
		("%s 点" % which.to_upper() if not which.is_empty() else "位置预览") + " · %.0f m" % station)
