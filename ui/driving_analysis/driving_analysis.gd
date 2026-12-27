class_name DrivingAnalysis
extends Control
## 驾驶分析 hub (interaction design §1/§5): 记录库 (laps/races, detail,
## rankings, delete preview, import/export), 赛段 (SegmentPage) and 存储管理.
## The shared 3D ReplayPlayer overlays everything; closing it returns here
## with filters/selection preserved.

signal closed
signal shadow_chosen(lap_id: String)

const TRACK_ALL := "全部赛道"
const CAR_ALL := "全部车型"

var _store: ReplayStore
var _settings: ReplaySettings
var _profile: DriverProfile
var _built := false

var _panel: VBoxContainer
var _bg: ColorRect
var _lib_box: HBoxContainer
var _filters_row1: HFlowContainer
var _filters_row2: HFlowContainer
var _filters_toggle: Button
var _segment_page: SegmentPage
var _segment_needs_refresh := true
var _segment_names_dirty := false
var _storage_box: VBoxContainer
var _storage_scroll: ScrollContainer
var _tab_buttons: Dictionary = {}
var _player: ReplayPlayer
var _modal: Control
var _file_dialog: FileDialog
var _focus_before_replay: Control

var _view_laps := true
var _track_filter := ""
var _car_filter := ""
var _driver_filter := ""
var _fav_only := false
var _self_only := true
var _show_hidden := false
var _date_filter := 0
var _mode_filter := ""
var _kind_filter := 0
var _current_layout_only := true
var _search := ""
var _sort_mode := 1  # laps: 0 recent, 1 fastest, 2 slowest; races: 0 recent, 1 finish time
var _topn := 5
var _selected_laps := {}
var _checked_recs := {}
var _detail_lap_id := ""
var _detail_rec_id := ""
var _expanded_races := {}
var _notice_label: Label
var _visible_lap_ids := {}
var _visible_rec_ids := {}
var _lap_checkboxes := {}

var _track_picker: OptionButton
var _car_picker: OptionButton
var _driver_picker: OptionButton
var _date_picker: OptionButton
var _mode_picker: OptionButton
var _kind_picker: OptionButton
var _view_laps_btn: Button
var _view_races_btn: Button
var _self_check: CheckButton
var _fav_check: CheckButton
var _hidden_check: CheckButton
var _layout_check: CheckButton
var _sort_picker: OptionButton
var _topn_picker: OptionButton
var _select_all_btn: Button
var _search_edit: LineEdit
var _list_box: VBoxContainer
var _detail_box: VBoxContainer
var _detail_scroll: ScrollContainer
var _detail_edit_toggle: Button
var _detail_name_edit: LineEdit
var _lib_sel_label: Label
var _batch_row: HFlowContainer
var _multi_play_btn: Button
var _multi_export_btn: Button
var _multi_delete_btn: Button
var _export_notes: CheckButton
var _storage_stats_label: Label
var _storage_metrics: Array[Label] = []
var _cleanup_unfinished_btn: Button
var _commit_slider: HSlider
var _commit_label: Label
var _buffer_picker: OptionButton

func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP

func open_with(profile: DriverProfile, store: ReplayStore, settings: ReplaySettings,
		scope: Dictionary = {}) -> void:
	_store = store
	_profile = profile
	_settings = settings
	if not _built:
		_build()
		_built = true
	_close_modal()
	_close_file_dialog()
	_segment_page.close_curve_compare()
	_player.close()
	_reset_defaults()
	_apply_scope(scope)
	_show_tab("library")
	_refresh_all()

func focus_recording_for_export(scope: Dictionary) -> void:
	var rec_id := str(scope.get("recording_id", ""))
	if rec_id.is_empty():
		return
	_detail_rec_id = rec_id
	var laps := _store.laps_of_recording(rec_id)
	if laps.is_empty():
		_detail_lap_id = ""
	else:
		_detail_lap_id = str(laps[0]["lap_id"])
	_show_tab("library")
	_refresh_library()
	call_deferred("_open_export_dialog", [rec_id])

func _apply_scope(scope: Dictionary) -> void:
	var race_id := str(scope.get("race_id", ""))
	var rec_id := str(scope.get("recording_id", ""))
	if not race_id.is_empty() and not _store.recordings_for_race(race_id).is_empty():
		_view_laps = false
		_sync_view_buttons()
		for rec in _store.recordings_for_race(race_id):
			_expanded_races[_race_row_key(rec)] = true
		_detail_rec_id = rec_id
	elif not rec_id.is_empty():
		_detail_rec_id = rec_id
		var laps := _store.laps_of_recording(rec_id)
		_detail_lap_id = str(laps[0]["lap_id"]) if not laps.is_empty() else ""
	if not scope.is_empty():
		_set_topn(0)
		_sort_mode = 0
		_refresh_sort_picker()

func _reset_defaults() -> void:
	_view_laps = true
	_set_topn(5)
	_track_filter = ""
	_car_filter = ""
	_driver_filter = ""
	_date_filter = 0
	_mode_filter = ""
	_kind_filter = 0
	_current_layout_only = true
	_fav_only = false
	_self_only = true
	_show_hidden = false
	_search = ""
	_selected_laps.clear()
	_checked_recs.clear()
	_expanded_races.clear()
	_detail_lap_id = ""
	_detail_rec_id = ""
	_notice("")
	if _filters_toggle:
		_filters_toggle.set_pressed_no_signal(false)
		_filters_row2.hide()
	_sync_view_buttons()
	if _self_check:
		_self_check.set_pressed_no_signal(true)
	if _fav_check:
		_fav_check.set_pressed_no_signal(false)
	if _hidden_check:
		_hidden_check.set_pressed_no_signal(false)
	if _layout_check:
		_layout_check.set_pressed_no_signal(true)
	if _search_edit:
		_search_edit.text = ""
	if _date_picker:
		_date_picker.select(0)
	if _mode_picker:
		_mode_picker.select(0)
	if _kind_picker:
		_kind_picker.select(0)
	_refresh_sort_picker()

func _set_topn(n: int) -> void:
	_topn = n
	_topn_picker.select(_topn_picker.get_item_index(n))
	if n > 0:
		_sort_mode = 1
		_refresh_sort_picker()

func _sync_view_buttons() -> void:
	if _view_laps_btn:
		_view_laps_btn.set_pressed_no_signal(_view_laps)
	if _view_races_btn:
		_view_races_btn.set_pressed_no_signal(not _view_laps)

func _build() -> void:
	var bg := ColorRect.new()
	bg.color = RaceUI.PAGE
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	_bg = bg
	_panel = VBoxContainer.new()
	_panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	_panel.add_theme_constant_override("separation", 8)
	add_child(_panel)
	var margins := MarginContainer.new()
	margins.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	margins.size_flags_vertical = Control.SIZE_EXPAND_FILL
	for side in ["left", "right", "top", "bottom"]:
		margins.add_theme_constant_override("margin_" + side, 22)
	_panel.add_child(margins)
	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 12)
	margins.add_child(root)
	var header := RaceUI.box_horizontal(8)
	root.add_child(header)
	header.add_child(RaceUI.label("驾驶分析", 28))
	RaceUI.space(header, 16, true)
	for tab in ["library", "segment", "storage"]:
		var title: String = {"library": "记录库", "segment": "赛段", "storage": "存储管理"}[tab]
		var b := RaceUI.tab(title, 44)
		b.toggle_mode = true
		var captured: String = str(tab)
		b.pressed.connect(func() -> void: _show_tab(captured))
		header.add_child(b)
		_tab_buttons[tab] = b
	RaceUI.space(header, 0, true, true)
	var back := RaceUI.tab("← 返回首页", 44)
	back.pressed.connect(go_back)
	header.add_child(back)
	RaceUI.line(root)
	_notice_label = RaceUI.label("", 16, RaceUI.AMBER)
	_notice_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_notice_label.hide()
	root.add_child(_notice_label)
	_segment_page = SegmentPage.new()
	_segment_page.overlay_parent = self
	_segment_page.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_build_library(root)
	root.add_child(_segment_page)
	_build_storage(root)
	_player = ReplayPlayer.new()
	add_child(_player)
	_player.closed.connect(_on_player_closed)
	_show_tab("library")

func go_back() -> void:
	if _file_dialog:
		_close_file_dialog()
	elif _modal:
		_close_modal()
	elif _segment_page.close_curve_compare():
		return
	elif _player.is_open():
		_player.close()
	else:
		closed.emit()

func _unhandled_input(event: InputEvent) -> void:
	if not is_visible_in_tree():
		return
	var cancel := event.is_action_pressed("ui_cancel")
	if event is InputEventKey and event.pressed and not event.echo:
		cancel = cancel or RaceKeyBindings.event_code(event) == KEY_ESCAPE
	elif event is InputEventJoypadButton and event.pressed:
		cancel = cancel or event.button_index == JOY_BUTTON_B
	if not cancel:
		return
	get_viewport().set_input_as_handled()
	go_back()

func _show_tab(tab: String) -> void:
	_lib_box.visible = tab == "library"
	if _filters_row1:
		_filters_row1.visible = tab == "library"
	if _filters_row2:
		_filters_row2.visible = tab == "library" and _filters_toggle.button_pressed
	_segment_page.visible = tab == "segment"
	_storage_scroll.visible = tab == "storage"
	for key in _tab_buttons:
		(_tab_buttons[key] as Button).button_pressed = key == tab
	if tab == "segment" and _store:
		if _segment_needs_refresh:
			_segment_page.setup_page(_store, _profile)
			_segment_needs_refresh = false
			_segment_names_dirty = false
		elif _segment_names_dirty:
			_segment_page.refresh_names()
			_segment_names_dirty = false
	if tab == "storage":
		_refresh_storage()
	if tab == "library" and _store:
		_refresh_library()

# ---- library -----------------------------------------------------------------

