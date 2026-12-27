extends SceneTree
## Headless wiring smoke: record intent + shadow selection from the menus reaches
## the launched RoadRace through the shared store. Restores user config files.

const ROOT := "user://smoke_main_recording"
const SETTINGS_PATH := "user://driving/settings.json"
const PROFILE_PATH := "user://driver.cfg"

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var settings_backup := _backup(SETTINGS_PATH)
	var profile_backup := _backup(PROFILE_PATH)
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
	for i in 600:
		session.on_physics_sample(_frame(tick, float(i) * 0.15))
		tick += 1
	session.on_lap_boundary({"t_us": ReplayChunkCodec.tick_to_us(tick), "tick": float(tick),
		"pos": Vector3(90, 0, 0), "speed_kph": 36.0},
		{"completed_laps": 1, "last_lap_s": 10.0, "penalty_s": 0.0, "finished_at_s": 0.0})
	session.finish()
	var laps := store.laps()
	if laps.is_empty():
		print("MAINSMOKE FAIL no fixture")
		_restore(SETTINGS_PATH, settings_backup)
		_restore(PROFILE_PATH, profile_backup)
		quit(1)
		return
	var lap_id := str(laps[0]["lap_id"])
	var game: DuskGame = preload("res://main.tscn").instantiate()
	root.add_child(game)
	for i in 5:
		await process_frame
	print("MAINSMOKE home_page=%s" % game.page)
	game.choose("practice")
	await process_frame
	print("MAINSMOKE practice_page=%s record_default=%s" % [
		game.page, str(game.pending_record_practice)])
	var record_toggles := game.menu.find_children("*", "CheckButton", true, false).filter(
		func(node: CheckButton) -> bool: return node.text == "记录本次驾驶")
	var record_control_ok := record_toggles.size() == 1 \
		and (record_toggles[0] as CheckButton).button_pressed == game.pending_record_practice
	if record_control_ok:
		(record_toggles[0] as CheckButton).button_pressed = false
		record_control_ok = not game.pending_record_practice
		(record_toggles[0] as CheckButton).button_pressed = true
		record_control_ok = record_control_ok and game.pending_record_practice
	print("MAINSMOKE record_toggle=%s" % str(game.pending_record_practice))
	game.choose("practice_shadow", lap_id)
	await process_frame
	print("MAINSMOKE shadow=%s saved=%s" % [
		game.shadow_lap_id, str(game.replay_settings.shadow_lap_id)])
	game.choose("practice_start", "twilight_ridge")
	await process_frame
	var deadline := Time.get_ticks_msec() + 20000
	while game.race and not game.race.ready_to_render and Time.get_ticks_msec() < deadline:
		await process_frame
	var ghost_ok := game.race != null and not game.race._shadow_lap.is_empty() \
		and not (game.race._shadow_frames as Array).is_empty()
	var ok := record_control_ok and game.race != null and game.race._record_enabled \
		and game.race._shadow_wanted_lap_id == lap_id \
		and game.race._rec_store_override == game.replay_store and ghost_ok \
		and game.race._rec_settings == game.replay_settings
	print("MAINSMOKE race=%s record=%s shadow=%s shared=%s" % [
		str(game.race != null),
		str(game.race._record_enabled) if game.race else "false",
		str(game.race._shadow_wanted_lap_id) if game.race else "",
		str(game.race._rec_store_override == game.replay_store) if game.race else "false"])
	print("MAINSMOKE ghost_lap=%s ghost_frames=%d" % [
		str(ghost_ok), (game.race._shadow_frames as Array).size() if game.race else 0])
	var countdown_ok := false
	if game.race and game.race.ready_to_render:
		game.race.stage = RoadRace.Stage.RUNNING
		game.race.paused_menu = true
		game.race._ab_start_selection(100.0, 200.0, 7.0)
		var saved_settings := ReplaySettings.new()
		saved_settings.load_local()
		countdown_ok = saved_settings.practice_countdown_s == 7.0 \
			and game.replay_settings.practice_countdown_s == 7.0
		game.replay_settings.save_local()
		saved_settings.load_local()
		countdown_ok = countdown_ok and saved_settings.practice_countdown_s == 7.0
		game.race._ab_clear()
		game.race.hud.clear_overlay()
	print("MAINSMOKE practice countdown survives menu settings save=%s" % str(countdown_ok))
	var solo_restart_ok := await _check_restart(game)
	var ai_restart_ok := false
	if game.race and game.race.ready_to_render:
		var roster := game.race.roster.duplicate(true)
		roster[-1] = {"slot": 1, "name": "AI", "car": "luce_spider", "difficulty": 1}
		game._launch(roster, null, game.race.track_spec, false, true, lap_id)
		deadline = Time.get_ticks_msec() + 20000
		while game.race and not game.race.ready_to_render and Time.get_ticks_msec() < deadline:
			await process_frame
		ai_restart_ok = await _check_restart(game)
		ai_restart_ok = ai_restart_ok and game.race.ai.has(-1)
		game.race.hud.show_pause(true, game.profile)
		for button: Button in game.race.hud.overlay.find_children("*", "Button", true, false):
			ai_restart_ok = ai_restart_ok and button.text != "重新开始"
		game.race.hud.clear_overlay()
	print("MAINSMOKE restart solo=%s with_ai=%s" % [str(solo_restart_ok), str(ai_restart_ok)])
	var navigation_ok := await _analysis_roundtrip(game, laps[0])
	ok = ok and countdown_ok and solo_restart_ok and ai_restart_ok and navigation_ok
	print("MAINSMOKE %s" % ("OK" if ok else "FAIL"))
	root.remove_child(game)
	game.queue_free()
	await process_frame
	await process_frame
	_restore(SETTINGS_PATH, settings_backup)
	_restore(PROFILE_PATH, profile_backup)
	quit(0 if ok else 1)

