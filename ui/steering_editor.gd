class_name RaceSteeringEditor
extends Control

signal closed

const SteeringFile := preload("res://game/keyboard_steer_file.gd")
const PRESET_LABELS := ["低灵敏度", "中灵敏度", "高灵敏度"]
const FILE_FILTERS := ["*.json ; 键盘转向配置"]
const EXPORT_FILENAME := "keyboard_steering.json"

var _profile: DriverProfile
var _presets: Array[Button] = []
var _graph: CurveGraph
var _full_time: Label
var _name_edit: LineEdit
var _save_button: Button
var _profile_count: Label
var _select_all: Button
var _export_button: Button
var _profile_list: VBoxContainer
var _notice_label: Label
var _rows: Array[Dictionary] = []
var _export_selected: Dictionary = {}
var _modal: Control
var _file_dialog: FileDialog

func setup(profile: DriverProfile, during_race := false) -> void:
	_profile = profile
	mouse_filter = Control.MOUSE_FILTER_STOP
	if during_race:
		var shade := ColorRect.new()
		shade.color = Color(0.04, 0.028, 0.055, 0.72)
		shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(shade)
		shade.set_anchors_and_offsets_preset(PRESET_FULL_RECT)

	var pane := RaceUI.card(self, Rect2(0.07, 0.055, 0.86, 0.0), Vector4.ZERO, 0.96, 24)
	pane.add_theme_constant_override("separation", 13)
	var heading := RaceUI.box_horizontal()
	pane.add_child(heading)
	heading.add_child(RaceUI.label("键盘转向", 32))
	RaceUI.space(heading, 0, true, true)
	_full_time = RaceUI.label("", 17, RaceUI.AMBER)
	_full_time.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	heading.add_child(_full_time)
	RaceUI.line(pane)

	var body := RaceUI.box_horizontal(18)
	pane.add_child(body)
	var curve_column := RaceUI.box_vertical(13)
	curve_column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_child(curve_column)

	var presets := RaceUI.box_horizontal(8)
	curve_column.add_child(presets)
	for index in PRESET_LABELS.size():
		var button := RaceUI.button(PRESET_LABELS[index], false, 44)
		button.toggle_mode = true
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.pressed.connect(_select_preset.bind(index))
		presets.add_child(button)
		_presets.append(button)

	_graph = CurveGraph.new()
	_graph.profile = profile
	_graph.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_graph.changed.connect(_refresh)
	curve_column.add_child(_graph)

	var library := RaceUI.box_vertical(8)
	library.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	library.custom_minimum_size.x = 560
	body.add_child(library)

	var library_head := RaceUI.box_horizontal(8)
	library.add_child(library_head)
	library_head.add_child(RaceUI.label("我的配置", 20))
	_profile_count = RaceUI.label("", 15, RaceUI.SUBTLE)
	_profile_count.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	library_head.add_child(_profile_count)
	RaceUI.space(library_head, 0, true, true)
	_select_all = RaceUI.tab("全选", 36)
	_select_all.pressed.connect(_toggle_select_all)
	library_head.add_child(_select_all)

	var save_row := RaceUI.box_horizontal(8)
	library.add_child(save_row)
	_name_edit = LineEdit.new()
	_name_edit.placeholder_text = "输入配置名称（最多 %d 字）" % DriverProfile.KEYBOARD_STEER_NAME_MAX
	_name_edit.max_length = DriverProfile.KEYBOARD_STEER_NAME_MAX
	_name_edit.custom_minimum_size.y = 42
	_name_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_name_edit.accessibility_name = "配置名称"
	RaceUI.input_field(_name_edit)
	_name_edit.text_submitted.connect(func(_text: String) -> void: _save_current())
	save_row.add_child(_name_edit)
	_save_button = _compact_button("保存当前曲线", true, 42)
	_save_button.pressed.connect(_save_current)
	save_row.add_child(_save_button)

	var scroll := ScrollContainer.new()
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.custom_minimum_size.y = 248
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	library.add_child(scroll)
	_profile_list = RaceUI.box_vertical(6)
	_profile_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_profile_list)

	_notice_label = RaceUI.label("", 14, RaceUI.AMBER)
	_notice_label.clip_text = true
	_notice_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_notice_label.custom_minimum_size.y = 20
	_notice_label.mouse_filter = Control.MOUSE_FILTER_PASS
	library.add_child(_notice_label)

	var file_actions := RaceUI.box_horizontal(8)
	library.add_child(file_actions)
	var import_button := _compact_button("导入配置文件…", false, 42)
	import_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	import_button.pressed.connect(_open_import_dialog)
	file_actions.add_child(import_button)
	_export_button = _compact_button("导出所选 (0)", false, 42)
	_export_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_export_button.pressed.connect(_open_export_dialog)
	file_actions.add_child(_export_button)

	var footer := RaceUI.box_horizontal()
	pane.add_child(footer)
	var hint := RaceUI.label("上下拖动圆点  ·  %.2f 秒" % DriverProfile.KEYBOARD_STEER_INTERVAL, 15, RaceUI.SUBTLE)
	hint.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	footer.add_child(hint)
	RaceUI.space(footer, 0, true, true)
	var done := RaceUI.button("完成", true, 44)
	done.pressed.connect(closed.emit)
	footer.add_child(done)
	_rebuild_profiles()
	_refresh()

