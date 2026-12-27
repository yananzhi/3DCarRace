extends SceneTree
## Headless UI smoke: build the analysis screen, run a segment query, open a lap
## replay, and close it. Not a visual test; it catches wiring/runtime errors.

const ROOT := "user://smoke_driving_ui"
const REVIEW_ROOT := "user://smoke_driving_ui_review"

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
			{"completed_laps": lap + 1, "last_lap_s": [10.0, 10.4, 10.2][lap],
				"penalty_s": 0.0, "finished_at_s": 0.0})
	var last_saved_id := session.playable_recording_id()
	for i in 60:
		session.on_physics_sample(_frame(tick, float(i)))
		tick += 1
	var draft_id := session.current_recording_id()
	var draft_ok := not draft_id.is_empty() and draft_id != last_saved_id \
		and session.playable_recording_id() == last_saved_id and store.recording(draft_id).is_empty()
	session.finish()
	draft_ok = draft_ok and store.recordings().size() == 3 and store.laps().size() == 3 \
		and session.playable_recording_id() == last_saved_id
	print("UISMOKE unfinished practice draft discarded=%s" % str(draft_ok))
	# Recreate a persisted, newer lap 21 from an old recording library. Its
	# trajectory crosses the test A/B planes but never completes a lap.
	var legacy_ctx := ctx.duplicate()
	legacy_ctx["mode"] = "race"
	legacy_ctx["practice_id"] = "smoke_old_practice"
	var legacy := RecordingSession.new(store, legacy_ctx, 10.0)
	legacy.begin()
	legacy.on_lap_boundary({"t_us": 0, "tick": 0.0}, {"completed_laps": 20})
	for i in 60:
		legacy.on_physics_sample(_frame(i, float(i)))
	legacy.finish()
	var legacy_rec_id := legacy.current_recording_id()
	var legacy_row := store.recording(legacy_rec_id)
	legacy_row["mode"] = "practice_lap"
	legacy_row["recorded_at_ms"] = int(Time.get_unix_time_from_system() * 1000.0) + 1000
	var legacy_saved := store.commit_batch({"recording": legacy_row})
	var recs := store.recordings()
	var laps := store.laps()
	var incomplete_id := ""
	for lap in laps:
		if lap["status"] == "incomplete":
			incomplete_id = str(lap["lap_id"])
	print("UISMOKE records=%d laps=%d" % [recs.size(), laps.size()])
	if not legacy_saved or laps.size() != 4 or incomplete_id.is_empty():
		print("UISMOKE FAIL missing complete or incomplete lap fixture")
		quit(1)
		return
	var profile := DriverProfile.new()
	var settings := ReplaySettings.new()
	var menu_camera := Camera3D.new()
	root.add_child(menu_camera)
	menu_camera.make_current()
	var analysis := DrivingAnalysis.new()
	analysis.size = Vector2(1280, 720)
	root.add_child(analysis)
	analysis.open_with(profile, store, settings, {})
	await process_frame
	var layout_ok := analysis._panel.size.x <= analysis.size.x + 1.0 \
		and analysis._lib_box.size.y > 150.0 \
		and analysis._list_box.get_child_count() > 0 \
		and not analysis._player._layer.visible and not analysis._filters_row2.visible
	analysis._filters_toggle.button_pressed = true
	layout_ok = layout_ok and analysis._filters_row2.is_visible_in_tree()
	analysis._filters_toggle.button_pressed = false
	print("UISMOKE layout panel=%s lib_h=%.0f rows=%d player_layer=%s" % [
		str(analysis._panel.size), analysis._lib_box.size.y,
		analysis._list_box.get_child_count(), str(analysis._player._layer.visible)])
	analysis._show_tab("segment")
	var seg := analysis._segment_page
	var query_ok := await _wait_for_query(seg)
	_button(seg, "最慢").pressed.emit()
	var rank_tabs_ok := seg._slow_box.is_visible_in_tree() and not seg._fast_box.is_visible_in_tree()
	_button(seg, "最快").pressed.emit()
	rank_tabs_ok = rank_tabs_ok and seg._fast_box.is_visible_in_tree() and not seg._slow_box.is_visible_in_tree()
	var passages := seg._all_passages.size()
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
		and analysis._driver_filter.is_empty() and analysis._sort_mode == 1 \
		and analysis._topn == 5 and analysis._list_box.get_child_count() == 3
	print("UISMOKE reset view_laps=%s mode=[%s] kind=%d date=%d rows=%d" % [
		str(analysis._view_laps), analysis._mode_filter, analysis._kind_filter,
		analysis._date_filter, analysis._list_box.get_child_count()])
	# The newest unfinished lap must not displace any of the three complete laps.
	_select_option(analysis._sort_picker, 0)
	var history_ok := analysis._sort_mode == 0 and analysis._topn == 0
	_select_option(analysis._topn_picker, 3)
	await process_frame
	var sorted_times := analysis._visible_lap_ids.keys().map(func(id: String) -> int:
		return int(store.lap(id).get("official_us", 0)))
	var topn_ok := history_ok and analysis._sort_mode == 1 and not analysis._visible_lap_ids.has(incomplete_id) \
		and sorted_times == [10000000, 10200000, 10400000]
	print("UISMOKE top3 sorted times=%s" % str(sorted_times))
	_select_option(analysis._topn_picker, 0)
	var all_ok := analysis._visible_lap_ids.size() == 4 \
		and analysis._visible_lap_ids.has(incomplete_id)
	print("UISMOKE unlimited includes partial traces=%s" % str(all_ok))
	_select_option(analysis._topn_picker, 5)
	await process_frame
	analysis._show_tab("storage")
	_button(analysis, "清理未完成圈").pressed.emit()
	var quick_ok := is_instance_valid(analysis._modal)
	if quick_ok:
		_button(analysis._modal, "取消").pressed.emit()
	quick_ok = quick_ok and not store.recording(legacy_rec_id).is_empty()
	_button(analysis, "查看全部记录").pressed.emit()
	quick_ok = quick_ok and analysis._visible_lap_ids.size() == 4
	print("UISMOKE storage shortcuts=%s" % str(quick_ok))
	analysis._show_tab("segment")
	_select_option(seg._topn_picker, 0)
	var segment_top_ok := await _wait_for_query(seg)
	segment_top_ok = segment_top_ok and seg._all_passages.size() == 4 and _has_passage_from(seg, incomplete_id)
	seg._inc_incomplete.button_pressed = false
	segment_top_ok = await _wait_for_query(seg) and segment_top_ok
	segment_top_ok = segment_top_ok and seg._all_passages.size() == 3 and not _has_passage_from(seg, incomplete_id)
	_select_option(seg._topn_picker, 5)
	query_ok = await _wait_for_query(seg) and query_ok
	segment_top_ok = segment_top_ok and not _has_passage_from(seg, incomplete_id)
	print("UISMOKE segment partial-trace filter=%s" % str(segment_top_ok))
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
	query_ok = await _wait_for_query(seg) and query_ok
	var reopened_segment := not seg._plane_a.is_empty() and not seg._plane_b.is_empty()
	print("UISMOKE saved_segments=%d reopened=%s" % [
		segment_count, str(reopened_segment)])
	seg._saved_segment_id = ""
	seg._publish_trend()
	var segment_ok := false
	if not seg._all_passages.is_empty():
		var fastest_check := seg._fast_box.find_children("*", "CheckButton", true, false)[0] as CheckButton
		fastest_check.button_pressed = true
		var a_before := seg._plane_a.duplicate()
		var b_before := seg._plane_b.duplicate()
		seg._curve_btn.pressed.emit()
		await process_frame
		var curve_visible := is_instance_valid(seg._curve_modal)
		_send_escape()
		await process_frame
		segment_ok = curve_visible and seg._curve_modal == null
		seg._together_btn.pressed.emit()
		await process_frame
		var segment_tracks := analysis._player._tracks.size()
		analysis._player._playing = false
		analysis._player._clock_us = analysis._player._clock_max
		analysis._player._apply_clock(true)
		segment_ok = segment_ok and segment_tracks == 1 \
			and bool(analysis._player._tracks[0].get("finished", false))
		_send_escape()
		await process_frame
		segment_ok = segment_ok and seg.is_visible_in_tree() and fastest_check.button_pressed \
			and seg._selected.size() == 1 and seg._plane_a == a_before and seg._plane_b == b_before \
			and not analysis._player.is_open() and root.get_camera_3d() == menu_camera
		analysis._show_tab("library")
		analysis._show_tab("segment")
		segment_ok = segment_ok and seg._plane_a == a_before and seg._plane_b == b_before
	print("UISMOKE segment replay, Esc and tab roundtrip=%s" % str(segment_ok))
	var player_layer_hidden := not analysis._player._layer.visible and analysis._player._camera == null
	var lap_id := str(lap0["lap_id"])
	var rec_id := str(lap0["recording_id"])
	analysis._show_tab("library")
	analysis._detail_lap_id = lap_id
	analysis._detail_rec_id = rec_id
	analysis._refresh_library()
	var more := _button(analysis._detail_box, "▸  更多操作")
	var grid_ok := more != null
	if grid_ok:
		more.button_pressed = true
		await process_frame
		var grid := analysis._detail_box.find_children("*", "GridContainer", true, false)[0] as GridContainer
		var first := grid.get_child(0) as Button
		var second := grid.get_child(1) as Button
		grid_ok = grid.is_visible_in_tree() and grid.get_child_count() == 6 \
			and absf(first.size.x - second.size.x) <= 1.0
	print("UISMOKE aligned lap actions=%s" % str(grid_ok))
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
	var replay_controls_ok := not player._data_panel.visible and not player._plot_panel.visible \
		and player._speed_picker.get_item_text(player._speed_picker.selected) == "1×"
	player._data_toggle.button_pressed = true
	replay_controls_ok = replay_controls_ok and player._data_panel.visible and player._plot_panel.visible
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
	var cancel := InputEventJoypadButton.new()
	cancel.button_index = JOY_BUTTON_B
	cancel.pressed = true
	root.push_input(cancel)
	await process_frame
	var joypad_ok := not player.is_open() and not player._layer.visible
	print("UISMOKE joypad back=%s" % str(joypad_ok))
	var track_ok := await _test_track_change(analysis, store, ctx)
	analysis._show_tab("segment")
	await process_frame
	var no_preview_ok := _check_no_preview_map_press(analysis._segment_page)
	print("UISMOKE S8 no-preview map press=%s" % str(no_preview_ok))
	var review_store := ReplayStore.new()
	_wipe_path(REVIEW_ROOT)
	review_store.set_root_for_test(REVIEW_ROOT)
	# Review fixtures: three fragments in one practice group span two lap seams,
	# a second car on the same track, and a multi-lap race with repeated positions.
	var split_ctx := ctx.duplicate(true)
	split_ctx.merge({"track_id": "harbor_city", "layout_revision": TrackCatalog.find_track("harbor_city").layout_revision,
		"practice_id": "smoke_split_group", "lap_count_planned": 3}, true)
	var split_session := RecordingSession.new(review_store, split_ctx, 10.0)
	_feed_split_passage(split_session)
	var other_car_ctx := split_ctx.duplicate(true)
	other_car_ctx.merge({"car_id": "toyota_reiz", "practice_id": "smoke_other_car"}, true)
	var other_car_session := RecordingSession.new(review_store, other_car_ctx, 10.0)
	_feed_split_passage(other_car_session)
	var race_ctx := ctx.duplicate(true)
	var race_route: Array = []
	for i in 12:
		race_route.append([float(i), 0.0])
	race_ctx.merge({"mode": "race", "race_id": "smoke_overlap_race", "practice_id": "",
		"lap_count_planned": 2, "route_polyline": race_route}, true)
	var race_session := RecordingSession.new(review_store, race_ctx, 10.0)
	_feed_overlap_race(race_session)
	var review_analysis := DrivingAnalysis.new()
	review_analysis.size = Vector2(1280, 720)
	root.add_child(review_analysis)
	review_analysis.open_with(profile, review_store, settings, {})
	review_analysis._show_tab("segment")
	await process_frame
	var review_seg := review_analysis._segment_page
	var s1_ok := await _check_empty_car_selection(review_seg, review_store)
	var s2_ok := _check_rank_checkbox_sync(review_seg)
	var s3_ok := await _check_split_query(review_seg, review_store)
	var s4_ok := _check_lap_scoped_map_click(review_seg, review_store)
	print("UISMOKE S1 empty car filter=%s" % str(s1_ok))
	print("UISMOKE S2 fast/slow checkbox sync=%s" % str(s2_ok))
	print("UISMOKE S3 full-vs-async lap-boundary limit=%s" % str(s3_ok))
	print("UISMOKE S4 race lap map click scoped=%s" % str(s4_ok))
	var s6_ok := _check_plot_drag()
	var s7_ok := _check_timeline_drag()
	print("UISMOKE S6 route plot drag=%s" % str(s6_ok))
	print("UISMOKE S7 timeline drag=%s" % str(s7_ok))
	review_analysis._show_tab("segment")
	await process_frame
	var s5_ok := await _check_segment_drag(review_seg, review_store)
	print("UISMOKE S5 segment drag=%s" % str(s5_ok))
	root.remove_child(review_analysis)
	review_analysis.queue_free()
	await process_frame
	var delete_ok := _test_favorite_delete(analysis, store, lap_id)
	analysis._show_tab("storage")
	_button(analysis, "清理未完成圈").pressed.emit()
	var cleanup_ok := is_instance_valid(analysis._modal)
	var before_cleanup := store.laps().filter(func(row: Dictionary) -> bool: return row["status"] == "complete").size()
	if cleanup_ok:
		_button(analysis._modal, "确认删除").pressed.emit()
	cleanup_ok = cleanup_ok and store.recording(legacy_rec_id).is_empty() \
		and store.laps().size() == before_cleanup and analysis._cleanup_unfinished_btn.disabled
	print("UISMOKE legacy cleanup keeps completed laps=%s" % str(cleanup_ok))
	var ok := draft_ok and cleanup_ok and layout_ok and rank_tabs_ok and replay_controls_ok and reset_ok and topn_ok and all_ok and quick_ok and grid_ok \
		and player_layer_hidden and player_layer_shown and input_ok and joypad_ok \
		and query_ok and passages == 4 and segment_top_ok and reopened_segment and segment_ok \
		and track_ok and no_preview_ok and delete_ok and s1_ok and s2_ok and s3_ok and s4_ok \
		and s5_ok and s6_ok and s7_ok
	analysis._show_tab("library")
	await process_frame
	print("UISMOKE %s" % ("OK" if ok else "FAIL"))
	root.remove_child(analysis)
	analysis.queue_free()
	await process_frame
	quit(0 if ok else 1)

