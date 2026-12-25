class_name GameMenu
extends Control

signal action(name: String, value: Variant)

const ChallengeScore := preload("res://game/challenge/challenge_score.gd")
const ChallengeResult := preload("res://ui/challenge_result.gd")

var options: Dictionary
var _first_button: Button
var toast: Label
var _paint_name: Label
var _paint_buttons: Dictionary = {}
var _shadow_pickers: Array[Dictionary] = []
var _toast_panel: Control
var _shown_page := ""
var _page_generation := 0
var _room_roster_scroll: ScrollContainer
var _practice_track_id := ""

func show_page(page: String, data: Dictionary) -> void:
	options = data
	_first_button = null
	_paint_name = null
	_paint_buttons.clear()
	_shadow_pickers.clear()
	_toast_panel = null
	toast = null
	var keep_room_scroll := -1
	if page == "room" and page == _shown_page and is_instance_valid(_room_roster_scroll):
		keep_room_scroll = _room_roster_scroll.scroll_vertical
	_room_roster_scroll = null
	_page_generation += 1
	var generation := _page_generation
	for child in get_children():
		remove_child(child)
		child.queue_free()
	match page:
		"garage":
			_garage()
		"practice_tracks":
			_practice_tracks()
		"challenge_tracks":
			_challenge_tracks()
		"challenge_recent":
			_challenge_recent()
		"room":
			_room(false)
		"find":
			_room(true)
		"settings":
			_settings()
		"key_settings":
			_key_settings()
		"keyboard_steering":
			_keyboard_steering()
		_:
			_home()
	_build_toast(str(data.get("notice", "")))
	var help_button := RaceUI.tab(DriftTutorial.HELP, 44)
	add_child(help_button)
	RaceUI.anchors(help_button, Rect2(1.0, 0.0, 0.0, 0.0), Vector4(-184.0, 14.0, -28.0, 58.0))
	help_button.pressed.connect(func() -> void: action.emit("drift_help", null))
	_shown_page = page
	if keep_room_scroll > 0 and is_instance_valid(_room_roster_scroll):
		_restore_scroll.call_deferred(_room_roster_scroll, keep_room_scroll, generation)
	# Tab and Enter work without stealing the mouse's initial hover state.

func _restore_scroll(scroll: ScrollContainer, value: int, generation: int) -> void:
	await get_tree().process_frame
	if generation != _page_generation or not is_instance_valid(scroll) \
			or scroll != _room_roster_scroll:
		return
	scroll.scroll_vertical = value

func _stack(rect: Rect2, offsets: Vector4, spacing := 9) -> VBoxContainer:
	var container := RaceUI.box_vertical(spacing)
	add_child(container)
	RaceUI.anchors(container, rect, offsets)
	return container

func _small_button(parent: Container, title: String, event: String, value: Variant = null, primary := false, height := 47) -> Button:
	var item := RaceUI.button(title, primary, height)
	item.pressed.connect(func() -> void: action.emit(event, value))
	parent.add_child(item)
	if _first_button == null:
		_first_button = item
	return item

func _home() -> void:
	RaceUI.shade(self)
	var hero := _stack(Rect2(0.065, 0.105, 0.35, 0.80), Vector4.ZERO, 8)
	var mark := RaceUI.box_horizontal(11)
	hero.add_child(mark)
	var stamp := RaceUI.label("///", 27, RaceUI.HOT, true)
	mark.add_child(stamp)
	mark.add_child(RaceUI.label("暮光公路", 19, RaceUI.AMBER))
	var heading := RaceUI.label("DUSK RIDGE", 104, RaceUI.TEXT, true)
	heading.add_theme_constant_override("outline_size", 0)
	hero.add_child(heading)
	hero.add_child(RaceUI.label("局域网街机赛车", 21, RaceUI.SUBTLE))
	RaceUI.space(hero, 16)
	var actions := RaceUI.box_vertical(9)
	actions.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	actions.custom_minimum_size.x = 303
	hero.add_child(actions)
	_small_button(actions, "快速匹配   →", "match", null, true, 55)
	var modes := RaceUI.box_horizontal(9)
	actions.add_child(modes)
	_small_button(modes, "单人计时", "practice").size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_small_button(modes, "技巧挑战赛", "challenge_tracks").size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_small_button(modes, "开房", "host").size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_small_button(actions, "驾驶分析", "analysis")
	var utility := RaceUI.box_horizontal(9)
	actions.add_child(utility)
	_small_button(utility, "车库", "garage").size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_small_button(utility, "设置", "settings").size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var footer := _stack(Rect2(0.065, 0.906, 0.87, 0), Vector4.ZERO, 8)
	RaceUI.line(footer, Color("#4c3b4a"))
	var foot := RaceUI.box_horizontal()
	footer.add_child(foot)
	foot.add_child(RaceUI.label("当前座驾", 14, RaceUI.SUBTLE))
	var car: CarSpec = options["car"]
	foot.add_child(RaceUI.label(car.display_name if car.display_name_local.is_empty() else car.display_name_local,
		21, RaceUI.AMBER, car.display_name_local.is_empty()))
	RaceUI.space(foot, 0, true, true)
	foot.add_child(RaceUI.label("2–6 人   /   同一局域网", 14, RaceUI.SUBTLE))

