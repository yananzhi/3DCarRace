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
	# A newer, much shorter recording has crossed A/B but not the finish line.
	for i in 60:
		session.on_physics_sample(_frame(tick, float(i)))
		tick += 1
	session.finish()
	var recs := store.recordings()
	var laps := store.laps()
	var incomplete_id := ""
	for lap in laps:
		if lap["status"] == "incomplete":
			incomplete_id = str(lap["lap_id"])
	print("UISMOKE records=%d laps=%d" % [recs.size(), laps.size()])
	if laps.size() != 4 or incomplete_id.is_empty():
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
		and not analysis._player._layer.visible
	print("UISMOKE layout panel=%s lib_h=%.0f rows=%d player_layer=%s" % [
		str(analysis._panel.size), analysis._lib_box.size.y,
		analysis._list_box.get_child_count(), str(analysis._player._layer.visible)])
	analysis._show_tab("segment")
	var seg := analysis._segment_page
	var query_ok := await _wait_for_query(seg)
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
		and analysis._driver_filter.is_empty() and analysis._sort_mode == 0 \
		and analysis._topn == 5 and analysis._list_box.get_child_count() == 3
	print("UISMOKE reset view_laps=%s mode=[%s] kind=%d date=%d rows=%d" % [
		str(analysis._view_laps), analysis._mode_filter, analysis._kind_filter,
		analysis._date_filter, analysis._list_box.get_child_count()])
	# The newest unfinished lap must not displace any of the three complete laps.
	_select_option(analysis._topn_picker, 3)
	await process_frame
	var topn_ok := analysis._visible_lap_ids.size() == 3 \
		and not analysis._visible_lap_ids.has(incomplete_id)
	print("UISMOKE top3 complete_only=%s" % str(topn_ok))
	_select_option(analysis._topn_picker, 0)
	var all_ok := analysis._visible_lap_ids.size() == 4 \
		and analysis._visible_lap_ids.has(incomplete_id)
	print("UISMOKE unlimited includes unfinished=%s" % str(all_ok))
	_select_option(analysis._topn_picker, 5)
	await process_frame
	analysis._show_tab("storage")
	_button(analysis, "找未完成记录").pressed.emit()
	var quick_ok := analysis._view_laps_btn.button_pressed and analysis._topn == 0 \
		and analysis._visible_lap_ids.size() == 1 and analysis._visible_lap_ids.has(incomplete_id)
	analysis._show_tab("storage")
	_button(analysis, "查看全部记录").pressed.emit()
	quick_ok = quick_ok and analysis._visible_lap_ids.size() == 4
	print("UISMOKE storage shortcuts=%s" % str(quick_ok))
	analysis._show_tab("segment")
	_select_option(seg._topn_picker, 0)
	seg._inc_incomplete.button_pressed = true
	var segment_top_ok := await _wait_for_query(seg)
	segment_top_ok = segment_top_ok and _has_passage_from(seg, incomplete_id)
	_select_option(seg._topn_picker, 5)
	query_ok = await _wait_for_query(seg) and query_ok
	segment_top_ok = segment_top_ok and not _has_passage_from(seg, incomplete_id)
	print("UISMOKE segment Top N excludes unfinished=%s" % str(segment_top_ok))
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
	var cancel := InputEventJoypadButton.new()
	cancel.button_index = JOY_BUTTON_B
	cancel.pressed = true
	root.push_input(cancel)
	await process_frame
	var joypad_ok := not player.is_open() and not player._layer.visible
	print("UISMOKE joypad back=%s" % str(joypad_ok))
	var track_ok := await _test_track_change(analysis, store, ctx)
	var delete_ok := _test_favorite_delete(analysis, store, lap_id)
	var ok := layout_ok and reset_ok and topn_ok and all_ok and quick_ok \
		and player_layer_hidden and player_layer_shown and input_ok and joypad_ok \
		and query_ok and passages == 3 and segment_top_ok and reopened_segment and segment_ok \
		and track_ok and delete_ok
	analysis._show_tab("library")
	await process_frame
	print("UISMOKE %s" % ("OK" if ok else "FAIL"))
	root.remove_child(analysis)
	analysis.queue_free()
	await process_frame
	quit(0 if ok else 1)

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