func _feed_split_passage(session: RecordingSession) -> void:
	session.begin()
	session.on_physics_sample(_segment_frame(0, Vector3(-10, 0, 0)))
	session.on_lap_boundary({"tick": 0.0, "t_us": 0, "pos": Vector3(-10, 0, 0)},
		{"completed_laps": 0})
	for i in range(1, 13):
		var x := -1.0 if i == 1 else (1.0 if i == 2 else 10.0 + float(i - 2))
		session.on_physics_sample(_segment_frame(i, Vector3(x, 0, 0)))
	session.on_lap_boundary({"tick": 12.0, "t_us": ReplayChunkCodec.tick_to_us(12),
		"pos": Vector3(20, 0, 0)}, {"completed_laps": 1, "last_lap_s": 1.0})
	for i in range(13, 25):
		session.on_physics_sample(_segment_frame(i, Vector3(30.0 + float(i - 13) * 3.0, 0, 0)))
	session.on_lap_boundary({"tick": 24.0, "t_us": ReplayChunkCodec.tick_to_us(24),
		"pos": Vector3(63, 0, 0)}, {"completed_laps": 2, "last_lap_s": 1.0})
	for i in range(25, 37):
		var x := 90.0 if i == 25 else (98.0 if i == 26 else (102.0 + float(i - 27)))
		session.on_physics_sample(_segment_frame(i, Vector3(x, 0, 0)))
	session.on_lap_boundary({"tick": 36.0, "t_us": ReplayChunkCodec.tick_to_us(36),
		"pos": Vector3(120, 0, 0)}, {"completed_laps": 3, "last_lap_s": 1.0})
	session.finish()

