class_name ReplayPlayer
extends Node3D
## Shared 3D replay player (spec §5). One clock drives every track.
## - segment passages: each track's own A crossing is clock zero; finished
##   cars hold at B until the last one arrives, then playback pauses.
## - whole laps: clocks align at each lap's formal start anchor.
## - one race (incl. merged drivers): the shared race timeline; the follow
##   target can switch between drivers on the same clock.
## Missing coverage hides that car only; if every car is in a gap, playback
## pauses and offers 跳到下一段.

signal closed

const COLORS := [Color("#ef634a"), Color("#80e2fc"), Color("#ffc680"),
	Color("#8fceb0"), Color("#c9a0ff"), Color("#f2f2f2")]
const SPEEDS := [0.25, 0.5, 1.0, 2.0]
const STEP_US := 16667

## Cross-lap chains try each recording in time order; a reader that does not
## cover the requested time reports a gap instead of holding its last frame.
static func pose_in_chain(chains: Array, t_us: int) -> Dictionary:
	for reader in chains:
		var pose := (reader as PlaybackTrack).pose_at(t_us)
		if bool(pose.get("ok", false)):
			return pose
	return {"ok": false, "gap": true, "t_us": t_us}

var _store: ReplayStore
var _profile: DriverProfile
var _settings: ReplaySettings
var _spec: Dictionary = {}
var _movie_options: Dictionary = {}
var _movie_frame := 0
var _video_job: ReplayVideoExport
var _tracks: Array = []  # {label, color, chains:[PlaybackTrack], rig, dummy, origin_us, end_us, finished, visible_on}
var _track_node: Node3D
var _camera: Camera3D
var _clock_us := 0.0
var _clock_min := 0.0
var _clock_max := 1.0
var _playing := false:
	set(value):
		_playing = value
		_sync_music()
var _speed_idx := 2
var _cam_top := false
var _follow_idx := 0
var _boundaries: Array = []  # clock us values for 跳圈界
var _rolls: Array = []
var _cam_btn: Button
var _envs: Array = []

var _layer: CanvasLayer
var _back_button: Button
var _title: Label
var _status: Label
var _time_label: Label
var _slider: HSlider
var _play_btn: Button
var _legend: VBoxContainer
var _legend_scroll: ScrollContainer
var _follow_picker: OptionButton
var _speed_picker: OptionButton
var _music_button: Button
var _video_button: Button
var _music: AudioStreamPlayer
var _data_toggle: Button
var _data_panel: Control
var _plot_panel: Control
var _jump_row: HBoxContainer
var _next_gap_btn: Button
var _syncing_slider := false
var _open := false
var _build_queued := false
var _previous_camera: Camera3D
var _steer_meter: InputMeter
var _throttle_meter: InputMeter
var _brake_meter: InputMeter
var _nitro_label: Label
var _chip_labels: Dictionary = {}
var _input_plot: InputPlot
var _input_samples: Array = []

func _ready() -> void:
	_layer = CanvasLayer.new()
	_layer.layer = 5
	add_child(_layer)
	_music = AudioStreamPlayer.new()
	add_child(_music)
	_build_ui()
	_layer.visible = false
	hide()

