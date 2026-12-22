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
var _spec: Dictionary = {}
var _tracks: Array = []  # {label, color, chains:[PlaybackTrack], rig, dummy, origin_us, end_us, finished, visible_on}
var _track_node: Node3D
var _camera: Camera3D
var _clock_us := 0.0
var _clock_min := 0.0
var _clock_max := 1.0
var _playing := false
var _speed_idx := 2
var _cam_top := false
var _follow_idx := 0
var _boundaries: Array = []  # clock us values for 跳圈界
var _rolls: Array = []

var _layer: CanvasLayer
var _title: Label
var _status: Label
var _time_label: Label
var _slider: HSlider
var _play_btn: Button
var _legend: HBoxContainer
var _follow_picker: OptionButton
var _jump_row: HBoxContainer
var _next_gap_btn: Button
var _syncing_slider := false
var _open := false

func _ready() -> void:
	_layer = CanvasLayer.new()
	_layer.layer = 5
	add_child(_layer)
	_build_ui()
	_layer.visible = false
	hide()

func _build_ui() -> void:
	var root := _layer.get_node_or_null("UI")
	if root:
		return
	var ui := Control.new()
	ui.name = "UI"
	ui.set_anchors_preset(Control.PRESET_FULL_RECT)
	ui.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_layer.add_child(ui)
	var top := HBoxContainer.new()
	top.mouse_filter = Control.MOUSE_FILTER_STOP
	ui.add_child(top)
	RaceUI.anchors(top, Rect2(0, 0, 1, 0), Vector4(10, 8, -10, 56))
	var back := RaceUI.button("← 返回分析", false, 44)
	back.pressed.connect(func() -> void: _close())
	top.add_child(back)
	_title = RaceUI.label("", 22)
	top.add_child(_title)
	RaceUI.space(top, 1, true, true)
	_status = RaceUI.label("", 17, RaceUI.AMBER)
	top.add_child(_status)
	var bottom := VBoxContainer.new()
	bottom.mouse_filter = Control.MOUSE_FILTER_STOP
	ui.add_child(bottom)
	RaceUI.anchors(bottom, Rect2(0, 1, 1, 1), Vector4(10, -178, -10, -8))
	_legend = RaceUI.box_horizontal(10)
	bottom.add_child(_legend)
	var row := RaceUI.box_horizontal(7)
	bottom.add_child(row)
	_play_btn = RaceUI.button("⏸ 暂停", true, 44)
	_play_btn.pressed.connect(_toggle_play)
	row.add_child(_play_btn)
	_jump_row = RaceUI.box_horizontal(7)
	row.add_child(_jump_row)
	_next_gap_btn = RaceUI.button("跳到下一段", false, 44)
	_next_gap_btn.pressed.connect(_jump_next_gap)
	_next_gap_btn.hide()
	row.add_child(_next_gap_btn)
	_time_label = RaceUI.label("0.000 s", 19, RaceUI.TEXT, true)
	row.add_child(_time_label)
	RaceUI.space(row, 1, true, true)
	var speed_row := RaceUI.box_horizontal(4)
	row.add_child(speed_row)
	for i in SPEEDS.size():
		var b := RaceUI.button(str(SPEEDS[i]) + "×", i == 2, 44)
		b.custom_minimum_size.x = 58
		var idx := i
		b.pressed.connect(func() -> void: _set_speed(idx))
		speed_row.add_child(b)
	_slider = HSlider.new()
	_slider.min_value = 0.0
	_slider.max_value = 1000000.0
	_slider.step = 1000.0
	_slider.custom_minimum_size.y = 44
	_slider.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_slider.value_changed.connect(func(v: float) -> void:
		if _syncing_slider:
			return
		_clock_us = v
		_playing = false
		_play_btn.text = "▶ 播放"
		_apply_clock())
	bottom.add_child(_slider)
	var row2 := RaceUI.box_horizontal(7)
	bottom.add_child(row2)
	var step_back := RaceUI.button("逐帧 −", false, 44)
	step_back.pressed.connect(func() -> void: _step(-1))
	row2.add_child(step_back)
	var step_fwd := RaceUI.button("逐帧 +", false, 44)
	step_fwd.pressed.connect(func() -> void: _step(1))
	row2.add_child(step_fwd)
	var cam_btn := RaceUI.button("俯视镜头", false, 44)
	cam_btn.toggle_mode = true
	cam_btn.toggled.connect(func(on: bool) -> void: _cam_top = on)
	row2.add_child(cam_btn)
	_follow_picker = OptionButton.new()
	_follow_picker.custom_minimum_size = Vector2(190, 44)
	_follow_picker.add_theme_font_override("font", RaceUI.body_font())
	_follow_picker.add_theme_font_size_override("font_size", 17)
	_follow_picker.item_selected.connect(func(i: int) -> void: _follow_idx = i)
	row2.add_child(_follow_picker)
	RaceUI.space(row2, 1, true, true)
	_time_label = _time_label  # keep reference (already in main row)