func _challenge_tracks() -> void:
	RaceUI.shade(self, 2)
	var content := RaceUI.card(self, Rect2(0.065, 0.086, 0.87, 0.83), Vector4.ZERO, 0.96, 24)
	var header := RaceUI.box_horizontal(20)
	content.add_child(header)
	_small_button(header, "←   返回", "back", null, false, 44)
	header.add_child(RaceUI.label("技巧挑战赛", 30))
	content.add_child(RaceUI.label("仰望 U9X · 单人一圈 · 起步氮气 1.50 格", 16, RaceUI.SUBTLE))
	content.add_child(RaceUI.label("时间最多 700 分   铜牌 +10   银牌 +20   金牌 +45   技巧环 +30   碰撞 −40",
		15, RaceUI.MUTED))
	var rules := RaceUI.disclosure(content, "计分与评级")
	for detail: String in [
		"用时与已完成进度的基准比较。用时不超过基准的 90% 时拿满这段的时间分，到 155% 时为 0 分，中间按比例计分。",
		"总分按完成度封顶（半程最多 500 分），再扣有效碰撞。复位每次加 1 秒。提前结束、超时或撞毁也会结算。",
		"首次正向通过的奖牌和技巧环才计分。连续擦同一侧护栏只扣一次。评级从 C 400 分、B 600 分、A 750 分、S 900 分起算。",
	]:
		var explanation := RaceUI.label(detail, 15, RaceUI.SUBTLE)
		explanation.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		rules.add_child(explanation)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.follow_focus = true
	content.add_child(scroll)
	var grid := GridContainer.new()
	grid.columns = 2
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 16)
	grid.add_theme_constant_override("v_separation", 16)
	scroll.add_child(grid)
	for course in TrackCatalog.TRACKS:
		if course.has_challenge():
			grid.add_child(_challenge_course(course, options["profile"]))
	if grid.get_child_count() == 0:
		grid.add_child(RaceUI.label("暂无可参加的挑战", 18, RaceUI.SUBTLE))

func _challenge_course(course: TrackSpec, driver: DriverProfile) -> PanelContainer:
	var panel := RaceUI.surface(RaceUI.SURFACE, 12)
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var content := RaceUI.box_horizontal(13)
	panel.add_child(content)
	var cover := TextureRect.new()
	cover.texture = course.preview
	cover.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	cover.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	cover.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cover.custom_minimum_size = Vector2(208, 117)
	cover.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	content.add_child(cover)
	var info := RaceUI.box_vertical(4)
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	content.add_child(info)
	var track := course.course.instantiate() as RaceTrack
	var heading := RaceUI.box_horizontal(8)
	info.add_child(heading)
	heading.add_child(RaceUI.label(course.display_name, 22))
	RaceUI.space(heading, 1, true, true)
	heading.add_child(RaceUI.label("%.2f km" % (track.length * 0.001), 19, RaceUI.AMBER, true))
	track.free()
	var base_ms := ChallengeScore.reference_ms(course)
	info.add_child(RaceUI.label("基准 %s   限时 %s" % [
		RaceUI.clock_label(base_ms / 1000.0), RaceUI.clock_label(ChallengeScore.limit_seconds(base_ms))],
		15, RaceUI.SUBTLE))
	var history := driver.challenge_history(course)
	var best: Dictionary = history.get("best", {})
	var best_text := "个人最佳完赛  —"
	if not best.is_empty():
		best_text = "个人最佳完赛  %d 分 · %s" % [best["score"], best["grade"]]
	info.add_child(RaceUI.label(best_text, 15, RaceUI.AMBER))
	var actions := RaceUI.box_horizontal(8)
	info.add_child(actions)
	var start := _small_button(actions, "开始挑战", "challenge_start", course.id, true, 38)
	start.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if history.has("recent"):
		_small_button(actions, "最近一次", "challenge_recent", course.id, false, 38)
	return panel

func _challenge_recent() -> void:
	RaceUI.shade(self, 2)
	var course := TrackCatalog.find_track(str(options["challenge_recent_id"]))
	if not course:
		return
	var driver: DriverProfile = options["profile"]
	var recent: Dictionary = driver.challenge_history(course).get("recent", {})
	var content := RaceUI.card(self, Rect2(0.24, 0.09, 0.52, 0.0), Vector4.ZERO, 0.96, 24)
	content.add_child(RaceUI.label("%s · 最近一次" % course.display_name, 27))
	ChallengeResult.fill(content, recent)
	var actions := RaceUI.box_horizontal(8)
	content.add_child(actions)
	_small_button(actions, "返回挑战列表", "challenge_tracks")
	_small_button(actions, "开始挑战", "challenge_start", course.id, true)