func _build_library(root: VBoxContainer) -> void:
	var filters := RaceUI.flow()
	filters.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	root.add_child(filters)
	_filters_row1 = filters
	var view_laps_btn := RaceUI.tab("圈", 40)
	view_laps_btn.toggle_mode = true
	var view_group := ButtonGroup.new()
	view_laps_btn.button_group = view_group
	view_laps_btn.button_pressed = true
	var view_races_btn := RaceUI.tab("场次", 40)
	view_races_btn.toggle_mode = true
	view_races_btn.button_group = view_group
	_view_laps_btn = view_laps_btn
	_view_races_btn = view_races_btn
	view_laps_btn.toggled.connect(func(on: bool) -> void:
		if on:
			_view_laps = true
			view_races_btn.button_pressed = false
			_refresh_sort_picker()
			_refresh_library())
	view_races_btn.toggled.connect(func(on: bool) -> void:
		if on:
			_view_laps = false
			view_laps_btn.button_pressed = false
			_refresh_sort_picker()
			_refresh_library())
	var view_switch := RaceUI.box_horizontal(2)
	filters.add_child(view_switch)
	view_switch.add_child(view_laps_btn)
	view_switch.add_child(view_races_btn)
	_track_picker = RaceUI.picker(TRACK_ALL, 142)
	filters.add_child(_track_picker)
	_sort_picker = RaceUI.picker("排序", 114)
	_sort_picker.item_selected.connect(func(i: int) -> void:
		_sort_mode = int(_sort_picker.get_item_id(i))
		if _sort_mode != 1:
			_set_topn(0)
		_refresh_library())
	filters.add_child(_sort_picker)
	_refresh_sort_picker()
	_topn_picker = RaceUI.picker("Top N", 98)
	for n in [3, 5, 10, 20, 0]:
		_topn_picker.add_item("Top %s" % ("全部" if n == 0 else str(n)), n)
	_topn_picker.select(1)
	_topn_picker.item_selected.connect(func(i: int) -> void:
		_set_topn(int(_topn_picker.get_item_id(i)))
		_refresh_library())
	filters.add_child(_topn_picker)
	_select_all_btn = RaceUI.tab("全选")
	_select_all_btn.custom_minimum_size.x = 96
	_select_all_btn.pressed.connect(_toggle_select_all_laps)
	filters.add_child(_select_all_btn)
	_search_edit = LineEdit.new()
	_search_edit.placeholder_text = "搜索名称/备注"
	_search_edit.custom_minimum_size = Vector2(156, 40)
	_search_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	RaceUI.input_field(_search_edit)
	_search_edit.text_changed.connect(func(t: String) -> void:
		_search = t.strip_edges()
		_refresh_library())
	filters.add_child(_search_edit)
	_filters_toggle = RaceUI.tab("筛选")
	RaceUI.style_toggle(_filters_toggle)
	filters.add_child(_filters_toggle)
	var imp := RaceUI.tab("导入")
	filters.add_child(imp)
	imp.pressed.connect(_open_import_dialog)
	var filters2 := RaceUI.flow()
	filters2.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	root.add_child(filters2)
	_filters_row2 = filters2
	filters2.hide()
	_filters_toggle.toggled.connect(func(on: bool) -> void: filters2.visible = on and _lib_box.visible)
	_car_picker = _picker(CAR_ALL)
	filters2.add_child(_car_picker)
	var date_picker := _picker("日期")
	_date_picker = date_picker
	date_picker.add_item("全部日期", 0)
	date_picker.add_item("今天", 1)
	date_picker.add_item("最近 7 天", 2)
	date_picker.add_item("最近 30 天", 3)
	date_picker.add_item("更早", 4)
	date_picker.item_selected.connect(func(i: int) -> void:
		_date_filter = date_picker.get_item_id(i)
		_refresh_library())
	filters2.add_child(date_picker)
	var mode_picker := _picker("模式")
	_mode_picker = mode_picker
	mode_picker.add_item("全部模式", 0)
	mode_picker.add_item("自由计时", 1)
	mode_picker.add_item("定圈比赛", 2)
	mode_picker.add_item("自由飞行", 3)
	mode_picker.item_selected.connect(func(i: int) -> void:
		match mode_picker.get_item_id(i):
			1:
				_mode_filter = "practice_lap"
			2:
				_mode_filter = "race"
			3:
				_mode_filter = "free_flight"
			_:
				_mode_filter = ""
		_refresh_library())
	filters2.add_child(mode_picker)
	_driver_picker = _picker("车手")
	_driver_picker.item_selected.connect(func(i: int) -> void:
		_driver_filter = "" if i == 0 else _driver_picker.get_item_text(i)
		_refresh_library())
	filters2.add_child(_driver_picker)
	var kind_picker := _picker("圈类型")
	_kind_picker = kind_picker
	kind_picker.add_item("全部圈", 0)
	kind_picker.add_item("只看飞驰圈", 1)
	kind_picker.add_item("只看起步圈", 2)
	kind_picker.item_selected.connect(func(i: int) -> void:
		_kind_filter = kind_picker.get_item_id(i)
		_refresh_library())
	filters2.add_child(kind_picker)
	var layout_only := _check(filters2, "只看当前布局版本")
	layout_only.button_pressed = true
	_layout_check = layout_only
	layout_only.toggled.connect(func(on: bool) -> void:
		_current_layout_only = on
		_refresh_library())
	var hid := _check(filters2, "显示已隐藏")
	_hidden_check = hid
	hid.toggled.connect(func(on: bool) -> void:
		_show_hidden = on
		_refresh_library())
	var self_only := _check(filters2, "只看自己")
	self_only.button_pressed = true
	_self_check = self_only
	self_only.toggled.connect(func(on: bool) -> void:
		_self_only = on
		_refresh_library())
	var fav := _check(filters2, "仅看收藏")
	_fav_check = fav
	fav.toggled.connect(func(on: bool) -> void:
		_fav_only = on
		_refresh_library())
	_lib_box = HBoxContainer.new()
	_lib_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_lib_box.add_theme_constant_override("separation", 14)
	root.add_child(_lib_box)
	var left := VBoxContainer.new()
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.add_theme_constant_override("separation", 6)
	_lib_box.add_child(left)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.follow_focus = true
	left.add_child(scroll)
	_list_box = VBoxContainer.new()
	_list_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list_box.add_theme_constant_override("separation", 5)
	scroll.add_child(_list_box)
	_batch_row = RaceUI.flow()
	left.add_child(_batch_row)
	_batch_row.hide()
	_lib_sel_label = RaceUI.label("已选 0 条", 15, RaceUI.SUBTLE)
	_batch_row.add_child(_lib_sel_label)
	var multi_play := _btn(_batch_row, "同时回放", true)
	_multi_play_btn = multi_play
	multi_play.pressed.connect(_play_selected_laps)
	var multi_export := _btn(_batch_row, "导出选中")
	_multi_export_btn = multi_export
	multi_export.pressed.connect(_export_selected)
	var multi_delete := _btn(_batch_row, "批量删除")
	_multi_delete_btn = multi_delete
	multi_delete.pressed.connect(_delete_selected)
	var detail_panel := RaceUI.surface()
	detail_panel.custom_minimum_size.x = 344
	detail_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_lib_box.add_child(detail_panel)
	var detail_scroll := ScrollContainer.new()
	detail_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	detail_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	detail_scroll.follow_focus = true
	_detail_scroll = detail_scroll
	detail_panel.add_child(detail_scroll)
	_detail_box = VBoxContainer.new()
	_detail_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_detail_box.add_theme_constant_override("separation", 7)
	detail_scroll.add_child(_detail_box)
	_segment_page.play_passages.connect(func(passages: Array, init_us: float) -> void:
		_open_player({"mode": "segment", "passages": passages,
			"track_id": _segment_page.planned_track_spec().id if _segment_page.planned_track_spec() else "",
			"layout_revision": _segment_page.planned_track_spec().layout_revision if _segment_page.planned_track_spec() else 1,
			"initial_clock_us": init_us,
			"title": _segment_replay_title(passages)}))
	_segment_page.play_lap.connect(func(lap_id: String) -> void:
		var lap := _store.lap(lap_id)
		if not lap.is_empty():
			var rec := _store.recording(str(lap["recording_id"]))
			_open_player({"mode": "lap", "recording_id": str(lap["recording_id"]),
				"lap_id": lap_id, "track_id": str(rec.get("track_id", "")),
				"layout_revision": int(rec.get("layout_revision", 1)),
				"title": "回放 · " + _store.lap_title(lap)}))

func _picker(placeholder: String) -> OptionButton:
	return RaceUI.picker(placeholder, 135)

func _refresh_sort_picker() -> void:
	if _sort_picker == null:
		return
	var wanted := _sort_mode
	_sort_picker.clear()
	_sort_picker.add_item("最近录制", 0)
	if _view_laps:
		_sort_picker.add_item("最快圈速", 1)
		_sort_picker.add_item("最慢圈速", 2)
	else:
		_sort_picker.add_item("完赛时间", 1)
	if not _view_laps and wanted == 2:
		wanted = 0
	if wanted > 1 and _view_laps:
		wanted = clampi(wanted, 0, 2)
	_sort_mode = wanted
	for i in _sort_picker.item_count:
		if int(_sort_picker.get_item_id(i)) == wanted:
			_sort_picker.select(i)
			break

func _check(parent: Container, text: String) -> CheckButton:
	var c := RaceUI.check_button()
	c.text = text
	c.custom_minimum_size.y = 40
	c.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	c.add_theme_font_override("font", RaceUI.body_font())
	c.add_theme_font_size_override("font_size", 16)
	c.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	parent.add_child(c)
	return c

func _btn(parent: Container, text: String, primary := false) -> Button:
	var b := RaceUI.button(text, primary, 40)
	b.add_theme_font_size_override("font_size", 16)
	if parent is GridContainer:
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.clip_text = true
	parent.add_child(b)
	return b

func _detail_action_grid(parent: Container) -> GridContainer:
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 6)
	grid.add_theme_constant_override("v_separation", 6)
	parent.add_child(grid)
	return grid