func open(store: ReplayStore, profile: DriverProfile, spec: Dictionary) -> void:
	_store = store
	_profile = profile
	_spec = spec
	_open = true
	show()
	_layer.visible = true
	_title.text = "正在准备回放…"
	_play_btn.text = "播放"
	_playing = false
	_build.call_deferred()

func _close() -> void:
	_open = false
	_playing = false
	_layer.visible = false
	hide()
	closed.emit()

func is_open() -> bool:
	return _open

func _input(event: InputEvent) -> void:
	if _open and event is InputEventKey and event.pressed and not event.echo \
			and RaceKeyBindings.event_code(event) == KEY_ESCAPE:
		get_viewport().set_input_as_handled()
		_close()

# ---- build ------------------------------------------------------------------

func _build() -> void:
	if not _open:
		return
	_clear_scene()
	var mode := str(_spec.get("mode", "lap"))
	var track_id := str(_spec.get("track_id", ""))
	var layout_rev := int(_spec.get("layout_revision", 1))
	var course := TrackCatalog.find_track(track_id)
	var use_3d := course != null and course.layout_revision == layout_rev \
		and DisplayServer.get_name() != "headless"
	_tracks.clear()
	_boundaries.clear()
	_rolls.clear()
	match mode:
		"segment":
			_build_segment()
		"race_multi":
			_build_race_multi()
		"laps_multi":
			_build_laps_multi()
		_:
			_build_single()
	if use_3d:
		_track_node = course.course.instantiate() as Node3D
		add_child(_track_node)
		if _track_node.has_method("build_visuals"):
			_track_node.call("build_visuals", _profile.quality if _profile else 0)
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
	_follow_picker.clear()
	for entry in _tracks:
		_follow_picker.add_item(str(entry["label"]))
	_follow_picker.select(clampi(_follow_idx, 0, maxi(0, _tracks.size() - 1)))
	_rebuild_jump_row()
	_rebuild_legend()
	_clock_us = clampf(float(_spec.get("initial_clock_us", _clock_min)), _clock_min, _clock_max)
	_slider.min_value = _clock_min
	_slider.max_value = _clock_max
	_slider.value = _clock_us
	_title.text = str(_spec.get("title", "回放"))
	_playing = true
	_play_btn.text = "⏸ 暂停"
	_apply_clock(true)

func _clear_scene() -> void:
	for child in get_children():
		if child != _layer:
			remove_child(child)
			child.queue_free()
	_tracks.clear()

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
		var poly: Array = rec.get("route_polyline", [])
		for pt in poly:
			if not (pt is Array and (pt as Array).size() >= 2):
				continue
			var seg := MeshInstance3D.new()
			var bm := BoxMesh.new()
			bm.size = Vector3(10, 0.1, 4)
			seg.mesh = bm
			var sm := StandardMaterial3D.new()
			sm.albedo_color = Color("#c8aeb8")
			seg.material_override = sm
			seg.position = Vector3(float(pt[0]), 0.06, float(pt[1]))
			_track_node.add_child(seg)