func _practice_tracks() -> void:
	RaceUI.shade(self, 2)
	var content := RaceUI.card(self, Rect2(0.065, 0.086, 0.87, 0.83), Vector4.ZERO, 0.96, 24)
	var header := RaceUI.box_horizontal(20)
	content.add_child(header)
	_small_button(header, "←   返回", "back", null, false, 44)
	header.add_child(RaceUI.label("选择计时赛道", 30))
	RaceUI.space(header, 0, true, true)
	var record_toggle := RaceUI.check_button()
	record_toggle.text = "记录本次驾驶"
	record_toggle.button_pressed = bool(options.get("record_practice", false))
	record_toggle.custom_minimum_size.y = 40
	record_toggle.add_theme_font_override("font", RaceUI.body_font())
	record_toggle.add_theme_font_size_override("font_size", 16)
	record_toggle.toggled.connect(func(on: bool) -> void: action.emit("practice_record_toggle", on))
	header.add_child(record_toggle)
	var driver: DriverProfile = options["profile"]
	_practice_track_id = str(options.get("practice_track_id", driver.practice_track_id))
	var columns := RaceUI.box_horizontal(12)
	columns.size_flags_vertical = Control.SIZE_EXPAND_FILL
	content.add_child(columns)
	var sidebar := RaceUI.surface(Color("#17161e"), 10)
	sidebar.custom_minimum_size.x = 205
	sidebar.size_flags_vertical = Control.SIZE_EXPAND_FILL
	columns.add_child(sidebar)
	var list_box := RaceUI.box_vertical(5)
	sidebar.add_child(list_box)
	list_box.add_child(RaceUI.label("赛道 · %d 条" % TrackCatalog.TRACKS.size(), 13, RaceUI.MUTED))
	var list_scroll := ScrollContainer.new()
	list_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	list_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	list_box.add_child(list_scroll)
	var list := RaceUI.box_vertical(4)
	list_scroll.add_child(list)
	for course in TrackCatalog.TRACKS:
		var track_button := RaceUI.button(course.display_name, false, 42)
		track_button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		track_button.add_theme_font_size_override("font_size", 15)
		track_button.add_theme_color_override("font_color", RaceUI.AMBER if course.id == _practice_track_id else RaceUI.TEXT)
		track_button.add_theme_stylebox_override("normal", RaceUI.flat(Color("#302923") if course.id == _practice_track_id else Color.TRANSPARENT, Color("#665043") if course.id == _practice_track_id else Color.TRANSPARENT, 7))
		track_button.pressed.connect(func() -> void: action.emit("practice_select_track", course.id))
		list.add_child(track_button)
	var detail_panel := RaceUI.box_vertical(8)
	detail_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	detail_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	columns.add_child(detail_panel)
	var detail_scroll := ScrollContainer.new()
	detail_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	detail_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	detail_panel.add_child(detail_scroll)
	var detail := _practice_detail(driver)
	detail.custom_minimum_size.x = 500
	detail_scroll.add_child(detail)
	_add_practice_actions(detail_panel, TrackCatalog.find_track(_practice_track_id), driver)