func _refresh_all() -> void:
	if _store == null:
		return
	_refresh_filter_pickers()
	_refresh_library()
	_refresh_storage()

func _refresh_filter_pickers() -> void:
	var prev_track := _track_filter
	var prev_car := _car_filter
	var prev_driver := _driver_filter
	_track_picker.clear()
	_track_picker.add_item(TRACK_ALL, -1)
	for t in TrackCatalog.TRACKS:
		_track_picker.add_item(t.display_name)
	_track_picker.select(0)
	_car_picker.clear()
	_car_picker.add_item(CAR_ALL, -1)
	var cars: Array = []
	for rec in _store.recordings():
		if not cars.has(str(rec.get("car_id", ""))):
			cars.append(str(rec.get("car_id", "")))
	for car_id in cars:
		_car_picker.add_item(_car_label(car_id))
		_car_picker.set_item_metadata(_car_picker.item_count - 1, car_id)
	_car_picker.select(0)
	# (Re)connect once, then restore previous selections.
	if not _track_picker.item_selected.is_connected(_on_track_filter_changed):
		_track_picker.item_selected.connect(_on_track_filter_changed)
		_car_picker.item_selected.connect(_on_car_filter_changed)
	for i in _track_picker.item_count:
		if i == 0 and prev_track == "":
			_track_picker.select(0)
		elif i > 0 and TrackCatalog.TRACKS[i - 1].id == prev_track:
			_track_picker.select(i)
	for i in _car_picker.item_count:
		if i == 0 and prev_car == "":
			_car_picker.select(0)
		elif i > 0 and _car_picker.get_item_metadata(i) == prev_car:
			_car_picker.select(i)
	if _car_picker.selected == 0:
		_car_filter = ""
	if _driver_picker:
		_driver_picker.clear()
		_driver_picker.add_item("全部车手", -1)
		var drivers: Array = []
		for rec in _store.recordings():
			var driver := str(rec.get("driver_name", ""))
			if driver.is_empty():
				driver = "车手"
			if not drivers.has(driver):
				drivers.append(driver)
		drivers.sort()
		for driver in drivers:
			_driver_picker.add_item(driver)
		_driver_picker.select(0)
		for i in _driver_picker.item_count:
			if i > 0 and _driver_picker.get_item_text(i) == prev_driver:
				_driver_picker.select(i)
		if not prev_driver.is_empty() and _driver_picker.get_item_text(
				_driver_picker.selected) != prev_driver:
			_driver_filter = ""

func _on_track_filter_changed(i: int) -> void:
	_track_filter = "" if i == 0 else TrackCatalog.TRACKS[i - 1].id
	_refresh_library()

func _on_car_filter_changed(i: int) -> void:
	_car_filter = "" if i == 0 else str(_car_picker.get_item_metadata(i))
	_refresh_library()

func _car_label(car_id: String) -> String:
	if not CarCatalog.has_car(car_id):
		return car_id
	var car := CarCatalog.get_car(car_id)
	return car.display_name_local if not car.display_name_local.is_empty() else car.display_name

func _rec_matches(rec: Dictionary) -> bool:
	if not _track_filter.is_empty() and str(rec.get("track_id", "")) != _track_filter:
		return false
	if not _car_filter.is_empty() and str(rec.get("car_id", "")) != _car_filter:
		return false
	if not _driver_filter.is_empty() and str(rec.get("driver_name", "")) != _driver_filter:
		return false
	if not _mode_filter.is_empty() and str(rec.get("mode", "")) != _mode_filter:
		return false
	if _current_layout_only:
		var spec := TrackCatalog.find_track(str(rec.get("track_id", "")))
		if spec and int(rec.get("layout_revision", 1)) != spec.layout_revision:
			return false
	if not _date_matches(rec):
		return false
	if bool(rec.get("hidden", false)) and not _show_hidden:
		return false
	if _self_only and not bool(rec.get("driver_is_local", true)):
		return false
	return true

func _lap_matches(lap: Dictionary, rec: Dictionary) -> bool:
	if str(lap.get("status", "")) not in ["complete", "incomplete"]:
		return false
	if _topn > 0 and str(lap.get("status", "")) != "complete":
		return false
	if not _rec_matches(rec):
		return false
	if _kind_filter == 1 and bool(lap.get("is_start_lap", false)):
		return false
	if _kind_filter == 2 and not bool(lap.get("is_start_lap", false)):
		return false
	if _self_only and not bool(rec.get("driver_is_local", true)):
		return false
	if _fav_only and not bool(lap.get("favorite", false)) and not bool(rec.get("favorite", false)):
		return false
	if bool(lap.get("hidden", false)) and not _show_hidden:
		return false
	if not _search.is_empty():
		var hay := "%s %s %s %s" % [str(lap.get("name_local", "")), str(lap.get("note_local", "")),
			str(rec.get("name_local", "")), str(rec.get("note_local", ""))]
		if not hay.to_lower().contains(_search.to_lower()):
			return false
	return true

func _date_matches(rec: Dictionary) -> bool:
	if _date_filter == 0:
		return true
	var rec_day := _local_day_number(int(rec.get("recorded_at_ms", 0)) / 1000)
	var today := _local_day_number(int(Time.get_unix_time_from_system()))
	match _date_filter:
		1:
			return rec_day == today
		2:
			return rec_day >= today - 6 and rec_day <= today
		3:
			return rec_day >= today - 29 and rec_day <= today
		4:
			return rec_day < today - 29
	return true

func _local_day_number(unix_seconds: int) -> int:
	var d := RaceUI.local_datetime_from_unix(unix_seconds)
	return int(Time.get_unix_time_from_datetime_dict({
		"year": int(d["year"]), "month": int(d["month"]), "day": int(d["day"]),
		"hour": 0, "minute": 0, "second": 0}) / 86400)

func _refresh_library() -> void:
	if _store == null:
		return
	_visible_lap_ids.clear()
	_visible_rec_ids.clear()
	_lap_checkboxes.clear()
	for child in _list_box.get_children():
		_list_box.remove_child(child)
		child.queue_free()
	if _view_laps:
		_refresh_lap_rows()
	else:
		_refresh_race_rows()
	if not _detail_lap_id.is_empty() and not _visible_lap_ids.has(_detail_lap_id):
		_detail_lap_id = ""
	if not _detail_rec_id.is_empty() and not _visible_rec_ids.has(_detail_rec_id):
		_detail_rec_id = ""
	_refresh_detail()
	var advanced := int(not _car_filter.is_empty()) + int(_date_filter != 0) + int(not _mode_filter.is_empty()) \
		+ int(not _driver_filter.is_empty()) + int(_kind_filter != 0) + int(_fav_only) \
		+ int(_show_hidden) + int(not _current_layout_only) + int(not _self_only)
	_filters_toggle.text = "筛选" if advanced == 0 else "筛选 · %d" % advanced
	_update_batch_buttons()

func _toggle_select_all_laps() -> void:
	var select_all := _selected_laps.size() < _lap_checkboxes.size()
	_selected_laps.clear()
	for lap_id in _lap_checkboxes:
		var checkbox: CheckButton = _lap_checkboxes[lap_id]
		checkbox.set_pressed_no_signal(select_all)
		if select_all:
			_selected_laps[lap_id] = true
	_update_batch_buttons()

func _update_batch_buttons() -> void:
	var count := _selected_laps.size() if _view_laps else _checked_recs.size()
	_lib_sel_label.text = "已选 %d 条" % count
	_select_all_btn.visible = _view_laps
	_select_all_btn.disabled = _lap_checkboxes.is_empty()
	_select_all_btn.text = "取消全选" if count > 0 and count == _lap_checkboxes.size() else "全选"
	_batch_row.visible = count > 0
	if _multi_play_btn:
		_multi_play_btn.visible = _view_laps
	if _multi_export_btn:
		_multi_export_btn.disabled = count == 0
	if _multi_delete_btn:
		_multi_delete_btn.disabled = count == 0

func _empty_label(text: String) -> Label:
	var label := RaceUI.label(text, 18, RaceUI.SUBTLE)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.custom_minimum_size.y = 120
	return label

func _mode_label(mode: String) -> String:
	return {"practice_lap": "自由计时", "race": "定圈比赛", "free_flight": "自由飞行"}.get(mode, mode)

func _driver_label(rec: Dictionary) -> String:
	var name := str(rec.get("driver_name", "车手"))
	if not bool(rec.get("driver_is_local", true)) or str(rec.get("origin", "local")) == "import":
		name += "（导入）"
	return name

func _track_label(rec: Dictionary) -> String:
	var track_id := str(rec.get("track_id", ""))
	var spec := TrackCatalog.find_track(track_id)
	return spec.display_name if spec else track_id

func _datetime_label(rec: Dictionary) -> String:
	var dt := RaceUI.local_datetime_from_unix(int(rec.get("recorded_at_ms", 0)) / 1000)
	return "%02d-%02d %02d:%02d" % [int(dt["month"]), int(dt["day"]), int(dt["hour"]), int(dt["minute"])]

