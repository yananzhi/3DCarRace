class_name GameMenu
extends Control

signal action(name: String, value: Variant)

var options: Dictionary
var _first_button: Button
var toast: Label

func show_page(page: String, data: Dictionary) -> void:
	options = data
	_first_button = null
	for child in get_children():
		remove_child(child)
		child.queue_free()
	match page:
		"garage":
			_garage()
		"room":
			_room(false)
		"find":
			_room(true)
		"settings":
			_settings()
		_:
			_home()
	_build_toast(str(data.get("notice", "")))
	# Tab and Enter work without stealing the mouse's initial hover state.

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
	_small_button(actions, "开房", "host")
	_small_button(actions, "单人计时", "practice")
	var utility := RaceUI.box_horizontal(9)
	actions.add_child(utility)
	_small_button(utility, "车库", "garage").size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_small_button(utility, "设置", "settings").size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var footer := _stack(Rect2(0.065, 0.906, 0.87, 0), Vector4.ZERO, 8)
	RaceUI.line(footer, Color("#4c3b4a"))
	var foot := RaceUI.box_horizontal()
	footer.add_child(foot)
	foot.add_child(RaceUI.label("当前座驾", 14, RaceUI.SUBTLE))
	foot.add_child(RaceUI.label((options["car"] as CarSpec).display_name, 21, RaceUI.AMBER, true))
	RaceUI.space(foot, 0, true, true)
	foot.add_child(RaceUI.label("2–6 人   /   同一局域网", 14, RaceUI.SUBTLE))

func _garage() -> void:
	RaceUI.shade(self, 1)
	var nav := _stack(Rect2(0.055, 0.075, 0.24, 0.14), Vector4.ZERO)
	_small_button(nav, "←   返回", "back", null, false, 44).size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	var pane := RaceUI.card(self, Rect2(0.655, 0.127, 0.305, 0.730), Vector4.ZERO, 0.89, 15)
	var car: CarSpec = options["preview_car"]
	pane.add_child(RaceUI.label("车库", 24, RaceUI.AMBER))
	pane.add_child(RaceUI.label(car.display_name.to_upper(), 46, RaceUI.TEXT, true))
	RaceUI.line(pane)
	_gauge_number(pane, "无氮气极速", str(RacerSim.top_speed_kph(car)), "km/h")
	_gauge_number(pane, "零到百公里", "%.2f" % RacerSim.bench_acceleration(car), "秒")
	RaceUI.line(pane)
	_rating(pane, "过弯", car.handling_rating)
	_rating(pane, "漂移", car.drift_rating)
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
	_small_button(pane, "驾驶这辆车", "confirm_car", car.id, true, 49)
	var footer := _stack(Rect2(0.055, 0.9, 0.52, 0), Vector4.ZERO)
	footer.add_child(RaceUI.label("拖动鼠标旋转  ·  滚轮缩放", 16, RaceUI.SUBTLE))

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
	var players: Array = roster.values()
	players.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["slot"] < b["slot"])
	var status := RaceUI.box_horizontal()
	pane.add_child(status)
	status.add_child(RaceUI.label("%d / 6 名车手" % (roster.size() + int(options["bots"])), 17, RaceUI.AMBER))
	RaceUI.space(status, 0, true, true)
	status.add_child(RaceUI.label("暮光公路   ·   3 圈", 17, RaceUI.SUBTLE))
	for row: Dictionary in players:
		var text := "房主" if row["slot"] == 0 else "玩家"
		_room_driver(pane, row["name"], text, "已准备" if row["ready"] else "未准备", CarCatalog.paint(row["slot"]))
	for i in range(int(options["bots"])):
		_room_driver(pane, "AI 车手 %02d" % (i + 1), GameMenu.difficulty_name(options["difficulty"]), "已准备", RaceUI.MUTED)
	RaceUI.space(pane, 1, false, true)
	RaceUI.line(pane)
	if bool(options["host"]):
		var ai_options := RaceUI.box_horizontal(7)
		pane.add_child(ai_options)
		ai_options.add_child(RaceUI.label("AI", 18, RaceUI.TEXT))
		_small_button(ai_options, "−", "bots", -1, false, 38).disabled = options["bots"] <= 0
		ai_options.add_child(RaceUI.label(str(options["bots"]), 24, RaceUI.AMBER, true))
		_small_button(ai_options, "+", "bots", 1, false, 38).disabled = roster.size() + options["bots"] >= 6
		RaceUI.space(ai_options, 1, true, true)
		for i in range(3):
			var choice := _small_button(ai_options, GameMenu.difficulty_name(i), "difficulty", i, i == int(options["difficulty"]), 38)
			choice.disabled = options["bots"] == 0
	else:
		pane.add_child(RaceUI.label("等房主发车", 16, RaceUI.SUBTLE))
	var buttons := RaceUI.box_horizontal(7)
	pane.add_child(buttons)
	_small_button(buttons, "离开", "leave")
	_small_button(buttons, "换车", "garage")
	var me: Dictionary = roster.get(options["me"], {})
	_small_button(buttons, "取消准备" if me.get("ready", false) else "准备", "ready",
		null, not bool(options["host"])).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if bool(options["host"]):
		var can := _small_button(buttons, "发车", "start", null, true)
		can.disabled = not bool(options["can_start"])
		if not bool(options["can_start"]):
			can.tooltip_text = "至少两辆车且所有玩家已准备"

