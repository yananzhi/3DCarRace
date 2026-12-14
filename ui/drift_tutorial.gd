class_name DriftTutorial
extends Control

signal closed

const TITLES := ["开始漂移", "连续漂移", "结束漂移"]
const HELP := "如何漂移"

var _demo: DriftDemo
var _instruction: Label
var _progress: ProgressBar
var _play_button: Button
var _tabs: Array[Button] = []
var _lesson: int = DriftDemo.Lesson.START
var _seconds := 0.0
var _playing := true

func setup(keys: RaceKeyBindings, overdrive := false) -> void:
	mouse_filter = MOUSE_FILTER_STOP
	var shade := ColorRect.new()
	shade.color = Color("#0c0b13dc")
	add_child(shade)
	shade.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	var content := RaceUI.card(self, Rect2(0.09, 0.067, 0.82, 0.866), Vector4.ZERO, 0.98, 17)
	content.add_theme_constant_override("separation", 10)

	var header := RaceUI.box_horizontal()
	content.add_child(header)
	header.add_child(RaceUI.label(HELP, 34))
	RaceUI.space(header, 0, true, true)
	header.add_child(RaceUI.label("慢放示意", 16, RaceUI.SUBTLE))
	var close_button := _add_button(header, "关闭", func() -> void: closed.emit())
	close_button.name = "Close"

	var tab_row := RaceUI.box_horizontal()
	content.add_child(tab_row)
	for i in TITLES.size():
		var item := _add_button(tab_row, TITLES[i], _select_lesson.bind(i))
		item.toggle_mode = true
		item.size_flags_horizontal = SIZE_EXPAND_FILL
		_tabs.append(item)

	if not OS.has_feature("android"):
		var binds := "加速 [%s]    左转 [%s]    右转 [%s]    脚刹 [%s]" % [
			keys.main_label(RaceKeyBindings.Action.THROTTLE), keys.main_label(RaceKeyBindings.Action.LEFT),
			keys.main_label(RaceKeyBindings.Action.RIGHT), keys.main_label(RaceKeyBindings.Action.BRAKE)]
		binds += "    %s [%s]" % ["超涡旋" if overdrive else "氮气", keys.main_label(RaceKeyBindings.Action.BOOST)]
		var key_hint := RaceUI.label(binds, 17, RaceUI.SUBTLE)
		key_hint.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		content.add_child(key_hint)

	_demo = DriftDemo.new()
	_demo.overdrive = overdrive
	_demo.size_flags_vertical = SIZE_EXPAND_FILL
	_demo.custom_minimum_size.y = 186
	content.add_child(_demo)
	_instruction = RaceUI.label("", 23, RaceUI.TEXT)
	_instruction.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_instruction.custom_minimum_size.y = 58
	content.add_child(_instruction)

	var player := RaceUI.box_horizontal(12)
	content.add_child(player)
	_progress = ProgressBar.new()
	_progress.show_percentage = false
	_progress.size_flags_horizontal = SIZE_EXPAND_FILL
	_progress.size_flags_vertical = SIZE_SHRINK_CENTER
	_progress.custom_minimum_size.y = 6
	_progress.add_theme_stylebox_override("background", RaceUI.flat(Color("#46384b")))
	_progress.add_theme_stylebox_override("fill", RaceUI.flat(RaceUI.AMBER))
	player.add_child(_progress)
	_play_button = _add_button(player, "暂停", _toggle_play)
	_play_button.custom_minimum_size.x = 96
	_add_button(player, "重播", _restart)
	_select_lesson(DriftDemo.Lesson.START)
	close_button.grab_focus()

func _add_button(row: Container, title: String, callback: Callable) -> Button:
	var button := RaceUI.button(title, false, 44)
	row.add_child(button)
	button.pressed.connect(callback)
	return button

func _select_lesson(which: int) -> void:
	_lesson = which
	for i in _tabs.size():
		_tabs[i].set_pressed_no_signal(i == _lesson)
	_restart()

func _restart() -> void:
	_seconds = 0.0
	_set_playing(true)
	_update_frame()

func _toggle_play() -> void:
	if _seconds >= _demo.duration():
		_restart()
	else:
		_set_playing(not _playing)

func _set_playing(enabled: bool) -> void:
	_playing = enabled
	_play_button.text = "暂停" if _playing else "播放"
	set_process(enabled)

func _update_frame() -> void:
	_demo.set_frame(_lesson, _seconds)
	_instruction.text = _demo.instruction()
	_progress.value = 100.0 * _seconds / _demo.duration()

func _process(delta: float) -> void:
	var duration := _demo.duration()
	_seconds = minf(duration, _seconds + delta)
	_update_frame()
	if _seconds >= duration:
		_set_playing(false)
