class_name SegmentPage
extends VBoxContainer
## Segment picking + ranking (spec §4, interaction §2). A preview lap drives
## the map marker and timeline together; A/B are finite timing planes built
## from the preview pose, and rankings are recomputed on every edit release.

signal play_passages(passages: Array, initial_clock_us: float)
signal play_lap(lap_id: String)

const TOPN_VALUES := [3, 5, 10, 20, 0]
const ScenePreview := preload("res://ui/driving_analysis/segment_preview.gd")

var _store: ReplayStore
var _profile: DriverProfile
var overlay_parent: Control
var _built := false
var _track_id := ""
var _preview_lap_id := ""
var _preview_track: PlaybackTrack
var _preview_frames: Array = []
var _preview_samples: Array = []  # {t_us:int, xz:Vector2} inside the preview range
var _range_min := 0
var _range_max := 1000000
var _clock_us := 0
var _playing_preview := false
var _plane_a: Dictionary = {}
var _plane_b: Dictionary = {}
var _set_mode := "a"
var _query_counter := 0
var _all_passages: Array = []
var _selected := {}  # passage_id -> passage
var _passage_checks := {}
var _saved_segment_id := ""
var _saved_revision := 0
var _ab_too_close := false
var _no_preview := false

var _track_picker: OptionButton
var _preview_picker: OptionButton
var _preview_options: Array = []  # lap_ids
var _topn_picker: OptionButton
var _car_checks: Dictionary = {}
var _inc_resets: CheckButton
var _inc_incomplete: CheckButton
var _inc_others: CheckButton
var _flying_only := false
var _map: RoutePlot
var _scene_preview: ScenePreview
var _timeline: TimelineScrub
var _status: Label
var _fast_box: VBoxContainer
var _slow_box: VBoxContainer
var _trend_box: VBoxContainer
var _sel_label: Label
var _selection_bar: VBoxContainer
var _ab_label: Label
var _play_btn: Button
var _name_edit: LineEdit
var _saved_picker: OptionButton
var _saved_ids: Array = []
var _save_btn: Button
var _set_a_btn: Button
var _set_b_btn: Button
var _swap_btn: Button
var _clear_btn: Button
var _together_btn: Button
var _curve_btn: Button
var _curve_modal: Control
var _trend_source: Array = []
var _day_filter := ""

func setup_page(store: ReplayStore, profile: DriverProfile) -> void:
	_store = store
	_profile = profile
	if not _built:
		_build()
		_built = true
		_refresh_track_picker()
	else:
		_on_track_changed()

func _btn(parent: Container, text: String, primary := false) -> Button:
	var b := RaceUI.button(text, primary, 40)
	b.add_theme_font_size_override("font_size", 16)
	parent.add_child(b)
	return b

func _build() -> void:
	add_theme_constant_override("separation", 8)
	var row1 := RaceUI.flow()
	add_child(row1)
	_track_picker = RaceUI.picker("选择赛道", 145)
	_track_picker.item_selected.connect(func(_i: int) -> void: _on_track_changed())
	row1.add_child(_track_picker)
	_preview_picker = RaceUI.picker("更换预览圈", 348)
	_preview_picker.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_preview_picker.item_selected.connect(func(i: int) -> void:
		if i >= 0 and i < _preview_options.size():
			_set_preview_lap(_preview_options[i]))
	row1.add_child(_preview_picker)
	_topn_picker = RaceUI.picker("Top N", 96)
	for n in TOPN_VALUES:
		_topn_picker.add_item("Top %s" % ("全部" if n == 0 else str(n)), n)
	_topn_picker.select(1)
	_topn_picker.item_selected.connect(func(_i: int) -> void: _publish_results())
	_saved_picker = RaceUI.picker("我的赛段", 144)
	_saved_picker.item_selected.connect(_on_saved_opened)
	row1.add_child(_saved_picker)
	_save_btn = _btn(row1, "保存赛段")
	_save_btn.pressed.connect(_toggle_name_row)
	var filter := RaceUI.tab("筛选")
	RaceUI.style_toggle(filter)
	row1.add_child(filter)
	var name_row := RaceUI.box_horizontal(7)
	add_child(name_row)
	name_row.name = "NameRow"
	_name_edit = LineEdit.new()
	_name_edit.placeholder_text = "赛段名，如：港区发卡弯"
	_name_edit.custom_minimum_size = Vector2(240, 44)
	RaceUI.input_field(_name_edit)
	name_row.add_child(_name_edit)
	var do_save := _btn(name_row, "确认保存", true)
	do_save.pressed.connect(_save_segment)
	var cancel := _btn(name_row, "取消")
	cancel.pressed.connect(func() -> void: name_row.hide())
	name_row.hide()
	var row2 := RaceUI.flow(10)
	add_child(row2)
	row2.name = "CarRow"
	row2.hide()
	filter.toggled.connect(func(on: bool) -> void: row2.visible = on)
	var inc2 := _check(row2, "含复位")
	inc2.toggled.connect(func(_on: bool) -> void: _run_query())
	_inc_resets = inc2
	_inc_incomplete = _check(row2, "含未完成圈")
	_inc_incomplete.button_pressed = true
	_inc_incomplete.toggled.connect(func(_on: bool) -> void: _run_query())
	var inc3 := _check(row2, "全部车手")
	inc3.toggled.connect(func(_on: bool) -> void: _run_query())
	_inc_others = inc3
	var inc4 := _check(row2, "只看飞驰圈")
	inc4.toggled.connect(func(on: bool) -> void:
		_flying_only = on
		_run_query())
	var body := HBoxContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 10)
	add_child(body)
	var map_panel := RaceUI.surface()
	map_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_child(map_panel)
	var left := RaceUI.box_vertical(6)
	map_panel.add_child(left)
	var map_header := RaceUI.box_horizontal()
	left.add_child(map_header)
	map_header.add_child(RaceUI.label("赛道预览", 18))
	RaceUI.space(map_header, 0, true, true)
	_ab_label = RaceUI.label("", 15, RaceUI.SUBTLE)
	map_header.add_child(_ab_label)
	_map = RoutePlot.new()
	_map.custom_minimum_size = Vector2(320, 188)
	_map.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_map.point_clicked.connect(_on_map_clicked)
	_map.gate_drag_started.connect(func(_which: String) -> void:
		_pause_preview())
	_map.gate_dragged.connect(_on_map_gate_dragged)
	_map.gate_drag_ended.connect(func(_which: String) -> void:
		_commit_ab_edit())
	left.add_child(_map)
	_scene_preview = ScenePreview.new()
	_scene_preview.custom_minimum_size.y = 120
	left.add_child(_scene_preview)
	_timeline = TimelineScrub.new()
	_timeline.playhead_changed.connect(func(us: int) -> void:
		_clock_us = us
		_refresh_preview_marker())
	_timeline.drag_started.connect(func(_kind: String) -> void:
		_pause_preview())
	_timeline.point_previewed.connect(_on_point_previewed)
	_timeline.edited.connect(func() -> void:
		_commit_ab_edit())
	left.add_child(_timeline)
	var transport := RaceUI.flow(6)
	left.add_child(transport)
	_play_btn = _btn(transport, "▶ 预览播放")
	RaceUI.style_toggle(_play_btn)
	_play_btn.toggled.connect(func(on: bool) -> void:
		_playing_preview = on
		_play_btn.text = "⏸ 预览暂停" if on else "▶ 预览播放")
	var set_a := _btn(transport, "设为 A")
	_set_a_btn = set_a
	set_a.pressed.connect(func() -> void: _set_point_from_playhead("a"))
	var set_b := _btn(transport, "设为 B")
	_set_b_btn = set_b
	set_b.pressed.connect(func() -> void: _set_point_from_playhead("b"))
	var swap := _btn(transport, "交换 A/B")
	_swap_btn = swap
	swap.pressed.connect(func() -> void:
		var tmp := _plane_a
		_plane_a = _plane_b
		_plane_b = tmp
		var ta := _timeline.a_us
		_timeline.a_us = _timeline.b_us
		_timeline.b_us = ta
		_timeline.queue_redraw()
		_refresh_ab()
		_run_query())
	var ranks := RaceUI.surface()
	ranks.custom_minimum_size.x = 440
	body.add_child(ranks)
	var right := RaceUI.box_vertical(8)
	ranks.add_child(right)
	var rank_tabs := RaceUI.box_horizontal(3)
	right.add_child(rank_tabs)
	_status = RaceUI.label("", 15, RaceUI.SUBTLE)
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	right.add_child(_status)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.follow_focus = true
	right.add_child(scroll)
	var results := VBoxContainer.new()
	results.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	results.add_theme_constant_override("separation", 8)
	scroll.add_child(results)
	_fast_box = VBoxContainer.new()
	results.add_child(_fast_box)
	_slow_box = VBoxContainer.new()
	results.add_child(_slow_box)
	_trend_box = VBoxContainer.new()
	results.add_child(_trend_box)
	var rank_group := ButtonGroup.new()
	var rank_views := {"最快": _fast_box, "最慢": _slow_box, "趋势": _trend_box}
	for caption in rank_views:
		var view := rank_views[caption] as VBoxContainer
		var tab := RaceUI.tab(str(caption))
		tab.toggle_mode = true
		tab.button_group = rank_group
		tab.set_pressed_no_signal(caption == "最快")
		view.visible = caption == "最快"
		rank_tabs.add_child(tab)
		tab.pressed.connect(func() -> void:
			for list: VBoxContainer in rank_views.values():
				list.visible = list == view
			scroll.scroll_vertical = 0)
	RaceUI.space(rank_tabs, 0, true, true)
	rank_tabs.add_child(_topn_picker)
	_selection_bar = RaceUI.box_vertical(6)
	right.add_child(_selection_bar)
	RaceUI.line(_selection_bar)
	var bottom := RaceUI.flow(6)
	_selection_bar.add_child(bottom)
	_selection_bar.hide()
	_sel_label = RaceUI.label("已选 0 条", 15, RaceUI.SUBTLE)
	bottom.add_child(_sel_label)
	var clear_btn := _btn(bottom, "清除")
	_clear_btn = clear_btn
	clear_btn.pressed.connect(func() -> void:
		_selected.clear()
		_refresh_selection_bar()
		_publish_results())
	var together := _btn(bottom, "同时回放", true)
	_together_btn = together
	together.pressed.connect(func() -> void:
		var chosen := _selected_values()
		chosen.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
			return int(a["duration_us"]) < int(b["duration_us"]))
		if not chosen.is_empty():
			play_passages.emit(chosen, -2000000.0))
	var curve_btn := _btn(bottom, "曲线对比")
	_curve_btn = curve_btn
	curve_btn.pressed.connect(_open_curve_compare)