func _refresh_lap_rows() -> void:
	var rows: Array = []
	var sort_by_time := _topn > 0 or _sort_mode != 0
	for lap in _store.laps():
		var rec := _store.recording(str(lap.get("recording_id", "")))
		if rec.is_empty() or not _lap_matches(lap, rec):
			continue
		if _topn > 0 and int(lap.get("official_us", 0)) <= 0:
			continue
		rows.append({"lap": lap, "rec": rec})
	if sort_by_time:
		var fastest := _topn > 0 or _sort_mode == 1
		rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
			var a_time := int(a["lap"].get("official_us", 0))
			var b_time := int(b["lap"].get("official_us", 0))
			if (a_time > 0) != (b_time > 0):
				return a_time > 0
			if a_time > 0 and a_time != b_time:
				return a_time < b_time if fastest else a_time > b_time
			return int(a["rec"].get("recorded_at_ms", 0)) > int(b["rec"].get("recorded_at_ms", 0)))
	var flights: Array = []
	if _kind_filter == 0:
		for rec in _store.recordings():
			if str(rec.get("mode", "")) == "free_flight" and _flight_matches(rec):
				flights.append(rec)
		flights.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
			return int(a.get("recorded_at_ms", 0)) > int(b.get("recorded_at_ms", 0)))
	var entries: Array = []
	for row in rows:
		entries.append({"kind": "lap", "lap": row["lap"], "rec": row["rec"]})
	if not sort_by_time:
		for rec in flights:
			entries.append({"kind": "flight", "rec": rec})
		entries.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
			return int(a["rec"].get("recorded_at_ms", 0)) > int(b["rec"].get("recorded_at_ms", 0)))
	if _topn > 0 and entries.size() > _topn:
		entries.resize(_topn)
	var visible_ids := {}
	for entry in entries:
		_visible_rec_ids[str((entry["rec"] as Dictionary).get("recording_id", ""))] = true
		if str(entry["kind"]) == "lap":
			var visible_lap_id := str((entry["lap"] as Dictionary).get("lap_id", ""))
			_visible_lap_ids[visible_lap_id] = true
			visible_ids[visible_lap_id] = true
	for lap_id in _selected_laps.keys():
		if not visible_ids.has(str(lap_id)):
			_selected_laps.erase(lap_id)
	if entries.is_empty():
		var empty_text := "暂无记录——去单人计时开启「记录本次驾驶」跑一圈。"
		if sort_by_time and not flights.is_empty():
			empty_text = "自由飞行记录可在「最近录制」中查看。"
		elif not _store.laps().is_empty() or not _store.recordings().is_empty():
			empty_text = "没有符合当前筛选的记录。圈列表只显示跑完的圈。"
		_list_box.add_child(_empty_label(empty_text))
		return
	for entry in entries:
		if str(entry["kind"]) == "lap":
			_list_box.add_child(_lap_row(entry["lap"], entry["rec"]))
		else:
			_list_box.add_child(_flight_row(entry["rec"]))

func _select_lap(lap_id: String, rec_id: String) -> void:
	if _detail_lap_id == lap_id and _detail_rec_id == rec_id:
		return
	_detail_lap_id = lap_id
	_detail_rec_id = rec_id
	_refresh_library()

func _select_recording(rec_id: String) -> void:
	if _detail_rec_id == rec_id and _detail_lap_id.is_empty():
		return
	_detail_lap_id = ""
	_detail_rec_id = rec_id
	_refresh_library()

func _edit_record(lap_id: String, rec_id: String) -> void:
	_detail_lap_id = lap_id
	_detail_rec_id = rec_id
	_refresh_library()
	_focus_detail_editor.call_deferred()

func _focus_detail_editor() -> void:
	if _detail_edit_toggle != null and is_instance_valid(_detail_edit_toggle):
		if not _detail_edit_toggle.button_pressed:
			_detail_edit_toggle.button_pressed = true
	if _detail_name_edit != null and is_instance_valid(_detail_name_edit):
		if _detail_scroll != null and is_instance_valid(_detail_scroll):
			_detail_scroll.ensure_control_visible(_detail_name_edit)
		_detail_name_edit.grab_focus()
		_detail_name_edit.select_all()