func _feed_overlap_race(session: RecordingSession) -> void:
	session.begin()
	for i in range(0, 3):
		session.on_physics_sample(_segment_frame(i, Vector3(0, 0, 0)))
	session.on_lap_boundary({"tick": 2.0, "t_us": ReplayChunkCodec.tick_to_us(2),
		"pos": Vector3(0, 0, 0)}, {"completed_laps": 0})
	var tick := 3
	for lap in 2:
		for i in 12:
			session.on_physics_sample(_segment_frame(tick, Vector3(float(i), 0, 0)))
			tick += 1
		session.on_lap_boundary({"tick": float(tick - 1), "t_us": ReplayChunkCodec.tick_to_us(tick - 1),
			"pos": Vector3(0, 0, 0)}, {"completed_laps": lap + 1, "last_lap_s": 1.0,
			"finished_at_s": 2.0 if lap == 1 else 0.0})
	session.finish({"finished_at_s": 2.0})

func _segment_frame(tick: int, pos: Vector3) -> Dictionary:
	return {"tick": tick, "pos": pos, "quat": Quaternion.IDENTITY,
		"vel": Vector3(10, 0, 0), "prog_cm": int(pos.x * 100.0), "steer": 0.0,
		"thr": 1.0, "brk": 0.0, "status": 0, "rpm": 3000, "appear": 1}

func _check_empty_car_selection(seg: SegmentPage, store: ReplayStore) -> bool:
	var spec := TrackCatalog.find_track("harbor_city")
	_select_option(seg._track_picker, TrackCatalog.TRACKS.find(spec))
	await _wait_for_query(seg)
	for cid in seg._car_checks:
		(seg._car_checks[cid] as CheckButton).set_pressed_no_signal(false)
	var opts := seg._current_opts()
	opts["track_id"] = "harbor_city"
	opts["layout_revision"] = spec.layout_revision
	var streams := SegmentQuery.stream_groups(store, opts)
	var cars := {}
	for group in streams:
		for rec in group:
			cars[str((rec as Dictionary).get("car_id", ""))] = true
	var ok := (opts["car_ids"] as Array).is_empty() and cars.is_empty()
	print("S1PROBE opts=%s queried_cars=%s" % [str(opts), str(cars.keys())])
	return ok

func _check_rank_checkbox_sync(seg: SegmentPage) -> bool:
	var sample := {"passage_id": "smoke_single_passage", "duration_us": 1000000,
		"recorded_at_ms": 1000, "recording_ids": ["smoke"], "lap_numbers": [0],
		"car_id": "luce_spider", "driver_name": "smoke", "driver_is_local": true}
	seg._selected.clear()
	seg._all_passages = [sample]
	seg._publish_results()
	var fast := seg._fast_box.find_children("*", "CheckButton", true, false)[0] as CheckButton
	var slow := seg._slow_box.find_children("*", "CheckButton", true, false)[0] as CheckButton
	fast.button_pressed = true
	var after_fast := slow.button_pressed and seg._selected.size() == 1
	slow.button_pressed = false
	var after_slow := not fast.button_pressed and seg._selected.is_empty()
	var ok := after_fast and after_slow
	print("S2PROBE after_fast=%s after_slow=%s selected=%d" % [str(after_fast), str(after_slow), seg._selected.size()])
	seg._selected.clear()
	seg._publish_results()
	return ok

