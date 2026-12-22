extends SceneTree
## Headless UI smoke: build the analysis screen, run a segment query, open a lap
## replay, and close it. Not a visual test; it catches wiring/runtime errors.

const ROOT := "user://smoke_driving_ui"

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	_wipe()
	ReplayStore.root_override = ROOT
	var store := ReplayStore.new()
	store.set_root_for_test(ROOT)
	var ctx := {"mode": "practice", "track_id": "twilight_ridge", "layout_revision": 1,
		"car_id": "luce_spider", "driver_name": "smoke", "slot": 0, "race_id": "",
		"practice_id": "smoke_practice", "time_base": "local",
		"rules": {}, "lap_count_planned": 0}
	var session := RecordingSession.new(store, ctx, 10.0)
	session.begin()
	var tick := 0
	for i in 120:
		session.on_physics_sample(_frame(tick, float(i) * 0.15))
		tick += 1
	session.on_lap_boundary({"t_us": ReplayChunkCodec.tick_to_us(tick), "tick": float(tick),
		"pos": Vector3(18, 0, 0), "speed_kph": 36.0},
		{"completed_laps": 0, "last_lap_s": 0.0, "penalty_s": 0.0, "finished_at_s": 0.0})
	for lap in 3:
		for i in 600:
			session.on_physics_sample(_frame(tick, float(i) * 0.15))
			tick += 1
		session.on_lap_boundary({"t_us": ReplayChunkCodec.tick_to_us(tick), "tick": float(tick),
			"pos": Vector3(90, 0, 0), "speed_kph": 36.0},
			{"completed_laps": lap + 1, "last_lap_s": 10.0, "penalty_s": 0.0, "finished_at_s": 0.0})
	session.finish()
	var recs := store.recordings()
	var laps := store.laps()
	print("UISMOKE records=%d laps=%d" % [recs.size(), laps.size()])
	if recs.is_empty() or laps.is_empty():
		print("UISMOKE FAIL no fixture")
		quit(1)
		return
	var profile := DriverProfile.new()
	var settings := ReplaySettings.new()
	var analysis := DrivingAnalysis.new()
	analysis.size = Vector2(1280, 720)
	root.add_child(analysis)
	analysis.open_with(profile, store, settings, {})
	await process_frame
	var layout_ok := analysis._panel.size.x <= analysis.size.x + 1.0 \
		and analysis._lib_box.size.y > 150.0 \
		and analysis._list_box.get_child_count() > 0 \
		and not analysis._player._layer.visible
	print("UISMOKE layout panel=%s lib_h=%.0f rows=%d player_layer=%s" % [
		str(analysis._panel.size), analysis._lib_box.size.y,
		analysis._list_box.get_child_count(), str(analysis._player._layer.visible)])
	analysis._show_tab("segment")
	# Let the worker-pool segment query finish.
	for i in 120:
		await process_frame
		if analysis._segment_page._pending_tasks.is_empty():
			break
	var passages: int = (analysis._segment_page._all_passages as Array).size()
	print("UISMOKE segment_passages=%d ab_too_close=%s" % [
		passages, str(analysis._segment_page._ab_too_close)])
	var rec0: Dictionary = recs[0]
	var lap0: Dictionary = laps[0]
	for lap_row in laps:
		if bool((lap_row as Dictionary).get("is_start_lap", false)):
			lap0 = lap_row
			break
	analysis._mode_filter = "practice_lap"
	var mode_ok := analysis._rec_matches(rec0)
	analysis._mode_filter = "race"
	var mode_hide := not analysis._rec_matches(rec0)
	analysis._mode_filter = ""
	analysis._date_filter = 1
	var date_today := analysis._rec_matches(rec0)
	analysis._date_filter = 4
	var date_old := not analysis._rec_matches(rec0)
	analysis._date_filter = 0
	analysis._kind_filter = 1
	var flying_hide := not analysis._lap_matches(lap0, rec0)
	analysis._kind_filter = 2
	var start_show := analysis._lap_matches(lap0, rec0)
	analysis._kind_filter = 0
	analysis._driver_filter = str(rec0.get("driver_name", ""))
	var driver_ok := analysis._rec_matches(rec0)
	analysis._driver_filter = "not-a-driver"
	var driver_hide := not analysis._rec_matches(rec0)
	analysis._driver_filter = ""
	var driver_items: int = analysis._driver_picker.item_count
	print("UISMOKE filters mode=%s/%s date=%s/%s kind=%s/%s driver=%s/%s items=%d" % [
		str(mode_ok), str(mode_hide), str(date_today), str(date_old),
		str(flying_hide), str(start_show), str(driver_ok), str(driver_hide), driver_items])
	analysis._view_laps = false
	analysis._mode_filter = "race"
	analysis._kind_filter = 1
	analysis._date_filter = 4
	analysis._driver_filter = "not-a-driver"
	analysis._sort_mode = 1
	analysis._topn = 3
	analysis._sync_view_buttons()
	analysis.open_with(profile, store, settings, {})
	await process_frame
	var reset_ok := analysis._view_laps and analysis._mode_filter.is_empty() \
		and analysis._kind_filter == 0 and analysis._date_filter == 0 \
		and analysis._driver_filter.is_empty() and analysis._sort_mode == 0 \
		and analysis._topn == 5 and analysis._list_box.get_child_count() == 3
	print("UISMOKE reset view_laps=%s mode=[%s] kind=%d date=%d rows=%d" % [
		str(analysis._view_laps), analysis._mode_filter, analysis._kind_filter,
		analysis._date_filter, analysis._list_box.get_child_count()])
	# Top N must also limit the default "最近录制" order, not only fastest/slowest.
	analysis._topn = 2
	analysis._sort_mode = 0
	analysis._refresh_library()
	await process_frame
	var topn_ok := analysis._list_box.get_child_count() == 2
	print("UISMOKE topn recent rows=%d" % analysis._list_box.get_child_count())
	analysis._topn = 5
	analysis._refresh_library()
	await process_frame
	var seg := analysis._segment_page
	seg._saved_segment_id = "seg_smoke"
	seg._trend_source = seg._all_passages
	seg._publish_trend(true)
	var trend_buttons := seg._trend_box.find_children("*", "Button", true, false)
	print("UISMOKE trend_buttons=%d" % trend_buttons.size())
	if not trend_buttons.is_empty():
		(trend_buttons[0] as Button).pressed.emit()
		await process_frame
		var picked_day: String = seg._day_filter
		var new_buttons := seg._trend_box.find_children("*", "Button", true, false)
		if not new_buttons.is_empty():
			(new_buttons[0] as Button).pressed.emit()
			await process_frame
		print("UISMOKE trend_day=%s cleared=%s" % [
			picked_day, str(seg._day_filter.is_empty())])
	seg._day_filter = ""
	seg._name_edit.text = "smoke segment"
	seg._saved_segment_id = ""
	seg._save_segment()
	await process_frame
	var segment_count: int = analysis._store.segments().size()
	seg._saved_segment_id = ""
	seg._on_saved_opened(1)
	await process_frame
	var reopened_segment := not seg._plane_a.is_empty() and not seg._plane_b.is_empty()
	print("UISMOKE saved_segments=%d reopened=%s" % [
		segment_count, str(reopened_segment)])
	seg._saved_segment_id = ""
	seg._publish_trend()
	if passages > 0:
		analysis._open_player({"mode": "segment",
			"passages": analysis._segment_page._all_passages,
			"track_id": "twilight_ridge", "layout_revision": 1,
			"initial_clock_us": 0.0, "title": "segment smoke"})
		for i in 20:
			await process_frame
		var segment_tracks: int = (analysis._player._tracks as Array).size()
		analysis._player._playing = false
		analysis._player._clock_us = analysis._player._clock_max
		analysis._player._apply_clock(true)
		var all_finished := true
		for entry in analysis._player._tracks:
			if not bool((entry as Dictionary).get("finished", false)):
				all_finished = false
		print("UISMOKE segment_player_tracks=%d all_finished=%s" % [
			segment_tracks, str(all_finished)])
		analysis._player._close()
		await process_frame
	var player_layer_hidden := not analysis._player._layer.visible
	var lap_id := str(lap0["lap_id"])
	var rec_id := str(lap0["recording_id"])
	analysis._open_player({"mode": "lap", "recording_id": rec_id, "lap_id": lap_id,
		"track_id": str(recs[0].get("track_id", "")),
		"layout_revision": int(recs[0].get("layout_revision", 1)),
		"title": "smoke"})
	for i in 20:
		await process_frame
	print("UISMOKE player_visible=%s layer=%s" % [
		str(analysis._player.visible), str(analysis._player._layer.visible)])
	var player_layer_shown := analysis._player._layer.visible
	var player := analysis._player
	var input_ok := player._input_plot != null and player._steer_meter != null \
		and not player._input_samples.is_empty()
	player._update_input_panel({"ok": true, "steer": 0.5, "thr": 1.0, "brk": 0.0,
		"status": RecordingSession.STATUS_HANDBRAKE | RecordingSession.STATUS_NITRO
			| RecordingSession.STATUS_SERVICE_BRAKE | RecordingSession.STATUS_RESET
			| RecordingSession.STATUS_LAMPS,
		"appear": 4}, {"car_id": "luce_spider"})
	input_ok = input_ok and player._nitro_label.text.contains("按住") \
		and player._throttle_meter.value > 0.9 and player._steer_meter.value > 0.4
	print("UISMOKE input samples=%d steer=%.2f throttle=%.2f nitro=%s" % [
		player._input_samples.size(), player._steer_meter.value,
		player._throttle_meter.value, player._nitro_label.text])
	player._apply_clock(true)
	var ok := layout_ok and reset_ok and topn_ok and player_layer_hidden and player_layer_shown and input_ok
	analysis._player._close()
	await process_frame
	analysis._show_tab("library")
	await process_frame
	print("UISMOKE %s" % ("OK" if ok else "FAIL"))
	root.remove_child(analysis)
	analysis.queue_free()
	await process_frame
	quit(0 if ok else 1)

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
