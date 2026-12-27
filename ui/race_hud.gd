class_name RaceHUD
extends Control

signal action(event: String)

const NITRO_SEGMENTS := 3
const EngineMeter := preload("res://ui/engine_meter.gd")
const ChallengeScore := preload("res://game/challenge/challenge_score.gd")
const ChallengeResult := preload("res://ui/challenge_result.gd")
const LapRankReel := preload("res://ui/lap_rank_reel.gd")
const LapRankResult := preload("res://ui/lap_rank_result.gd")

var map: RaceMap
var speed: Label
var lap: Label
var place: Label
var time: Label
var best: Label
var notice: Label
var nitro_segments: Array[ProgressBar] = []
var nitro_title: Label
var nitro_level: Label
var engine_meter: EngineMeter
var health_status: Label
var health_value: Label
var health_bar: ProgressBar
var _health_fill: StyleBoxFlat
var _previous_condition := -1
var _durability_panel: Control
var _damage_toggle: CheckButton
var counter: Label
var overlay: Control
var settings_open := false
var early_hint: Label
var fps: Label
var _practice := false
var _lap_count := 3
var _boost_hint := ""
var _vortex_hint := ""
var _was_overdriven := false
var _overdrive_notice_until := 0.0
var _reserve_fill: StyleBoxFlat
var _glare: ColorRect
var _drift_hint := ""
var _reset_hint := ""
var _reported_pickups := 0
var _refill_until := 0.0
var _view_hint: Label
var _view_hint_until := 0
var _drift_help_button: Button
var touch: RaceTouchDrive
var _rec_status: Label
var _shadow_gap: Label
var _practice_loop_status: Label
var _refill_track: RaceTrack
var _flight_track: RaceTrack
var _flight_hint: Label
var _flight_key := ""
var _grip_key := ""
var _air_controls := ""
var _road_controls := ""
var _challenge_score: Label
var _challenge_targets: Label
var _challenge_upcoming: Label
var lap_rank: LapRankReel
var lap_rank_result: LapRankResult
var _lap_rank_available := false
var _lap_rank_enabled := false