func _check(parent: Container, text: String) -> CheckButton:
	var c := RaceUI.check_button()
	c.text = text
	c.custom_minimum_size.y = 40
	c.add_theme_font_override("font", RaceUI.body_font())
	c.add_theme_font_size_override("font_size", 16)
	c.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	parent.add_child(c)
	return c

func _selected_track_id() -> String:
	var idx := _track_picker.selected
	if idx >= 0 and idx < TrackCatalog.TRACKS.size():
		return TrackCatalog.TRACKS[idx].id
	return TrackCatalog.DEFAULT_ID

func _refresh_track_picker() -> void:
	_track_picker.clear()
	var preferred := _profile.practice_track_id if _profile else TrackCatalog.DEFAULT_ID
	var select_idx := 0
	for i in TrackCatalog.TRACKS.size():
		var t := TrackCatalog.TRACKS[i]
		_track_picker.add_item(t.display_name, i)
		if t.id == preferred:
			select_idx = i
	_track_picker.select(select_idx)
	_on_track_changed()

func _refresh_saved_picker() -> void:
	_saved_picker.clear()
	_saved_ids = [""]
	_saved_picker.add_item("我的赛段…")
	for seg in _store.segments():
		_saved_picker.add_item(str(seg.get("name", "赛段")))
		_saved_ids.append(str(seg.get("segment_id", "")))
	var selected := _saved_ids.find(_saved_segment_id)
	if selected < 0:
		_saved_segment_id = ""
		_saved_revision = 0
	_saved_picker.select(maxi(0, selected))

func _on_track_changed(saved: Dictionary = {}, preferred_lap := "") -> void:
	var track_changed := _track_id != _selected_track_id()
	_track_id = _selected_track_id()
	if track_changed or not saved.is_empty():
		_plane_a = {}
		_plane_b = {}
		_saved_segment_id = ""
		_saved_revision = 0
		_selected.clear()
		(get_node("NameRow") as Control).hide()
		_name_edit.text = ""
	if not saved.is_empty():
		var definition: Dictionary = saved.get("definition", {})
		_plane_a = _deserialize_plane(definition.get("a", {}))
		_plane_b = _deserialize_plane(definition.get("b", {}))
		_saved_segment_id = str(saved["segment_id"])
		_saved_revision = int(saved.get("revision", 1))
		_name_edit.text = str(saved.get("name", ""))
	_refresh_saved_picker()
	_rebuild_car_checks()
	_refresh_preview_options(preferred_lap)

func _rebuild_car_checks() -> void:
	var row := get_node_or_null("CarRow") as HFlowContainer
	if row == null:
		return
	for child in row.get_children():
		if child.name.begins_with("CarCheck_"):
			row.remove_child(child)
			child.queue_free()
	_car_checks.clear()
	var track_id := _selected_track_id()
	var cars: Array = []
	for rec in _store.recordings():
		if str(rec.get("track_id", "")) == track_id and not cars.has(str(rec.get("car_id", ""))):
			cars.append(str(rec.get("car_id", "")))
	if cars.is_empty() and _profile:
		cars.append(_profile.car_id)
	for car_id in cars:
		var c := _check(row, _car_label(car_id))
		c.name = "CarCheck_" + car_id
		c.button_pressed = car_id == _profile.car_id
		c.toggled.connect(func(_on: bool) -> void: _run_query())
		_car_checks[car_id] = c

func _car_label(car_id: String) -> String:
	if not CarCatalog.has_car(car_id):
		return car_id
	var car := CarCatalog.get_car(car_id)
	return car.display_name_local if not car.display_name_local.is_empty() else car.display_name