func _check_split_query(seg: SegmentPage, store: ReplayStore) -> bool:
	var spec := TrackCatalog.find_track("harbor_city")
	var plane_a := SegmentQuery.make_plane(Vector3.ZERO, Vector3.RIGHT, 4.0)
	var plane_b := SegmentQuery.make_plane(Vector3(100, 0, 0), Vector3.RIGHT, 4.0)
	var opts := {"track_id": "harbor_city", "layout_revision": spec.layout_revision,
		"car_ids": ["luce_spider"], "include_others": false}
	var two_boundary_full := SegmentQuery.query(store, plane_a, plane_b, opts)
	var groups := SegmentQuery.stream_groups(store, opts)
	var stream_count := (groups[0] as Array).size() if not groups.is_empty() else 0
	seg._track_picker.select(seg._track_picker.get_item_index(TrackCatalog.TRACKS.find(spec)))
	for cid in seg._car_checks:
		(seg._car_checks[cid] as CheckButton).set_pressed_no_signal(cid == "luce_spider")
	seg._plane_a = plane_a
	seg._plane_b = plane_b
	seg._saved_segment_id = ""
	seg._run_query()
	var async_done := await _wait_for_query(seg)
	var two_boundary_async := seg._all_passages.size()
	var one_boundary_b := SegmentQuery.make_plane(Vector3(35, 0, 0), Vector3.RIGHT, 4.0)
	var one_boundary_full := SegmentQuery.query(store, plane_a, one_boundary_b, opts)
	seg._plane_b = one_boundary_b
	seg._run_query()
	async_done = await _wait_for_query(seg) and async_done
	var one_boundary_async := seg._all_passages.size()
	var ok: bool = stream_count == 3 and two_boundary_full["passages"].is_empty() \
		and two_boundary_async == 0 and one_boundary_full["passages"].size() == 1 \
		and one_boundary_async == 1 and async_done
	print("S3PROBE streams=%d across_two_boundaries full=%d async=%d; across_one_boundary full=%d async=%d" % [
		stream_count, two_boundary_full["passages"].size(), two_boundary_async,
		one_boundary_full["passages"].size(), one_boundary_async])
	return ok

func _check_lap_scoped_map_click(seg: SegmentPage, store: ReplayStore) -> bool:
	var target: Dictionary = {}
	for lap in store.laps():
		var rec := store.recording(str((lap as Dictionary).get("recording_id", "")))
		if str(rec.get("race_id", "")) == "smoke_overlap_race" and int(lap.get("lap_number", -1)) == 1:
			target = lap
			break
	if target.is_empty():
		return false
	seg._set_preview_lap(str(target["lap_id"]))
	var first_lap: Dictionary = {}
	for lap in store.laps_of_recording(str(target["recording_id"])):
		if int(lap.get("lap_number", -1)) == 0:
			first_lap = lap
	if first_lap.is_empty():
		return false
	var repeated_pos := Vector3(1, 0, 0)
	# The generated race loops through x=0..11 every lap; use actual decoded frames.
	var repeated_ticks: Array = []
	for frame in seg._preview_track.all_frames():
		if absf((frame["pos"] as Vector3).x - 1.0) < 0.01:
			repeated_ticks.append(int(frame["tick"]))
			repeated_pos = frame["pos"]
	seg._on_map_clicked(Vector2(repeated_pos.x, repeated_pos.z))
	var ok := seg._clock_us >= seg._range_min and seg._clock_us <= seg._range_max
	print("S4PROBE lap=%d repeated_ticks=%s range=[%d,%d] clicked=%d" % [int(target["lap_number"]),
		str(repeated_ticks), seg._range_min, seg._range_max, seg._clock_us])
	return ok

func _mouse_button(pos: Vector2, pressed: bool, device: int = 0) -> InputEventMouseButton:
	var ev := InputEventMouseButton.new()
	ev.button_index = MOUSE_BUTTON_LEFT
	ev.pressed = pressed
	ev.position = pos
	ev.global_position = pos
	ev.device = device
	return ev

func _mouse_move(pos: Vector2, device: int = 0) -> InputEventMouseMotion:
	var ev := InputEventMouseMotion.new()
	ev.position = pos
	ev.global_position = pos
	ev.device = device
	ev.button_mask = MOUSE_BUTTON_MASK_LEFT
	return ev

func _touch_down(pos: Vector2, index: int = 0) -> InputEventScreenTouch:
	var ev := InputEventScreenTouch.new()
	ev.index = index
	ev.position = pos
	ev.pressed = true
	return ev

func _touch_up(pos: Vector2, index: int = 0) -> InputEventScreenTouch:
	var ev := InputEventScreenTouch.new()
	ev.index = index
	ev.position = pos
	ev.pressed = false
	return ev

func _touch_drag(pos: Vector2, index: int = 0) -> InputEventScreenDrag:
	var ev := InputEventScreenDrag.new()
	ev.index = index
	ev.position = pos
	return ev

func _check_plot_drag() -> bool:
	var plot := RoutePlot.new()
	root.add_child(plot)
	plot.size = Vector2(600, 400)
	plot.set_route_points([[0.0, 0.0], [20.0, 0.0], [20.0, 10.0], [0.0, 10.0], [0.0, 0.0]])
	plot.a_point = Vector2(4.0, 0.0)
	plot.b_point = Vector2(16.0, 0.0)
	var events: Array = []
	plot.point_clicked.connect(func(_p: Vector2) -> void: events.append("click"))
	plot.gate_drag_started.connect(func(k: String) -> void: events.append("start:" + k))
	plot.gate_dragged.connect(func(k: String, _p: Vector2) -> void: events.append("drag:" + k))
	plot.gate_drag_ended.connect(func(k: String) -> void: events.append("end:" + k))
	var a_screen := plot.to_screen(plot.a_point)
	var b_screen := plot.to_screen(plot.b_point)
	var target_world := Vector2(8.0, 0.0)
	var target_screen := plot.to_screen(target_world)
	# Mouse drag A: one start, live moves, one end; no map click.
	plot._gui_input(_mouse_button(a_screen, true))
	var press_ok: bool = events == ["start:a"]
	plot._gui_input(_mouse_move(target_screen))
	plot._gui_input(_mouse_button(target_screen, false))
	var release_ok: bool = events == ["start:a", "drag:a", "end:a"]
	plot._gui_input(_mouse_move(target_screen + Vector2(20.0, 0.0)))
	var still_ok: bool = events.size() == 3
	# Pressing away from the gates still reports a map click.
	events.clear()
	var empty_screen := plot.to_screen(Vector2(10.0, 5.0))
	plot._gui_input(_mouse_button(empty_screen, true))
	plot._gui_input(_mouse_button(empty_screen, false))
	var click_ok: bool = events == ["click"]
	# Hit radius: 20px inside, 30px outside.
	events.clear()
	plot._gui_input(_mouse_button(a_screen + Vector2(20.0, 0.0), true))
	plot._gui_input(_mouse_button(a_screen + Vector2(20.0, 0.0), false))
	var near_ok: bool = events == ["start:a", "end:a"]
	events.clear()
	plot._gui_input(_mouse_button(a_screen + Vector2(30.0, 0.0), true))
	plot._gui_input(_mouse_button(a_screen + Vector2(30.0, 0.0), false))
	var far_ok: bool = events == ["click"]
	# Overlap tie picks A; otherwise the nearer gate wins.
	events.clear()
	plot.b_point = plot.a_point
	plot._gui_input(_mouse_button(a_screen, true))
	plot._gui_input(_mouse_button(a_screen, false))
	var tie_ok: bool = events == ["start:a", "end:a"]
	events.clear()
	plot.b_point = Vector2(4.6, 0.0)
	var b_near := plot.to_screen(plot.b_point)
	plot._gui_input(_mouse_button(b_near, true))
	plot._gui_input(_mouse_button(b_near, false))
	var nearest_ok: bool = events == ["start:b", "end:b"]
	plot.b_point = Vector2(16.0, 0.0)
	# Touch drag with a second finger: the second finger must not steal or end it.
	events.clear()
	plot._gui_input(_touch_down(a_screen, 0))
	plot._gui_input(_touch_down(b_screen, 1))
	plot._gui_input(_touch_drag(b_screen + Vector2(40.0, 0.0), 1))
	plot._gui_input(_touch_up(b_screen, 1))
	plot._gui_input(_touch_drag(target_screen, 0))
	plot._gui_input(_touch_up(target_screen, 0))
	var touch_ok: bool = events == ["start:a", "drag:a", "end:a"]
	# Emulated mouse copies from touch are ignored; one touch = one gesture/click.
	events.clear()
	plot._gui_input(_mouse_button(a_screen, true, -1))
	plot._gui_input(_mouse_move(target_screen, -1))
	plot._gui_input(_mouse_button(target_screen, false, -1))
	var emulated_ignored: bool = events.is_empty()
	plot._gui_input(_touch_down(a_screen, 0))
	plot._gui_input(_touch_drag(target_screen, 0))
	plot._gui_input(_touch_up(target_screen, 0))
	var one_touch_ok: bool = events == ["start:a", "drag:a", "end:a"]
	events.clear()
	plot._gui_input(_mouse_button(empty_screen, true, -1))
	plot._gui_input(_touch_down(empty_screen, 0))
	plot._gui_input(_touch_up(empty_screen, 0))
	var single_click_ok: bool = events == ["click"]
	var ok := press_ok and release_ok and still_ok and click_ok and near_ok and far_ok \
		and tie_ok and nearest_ok and touch_ok and emulated_ignored and one_touch_ok \
		and single_click_ok
	print("UISMOKE S6 plot press=%s release=%s still=%s click=%s radius=%s/%s tie=%s nearest=%s touch=%s emulated=%s one_touch=%s single_click=%s" % [
		str(press_ok), str(release_ok), str(still_ok), str(click_ok), str(near_ok), str(far_ok),
		str(tie_ok), str(nearest_ok), str(touch_ok), str(emulated_ignored),
		str(one_touch_ok), str(single_click_ok)])
	root.remove_child(plot)
	plot.queue_free()
	return ok