func setup(track: RaceTrack, course: TrackSpec, lap_count: int, keys: RaceKeyBindings,
		overdrive := false, aero := false, challenge := false, show_lap_rank := true,
		lap_rank_available := true) -> void:
	_practice = lap_count == 0
	_lap_count = lap_count
	_lap_rank_available = lap_rank_available
	_lap_rank_enabled = show_lap_rank and lap_rank_available
	var mobile := OS.has_feature("android")
	_glare = ColorRect.new()
	_glare.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var flare := ShaderMaterial.new()
	flare.shader = preload("res://ui/vortex_glare.gdshader")
	_glare.material = flare
	_glare.modulate.a = 0.0
	_glare.hide()
	add_child(_glare)
	_glare.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	if overdrive:
		engine_meter = EngineMeter.new()
		add_child(engine_meter)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var timing := RaceUI.card(self, Rect2(0.032, 0.052, 0.23, 0.0), Vector4.ZERO, 0.82, 3)
	var header := RaceUI.box_horizontal()
	timing.add_child(header)
	lap = RaceUI.label("计时赛" if _practice else "圈数  1 / %d" % _lap_count, 18, RaceUI.AMBER)
	place = RaceUI.label("　", 22, RaceUI.TEXT, true)
	header.add_child(lap)
	RaceUI.space(header, 1, true, true)
	header.add_child(place)
	time = RaceUI.label("00:00.00", 43, RaceUI.TEXT, true)
	timing.add_child(time)
	best = RaceUI.label("最快圈  —", 15, RaceUI.SUBTLE)
	timing.add_child(best)
	if challenge:
		_challenge_score = RaceUI.label("", 18, RaceUI.ICE)
		timing.add_child(_challenge_score)
		_challenge_targets = RaceUI.label("", 13, RaceUI.TEXT)
		timing.add_child(_challenge_targets)
		_challenge_upcoming = RaceUI.label("", 13, RaceUI.ICE)
		timing.add_child(_challenge_upcoming)
	_rec_status = RaceUI.label("", 16, RaceUI.HOT)
	_rec_status.add_theme_color_override("font_outline_color", RaceUI.INK)
	_rec_status.add_theme_constant_override("outline_size", 5)
	timing.add_child(_rec_status)
	_shadow_gap = RaceUI.label("", 17, RaceUI.ICE)
	_shadow_gap.add_theme_color_override("font_outline_color", RaceUI.INK)
	_shadow_gap.add_theme_constant_override("outline_size", 5)
	timing.add_child(_shadow_gap)
	_practice_loop_status = RaceUI.label("", 13, RaceUI.ICE)
	_practice_loop_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	timing.add_child(_practice_loop_status)

	var route := RaceUI.card(self, Rect2(0.80, 0.052, 0.17, 0.0), Vector4.ZERO, 0.74, 3)
	route.add_child(RaceUI.label(course.display_name, 16, RaceUI.AMBER))
	map = RaceMap.new()
	map.custom_minimum_size = Vector2(125, 84 if mobile else 115)
	map.mouse_filter = Control.MOUSE_FILTER_IGNORE
	map.set_route(track)
	if not track.nitro_gates.is_empty():
		_refill_track = track
	route.add_child(map)
	fps = RaceUI.label("", 14, RaceUI.SUBTLE, true)
	route.add_child(fps)
	if _practice:
		if mobile:
			_drift_help_button = RaceUI.button(DriftTutorial.HELP, false, 47)
			add_child(_drift_help_button)
			RaceUI.anchors(_drift_help_button, Rect2(0.80, 0.0, 0.0, 0.0), Vector4(-144.0, 98.0, -12.0, 145.0))
			_drift_help_button.pressed.connect(func() -> void: action.emit("drift_help"))
		else:
			_drift_help_button = _overlay_button(route, DriftTutorial.HELP, "drift_help")

	var dash_position := Rect2(0.435, 0.745, 0.22, 0.0) if mobile else Rect2(0.765, 0.765, 0.205, 0.0)
	var dash := RaceUI.card(self, dash_position, Vector4.ZERO, 0.82, 3)
	var speed_row := RaceUI.box_horizontal()
	dash.add_child(speed_row)
	speed = RaceUI.label("000", 62, RaceUI.TEXT, true)
	speed.custom_minimum_size.x = 91
	speed_row.add_child(speed)
	var unit := RaceUI.label("km/h", 17, RaceUI.SUBTLE, true)
	unit.size_flags_vertical = Control.SIZE_SHRINK_END
	speed_row.add_child(unit)
	var nitro_heading := RaceUI.box_horizontal(6)
	dash.add_child(nitro_heading)
	nitro_title = RaceUI.label("", 14, RaceUI.ICE)
	nitro_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	nitro_title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	nitro_heading.add_child(nitro_title)
	nitro_level = RaceUI.label("", 17, RaceUI.ICE, true)
	nitro_heading.add_child(nitro_level)
	var reserve := RaceUI.box_horizontal(4)
	dash.add_child(reserve)
	var empty := RaceUI.flat(Color("#483953"), Color.TRANSPARENT, 1)
	_reserve_fill = RaceUI.flat(RaceUI.ICE, Color.TRANSPARENT, 1)
	for i in NITRO_SEGMENTS:
		var segment := ProgressBar.new()
		segment.max_value = RacerSim.NITRO_CAPACITY / NITRO_SEGMENTS
		segment.show_percentage = false
		segment.custom_minimum_size.y = 8
		segment.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		segment.add_theme_stylebox_override("background", empty)
		segment.add_theme_stylebox_override("fill", _reserve_fill)
		segment.mouse_filter = Control.MOUSE_FILTER_IGNORE
		reserve.add_child(segment)
		nitro_segments.append(segment)

	var durability_position := Rect2(0.032, 0.275, 0.21, 0.0) if mobile else Rect2(0.033, 0.795, 0.19, 0.0)
	var durability := RaceUI.card(self, durability_position, Vector4.ZERO, 0.82, 5)
	_durability_panel = durability.get_parent_control().get_parent_control()
	var durability_row := RaceUI.box_horizontal(6)
	durability.add_child(durability_row)
	health_status = RaceUI.label("车况完好", 15)
	health_status.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	durability_row.add_child(health_status)
	health_value = RaceUI.label("", 18, RaceUI.TEXT, true)
	durability_row.add_child(health_value)
	health_bar = ProgressBar.new()
	health_bar.max_value = 1.0
	health_bar.step = 0.0
	health_bar.show_percentage = false
	health_bar.custom_minimum_size.y = 7.0
	health_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_health_fill = RaceUI.flat(Color("#8fceb0"), Color.TRANSPARENT, 1)
	health_bar.add_theme_stylebox_override("background", empty)
	health_bar.add_theme_stylebox_override("fill", _health_fill)
	durability.add_child(health_bar)

	counter = RaceUI.label("", 140, RaceUI.AMBER, true)
	counter.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	counter.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	counter.add_theme_color_override("font_shadow_color", Color("#862d39"))
	counter.add_theme_constant_override("shadow_offset_y", 5)
	add_child(counter)
	RaceUI.anchors(counter, Rect2(0.22, 0.22, 0.56, 0.33))
	notice = RaceUI.label("", 28, RaceUI.AMBER)
	notice.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	notice.add_theme_color_override("font_outline_color", RaceUI.INK)
	notice.add_theme_constant_override("outline_size", 9)
	add_child(notice)
	RaceUI.anchors(notice, Rect2(0.24, 0.22 if mobile and overdrive else 0.15, 0.52, 0.095))

	early_hint = RaceUI.label("", 15)
	early_hint.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	early_hint.add_theme_color_override("font_outline_color", RaceUI.INK)
	early_hint.add_theme_constant_override("outline_size", 6)
	add_child(early_hint)
	RaceUI.anchors(early_hint, Rect2(0.033, 0.91, 0.63, 0.05))
	_view_hint = RaceUI.label("", 18, RaceUI.ICE)
	_view_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_view_hint.add_theme_color_override("font_outline_color", RaceUI.INK)
	_view_hint.add_theme_constant_override("outline_size", 7)
	add_child(_view_hint)
	var view_hint_top := 0.28 if mobile and overdrive else (0.12 if mobile else 0.085)
	RaceUI.anchors(_view_hint, Rect2(0.33, view_hint_top, 0.34, 0.055))
	if aero:
		_flight_track = track
		_flight_hint = RaceUI.label("", 18, RaceUI.ICE)
		_flight_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_flight_hint.add_theme_color_override("font_outline_color", RaceUI.INK)
		_flight_hint.add_theme_constant_override("outline_size", 6)
		add_child(_flight_hint)
		RaceUI.anchors(_flight_hint, Rect2(0.26, 0.29 if mobile else 0.037, 0.49, 0.055))
	if mobile:
		get_viewport().size_changed.connect(_fit_safe_area)
		touch = RaceTouchDrive.new()
		touch.aero = aero
		touch.coast_pedal = overdrive
		touch.hide()
		add_child(touch)
		touch.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
		touch.action.connect(action.emit)
	if _lap_rank_available:
		lap_rank = LapRankReel.new()
		lap_rank.name = "LapRankReel"
		add_child(lap_rank)
		lap_rank.setup(mobile, _practice)
		lap_rank_result = LapRankResult.new()
		lap_rank_result.name = "LapRankResult"
		add_child(lap_rank_result)
		lap_rank_result.setup(mobile)
	update_key_labels(keys)