func _compact_button(text: String, primary := false, height := 36) -> Button:
	var button := RaceUI.button(text, primary, height)
	button.add_theme_font_size_override("font_size", 16)
	for style_name in ["normal", "hover", "pressed", "disabled", "focus"]:
		var style := button.get_theme_stylebox(style_name).duplicate() as StyleBox
		if style is StyleBoxFlat:
			var box_style := style as StyleBoxFlat
			box_style.content_margin_left = 10
			box_style.content_margin_right = 10
			box_style.content_margin_top = 4
			box_style.content_margin_bottom = 4
		button.add_theme_stylebox_override(style_name, style)
	return button

func _select_preset(index: int) -> void:
	_graph.finish_drag()
	_profile.use_keyboard_steer_preset(index)
	_refresh()

func _refresh() -> void:
	var curve := _profile.keyboard_steer_curve
	_full_time.text = "%.2f 秒打满" % _profile.keyboard_steer_full_time()
	_graph.queue_redraw()
	for index in _presets.size():
		_presets[index].set_pressed_no_signal(
			DriverProfile.keyboard_steer_curves_match(curve, DriverProfile.keyboard_steer_preset(index)))
	_sync_rows()

func _after_profile_change() -> void:
	_rebuild_profiles()
	_refresh()

func _rebuild_profiles() -> void:
	for child in _profile_list.get_children():
		_profile_list.remove_child(child)
		child.queue_free()
	_rows.clear()
	var existing := {}
	for entry in _profile.keyboard_steer_profiles:
		existing[str(entry["name"])] = true
	for key in _export_selected.keys():
		if not existing.has(key):
			_export_selected.erase(key)
	_profile_count.text = "%d 套" % _profile.keyboard_steer_profiles.size()
	if _profile.keyboard_steer_profiles.is_empty():
		var empty := RaceUI.label("还没有保存的配置。\n调好曲线后，在上方输入名称并保存。", 15, RaceUI.MUTED)
		empty.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		empty.custom_minimum_size.y = 90
		empty.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		_profile_list.add_child(empty)
	else:
		for entry in _profile.keyboard_steer_profiles:
			_profile_list.add_child(_build_profile_row(str(entry["name"])))
	_sync_rows()
	_sync_export_controls()

func _build_profile_row(name: String) -> PanelContainer:
	var panel := RaceUI.surface(RaceUI.FIELD, 7)
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var row := RaceUI.box_horizontal(6)
	panel.add_child(row)
	var check := RaceUI.check_button()
	check.accessibility_name = "选择导出 " + name
	check.tooltip_text = "勾选后导出到同一个配置文件"
	check.button_pressed = bool(_export_selected.get(name, false))
	check.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	check.toggled.connect(func(on: bool) -> void:
		_export_selected[name] = on
		_sync_export_controls())
	row.add_child(check)
	var title := RaceUI.box_horizontal(6)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(title)
	var name_label := RaceUI.label(name, 17)
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_label.clip_text = true
	name_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	name_label.tooltip_text = name
	name_label.mouse_filter = Control.MOUSE_FILTER_PASS
	title.add_child(name_label)
	var applied := RaceUI.label("当前", 13, RaceUI.AMBER)
	applied.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	title.add_child(applied)
	var apply := _compact_button("应用")
	apply.pressed.connect(_apply_profile.bind(name))
	row.add_child(apply)
	var rename := _compact_button("重命名")
	rename.pressed.connect(_prompt_rename.bind(name))
	row.add_child(rename)
	var delete := _compact_button("删除")
	delete.pressed.connect(_prompt_delete.bind(name))
	row.add_child(delete)
	_rows.append({"name": name, "applied": applied, "apply": apply, "check": check})
	return panel