func _build_ui() -> void:
	var root := _layer.get_node_or_null("UI")
	if root:
		return
	var ui := Control.new()
	ui.name = "UI"
	ui.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_layer.add_child(ui)
	RaceUI.fit_android_safe_area(ui)
	if OS.has_feature("android"):
		get_viewport().size_changed.connect(RaceUI.fit_android_safe_area.bind(ui))
	var chrome := Color(0.09, 0.085, 0.12, 0.92)
	var header := RaceUI.surface(chrome, 6)
	ui.add_child(header)
	RaceUI.anchors(header, Rect2(0, 0, 1, 0), Vector4(14, 14, -14, 66))
	var top := RaceUI.box_horizontal(8)
	header.add_child(top)
	_back_button = RaceUI.tab("← 返回分析")
	_back_button.pressed.connect(close)
	top.add_child(_back_button)
	_title = RaceUI.label("", 20)
	_title.clip_text = true
	_title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(_title)
	_status = RaceUI.label("", 15, RaceUI.AMBER)
	top.add_child(_status)
	_follow_picker = RaceUI.picker("跟随车手", 190)
	_follow_picker.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_follow_picker.item_selected.connect(func(i: int) -> void:
		_follow_idx = i
		_update_follow_tooltip()
		_rebuild_input_plot()
		_apply_clock(true))
	_follow_picker.hide()
	top.add_child(_follow_picker)
	_cam_btn = RaceUI.tab("俯视")
	RaceUI.style_toggle(_cam_btn)
	_cam_btn.toggled.connect(_set_cam_top)
	top.add_child(_cam_btn)
	_music_button = RaceUI.tab("背景音乐")
	RaceUI.style_toggle(_music_button)
	_music_button.tooltip_text = "播放当前赛道的背景音乐"
	_music_button.toggled.connect(func(on: bool) -> void:
		if _settings:
			_settings.replay_music_enabled = on
			_settings.save_local()
		_sync_music())
	_music_button.hide()
	top.add_child(_music_button)
	_video_button = RaceUI.tab("导出 MP4")
	_video_button.pressed.connect(_choose_video_file)
	_video_button.hide()
	top.add_child(_video_button)
	_data_toggle = RaceUI.tab("驾驶操作")
	RaceUI.style_toggle(_data_toggle)
	_data_toggle.tooltip_text = "显示转向、油门、刹车和操作曲线"
	_data_toggle.toggled.connect(_show_driving_data)
	top.add_child(_data_toggle)
	_data_panel = RaceUI.surface(chrome, 12)
	ui.add_child(_data_panel)
	RaceUI.anchors(_data_panel, Rect2(), Vector4(14, 76, 284, 76))
	var card := RaceUI.box_vertical(5)
	_data_panel.add_child(card)
	card.add_child(RaceUI.label("驾驶操作", 18))
	_steer_meter = InputMeter.new()
	_steer_meter.caption = "转向"
	_steer_meter.centered = true
	_steer_meter.color = RaceUI.AMBER
	card.add_child(_steer_meter)
	_throttle_meter = InputMeter.new()
	_throttle_meter.caption = "油门"
	_throttle_meter.color = Color("#7fd6a4")
	card.add_child(_throttle_meter)
	_brake_meter = InputMeter.new()
	_brake_meter.caption = "刹车"
	_brake_meter.color = RaceUI.HOT
	card.add_child(_brake_meter)
	_nitro_label = RaceUI.label("氮气：未按", 15, RaceUI.MUTED)
	card.add_child(_nitro_label)
	var chips := GridContainer.new()
	chips.columns = 4
	chips.add_theme_constant_override("h_separation", 6)
	chips.add_theme_constant_override("v_separation", 2)
	card.add_child(chips)
	for item in [["handbrake", "手刹"], ["reverse", "倒车"], ["reset", "复位"],
			["lamps", "大灯"], ["drift", "漂移"], ["flying", "腾空"],
			["wings", "尾翼"], ["suction", "吸附"]]:
		var chip := RaceUI.label("○ " + str(item[1]), 14, RaceUI.MUTED)
		chip.set_meta("caption", str(item[1]))
		chips.add_child(chip)
		_chip_labels[str(item[0])] = chip
	_legend_scroll = ScrollContainer.new()
	_legend_scroll.custom_minimum_size.y = 96
	_legend_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_legend_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	card.add_child(_legend_scroll)
	_legend = RaceUI.box_vertical(2)
	_legend.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_legend_scroll.add_child(_legend)
	_plot_panel = RaceUI.surface(chrome, 6)
	ui.add_child(_plot_panel)
	RaceUI.anchors(_plot_panel, Rect2(0, 1, 1, 0), Vector4(14, -191, -14, -112))
	_input_plot = InputPlot.new()
	_input_plot.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_plot_panel.add_child(_input_plot)
	var dock := RaceUI.surface(chrome, 8)
	ui.add_child(dock)
	RaceUI.anchors(dock, Rect2(0, 1, 1, 0), Vector4(14, -104, -14, -14))
	var bottom := RaceUI.box_vertical(3)
	dock.add_child(bottom)
	_slider = HSlider.new()
	_slider.min_value = 0.0
	_slider.max_value = 1000000.0
	_slider.step = 1000.0
	_slider.custom_minimum_size.y = 24
	_slider.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	var rail := RaceUI.flat(RaceUI.EDGE, Color.TRANSPARENT, 4)
	rail.content_margin_top = 3
	rail.content_margin_bottom = 3
	var played := rail.duplicate() as StyleBoxFlat
	played.bg_color = RaceUI.AMBER
	_slider.add_theme_stylebox_override("slider", rail)
	_slider.add_theme_stylebox_override("grabber_area", played)
	_slider.add_theme_stylebox_override("grabber_area_highlight", played)
	_slider.value_changed.connect(func(v: float) -> void:
		if _syncing_slider:
			return
		_clock_us = v
		_playing = false
		_play_btn.text = "▶ 播放"
		_apply_clock())
	bottom.add_child(_slider)
	var row := RaceUI.box_horizontal(6)
	bottom.add_child(row)
	_play_btn = RaceUI.button("⏸ 暂停", true, 40)
	_play_btn.add_theme_font_size_override("font_size", 16)
	_play_btn.custom_minimum_size.x = 88
	_play_btn.pressed.connect(_toggle_play)
	row.add_child(_play_btn)
	var step_back := RaceUI.tab("−1 帧")
	step_back.pressed.connect(func() -> void: _step(-1))
	row.add_child(step_back)
	var step_fwd := RaceUI.tab("+1 帧")
	step_fwd.pressed.connect(func() -> void: _step(1))
	row.add_child(step_fwd)
	_jump_row = RaceUI.box_horizontal(4)
	row.add_child(_jump_row)
	_next_gap_btn = RaceUI.tab("跳到下一段")
	_next_gap_btn.pressed.connect(_jump_next_gap)
	_next_gap_btn.hide()
	row.add_child(_next_gap_btn)
	RaceUI.space(row, 0, true, true)
	_time_label = RaceUI.label("0.000 s", 26, RaceUI.TEXT, true)
	row.add_child(_time_label)
	_speed_picker = RaceUI.picker("播放速度", 94)
	for speed: float in SPEEDS:
		_speed_picker.add_item(str(speed).trim_suffix(".0") + "×")
	_speed_picker.item_selected.connect(_set_speed)
	row.add_child(_speed_picker)
	_show_driving_data(false)

func _show_driving_data(visible_data: bool) -> void:
	_data_panel.visible = visible_data
	_plot_panel.visible = visible_data