func _practice_detail(driver: DriverProfile) -> VBoxContainer:
	var course := TrackCatalog.find_track(_practice_track_id)
	var detail := RaceUI.box_vertical(12)
	var visual := Control.new()
	visual.custom_minimum_size.y = 205
	visual.clip_contents = true
	visual.mouse_filter = Control.MOUSE_FILTER_IGNORE
	detail.add_child(visual)
	var cover := TextureRect.new()
	cover.texture = course.preview
	cover.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	cover.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	cover.mouse_filter = Control.MOUSE_FILTER_IGNORE
	visual.add_child(cover)
	cover.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var route := RaceMap.new()
	route.custom_minimum_size = Vector2(132, 88)
	route.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var track_scene := course.course.instantiate() as RaceTrack
	var distance := track_scene.length * 0.001
	route.set_route(track_scene)
	track_scene.free()
	var overlay := RaceUI.card(visual, Rect2(1, 0, 0, 0), Vector4(-164, 10, -10, 0), 0.9, 4)
	overlay.add_child(route)
	var heading := RaceUI.box_horizontal(10)
	detail.add_child(heading)
	heading.add_child(RaceUI.label(course.display_name, 27))
	RaceUI.space(heading, 1, true, true)
	heading.add_child(RaceUI.label("%.2f km" % distance, 22, RaceUI.AMBER, true))
	var description := RaceUI.label(course.description, 15, RaceUI.SUBTLE)
	description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	detail.add_child(description)
	var car_row := RaceUI.box_horizontal(10)
	detail.add_child(car_row)
	car_row.add_child(RaceUI.label("当前车辆", 14, RaceUI.SUBTLE))
	var car_picker := _option_picker(true, 280)
	car_picker.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for car in CarCatalog.CARS:
		car_picker.add_item(_car_label(car.id))
		car_picker.set_item_metadata(car_picker.item_count - 1, car.id)
	var car_index := 0
	for i in range(car_picker.item_count):
		if str(car_picker.get_item_metadata(i)) == driver.car_id:
			car_index = i
	car_picker.select(car_index)
	car_picker.item_selected.connect(func(index: int) -> void: action.emit("practice_car", str(car_picker.get_item_metadata(index))))
	car_row.add_child(car_picker)
	var record := driver.best_lap(course.record_id(), driver.car_id)
	var best := RaceUI.box_vertical(2)
	RaceUI.line(best, Color("#393642"))
	best.add_child(RaceUI.label("本车最快圈  " + (RaceUI.clock_label(record) if record > 0.0 else "—"), 20))
	best.add_child(RaceUI.label("当前车辆 · " + _car_label(driver.car_id) if record > 0.0 else "尚未完成过这一赛道", 12, RaceUI.MUTED))
	detail.add_child(best)
	var shadow_laps := _shadow_candidates(options.get("replay_store"), course, driver.car_id, str(options.get("shadow_lap_id", "")))
	var shadow_box := RaceUI.box_vertical(5)
	shadow_box.add_child(RaceUI.label("影子对手", 15))
	var shadow_picker := _option_picker(true, 210)
	shadow_picker.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	shadow_picker.accessibility_name = "影子对手"
	var shadow_ids: Array = [""]
	shadow_picker.add_item("影子：关闭")
	for lap in shadow_laps:
		shadow_ids.append(str(lap["lap_id"]))
		shadow_picker.add_item("第%d圈 · %s" % [int(lap.get("lap_number", 0)) + 1, RaceUI.clock_label(float(lap.get("official_us", 0)) / 1000000.0)])
	var wanted := str(options.get("shadow_lap_id", ""))
	shadow_picker.select(shadow_ids.find(wanted) if shadow_ids.has(wanted) else 0)
	shadow_picker.disabled = shadow_laps.is_empty()
	shadow_picker.item_selected.connect(func(index: int) -> void: action.emit("practice_shadow", shadow_ids[index]))
	shadow_box.add_child(shadow_picker)
	var reason := "选择已保存的完整回放，和过去的自己同场。" if not shadow_laps.is_empty() else ("已有最快圈，但未保存完整回放。开启记录本次驾驶并完成一圈后可用。" if record > 0.0 else "开启记录本次驾驶并完成一圈后，即可选择影子。")
	var reason_label := RaceUI.label(reason, 12, RaceUI.MUTED)
	reason_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	shadow_box.add_child(reason_label)
	detail.add_child(shadow_box)
	return detail

func _add_practice_actions(parent: Container, course: TrackSpec, driver: DriverProfile) -> void:
	RaceUI.line(parent, Color("#393642"))
	var actions := RaceUI.box_horizontal(8)
	parent.add_child(actions)
	_small_button(actions, "进入计时赛", "practice_start", course.id, true).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if course.free_flight:
		var can_fly := CarCatalog.get_car(driver.car_id).aero
		var flight := _small_button(actions, "自由飞行练习" if can_fly else "请先选飞翼版", "free_flight", course.id)
		flight.disabled = not can_fly
		flight.size_flags_horizontal = Control.SIZE_EXPAND_FILL

func refresh_shadow(wanted: String) -> void:
	for row: Dictionary in _shadow_pickers:
		var picker: OptionButton = row["picker"]
		if not is_instance_valid(picker):
			continue
		var ids: Array = row["ids"]
		var index := ids.find(wanted)
		var target := index if index >= 0 else 0
		if picker.selected != target:
			picker.select(target)

func _car_label(car_id: String) -> String:
	if not CarCatalog.has_car(car_id):
		return car_id
	var car := CarCatalog.get_car(car_id)
	return car.display_name_local if not car.display_name_local.is_empty() else car.display_name