func set_lap_rank_enabled(enabled: bool) -> void:
	_lap_rank_enabled = enabled and _lap_rank_available
	if not _lap_rank_enabled and is_instance_valid(lap_rank):
		lap_rank.hide_reel()
		if is_instance_valid(lap_rank_result):
			lap_rank_result.hide_result()

func is_lap_rank_enabled() -> bool:
	return _lap_rank_enabled

func set_lap_rank_scope(car_name: String, track_name: String) -> void:
	if is_instance_valid(lap_rank):
		lap_rank.set_scope(car_name, track_name)

func show_lap_rank_loading(first_lap: bool) -> void:
	if not _lap_rank_enabled or not is_instance_valid(lap_rank):
		return
	lap_rank.show_loading(first_lap)

func update_lap_rank(view: Dictionary, first_lap: bool) -> void:
	if not _lap_rank_enabled or not is_instance_valid(lap_rank):
		return
	lap_rank.show_view(view, first_lap, 3 if touch != null else 5)

func show_lap_rank_result(view: Dictionary, first_lap: bool, lap_number: int) -> void:
	if not _lap_rank_enabled or not is_instance_valid(lap_rank_result):
		return
	lap_rank_result.show_result(view, first_lap, lap_number)

func hide_lap_rank() -> void:
	if is_instance_valid(lap_rank):
		lap_rank.hide_reel()
	if is_instance_valid(lap_rank_result):
		lap_rank_result.hide_result()

func _fit_safe_area() -> void:
	RaceUI.fit_android_safe_area(self)

func update_vortex_glare(exposed: bool, delta: float) -> void:
	if not exposed and not _glare.visible:
		return
	_glare.modulate.a = move_toward(_glare.modulate.a, 1.0 if exposed else 0.0, delta * (14.0 if exposed else 5.0))
	_glare.visible = _glare.modulate.a > 0.0

## Recording indicator (spec §1/§4): empty text hides the chip.
func set_recording_status(text: String) -> void:
	if not is_instance_valid(_rec_status):
		return
	_rec_status.text = ("●  " + text) if not text.is_empty() else ""
	_rec_status.visible = not text.is_empty()