func open(store: ReplayStore, profile: DriverProfile, spec: Dictionary,
		settings: ReplaySettings = null, movie: Dictionary = {}) -> void:
	if not _open:
		_previous_camera = get_viewport().get_camera_3d()
	_clear_scene()
	_store = store
	_profile = profile
	_settings = settings
	_spec = spec
	_movie_options = movie
	_movie_frame = 0
	_open = true
	show()
	_layer.visible = movie.is_empty()
	_back_button.grab_focus()
	_cam_top = false
	_set_speed(2)
	_follow_picker.hide()
	_music_button.set_pressed_no_signal(settings.replay_music_enabled if settings else profile == null or profile.music_enabled)
	_data_toggle.set_pressed_no_signal(false)
	_show_driving_data(false)
	if _cam_btn:
		_cam_btn.set_pressed_no_signal(false)
	_title.text = "正在准备回放…"
	_title.tooltip_text = ""
	_status.text = ""
	_next_gap_btn.hide()
	_input_samples.clear()
	_rebuild_input_plot()
	_rebuild_legend()
	_play_btn.text = "播放"
	_playing = false
	if not movie.is_empty():
		_build()
	elif not _build_queued:
		_build_queued = true
		_build.call_deferred()

func _set_title(text: String) -> void:
	_title.text = text
	_title.tooltip_text = text

func _update_follow_tooltip() -> void:
	if _follow_picker == null:
		return
	if _follow_picker.selected >= 0 and _follow_picker.selected < _follow_picker.item_count:
		_follow_picker.tooltip_text = _follow_picker.get_item_text(_follow_picker.selected)
	else:
		_follow_picker.tooltip_text = ""

func close() -> void:
	if not _open:
		return
	_clock_min = 0.0
	_clock_max = 0.0
	_open = false
	_playing = false
	_layer.visible = false
	hide()
	_clear_scene()
	if is_instance_valid(_previous_camera) and _previous_camera.is_inside_tree():
		_previous_camera.make_current()
	_previous_camera = null
	_store = null
	_profile = null
	_settings = null
	_spec = {}
	_movie_options = {}
	closed.emit()

func is_open() -> bool:
	return _open

func _set_cam_top(on: bool) -> void:
	_cam_top = on
	_apply_environment()
	_apply_clock(true)

func _apply_environment() -> void:
	for entry in _envs:
		var env: Environment = entry["env"]
		env.fog_enabled = false if _cam_top else bool(entry["fog"])

# ---- build ------------------------------------------------------------------

func _build() -> void:
	_build_queued = false
	if not _open:
		return
	var mode := str(_spec.get("mode", "lap"))
	var track_id := str(_spec.get("track_id", ""))
	var layout_rev := int(_spec.get("layout_revision", 1))
	var course := TrackCatalog.find_track(track_id)
	var use_3d := course != null and course.layout_revision == layout_rev \
		and DisplayServer.get_name() != "headless"
	match mode:
		"segment":
			_build_segment()
		"race_multi":
			_build_race_multi()
		"laps_multi":
			_build_laps_multi()
		_:
			_build_single()
	if _tracks.is_empty():
		_set_title(str(_spec.get("title", "回放")))
		_status.text = "没有可回放的轨迹"
		return
	if course and course.music:
		var soundtrack := course.music.duplicate() as AudioStreamOggVorbis
		soundtrack.loop = true
		soundtrack.loop_offset = 0.0
		_music.stream = soundtrack
		_music.volume_linear = db_to_linear(RaceSound.MUSIC_MAX_DB) * (_profile.music_volume if _profile else DriverProfile.MUSIC_VOLUME_DEFAULT)
		_music_button.show()
	if use_3d:
		_track_node = course.course.instantiate() as Node3D
		add_child(_track_node)
		if _track_node.has_method("build_visuals"):
			_track_node.call("build_visuals", _profile.quality if _profile else 0)
		for node in _track_node.find_children("*", "WorldEnvironment", true, false):
			var world_env := node as WorldEnvironment
			if world_env and world_env.environment:
				var env := world_env.environment.duplicate() as Environment
				world_env.environment = env
				_envs.append({"env": env, "fog": env.fog_enabled})
		_apply_environment()
	else:
		_build_fallback_ground()
		_cam_top = true
	for i in _tracks.size():
		var entry: Dictionary = _tracks[i]
		_spawn_car(entry, use_3d)
		_rolls.append(0.0)
	_camera = Camera3D.new()
	_camera.current = true
	_camera.fov = 65.0
	_camera.near = 0.16
	_camera.far = 4000.0
	add_child(_camera)
	var default_follow := 0
	for i in _tracks.size():
		if bool((_tracks[i] as Dictionary).get("is_local", false)):
			default_follow = i
			break
	_follow_idx = default_follow
	if not _movie_options.is_empty():
		_follow_idx = clampi(int(_movie_options.get("follow", 0)), 0, _tracks.size() - 1)
		_cam_top = bool(_movie_options.get("top", false))
		_set_speed(clampi(int(_movie_options.get("speed", 2)), 0, SPEEDS.size() - 1))
		var visible_tracks: Array = _movie_options.get("visible", [])
		for i in mini(visible_tracks.size(), _tracks.size()):
			_tracks[i]["visible_on"] = bool(visible_tracks[i])
		_apply_environment()
	_follow_picker.clear()
	for entry in _tracks:
		_follow_picker.add_item(str(entry["label"]))
	_follow_picker.select(_follow_idx)
	_update_follow_tooltip()
	_follow_picker.visible = _tracks.size() > 1
	_legend_scroll.visible = _tracks.size() > 1
	_rebuild_jump_row()
	_rebuild_legend()
	_clock_us = _clock_min if not _movie_options.is_empty() else clampf(
		float(_spec.get("initial_clock_us", _clock_min)), _clock_min, _clock_max)
	_syncing_slider = true
	_slider.min_value = _clock_min
	_slider.max_value = _clock_max
	_slider.value = _clock_us
	_syncing_slider = false
	_set_title(str(_spec.get("title", "回放")))
	if _movie_options.is_empty():
		_rebuild_input_plot()
		_video_button.visible = OS.has_feature("pc") and DisplayServer.get_name() != "headless"
	_playing = true
	_play_btn.text = "⏸ 暂停"
	if _cam_btn:
		_cam_btn.set_pressed_no_signal(_cam_top)
	_apply_clock(true)

