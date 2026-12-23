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
	# Practice: six completed laps that can be selected together in the library.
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
	for lap in 6:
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
	player.close()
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
	player.close()
	await process_frame
	var ok := laps_tracks == 2 and race_tracks == 2
	# Library race view: one local recording + roster of three seats.
	var roster_recs := store.recordings_for_race(roster_race_id)
	var analysis := DrivingAnalysis.new()
	analysis.size = Vector2(1280, 720)
	root.add_child(analysis)
	analysis.open_with(profile, store, ReplaySettings.new(), {})
	await process_frame
	var six_replays_ok := await _check_selected_replays(analysis, store, laps)
	ok = ok and six_replays_ok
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
	# D2: a normal conflict-copy import must remain separately playable without
	# adding a second version of the same participant to the original race view.
	var d2_source := ""
	for row in store.recordings_for_race(race_id):
		if int(row.get("participant_slot", -1)) == 0:
			d2_source = str(row.get("recording_id", ""))
			break
	var d2_path := ROOT + "/d2_conflict.drr"
	var d2_export := ReplayPackage.export_package(store, [d2_source], d2_path)
	var d2_metas := store.chunks_of_recording(d2_source)
	var d2_meta: Dictionary = d2_metas[0]
	var d2_decoded := ReplayChunkCodec.decode(store.chunk_bytes_by_meta(d2_meta))
	var d2_frames: Array = d2_decoded.get("frames", [])
	for frame in d2_frames:
		(frame as Dictionary)["pos"] = (frame["pos"] as Vector3) + Vector3(1, 0, 0)
	var d2_changed := ReplayChunkCodec.encode(d2_frames)
	var d2_local_write := store.commit_batch({"recording": store.recording(d2_source),
		"laps": [], "chunks": [{"meta": d2_meta, "bytes": d2_changed}], "events": []})
	var d2_import := ReplayPackage.import_package(d2_path, store, true)
	var slot_counts := {}
	var d2_copy := ""
	var original_session := ReplayPackage.race_session_key(store.recording(d2_source))
	for row in store.recordings_for_race(race_id):
		if ReplayPackage.race_session_key(row) == original_session:
			var slot := int(row.get("participant_slot", -1))
			slot_counts[slot] = int(slot_counts.get(slot, 0)) + 1
		if str(row.get("origin", "")) == "import_copy":
			d2_copy = str(row.get("recording_id", ""))
	var d2_original_slots_once := true
	for slot in slot_counts:
		if int(slot_counts[slot]) > 1:
			d2_original_slots_once = false
	player.open(store, profile, {"mode": "race_multi", "race_id": race_id,
		"track_id": "twilight_ridge", "layout_revision": 1,
		"time_base": "race_elapsed_60hz_v1", "title": "race after conflict copy"})
	for i in 20:
		await process_frame
	var d2_race_tracks: int = (player._tracks as Array).size()
	player.close()
	await process_frame
	player.open(store, profile, {"mode": "single", "recording_id": d2_copy,
		"track_id": "twilight_ridge", "layout_revision": 1, "title": "conflict copy"})
	for i in 20:
		await process_frame
	var d2_copy_tracks: int = (player._tracks as Array).size()
	player.close()
	await process_frame
	var d2_ok := bool(d2_export.get("ok", false)) and d2_local_write and bool(d2_import.get("ok", false)) \
		and not d2_copy.is_empty() and d2_original_slots_once and d2_race_tracks == 2 and d2_copy_tracks == 1
	print("MODES D2 export=%s local_write=%s import=%s slot_counts=%s race_tracks=%d copy_tracks=%d %s" % [
		str(d2_export.get("ok", false)), str(d2_local_write), str(d2_import.get("ok", false)),
		str(slot_counts), d2_race_tracks, d2_copy_tracks, "OK" if d2_ok else "FAIL"])
	ok = ok and d2_ok
	# P1: two short internal missing frames merge into one coverage span. The
	# rounded microsecond at the resumed 60 Hz frame is just below its tick.
	var p1_internal_id := "rec_p1_internal"
	var p1_internal_lap := "lap_p1_internal"
	_seed_p1(store, p1_internal_id, p1_internal_lap, [0, 1, 2, 3, 4, 8, 9, 10, 11, 12], 300000)
	player.open(store, profile, {"mode": "laps_multi", "lap_ids": [p1_internal_lap],
		"track_id": "twilight_ridge", "layout_revision": 1, "title": "P1 internal gap"})
	for i in 20:
		await process_frame
	player._seek(100000.0)
	var p1_internal_before := float(player._clock_us)
	var p1_internal_was_gap := not bool((player._tracks[0] as Dictionary).get("last_pose", {}).get("ok", false))
	player._jump_next_gap()
	var p1_internal_after := float(player._clock_us)
	var p1_internal_pose := bool((player._tracks[0] as Dictionary).get("last_pose", {}).get("ok", false))
	var p1_internal_ok := p1_internal_was_gap and p1_internal_after > p1_internal_before and p1_internal_pose
	print("MODES P1 internal before=%.0f after=%.0f resumed_pose=%s %s" % [
		p1_internal_before, p1_internal_after, str(p1_internal_pose), "OK" if p1_internal_ok else "FAIL"])
	player.close()
	await process_frame
	var p1_tail_id := "rec_p1_tail"
	var p1_tail_lap := "lap_p1_tail"
	_seed_p1(store, p1_tail_id, p1_tail_lap, [0, 1, 2, 3, 4, 5], 300000)
	player.open(store, profile, {"mode": "laps_multi", "lap_ids": [p1_tail_lap],
		"track_id": "twilight_ridge", "layout_revision": 1, "title": "P1 tail gap"})
	for i in 20:
		await process_frame
	player._seek(200000.0)
	var p1_tail_before := float(player._clock_us)
	var p1_tail_was_gap := not bool((player._tracks[0] as Dictionary).get("last_pose", {}).get("ok", false))
	player._jump_next_gap()
	var p1_tail_after := float(player._clock_us)
	var p1_tail_button_disabled := player._next_gap_btn.disabled
	var p1_tail_ok := p1_tail_was_gap and is_equal_approx(p1_tail_after, p1_tail_before) and p1_tail_button_disabled
	print("MODES P1 tail before=%.0f after=%.0f button_disabled=%s %s" % [
		p1_tail_before, p1_tail_after, str(p1_tail_button_disabled), "OK" if p1_tail_ok else "FAIL"])
	ok = ok and p1_internal_ok and p1_tail_ok
	print("MODES laps_tracks=%d race_tracks=%d labels=%s %s" % [
		laps_tracks, race_tracks, str(race_labels), "OK" if ok else "FAIL"])
	root.remove_child(analysis)
	analysis.queue_free()
	await process_frame
	root.remove_child(player)
	player.queue_free()
	await process_frame
	quit(0 if ok else 1)