func _preview_candidates() -> Array:
	var track_id := _selected_track_id()
	var spec := TrackCatalog.find_track(track_id)
	var out: Array = []
	for lap in _store.laps():
		var rec := _store.recording(str(lap.get("recording_id", "")))
		if rec.is_empty() or str(rec.get("track_id", "")) != track_id:
			continue
		if spec and int(rec.get("layout_revision", 1)) != spec.layout_revision:
			continue
		if str(lap.get("status", "")) not in ["complete", "incomplete"] or bool(lap.get("trace_deleted", false)) \
				or bool(lap.get("hidden", false)) or bool(rec.get("hidden", false)):
			continue
		out.append({"lap": lap, "rec": rec})
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return int(a["rec"].get("recorded_at_ms", 0)) > int(b["rec"].get("recorded_at_ms", 0)))
	return out

func _preview_lap_label(lap: Dictionary, rec: Dictionary) -> String:
	var label := "%s · %s · %s" % [_store.lap_title(lap),
		_car_label(str(rec.get("car_id", ""))),
		RaceUI.clock_label(float(lap.get("official_us", 0)) / 1000000.0)]
	if bool(lap.get("is_start_lap", false)):
		label += " · 起步圈"
	if str(lap.get("status", "")) == "incomplete":
		label += " · 未完成圈"
	return label

func _refresh_preview_labels() -> void:
	if _preview_options.is_empty() or _preview_picker == null:
		return
	var selected_id := ""
	if _preview_picker.selected >= 0 and _preview_picker.selected < _preview_options.size():
		selected_id = str(_preview_options[_preview_picker.selected])
	var selected_idx := 0
	for i in _preview_options.size():
		var lap := _store.lap(str(_preview_options[i]))
		var rec := _store.recording(str(lap.get("recording_id", "")))
		var label := _preview_lap_label(lap, rec)
		if i < _preview_picker.item_count:
			_preview_picker.set_item_text(i, label)
		else:
			_preview_picker.add_item(label, i)
		if str(_preview_options[i]) == selected_id:
			selected_idx = i
	_preview_picker.select(selected_idx)
	if selected_idx < _preview_picker.item_count:
		_preview_picker.tooltip_text = _preview_picker.get_item_text(selected_idx)

## Re-read saved lap/recording names after a rename in the record library
## without resetting A/B, filters or preview selection.
func refresh_names() -> void:
	if not _built:
		return
	_refresh_preview_labels()
	_refresh_ab()
	_publish_results()

func _refresh_preview_options(preferred_lap := "") -> void:
	_preview_picker.clear()
	_preview_options.clear()
	var candidates := _preview_candidates()
	if not preferred_lap.is_empty() and not candidates.any(func(c: Dictionary) -> bool:
		return str(c["lap"]["lap_id"]) == preferred_lap):
		var lap := _store.lap(preferred_lap)
		if not lap.is_empty():
			candidates.push_front({"lap": lap, "rec": _store.recording(str(lap["recording_id"]))})
	for cand in candidates:
		var lap: Dictionary = cand["lap"]
		var rec: Dictionary = cand["rec"]
		var idx := _preview_options.size()
		_preview_options.append(str(lap["lap_id"]))
		_preview_picker.add_item(_preview_lap_label(lap, rec), idx)
	if candidates.is_empty():
		_retire_pending()
		_no_preview = true
		if _play_btn:
			_play_btn.set_pressed_no_signal(false)
			_play_btn.text = "▶ 预览播放"
		_playing_preview = false
		_preview_lap_id = ""
		_preview_track = null
		_preview_frames = []
		_preview_samples.clear()
		_scene_preview.unavailable("暂无轨迹画面，请先录制一圈或选择其他赛道。")
		_plane_a = {}
		_plane_b = {}
		_ab_too_close = false
		_timeline.has_a = false
		_timeline.has_b = false
		_timeline.a_us = 0
		_timeline.b_us = 0
		_timeline.playhead_us = 0
		_timeline.range_min_us = 0
		_timeline.range_max_us = 1
		_timeline.queue_redraw()
		_clock_us = 0
		_map.set_route_points([])
		_map.a_point = Vector2.INF
		_map.b_point = Vector2.INF
		_map.queue_redraw()
		_ab_label.text = "A/B 未设定"
		_ab_label.tooltip_text = ""
		_all_passages = []
		_publish_results()
		_status.text = "暂无可预览的圈：先去单人计时录一圈，或换一条有记录的赛道。"
		_set_controls_enabled(false)
		_preview_picker.add_item("暂无可预览的圈")
		_preview_picker.tooltip_text = "暂无可预览的圈"
		_preview_picker.disabled = true
		return
	_no_preview = false
	_preview_picker.disabled = false
	var chosen := 0
	for i in _preview_options.size():
		if str(_preview_options[i]) == preferred_lap:
			chosen = i
			break
		var lap := _store.lap(str(_preview_options[i]))
		var rec := _store.recording(str(lap.get("recording_id", "")))
		var cid := str(rec.get("car_id", ""))
		if preferred_lap.is_empty() and _car_checks.has(cid) and (_car_checks[cid] as CheckButton).button_pressed:
			chosen = i
			break
	_set_preview_lap(str(_preview_options[chosen]))
	_preview_picker.select(chosen)
	_preview_picker.tooltip_text = _preview_picker.get_item_text(chosen)
	_set_controls_enabled(true)
	_refresh_selection_bar()

func _set_controls_enabled(enabled: bool) -> void:
	for control in [_save_btn, _play_btn, _set_a_btn, _set_b_btn, _swap_btn, _clear_btn,
			_together_btn, _curve_btn]:
		if control:
			(control as BaseButton).disabled = not enabled
	if not enabled:
		if _clear_btn:
			_clear_btn.disabled = true
		if _together_btn:
			_together_btn.disabled = true
		if _curve_btn:
			_curve_btn.disabled = true