func _clear_scene() -> void:
	_video_job = null
	_video_button.text = "导出 MP4"
	_video_button.hide()
	_music.stop()
	_music.stream = null
	_music_button.hide()
	for child in get_children():
		if child != _layer and child != _music:
			remove_child(child)
			child.queue_free()
	_tracks.clear()
	_envs.clear()
	_boundaries.clear()
	_rolls.clear()
	_track_node = null
	_camera = null

func _choose_video_file() -> void:
	if _video_job:
		_video_job.cancel()
		_finish_video_export("已取消视频导出。")
		return
	var encoder := ReplayVideoExport.find_encoder()
	if encoder.is_empty():
		_video_notice("请将 FFmpeg 加入 PATH，或放在游戏程序旁边。")
		return
	var dialog := FileDialog.new()
	dialog.title = "导出回放视频"
	dialog.file_mode = FileDialog.FILE_MODE_SAVE_FILE
	dialog.access = FileDialog.ACCESS_FILESYSTEM
	dialog.filters = PackedStringArray(["*.mp4 ; MP4 视频"])
	dialog.current_file = "DuskRidge-Replay.mp4"
	dialog.file_selected.connect(func(path: String) -> void:
		dialog.queue_free()
		_start_video_export(path, encoder))
	dialog.canceled.connect(dialog.queue_free)
	add_child(dialog)
	dialog.popup_centered_ratio(0.65)

func _start_video_export(path: String, encoder: String) -> void:
	if _video_job or _tracks.is_empty():
		return
	var frames := maxi(1, ceili((_clock_max - _clock_min) * ReplayVideoExport.FPS / (1000000.0 * SPEEDS[_speed_idx])))
	var request := {
		"spec": _spec,
		"store": ProjectSettings.globalize_path(_store.root_path()),
		"quality": _profile.quality if _profile else 0,
		"volume": AudioServer.get_bus_volume_linear(0) if not AudioServer.is_bus_mute(0) else 0.0,
		"music_volume": _profile.music_volume if _profile else DriverProfile.MUSIC_VOLUME_DEFAULT,
		"music": _music_button.button_pressed,
		"movie": {
			"speed": _speed_idx, "follow": _follow_idx, "top": _cam_top,
			"visible": _tracks.map(func(track: Dictionary) -> bool: return bool(track.get("visible_on", true))),
		},
	}
	_video_job = ReplayVideoExport.new()
	add_child(_video_job)
	_video_job.finished.connect(_finish_video_export)
	_video_job.encoding.connect(func() -> void: _video_button.tooltip_text = "正在编码 MP4")
	var error := _video_job.start(path, request, frames, encoder)
	if not error.is_empty():
		_finish_video_export(error)
		return
	_playing = false
	_play_btn.text = "▶ 播放"
	_video_button.text = "取消导出"
	_video_button.tooltip_text = "正在渲染回放"

func _finish_video_export(error: String) -> void:
	if _video_job:
		_video_job.queue_free()
		_video_job = null
	_video_button.text = "导出 MP4"
	_video_button.tooltip_text = ""
	_video_notice("MP4 视频已保存。" if error.is_empty() else error)

func _video_notice(text: String) -> void:
	var dialog := AcceptDialog.new()
	dialog.title = "导出回放视频"
	dialog.dialog_text = text
	dialog.confirmed.connect(dialog.queue_free)
	dialog.canceled.connect(dialog.queue_free)
	add_child(dialog)
	dialog.popup_centered()

func _sync_music() -> void:
	if _music == null or _music.stream == null:
		return
	if not _open or not _music_button.button_pressed:
		_music.stop()
	elif _music.has_stream_playback():
		_music.stream_paused = not _playing
	elif _playing:
		_music.stream_paused = false
		_music.play()

func _build_fallback_ground() -> void:
	_track_node = Node3D.new()
	add_child(_track_node)
	var plane := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(4000, 4000)
	plane.mesh = pm
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color("#2c3a34")
	plane.material_override = mat
	_track_node.add_child(plane)
	var light := DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-50, -30, 0)
	light.light_energy = 1.2
	_track_node.add_child(light)
	# Route ribbon from the first track's stored polyline.
	if not _tracks.is_empty():
		var chains: Array = _tracks[0]["chains"]
		var rec: Dictionary = (chains[0] as PlaybackTrack).recording
		_build_ribbon(rec.get("route_polyline", []))