func _wire_row_click(panel: Control, on_click: Callable) -> void:
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	panel.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	panel.gui_input.connect(func(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.pressed \
				and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
			on_click.call()
			panel.accept_event())

func _row_edit_button(lap_id: String, rec_id: String) -> Button:
	var edit_btn := RaceUI.tab("编辑")
	edit_btn.tooltip_text = "编辑名称与备注"
	edit_btn.pressed.connect(func() -> void: _edit_record(lap_id, rec_id))
	return edit_btn

func _lap_row(lap: Dictionary, rec: Dictionary) -> Control:
	var line := RaceUI.box_horizontal(10)
	var current := str(lap["lap_id"]) == _detail_lap_id
	var panel := RaceUI.surface(RaceUI.ACTIVE if current else RaceUI.SURFACE, 10,
		Color("#75595d") if current else RaceUI.EDGE)
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var lap_id := str(lap["lap_id"])
	var lap_rec_id := str(lap.get("recording_id", ""))
	_wire_row_click(panel, func() -> void: _select_lap(lap_id, lap_rec_id))
	panel.add_child(line)
	var check := RaceUI.check_button()
	check.custom_minimum_size = Vector2(34, 40)
	check.button_pressed = _selected_laps.has(lap_id)
	check.accessibility_name = "勾选本圈"
	if _view_laps:
		_lap_checkboxes[lap_id] = check
	check.toggled.connect(func(on: bool) -> void:
		if on:
			_selected_laps[lap_id] = true
		else:
			_selected_laps.erase(lap_id)
		_update_batch_buttons())
	line.add_child(check)
	var title := _store.lap_title(lap)
	if bool(lap.get("is_start_lap", false)):
		title += " · 起步圈"
	if str(lap.get("status", "")) != "complete":
		title += " · 未完成"
	if bool(lap.get("trace_deleted", false)):
		title += " · 轨迹已删除"
	if bool(lap.get("hidden", false)):
		title += " · 已隐藏"
	var meta := "%s · %s · %s · %s · %s" % [
		_driver_label(rec), _mode_label(str(rec.get("mode", ""))), _track_label(rec),
		_car_label(str(rec.get("car_id", ""))), _datetime_label(rec)]
	if _self_only:
		meta = "%s · %s · %s · %s" % [_mode_label(str(rec.get("mode", ""))),
			_track_label(rec), _car_label(str(rec.get("car_id", ""))), _datetime_label(rec)]
	var main := VBoxContainer.new()
	main.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	main.mouse_filter = Control.MOUSE_FILTER_IGNORE
	main.add_theme_constant_override("separation", 0)
	line.add_child(main)
	var name_btn := _row_title(title)
	name_btn.pressed.connect(func() -> void: _select_lap(lap_id, lap_rec_id))
	main.add_child(name_btn)
	var meta_lbl := RaceUI.label(meta, 14, RaceUI.MUTED)
	meta_lbl.clip_text = true
	meta_lbl.tooltip_text = meta
	main.add_child(meta_lbl)
	line.add_child(_row_edit_button(lap_id, lap_rec_id))
	var fav_btn := RaceUI.tab("★" if bool(lap.get("favorite", false)) else "☆")
	fav_btn.tooltip_text = "收藏"
	fav_btn.pressed.connect(func() -> void:
		_store.set_lap_favorite(lap_id, not bool(lap.get("favorite", false)))
		_refresh_library())
	line.add_child(fav_btn)
	var official := int(lap.get("official_us", 0))
	var time_lbl := RaceUI.label(RaceUI.clock_label(float(official) / 1000000.0) if official > 0 else "—",
		24, RaceUI.AMBER if official > 0 else RaceUI.MUTED, true)
	time_lbl.custom_minimum_size.x = 86
	time_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	line.add_child(time_lbl)
	var play := RaceUI.tab("回放")
	line.add_child(play)
	play.disabled = bool(lap.get("trace_deleted", false)) or str(lap.get("status", "")) == "open"
	if bool(lap.get("trace_deleted", false)):
		play.tooltip_text = "轨迹已删除，仅保留官方成绩"
	play.pressed.connect(func() -> void:
		_open_player({"mode": "lap", "recording_id": str(lap["recording_id"]),
			"lap_id": lap_id, "track_id": str(rec.get("track_id", "")),
			"layout_revision": int(rec.get("layout_revision", 1)),
			"title": "回放 · %s" % title}))
	return panel

func _row_title(title: String) -> Button:
	var button := Button.new()
	button.text = title
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	button.add_theme_font_override("font", RaceUI.body_font())
	button.add_theme_font_size_override("font_size", 17)
	button.flat = true
	button.custom_minimum_size.y = 28
	button.clip_text = true
	button.tooltip_text = title
	button.add_theme_color_override("font_color", RaceUI.TEXT)
	return button

func _flight_matches(rec: Dictionary) -> bool:
	if not _rec_matches(rec):
		return false
	if _fav_only and not bool(rec.get("favorite", false)):
		return false
	if not _search.is_empty():
		var hay := "%s %s %s %s" % [str(rec.get("name_local", "")),
			str(rec.get("note_local", "")), str(rec.get("driver_name", "")),
			str(rec.get("car_id", ""))]
		if not hay.to_lower().contains(_search.to_lower()):
			return false
	return true

func _flight_row(rec: Dictionary) -> Control:
	var rec_id := str(rec.get("recording_id", ""))
	var line := RaceUI.box_horizontal(6)
	var current := rec_id == _detail_rec_id and _detail_lap_id.is_empty()
	var panel := RaceUI.surface(RaceUI.ACTIVE if current else RaceUI.SURFACE, 10)
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_wire_row_click(panel, func() -> void: _select_recording(rec_id))
	panel.add_child(line)
	var indent := Control.new()
	indent.custom_minimum_size.x = 40
	indent.mouse_filter = Control.MOUSE_FILTER_IGNORE
	line.add_child(indent)
	var title := str(rec.get("name_local", ""))
	if title.is_empty():
		title = "自由飞行"
	if bool(rec.get("hidden", false)):
		title += " · 已隐藏"
	var meta := "%s · %s · %s · %s · %s" % [_driver_label(rec),
		_mode_label(str(rec.get("mode", ""))), _track_label(rec),
		_car_label(str(rec.get("car_id", ""))), _datetime_label(rec)]
	var main := VBoxContainer.new()
	main.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	main.mouse_filter = Control.MOUSE_FILTER_IGNORE
	line.add_child(main)
	main.add_theme_constant_override("separation", 0)
	var name_btn := _row_title(title)
	name_btn.pressed.connect(func() -> void: _select_recording(rec_id))
	main.add_child(name_btn)
	var meta_lbl := RaceUI.label(meta, 14, RaceUI.MUTED)
	meta_lbl.clip_text = true
	meta_lbl.tooltip_text = meta
	main.add_child(meta_lbl)
	line.add_child(_row_edit_button("", rec_id))
	var fav_btn := RaceUI.tab("★" if bool(rec.get("favorite", false)) else "☆")
	fav_btn.tooltip_text = "收藏"
	fav_btn.pressed.connect(func() -> void:
		_store.set_recording_favorite(rec_id, not bool(rec.get("favorite", false)))
		_refresh_library())
	line.add_child(fav_btn)
	var play := RaceUI.tab("回放")
	line.add_child(play)
	play.pressed.connect(func() -> void:
		_open_player({"mode": "race", "recording_id": rec_id,
			"track_id": str(rec.get("track_id", "")),
			"layout_revision": int(rec.get("layout_revision", 1)),
			"title": "回放本趟 · " + _store.recording_title(rec, str(rec.get("driver_name", "")))}))
	var ticks := int(rec.get("last_tick", 0)) - int(rec.get("first_tick", 0)) + 1
	var time_lbl := RaceUI.label(RaceUI.clock_label(float(ticks) / 60.0) if ticks > 0 else "—",
		24, RaceUI.AMBER, true)
	time_lbl.custom_minimum_size.x = 86
	time_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	line.add_child(time_lbl)
	line.move_child(time_lbl, play.get_index())
	return panel

func _refresh_race_rows() -> void:
	var groups := {}
	for rec in _store.recordings():
		if str(rec.get("mode", "")) != "race" or not _rec_matches(rec):
			continue
		var key := _race_row_key(rec)
		if not groups.has(key):
			groups[key] = []
		groups[key].append(rec)
	var keys := groups.keys()
	var sort_by_finish := _topn > 0 or _sort_mode == 1
	if sort_by_finish:
		var finished_keys: Array = []
		for key in keys:
			if _group_best_finish(groups[key]) > 0:
				finished_keys.append(key)
		keys = finished_keys
	keys.sort_custom(func(a: String, b: String) -> bool:
		var ta := 0
		var tb := 0
		for r in groups[a]:
			ta = maxi(ta, int(r.get("recorded_at_ms", 0)))
		for r in groups[b]:
			tb = maxi(tb, int(r.get("recorded_at_ms", 0)))
		if sort_by_finish:
			var fa := _group_best_finish(groups[a])
			var fb := _group_best_finish(groups[b])
			if (fa <= 0) != (fb <= 0):
				return fb <= 0
			if fa > 0 and fb > 0 and fa != fb:
				return fa < fb
		return ta > tb)
	if _topn > 0 and keys.size() > _topn:
		keys.resize(_topn)
	for key in keys:
		for rec in groups[key]:
			_visible_rec_ids[str((rec as Dictionary)["recording_id"])] = true
	for rec_id in _checked_recs.keys():
		if not _visible_rec_ids.has(str(rec_id)):
			_checked_recs.erase(rec_id)
	if keys.is_empty():
		var empty_text := "暂无比赛记录——联机比赛勾选「记录我的驾驶」，赛后点「分析本次」。"
		if not _store.recordings().is_empty():
			empty_text = "没有符合当前筛选的比赛记录——清除筛选或搜索条件后再试。"
		_list_box.add_child(_empty_label(empty_text))
		return
	for key in keys:
		_list_box.add_child(_race_group_row(key, groups[key], _race_roster_of(groups[key])))

func _race_row_key(rec: Dictionary) -> String:
	var key := ReplayPackage.race_session_key(rec)
	return key if not key.is_empty() else "solo|" + str(rec["recording_id"])

func _group_best_finish(recs: Array) -> int:
	var best := 0
	for rec in recs:
		for lap in _store.laps_of_recording(str(rec["recording_id"])):
			var fin := int(lap.get("finished_at_us", 0))
			if fin > 0 and (best == 0 or fin < best):
				best = fin
	return best

func _race_roster_of(recs: Array) -> Array:
	for rec in recs:
		if ReplayPackage.is_conflict_copy(rec):
			continue
		var roster: Variant = (rec as Dictionary).get("race_roster", [])
		if roster is Array and not (roster as Array).is_empty():
			return roster
	return []

func _race_group_row(key: String, recs: Array, roster: Array = []) -> Control:
	var outer := VBoxContainer.new()
	outer.add_theme_constant_override("separation", 4)
	var first: Dictionary = recs[0]
	var local_rec: Dictionary = first
	for rec in recs:
		if bool((rec as Dictionary).get("driver_is_local", false)):
			local_rec = rec
			break
	var have_slots := {}
	for rec in recs:
		have_slots[int((rec as Dictionary).get("participant_slot", 0))] = true
	var missing_slots := 0
	for seat in roster:
		if not have_slots.has(int((seat as Dictionary).get("slot", 0))):
			missing_slots += 1
	var spec := TrackCatalog.find_track(str(local_rec.get("track_id", "")))
	var dt := RaceUI.local_datetime_from_unix(int(local_rec.get("recorded_at_ms", 0)) / 1000)
	var title := ""
	var planned := 0
	for rec in recs:
		planned = maxi(planned, int((rec as Dictionary).get("lap_count_planned", 0)))
		if title.is_empty():
			title = str((rec as Dictionary).get("name_local", ""))
	if title.is_empty():
		title = "%s · %s · %d 圈对战" % [_driver_label(local_rec),
			spec.display_name if spec else str(local_rec.get("track_id", "")), planned]
	if ReplayPackage.is_conflict_copy(first):
		title += " · 冲突副本"
	var session_name := title
	var line := RaceUI.box_horizontal(6)
	outer.add_child(line)
	var group_check := RaceUI.check_button()
	group_check.custom_minimum_size = Vector2(40, 44)
	group_check.accessibility_name = "选择整场"
	var all_checked := true
	for rec in recs:
		if not _checked_recs.has(str(rec["recording_id"])):
			all_checked = false
			break
	group_check.button_pressed = all_checked
	group_check.toggled.connect(func(on: bool) -> void:
		for rec in recs:
			if on:
				_checked_recs[str(rec["recording_id"])] = true
			else:
				_checked_recs.erase(str(rec["recording_id"]))
		_lib_sel_label.text = "已选 %d 条" % _checked_recs.size()
		_update_batch_buttons())
	line.add_child(group_check)
	var expand := _btn(line, "▾" if _expanded_races.has(key) else "▸")
	expand.pressed.connect(func() -> void:
		if _expanded_races.has(key):
			_expanded_races.erase(key)
		else:
			_expanded_races[key] = true
		_refresh_library())
	var group_main := VBoxContainer.new()
	group_main.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	group_main.add_theme_constant_override("separation", 0)
	line.add_child(group_main)
	var lbl := RaceUI.label(session_name, 18)
	lbl.clip_text = true
	lbl.tooltip_text = session_name
	group_main.add_child(lbl)
	var lbl_text := "%02d-%02d %02d:%02d · %d 位车手有轨迹" % [
		int(dt["month"]), int(dt["day"]), int(dt["hour"]), int(dt["minute"]), recs.size()]
	if missing_slots > 0:
		lbl_text += " · %d 个席位暂无轨迹" % missing_slots
	var meta_lbl := RaceUI.label(lbl_text, 14, RaceUI.MUTED)
	meta_lbl.clip_text = true
	meta_lbl.tooltip_text = lbl_text
	group_main.add_child(meta_lbl)
	var play_all := _btn(line, "整场回放")
	var race_id := str(first.get("race_id", ""))
	if ReplayPackage.race_session_key(first).is_empty():
		play_all.tooltip_text = "按单车手回放此录制"
		var solo_id := str(first["recording_id"])
		play_all.pressed.connect(func() -> void:
			_open_player({"mode": "race", "recording_id": solo_id,
				"track_id": str(first.get("track_id", "")),
				"layout_revision": int(first.get("layout_revision", 1)),
				"title": "回放整场 · " + title}))
	else:
		play_all.pressed.connect(func() -> void:
			_open_player({"mode": "race_multi", "race_id": race_id,
				"track_id": str(first.get("track_id", "")),
				"layout_revision": int(first.get("layout_revision", 1)),
				"time_base": str(first.get("time_base", "")),
				"title": "整场回放（比赛时钟）· " + title}))
	if _expanded_races.has(key):
		var sorted := recs.duplicate()
		sorted.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
			return int(a.get("participant_slot", 0)) < int(b.get("participant_slot", 0)))
		for rec in sorted:
			var dline := RaceUI.box_horizontal(6)
			var indent := Control.new()
			indent.custom_minimum_size.x = 26
			dline.add_child(indent)
			var dlbl := RaceUI.label("%s · %s" % [_driver_label(rec),
				_car_label(str(rec.get("car_id", "")))], 17)
			dlbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			dline.add_child(dlbl)
			var rec_id := str(rec["recording_id"])
			var rec_check := RaceUI.check_button()
			rec_check.custom_minimum_size = Vector2(40, 40)
			rec_check.accessibility_name = "选择车手轨迹"
			rec_check.button_pressed = _checked_recs.has(rec_id)
			rec_check.toggled.connect(func(on: bool) -> void:
				if on:
					_checked_recs[rec_id] = true
				else:
					_checked_recs.erase(rec_id)
				_lib_sel_label.text = "已选 %d 条" % _checked_recs.size()
				_update_batch_buttons())
			dline.add_child(rec_check)
			var show := _btn(dline, "看本车手")
			show.pressed.connect(func() -> void:
				_detail_rec_id = rec_id
				_detail_lap_id = ""
				for lap: Dictionary in _store.laps_of_recording_view(rec_id):
					if str(lap.get("status", "")) == "complete":
						_detail_lap_id = str(lap["lap_id"])
						break
				_refresh_library())
			outer.add_child(dline)
			for lap in _store.laps_of_recording(rec_id):
				if str(lap.get("status", "")) != "complete":
					continue
				_visible_lap_ids[str(lap["lap_id"])] = true
				_visible_rec_ids[rec_id] = true
				outer.add_child(_lap_row(lap, rec))
		var seats: Array = roster.duplicate()
		seats.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
			return int(a.get("slot", 0)) < int(b.get("slot", 0)))
		for seat in seats:
			var slot := int((seat as Dictionary).get("slot", 0))
			if have_slots.has(slot):
				continue
			var sline := RaceUI.box_horizontal(6)
			var sindent := Control.new()
			sindent.custom_minimum_size.x = 26
			sline.add_child(sindent)
			var seat_car := str((seat as Dictionary).get("car", ""))
			var slbl := RaceUI.label("%s · %s · 暂无轨迹" % [
				str((seat as Dictionary).get("name", "车手")),
				_car_label(seat_car) if not seat_car.is_empty() else "未知车型"], 17, RaceUI.MUTED)
			slbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			sline.add_child(slbl)
			if not bool((seat as Dictionary).get("is_ai", false)):
				var seat_import := _btn(sline, "导入车手记录")
				seat_import.pressed.connect(_open_import_dialog)
			outer.add_child(sline)
	return outer