static func difficulty_name(index: int) -> String:
	return ["轻松", "标准", "高手"][clampi(index, 0, 2)]

func _room_driver(pane: VBoxContainer, title: String, kind: String, ready: String, paint: Color) -> void:
	var line := RaceUI.box_horizontal(11)
	pane.add_child(line)
	var dot := ColorRect.new()
	dot.color = paint
	dot.custom_minimum_size = Vector2(7, 13)
	dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	line.add_child(dot)
	line.add_child(RaceUI.label(title, 18))
	line.add_child(RaceUI.label(kind, 14, RaceUI.MUTED))
	RaceUI.space(line, 1, true, true)
	line.add_child(RaceUI.label(ready, 15, RaceUI.AMBER if ready == "已准备" else RaceUI.MUTED))

func _settings() -> void:
	RaceUI.shade(self, 2)
	var pane := RaceUI.card(self, Rect2(0.075, 0.075, 0.42, 0.825), Vector4.ZERO, 0.93, 25)
	pane.add_child(RaceUI.label("设置", 32))
	RaceUI.line(pane)
	pane.add_child(RaceUI.label("音量", 19))
	var slider := HSlider.new()
	slider.min_value = 0
	slider.max_value = 1
	slider.step = 0.01
	slider.value = float(options["volume"])
	slider.custom_minimum_size.y = 33
	slider.value_changed.connect(func(level: float) -> void: action.emit("volume", level))
	pane.add_child(slider)
	pane.add_child(RaceUI.steering_slider(float(options["steering"]),
		func(level: float) -> void: action.emit("steering", level)))
	pane.add_child(RaceUI.label("画质", 19))
	var row := RaceUI.box_horizontal(8)
	pane.add_child(row)
	_small_button(row, "标准", "quality", 1, options["quality"] == 1).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_small_button(row, "流畅", "quality", 0, options["quality"] == 0).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_small_button(pane, "切换为窗口" if options["fullscreen"] else "切换为全屏", "fullscreen")
	RaceUI.line(pane)
	pane.add_child(RaceUI.label("WASD / 方向键   驾驶", 16, RaceUI.SUBTLE))
	pane.add_child(RaceUI.label("K  刹车      K + 转向  刹车漂移      Shift  手刹", 16, RaceUI.SUBTLE))
	pane.add_child(RaceUI.label("Space  氮气     L  车灯     R  回检查点     Esc  菜单", 16, RaceUI.SUBTLE))
	RaceUI.space(pane, 0, false, true)
	_small_button(pane, "←   返回首页", "back")

func _build_toast(message: String) -> void:
	if message.is_empty():
		return
	var pane := RaceUI.card(self, Rect2(0.06, 0.84, 0.58, 0.0), Vector4.ZERO, 0.94, 4)
	toast = RaceUI.label(message, 16, RaceUI.AMBER)
	toast.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	pane.add_child(toast)