func _build_ribbon(poly: Array) -> void:
	if poly.size() < 2:
		return
	var verts := PackedVector3Array()
	var indices := PackedInt32Array()
	var half_width := 1.2
	for i in range(poly.size() - 1):
		var pa: Variant = poly[i]
		var pb: Variant = poly[i + 1]
		if not (pa is Array and pb is Array and (pa as Array).size() >= 2 \
				and (pb as Array).size() >= 2):
			continue
		var a := Vector2(float((pa as Array)[0]), float((pa as Array)[1]))
		var b := Vector2(float((pb as Array)[0]), float((pb as Array)[1]))
		var dir := b - a
		if dir.length_squared() < 0.0001:
			continue
		dir = dir.normalized()
		var n := Vector2(-dir.y, dir.x) * half_width
		var base := verts.size()
		verts.append(Vector3(a.x + n.x, 0.08, a.y + n.y))
		verts.append(Vector3(a.x - n.x, 0.08, a.y - n.y))
		verts.append(Vector3(b.x + n.x, 0.08, b.y + n.y))
		verts.append(Vector3(b.x - n.x, 0.08, b.y - n.y))
		indices.append_array(PackedInt32Array([base, base + 1, base + 2,
			base + 1, base + 3, base + 2]))
	if verts.is_empty():
		return
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var ribbon := MeshInstance3D.new()
	ribbon.mesh = mesh
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color("#c8aeb8")
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	ribbon.material_override = mat
	_track_node.add_child(ribbon)

func _chain(recording_ids: Array) -> Array:
	var out: Array = []
	for rid in recording_ids:
		out.append(PlaybackTrack.new(_store, str(rid)))
	return out

func _car_label(car_id: String) -> String:
	if CarCatalog.has_car(car_id):
		var car := CarCatalog.get_car(car_id)
		return car.display_name_local if not car.display_name_local.is_empty() else car.display_name
	return car_id

func _build_single() -> void:
	var rec_id := str(_spec.get("recording_id", ""))
	var rec := _store.recording(rec_id)
	var lap_id := str(_spec.get("lap_id", ""))
	if rec.is_empty():
		return
	var chain := _chain([rec_id])
	var track := chain[0] as PlaybackTrack
	var origin := 0
	var cmin := 0.0
	var cmax := float(track.end_us())
	var label := "回放"
	if rec_id != "" and not lap_id.is_empty():
		var lap := _store.lap(lap_id)
		if lap.is_empty() or str(lap.get("recording_id", "")) != rec_id \
				or bool(lap.get("trace_deleted", false)):
			return
		origin = int(lap.get("lap_start_us", 0))
		cmin = float(track.start_us() - origin) if bool(lap.get("has_prefix", false)) else 0.0
		cmax = float(int(lap.get("lap_end_us", 0)) - origin)
		label = _store.lap_title(lap)
		if bool(lap.get("is_start_lap", false)):
			label += " · 起步圈"
	elif str(_spec.get("mode", "")) == "race":
		label = _store.recording_title(rec, "整场 · " + str(rec.get("driver_name", "")))
		for lap in _store.laps_of_recording(rec_id):
			_boundaries.append(float(int(lap.get("lap_start_us", 0))))
	_tracks.append({"label": label, "color": COLORS[0], "chains": chain,
		"origin_us": origin, "end_us": cmax, "finished": false, "visible_on": true,
		"car_id": str(rec.get("car_id", "")), "hold_us": -1, "is_local": true})
	_clock_min = cmin
	_clock_max = maxf(cmin, cmax)

func _build_segment() -> void:
	var passages: Array = _spec.get("passages", [])
	_clock_min = -2000000.0
	_clock_max = 0.0
	for i in passages.size():
		var p: Dictionary = passages[i]
		var chain := _chain(p.get("recording_ids", []))
		var end_us := int(p["duration_us"])
		var laps: Array = p.get("lap_numbers", [])
		var passage_name := _store.passage_display_name(p)
		var label := passage_name if not passage_name.is_empty() \
			else ("第 %d 圈" % (int(laps[0]) + 1) if not laps.is_empty() else "通过")
		label += " · " + _car_label(str(p.get("car_id", "")))
		var local := false
		for rid in p.get("recording_ids", []):
			if bool(_store.recording(str(rid)).get("driver_is_local", false)):
				local = true
				break
		_tracks.append({"label": label, "color": COLORS[i % COLORS.size()],
			"chains": chain, "origin_us": int(p["t_a_us"]), "end_us": float(end_us),
			"finished": false, "visible_on": true, "car_id": str(p.get("car_id", "")),
			"hold_us": int(p["t_b_us"]), "is_local": local})
		_clock_max = maxf(_clock_max, float(end_us))
	_boundaries = [0.0, _clock_max]

func _build_race_multi() -> void:
	var race_id := str(_spec.get("race_id", ""))
	_clock_min = 0.0
	_clock_max = 0.0
	var recs := _store.recordings_for_race(race_id)
	var want_track := str(_spec.get("track_id", ""))
	var want_layout := int(_spec.get("layout_revision", -1))
	var want_base := str(_spec.get("time_base", ""))
	var filtered: Array = []
	var seats := {}
	for rec in recs:
		if ReplayPackage.is_conflict_copy(rec):
			continue
		if not want_track.is_empty() and str(rec.get("track_id", "")) != want_track:
			continue
		if want_layout >= 0 and int(rec.get("layout_revision", 1)) != want_layout:
			continue
		if not want_base.is_empty() and str(rec.get("time_base", "")) != want_base:
			continue
		var slot := int(rec.get("participant_slot", 0))
		var current: Dictionary = seats.get(slot, {})
		if current.is_empty() or (bool(rec.get("driver_is_local", false)) \
				and not bool(current.get("driver_is_local", false))):
			seats[slot] = rec
	filtered = seats.values()
	recs = filtered
	recs.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return int(a.get("participant_slot", 0)) < int(b.get("participant_slot", 0)))
	for i in recs.size():
		var rec: Dictionary = recs[i]
		var chain := _chain([str(rec["recording_id"])])
		var track := chain[0] as PlaybackTrack
		_clock_max = maxf(_clock_max, float(track.end_us()))
		_tracks.append({"label": "%s · %s" % [str(rec.get("driver_name", "车手")),
				_car_label(str(rec.get("car_id", "")))],
			"color": COLORS[i % COLORS.size()], "chains": chain, "origin_us": 0,
			"end_us": float(track.end_us()), "finished": false, "visible_on": true,
			"car_id": str(rec.get("car_id", "")), "hold_us": -1,
			"is_local": bool(rec.get("driver_is_local", false))})
		for lap in _store.laps_of_recording(str(rec["recording_id"])):
			_boundaries.append(float(int(lap.get("lap_start_us", 0))))