# ---- detail pane ---------------------------------------------------------------

func _refresh_detail() -> void:
	_detail_edit_toggle = null
	_detail_name_edit = null
	for child in _detail_box.get_children():
		_detail_box.remove_child(child)
		child.queue_free()
	var lap := _store.lap(_detail_lap_id) if not _detail_lap_id.is_empty() else {}
	var rec := _store.recording(_detail_rec_id) if not _detail_rec_id.is_empty() else {}
	if lap.is_empty() and rec.is_empty():
		_detail_box.add_child(RaceUI.label("选择一条记录", 20))
		_detail_box.add_child(RaceUI.label("点任意一条记录查看详情。", 15, RaceUI.MUTED))
		return
	if rec.is_empty() and not lap.is_empty():
		rec = _store.recording(str(lap.get("recording_id", "")))
	var item := lap if not lap.is_empty() else rec
	var title := ""
	if not lap.is_empty():
		title = _store.lap_title(lap)
	else:
		title = _store.recording_title(rec, _mode_label(str(rec.get("mode", ""))))
	var heading := RaceUI.label(title, 22)
	heading.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_detail_box.add_child(heading)
	var summary := ""
	if not lap.is_empty():
		summary = "%s · %s · %s · %s" % [_driver_label(rec),
			_mode_label(str(rec.get("mode", ""))), _track_label(rec),
			_car_label(str(rec.get("car_id", "")))]
	else:
		summary = "%s · %s · %s · %s · %s" % [_driver_label(rec),
			_mode_label(str(rec.get("mode", ""))), _track_label(rec),
			_car_label(str(rec.get("car_id", ""))), _datetime_label(rec)]
	var summary_label := RaceUI.label(summary, 15, RaceUI.SUBTLE)
	summary_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	summary_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_detail_box.add_child(summary_label)
	var lap_id := _detail_lap_id
	var rec_id := str(rec.get("recording_id", ""))
	var note := str(item.get("note_local", "")).strip_edges()
	if not note.is_empty():
		var excerpt := RaceUI.label(note, 15, RaceUI.SUBTLE)
		excerpt.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		excerpt.max_lines_visible = 3
		excerpt.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		excerpt.tooltip_text = note
		_detail_box.add_child(excerpt)
	RaceUI.line(_detail_box)
	if not lap.is_empty():
		var official := int(lap.get("official_us", 0))
		var raw := int(lap.get("raw_us", 0))
		var penalty := int(lap.get("penalty_us", 0))
		var clock := RaceUI.box_horizontal(10)
		_detail_box.add_child(clock)
		clock.add_child(RaceUI.label("官方圈速", 15, RaceUI.MUTED))
		clock.add_child(RaceUI.label(RaceUI.clock_label(float(official) / 1000000.0) if official > 0 else "—",
			36, RaceUI.AMBER, true))
		if penalty > 0:
			_detail_box.add_child(RaceUI.label("实际 %.3f s  +  罚时 %.3f s" % [
				float(raw) / 1000000.0, float(penalty) / 1000000.0], 15, RaceUI.SUBTLE))
		_detail_box.add_child(RaceUI.label("%s%s%s" % [
			{"complete": "已完圈", "incomplete": "未完成"}.get(str(lap.get("status", "")), str(lap.get("status", ""))),
			" · 起步圈（含助跑）" if bool(lap.get("is_start_lap", false)) else "",
			" · 轨迹已删除（仅官方成绩）" if bool(lap.get("trace_deleted", false)) else ""], 15, RaceUI.SUBTLE))
		var resets := 0
		for ev in _store.events_of_recording(str(rec["recording_id"])):
			if str(ev.get("type", "")) == "reset":
				resets += 1
		if resets > 0:
			_detail_box.add_child(RaceUI.label("本录制复位 %d 次" % resets, 14, RaceUI.MUTED))
		var row1 := RaceUI.box_horizontal(6)
		_detail_box.add_child(row1)
		var play := _btn(row1, "回放本圈", true)
		play.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		play.disabled = bool(lap.get("trace_deleted", false))
		play.pressed.connect(func() -> void:
			_open_player({"mode": "lap", "recording_id": str(rec["recording_id"]),
				"lap_id": lap_id, "track_id": str(rec.get("track_id", "")),
				"layout_revision": int(rec.get("layout_revision", 1)),
				"title": "回放 · " + _store.lap_title(lap)}))
		var seg_btn := _btn(row1, "在地图上看")
		seg_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		seg_btn.tooltip_text = "在地图上看这圈并设赛段 A/B"
		seg_btn.disabled = bool(lap.get("trace_deleted", false))
		seg_btn.pressed.connect(func() -> void:
			_show_tab("segment")
			_segment_page.preview_lap(lap_id))
		var more := RaceUI.disclosure(_detail_box, "更多操作")
		var actions := _detail_action_grid(more)
		var ghost_btn := _btn(actions, "作影子")
		ghost_btn.disabled = bool(lap.get("trace_deleted", false))
		ghost_btn.pressed.connect(func() -> void: _set_shadow(lap_id))
		var whole := _btn(actions, "回放整场" if str(rec.get("mode", "")) == "race" else "回放完整录制")
		whole.pressed.connect(func() -> void:
			_open_player({"mode": "race", "recording_id": rec_id,
				"track_id": str(rec.get("track_id", "")),
				"layout_revision": int(rec.get("layout_revision", 1)),
				"title": "回放录制 · " + _store.recording_title(rec, str(rec.get("driver_name", "")))}))
		var fav_btn := _btn(actions, "取消收藏" if bool(lap.get("favorite", false)) else "收藏")
		fav_btn.pressed.connect(func() -> void:
			_store.set_lap_favorite(lap_id, not bool(lap.get("favorite", false)))
			_refresh_library())
		var hide_btn := _btn(actions, "恢复显示" if bool(lap.get("hidden", false)) else "隐藏")
		hide_btn.pressed.connect(func() -> void:
			_store.update_lap_fields(lap_id, {"hidden": not bool(lap.get("hidden", false))})
			_segment_needs_refresh = true
			_refresh_library())
		var exp_lap := _btn(actions, "导出本圈")
		exp_lap.pressed.connect(func() -> void:
			_open_export_dialog([str(rec["recording_id"])], [lap_id]))
		var del_btn := _btn(actions, "删除轨迹" if str(rec.get("mode", "")) == "race" else "删除本圈录制")
		del_btn.pressed.connect(func() -> void: _confirm_delete([lap_id], []))
		if str(rec.get("mode", "")) == "race":
			var to_race := _btn(more, "所属场次")
			to_race.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			to_race.pressed.connect(func() -> void:
				_view_laps = false
				_sync_view_buttons()
				_set_topn(0)
				_sort_mode = 0
				_refresh_sort_picker()
				_expanded_races[_race_row_key(rec)] = true
				_refresh_library())
	else:
		var mode := str(rec.get("mode", ""))
		if not rec.is_empty():
			var row1 := RaceUI.box_horizontal(6)
			_detail_box.add_child(row1)
			var rec_play := _btn(row1, "回放本趟" if mode == "free_flight" else "回放本场", true)
			rec_play.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			rec_play.pressed.connect(func() -> void:
				_open_player({"mode": "race", "recording_id": rec_id,
					"track_id": str(rec.get("track_id", "")),
					"layout_revision": int(rec.get("layout_revision", 1)),
					"title": ("回放本趟 · " if mode == "free_flight" else "回放整场 · ") \
						+ _store.recording_title(rec, str(rec.get("driver_name", "")))}))
			var rec_export := _btn(row1, "导出")
			rec_export.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			rec_export.pressed.connect(func() -> void:
				_open_export_dialog([rec_id], []))
			var more := RaceUI.disclosure(_detail_box, "更多操作")
			var row2 := RaceUI.flow(6)
			more.add_child(row2)
			var rec_fav := _btn(row2, "取消收藏" if bool(rec.get("favorite", false)) else "收藏")
			rec_fav.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			rec_fav.pressed.connect(func() -> void:
				_store.set_recording_favorite(rec_id, not bool(rec.get("favorite", false)))
				_refresh_library())
			var rec_hide := _btn(row2, "恢复显示" if bool(rec.get("hidden", false)) else "隐藏")
			rec_hide.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			rec_hide.pressed.connect(func() -> void:
				_store.update_recording_fields(rec_id, {"hidden": not bool(rec.get("hidden", false))})
				_segment_needs_refresh = true
				_refresh_library())
			var rec_del := _btn(row2, "删除录制")
			rec_del.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			rec_del.pressed.connect(func() -> void: _confirm_delete([], [rec_id]))
	_build_detail_editor(item, lap_id, rec_id)