func _check_timeline_drag() -> bool:
	var timeline := TimelineScrub.new()
	root.add_child(timeline)
	timeline.size = Vector2(600, 56)
	timeline.range_min_us = 0
	timeline.range_max_us = 1000000
	timeline.has_a = true
	timeline.has_b = true
	timeline.a_us = 200000
	timeline.b_us = 600000
	timeline.playhead_us = 0
	var events: Array = []
	timeline.drag_started.connect(func(k: String) -> void: events.append("start:" + k))
	timeline.point_previewed.connect(func(k: String, _us: int) -> void: events.append("preview:" + k))
	timeline.edited.connect(func() -> void: events.append("edited"))
	var y := timeline.size.y * 0.5
	# A drag previews live but only commits on release.
	var a_x := timeline._handle_x(timeline.a_us)
	var target_us := 400000
	var target_x := timeline._handle_x(target_us)
	timeline._gui_input(_mouse_button(Vector2(a_x, y), true))
	var press_ok: bool = events == ["start:a", "preview:a"]
	events.clear()
	timeline._gui_input(_mouse_move(Vector2(target_x, y)))
	var live_ok: bool = events == ["preview:a"] \
		and absi(timeline.a_us - target_us) <= 100 \
		and absi(timeline.playhead_us - target_us) <= 100 and timeline.has_a
	events.clear()
	timeline._gui_input(_mouse_button(Vector2(target_x, y), false))
	var release_ok: bool = events == ["edited"]
	# With playhead == B, grabbing that x must still pick B, not the playhead.
	timeline.playhead_us = timeline.b_us
	events.clear()
	var b_x := timeline._handle_x(timeline.b_us)
	var b_target_us := 800000
	var b_target_x := timeline._handle_x(b_target_us)
	timeline._gui_input(_mouse_button(Vector2(b_x, y), true))
	timeline._gui_input(_mouse_move(Vector2(b_target_x, y)))
	timeline._gui_input(_mouse_button(Vector2(b_target_x, y), false))
	var b_ok: bool = absi(timeline.b_us - b_target_us) <= 100 \
		and absi(timeline.a_us - target_us) <= 100 and timeline.playhead_us == timeline.b_us \
		and events == ["start:b", "preview:b", "preview:b", "edited"]
	# Blank track still scrubs the playhead without touching A/B.
	timeline.a_us = 200000
	timeline.b_us = 600000
	timeline.playhead_us = 0
	events.clear()
	var blank_x := timeline._handle_x(900000)
	var scrub_target_x := timeline._handle_x(950000)
	timeline._gui_input(_mouse_button(Vector2(blank_x, y), true))
	timeline._gui_input(_mouse_move(Vector2(scrub_target_x, y)))
	timeline._gui_input(_mouse_button(Vector2(scrub_target_x, y), false))
	var scrub_ok: bool = timeline.a_us == 200000 and timeline.b_us == 600000 \
		and absi(timeline.playhead_us - 950000) <= 100 \
		and events == ["start:playhead"]
	# Touch drag; emulated mouse copies (device -1) must not add events.
	events.clear()
	var touch_a_x := timeline._handle_x(timeline.a_us)
	var touch_target_us := 300000
	var touch_target_x := timeline._handle_x(touch_target_us)
	timeline._gui_input(_mouse_button(Vector2(touch_a_x, y), true, -1))
	timeline._gui_input(_mouse_move(Vector2(touch_target_x, y), -1))
	timeline._gui_input(_mouse_button(Vector2(touch_target_x, y), false, -1))
	var emulated_ignored: bool = events.is_empty() and timeline.a_us == 200000
	timeline._gui_input(_touch_down(Vector2(touch_a_x, y), 0))
	timeline._gui_input(_touch_drag(Vector2(touch_target_x, y), 0))
	timeline._gui_input(_touch_up(Vector2(touch_target_x, y), 0))
	var touch_ok: bool = events == ["start:a", "preview:a", "preview:a", "edited"] \
		and absi(timeline.a_us - touch_target_us) <= 100
	# Keyboard A/B still sets the point at the playhead and commits the edit.
	timeline.a_us = 200000
	timeline.playhead_us = 500000
	events.clear()
	var key := InputEventKey.new()
	key.keycode = KEY_A
	key.pressed = true
	timeline._gui_input(key)
	var key_ok: bool = events == ["preview:a", "edited"] and timeline.a_us == 500000
	var ok := press_ok and live_ok and release_ok and b_ok and scrub_ok \
		and emulated_ignored and touch_ok and key_ok
	print("UISMOKE S7 timeline press=%s live=%s release=%s b_over_playhead=%s scrub=%s emulated=%s touch=%s key=%s" % [
		str(press_ok), str(live_ok), str(release_ok), str(b_ok), str(scrub_ok),
		str(emulated_ignored), str(touch_ok), str(key_ok)])
	root.remove_child(timeline)
	timeline.queue_free()
	return ok