func _build_laps_multi() -> void:
	var lap_ids: Array = _spec.get("lap_ids", [])
	_clock_min = 0.0
	_clock_max = 0.0
	for i in lap_ids.size():
		var lap := _store.lap(str(lap_ids[i]))
		if lap.is_empty() or bool(lap.get("trace_deleted", false)):
			continue
		var chain := _chain([str(lap["recording_id"])])
		var origin := int(lap.get("lap_start_us", 0))
		var dur := float(int(lap.get("lap_end_us", 0)) - origin)
		_clock_max = maxf(_clock_max, dur)
		_tracks.append({"label": _store.lap_title(lap),
			"color": COLORS[i % COLORS.size()], "chains": chain, "origin_us": origin,
			"end_us": dur, "finished": false, "visible_on": true,
			"car_id": str(_store.recording(str(lap["recording_id"])).get("car_id", "")),
			"hold_us": -1, "is_local": true})

func _spawn_car(entry: Dictionary, use_3d: bool) -> void:
	var car_id := str(entry.get("car_id", ""))
	var rig: Node3D
	if use_3d and CarCatalog.has_car(car_id):
		var visual := RoadCarVisual.new()
		add_child(visual)
		visual.configure(CarCatalog.get_car(car_id), entry["color"] as Color, true, false, false)
		rig = visual
	else:
		rig = Node3D.new()
		add_child(rig)
		var body := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(1.8, 0.55, 4.4)
		body.mesh = bm
		var mat := StandardMaterial3D.new()
		mat.albedo_color = entry["color"]
		body.material_override = mat
		body.position.y = 0.55
		rig.add_child(body)
		var cabin := MeshInstance3D.new()
		var cm := BoxMesh.new()
		cm.size = Vector3(1.6, 0.5, 2.0)
		cabin.mesh = cm
		cabin.material_override = mat
		cabin.position = Vector3(0, 1.0, 0.3)
		rig.add_child(cabin)
	entry["rig"] = rig

func _rebuild_jump_row() -> void:
	for child in _jump_row.get_children():
		_jump_row.remove_child(child)
		child.queue_free()
	var mode := str(_spec.get("mode", "lap"))
	if mode == "segment":
		var ja := RaceUI.tab("跳 A")
		ja.pressed.connect(func() -> void: _seek(0.0))
		_jump_row.add_child(ja)
		var jb := RaceUI.tab("跳 B")
		jb.pressed.connect(func() -> void: _seek(_clock_max))
		_jump_row.add_child(jb)
	elif not _boundaries.is_empty():
		var jb2 := RaceUI.tab("下一圈界")
		jb2.pressed.connect(_jump_next_boundary)
		_jump_row.add_child(jb2)

func _rebuild_legend() -> void:
	for child in _legend.get_children():
		_legend.remove_child(child)
		child.queue_free()
	for i in _tracks.size():
		var entry: Dictionary = _tracks[i]
		var chip := RaceUI.box_horizontal(5)
		var dot := ColorRect.new()
		dot.color = entry["color"]
		dot.custom_minimum_size = Vector2(12, 12)
		chip.add_child(dot)
		var lbl := RaceUI.label(str(entry["label"]), 16)
		lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		lbl.clip_text = true
		lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		lbl.tooltip_text = str(entry["label"])
		chip.add_child(lbl)
		var status := RaceUI.label("", 15, RaceUI.AMBER)
		status.name = "Status"
		status.clip_text = true
		status.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		chip.add_child(status)
		var eye := RaceUI.button("◉", false, 32)
		var idx := i
		eye.pressed.connect(func() -> void:
			_tracks[idx]["visible_on"] = not bool(_tracks[idx].get("visible_on", true))
			eye.text = "◉" if bool(_tracks[idx]["visible_on"]) else "○"
			_apply_clock())
		chip.add_child(eye)
		_legend.add_child(chip)

func _collect_input_samples(entry: Dictionary) -> Array:
	var origin := int(entry.get("origin_us", 0))
	var hold := int(entry.get("hold_us", -1))
	var out: Array = []
	for reader in entry.get("chains", []):
		var frames: Array = (reader as PlaybackTrack).all_frames()
		var stride := maxi(1, int(ceil(float(frames.size()) / 900.0)))
		for idx in range(0, frames.size(), stride):
			var f: Dictionary = frames[idx]
			var tick_us := ReplayChunkCodec.tick_to_us(int(f.get("tick", 0)))
			if hold >= 0 and tick_us > hold:
				continue
			var t := float(tick_us - origin)
			if t < _clock_min - 5000.0 or t > _clock_max + 5000.0:
				continue
			var status := int(f.get("status", 0))
			out.append({"t": t, "steer": float(f.get("steer", 0.0)),
				"thr": float(f.get("thr", 0.0)), "brk": float(f.get("brk", 0.0)),
				"nitro": bool(status & RecordingSession.STATUS_NITRO)})
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return float(a["t"]) < float(b["t"]))
	return out