func _chain(recording_ids: Array) -> Array:
	var out: Array = []
	for rid in recording_ids:
		out.append(PlaybackTrack.new(_store, str(rid)))
	return out

func _build_single() -> void:
	var rec_id := str(_spec.get("recording_id", ""))
	var rec := _store.recording(rec_id)
	var lap_id := str(_spec.get("lap_id", ""))
	var chain := _chain([rec_id])
	var track := chain[0] as PlaybackTrack
	var origin := 0
	var cmin := 0.0
	var cmax := float(track.end_us())
	var label := "回放"
	if rec_id != "" and not lap_id.is_empty():
		var lap := _store.lap(lap_id)
		origin = int(lap.get("lap_start_us", 0))
		cmin = float(track.start_us() - origin) if bool(lap.get("has_prefix", false)) else 0.0
		cmax = float(int(lap.get("lap_end_us", 0)) - origin)
		label = "第 %d 圈" % (int(lap.get("lap_number", 0)) + 1)
		if bool(lap.get("is_start_lap", false)):
			label += " · 起步圈"
	elif str(_spec.get("mode", "")) == "race":
		label = "整场 · " + str(rec.get("driver_name", ""))
		for lap in _store.laps_of_recording(rec_id):
			_boundaries.append(float(int(lap.get("lap_start_us", 0))))
	_tracks.append({"label": label, "color": COLORS[0], "chains": chain,
		"origin_us": origin, "end_us": cmax, "finished": false, "visible_on": true,
		"car_id": str(rec.get("car_id", "")), "hold_us": -1})
	_clock_min = cmin
	_clock_max = cmax

func _build_segment() -> void:
	var passages: Array = _spec.get("passages", [])
	_clock_min = -2000000.0
	_clock_max = 0.0
	for i in passages.size():
		var p: Dictionary = passages[i]
		var chain := _chain(p.get("recording_ids", []))
		var end_us := int(p["duration_us"])
		var laps: Array = p.get("lap_numbers", [])
		var label := "第 %d 圈" % (int(laps[0]) + 1) if not laps.is_empty() else "通过"
		label += " · " + str(p.get("car_id", ""))
		_tracks.append({"label": label, "color": COLORS[i % COLORS.size()],
			"chains": chain, "origin_us": int(p["t_a_us"]), "end_us": float(end_us),
			"finished": false, "visible_on": true, "car_id": str(p.get("car_id", "")),
			"hold_us": int(p["t_b_us"])})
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
	for rec in recs:
		if not want_track.is_empty() and str(rec.get("track_id", "")) != want_track:
			continue
		if want_layout >= 0 and int(rec.get("layout_revision", 1)) != want_layout:
			continue
		if not want_base.is_empty() and str(rec.get("time_base", "")) != want_base:
			continue
		filtered.append(rec)
	recs = filtered
	recs.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return int(a.get("participant_slot", 0)) < int(b.get("participant_slot", 0)))
	for i in recs.size():
		var rec: Dictionary = recs[i]
		var chain := _chain([str(rec["recording_id"])])
		var track := chain[0] as PlaybackTrack
		_clock_max = maxf(_clock_max, float(track.end_us()))
		_tracks.append({"label": "%s · %s" % [str(rec.get("driver_name", "车手")),
				str(rec.get("car_id", ""))],
			"color": COLORS[i % COLORS.size()], "chains": chain, "origin_us": 0,
			"end_us": float(track.end_us()), "finished": false, "visible_on": true,
			"car_id": str(rec.get("car_id", "")), "hold_us": -1})
		for lap in _store.laps_of_recording(str(rec["recording_id"])):
			_boundaries.append(float(int(lap.get("lap_start_us", 0))))

