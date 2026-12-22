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
	game.choose("practice_record_toggle", true)
	print("MAINSMOKE record_toggle=%s" % str(game.pending_record_practice))
	game.choose("practice_shadow", lap_id)
	await process_frame
	print("MAINSMOKE shadow=%s saved=%s" % [
		game.shadow_lap_id, str(game.replay_settings.shadow_lap_id)])
	game.choose("practice_start", "twilight_ridge")
	await process_frame
	await process_frame
	var ghost_ok := game.race != null and not game.race._shadow_lap.is_empty() \
		and not (game.race._shadow_frames as Array).is_empty()
	var ok := game.race != null and game.race._record_enabled \
		and game.race._shadow_wanted_lap_id == lap_id \
		and game.race._rec_store_override == game.replay_store and ghost_ok
	print("MAINSMOKE race=%s record=%s shadow=%s shared=%s" % [
		str(game.race != null),
		str(game.race._record_enabled) if game.race else "false",
		str(game.race._shadow_wanted_lap_id) if game.race else "",
		str(game.race._rec_store_override == game.replay_store) if game.race else "false"])
	print("MAINSMOKE ghost_lap=%s ghost_frames=%d" % [
		str(ghost_ok), (game.race._shadow_frames as Array).size() if game.race else 0])
	print("MAINSMOKE %s" % ("OK" if ok else "FAIL"))
	root.remove_child(game)
	game.queue_free()
	await process_frame
	_restore(SETTINGS_PATH, settings_backup)
	_restore(PROFILE_PATH, profile_backup)
	quit(0 if ok else 1)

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