func _shadow_candidates(store: ReplayStore, course: TrackSpec, car_id: String,
		wanted_id := "") -> Array:
	var out: Array = []
	if store == null:
		return out
	for lap in store.laps():
		var rec := store.recording(str(lap.get("recording_id", "")))
		if rec.is_empty():
			continue
		if str(rec.get("track_id", "")) != course.id \
				or int(rec.get("layout_revision", 1)) != course.layout_revision:
			continue
		if not CarCatalog.has_car(str(rec.get("car_id", ""))):
			continue
		if str(lap.get("status", "")) != "complete" or bool(lap.get("trace_deleted", false)):
			continue
		if not bool(ReplayPackage.shadow_eligibility(store, str(lap["lap_id"])).get("ok", false)):
			continue
		var row: Dictionary = lap.duplicate()
		row["car_id"] = str(rec.get("car_id", ""))
		out.append(row)
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var a_same := str(a.get("car_id", "")) == car_id
		var b_same := str(b.get("car_id", "")) == car_id
		if a_same != b_same:
			return a_same
		var a_fav := bool(a.get("favorite", false))
		var b_fav := bool(b.get("favorite", false))
		if a_fav != b_fav:
			return a_fav
		return int(a.get("official_us", 0)) < int(b.get("official_us", 0)))
	if out.size() > 12:
		var keep: Array = out.slice(0, 12)
		if not wanted_id.is_empty():
			var kept := false
			for row in keep:
				if str((row as Dictionary).get("lap_id", "")) == wanted_id:
					kept = true
					break
			if not kept:
				for row in out:
					if str((row as Dictionary).get("lap_id", "")) == wanted_id:
						keep[11] = row
						break
		out = keep
	return out

func _garage() -> void:
	RaceUI.shade(self, 1)
	var nav := _stack(Rect2(0.055, 0.075, 0.24, 0.14), Vector4.ZERO)
	_small_button(nav, "←   返回", "back", null, false, 44).size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	var pane := RaceUI.card(self, Rect2(0.655, 0.092, 0.305, 0.81), Vector4.ZERO, 0.89, 15)
	pane.add_theme_constant_override("separation", 6)
	var car: CarSpec = options["preview_car"]
	pane.add_child(RaceUI.label("车库", 24, RaceUI.AMBER))
	var title := RaceUI.label(car.display_name.to_upper(), 46, RaceUI.TEXT, true)
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_garage_name_slot(pane, title, 2)
	_garage_name_slot(pane, RaceUI.label(car.display_name_local, 17, RaceUI.SUBTLE), 1)
	RaceUI.line(pane)
	_gauge_number(pane, "常规极速" if car.aero else "无氮气极速", str(RacerSim.top_speed_kph(car)), "km/h")
	_gauge_number(pane, "零到百公里", "%.2f" % RacerSim.bench_acceleration(car), "秒")
	RaceUI.line(pane)
	_rating(pane, "过弯", car.handling_rating)
	_rating(pane, "漂移", car.drift_rating)
	_paint_picker(pane, car)
	var row := RaceUI.box_horizontal(6)
	pane.add_child(row)
	_small_button(row, "‹", "cycle_car", -1, false, 43).disabled = CarCatalog.CARS.size() < 2
	var number := RaceUI.label("%d / %d" % [CarCatalog.CARS.find(car) + 1, CarCatalog.CARS.size()], 20, RaceUI.SUBTLE, true)
	number.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	number.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(number)
	_small_button(row, "›", "cycle_car", 1, false, 43).disabled = CarCatalog.CARS.size() < 2
	var controls := RaceUI.box_horizontal(8)
	pane.add_child(controls)
	_small_button(controls, "灯光", "garage_lights").size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_small_button(controls, "刹车灯", "garage_brakes").size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if car.aero:
		var wings := RaceUI.button("展开机翼", false, 47)
		wings.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		RaceUI.style_toggle(wings)
		wings.toggled.connect(func(open: bool) -> void:
			wings.text = "收起机翼" if open else "展开机翼"
			action.emit("garage_wings", open))
		controls.add_child(wings)
	_small_button(pane, "驾驶这辆车", "confirm_car", car.id, true, 49)
	var footer := _stack(Rect2(0.055, 0.9, 0.52, 0), Vector4.ZERO)
	var orbit_hint := "单指拖动旋转" if OS.has_feature("android") else "拖动鼠标旋转  ·  滚轮缩放"
	if car.aero:
		footer.add_child(RaceUI.label("高速压缩空气   ·   180 km/h 展翼起飞   ·   云海群岛开放飞行近道", 16, RaceUI.ICE))
	elif car.uses_overdrive():
		var jet_speed := roundi((car.overdrive_speed + car.nitro_extra_speed) * 3.6)
		footer.add_child(RaceUI.label("漂移蓄满或拾取 3 瓶超频至 %d km/h  ·  再漂移蓄超涡旋航天喷射式氮气 %d km/h" % [
			roundi(car.overdrive_speed * 3.6), jet_speed], 16, RaceUI.AMBER))
	footer.add_child(RaceUI.label(orbit_hint, 16, RaceUI.SUBTLE))

func _garage_name_slot(pane: VBoxContainer, caption: Label, lines: int) -> void:
	# Only the slot contributes to the panel size, even if the caption wraps or is empty.
	var slot := Control.new()
	var font := caption.get_theme_font("font")
	var line_height := ceilf(font.get_height(caption.get_theme_font_size("font_size")))
	slot.custom_minimum_size.y = lines * line_height + (lines - 1) * caption.get_theme_constant("line_spacing")
	slot.clip_contents = true
	slot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pane.add_child(slot)
	caption.max_lines_visible = lines
	caption.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	caption.clip_text = true
	slot.add_child(caption)
	caption.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