func _build_detail_editor(item: Dictionary, lap_id: String, rec_id: String) -> void:
	var editor := RaceUI.disclosure(_detail_box, "编辑名称与备注")
	var toggle_idx := editor.get_index() - 1
	if toggle_idx >= 0 and toggle_idx < _detail_box.get_child_count():
		_detail_edit_toggle = _detail_box.get_child(toggle_idx) as Button
	var name_edit := LineEdit.new()
	name_edit.text = str(item.get("name_local", ""))
	name_edit.placeholder_text = "名称"
	name_edit.custom_minimum_size.y = 42
	RaceUI.input_field(name_edit)
	editor.add_child(name_edit)
	_detail_name_edit = name_edit
	var note_edit := TextEdit.new()
	note_edit.text = str(item.get("note_local", ""))
	note_edit.placeholder_text = "备注"
	note_edit.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	note_edit.custom_minimum_size.y = 92
	RaceUI.input_field(note_edit)
	editor.add_child(note_edit)
	var save := _btn(editor, "保存", true)
	save.pressed.connect(func() -> void:
		var fields := {"name_local": name_edit.text.strip_edges(), "note_local": note_edit.text.strip_edges()}
		var saved := _store.update_lap_fields(lap_id, fields) if not lap_id.is_empty() else _store.update_recording_fields(rec_id, fields)
		_notice("已保存。" if saved else "保存失败，请重试。")
		if saved:
			_segment_names_dirty = true
			_refresh_library())

func _notice(text: String) -> void:
	_notice_label.text = text
	_notice_label.visible = not text.is_empty()

func _set_shadow(lap_id: String) -> void:
	var elig := ReplayPackage.shadow_eligibility(_store, lap_id)
	if not bool(elig.get("ok", false)):
		_notice("不能作影子：" + str(elig.get("reason", "")))
		return
	_settings.shadow_lap_id = lap_id
	_settings.save_local()
	shadow_chosen.emit(lap_id)
	_notice("已选为影子——去单人计时发车，正式过线时虚影同步出发。")

# ---- playback ------------------------------------------------------------------

func _segment_replay_title(passages: Array) -> String:
	var names: Array = []
	for p in passages:
		var saved := _store.passage_display_name(p)
		if not saved.is_empty() and not names.has(saved):
			names.append(saved)
	if names.is_empty():
		return "赛段回放 · A 点对齐"
	if passages.size() <= 1:
		return "赛段回放 · " + str(names[0])
	if names.size() == 1:
		return "赛段回放 · %s · %d 条" % [str(names[0]), passages.size()]
	return "赛段回放 · %s 等 %d 条" % [str(names[0]), passages.size()]

func _open_player(spec: Dictionary) -> void:
	if not _player.is_open():
		_focus_before_replay = get_viewport().gui_get_focus_owner()
	_panel.visible = false
	_bg.visible = false
	_player.open(_store, _profile, spec, _settings)

func _laps_multi_title(ids: Array) -> String:
	var first_name := ""
	for lap_id in ids:
		var saved := _store.saved_lap_name(_store.lap(str(lap_id)))
		if not saved.is_empty():
			first_name = saved
			break
	if first_name.is_empty():
		return "整圈对齐回放"
	if ids.size() == 1:
		return "整圈对齐回放 · " + first_name
	return "整圈对齐回放 · %s 等 %d 圈" % [first_name, ids.size()]

func _on_player_closed() -> void:
	_panel.visible = true
	_bg.visible = true
	if is_instance_valid(_focus_before_replay) and _focus_before_replay.is_visible_in_tree():
		_focus_before_replay.grab_focus()
	_focus_before_replay = null

func _play_selected_laps() -> void:
	var ids := _selected_laps.keys()
	if ids.is_empty():
		_notice("先勾选要同时回放的圈。")
		return
	var first_lap := _store.lap(str(ids[0]))
	var first_rec := _store.recording(str(first_lap.get("recording_id", "")))
	for lap_id in ids:
		var other_lap := _store.lap(str(lap_id))
		var other_rec := _store.recording(str(other_lap.get("recording_id", "")))
		if str(other_rec.get("track_id", "")) != str(first_rec.get("track_id", "")) \
				or int(other_rec.get("layout_revision", 1)) != int(first_rec.get("layout_revision", 1)):
			_notice("同时回放的圈必须属于同一赛道布局。")
			return
	_open_player({"mode": "laps_multi", "lap_ids": ids,
		"track_id": str(first_rec.get("track_id", "")),
		"layout_revision": int(first_rec.get("layout_revision", 1)),
		"title": _laps_multi_title(ids)})

# ---- delete / export / import ----------------------------------------------------

func _confirm_delete(lap_ids: Array, rec_ids: Array) -> void:
	var body := _modal_panel("删除预览")
	var text_lbl := RaceUI.label("", 17)
	text_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.add_child(text_lbl)
	var fav_check := _check(body, "包含收藏")
	fav_check.toggled.connect(func(on: bool) -> void:
		text_lbl.text = _plan_text(_store.delete_plan(lap_ids, rec_ids, on)))
	text_lbl.text = _plan_text(_store.delete_plan(lap_ids, rec_ids, false))
	var row := RaceUI.box_horizontal(7)
	body.add_child(row)
	var confirm := _btn(row, "确认删除", true)
	confirm.pressed.connect(func() -> void:
		var current := _store.delete_plan(lap_ids, rec_ids, fav_check.button_pressed)
		_close_modal()
		if not _store.execute_delete(current):
			_notice("删除失败，可以稍后重试。")
			return
		_segment_needs_refresh = true
		_selected_laps.clear()
		_checked_recs.clear()
		_notice("已删除，释放约 %.1f MB。" % (float(int(current.get("bytes", 0))) / 1048576.0))
		_refresh_all())
	var cancel := _btn(row, "取消")
	cancel.pressed.connect(_close_modal)

func _plan_text(plan: Dictionary) -> String:
	var races: Dictionary = plan.get("races", {})
	var text := "将删除 %d 圈轨迹、%d 条录制，预计可复用 %.1f MB。" % [
		(plan.get("laps", []) as Array).size(), (plan.get("recordings", []) as Array).size(),
		float(int(plan.get("bytes", 0))) / 1048576.0]
	var skipped := (plan.get("skipped_favorite_laps", []) as Array).size() \
		+ (plan.get("skipped_favorite_recordings", []) as Array).size()
	if skipped > 0:
		text += "\n跳过 %d 个收藏（勾选包含收藏后才删除）。" % skipped
	if bool(plan.get("blocked_favorite_inside", false)):
		text += "\n提示：所选整场中含收藏圈，默认跳过整场删除；勾选包含收藏后才删除。"
	if not races.is_empty():
		text += "\n受影响场次 %d 场：删除圈的时间轴将留缺口，官方成绩保留。" % races.size()
	return text

func _delete_selected() -> void:
	if _view_laps:
		if _selected_laps.is_empty():
			_notice("先勾选要删除的圈。")
			return
		_confirm_delete(_selected_laps.keys(), [])
	else:
		if _checked_recs.is_empty():
			_notice("先展开场次并勾选要删除的整场录制。")
			return
		_confirm_delete([], _checked_recs.keys())

func _export_selected() -> void:
	var rec_ids: Array = []
	var lap_ids: Array = []
	if _view_laps:
		for lap_id in _selected_laps:
			var lap := _store.lap(str(lap_id))
			if not lap.is_empty() and not rec_ids.has(str(lap["recording_id"])):
				rec_ids.append(str(lap["recording_id"]))
			if not lap.is_empty() and not lap_ids.has(str(lap_id)):
				lap_ids.append(str(lap_id))
	else:
		rec_ids = _checked_recs.keys()
	if rec_ids.is_empty():
		_notice("先勾选要导出的圈/场次。")
		return
	_open_export_dialog(rec_ids, lap_ids)

func _open_export_dialog(recording_ids: Array, lap_ids: Array = []) -> void:
	if not is_visible_in_tree():
		return
	var dlg := _new_file_dialog(FileDialog.FILE_MODE_SAVE_FILE, "导出驾驶记录")
	dlg.current_file = "duskridge_record.drr"
	dlg.file_selected.connect(func(path: String) -> void:
		_close_file_dialog()
		var result := ReplayPackage.export_package(_store, recording_ids, path,
			_export_notes.button_pressed if _export_notes else false, lap_ids)
		_notice("导出完成：%d 条录制、%d 块。" % [int(result.get("recordings", 0)), int(result.get("blocks", 0))] \
			if bool(result.get("ok", false)) else "导出失败：" + str(result.get("error", "")))
		_refresh_library())
	dlg.popup_centered_ratio(0.55)

func _open_import_dialog() -> void:
	var dlg := _new_file_dialog(FileDialog.FILE_MODE_OPEN_FILE, "导入驾驶记录")
	dlg.file_selected.connect(func(path: String) -> void:
		_close_file_dialog()
		_preview_import(path))
	dlg.popup_centered_ratio(0.55)

func _new_file_dialog(mode: FileDialog.FileMode, title: String) -> FileDialog:
	_close_file_dialog()
	var dlg := FileDialog.new()
	dlg.file_mode = mode
	dlg.access = FileDialog.ACCESS_FILESYSTEM
	dlg.filters = PackedStringArray(["*.drr ; 暮光公路记录包"])
	dlg.title = title
	dlg.use_native_dialog = true
	add_child(dlg)
	_file_dialog = dlg
	dlg.canceled.connect(_close_file_dialog)
	return dlg

func _close_file_dialog() -> void:
	if not _file_dialog:
		return
	var dlg := _file_dialog
	_file_dialog = null
	dlg.hide()
	dlg.queue_free()