func set_practice_loop_status(text: String) -> void:
	if is_instance_valid(_practice_loop_status):
		_practice_loop_status.text = text
		_practice_loop_status.visible = not text.is_empty()

func set_shadow_gap(text: String) -> void:
	if not is_instance_valid(_shadow_gap):
		return
	_shadow_gap.text = text
	_shadow_gap.visible = not text.is_empty()

func flash_view(title: String) -> void:
	_view_hint.text = title
	_view_hint.show()
	_view_hint_until = Time.get_ticks_msec() + 1550

func update_key_labels(keys: RaceKeyBindings) -> void:
	_flight_key = "展翼" if touch else keys.main_label(RaceKeyBindings.Action.WINGS)
	_grip_key = keys.main_label(RaceKeyBindings.Action.GRIP)
	_air_controls = "%s/%s 升降   %s 收展翼   %s 空漂   %s 推进   %s 气刹" % [
		keys.main_label(RaceKeyBindings.Action.THROTTLE), keys.main_label(RaceKeyBindings.Action.REVERSE),
		_flight_key, keys.main_label(RaceKeyBindings.Action.HANDBRAKE), keys.main_label(RaceKeyBindings.Action.BOOST), _grip_key]
	_road_controls = "%s 收展翼   %s 吸附   %s 喷气   双击 %s / %s 侧喷" % [_flight_key, _grip_key,
		keys.main_label(RaceKeyBindings.Action.BOOST), keys.main_label(RaceKeyBindings.Action.LEFT), keys.main_label(RaceKeyBindings.Action.RIGHT)]
	_vortex_hint = "超涡旋氮气" if touch else "超涡旋  /  " + keys.main_label(RaceKeyBindings.Action.BOOST)
	if touch:
		_boost_hint = "氮气"
		_drift_hint = "漂移蓄能"
		_reset_hint = "逆行   ·   点回检查点"
		early_hint.hide()
		nitro_title.text = _boost_hint
		return
	var boost_key := keys.main_label(RaceKeyBindings.Action.BOOST)
	_boost_hint = "氮气  /  " + boost_key
	_drift_hint = "漂移蓄能  ·  %s 收漂" % boost_key
	_reset_hint = "逆行   ·   按 %s 回检查点" % keys.main_label(RaceKeyBindings.Action.RESET)
	early_hint.text = "%s 加速    %s/%s 转向    %s 刹车    %s 手刹    %s 视角    %s 菜单" % [
		keys.main_label(RaceKeyBindings.Action.THROTTLE), keys.main_label(RaceKeyBindings.Action.LEFT),
		keys.main_label(RaceKeyBindings.Action.RIGHT), keys.main_label(RaceKeyBindings.Action.BRAKE),
		keys.main_label(RaceKeyBindings.Action.HANDBRAKE), keys.main_label(RaceKeyBindings.Action.CAMERA),
		keys.main_label(RaceKeyBindings.Action.PAUSE),
	]
	nitro_title.text = _boost_hint

func _update_charge(car: RacerSim.Car, elapsed: float) -> void:
	var amount := car.overdrive_charge if engine_meter and not car.overdriven() else car.nitro
	if car.aero:
		amount = car.aero.pressure * 0.03
	for i in nitro_segments.size():
		var segment := nitro_segments[i]
		segment.value = amount - i * segment.max_value
	nitro_level.text = "%d%%" % floori(amount / RacerSim.NITRO_CAPACITY * 100.0)
	if car.aero:
		nitro_title.text = "压缩空气"
		if car.aero.landing:
			nitro_title.text = "着陆保护"
		elif car.aero.suction:
			nitro_title.text = "强力吸附"
		elif car.boost:
			nitro_title.text = "喷气推进"
		elif car.aero.charging:
			nitro_title.text = "空气回收"
		elif car.aero.glide:
			nitro_title.text = "滑翔"
		elif car.flying():
			nitro_title.text = "气压  ·  约 %d 秒" % ceili(car.aero.pressure / car.aero.burn)
		_reserve_fill.bg_color = RaceUI.AMBER if car.aero.pressure < 30.0 else RaceUI.ICE
		return
	if engine_meter:
		engine_meter.update_engine(car)
		if _was_overdriven != car.overdriven():
			_was_overdriven = car.overdriven()
			_overdrive_notice_until = elapsed + 2.4 if _was_overdriven else 0.0
			_reserve_fill.bg_color = RaceUI.AMBER if car.vortex_unlocked() else RaceUI.ICE
			nitro_title.add_theme_color_override("font_color", _reserve_fill.bg_color)
			nitro_level.add_theme_color_override("font_color", _reserve_fill.bg_color)
			if touch:
				touch.vortex_unlocked = car.vortex_unlocked()
		if car.vortex_unlocked():
			if car.boost:
				nitro_title.text = "超涡旋喷射中"
			elif car.nitro <= RacerSim.NITRO_MIN or car.drifting:
				nitro_title.text = "漂移蓄能  ·  超涡旋"
			else:
				nitro_title.text = _vortex_hint
		elif car.overdriven():
			nitro_title.text = "本局仅支持超频"
		else:
			nitro_title.text = "漂移蓄能" if car.drifting else "超频蓄能"
		return
	nitro_title.text = "正在加速" if car.boost else _boost_hint
	if car.drifting and car.drift_hold > 0.0:
		nitro_title.text = _drift_hint if car.nitro > RacerSim.NITRO_MIN else "漂移蓄能"
	if car.nitro_pickups_collected > _reported_pickups:
		_reported_pickups = car.nitro_pickups_collected
		_refill_until = elapsed + 1.4
	if elapsed < _refill_until:
		nitro_title.text = "氮气已充满"