func _check_selected_replays(analysis: DrivingAnalysis, store: ReplayStore, laps: Array) -> bool:
	analysis._mode_filter = "practice_lap"
	var top_three := analysis._topn_picker.get_item_index(3)
	analysis._topn_picker.select(top_three)
	analysis._topn_picker.item_selected.emit(top_three)
	var select_all := analysis._select_all_btn
	var bulk_ok := select_all.is_visible_in_tree() and select_all.text == "全选" and not select_all.disabled
	var row_checks := analysis._list_box.find_children("*", "CheckButton", true, false)
	if row_checks.is_empty():
		return false
	(row_checks[0] as CheckButton).button_pressed = true
	select_all.pressed.emit()
	bulk_ok = bulk_ok and analysis._selected_laps.size() == 3 and select_all.text == "取消全选"
	for checkbox: CheckButton in row_checks:
		bulk_ok = bulk_ok and checkbox.button_pressed
	select_all.pressed.emit()
	bulk_ok = bulk_ok and analysis._selected_laps.is_empty() and select_all.text == "全选"
	for checkbox: CheckButton in row_checks:
		bulk_ok = bulk_ok and not checkbox.button_pressed
	analysis._search_edit.text = "no-such-lap"
	analysis._search_edit.text_changed.emit(analysis._search_edit.text)
	bulk_ok = bulk_ok and select_all.disabled and analysis._selected_laps.is_empty()
	analysis._search_edit.text = ""
	analysis._search_edit.text_changed.emit("")
	var top_ten := analysis._topn_picker.get_item_index(10)
	analysis._topn_picker.select(top_ten)
	analysis._topn_picker.item_selected.emit(top_ten)
	select_all.pressed.emit()
	var picks := analysis._selected_laps.size()
	print("MODES select-all filtered=%s all=%d" % [str(bulk_ok), picks])
	analysis._multi_play_btn.pressed.emit()
	await process_frame
	await process_frame
	var player := analysis._player
	player._playing = false
	player._seek(1000000.0)
	var lap_cars := _visible_replay_cars(player)
	player.close()

	analysis._show_tab("segment")
	var segment := analysis._segment_page
	var deadline := Time.get_ticks_msec() + 5000
	while not segment._pending_tasks.is_empty() and Time.get_ticks_msec() < deadline:
		await process_frame
	var practice_ids := laps.map(func(row: Dictionary) -> String: return str(row["lap_id"]))
	var results := SegmentQuery.query(store, SegmentQuery.make_plane(Vector3(12, 0, 0), Vector3.RIGHT, 4.0),
		SegmentQuery.make_plane(Vector3(24, 0, 0), Vector3.RIGHT, 4.0))
	segment._all_passages = (results["passages"] as Array).filter(func(row: Dictionary) -> bool:
		var ids: Array = row["lap_ids"]
		return ids.size() == 1 and ids[0] in practice_ids)
	top_ten = segment._topn_picker.get_item_index(10)
	segment._topn_picker.select(top_ten)
	segment._topn_picker.item_selected.emit(top_ten)
	for checkbox: CheckButton in segment._fast_box.find_children("*", "CheckButton", true, false):
		checkbox.button_pressed = true
	segment._together_btn.pressed.emit()
	await process_frame
	await process_frame
	player._playing = false
	player._seek(500000.0)
	var segment_cars := _visible_replay_cars(player)
	player.close()

	segment._curve_btn.pressed.emit()
	if segment._curve_modal:
		for button: Button in segment._curve_modal.find_children("*", "Button", true, false):
			if button.text == "在回放中定位":
				button.pressed.emit()
				break
	await process_frame
	await process_frame
	player._playing = false
	player._seek(500000.0)
	var curve_cars := _visible_replay_cars(player)
	player.close()
	analysis._mode_filter = ""
	analysis._show_tab("library")
	print("MODES multi replay selected=%d lap=%d segment=%d curve=%d" % [picks, lap_cars, segment_cars, curve_cars])
	return bulk_ok and picks == 6 and lap_cars == 6 and segment_cars == 6 and curve_cars == 6