func _overlap_race_lap(store: ReplayStore, lap_number: int) -> Dictionary:
	for lap in store.laps():
		var rec := store.recording(str((lap as Dictionary).get("recording_id", "")))
		if str(rec.get("race_id", "")) == "smoke_overlap_race" \
				and int(lap.get("lap_number", -1)) == lap_number:
			return lap
	return {}

func _frame_us_at_x(seg: SegmentPage, x: float) -> int:
	for sample in seg._preview_samples:
		var xz: Vector2 = sample["xz"]
		if absf(xz.x - x) < 0.01:
			return int(sample["t_us"])
	return -1

func _set_ab_at(seg: SegmentPage, a_x: float, b_x: float) -> bool:
	var ta := _frame_us_at_x(seg, a_x)
	var tb := _frame_us_at_x(seg, b_x)
	if ta < 0 or tb < 0:
		return false
	seg._timeline.a_us = ta
	seg._timeline.b_us = tb
	seg._timeline.has_a = true
	seg._timeline.has_b = true
	seg._timeline.playhead_us = ta
	seg._timeline.queue_redraw()
	seg._clock_us = ta
	seg._rebuild_planes_from_timeline()
	seg._refresh_preview_marker()
	seg._run_query()
	var done: bool = await _wait_for_query(seg)
	return done and not seg._plane_a.is_empty() and not seg._plane_b.is_empty() \
		and not seg._ab_too_close