func _build_laps_multi() -> void:
	var lap_ids: Array = _spec.get("lap_ids", [])
	_clock_min = 0.0
	_clock_max = 0.0
	for i in lap_ids.size():
		var lap := _store.lap(str(lap_ids[i]))
		if lap.is_empty():
			continue
		var chain := _chain([str(lap["recording_id"])])
		var origin := int(lap.get("lap_start_us", 0))
		var dur := float(int(lap.get("lap_end_us", 0)) - origin)
		_clock_max = maxf(_clock_max, dur)
		_tracks.append({"label": "第 %d 圈" % (int(lap.get("lap_number", 0)) + 1),
			"color": COLORS[i % COLORS.size()], "chains": chain, "origin_us": origin,
			"end_us": dur, "finished": false, "visible_on": true,
			"car_id": str(_store.recording(str(lap["recording_id"])).get("car_id", "")),
			"hold_us": -1})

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
		var ja := RaceUI.button("跳 A", false, 44)
		ja.pressed.connect(func() -> void: _seek(0.0))
		_jump_row.add_child(ja)
		var jb := RaceUI.button("跳 B", false, 44)
		jb.pressed.connect(func() -> void: _seek(_clock_max))
		_jump_row.add_child(jb)
	elif not _boundaries.is_empty():
		var jb2 := RaceUI.button("下一圈界", false, 44)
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
		chip.add_child(lbl)
		var status := RaceUI.label("", 15, RaceUI.AMBER)
		status.name = "Status"
		chip.add_child(status)
		var eye := RaceUI.button("◉", false, 36)
		var idx := i
		eye.pressed.connect(func() -> void:
			_tracks[idx]["visible_on"] = not bool(_tracks[idx].get("visible_on", true))
			eye.text = "◉" if bool(_tracks[idx]["visible_on"]) else "○"
			_apply_clock())
		chip.add_child(eye)
		_legend.add_child(chip)

# ---- transport --------------------------------------------------------------

func _toggle_play() -> void:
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
	var best := -1.0
	for entry in _tracks:
		var chain: Array = entry["chains"]
		var target := int(entry["origin_us"]) + int(_clock_us)
		for reader in chain:
			var nxt := (reader as PlaybackTrack).next_covered_us(target + 1)
			if nxt >= 0:
				var cand := float(nxt - int(entry["origin_us"]))
				if best < 0.0 or cand < best:
					best = cand
	if best >= 0.0:
		_seek(best)

func _process(delta: float) -> void:
	if not _open or _tracks.is_empty():
		return
	if _playing:
		_clock_us += delta * 1000000.0 * SPEEDS[_speed_idx]
		if _clock_us >= _clock_max:
			_clock_us = _clock_max
			_playing = false
			_play_btn.text = "▶ 播放"
		_apply_clock()

func _apply_clock(snap_camera := false) -> void:
	var any_visible := false
	var all_gap := true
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
		var legend := _legend.get_child(i) if i < _legend.get_child_count() else null
		var status_label: Label = legend.get_node_or_null("Status") if legend else null
		if bool(pose.get("ok", false)) and bool(entry.get("visible_on", true)):
			rig.visible = true
			rig.position = pose["pos"]
			rig.basis = pose["basis"]
			_apply_visual_state(i, entry, pose, rig, _playing)
			any_visible = true
			all_gap = false
			if status_label:
				status_label.text = "已到 B · %.3f s" % (float(entry["end_us"]) / 1000000.0) if finished else ""
		else:
			rig.visible = false
			if status_label:
				status_label.text = "暂无画面" if not finished else ""
	_syncing_slider = true
	_slider.value = _clock_us
	_syncing_slider = false
	_time_label.text = _clock_text()
	# A missing pre-roll is allowed to advance silently until A (or until data
	# begins). Only an all-track gap at/after A stops the clock and offers a jump.
	if all_gap and _playing and _clock_us >= 0.0:
		_playing = false
		_play_btn.text = "▶ 播放"
		_status.text = "当前段无画面"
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
	if _camera == null:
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
		_camera.position = center + Vector3(0, 260, 0.01)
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