func _set_preview_lap(lap_id: String) -> void:
	var lap := _store.lap(lap_id)
	if lap.is_empty():
		return
	_no_preview = false
	_timeline.cancel_drag()
	if _play_btn:
		_play_btn.set_pressed_no_signal(false)
		_play_btn.text = "▶ 预览播放"
	_playing_preview = false
	_preview_lap_id = lap_id
	_preview_track = PlaybackTrack.new(_store, str(lap["recording_id"]))
	_preview_frames = _preview_track.all_frames()
	_range_min = _preview_track.start_us() if bool(lap.get("has_prefix", false)) \
		else int(lap.get("lap_start_us", 0))
	_range_max = int(lap.get("lap_end_us", 0))
	if _range_max <= _range_min:
		_range_max = _preview_track.end_us()
	_clock_us = _range_min
	_preview_samples.clear()
	for f in _preview_frames:
		var t_us := ReplayChunkCodec.tick_to_us(int(f["tick"]))
		if t_us < _range_min or t_us > _range_max:
			continue
		var p: Vector3 = f["pos"]
		_preview_samples.append({"t_us": t_us, "xz": Vector2(p.x, p.z)})
	_timeline.range_min_us = _range_min
	_timeline.range_max_us = _range_max
	_timeline.playhead_us = _clock_us
	var rec := _preview_track.recording
	_scene_preview.configure(TrackCatalog.find_track(_selected_track_id()), _profile.quality if _profile else 0,
		null, int(rec.get("layout_revision", 1)))
	var car_id := str(rec.get("car_id", ""))
	if _car_checks.has(car_id) and not (_car_checks[car_id] as CheckButton).button_pressed:
		(_car_checks[car_id] as CheckButton).set_pressed_no_signal(true)
	var poly: Array = rec.get("route_polyline", [])
	if poly.is_empty():
		poly = _live_route_points(_selected_track_id())
	_map.set_route_points(poly)
	if _plane_a.is_empty() or _plane_b.is_empty():
		var a_us := _range_min + int(float(_range_max - _range_min) * 0.3)
		var b_us := _range_min + int(float(_range_max - _range_min) * 0.42)
		_timeline.a_us = a_us
		_timeline.b_us = b_us
		_timeline.has_a = true
		_timeline.has_b = true
		_rebuild_planes_from_timeline()
	else:
		_timeline.a_us = _time_at_route_point(_plane_a.get("center", []))
		_timeline.b_us = _time_at_route_point(_plane_b.get("center", []))
		_timeline.has_a = true
		_timeline.has_b = true
	_timeline.queue_redraw()
	_refresh_preview_marker()
	_set_controls_enabled(true)
	_refresh_ab()
	_refresh_selection_bar()
	if _preview_picker and _preview_picker.selected >= 0 \
			and _preview_picker.selected < _preview_picker.item_count:
		_preview_picker.tooltip_text = _preview_picker.get_item_text(_preview_picker.selected)
	_run_query()