func _sync_rows() -> void:
	if _profile == null:
		return
	var current := _profile.keyboard_steer_curve
	for row in _rows:
		var index := _profile.keyboard_steer_profile_index(str(row["name"]))
		if index < 0:
			continue
		var entry: Dictionary = _profile.keyboard_steer_profiles[index]
		var applied := DriverProfile.keyboard_steer_curves_match(entry["curve"], current)
		(row["applied"] as Label).visible = applied
		var apply := row["apply"] as Button
		apply.text = "已应用" if applied else "应用"
		apply.disabled = applied
		apply.tooltip_text = "当前曲线就是这套配置" if applied else "把这条曲线设为当前键盘转向曲线"

func _sync_export_controls() -> void:
	if _export_button == null:
		return
	var total := _profile.keyboard_steer_profiles.size()
	var selected := 0
	for entry in _profile.keyboard_steer_profiles:
		if bool(_export_selected.get(str(entry["name"]), false)):
			selected += 1
	_export_button.text = "导出所选 (%d)" % selected
	_export_button.disabled = selected == 0
	_export_button.tooltip_text = "把勾选的配置导出到同一个 JSON 文件" if selected > 0 else "先勾选要导出的配置"
	_select_all.disabled = total == 0
	_select_all.text = "取消全选" if total > 0 and selected == total else "全选"

func _toggle_select_all() -> void:
	var total := _profile.keyboard_steer_profiles.size()
	if total == 0:
		return
	var all_selected := true
	for entry in _profile.keyboard_steer_profiles:
		if not bool(_export_selected.get(str(entry["name"]), false)):
			all_selected = false
			break
	var next := not all_selected
	for entry in _profile.keyboard_steer_profiles:
		_export_selected[str(entry["name"])] = next
	for row in _rows:
		(row["check"] as CheckButton).set_pressed_no_signal(next)
	_sync_export_controls()

func _notice(text: String, error := false, tooltip := "") -> void:
	if _notice_label == null:
		return
	_notice_label.text = text
	_notice_label.tooltip_text = tooltip if not tooltip.is_empty() else text
	_notice_label.add_theme_color_override("font_color", RaceUI.HOT if error else RaceUI.AMBER)

func _save_current() -> void:
	var result := _profile.save_keyboard_steer_profile(_name_edit.text)
	if bool(result.get("ok", false)):
		_name_edit.text = ""
		_after_profile_change()
		_notice("已保存配置「%s」。" % str(result["name"]))
		return
	match str(result.get("reason", "")):
		"empty_name":
			_notice("先给配置起个名字。", true)
			_name_edit.grab_focus()
		"duplicate":
			var name := str(result["name"])
			var suggested := str(result.get("suggested", _profile.unique_keyboard_steer_name(name)))
			var overwrite_action := func() -> void:
				var replaced := _profile.save_keyboard_steer_profile(name, true)
				if bool(replaced.get("ok", false)):
					_name_edit.text = ""
					_after_profile_change()
					_notice("已覆盖配置「%s」。" % name)
			var rename_action := func() -> void:
				var saved := _profile.save_keyboard_steer_profile(suggested)
				if bool(saved.get("ok", false)):
					_name_edit.text = ""
					_after_profile_change()
					_notice("已保存为「%s」。" % str(saved["name"]))
			_open_choice("已有同名配置", "「%s」已经存在。\n覆盖：用当前曲线替换它的曲线。\n自动改名：另存为「%s」，保留原来那套。" % [
				name, suggested], [
				{"text": "覆盖", "action": overwrite_action},
				{"text": "自动改名", "primary": true, "action": rename_action},
				{"text": "取消"},
			])
		_:
			_notice("保存失败，请重试。", true)

func _apply_profile(name: String) -> void:
	_graph.finish_drag()
	if _profile.apply_keyboard_steer_profile(name):
		_refresh()
		_notice("已应用「%s」。" % name)
	else:
		_notice("找不到配置「%s」。" % name, true)
		_after_profile_change()