func update_hud(car: RacerSim.Car, elapsed: float, starts_in: float, phase: int, position: int,
		count: int, marks: Array, record: float, finish_remaining: float) -> void:
	speed.text = "%03d" % roundi(car.velocity.length() * 3.6)
	_update_health(car)
	_update_charge(car, elapsed)
	lap.text = "计时赛  ·  第 %d 圈" % (car.laps + 1) if _practice else \
		"第 %d / %d 圈" % [mini(_lap_count, car.laps + 1), _lap_count]
	place.text = "" if _practice else "P%d / %d" % [position, count]
	time.text = RaceUI.clock_label(maxf(0.0, elapsed - car.lap_started_at) + car.penalty) if car.started_lap else "00:00.00"
	var record_time := car.best_lap
	if record > 0.0 and (record_time == 0.0 or record < record_time):
		record_time = record
	best.text = "最快圈  " + (RaceUI.clock_label(record_time) if record_time > 0.0 else "—")
	early_hint.visible = touch == null and elapsed < 15.0
	_view_hint.visible = Time.get_ticks_msec() < _view_hint_until
	fps.text = "%d FPS" % Engine.get_frames_per_second()
	notice.text = ""
	if engine_meter:
		notice.add_theme_color_override("font_color", EngineMeter.COLORS.back() if car.engine_failed else RaceUI.AMBER)
	if phase == RoadRace.Stage.WAITING:
		notice.text = "等待车手进入赛道…"
	elif phase == RoadRace.Stage.COUNTDOWN:
		counter.text = str(maxi(1, ceili(starts_in)))
	elif phase == RoadRace.Stage.RUNNING:
		counter.text = "GO" if elapsed < 0.8 else ""
		if car.wrecked():
			var cause := "主动自毁" if car.self_destructed else "车辆撞毁"
			if car.engine_failed:
				cause = "发动机过热报废"
			elif car.vortex_wreck:
				cause = "尾焰烧毁"
			notice.text = "%s  ·  %d 秒后回检查点" % [cause, maxi(1, ceili(car.wreck_seconds_left))]
		elif car.wrong_way:
			notice.text = _reset_hint
		elif car.finished_at > 0.0:
			notice.text = "已完赛   ·   等待其他车手"
		elif car.in_vortex:
			notice.text = "尾焰干扰  ·  变道躲避"
		elif _refill_track and elapsed < car.refill_retry_until:
			notice.text = "漏捡氮气  ·  +1 秒  ·  对准蓝瓶重试"
		elif elapsed < _overdrive_notice_until:
			notice.text = "已经进入超频模式"
		elif _refill_track and car.next_gate < _refill_track.checkpoints.size():
			var gate := _refill_track.checkpoints[car.next_gate]
			var distance := gate - car.track_s
			if gate in _refill_track.nitro_gates and distance > 0 and distance < 155:
				notice.text = "蓝门必捡  ·  对准任一氮气瓶  %d m" % ceili(distance)
		if notice.text.is_empty() and finish_remaining > 0.0:
			notice.text = "剩余冲线时间  %d 秒" % ceili(finish_remaining)
	else:
		counter.text = ""
	if _flight_track and car.aero:
		_update_flight(car)
	map.markers = marks
	map.queue_redraw()