func _check_restart(game: DuskGame) -> bool:
	if not game.race or not game.race.ready_to_render:
		return false
	var old := game.race
	var roster := old.roster.duplicate(true)
	var track_id := old.track_spec.id
	var recording := old._record_enabled
	var shadow := old._shadow_wanted_lap_id
	old.stage = RoadRace.Stage.RUNNING
	old.elapsed = 17.0
	var esc := InputEventKey.new()
	esc.keycode = KEY_ESCAPE
	esc.pressed = true
	if not old.key(esc) or not old.hud.overlay:
		return false
	var clicked := false
	for button: Button in old.hud.overlay.find_children("*", "Button", true, false):
		if button.text == "重新开始":
			button.pressed.emit()
			clicked = true
			break
	if not clicked or game.race == old:
		return false
	var deadline := Time.get_ticks_msec() + 20000
	while game.race and not game.race.ready_to_render and Time.get_ticks_msec() < deadline:
		await process_frame
	return game.race != null and game.race.ready_to_render and game.race.track_spec.id == track_id \
		and game.race.roster == roster and game.race.elapsed < 0.1 and not game.race.paused_menu \
		and game.race._record_enabled == recording and game.race._shadow_wanted_lap_id == shadow \
		and (not is_instance_valid(old) or not old.is_inside_tree())

func _analysis_roundtrip(game: DuskGame, lap: Dictionary) -> bool:
	if not game.race or not game.race.ready_to_render:
		return false
	# Feed a known recorded result through the real HUD button and main scene.
	game.race.last_replay_scope = {"recording_id": str(lap["recording_id"])}
	game.race.show_results([])
	for node in game.race.hud.overlay.find_children("*", "Button", true, false):
		if node.text == "分析本次":
			node.pressed.emit()
			break
	await process_frame
	var analysis := game.analysis_ui
	if game.page != "analysis" or not analysis or game.race or game.showroom or (game.menu and game.menu.visible):
		return false
	var scoped := analysis._detail_lap_id == str(lap["lap_id"])
	analysis._show_tab("storage")
	analysis._confirm_clear_all()
	game._back() # Same dispatch the Android back notification uses.
	var modal_closed := analysis._modal == null and game.page == "analysis" \
		and analysis._storage_box.is_visible_in_tree()
	game._back()
	var home_returned := game.page == "home" and game.menu.visible and game.analysis_ui == null
	await process_frame
	home_returned = home_returned and not is_instance_valid(analysis)
	var old_showroom := game.showroom
	game.replay_settings.replay_music_enabled = true
	game.choose("analysis")
	await process_frame
	analysis = game.analysis_ui
	var reopened := analysis._lib_box.is_visible_in_tree() and analysis._detail_lap_id.is_empty() \
		and analysis._topn == 5 and not analysis._player._layer.visible \
		and game.showroom == null and not is_instance_valid(old_showroom)
	for node in analysis._list_box.find_children("*", "Button", true, false):
		if node.text == "回放":
			node.pressed.emit()
			break
	await process_frame
	var player := analysis._player
	var replay_opened := player.is_open() and root.get_camera_3d() == player._camera and game.showroom == null
	var track_music := TrackCatalog.get_track("twilight_ridge").music
	var music_ok := player._music_button.visible and player._music.playing \
		and is_equal_approx(player._music.stream.get_length(), track_music.get_length())
	player._toggle_play()
	music_ok = music_ok and player._music.stream_paused
	player._music_button.button_pressed = false
	await process_frame
	var reloaded := ReplaySettings.new()
	reloaded.load_local()
	music_ok = music_ok and not player._music.playing and not reloaded.replay_music_enabled
	game._back()
	var replay_closed := game.page == "analysis" and not player.is_open() \
		and player._music.stream == null and root.get_camera_3d() == null
	game._back()
	home_returned = home_returned and game.page == "home" and game.menu.is_visible_in_tree() and game.showroom != null
	print("MAINSMOKE track music toggles and saves outside the recording=%s" % str(music_ok))
	print("MAINSMOKE scoped=%s modal_closed=%s home_returned=%s reopened=%s replay_opened=%s replay_closed=%s"
		% [scoped, modal_closed, home_returned, reopened, replay_opened, replay_closed])
	return scoped and modal_closed and home_returned and reopened and replay_opened and replay_closed and music_ok

func _frame(tick: int, x: float) -> Dictionary:
	return {"tick": tick, "pos": Vector3(x, 0, 0), "quat": Quaternion.IDENTITY,
		"vel": Vector3(10, 0, 0), "prog_cm": int(x * 100.0), "steer": 0.0,
		"thr": 1.0, "brk": 0.0, "status": 0, "rpm": 3000, "appear": 1}

func _backup(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {"exists": false, "bytes": PackedByteArray()}
	return {"exists": true, "bytes": FileAccess.get_file_as_bytes(path)}

func _restore(path: String, backup: Dictionary) -> void:
	if not bool(backup.get("exists", false)):
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
		return
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f:
		f.store_buffer(backup["bytes"])
		f.close()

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