func _paint_picker(pane: VBoxContainer, car: CarSpec) -> void:
	var heading := RaceUI.box_horizontal(10)
	pane.add_child(heading)
	heading.add_child(RaceUI.label("车漆", 16, RaceUI.SUBTLE))
	RaceUI.space(heading, 1, true, true)
	_paint_name = RaceUI.label("", 15, RaceUI.AMBER)
	heading.add_child(_paint_name)
	var row := RaceUI.box_horizontal(5)
	pane.add_child(row)
	for paint_id: String in CarCatalog.GARAGE_PAINTS:
		var color := CarCatalog.paint_color(car, paint_id)
		var label: String = CarCatalog.GARAGE_PAINTS[paint_id]["name"]
		var swatch := Button.new()
		swatch.toggle_mode = true
		swatch.custom_minimum_size = Vector2(25, 27)
		swatch.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		swatch.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		swatch.tooltip_text = label
		swatch.accessibility_name = label
		swatch.add_theme_stylebox_override("normal", _swatch_style(color, Color("#756c7b")))
		swatch.add_theme_stylebox_override("hover", _swatch_style(color.lightened(0.09), RaceUI.TEXT, 2))
		swatch.add_theme_stylebox_override("pressed", _swatch_style(color, RaceUI.AMBER, 3))
		swatch.add_theme_stylebox_override("hover_pressed", _swatch_style(color, RaceUI.AMBER, 3))
		swatch.add_theme_stylebox_override("focus", _swatch_style(Color.TRANSPARENT, RaceUI.TEXT, 2))
		swatch.pressed.connect(func() -> void: action.emit("garage_paint", paint_id))
		row.add_child(swatch)
		_paint_buttons[paint_id] = swatch
	refresh_paint((options["profile"] as DriverProfile).paint_for(car.id))

func _swatch_style(color: Color, edge: Color, width := 1) -> StyleBoxFlat:
	var style := RaceUI.flat(color, edge)
	style.set_border_width_all(width)
	for side in [SIDE_LEFT, SIDE_TOP, SIDE_RIGHT, SIDE_BOTTOM]:
		style.set_content_margin(side, 0.0)
	return style

func refresh_paint(selected: String) -> void:
	_paint_name.text = CarCatalog.GARAGE_PAINTS[selected]["name"]
	for id: String in _paint_buttons:
		(_paint_buttons[id] as Button).set_pressed_no_signal(id == selected)

func _gauge_number(parent: VBoxContainer, title: String, number: String, unit: String) -> void:
	var row := RaceUI.box_horizontal(7)
	parent.add_child(row)
	row.add_child(RaceUI.label(title, 17, RaceUI.SUBTLE))
	RaceUI.space(row, 1, true, true)
	row.add_child(RaceUI.label(number, 37, RaceUI.TEXT, true))
	row.add_child(RaceUI.label(unit, 16, RaceUI.AMBER))

func _rating(parent: VBoxContainer, title: String, score: int) -> void:
	var row := RaceUI.box_horizontal(6)
	parent.add_child(row)
	row.add_child(RaceUI.label(title, 17, RaceUI.SUBTLE))
	RaceUI.space(row, 1, true, true)
	for i in range(5):
		var lamp := ColorRect.new()
		lamp.custom_minimum_size = Vector2(20, 7)
		lamp.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		lamp.color = RaceUI.HOT if i < score else Color("#503744")
		row.add_child(lamp)