func _update_flight(car: RacerSim.Car) -> void:
	var a := car.aero
	var track := _flight_track
	if touch:
		if touch.flying != a.airborne or touch.wing_open != a.opening:
			touch.flying = a.airborne
			touch.wing_open = a.opening
			touch.queue_redraw()
	else:
		early_hint.visible = not car.wrecked()
		early_hint.text = _air_controls if a.airborne else _road_controls
	if track.free_flight:
		lap.text = "自由飞行练习"
		time.text = "%d m" % roundi(a.altitude)
		best.text = "不记录圈速"
	elif a.airborne:
		best.text = "高度  %d m   ·   升降 %+.0f m/s" % [roundi(a.altitude), car.velocity.y]
	_flight_hint.text = ""
	if car.wrecked() or car.finished_at > 0:
		return
	var near := track.approaching_air_route(car.track_s) if not track.free_flight else -1
	if a.landing:
		_flight_hint.text = "着陆保护  ·  保持前进"
	elif a.hint_time > 0:
		_flight_hint.text = a.hint
	elif a.route >= 0:
		_flight_hint.text = track.air_routes[a.route].guidance(a, car, _flight_key)
	elif a.airborne:
		if near >= 0 and a.opening:
			var branch = track.air_routes[near]
			_flight_hint.text = "%s  ·  保持展翼  %d m 后进入近道" % [branch.title, ceili(branch.entry - car.track_s)]
		elif not track.free_flight:
			var left := minf(track.flight_seconds - a.flight_time, track.flight_left(car.track_s) / maxf(car.velocity.length(), 1))
			_flight_hint.text = ("准备降落  %.1f s" if left < 2.0 else "低空飞行  %.1f s") % left
		else:
			_flight_hint.text = "滑翔" if a.glide else "巡航  ·  高度 %d m" % roundi(a.altitude)
	elif a.opening:
		if a.cooldown > 0:
			_flight_hint.text = "起飞已准备  ·  %.1f s" % a.cooldown
		elif not track.free_flight and not track.has_takeoff_room(car.track_s, car.velocity.length()):
			_flight_hint.text = "已预选起飞  ·  前方开阔后自动展翼"
		elif a.pressure < a.RESERVE:
			_flight_hint.text = "已预选起飞  ·  等待气压 30%"
		elif car.drifting or car.velocity.dot(track.forward_at(car.track_s)) < a.TAKEOFF:
			_flight_hint.text = "对正车头  ·  加速至 180 km/h"
		elif a.wings < 1.0:
			_flight_hint.text = "正在展翼"
		else:
			_flight_hint.text = "向公路中间靠拢"
	elif near >= 0:
		var path = track.air_routes[near]
		_flight_hint.text = "%s  %d m  ·  建议气压 %d%%  ·  %s" % [path.title, ceili(path.entry - car.track_s),
			path.recommended, "展翼" if touch else _flight_key + " 展翼"]
	elif track.free_flight or track.has_takeoff_room(car.track_s, car.velocity.length()):
		_flight_hint.text = _flight_key + " 起飞  ·  180 km/h  /  气压 30%"
	else:
		_flight_hint.text = _flight_key + " 预选起飞"
	if a.airborne and notice.text.is_empty():
		if a.landing:
			return
		if a.stall:
			notice.text = "失速  ·  俯冲或喷气加速"
		elif a.pressure < 8:
			notice.text = "储气不足  ·  寻找降落点"

func _update_health(car: RacerSim.Car) -> void:
	health_bar.value = car.health_ratio()
	health_value.text = "%d / %d" % [ceili(car.health), roundi(car.max_health())]
	var condition := car.condition()
	if condition == _previous_condition:
		return
	_previous_condition = condition
	match condition:
		RacerSim.Condition.WRECKED:
			health_status.text = "发动机报废" if car.engine_failed else ("尾焰烧毁" if car.vortex_wreck else "车辆撞毁")
			_health_fill.bg_color = RaceUI.MUTED
		RacerSim.Condition.CRITICAL:
			health_status.text = "严重受损"
			_health_fill.bg_color = RaceUI.HOT
		RacerSim.Condition.DAMAGED:
			health_status.text = "车身受损"
			_health_fill.bg_color = RaceUI.AMBER
		RacerSim.Condition.HEALTHY:
			health_status.text = "车况完好"
			_health_fill.bg_color = Color("#8fceb0")
	health_status.add_theme_color_override("font_color", _health_fill.bg_color)