func _prompt_rename(old_name: String) -> void:
	var box := _modal_base("重命名配置")
	box.add_child(RaceUI.label("给「%s」换一个名字：" % old_name, 16, RaceUI.SUBTLE))
	var edit := LineEdit.new()
	edit.text = old_name
	edit.max_length = DriverProfile.KEYBOARD_STEER_NAME_MAX
	edit.custom_minimum_size.y = 42
	edit.accessibility_name = "新的配置名称"
	RaceUI.input_field(edit)
	box.add_child(edit)
	var error := RaceUI.label("", 15, RaceUI.HOT)
	error.visible = false
	box.add_child(error)
	var row := RaceUI.box_horizontal(8)
	box.add_child(row)
	var cancel := RaceUI.button("取消", false, 42)
	cancel.add_theme_font_size_override("font_size", 17)
	cancel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cancel.pressed.connect(_close_modal)
	row.add_child(cancel)
	var confirm := RaceUI.button("确定", true, 42)
	confirm.add_theme_font_size_override("font_size", 17)
	confirm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(confirm)
	var submit := func() -> void:
		var result := _profile.rename_keyboard_steer_profile(old_name, edit.text)
		if bool(result.get("ok", false)):
			var new_name := str(result["name"])
			var was_selected := bool(_export_selected.get(old_name, false))
			_export_selected.erase(old_name)
			if was_selected:
				_export_selected[new_name] = true
			_close_modal()
			_after_profile_change()
			if bool(result.get("changed", true)):
				_notice("已重命名为「%s」。" % new_name)
			return
		match str(result.get("reason", "")):
			"duplicate":
				error.text = "已有同名配置「%s」，请换一个名字。" % str(result.get("name", edit.text.strip_edges()))
			"empty_name":
				error.text = "名称不能为空。"
			_:
				error.text = "找不到这个配置，可能已被删除。"
		error.visible = true
	confirm.pressed.connect(submit)
	edit.text_submitted.connect(func(_text: String) -> void: submit.call())
	edit.call_deferred("grab_focus")
	edit.call_deferred("select_all")

func _prompt_delete(name: String) -> void:
	var remove_action := func() -> void:
		if _profile.delete_keyboard_steer_profile(name):
			_export_selected.erase(name)
			_after_profile_change()
			_notice("已删除配置「%s」。" % name)
	_open_choice("删除配置", "确定删除配置「%s」？\n当前正在使用的转向曲线不会改变。" % name, [
		{"text": "删除", "action": remove_action},
		{"text": "取消", "primary": true},
	])

func _modal_base(title: String) -> VBoxContainer:
	_close_modal()
	var dim := ColorRect.new()
	dim.color = Color(0.04, 0.03, 0.06, 0.85)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(dim)
	_modal = dim
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dim.add_child(center)
	var panel := RaceUI.surface(RaceUI.SURFACE, 22)
	panel.custom_minimum_size = Vector2(520, 0)
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	center.add_child(panel)
	var box := RaceUI.box_vertical(10)
	panel.add_child(box)
	box.add_child(RaceUI.label(title, 22))
	RaceUI.line(box)
	return box

func _open_choice(title: String, message: String, actions: Array) -> void:
	var box := _modal_base(title)
	var text := RaceUI.label(message, 16, RaceUI.SUBTLE)
	text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(text)
	var row := RaceUI.box_horizontal(8)
	box.add_child(row)
	var focus_button: Button = null
	for raw in actions:
		if not raw is Dictionary:
			continue
		var action: Dictionary = raw
		var button := RaceUI.button(str(action.get("text", "")), bool(action.get("primary", false)), 42)
		button.add_theme_font_size_override("font_size", 17)
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var callback: Callable = action.get("action", Callable())
		button.pressed.connect(func() -> void:
			_close_modal()
			if callback.is_valid():
				callback.call())
		row.add_child(button)
		if focus_button == null and bool(action.get("primary", false)):
			focus_button = button
	if focus_button == null and row.get_child_count() > 0:
		focus_button = row.get_child(0) as Button
	if focus_button:
		focus_button.call_deferred("grab_focus")

func _close_modal() -> void:
	if is_instance_valid(_modal):
		_modal.hide()
		_modal.queue_free()
	_modal = null

func _open_import_dialog() -> void:
	var dlg := _new_file_dialog(FileDialog.FILE_MODE_OPEN_FILE, "导入键盘转向配置")
	dlg.file_selected.connect(func(path: String) -> void:
		_close_file_dialog()
		_import_from_path(path))
	dlg.popup_centered_ratio(0.6)

func _open_export_dialog() -> void:
	var entries := _selected_profiles()
	if entries.is_empty():
		_notice("先勾选要导出的配置。", true)
		return
	var dlg := _new_file_dialog(FileDialog.FILE_MODE_SAVE_FILE, "导出键盘转向配置")
	dlg.file_selected.connect(func(path: String) -> void:
		_close_file_dialog()
		_export_to(path, entries))
	dlg.popup_centered_ratio(0.6)