func _room(finding: bool) -> void:
	RaceUI.shade(self, 2)
	var pane := RaceUI.card(self, Rect2(0.06, 0.093, 0.455, 0.765), Vector4.ZERO, 0.93, 20)
	pane.add_child(RaceUI.label("快速匹配" if finding else "局域网房间", 34))
	RaceUI.line(pane)
	if finding:
		pane.add_child(RaceUI.label("正在搜索同一局域网内的房间…", 19, RaceUI.SUBTLE))
		RaceUI.space(pane, 0, false, true)
		_small_button(pane, "取消搜索", "leave")
		return
	var roster: Dictionary = options["roster"]
	var bot_levels: PackedInt32Array = options["bot_levels"]
	var course: TrackSpec = options["room_track"]
	var lap_count: int = options["room_laps"]
	var host := bool(options["host"])
	var seats := roster.size() + bot_levels.size()
	var status := RaceUI.box_horizontal()
	pane.add_child(status)
	status.add_child(RaceUI.label("%d / %d 名车手" % [seats, RaceLan.MAX_PLAYERS], 17, RaceUI.AMBER))
	RaceUI.space(status, 0, true, true)
	if host:
		var selector := _option_picker(true)
		selector.accessibility_name = "选择赛道"
		for track in TrackCatalog.TRACKS:
			selector.add_item(track.display_name)
		selector.select(TrackCatalog.TRACKS.find(course))
		selector.item_selected.connect(func(index: int) -> void: action.emit("room_track", TrackCatalog.TRACKS[index].id))
		status.add_child(selector)
		var laps := _option_picker(true, 76)
		laps.accessibility_name = "比赛圈数"
		for count in range(TrackSpec.MIN_RACE_LAPS, TrackSpec.MAX_RACE_LAPS + 1):
			laps.add_item("%d 圈" % count, count)
		laps.select(laps.get_item_index(lap_count))
		laps.item_selected.connect(func(index: int) -> void: action.emit("room_laps", laps.get_item_id(index)))
		status.add_child(laps)
	else:
		status.add_child(RaceUI.label("%s   ·   %d 圈" % [course.display_name, lap_count], 17, RaceUI.SUBTLE))
	var change_damage := func(enabled: bool) -> void: action.emit("room_damage", enabled)
	pane.add_child(RaceUI.damage_toggle(options["room_damage"], change_damage if host else Callable()))
	var roster_scroll := ScrollContainer.new()
	roster_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	roster_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	roster_scroll.follow_focus = true
	roster_scroll.custom_minimum_size.y = 84
	_room_roster_scroll = roster_scroll
	pane.add_child(roster_scroll)
	var roster_rows := RaceUI.box_vertical(5)
	roster_rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	roster_scroll.add_child(roster_rows)
	var paints := CarCatalog.race_paints(roster)
	var drivers := roster.keys()
	drivers.sort_custom(func(a: int, b: int) -> bool: return roster[a]["slot"] < roster[b]["slot"])
	for peer: int in drivers:
		var row: Dictionary = roster[peer]
		var kind := RaceUI.label("房主" if row["slot"] == 0 else "玩家", 14, RaceUI.MUTED)
		_room_driver(roster_rows, row["name"], kind, "已准备" if row["ready"] else "未准备", paints[peer])
	for i in bot_levels.size():
		var detail: Control
		if host:
			var pace := _difficulty_picker(bot_levels[i], true)
			pace.item_selected.connect(func(level: int) -> void: action.emit("bot_difficulty", Vector2i(i, level)))
			detail = pace
		else:
			detail = RaceUI.label(difficulty_name(bot_levels[i]), 14, RaceUI.MUTED)
		_room_driver(roster_rows, "AI 车手 %02d" % (i + 1), detail, "已准备", RaceUI.MUTED)
	RaceUI.line(pane)
	if host:
		var ai_options := RaceUI.box_horizontal(7)
		pane.add_child(ai_options)
		ai_options.add_child(RaceUI.label("AI", 18, RaceUI.TEXT))
		_small_button(ai_options, "−", "bots", -1, false, 38).disabled = bot_levels.is_empty()
		ai_options.add_child(RaceUI.label(str(bot_levels.size()), 24, RaceUI.AMBER, true))
		_small_button(ai_options, "+", "bots", 1, false, 38).disabled = seats >= RaceLan.MAX_PLAYERS
		ai_options.add_child(RaceUI.label("统一难度", 16, RaceUI.SUBTLE))
		var shared_level := int(options["default_bot_level"]) if bot_levels.is_empty() else bot_levels[0]
		for level in bot_levels:
			if level != shared_level:
				shared_level = -1
				break
		var all_bots := _difficulty_picker(shared_level, false)
		all_bots.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		all_bots.allow_reselect = true
		all_bots.item_selected.connect(func(level: int) -> void: action.emit("difficulty", level))
		ai_options.add_child(all_bots)
	else:
		pane.add_child(RaceUI.label("等房主发车", 16, RaceUI.SUBTLE))
	var record_room := RaceUI.check_button()
	record_room.text = "记录我的驾驶"
	record_room.button_pressed = bool(options.get("record_room", false))
	record_room.custom_minimum_size.y = 40
	record_room.add_theme_font_override("font", RaceUI.body_font())
	record_room.add_theme_font_size_override("font_size", 18)
	record_room.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	record_room.accessibility_name = "记录我的驾驶"
	record_room.toggled.connect(func(on: bool) -> void: action.emit("room_record_toggle", on))
	pane.add_child(record_room)
	var buttons := RaceUI.box_horizontal(7)
	pane.add_child(buttons)
	_small_button(buttons, "离开", "leave")
	_small_button(buttons, "换车", "garage")
	var me: Dictionary = roster.get(options["me"], {})
	_small_button(buttons, "取消准备" if me.get("ready", false) else "准备", "ready",
		null, not host).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if host:
		var can := _small_button(buttons, "发车", "start", null, true)
		can.disabled = not bool(options["can_start"])
		if not bool(options["can_start"]):
			can.tooltip_text = "至少两辆车且所有玩家已准备"