func show_pause(online: bool, profile: DriverProfile, extra_actions: Array = [], challenge := false) -> void:
	if overlay:
		clear_overlay()
	var content := _overlay_base("比赛菜单")
	content.add_theme_constant_override("separation", 8)
	if online:
		content.add_child(RaceUI.label("联机比赛仍在进行。", 16, RaceUI.SUBTLE))
	_overlay_button(content, "继续比赛", "continue", true)
	if touch:
		content.add_child(RaceUI.steering_slider(profile.steering_sensitivity, profile.set_steering_sensitivity))
	if not extra_actions.is_empty():
		RaceUI.line(content)
		var extra_grid := GridContainer.new()
		extra_grid.columns = 2
		extra_grid.add_theme_constant_override("h_separation", 8)
		extra_grid.add_theme_constant_override("v_separation", 8)
		content.add_child(extra_grid)
		for row: Dictionary in extra_actions:
			var btn := _overlay_button(extra_grid, str(row.get("text", "")), str(row.get("event", "")))
			btn.disabled = bool(row.get("disabled", false))
	RaceUI.line(content)
	var normal_grid := GridContainer.new()
	normal_grid.columns = 2
	normal_grid.add_theme_constant_override("h_separation", 8)
	normal_grid.add_theme_constant_override("v_separation", 8)
	content.add_child(normal_grid)
	_overlay_button(normal_grid, "设置", "settings")
	if not online:
		_overlay_button(normal_grid, DriftTutorial.HELP, "drift_help")
	if not touch:
		_overlay_button(normal_grid, "键盘转向", "keyboard_steering")
		_overlay_button(normal_grid, "键位设置", "key_settings")
	if not online and not challenge:
		_overlay_button(normal_grid, "重新开始", "restart_race")
	if not challenge:
		_overlay_button(normal_grid, "离开比赛" if online else "返回首页", "leave")

func set_body_damage(enabled: bool) -> void:
	_durability_panel.visible = enabled
	if is_instance_valid(_damage_toggle):
		_damage_toggle.set_pressed_no_signal(enabled)

func show_practice_countdown(seconds: int) -> void:
	clear_overlay()
	var content := _overlay_base("赛段循环练习 · 准备出发")
	overlay.set_meta("practice_countdown", true)
	var number := RaceUI.label(str(seconds), 72, RaceUI.AMBER)
	number.name = "PracticeCountdown"
	number.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	content.add_child(number)
	content.add_child(RaceUI.label("到达 B 点后自动返回 A 点", 17, RaceUI.SUBTLE))
	_overlay_button(content, "取消并调整赛段", "ab_cancel_start")

func update_practice_countdown(seconds: int) -> void:
	if not overlay or not overlay.has_meta("practice_countdown"):
		return
	if seconds <= 0:
		clear_overlay()
		return
	var number := overlay.find_child("PracticeCountdown", true, false) as Label
	if number:
		number.text = str(seconds)

func show_settings(profile: DriverProfile, on_music_enabled: Callable, on_music_volume: Callable,
		damage_enabled: bool, on_damage_changed: Callable, challenge := false,
		on_lap_rank_changed: Callable = Callable()) -> void:
	clear_overlay()
	var content := _overlay_base("设置")
	settings_open = true
	var music := RaceUI.check_button()
	music.text = "背景音乐"
	music.button_pressed = profile.music_enabled
	music.custom_minimum_size.y = 42
	music.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	music.add_theme_font_override("font", RaceUI.body_font())
	music.add_theme_font_size_override("font_size", 19)
	music.toggled.connect(on_music_enabled)
	content.add_child(music)
	if challenge:
		content.add_child(RaceUI.label("车身伤害  ·  挑战固定开启", 16, RaceUI.SUBTLE))
	else:
		_damage_toggle = RaceUI.damage_toggle(damage_enabled, on_damage_changed)
		content.add_child(_damage_toggle)
	if on_lap_rank_changed.is_valid():
		content.add_child(RaceUI.toggle("显示圈速排名", profile.show_lap_rank, on_lap_rank_changed))
	content.add_child(RaceUI.percent_slider("音乐音量", profile.music_volume, on_music_volume))
	if _practice:
		_overlay_button(content, DriftTutorial.HELP, "drift_help")
	_overlay_button(content, "返回", "pause")
	if not challenge:
		_overlay_button(content, "退出游戏", "quit")
	music.grab_focus()

func show_key_settings(profile: DriverProfile) -> void:
	clear_overlay()
	var editor := RaceKeyEditor.new()
	add_child(editor)
	editor.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	editor.setup(profile, true)
	editor.closed.connect(func() -> void: action.emit("pause"))
	overlay = editor

func show_keyboard_steering(profile: DriverProfile) -> void:
	clear_overlay()
	settings_open = true
	var editor := RaceSteeringEditor.new()
	add_child(editor)
	editor.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	editor.setup(profile, true)
	editor.closed.connect(func() -> void: action.emit("pause"))
	overlay = editor