func _new_file_dialog(mode: FileDialog.FileMode, title: String) -> FileDialog:
	_close_file_dialog()
	var dlg := FileDialog.new()
	dlg.file_mode = mode
	dlg.access = FileDialog.ACCESS_FILESYSTEM
	dlg.filters = PackedStringArray(FILE_FILTERS)
	dlg.title = title
	dlg.use_native_dialog = true
	if mode == FileDialog.FILE_MODE_SAVE_FILE:
		dlg.current_file = EXPORT_FILENAME
	var documents := OS.get_system_dir(OS.SYSTEM_DIR_DOCUMENTS)
	if not documents.is_empty() and DirAccess.dir_exists_absolute(documents):
		dlg.current_dir = documents
	add_child(dlg)
	_file_dialog = dlg
	dlg.canceled.connect(_close_file_dialog)
	return dlg

func _close_file_dialog() -> void:
	if not is_instance_valid(_file_dialog):
		_file_dialog = null
		return
	var dlg := _file_dialog
	_file_dialog = null
	dlg.hide()
	dlg.queue_free()

func _selected_profiles() -> Array[Dictionary]:
	var entries: Array[Dictionary] = []
	for saved in _profile.keyboard_steer_profiles:
		var name := str(saved["name"])
		if bool(_export_selected.get(name, false)):
			entries.append({"name": name, "curve": (saved["curve"] as PackedFloat64Array).duplicate()})
	return entries

func _export_to(path: String, entries: Array) -> void:
	var result := SteeringFile.write_file(path, entries)
	if not bool(result.get("ok", false)):
		_notice("导出失败：" + str(result.get("error", "")), true)
		return
	var saved_path := str(result.get("path", path))
	_notice("已导出 %d 套配置：%s" % [int(result.get("count", entries.size())), saved_path.get_file()], false, saved_path)

func _import_from_path(path: String) -> void:
	var parsed := SteeringFile.read_file(path)
	if not bool(parsed.get("ok", false)):
		_notice("导入失败：" + str(parsed.get("error", "")), true)
		return
	var entries: Array = parsed["profiles"]
	var duplicates: Array[String] = []
	for raw in entries:
		var name := str((raw as Dictionary)["name"])
		if _profile.keyboard_steer_profile_index(name) >= 0 and not duplicates.has(name):
			duplicates.append(name)
	if duplicates.is_empty():
		_finish_import(entries, false)
		return
	var shown: Array[String] = []
	for index in mini(duplicates.size(), 3):
		shown.append("「%s」" % duplicates[index])
	var names_text := "、".join(shown)
	if duplicates.size() > 3:
		names_text += " 等 %d 套" % duplicates.size()
	var suggested := _profile.unique_keyboard_steer_name(duplicates[0])
	var overwrite_action := func() -> void: _finish_import(entries, true)
	var rename_action := func() -> void: _finish_import(entries, false)
	_open_choice("导入配置：有同名配置", "文件共 %d 套配置，其中与现有配置同名：%s。\n覆盖同名：用文件中的曲线替换本机同名配置。\n自动改名：保留本机配置，导入的那套另存为「%s」。" % [
		entries.size(), names_text, suggested], [
		{"text": "覆盖同名", "action": overwrite_action},
		{"text": "自动改名", "primary": true, "action": rename_action},
		{"text": "取消"},
	])

func _finish_import(entries: Array, overwrite: bool) -> void:
	var result := _profile.import_keyboard_steer_profiles(entries, overwrite)
	if int(result.get("added", 0)) + int(result.get("replaced", 0)) <= 0:
		_notice("导入失败：没有可用的配置。", true)
		return
	_after_profile_change()
	var parts: Array[String] = []
	if int(result.get("added", 0)) > 0:
		parts.append("新增 %d 套" % int(result["added"]))
	if int(result.get("replaced", 0)) > 0:
		parts.append("覆盖 %d 套" % int(result["replaced"]))
	if int(result.get("renamed", 0)) > 0:
		parts.append("自动改名 %d 套" % int(result["renamed"]))
	_notice("已导入配置：" + "，".join(parts) + "。")

func _input(event: InputEvent) -> void:
	if _modal and event is InputEventKey and event.pressed and not event.echo \
			and event.keycode == KEY_ESCAPE:
		get_viewport().set_input_as_handled()
		_close_modal()

func _exit_tree() -> void:
	_file_dialog = null
	_modal = null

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