func _visible_replay_cars(player: ReplayPlayer) -> int:
	var count := 0
	for entry: Dictionary in player._tracks:
		var rig := entry.get("rig") as Node3D
		if is_instance_valid(rig) and rig.is_visible_in_tree():
			count += 1
	return count

func _anchor(tick: int, x: float) -> Dictionary:
	return {"t_us": ReplayChunkCodec.tick_to_us(tick), "tick": float(tick),
		"pos": Vector3(x, 0, 0), "quat": Quaternion.IDENTITY,
		"vel": Vector3(10, 0, 0), "prog_cm": int(x * 100.0), "speed_kph": 36.0}

func _frame(tick: int, x: float) -> Dictionary:
	return {"tick": tick, "pos": Vector3(x, 0, 0), "quat": Quaternion.IDENTITY,
		"vel": Vector3(10, 0, 0), "prog_cm": int(x * 100.0), "steer": 0.0,
		"thr": 1.0, "brk": 0.0, "status": 0, "rpm": 3000, "appear": 1}

func _seed_p1(store: ReplayStore, recording_id: String, lap_id: String,
		ticks: Array, lap_end_us: int) -> void:
	var chunks: Array = []
	var groups: Array = []
	for tick in ticks:
		if groups.is_empty() or int(tick) != int(groups.back().back()) + 1:
			groups.append([])
		(groups.back() as Array).append(int(tick))
	for i in groups.size():
		var group: Array = groups[i]
		var frames: Array = []
		for tick in group:
			frames.append(_frame(int(tick), float(tick)))
		var first_tick := int(group[0])
		var last_tick := int(group.back())
		var bytes := ReplayChunkCodec.encode(frames)
		var meta := {"recording_id": recording_id, "chunk_no": i,
			"first_tick": first_tick, "frame_count": group.size(),
			"t0_us": ReplayChunkCodec.tick_to_us(first_tick),
			"t1_us": ReplayChunkCodec.tick_to_us(last_tick), "lap_id": lap_id,
			"gap_reason": "missing_ticks" if i > 0 else "",
			"bbox_min": [float(first_tick), 0.0, 0.0],
			"bbox_max": [float(last_tick), 0.0, 0.0], "prog_min_cm": 0,
			"prog_max_cm": 0, "crc": 0}
		chunks.append({"meta": meta, "bytes": bytes})
	var recording := {"recording_id": recording_id, "mode": "race", "race_id": recording_id,
		"time_base": "race_elapsed_60hz_v1", "participant_slot": 0,
		"driver_name": recording_id, "driver_is_local": true, "origin": "local",
		"track_id": "twilight_ridge", "layout_revision": 1, "car_id": "luce_spider",
		"status": "complete", "first_tick": int(ticks[0]), "last_tick": int(ticks.back()),
		"lap_count_planned": 1}
	var lap := {"lap_id": lap_id, "recording_id": recording_id, "lap_number": 0,
		"is_start_lap": true, "has_prefix": false, "lap_start_us": 0,
		"lap_end_us": lap_end_us, "raw_us": lap_end_us, "official_us": lap_end_us,
		"status": "complete", "trace_deleted": false, "hidden": false,
		"start_anchor": {}, "end_anchor": {}}
	store.commit_batch({"recording": recording, "laps": [lap],
		"chunks": chunks, "events": []})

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