func show_results(order: Array, id: int, host: bool, analyze := false, practice := false) -> void:
	if overlay:
		clear_overlay()
	var content := _overlay_base("比赛结果")
	for i in range(order.size()):
		var row: Dictionary = order[i]
		var line := RaceUI.box_horizontal(10)
		var card := RaceUI.surface(RaceUI.ACTIVE if row["id"] == id else RaceUI.FIELD, 6)
		content.add_child(card)
		card.add_child(line)
		var id_label := "%02d" % (i + 1) if row["time"] > 0.0 else "—"
		line.add_child(RaceUI.label(id_label, 22, RaceUI.AMBER, true))
		var name_label := RaceUI.label(row["name"], 17)
		name_label.clip_text = true
		name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		line.add_child(name_label)
		line.add_child(RaceUI.label(RaceUI.clock_label(row["time"]) if row["time"] > 0.0 else "未完赛", 18))
	if not order.is_empty():
		RaceUI.line(content)
	if analyze:
		_overlay_button(content, "分析本次", "analyze_last", true)
	var actions := RaceUI.flow(6)
	content.add_child(actions)
	if analyze:
		_overlay_button(actions, "导出我的记录", "export_last")
	if practice:
		_overlay_button(actions, "返回首页", "leave", not analyze)
	else:
		_overlay_button(actions, "返回房间" if host else "等待房主返回房间…", "room", host and not analyze).disabled = not host
		_overlay_button(actions, "退出房间", "leave")

func update_challenge(result: Dictionary, limit_seconds: int, feedback: String, upcoming := "") -> void:
	lap.text = "技巧挑战"
	place.text = "%d%%" % ChallengeScore.progress_percent(result)
	var elapsed_ms := int(result["elapsed_ms"])
	time.text = RaceUI.clock_label(elapsed_ms / 1000.0)
	var remaining := maxi(0, ceili(limit_seconds - elapsed_ms / 1000.0))
	best.text = "剩余  %02d:%02d" % [floori(remaining / 60.0), remaining % 60]
	_challenge_score.text = "%d 分  ·  %s" % [result["score"], result["grade"]]
	_challenge_targets.text = "铜 %d  银 %d  金 %d   环 %d/4" % [
		result["copper"], result["silver"], result["gold"], result["rings"]]
	_challenge_upcoming.text = upcoming
	_challenge_upcoming.visible = not upcoming.is_empty()
	if not feedback.is_empty():
		notice.text = feedback

func show_challenge_stop(result: Dictionary) -> void:
	clear_overlay()
	var content := _overlay_base("结束并结算")
	settings_open = true
	content.add_child(RaceUI.label("提前结束 · 完成 %d%% · 当前 %d 分" % [
		ChallengeScore.progress_percent(result), result["score"]], 18))
	_overlay_button(content, "确认结算", "challenge_confirm_stop", true)
	_overlay_button(content, "返回比赛菜单", "pause").grab_focus()

func show_challenge_result(course_name: String, result: Dictionary, new_best: bool) -> void:
	clear_overlay()
	var content := _overlay_base(course_name)
	ChallengeResult.fill(content, result, new_best)
	RaceUI.line(content)
	var actions := RaceUI.flow(8)
	content.add_child(actions)
	_overlay_button(actions, "再跑一次", "restart_race", true).grab_focus()
	_overlay_button(actions, "返回挑战列表", "challenge_tracks")

func _overlay_base(title: String) -> VBoxContainer:
	if touch:
		touch.hide()
	if _drift_help_button:
		_drift_help_button.hide()
	var layer := Control.new()
	layer.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(layer)
	layer.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	var curtain := ColorRect.new()
	curtain.color = Color(0.05, 0.045, 0.075, 0.72)
	layer.add_child(curtain)
	curtain.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	var center := CenterContainer.new()
	layer.add_child(center)
	center.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var panel := RaceUI.surface(Color(0.10, 0.095, 0.13, 0.96), 18)
	panel.custom_minimum_size.x = 490
	center.add_child(panel)
	var content := RaceUI.box_vertical(8)
	panel.add_child(content)
	content.add_child(RaceUI.label(title, 28))
	RaceUI.line(content)
	overlay = layer
	return content

func _overlay_button(content: Container, text: String, event: String, primary := false) -> Button:
	var item := RaceUI.button(text, primary, 41)
	item.add_theme_font_size_override("font_size", 16)
	if content is GridContainer:
		item.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	content.add_child(item)
	item.pressed.connect(func() -> void: action.emit(event))
	return item

func clear_overlay() -> void:
	settings_open = false
	if touch:
		touch.show()
	if _drift_help_button:
		_drift_help_button.show()
	if overlay:
		remove_child(overlay)
		overlay.queue_free()
		overlay = null