func _rebuild_input_plot() -> void:
	if _input_plot == null:
		return
	if _tracks.is_empty():
		_input_plot.set_data([], _clock_min, _clock_max, _clock_us)
		return
	var idx := clampi(_follow_idx, 0, _tracks.size() - 1)
	_input_samples = _collect_input_samples(_tracks[idx])
	_input_plot.set_data(_input_samples, _clock_min, _clock_max, _clock_us)

func _update_input_panel(pose: Dictionary, entry: Dictionary) -> void:
	if _steer_meter == null:
		return
	if pose.is_empty() or not bool(pose.get("ok", false)):
		_steer_meter.set_value(0.0, "无画面")
		_throttle_meter.set_value(0.0, "—")
		_brake_meter.set_value(0.0, "—")
		_nitro_label.text = "氮气：—"
		_nitro_label.add_theme_color_override("font_color", RaceUI.MUTED)
		_update_input_chips({})
		return
	var steer := float(pose.get("steer", 0.0))
	var thr := float(pose.get("thr", 0.0))
	var brk := float(pose.get("brk", 0.0))
	var status := int(pose.get("status", 0))
	var appear := int(pose.get("appear", 0))
	var car_id := str(entry.get("car_id", ""))
	var lock := 0.54
	if CarCatalog.has_car(car_id):
		lock = CarCatalog.get_car(car_id).steer_lock
	var degrees := steer * lock * 180.0 / PI
	_steer_meter.set_value(steer, "%+d%% · %+d°" % [int(round(steer * 100.0)), int(round(degrees))])
	_throttle_meter.set_value(thr, "%d%%" % int(round(thr * 100.0)))
	_brake_meter.set_value(brk, "%d%%" % int(round(brk * 100.0)))
	var nitro := bool(status & RecordingSession.STATUS_NITRO)
	var boost := bool(appear & 4)
	_nitro_label.text = "氮气：%s%s" % ["按住" if nitro else "未按",
		" · 推进中" if boost else ""]
	_nitro_label.add_theme_color_override("font_color",
		RaceUI.ICE if nitro or boost else RaceUI.MUTED)
	_update_input_chips({
		"handbrake": bool(status & RecordingSession.STATUS_HANDBRAKE),
		"reverse": bool(status & RecordingSession.STATUS_REVERSE),
		"reset": bool(status & RecordingSession.STATUS_RESET),
		"lamps": bool(status & RecordingSession.STATUS_LAMPS) or bool(appear & 1),
		"drift": bool(status & RecordingSession.STATUS_DRIFT),
		"flying": bool(status & RecordingSession.STATUS_FLYING),
		"wings": bool(appear & 8),
		"suction": bool(appear & 16),
	})

func _update_input_chips(active: Dictionary) -> void:
	for key in _chip_labels:
		var chip: Label = _chip_labels[key]
		var on := bool(active.get(key, false))
		chip.text = ("● " if on else "○ ") + str(chip.get_meta("caption", ""))
		chip.add_theme_color_override("font_color", RaceUI.AMBER if on else RaceUI.MUTED)

# ---- transport --------------------------------------------------------------

func _toggle_play() -> void:
	if _tracks.is_empty():
		return
	if _playing:
		_playing = false
		_play_btn.text = "▶ 播放"
	else:
		if _clock_us >= _clock_max - 1.0:
			_clock_us = _clock_min
		_playing = true
		_play_btn.text = "⏸ 暂停"

func _set_speed(idx: int) -> void:
	_speed_idx = idx
	_speed_picker.select(idx)

func _step(dir: int) -> void:
	_playing = false
	_play_btn.text = "▶ 播放"
	_clock_us = clampf(_clock_us + float(dir * STEP_US), _clock_min, _clock_max)
	_apply_clock()

func _seek(us: float) -> void:
	_clock_us = clampf(us, _clock_min, _clock_max)
	_apply_clock()

func _jump_next_boundary() -> void:
	for b in _boundaries:
		if float(b) > _clock_us + 1000.0:
			_seek(float(b))
			return
	_seek(_clock_max)

func _jump_next_gap() -> void:
	var next := _next_playable_clock()
	if next < INF:
		_seek(next)

func _next_playable_clock() -> float:
	var best := INF
	for entry in _tracks:
		if not bool(entry.get("visible_on", true)):
			continue
		var chain: Array = entry["chains"]
		var origin := int(entry["origin_us"])
		var target := origin + floori(_clock_us) + 1
		var hold := int(entry.get("hold_us", -1))
		for reader in chain:
			var nxt := (reader as PlaybackTrack).next_covered_us(target)
			if nxt < 0 or (hold >= 0 and nxt > hold):
				continue
			var clock := float(nxt - origin)
			if clock <= _clock_max:
				best = minf(best, clock)
	return best

func _process(delta: float) -> void:
	if not _open or _tracks.is_empty():
		return
	if not _movie_options.is_empty():
		_clock_us = minf(_clock_max, _clock_min + _movie_frame * 1000000.0 * SPEEDS[_speed_idx] / ReplayVideoExport.FPS)
		_movie_frame += 1
		_apply_clock()
		return
	if _playing:
		_clock_us += delta * 1000000.0 * SPEEDS[_speed_idx]
		if _clock_us >= _clock_max:
			_clock_us = _clock_max
			_playing = false
			_play_btn.text = "▶ 播放"
		_apply_clock()