func _preview_import(path: String) -> void:
	var preview := ReplayPackage.preview(path, _store)
	if not bool(preview.get("ok", false)):
		_notice("导入预览失败：" + str(preview.get("error", "")))
		_refresh_library()
		return
	var summary: Dictionary = preview["summary"]
	var lines: Array = ["即将导入："]
	for rec in summary.get("recordings", []):
		lines.append("· %s · %s · %s%s" % [_driver_label(rec),
			_car_label(str(rec.get("car_id", ""))), _mode_label(str(rec.get("mode", ""))),
			"（已有，重复导入将去重）" if bool(rec.get("exists", false)) else ""])
	lines.append("新增块 %d · 重复块 %d · 冲突块 %d" % [int(summary.get("new_blocks", 0)),
		int(summary.get("duplicate_blocks", 0)), (summary.get("conflicts", []) as Array).size()])
	var locally_deleted := int(summary.get("locally_deleted_blocks", 0))
	if locally_deleted > 0:
		lines.append("跳过 %d 个已在本机删除的轨迹块" % locally_deleted)
	var body := _modal_panel("导入预览")
	var lbl := RaceUI.label("\n".join(lines), 17)
	lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.add_child(lbl)
	var row := RaceUI.box_horizontal(7)
	body.add_child(row)
	var do_import := _btn(row, "导入（冲突保留现有）", true)
	do_import.pressed.connect(func() -> void:
		var result := ReplayPackage.import_package(path, _store, false)
		_segment_needs_refresh = true
		_close_modal()
		_notice("导入完成：新增 %d 块，跳过 %d 块。" % [int(result.get("added_blocks", 0)),
			int(result.get("skipped_blocks", 0))] if bool(result.get("ok", false))
			else "导入未完成：" + str(result.get("error", "")))
		_refresh_all())
	var keep_copy := _btn(row, "冲突另存副本")
	keep_copy.pressed.connect(func() -> void:
		var result := ReplayPackage.import_package(path, _store, true)
		_segment_needs_refresh = true
		_close_modal()
		_notice("导入完成（副本）" if bool(result.get("ok", false)) else "导入失败：" + str(result.get("error", "")))
		_refresh_all())
	var cancel := _btn(row, "取消")
	cancel.pressed.connect(_close_modal)

func _modal_panel(title: String) -> VBoxContainer:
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
	panel.custom_minimum_size = Vector2(560, 0)
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	center.add_child(panel)
	var box := RaceUI.box_vertical(10)
	panel.add_child(box)
	box.add_child(RaceUI.label(title, 24))
	RaceUI.line(box)
	return box

func _close_modal() -> void:
	if _modal:
		_modal.hide()
		_modal.queue_free()
		_modal = null

# ---- storage ---------------------------------------------------------------------

func _build_storage(root: VBoxContainer) -> void:
	_storage_scroll = ScrollContainer.new()
	_storage_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_storage_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_storage_scroll.follow_focus = true
	root.add_child(_storage_scroll)
	_storage_box = RaceUI.box_vertical(14)
	_storage_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_storage_scroll.add_child(_storage_box)
	var metrics := RaceUI.box_horizontal(12)
	_storage_box.add_child(metrics)
	for caption in ["录制占用", "完整圈", "待清理的未完成录制"]:
		var card := RaceUI.surface()
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		metrics.add_child(card)
		var metric := RaceUI.box_vertical(2)
		card.add_child(metric)
		metric.add_child(RaceUI.label(caption, 16, RaceUI.SUBTLE))
		var value := RaceUI.label("—", 38, RaceUI.AMBER, true)
		metric.add_child(value)
		_storage_metrics.append(value)
	_storage_stats_label = RaceUI.label("", 15, RaceUI.MUTED)
	_storage_box.add_child(_storage_stats_label)
	var sections := RaceUI.box_horizontal(12)
	_storage_box.add_child(sections)
	var manage_panel := RaceUI.surface()
	manage_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sections.add_child(manage_panel)
	var manage := RaceUI.box_vertical(10)
	manage_panel.add_child(manage)
	manage.add_child(RaceUI.label("管理记录", 20))
	var quick := RaceUI.box_horizontal(7)
	manage.add_child(quick)
	_cleanup_unfinished_btn = _btn(quick, "清理未完成圈")
	_cleanup_unfinished_btn.pressed.connect(func() -> void:
		var recordings := _unfinished_practice_recordings()
		if not recordings.is_empty():
			_confirm_delete([], recordings))
	var q_all := _btn(quick, "查看全部记录")
	q_all.pressed.connect(func() -> void:
		_reset_defaults()
		_set_topn(0)
		_sort_mode = 0
		_refresh_sort_picker()
		_refresh_filter_pickers()
		_show_tab("library"))
	RaceUI.line(manage)
	var actions := RaceUI.flow()
	manage.add_child(actions)
	var compact_btn := _btn(actions, "整理存储")
	compact_btn.tooltip_text = "回收已删除记录占用的磁盘空间"
	compact_btn.pressed.connect(func() -> void:
		var freed := _store.compact()
		_notice("已整理，回收约 %.1f MB。" % (float(freed) / 1048576.0))
		_refresh_storage())
	var clear_btn := _btn(actions, "清空驾驶记录")
	clear_btn.pressed.connect(_confirm_clear_all)
	var settings_panel := RaceUI.surface()
	settings_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sections.add_child(settings_panel)
	var settings := RaceUI.box_vertical(8)
	settings_panel.add_child(settings)
	settings.add_child(RaceUI.label("记录选项", 20))
	_export_notes = _check(settings, "导出时附带本机名称和备注")
	var advanced := RaceUI.disclosure(settings, "高级录制设置")
	var crow := RaceUI.box_horizontal(8)
	advanced.add_child(crow)
	crow.add_child(RaceUI.label("提交间隔", 17))
	_commit_slider = HSlider.new()
	_commit_slider.min_value = 2.0
	_commit_slider.max_value = 30.0
	_commit_slider.step = 1.0
	_commit_slider.custom_minimum_size = Vector2(104, 40)
	_commit_slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_commit_slider.value_changed.connect(func(v: float) -> void:
		_commit_label.text = "%d 秒" % int(round(v)))
	crow.add_child(_commit_slider)
	_commit_label = RaceUI.label("10 秒", 18, RaceUI.AMBER)
	crow.add_child(_commit_label)
	var brow := RaceUI.box_horizontal(8)
	advanced.add_child(brow)
	brow.add_child(RaceUI.label("待写缓冲上限", 17))
	_buffer_picker = RaceUI.picker("待写缓冲上限", 155)
	_buffer_picker.add_item("256 KiB", 256 * 1024)
	_buffer_picker.add_item("1 MiB（默认）", 1024 * 1024)
	_buffer_picker.add_item("4 MiB", 4 * 1024 * 1024)
	brow.add_child(_buffer_picker)
	var save_settings := _btn(advanced, "保存录制设置", true)
	save_settings.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	save_settings.pressed.connect(func() -> void:
		_settings.commit_interval_s = _commit_slider.value
		_settings.buffer_cap_bytes = int(_buffer_picker.get_item_id(_buffer_picker.selected))
		_settings.save_local()
		_notice("录制设置已保存，下次开始录制时生效。"))

func _refresh_storage() -> void:
	if _store == null or _storage_stats_label == null:
		return
	var stats := _store.storage_stats()
	var old_unfinished := _unfinished_practice_recordings()
	var official_only := 0
	for lap in _store.laps():
		if str(lap.get("status", "")) == "complete" and bool(lap.get("trace_deleted", false)):
			official_only += 1
	_storage_metrics[0].text = "%.1f MB" % (float(int(stats["bytes"])) / 1048576.0)
	_storage_metrics[1].text = str(stats["complete_laps"])
	_storage_metrics[2].text = str(old_unfinished.size())
	_cleanup_unfinished_btn.disabled = old_unfinished.is_empty()
	_storage_stats_label.text = "录制 %d 条  ·  索引 %.0f KB" % [
		int(stats["recordings"]), float(int(stats["index_bytes"])) / 1024.0]
	if official_only > 0:
		_storage_stats_label.text += "  ·  仅官方成绩 %d 圈" % official_only
	_commit_slider.value = _settings.commit_interval_s
	_commit_label.text = "%d 秒" % int(round(_settings.commit_interval_s))
	var want := _settings.buffer_cap_bytes
	for i in _buffer_picker.item_count:
		if int(_buffer_picker.get_item_id(i)) == want:
			_buffer_picker.select(i)

func _unfinished_practice_recordings() -> Array:
	var ids: Array = []
	for rec: Dictionary in _store.recordings_view():
		if str(rec.get("mode", "")) != "practice_lap" or str(rec.get("status", "")) == "open":
			continue
		var id := str(rec["recording_id"])
		var has_complete := _store.laps_of_recording_view(id).any(func(lap: Dictionary) -> bool:
			return str(lap.get("status", "")) == "complete")
		if not has_complete:
			ids.append(id)
	return ids

func _confirm_clear_all() -> void:
	var all_laps: Array = []
	for lap in _store.laps():
		all_laps.append(str(lap["lap_id"]))
	var all_recs: Array = []
	for rec in _store.recordings():
		all_recs.append(str(rec["recording_id"]))
	var body := _modal_panel("清空驾驶记录")
	var lbl := RaceUI.label("", 17)
	lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.add_child(lbl)
	var fav_check := _check(body, "包含收藏（默认跳过收藏）")
	var seg_check := _check(body, "同时删除已保存的赛段")
	var refresh_preview := func(_on: bool) -> void:
		var plan := _store.delete_plan(all_laps, all_recs, fav_check.button_pressed)
		lbl.text = _plan_text(plan) + "\n赛段 %d 个%s" % [_store.segments().size(),
			"将一并删除。" if seg_check.button_pressed else "将保留。"]
	fav_check.toggled.connect(refresh_preview)
	seg_check.toggled.connect(refresh_preview)
	refresh_preview.call(false)
	var row := RaceUI.box_horizontal(7)
	body.add_child(row)
	var confirm := _btn(row, "确认清空", true)
	confirm.pressed.connect(func() -> void:
		_close_modal()
		if not _store.execute_delete(_store.delete_plan(all_laps, all_recs, fav_check.button_pressed)):
			_notice("清空驾驶记录失败，可以稍后重试。")
			return
		_segment_needs_refresh = true
		var segments_ok := true
		if seg_check.button_pressed:
			for seg in _store.segments():
				if not _store.delete_segment(str(seg["segment_id"])):
					segments_ok = false
		_selected_laps.clear()
		_refresh_all()
		_notice("驾驶记录已清理。" if segments_ok else "已清理驾驶记录，部分赛段删除失败。"))
	var cancel := _btn(row, "取消")
	cancel.pressed.connect(_close_modal)