static func difficulty_name(index: int) -> String:
	return RaceAI.LEVEL_NAMES[RaceAI.clamp_level(index)]

func _option_picker(compact: bool, min_width := 165) -> OptionButton:
	return RaceUI.picker("", min_width, 32 if compact else 40, 16 if compact else 17)

func _difficulty_picker(selection: int, compact: bool) -> OptionButton:
	var pace := _option_picker(compact)
	for i in RaceAI.LEVEL_NAMES.size():
		pace.add_item(difficulty_name(i))
	pace.select(selection)
	if selection < 0:
		pace.text = "混合难度"
	return pace

func _room_driver(pane: VBoxContainer, title: String, detail: Control, ready: String, paint: Color) -> void:
	var panel := RaceUI.surface(RaceUI.FIELD, 8)
	pane.add_child(panel)
	var line := RaceUI.box_horizontal(8)
	panel.add_child(line)
	var dot := ColorRect.new()
	dot.color = paint
	dot.custom_minimum_size = Vector2(7, 13)
	dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	line.add_child(dot)
	var driver := RaceUI.label(title, 17)
	driver.clip_text = true
	driver.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	line.add_child(driver)
	line.add_child(detail)
	line.add_child(RaceUI.label(ready, 15, RaceUI.AMBER if ready == "已准备" else RaceUI.MUTED))

func _settings() -> void:
	RaceUI.shade(self, 2)
	var pane := RaceUI.card(self, Rect2(0.075, 0.075, 0.42, 0.825), Vector4.ZERO, 0.93, 25)
	pane.add_child(RaceUI.label("设置", 32))
	RaceUI.line(pane)
	var audio_row := RaceUI.box_horizontal()
	pane.add_child(audio_row)
	audio_row.add_child(RaceUI.label("音量", 18))
	var slider := HSlider.new()
	slider.min_value = 0
	slider.max_value = 1
	slider.step = 0.01
	slider.value = float(options["volume"])
	slider.custom_minimum_size.y = 33
	slider.value_changed.connect(func(level: float) -> void: action.emit("volume", level))
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	audio_row.add_child(slider)
	var profile: DriverProfile = options["profile"]
	if OS.has_feature("android"):
		pane.add_child(RaceUI.steering_slider(profile.steering_sensitivity, profile.set_steering_sensitivity))
	pane.add_child(RaceUI.damage_toggle(profile.body_damage, func(enabled: bool) -> void: action.emit("body_damage", enabled)))
	pane.add_child(RaceUI.toggle("显示圈速排名", profile.show_lap_rank, func(enabled: bool) -> void: action.emit("show_lap_rank", enabled)))
	var row := RaceUI.box_horizontal(8)
	pane.add_child(row)
	row.add_child(RaceUI.label("画质", 18))
	_small_button(row, "标准", "quality", 1, options["quality"] == 1).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_small_button(row, "流畅", "quality", 0, options["quality"] == 0).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if OS.has_feature("android"):
		RaceUI.line(pane)
		pane.add_child(RaceUI.label("默认给油 · 左手转向 · 右手脚刹和氮气", 18, RaceUI.SUBTLE))
	else:
		_small_button(pane, "切换为窗口" if options["fullscreen"] else "切换为全屏", "fullscreen")
		RaceUI.line(pane)
		var controls := RaceUI.box_horizontal(8)
		pane.add_child(controls)
		_small_button(controls, "键位设置", "key_settings").size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_small_button(controls, "键盘转向", "keyboard_steering").size_flags_horizontal = Control.SIZE_EXPAND_FILL
	RaceUI.space(pane, 0, false, true)
	var footer := RaceUI.box_horizontal(8)
	pane.add_child(footer)
	_small_button(footer, "← 返回首页", "back").size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_small_button(footer, "退出游戏", "quit")

func _key_settings() -> void:
	RaceUI.shade(self, 2)
	var editor := RaceKeyEditor.new()
	add_child(editor)
	editor.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	editor.setup(options["profile"])
	editor.closed.connect(func() -> void: action.emit("back", null))

func _keyboard_steering() -> void:
	RaceUI.shade(self, 2)
	var editor := RaceSteeringEditor.new()
	add_child(editor)
	editor.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	editor.setup(options["profile"])
	editor.closed.connect(func() -> void: action.emit("back", null))

func _build_toast(message: String) -> void:
	if message.is_empty():
		return
	var pane := RaceUI.card(self, Rect2(0.06, 0.84, 0.58, 0.0), Vector4.ZERO, 0.94, 4)
	_toast_panel = pane.get_parent().get_parent() as Control
	toast = RaceUI.label(message, 16, RaceUI.AMBER)
	toast.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	pane.add_child(toast)

func clear_toast() -> void:
	if is_instance_valid(_toast_panel):
		if _toast_panel.get_parent() == self:
			remove_child(_toast_panel)
		_toast_panel.queue_free()
	_toast_panel = null
	toast = null