func _check_segment_drag(seg: SegmentPage, store: ReplayStore) -> bool:
	var target := _overlap_race_lap(store, 1)
	if target.is_empty():
		print("UISMOKE S5 missing lap fixture")
		return false
	seg._set_preview_lap(str(target["lap_id"]))
	var ok: bool = await _wait_for_query(seg)
	ok = ok and seg._map.size.x > 100.0 and seg._timeline.size.x > 100.0
	if not ok:
		print("UISMOKE S5 setup failed map_size=%s timeline_size=%s" % [
			str(seg._map.size), str(seg._timeline.size)])
		return false
	var step_ok: bool = await _set_ab_at(seg, 2.0, 10.0)
	if not step_ok:
		print("UISMOKE S5 ab setup failed a=%d b=%d too_close=%s" % [
			seg._timeline.a_us, seg._timeline.b_us, str(seg._ab_too_close)])
		return false
	# S5a: drag A on the map. Live during motion; one query on release.
	var q0 := seg._query_counter
	var mode0 := seg._set_mode
	var a_start_us := seg._timeline.a_us
	var b_us0 := seg._timeline.b_us
	var press_pos := seg._map.to_screen(seg._map.a_point)
	var a_target_world := Vector2(4.0, 0.0)
	var a_target_pos := seg._map.to_screen(a_target_world)
	var a_target_us := _frame_us_at_x(seg, 4.0)
	seg._map._gui_input(_mouse_button(press_pos, true))
	var press_ok: bool = seg._set_mode == mode0 and seg._timeline.a_us == a_start_us
	seg._map._gui_input(_mouse_move(a_target_pos))
	var marker_pos: Vector2 = Vector2.INF
	if not seg._map.markers.is_empty():
		marker_pos = seg._map.markers[0]["pos"]
	var map_a_live: bool = seg._timeline.a_us == a_target_us \
		and seg._timeline.playhead_us == a_target_us and seg._clock_us == a_target_us \
		and seg._map.a_point.distance_to(a_target_world) < 0.01 \
		and marker_pos.distance_to(a_target_world) < 0.01 \
		and seg._query_counter == q0 and seg._pending_tasks.is_empty() \
		and seg._set_mode == mode0 and seg._timeline.has_a
	seg._map._gui_input(_mouse_button(a_target_pos, false))
	var map_a_release: bool = seg._query_counter == q0 + 1
	await _wait_for_query(seg)
	var a_plane_after: Vector3 = seg._plane_a.get("center", Vector3.ZERO)
	var b_plane_after: Vector3 = seg._plane_b.get("center", Vector3.ZERO)
	var map_a_commit: bool = a_plane_after.distance_to(Vector3(4, 0, 0)) < 0.01 \
		and b_plane_after.distance_to(Vector3(10, 0, 0)) < 0.01 \
		and seg._timeline.a_us == a_target_us and absi(seg._timeline.b_us - b_us0) <= 1 \
		and seg._ab_label.text.contains("预览通过")
	seg._map._gui_input(_mouse_move(seg._map.to_screen(Vector2(8.0, 0.0))))
	var map_a_stopped: bool = seg._timeline.a_us == a_target_us and seg._query_counter == q0 + 1
	print("UISMOKE S5a map A press=%s live=%s release=%s commit=%s stopped=%s" % [
		str(press_ok), str(map_a_live), str(map_a_release), str(map_a_commit), str(map_a_stopped)])
	ok = ok and press_ok and map_a_live and map_a_release and map_a_commit and map_a_stopped
	# S5b: drag B with the preview dot sitting exactly on B.
	step_ok = await _set_ab_at(seg, 2.0, 10.0)
	ok = ok and step_ok
	seg._timeline.playhead_us = seg._timeline.b_us
	seg._clock_us = seg._timeline.b_us
	seg._refresh_preview_marker()
	seg._timeline.queue_redraw()
	var qb := seg._query_counter
	var a_before_b := seg._timeline.a_us
	var b_start_pos := seg._map.to_screen(seg._map.b_point)
	var b_target_world := Vector2(9.0, 0.0)
	var b_target_pos := seg._map.to_screen(b_target_world)
	var b_target_us := _frame_us_at_x(seg, 9.0)
	seg._map._gui_input(_mouse_button(b_start_pos, true))
	seg._map._gui_input(_mouse_move(b_target_pos))
	var marker_b_pos: Vector2 = Vector2.INF
	if not seg._map.markers.is_empty():
		marker_b_pos = seg._map.markers[0]["pos"]
	var map_b_live: bool = seg._timeline.b_us == b_target_us \
		and seg._timeline.a_us == a_before_b and seg._timeline.playhead_us == b_target_us \
		and seg._clock_us == b_target_us and seg._map.b_point.distance_to(b_target_world) < 0.01 \
		and marker_b_pos.distance_to(b_target_world) < 0.01 and seg._query_counter == qb
	seg._map._gui_input(_mouse_button(b_target_pos, false))
	await _wait_for_query(seg)
	var map_b_commit: bool = seg._query_counter == qb + 1 \
		and (seg._plane_b.get("center", Vector3.ZERO) as Vector3).distance_to(Vector3(9, 0, 0)) < 0.01 \
		and (seg._plane_a.get("center", Vector3.ZERO) as Vector3).distance_to(Vector3(2, 0, 0)) < 0.01 \
		and not seg._ab_too_close
	print("UISMOKE S5b map B live=%s commit=%s" % [str(map_b_live), str(map_b_commit)])
	ok = ok and map_b_live and map_b_commit
	# S5c: drag A on the timeline; the map gate follows live.
	step_ok = await _set_ab_at(seg, 2.0, 10.0)
	ok = ok and step_ok
	var qt := seg._query_counter
	var tl_y := seg._timeline.size.y * 0.5
	var tl_a_x := seg._timeline._handle_x(seg._timeline.a_us)
	var tl_target_us := _frame_us_at_x(seg, 4.0)
	var tl_target_x := seg._timeline._handle_x(tl_target_us)
	seg._timeline._gui_input(_mouse_button(Vector2(tl_a_x, tl_y), true))
	seg._timeline._gui_input(_mouse_move(Vector2(tl_target_x, tl_y)))
	var tl_a_live: bool = absi(seg._timeline.a_us - tl_target_us) <= 100 \
		and seg._map.a_point.distance_to(Vector2(4.0, 0.0)) < 0.01 \
		and seg._clock_us == seg._timeline.a_us \
		and absi(seg._timeline.playhead_us - seg._timeline.a_us) <= 1 \
		and seg._query_counter == qt
	seg._timeline._gui_input(_mouse_button(Vector2(tl_target_x, tl_y), false))
	await _wait_for_query(seg)
	var tl_a_commit: bool = seg._query_counter == qt + 1 \
		and (seg._plane_a.get("center", Vector3.ZERO) as Vector3).distance_to(Vector3(4, 0, 0)) < 0.01 \
		and (seg._plane_b.get("center", Vector3.ZERO) as Vector3).distance_to(Vector3(10, 0, 0)) < 0.01
	print("UISMOKE S5c timeline A live=%s commit=%s" % [str(tl_a_live), str(tl_a_commit)])
	ok = ok and tl_a_live and tl_a_commit
	# S5d: drag B on the timeline.
	step_ok = await _set_ab_at(seg, 2.0, 10.0)
	ok = ok and step_ok
	var qb2 := seg._query_counter
	var a_before_tl_b := seg._timeline.a_us
	var tl_b_x := seg._timeline._handle_x(seg._timeline.b_us)
	var tl_b_target_us := _frame_us_at_x(seg, 9.0)
	var tl_b_target_x := seg._timeline._handle_x(tl_b_target_us)
	seg._timeline._gui_input(_mouse_button(Vector2(tl_b_x, tl_y), true))
	seg._timeline._gui_input(_mouse_move(Vector2(tl_b_target_x, tl_y)))
	var tl_b_live: bool = absi(seg._timeline.b_us - tl_b_target_us) <= 100 \
		and seg._timeline.a_us == a_before_tl_b \
		and seg._map.b_point.distance_to(Vector2(9.0, 0.0)) < 0.01 \
		and seg._clock_us == seg._timeline.b_us and seg._query_counter == qb2
	seg._timeline._gui_input(_mouse_button(Vector2(tl_b_target_x, tl_y), false))
	await _wait_for_query(seg)
	var tl_b_commit: bool = seg._query_counter == qb2 + 1 \
		and (seg._plane_b.get("center", Vector3.ZERO) as Vector3).distance_to(Vector3(9, 0, 0)) < 0.01 \
		and (seg._plane_a.get("center", Vector3.ZERO) as Vector3).distance_to(Vector3(2, 0, 0)) < 0.01
	print("UISMOKE S5d timeline B live=%s commit=%s" % [str(tl_b_live), str(tl_b_commit)])
	ok = ok and tl_b_live and tl_b_commit
	# S5e: starting either kind of drag pauses preview playback.
	step_ok = await _set_ab_at(seg, 2.0, 10.0)
	ok = ok and step_ok
	seg._play_btn.button_pressed = true
	var playing_started: bool = seg._playing_preview and seg._play_btn.text == "⏸ 预览暂停"
	var pause_press := seg._map.to_screen(seg._map.a_point)
	seg._map._gui_input(_mouse_button(pause_press, true))
	var map_paused: bool = not seg._playing_preview and not seg._play_btn.button_pressed \
		and seg._play_btn.text == "▶ 预览播放"
	var held_clock := seg._clock_us
	for i in 3:
		await process_frame
	var map_held: bool = seg._clock_us == held_clock
	seg._map._gui_input(_mouse_button(pause_press, false))
	await _wait_for_query(seg)
	seg._play_btn.button_pressed = true
	var timeline_pressed_playing := seg._playing_preview
	var tl_pause_x := seg._timeline._handle_x(seg._timeline.a_us)
	seg._timeline._gui_input(_mouse_button(Vector2(tl_pause_x, tl_y), true))
	var timeline_paused: bool = not seg._playing_preview and not seg._play_btn.button_pressed \
		and seg._play_btn.text == "▶ 预览播放"
	seg._timeline._gui_input(_mouse_button(Vector2(tl_pause_x, tl_y), false))
	await _wait_for_query(seg)
	print("UISMOKE S5e pause started=%s map=%s/%s timeline=%s/%s" % [
		str(playing_started), str(map_paused), str(map_held),
		str(timeline_pressed_playing), str(timeline_paused)])
	ok = ok and playing_started and map_paused and map_held \
		and timeline_pressed_playing and timeline_paused
	# S5f: A dragged onto B is rejected as too close until pulled apart again.
	step_ok = await _set_ab_at(seg, 2.0, 8.0)
	ok = ok and step_ok
	if seg._preview_track:
		seg._preview_track.recording["track_length_m"] = 12.0
	var qc := seg._query_counter
	var close_start := seg._map.to_screen(seg._map.a_point)
	var close_target := seg._map.to_screen(Vector2(8.0, 0.0))
	seg._map._gui_input(_mouse_button(close_start, true))
	seg._map._gui_input(_mouse_move(close_target))
	seg._map._gui_input(_mouse_button(close_target, false))
	var too_close_ok: bool = seg._ab_too_close and seg._save_btn.disabled \
		and seg._status.text.contains("相距不足 5 m") and seg._query_counter == qc
	var apart_start := seg._map.to_screen(Vector2(8.0, 0.0))
	var apart_pos := seg._map.to_screen(Vector2(2.0, 0.0))
	seg._map._gui_input(_mouse_button(apart_start, true))
	seg._map._gui_input(_mouse_move(apart_pos))
	seg._map._gui_input(_mouse_button(apart_pos, false))
	await _wait_for_query(seg)
	var apart_ok: bool = not seg._ab_too_close and not seg._save_btn.disabled \
		and seg._query_counter == qc + 1 \
		and absi(seg._timeline.a_us - _frame_us_at_x(seg, 2.0)) <= 1 \
		and absi(seg._timeline.b_us - _frame_us_at_x(seg, 8.0)) <= 1
	print("UISMOKE S5f too_close=%s apart=%s" % [str(too_close_ok), str(apart_ok)])
	ok = ok and too_close_ok and apart_ok
	# S5g: switching the preview lap mid-drag cancels the old drag.
	step_ok = await _set_ab_at(seg, 2.0, 10.0)
	ok = ok and step_ok
	var lap0 := _overlap_race_lap(store, 0)
	var sw_start := seg._map.to_screen(seg._map.a_point)
	seg._map._gui_input(_mouse_button(sw_start, true))
	seg._map._gui_input(_mouse_move(seg._map.to_screen(Vector2(3.0, 0.0))))
	seg._set_preview_lap(str(lap0["lap_id"]))
	var sw_wait := await _wait_for_query(seg)
	var q_after := seg._query_counter
	var a_after := seg._timeline.a_us
	var b_after := seg._timeline.b_us
	var drag_cleared: bool = seg._map._drag_gate.is_empty()
	seg._map._gui_input(_mouse_move(seg._map.to_screen(Vector2(5.0, 0.0))))
	seg._map._gui_input(_mouse_button(seg._map.to_screen(Vector2(5.0, 0.0)), false))
	var switch_ok: bool = sw_wait and drag_cleared and seg._query_counter == q_after \
		and seg._timeline.a_us == a_after and seg._timeline.b_us == b_after
	print("UISMOKE S5g lap switch cancels drag=%s" % str(switch_ok))
	ok = ok and switch_ok
	return ok

