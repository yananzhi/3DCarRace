class_name RaceKeyEditor
extends Control

signal closed

var _profile: DriverProfile
var _buttons: Array[Button] = []
var _status: Label
var _clear: Button
var _cancel: Button
var _action := -1
var _slot := 0

func setup(profile: DriverProfile, during_race := false) -> void:
	_profile = profile
	mouse_filter = Control.MOUSE_FILTER_STOP
	if during_race:
		var shade := ColorRect.new()
		shade.color = Color(0.035, 0.024, 0.045, 0.68)
		shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(shade)
		shade.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	var bounds := Rect2(0.275, 0.048, 0.45, 0.904) if during_race else Rect2(0.06, 0.048, 0.50, 0.904)
	var pane := RaceUI.card(self, bounds, Vector4.ZERO, 0.95, 13)
	pane.add_theme_constant_override("separation", 6)
	pane.add_child(RaceUI.label("键位设置", 30))
	pane.add_child(RaceUI.label("点一下键位，再按新键。", 16, RaceUI.SUBTLE))
	RaceUI.line(pane)

	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 9)
	grid.add_theme_constant_override("v_separation", 4)
	grid.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	pane.add_child(scroll)
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(grid)
	grid.add_child(RaceUI.label("操作", 15, RaceUI.MUTED))
	grid.add_child(RaceUI.label("主键", 15, RaceUI.MUTED))
	grid.add_child(RaceUI.label("备用键", 15, RaceUI.MUTED))
	for action in RaceKeyBindings.NAMES.size():
		var name_label := RaceUI.label(RaceKeyBindings.LABELS[action], 16)
		name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		grid.add_child(name_label)
		for slot in 2:
			var button := _key_button()
			button.pressed.connect(_begin_capture.bind(action, slot))
			grid.add_child(button)
			_buttons.append(button)

	var row := RaceUI.box_horizontal(6)
	pane.add_child(row)
	_status = RaceUI.label("", 15, RaceUI.AMBER)
	_status.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_status.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	row.add_child(_status)
	_clear = RaceUI.button("清除", false, 33)
	_clear.pressed.connect(_clear_key)
	row.add_child(_clear)
	_cancel = RaceUI.button("取消", false, 33)
	_cancel.pressed.connect(func() -> void: _finish_capture(""))
	row.add_child(_cancel)

	RaceUI.line(pane)
	var actions := RaceUI.box_horizontal()
	pane.add_child(actions)
	var reset := RaceUI.button("恢复默认")
	reset.pressed.connect(_restore_defaults)
	actions.add_child(reset)
	RaceUI.space(actions, 0, true, true)
	var back := RaceUI.button("完成", true)
	back.pressed.connect(func() -> void: closed.emit())
	actions.add_child(back)
	_refresh()

func _key_button() -> Button:
	var button := RaceUI.button("", false, 30)
	button.custom_minimum_size.x = 106
	button.add_theme_font_size_override("font_size", 15)
	button.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	for style_name in ["normal", "hover", "pressed", "disabled", "focus"]:
		var style := button.get_theme_stylebox(style_name).duplicate() as StyleBox
		style.content_margin_top = 3
		style.content_margin_bottom = 3
		button.add_theme_stylebox_override(style_name, style)
	return button

func _refresh() -> void:
	for action in RaceKeyBindings.NAMES.size():
		for slot in 2:
			var capturing := action == _action and slot == _slot
			var code := _profile.keys.key_at(action, slot)
			_buttons[action * 2 + slot].text = "按新键…" if capturing else RaceKeyBindings.key_label(code)
	_clear.visible = _action >= 0
	_clear.disabled = _action < 0 or not _profile.keys.can_clear(_action, _slot)
	_cancel.visible = _action >= 0

func _begin_capture(action: int, slot: int) -> void:
	_action = action
	_slot = slot
	_status.text = "给「%s」设置按键" % RaceKeyBindings.LABELS[action]
	_refresh()

func _finish_capture(message: String) -> void:
	_action = -1
	_status.text = message
	_refresh()

func _clear_key() -> void:
	if _profile.keys.clear_key(_action, _slot):
		_profile.save_local()
		_finish_capture("已清除")

func _restore_defaults() -> void:
	_profile.keys.restore_defaults()
	_profile.save_local()
	_finish_capture("已恢复默认键位")

func _input(event: InputEvent) -> void:
	if not is_visible_in_tree() or not event is InputEventKey or not event.pressed:
		return
	var code := RaceKeyBindings.event_code(event)
	if _action < 0:
		if code == KEY_ESCAPE and not event.echo:
			get_viewport().set_input_as_handled()
			closed.emit()
		return
	get_viewport().set_input_as_handled()
	if event.echo or not RaceKeyBindings.is_key(code):
		return

	var other := _profile.keys.bound_action(code)
	if not _profile.keys.assign(_action, _slot, code):
		_status.text = "已用于「%s」，可交换主键" % RaceKeyBindings.LABELS[other]
		return
	_profile.save_local()
	_finish_capture("已调整「%s」的键位" % RaceKeyBindings.LABELS[other] if other >= 0 and other != _action else "已保存")