func _fit_text(text: String, font_size: int, max_width: float) -> String:
	var font := RaceUI.body_font()
	if font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x <= max_width:
		return text
	var ell := "…"
	var ell_w := font.get_string_size(ell, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	var lo := 0
	var hi := text.length()
	while lo < hi:
		var mid := (lo + hi + 1) / 2
		var w := font.get_string_size(text.substr(0, mid), HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
		if w + ell_w <= max_width:
			lo = mid
		else:
			hi = mid - 1
	return text.substr(0, lo).strip_edges() + ell

func _live_route_points(track_id: String) -> Array:
	var spec := TrackCatalog.find_track(track_id)
	var out: Array = []
	if spec == null:
		return out
	var track := spec.course.instantiate() as RaceTrack
	for d in range(0, ceili(track.length), 8):
		var p := track.position_at(float(d))
		out.append([p.x, p.z])
	track.free()
	return out

func _time_at_route_point(center: Variant) -> int:
	var target := Vector3.ZERO
	if center is Array and (center as Array).size() >= 3:
		target = Vector3(float(center[0]), float(center[1]), float(center[2]))
	elif center is Vector3:
		target = center
	var best := _range_min
	var best_d := INF
	for f in _preview_frames:
		var t_us := ReplayChunkCodec.tick_to_us(int(f["tick"]))
		if t_us < _range_min or t_us > _range_max:
			continue
		var d := (f["pos"] as Vector3).distance_squared_to(target)
		if d < best_d:
			best_d = d
			best = t_us
	return best

func _plane_at_us(us: int) -> Dictionary:
	if _preview_track == null:
		return {}
	var pose := _preview_track.pose_at(us)
	if not bool(pose.get("ok", false)):
		return {}
	var center: Vector3 = pose["pos"]
	var vel: Vector3 = pose["vel"]
	var normal := -((pose["basis"] as Basis).z)
	normal.y = 0.0
	if vel.length() > 4.0:
		var hv := Vector3(vel.x, 0, vel.z)
		if hv.length() > 2.0:
			normal = hv.normalized()
	if normal.length_squared() < 0.001:
		normal = Vector3.FORWARD
	normal = normal.normalized()
	var half := 13.5
	var spec := TrackCatalog.find_track(_selected_track_id())
	var rec := _preview_track.recording
	if spec and int(rec.get("layout_revision", 1)) == spec.layout_revision:
		var track := spec.course.instantiate() as RaceTrack
		var s_m := track.project(center).x
		half = track.half_width_at(s_m) + track.shoulder_width_at(s_m)
		track.free()
	return SegmentQuery.make_plane(center, normal, half, -1.0, 4.0,
		int(pose.get("prog_cm", -2147483648)) if int(pose.get("prog_cm", -2147483648)) != -2147483648 else -1)

func _rebuild_planes_from_timeline() -> void:
	var pa := _plane_at_us(_timeline.a_us)
	var pb := _plane_at_us(_timeline.b_us)
	if not pa.is_empty():
		_plane_a = pa
	else:
		_plane_a = {}
		_status.text = "A 点位于缺录区，请拖回有画面的位置。"
	if not pb.is_empty():
		_plane_b = pb
	else:
		_plane_b = {}
		_status.text = "B 点位于缺录区，请拖回有画面的位置。"
	_refresh_ab()

func _refresh_ab() -> void:
	if _plane_a.is_empty() or _plane_b.is_empty():
		_ab_label.text = "A/B 未设定"
		_map.a_point = Vector2.INF
		_map.b_point = Vector2.INF
		_map.queue_redraw()
		_ab_too_close = false
		_ab_label.tooltip_text = ""
		if _save_btn:
			_save_btn.disabled = true
		return
	var ca: Vector3 = _plane_a["center"]
	var cb: Vector3 = _plane_b["center"]
	_map.a_point = Vector2(ca.x, ca.z)
	_map.b_point = Vector2(cb.x, cb.z)
	_map.queue_redraw()
	var prefix := "A→B"
	if not _preview_lap_id.is_empty():
		var preview_lap := _store.lap(_preview_lap_id)
		var saved := _store.saved_lap_name(preview_lap)
		if not saved.is_empty():
			prefix = saved
	var dur := ""
	_ab_too_close = false
	if _preview_track:
		var pa := _time_at_route_point([ca.x, ca.y, ca.z])
		var pb := _time_at_route_point([cb.x, cb.y, cb.z])
		dur = " · 预览通过 %.3f s" % (absf(float(pb - pa)) / 1000000.0)
		var s_a := int(_plane_a.get("s_cm", -1))
		var s_b := int(_plane_b.get("s_cm", -1))
		var length_m := float(_preview_track.recording.get("track_length_m", 0.0))
		if s_a >= 0 and s_b >= 0 and length_m > 0.0:
			var span_m := fposmod(float(s_b - s_a) / 100.0, length_m)
			if span_m < 5.0:
				_ab_too_close = true
				dur += " · 过近 %.2f m" % span_m
	var full_text := "%s%s" % [prefix, dur]
	var shown := full_text
	if not dur.is_empty():
		var max_width := 380.0
		var font := RaceUI.body_font()
		var dur_w := font.get_string_size(dur, HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x
		if dur_w >= max_width:
			shown = _fit_text(full_text, 15, max_width)
		elif prefix != "A→B":
			shown = _fit_text(prefix, 15, max_width - dur_w) + dur
		else:
			shown = _fit_text(full_text, 15, max_width)
	_ab_label.text = shown
	_ab_label.tooltip_text = full_text
	if _save_btn:
		_save_btn.disabled = _ab_too_close
		_save_btn.tooltip_text = "A/B 沿赛道相距不足 5 m，请拉开后再保存。" if _ab_too_close else ""

func _set_point_from_playhead(which: String) -> void:
	var plane := _plane_at_us(_clock_us)
	if plane.is_empty():
		_status.text = "播放头在缺录区，无法设为 %s（该时刻没有画面）。" % which.to_upper()
		return
	if which == "a":
		_plane_a = plane
		_timeline.a_us = _clock_us
		_timeline.has_a = true
	else:
		_plane_b = plane
		_timeline.b_us = _clock_us
		_timeline.has_b = true
	_timeline.queue_redraw()
	_refresh_ab()
	_run_query()

func _on_map_clicked(world_xz: Vector2) -> void:
	# Nearest preview frame to the tapped map point becomes the set point time.
	_pause_preview()
	var best := _nearest_preview_us(world_xz)
	if best < 0:
		_status.text = "暂无可预览的圈，可到记录库选一圈预览。"
		return
	_clock_us = best
	_timeline.playhead_us = best
	_timeline.queue_redraw()
	_refresh_preview_marker()
	_set_point_from_playhead(_set_mode)
	_set_mode = "b" if _set_mode == "a" else "a"

func _nearest_preview_us(world_xz: Vector2) -> int:
	var best := -1
	var best_d := INF
	for sample in _preview_samples:
		var d := (sample["xz"] as Vector2).distance_squared_to(world_xz)
		if d < best_d:
			best_d = d
			best = int(sample["t_us"])
	return best

func _on_map_gate_dragged(which: String, world_xz: Vector2) -> void:
	var us := _nearest_preview_us(world_xz)
	if us < 0:
		return
	_timeline.preview_set_point(which, us)

func _on_point_previewed(kind: String, us: int) -> void:
	if _preview_track == null:
		return
	var pose := _preview_track.pose_at(us)
	_scene_preview.show_pose(pose, "%s 点 · %.3f s" % [kind.to_upper(), float(us - _range_min) / 1000000.0])
	if not bool(pose.get("ok", false)):
		return
	var p: Vector3 = pose["pos"]
	if kind == "a":
		_map.a_point = Vector2(p.x, p.z)
	elif kind == "b":
		_map.b_point = Vector2(p.x, p.z)
	else:
		return
	_map.queue_redraw()

func _commit_ab_edit() -> void:
	_rebuild_planes_from_timeline()
	_run_query()

func _pause_preview() -> void:
	if not _playing_preview:
		return
	_playing_preview = false
	if _play_btn:
		_play_btn.set_pressed_no_signal(false)
		_play_btn.text = "▶ 预览播放"

func _refresh_preview_marker() -> void:
	if _preview_track == null:
		return
	var pose := _preview_track.pose_at(_clock_us)
	var point := "A 起点" if _clock_us == _timeline.a_us else ("B 终点" if _clock_us == _timeline.b_us else "场景预览")
	_scene_preview.show_pose(pose, "%s · %.3f s" % [point, float(_clock_us - _range_min) / 1000000.0])
	if bool(pose.get("ok", false)):
		var p: Vector3 = pose["pos"]
		_map.markers = [{"pos": Vector2(p.x, p.z), "color": RaceUI.HOT, "radius": 6.0}]
	else:
		_map.markers = []
	_map.queue_redraw()

func _process(delta: float) -> void:
	_poll_query_tasks()
	if not _playing_preview or _preview_track == null or not is_visible_in_tree():
		return
	_clock_us = int(float(_clock_us) + delta * 1000000.0)
	if _clock_us > _range_max:
		_clock_us = _range_min
	_timeline.playhead_us = _clock_us
	_timeline.queue_redraw()
	_refresh_preview_marker()

func _exit_tree() -> void:
	_retire_pending()
	for entry in _retired_tasks:
		WorkerThreadPool.wait_for_task_completion(int(entry["id"]))
	_pending_tasks.clear()
	_retired_tasks.clear()

# ---- query -------------------------------------------------------------------

func _topn() -> int:
	return int(_topn_picker.get_item_id(_topn_picker.selected)) if _topn_picker else 5

var _pending_tasks: Array = []
var _retired_tasks: Array = []
var _pending_counter := 0

func _current_opts() -> Dictionary:
	var checked_cars: Array = []
	for car_id in _car_checks:
		if (_car_checks[car_id] as CheckButton).button_pressed:
			checked_cars.append(car_id)
	var spec := TrackCatalog.find_track(_selected_track_id())
	return {
		"car_ids": checked_cars,
		"track_id": _selected_track_id(),
		"layout_revision": spec.layout_revision if spec else -1,
		"include_resets": _inc_resets.button_pressed,
		"include_incomplete": _inc_incomplete.button_pressed,
		"include_others": _inc_others.button_pressed,
	}

func _run_query() -> void:
	_retire_pending()
	_day_filter = ""
	if not _built:
		return
	if _no_preview:
		_all_passages = []
		_publish_results()
		_status.text = "暂无可预览的圈：先去单人计时录一圈，或换一条有记录的赛道。"
		return
	if _plane_a.is_empty() or _plane_b.is_empty():
		_all_passages = []
		_publish_results()
		_status.text = "A/B 未设定：请在时间轴或地图上设定两个有画面的计时点。"
		return
	if _ab_too_close:
		_all_passages = []
		_publish_results()
		_status.text = "A/B 沿赛道相距不足 5 m，请拉开或交换 A/B。"
		return
	# Rows from another track, A/B definition, or filter must not be playable
	# during a new query.
	_all_passages = []
	_publish_results()
	_query_counter += 1
	_pending_counter = _query_counter
	_status.text = "正在查询…"
	var opts := _current_opts()
	if (opts["car_ids"] as Array).is_empty():
		_status.text = "请勾选至少一种车型。"
		return
	var groups := SegmentQuery.stream_groups(_store, opts)
	if groups.is_empty():
		_all_passages = []
		_publish_results({"passages": [], "total": 0, "excluded": {}, "scanned_streams": 0})
		return
	var root := _store.root_path()
	var plane_a := _plane_a.duplicate(true)
	var plane_b := _plane_b.duplicate(true)
	var shard_count := mini(8, groups.size())
	var shards: Array[Array] = []
	for i in shard_count:
		shards.append([])
	for i in groups.size():
		# Keep adjacent practice laps in one worker and scan each lap once.
		for rec: Dictionary in groups[i]:
			shards[i % shard_count].append(str(rec["recording_id"]))
	for ids in shards:
		# WorkerThreadPool tasks have no return channel in Godot 4.6; the
		# callable writes its result into a shared holder object.
		var holder := ShardResult.new()
		var h := holder
		var callable := func(shard_ids: Array) -> void:
			h.result = SegmentQuery.query_shard(root, shard_ids, plane_a, plane_b, opts,
				h.cancel_token)
		var task_id := WorkerThreadPool.add_task(callable.bind(ids))
		if task_id == -1:
			# Fall back to a synchronous query on the main thread.
			_retire_pending()
			var result := SegmentQuery.query(_store, plane_a, plane_b, opts)
			_all_passages = result["passages"]
			_publish_results(result)
			return
		_pending_tasks.append({"id": task_id, "holder": holder})
	if _pending_tasks.is_empty():
		_all_passages = []
		_publish_results({"passages": [], "total": 0, "excluded": {}, "scanned_streams": 0})

class ShardResult:
	extends RefCounted
	var result: Dictionary = {}
	var cancel_token := {"cancelled": false}

func _retire_pending() -> void:
	for entry in _pending_tasks:
		(entry["holder"] as ShardResult).cancel_token["cancelled"] = true
		_retired_tasks.append(entry)
	_pending_tasks.clear()

func _poll_query_tasks() -> void:
	var i := 0
	while i < _retired_tasks.size():
		var retired: Dictionary = _retired_tasks[i]
		if WorkerThreadPool.is_task_completed(int(retired["id"])):
			WorkerThreadPool.wait_for_task_completion(int(retired["id"]))
			_retired_tasks.remove_at(i)
		else:
			i += 1
	if _pending_tasks.is_empty():
		return
	for entry in _pending_tasks:
		if not WorkerThreadPool.is_task_completed(int(entry["id"])):
			return
	for entry in _pending_tasks:
		# Retire each task explicitly; skipping this can crash engine shutdown.
		WorkerThreadPool.wait_for_task_completion(int(entry["id"]))
	var merged: Array = []
	var seen := {}
	var excluded := {"reset": 0, "incomplete": 0, "hidden": 0, "filter": 0}
	for entry in _pending_tasks:
		var result: Dictionary = (entry["holder"] as ShardResult).result
		for key in excluded:
			excluded[key] = int(excluded[key]) + int((result.get("excluded", {}) as Dictionary).get(key, 0))
		for p in result.get("passages", []):
			var pid := str(p.get("passage_id", ""))
			if seen.has(pid):
				continue
			seen[pid] = true
			merged.append(p)
	_pending_tasks.clear()
	if _pending_counter != _query_counter:
		return  # stale query superseded by a newer edit
	SegmentQuery.sort_passages(merged)
	_all_passages = merged
	_publish_results({"passages": merged, "total": merged.size(),
		"excluded": excluded, "scanned_streams": 0})

func _publish_results(result: Dictionary = {}) -> void:
	var base_shown: Array = _all_passages
	if _flying_only:
		base_shown = []
		for p in _all_passages:
			if not bool((p as Dictionary).get("is_start_lap", false)):
				base_shown.append(p)
	var shown: Array = base_shown
	if not _day_filter.is_empty():
		shown = []
		for p in base_shown:
			if _passage_day(p) == _day_filter:
				shown.append(p)
	var n := _topn()
	var fastest := SegmentQuery.rank(shown, true, n)
	var slowest := SegmentQuery.rank(shown, false, n)
	# A passage can appear in both columns. Keep only selections still shown.
	var valid := {}
	for p in fastest + slowest:
		valid[str((p as Dictionary).get("passage_id", ""))] = true
	for pid in _selected.keys():
		if not valid.has(str(pid)):
			_selected.erase(pid)
	for child in _fast_box.get_children():
		_fast_box.remove_child(child)
		child.queue_free()
	for child in _slow_box.get_children():
		_slow_box.remove_child(child)
		child.queue_free()
	_passage_checks.clear()
	var best_us := 0
	if not shown.is_empty():
		best_us = int(SegmentQuery.rank(shown, true, 1)[0]["duration_us"])
	_fill_list(_fast_box, fastest, best_us)
	_fill_list(_slow_box, slowest, best_us)
	if not result.is_empty():
		var excluded: Dictionary = result.get("excluded", {})
		if _flying_only:
			_status.text = "共 %d 次通过 · 飞驰圈 %d 次 · 排除复位 %d · 不完整 %d" % [
				int(result.get("total", 0)), base_shown.size(),
				int(excluded.get("reset", 0)), int(excluded.get("incomplete", 0))]
		else:
			_status.text = "共 %d 次通过 · 排除复位 %d · 不完整 %d" % [
				int(result.get("total", 0)), int(excluded.get("reset", 0)),
				int(excluded.get("incomplete", 0))]
		if shown.is_empty() and _flying_only and not _all_passages.is_empty():
			_status.text = "共 %d 次通过，其中飞驰圈 0 次；取消「只看飞驰圈」查看起步圈。" % int(result.get("total", 0))
		if shown.is_empty() and not _day_filter.is_empty():
			_status.text = "日期 %s 没有符合条件的通过；点击趋势行可切换日期。" % _day_filter
		elif _all_passages.is_empty():
			_status.text = "所选记录中有 0 次按当前方向从 A 到 B。拖动 A/B 手柄或点地图设点后重试。"
		if not _day_filter.is_empty():
			_status.text += " · 只看 %s" % _day_filter
	_trend_source = base_shown
	_publish_trend(true)
	_refresh_selection_bar()

func _fill_list(box: VBoxContainer, rows: Array, best_us: int) -> void:
	for p in rows:
		var pid := str(p["passage_id"])
		var line := RaceUI.box_horizontal(6)
		var check := RaceUI.check_button()
		check.custom_minimum_size = Vector2(40, 40)
		check.button_pressed = _selected.has(pid)
		check.accessibility_name = "选择通过 " + pid
		if not _passage_checks.has(pid):
			_passage_checks[pid] = []
		(_passage_checks[pid] as Array).append(check)
		var captured := pid
		check.toggled.connect(func(on: bool) -> void:
			if on:
				_selected[captured] = p
			else:
				_selected.erase(captured)
			for other: CheckButton in _passage_checks.get(captured, []):
				other.set_pressed_no_signal(on)
			_refresh_selection_bar())
		line.add_child(check)
		var laps: Array = p.get("lap_numbers", [])
		var lap_txt := "第%d圈" % (int(laps[0]) + 1) if not laps.is_empty() else "通过"
		if laps.size() > 1:
			lap_txt = "跨圈 第%d→%d圈" % [int(laps[0]) + 1, int(laps.back()) + 1]
		var passage_name := _store.passage_display_name(p)
		var gap_txt := ""
		if best_us > 0 and int(p["duration_us"]) > best_us:
			var diff := float(int(p["duration_us"]) - best_us) / 1000000.0
			gap_txt = "（+%0.3f s）" % diff if diff >= 0.010 else "（接近）"
		var dt := RaceUI.local_datetime_from_unix(int(p.get("recorded_at_ms", 0)) / 1000)
		var lap_time_us := int(p.get("lap_official_us", 0))
		var lap_time_txt := RaceUI.clock_label(float(lap_time_us) / 1000000.0) \
			if lap_time_us > 0 else "—"
		var info := VBoxContainer.new()
		info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		info.add_theme_constant_override("separation", 1)
		line.add_child(info)
		var main_text := ""
		if passage_name.is_empty():
			main_text = "%.3f s%s  ·  %s" % [float(p["duration_us"]) / 1000000.0, gap_txt, lap_txt]
		else:
			main_text = "%.3f s  ·  %s%s" % [float(p["duration_us"]) / 1000000.0, passage_name, gap_txt]
		if bool(p.get("is_start_lap", false)):
			main_text += " · 起步圈"
		var lap_meta := (lap_txt + " · ") if not passage_name.is_empty() else ""
		var sub_text := "整圈 %s · %.0f → %.0f km/h\n%s%s · %02d-%02d" % [
			lap_time_txt, float(p.get("speed_in_kph", 0.0)), float(p.get("speed_out_kph", 0.0)),
			lap_meta, _car_label(str(p.get("car_id", ""))), int(dt["month"]), int(dt["day"])]
		if not bool(p.get("driver_is_local", true)):
			sub_text += " · " + str(p.get("driver_name", ""))
		var main_lbl := RaceUI.label(main_text, 16)
		main_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		main_lbl.clip_text = true
		main_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		main_lbl.tooltip_text = main_text
		info.add_child(main_lbl)
		var sub_lbl := RaceUI.label(sub_text, 13, RaceUI.SUBTLE)
		sub_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		sub_lbl.clip_text = true
		sub_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		sub_lbl.tooltip_text = sub_text
		info.add_child(sub_lbl)
		var play := RaceUI.tab("回放")
		line.add_child(play)
		var passage: Dictionary = p
		play.pressed.connect(func() -> void: play_passages.emit([passage], -2000000.0))
		box.add_child(line)

func _selected_values() -> Array:
	var out: Array = []
	for pid in _selected:
		# Prefer the freshest copy from the latest query when available.
		var found: Dictionary = _selected[pid]
		for p in _all_passages:
			if str(p["passage_id"]) == str(pid):
				found = p
				break
		out.append(found)
	return out

func _refresh_selection_bar() -> void:
	_sel_label.text = "已选 %d 条" % _selected.size()
	var none := _selected.is_empty()
	_selection_bar.visible = not none
	if _clear_btn:
		_clear_btn.disabled = none
	if _together_btn:
		_together_btn.disabled = none
	if _curve_btn:
		_curve_btn.disabled = none

func _publish_trend(use_trend_source := false) -> void:
	for child in _trend_box.get_children():
		_trend_box.remove_child(child)
		child.queue_free()
	var rows: Array = _trend_source if use_trend_source else _all_passages
	if _saved_segment_id.is_empty() or rows.is_empty():
		_trend_box.add_child(RaceUI.label(
			"保存赛段后，这里按天显示最快 / 中位数 / 次数。" if _saved_segment_id.is_empty()
			else "该赛段当前没有符合条件的通过。", 15, RaceUI.MUTED))
		return
	var by_day := {}
	for p in rows:
		var key := _passage_day(p)
		if not by_day.has(key):
			by_day[key] = []
		by_day[key].append(float(p["duration_us"]) / 1000000.0)
	var days := by_day.keys()
	days.sort()
	for day in days:
		var values: Array = by_day[day]
		values.sort()
		var median: float = values[values.size() / 2] if values.size() % 2 == 1 \
			else (values[values.size() / 2 - 1] + values[values.size() / 2]) * 0.5
		var day_text := "%s · 最快 %.3f s · 中位数 %.3f s · %d 次" % [
			day, values[0], median, values.size()]
		var day_btn := RaceUI.button(day_text, _day_filter == str(day), 40)
		day_btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		day_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var captured_day := str(day)
		day_btn.pressed.connect(func() -> void:
			_day_filter = "" if _day_filter == captured_day else captured_day
			_publish_results()
			if _day_filter.is_empty():
				_status.text = "已显示全部日期。"
			else:
				var count := 0
				for p in _all_passages:
					if _flying_only and bool((p as Dictionary).get("is_start_lap", false)):
						continue
					if _passage_day(p) == _day_filter:
						count += 1
				_status.text = "日期 %s · %d 次通过；再点一次趋势行可清除日期。" % [
					_day_filter, count])
		_trend_box.add_child(day_btn)

func _passage_day(p: Dictionary) -> String:
	var dt := RaceUI.local_datetime_from_unix(int(p.get("recorded_at_ms", 0)) / 1000)
	return "%04d-%02d-%02d" % [int(dt["year"]), int(dt["month"]), int(dt["day"])]

# ---- saved segments -----------------------------------------------------------

func _toggle_name_row() -> void:
	var row := get_node("NameRow") as Control
	row.visible = not row.visible
	if row.visible:
		_name_edit.grab_focus()

func _serialize_plane(plane: Dictionary) -> Dictionary:
	var c: Vector3 = plane["center"]
	var n: Vector3 = plane["normal"]
	return {"center": [c.x, c.y, c.z], "normal": [n.x, n.y, n.z],
		"half_width": float(plane["half_width"]), "y_min": float(plane["y_min"]),
		"y_max": float(plane["y_max"]), "s_cm": int(plane.get("s_cm", -1))}

func _deserialize_plane(data: Dictionary) -> Dictionary:
	var c: Array = data.get("center", [0, 0, 0])
	var n: Array = data.get("normal", [0, 0, 1])
	return SegmentQuery.make_plane(
		Vector3(float(c[0]), float(c[1]), float(c[2])),
		Vector3(float(n[0]), float(n[1]), float(n[2])),
		float(data.get("half_width", 13.5)), float(data.get("y_min", -1.0)),
		float(data.get("y_max", 4.0)), int(data.get("s_cm", -1)))

func _save_segment() -> void:
	var name := _name_edit.text.strip_edges()
	if name.is_empty():
		name = "未命名赛段"
	if _plane_a.is_empty() or _plane_b.is_empty():
		_status.text = "先设定 A/B 再保存。"
		return
	if _ab_too_close:
		_status.text = "A/B 距离过近（不足 5 m），请拉开后再保存。"
		return
	var seg_id := _saved_segment_id
	if seg_id.is_empty():
		seg_id = ReplayStore.new_id("seg")
	var revision := _saved_revision + 1
	var spec := TrackCatalog.find_track(_selected_track_id())
	var saved := _store.upsert_segment({
		"segment_id": seg_id,
		"revision": revision,
		"name": name,
		"track_id": _selected_track_id(),
		"layout_revision": spec.layout_revision if spec else 1,
		"definition": {"a": _serialize_plane(_plane_a), "b": _serialize_plane(_plane_b)},
	})
	if not saved:
		_status.text = "赛段保存失败，可以稍后重试。"
		return
	_saved_segment_id = seg_id
	_saved_revision = revision
	(get_node("NameRow") as Control).hide()
	_refresh_saved_picker()
	_status.text = "已保存赛段「%s」。" % name
	_publish_trend()

func _on_saved_opened(index: int) -> void:
	if index <= 0 or index >= _saved_ids.size():
		return
	for seg: Dictionary in _store.segments():
		if str(seg["segment_id"]) != _saved_ids[index]:
			continue
		var track_id := str(seg.get("track_id", ""))
		var track := TrackCatalog.find_track(track_id)
		if track == null or track.layout_revision != int(seg.get("layout_revision", 1)):
			_status.text = "赛段所属赛道或布局不可用。"
			_refresh_saved_picker()
			return
		_track_picker.select(TrackCatalog.TRACKS.find(track))
		_on_track_changed(seg)
		return

# ---- curve comparison ---------------------------------------------------------

func _passage_samples(passage: Dictionary) -> Array:
	# [{prog_m, t_rel_s, speed_kph, thr, brk, steer}] with unwrapped progress.
	var out: Array = []
	var t_a := int(passage["t_a_us"])
	var t_b := int(passage["t_b_us"])
	var prev_prog := -1.0
	var unwrap := 0.0
	for rid in passage.get("recording_ids", []):
		var track := PlaybackTrack.new(_store, str(rid))
		var rec := track.recording
		var length := float(rec.get("track_length_m", 0.0))
		for f in track.all_frames():
			var t := ReplayChunkCodec.tick_to_us(int(f["tick"]))
			if t < t_a or t > t_b:
				continue
			var pc := int(f.get("prog_cm", ReplayChunkCodec.PROGRESS_UNKNOWN))
			if pc == ReplayChunkCodec.PROGRESS_UNKNOWN:
				continue
			var prog := float(pc) * 0.01
			if length > 0.0 and prev_prog >= 0.0:
				var d := prog - fposmod(prev_prog, length)
				if d < -length * 0.5:
					unwrap += length
				elif d > length * 0.5:
					unwrap -= length
			var prog_u := fposmod(prog, length) + unwrap if length > 0.0 else prog
			prev_prog = prog_u
			out.append({"prog_m": prog_u, "t_rel_s": float(t - t_a) / 1000000.0,
				"speed_kph": (f["vel"] as Vector3).length() * 3.6,
				"thr": float(f.get("thr", 0.0)), "brk": float(f.get("brk", 0.0)),
				"steer": float(f.get("steer", 0.0))})
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return float(a["prog_m"]) < float(b["prog_m"]))
	return out

func _time_at_prog(samples: Array, prog_m: float) -> float:
	if samples.is_empty():
		return -1.0
	for i in range(1, samples.size()):
		var a: Dictionary = samples[i - 1]
		var b: Dictionary = samples[i]
		if float(b["prog_m"]) >= prog_m:
			var span := float(b["prog_m"]) - float(a["prog_m"])
			var f := clampf((prog_m - float(a["prog_m"])) / span, 0.0, 1.0) if span > 0.0001 else 0.0
			return lerpf(float(a["t_rel_s"]), float(b["t_rel_s"]), f)
	return float(samples.back()["t_rel_s"])

func _open_curve_compare() -> void:
	var chosen := _selected_values()
	if chosen.is_empty():
		_status.text = "先勾选至少一条通过再曲线对比。"
		return
	chosen.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return int(a["duration_us"]) < int(b["duration_us"]))
	var plotted := chosen.slice(0, ReplayPlayer.COLORS.size())
	close_curve_compare()
	var dim := ColorRect.new()
	dim.color = Color(0.05, 0.04, 0.08, 0.82)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	var overlay: Control = overlay_parent if overlay_parent else get_parent() as Control
	if overlay == null:
		overlay = self
	overlay.add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dim.add_child(center)
	var panel := RaceUI.surface(RaceUI.SURFACE, 22)
	panel.custom_minimum_size = Vector2(760, 0)
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	center.add_child(panel)
	var box := RaceUI.box_vertical(8)
	panel.add_child(box)
	var title := "曲线对比 · 同一赛道位置的时间差"
	if plotted.size() < chosen.size():
		title += " · 最快 %d 条" % plotted.size()
	box.add_child(RaceUI.label(title, 22))
	var all_samples: Array = []
	for p in plotted:
		all_samples.append(_passage_samples(p))
	# Time gap vs reference (fastest = series 0).
	var gap_plot := CurvePlot.new()
	gap_plot.y_label = "落后参考车 (s)"
	var base_labels: Array = []
	for p in plotted:
		var saved_name := _store.passage_display_name(p)
		if saved_name.is_empty():
			var lap_numbers: Array = p.get("lap_numbers", [])
			saved_name = "通过" if lap_numbers.is_empty() else "第%d圈" % (int(lap_numbers[0]) + 1)
		base_labels.append(saved_name)
	var label_counts := {}
	for base in base_labels:
		label_counts[base] = int(label_counts.get(base, 0)) + 1
	var gap_series: Array = []
	for i in plotted.size():
		var pts := PackedVector2Array()
		if i == 0:
			for s in all_samples[0]:
				pts.append(Vector2(float(s["prog_m"]), 0.0))
		else:
			for s in all_samples[0]:
				var other := _time_at_prog(all_samples[i], float(s["prog_m"]))
				if other >= 0.0:
					pts.append(Vector2(float(s["prog_m"]), other - float(s["t_rel_s"])))
		var label := str(base_labels[i])
		if int(label_counts.get(label, 0)) > 1:
			var laps: Array = plotted[i].get("lap_numbers", [])
			if not laps.is_empty():
				label += " · 第%d圈" % (int(laps[0]) + 1)
		gap_series.append({"points": pts, "color": ReplayPlayer.COLORS[i], "label": label})
	gap_plot.series = gap_series
	box.add_child(gap_plot)
	var picked_label := RaceUI.label("点曲线选择弯心位置，然后在回放中定位。", 16, RaceUI.SUBTLE)
	picked_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(picked_label)
	var picked_elapsed := {"seconds": 0.0}
	gap_plot.picked.connect(func(frac: float) -> void:
		if all_samples[0].is_empty():
			return
		var picked_prog := lerpf(float(all_samples[0][0]["prog_m"]),
			float(all_samples[0].back()["prog_m"]), frac)
		var ref_t := _time_at_prog(all_samples[0], picked_prog)
		picked_elapsed["seconds"] = maxf(ref_t, 0.0)
		var others_txt := ""
		for i in range(1, plotted.size()):
			var other := _time_at_prog(all_samples[i], picked_prog)
			if other >= 0.0:
				others_txt += " · 对比车 %.3f s" % (other - ref_t)
		picked_label.text = "位置 %.0f m · 参考车 %.3f s%s" % [picked_prog, ref_t, others_txt])
	var btns := RaceUI.box_horizontal(7)
	box.add_child(btns)
	var locate := RaceUI.button("在回放中定位", true, 44)
	locate.pressed.connect(func() -> void:
		var init_us := float(picked_elapsed["seconds"]) * 1000000.0
		close_curve_compare()
		play_passages.emit(chosen, init_us))
	btns.add_child(locate)
	var close_btn := RaceUI.button("关闭", false, 44)
	close_btn.pressed.connect(close_curve_compare)
	btns.add_child(close_btn)
	_curve_modal = dim

func close_curve_compare() -> bool:
	if not _curve_modal:
		return false
	_curve_modal.hide()
	_curve_modal.queue_free()
	_curve_modal = null
	return true

func planned_track_spec() -> TrackSpec:
	return TrackCatalog.find_track(_selected_track_id())

## Opens a lap as the preview (from the library's "在地图上看这圈").
func preview_lap(lap_id: String) -> void:
	var lap := _store.lap(lap_id)
	if lap.is_empty():
		return
	var rec := _store.recording(str(lap.get("recording_id", "")))
	var track := TrackCatalog.find_track(str(rec.get("track_id", "")))
	if track == null or track.layout_revision != int(rec.get("layout_revision", 1)):
		_status.text = "这圈的赛道或布局不可用于赛段分析。"
		return
	_track_picker.select(TrackCatalog.TRACKS.find(track))
	_on_track_changed({}, lap_id)