func _check_no_preview_map_press(seg: SegmentPage) -> bool:
	if not seg._no_preview:
		return false
	var clock0 := seg._clock_us
	var a0 := seg._timeline.a_us
	seg._status.text = ""
	var pos := seg._map.to_screen(Vector2.ZERO)
	seg._map._gui_input(_mouse_button(pos, true))
	seg._map._gui_input(_mouse_move(pos + Vector2(20.0, 0.0)))
	seg._map._gui_input(_mouse_button(pos, false))
	return seg._status.text.contains("暂无可预览") and seg._clock_us == clock0 \
		and seg._timeline.a_us == a0 and seg._map._drag_gate.is_empty()

func _send_escape() -> void:
	var event := InputEventKey.new()
	event.keycode = KEY_ESCAPE
	event.pressed = true
	root.push_input(event)

func _button(parent: Node, caption: String) -> Button:
	for node in parent.find_children("*", "Button", true, false):
		if node.text == caption:
			return node
	return null

func _wait_for_query(seg: SegmentPage) -> bool:
	var timeout := Time.get_ticks_msec() + 5000
	while not seg._pending_tasks.is_empty() and Time.get_ticks_msec() < timeout:
		await process_frame
	return seg._pending_tasks.is_empty()

func _has_passage_from(seg: SegmentPage, lap_id: String) -> bool:
	for passage: Dictionary in seg._all_passages:
		if lap_id in passage.get("lap_ids", []):
			return true
	return false

func _test_track_change(analysis: DrivingAnalysis, store: ReplayStore, ctx: Dictionary) -> bool:
	var seg := analysis._segment_page
	var old_a := seg._plane_a.duplicate()
	var other_course := TrackCatalog.find_track("harbor_city")
	var other := ctx.duplicate()
	other.merge({"track_id": other_course.id, "layout_revision": other_course.layout_revision,
		"practice_id": "smoke_harbor"}, true)
	var session := RecordingSession.new(store, other, 10.0)
	session.begin()
	session.on_physics_sample(_frame(0, 1000.0))
	session.on_lap_boundary({"tick": 1.0, "t_us": ReplayChunkCodec.tick_to_us(1),
		"pos": Vector3(1000, 0, 0)}, {"completed_laps": 0})
	for i in range(1, 301):
		session.on_physics_sample(_frame(i, 1000.0 + i * 0.3))
	session.on_lap_boundary({"tick": 301.0, "t_us": ReplayChunkCodec.tick_to_us(301),
		"pos": Vector3(1090, 0, 0)}, {"completed_laps": 1, "last_lap_s": 5.0})
	session.finish()
	_select_option(seg._track_picker, TrackCatalog.TRACKS.find(other_course))
	var ok := await _wait_for_query(seg)
	ok = ok and not seg._plane_a.is_empty() and seg._plane_a != old_a \
		and (seg._plane_a.get("center", Vector3.ZERO) as Vector3).x >= 1000.0 \
		and seg._saved_segment_id.is_empty()
	# Opening a saved definition with no remaining lap should show the empty state.
	var saved: Dictionary = store.segments()[0].duplicate(true)
	var empty_course := TrackCatalog.find_track("moonlit_pass")
	saved.merge({"track_id": empty_course.id, "layout_revision": empty_course.layout_revision,
		"segment_id": "smoke_empty_segment"}, true)
	store.upsert_segment(saved)
	seg._refresh_saved_picker()
	seg._on_saved_opened(seg._saved_ids.find("smoke_empty_segment"))
	ok = ok and seg._no_preview and not seg._timeline.has_a and seg._all_passages.is_empty()
	print("UISMOKE track and empty saved segment=%s" % str(ok))
	return ok

func _select_option(picker: OptionButton, id: int) -> void:
	var index := picker.get_item_index(id)
	picker.select(index)
	picker.item_selected.emit(index)

func _test_favorite_delete(analysis: DrivingAnalysis, store: ReplayStore, lap_id: String) -> bool:
	analysis._show_tab("library")
	store.set_lap_favorite(lap_id, true)
	analysis._confirm_delete([lap_id], [])
	_button(analysis._modal, "确认删除").pressed.emit()
	var kept := not store.lap(lap_id).is_empty()
	analysis._confirm_delete([lap_id], [])
	var include_favorites := analysis._modal.find_children("*", "CheckButton", true, false)[0] as CheckButton
	include_favorites.button_pressed = true
	_button(analysis._modal, "确认删除").pressed.emit()
	var deleted := store.lap(lap_id).is_empty()
	print("UISMOKE favorite deletion opt-in=%s" % str(kept and deleted))
	return kept and deleted

func _frame(tick: int, x: float) -> Dictionary:
	return {"tick": tick, "pos": Vector3(x, 0, 0), "quat": Quaternion.IDENTITY,
		"vel": Vector3(10, 0, 0), "prog_cm": int(x * 100.0), "steer": 0.0,
		"thr": 1.0, "brk": 0.0, "status": 0, "rpm": 3000, "appear": 1}

func _wipe() -> void:
	_wipe_path(ROOT)

func _wipe_path(path: String) -> void:
	DirAccess.make_dir_recursive_absolute(path)
	var dir := DirAccess.open(path)
	if dir:
		dir.list_dir_begin()
		var name := dir.get_next()
		while name != "":
			if not dir.current_is_dir():
				DirAccess.remove_absolute(ProjectSettings.globalize_path(path + "/" + name))
			name = dir.get_next()
		dir.list_dir_end()