func _apply_clock(snap_camera := false) -> void:
	if _tracks.is_empty():
		return
	var shown_tracks := 0
	var covered_tracks := 0
	for i in _tracks.size():
		var entry: Dictionary = _tracks[i]
		var rig: Node3D = entry.get("rig")
		if rig == null:
			continue
		var chains: Array = entry["chains"]
		var read_us := int(entry["origin_us"]) + int(round(_clock_us))
		var hold := int(entry.get("hold_us", -1))
		var finished := false
		if hold >= 0 and read_us >= hold:
			read_us = hold
			finished = true
		var pose: Dictionary = pose_in_chain(chains, read_us)
		entry["finished"] = finished
		entry["last_pose"] = pose
		var legend := _legend.get_child(i) if i < _legend.get_child_count() else null
		var status_label: Label = legend.get_node_or_null("Status") if legend else null
		var shown := bool(entry.get("visible_on", true))
		if shown:
			shown_tracks += 1
		if bool(pose.get("ok", false)) and shown:
			rig.visible = true
			rig.position = pose["pos"]
			rig.basis = pose["basis"]
			_apply_visual_state(i, entry, pose, rig, _playing)
			covered_tracks += 1
			if status_label:
				status_label.text = "已到 B · %.3f s" % (float(entry["end_us"]) / 1000000.0) if finished else ""
		else:
			rig.visible = false
			if status_label:
				status_label.text = "暂无画面" if not finished else ""
	var target_idx := clampi(_follow_idx, 0, maxi(_tracks.size() - 1, 0))
	if not _tracks.is_empty():
		var target_entry: Dictionary = _tracks[target_idx]
		_update_input_panel(target_entry.get("last_pose", {}), target_entry)
	if _input_plot:
		_input_plot.playhead = _clock_us
		_input_plot.queue_redraw()
	_syncing_slider = true
	_slider.value = _clock_us
	_syncing_slider = false
	_time_label.text = _clock_text()
	# A missing pre-roll is allowed to advance silently until A (or until data
	# begins). Only an all-track gap at/after A stops the clock and offers a jump.
	if shown_tracks > 0 and covered_tracks == 0 and _clock_us >= 0.0:
		if _playing and _movie_options.is_empty():
			_playing = false
			_play_btn.text = "▶ 播放"
		_status.text = "当前段无画面"
		_next_gap_btn.disabled = _next_playable_clock() == INF
		_next_gap_btn.show()
	elif _clock_us <= _clock_min + 1.0 and str(_spec.get("mode", "")) == "segment":
		_status.text = "预卷中"
		_next_gap_btn.hide()
	else:
		_status.text = ""
		_next_gap_btn.hide()
	_update_camera(snap_camera or not _playing)

func _apply_visual_state(idx: int, entry: Dictionary, pose: Dictionary, rig: Node3D, _playing_now: bool) -> void:
	if rig is RoadCarVisual:
		var visual := rig as RoadCarVisual
		var speed := (pose["vel"] as Vector3).length()
		_rolls[idx] = wrapf(_rolls[idx] - speed * get_process_delta_time()
			/ maxf(visual.spec.wheel_radius, 0.05), -PI, PI)
		var spin := Basis(visual.spec.wheel_spin_axis.normalized(), _rolls[idx])
		for i in range(visual.wheels.size()):
			visual.wheels[i].basis = visual.wheel_rest[i] * spin
		var appear := int(pose.get("appear", 0))
		visual.apply_lights(bool(appear & 1), bool(appear & 2))
		visual.set_jets(bool(int(pose.get("status", 0)) & 4))

func _clock_text() -> String:
	if str(_spec.get("mode", "")) == "segment":
		var sign := "+" if _clock_us >= 0.0 else ""
		return "%s%.3f s" % [sign, _clock_us / 1000000.0]
	return RaceUI.clock_label(maxf(0.0, _clock_us) / 1000000.0)

func _update_camera(snap: bool) -> void:
	if _camera == null or _tracks.is_empty():
		return
	var target_idx := clampi(_follow_idx, 0, _tracks.size() - 1)
	var target: Dictionary = _tracks[target_idx]
	var rig: Node3D = target.get("rig")
	if _cam_top:
		var center := Vector3.ZERO
		var count := 0
		for entry in _tracks:
			var r: Node3D = entry.get("rig")
			if r and r.visible:
				center += r.position
				count += 1
		if count > 0:
			center /= float(count)
		elif rig:
			center = rig.position
		_camera.position = center + Vector3(0, 90, 0.01)
		_camera.look_at(center, Vector3.FORWARD)
		_camera.fov = 55.0
		return
	if rig == null or not is_instance_valid(rig):
		return
	var forward := -rig.basis.z
	var chains: Array = target["chains"]
	var pose: Dictionary = pose_in_chain(chains, int(target["origin_us"]) + int(round(_clock_us)))
	var vel: Vector3 = pose.get("vel", Vector3.ZERO) if not pose.is_empty() else Vector3.ZERO
	if vel.length() > 4.0:
		forward = forward.lerp(vel.normalized(), 0.35).normalized()
	var dist := 9.0 + minf(vel.length() * 0.05, 3.0)
	var goal := rig.position - forward * dist + Vector3.UP * 3.2
	if snap:
		_camera.position = goal
	else:
		_camera.position = _camera.position.lerp(goal, 1.0 - exp(-get_process_delta_time() * 8.0))
	_camera.look_at(rig.position + forward * 5.0 + Vector3.UP * 1.0, Vector3.UP)
	_camera.fov = 65.0
