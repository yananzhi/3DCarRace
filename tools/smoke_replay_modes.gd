extends SceneTree
## Headless replay-mode smoke: multi-lap and multi-car chain building.

const ROOT := "user://smoke_replay_modes"

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	_wipe()
	ReplayStore.root_override = ROOT
	var store := ReplayStore.new()
	store.set_root_for_test(ROOT)
	# Practice: one recording with two laps.
	var practice_ctx := {"mode": "practice", "track_id": "twilight_ridge",
		"layout_revision": 1, "car_id": "luce_spider", "driver_name": "practice",
		"slot": 0, "race_id": "", "practice_id": "modes_practice",
		"time_base": "local", "rules": {}, "lap_count_planned": 0}
	var ps := RecordingSession.new(store, practice_ctx, 10.0)
	ps.begin()
	var tick := 0
	for i in 120:
		ps.on_physics_sample(_frame(tick, float(i) * 0.15))
		tick += 1
	ps.on_lap_boundary(_anchor(tick, 18.0), {"completed_laps": 0, "last_lap_s": 0.0,
		"penalty_s": 0.0, "finished_at_s": 0.0})
	for lap in 2:
		for i in 300:
			ps.on_physics_sample(_frame(tick, float(i) * 0.15))
			tick += 1
		ps.on_lap_boundary(_anchor(tick, 45.0), {"completed_laps": lap + 1,
			"last_lap_s": 5.0, "penalty_s": 0.0, "finished_at_s": 0.0})
	ps.finish()
	# Race: two local recordings sharing race_id, different slots.
	var race_id := "race_smoke"
	for slot in 2:
		var race_ctx := {"mode": "race", "track_id": "twilight_ridge",
			"layout_revision": 1, "car_id": "luce_spider",
			"driver_name": "车手%d" % slot, "slot": slot, "race_id": race_id,
			"practice_id": "", "time_base": "race_elapsed_60hz_v1",
			"rules": {"laps": 1, "damage": true, "mode": "race"},
			"lap_count_planned": 1}
		var rs := RecordingSession.new(store, race_ctx, 10.0)
		rs.begin()
		var rtick := 0
		for i in 120:
			rs.on_physics_sample(_frame(rtick, float(i) * 0.15))
			rtick += 1
		rs.on_lap_boundary(_anchor(rtick, 18.0), {"completed_laps": 0, "last_lap_s": 0.0,
			"penalty_s": 0.0, "finished_at_s": 0.0})
		for i in 300:
			rs.on_physics_sample(_frame(rtick, float(i) * 0.15))
			rtick += 1
		rs.on_lap_boundary(_anchor(rtick, 45.0), {"completed_laps": 1, "last_lap_s": 5.0,
			"penalty_s": 0.0, "finished_at_s": 5.0})
		rs.finish()
	# A race with a known roster but only one local recording: the other seats
	# must remain visible as "暂无轨迹" placeholders in the library.
	var roster_race_id := "race_roster_smoke"
	var roster_ctx := {"mode": "race", "track_id": "twilight_ridge",
		"layout_revision": 1, "car_id": "luce_spider", "driver_name": "我",
		"slot": 0, "race_id": roster_race_id, "practice_id": "",
		"time_base": "race_elapsed_60hz_v1",
		"rules": {"laps": 1, "damage": true, "mode": "race"},
		"lap_count_planned": 1,
		"race_roster": [
			{"slot": 0, "name": "我", "car": "luce_spider", "paint": "", "is_ai": false},
			{"slot": 1, "name": "对手", "car": "toyota_ae86", "paint": "", "is_ai": false},
			{"slot": 2, "name": "AI 车手 01", "car": "luce_spider", "paint": "", "is_ai": true}]}
	var solo_rs := RecordingSession.new(store, roster_ctx, 10.0)
	solo_rs.begin()
	var stick := 0
	for i in 120:
		solo_rs.on_physics_sample(_frame(stick, float(i) * 0.15))
		stick += 1
	solo_rs.on_lap_boundary(_anchor(stick, 18.0), {"completed_laps": 0, "last_lap_s": 0.0,
		"penalty_s": 0.0, "finished_at_s": 0.0})
	for i in 300:
		solo_rs.on_physics_sample(_frame(stick, float(i) * 0.15))
		stick += 1
	solo_rs.on_lap_boundary(_anchor(stick, 45.0), {"completed_laps": 1, "last_lap_s": 5.0,
		"penalty_s": 0.0, "finished_at_s": 5.0})
	solo_rs.finish()
	var laps: Array = []
	for lap in store.laps():
		var rec := store.recording(str(lap.get("recording_id", "")))
		if str(rec.get("mode", "")) == "practice_lap":
			laps.append(lap)
	if laps.size() < 2:
		print("MODES FAIL practice laps=%d" % laps.size())
		quit(1)
		return
	var profile := DriverProfile.new()
	var player := ReplayPlayer.new()
	root.add_child(player)
	player.open(store, profile, {"mode": "laps_multi",
		"lap_ids": [str(laps[0]["lap_id"]), str(laps[1]["lap_id"])],
		"track_id": "twilight_ridge", "layout_revision": 1, "title": "laps"})
	for i in 20:
		await process_frame
	var laps_tracks: int = (player._tracks as Array).size()
	player._close()
	await process_frame
	player.open(store, profile, {"mode": "race_multi", "race_id": race_id,
		"track_id": "twilight_ridge", "layout_revision": 1,
		"time_base": "race_elapsed_60hz_v1", "title": "race"})
	for i in 20:
		await process_frame
	var race_tracks: int = (player._tracks as Array).size()
	var race_labels: Array = []
	for entry in player._tracks:
		race_labels.append(str((entry as Dictionary).get("label", "")))
	player._close()
	await process_frame
	var ok := laps_tracks == 2 and race_tracks == 2
	# Library race view: one local recording + roster of three seats.
	var roster_recs := store.recordings_for_race(roster_race_id)
	var analysis := DrivingAnalysis.new()
	analysis.size = Vector2(1280, 720)
	root.add_child(analysis)
	analysis.open_with(profile, store, ReplaySettings.new(), {})
	await process_frame
	analysis._view_laps = false
	analysis._refresh_sort_picker()
	analysis._refresh_library()
	if not roster_recs.is_empty():
		analysis._expanded_races[ReplayPackage.race_session_key(roster_recs[0])] = true
		analysis._refresh_library()
	var placeholder_labels := 0
	var import_buttons := 0
	for node in analysis._list_box.find_children("*", "Label", true, false):
		var label_text := (node as Label).text
		if label_text.contains("暂无轨迹") and not label_text.contains("个席位"):
			placeholder_labels += 1
	for node in analysis._list_box.find_children("*", "Button", true, false):
		if (node as Button).text == "导入车手记录":
			import_buttons += 1
	print("MODES roster_recs=%d placeholders=%d import_buttons=%d" % [
		roster_recs.size(), placeholder_labels, import_buttons])
	ok = ok and roster_recs.size() == 1 and placeholder_labels == 2 and import_buttons == 1
	print("MODES laps_tracks=%d race_tracks=%d labels=%s %s" % [
		laps_tracks, race_tracks, str(race_labels), "OK" if ok else "FAIL"])
	root.remove_child(analysis)
	analysis.queue_free()
	await process_frame
	root.remove_child(player)
	player.queue_free()
	await process_frame
	quit(0 if ok else 1)

func _anchor(tick: int, x: float) -> Dictionary:
	return {"t_us": ReplayChunkCodec.tick_to_us(tick), "tick": float(tick),
		"pos": Vector3(x, 0, 0), "quat": Quaternion.IDENTITY,
		"vel": Vector3(10, 0, 0), "prog_cm": int(x * 100.0), "speed_kph": 36.0}

func _frame(tick: int, x: float) -> Dictionary:
	return {"tick": tick, "pos": Vector3(x, 0, 0), "quat": Quaternion.IDENTITY,
		"vel": Vector3(10, 0, 0), "prog_cm": int(x * 100.0), "steer": 0.0,
		"thr": 1.0, "brk": 0.0, "status": 0, "rpm": 3000, "appear": 1}

func _wipe() -> void:
	DirAccess.make_dir_recursive_absolute(ROOT)
	var dir := DirAccess.open(ROOT)
	if dir:
		dir.list_dir_begin()
		var name := dir.get_next()
		while name != "":
			if not dir.current_is_dir():
				DirAccess.remove_absolute(ProjectSettings.globalize_path(ROOT + "/" + name))
			name = dir.get_next()
		dir.list_dir_end()
