class_name DuskGame
extends Node

const ChallengeScore := preload("res://game/challenge/challenge_score.gd")

var network: RaceLan
var profile := DriverProfile.new()
var canvas: CanvasLayer
var showroom: CarShowroom
var menu: GameMenu
var race: RoadRace
var page := "home"
var garage_from := "home"
var preview_car: CarSpec
var garage_lamps := true
var garage_brake := false
var message := ""
var _notice_timer: Timer
var _drift_tutorial: DriftTutorial
var _paused_before_tutorial := false
# Driving analysis (Agent C): shared store/settings + per-entry recording intent.
var replay_store := ReplayStore.new()
var replay_settings := ReplaySettings.new()
var analysis_ui: DrivingAnalysis
var pending_record_practice := true
var pending_record_room := false
var shadow_lap_id := ""
var challenge_recent_id := ""

func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	var movie_arg := args.find(ReplayVideoExport.RENDER_ARG)
	if movie_arg >= 0:
		_render_replay_video(args[movie_arg + 1] if movie_arg + 1 < args.size() else "")
		return
	if "--replay-selftest" in OS.get_cmdline_user_args():
		# Packaging diagnostic: proves the exported build loaded the SQLite
		# GDExtension and can open a schema. Uses a scratch store, then exits.
		ReplayStore.root_override = "user://replay_selftest"
		var selftest_store := ReplayStore.new()
		var sqlite_ok := ClassDB.class_exists("SQLite")
		var schema_ok := sqlite_ok and selftest_store.schema_supported() and selftest_store.last_error.is_empty()
		print("REPLAY_SELFTEST sqlite=%s schema=%s" % [sqlite_ok, schema_ok])
		get_tree().quit(0 if schema_ok else 1)
		return
	replay_settings.load_local()
	shadow_lap_id = replay_settings.shadow_lap_id
	profile.load_local()
	profile.reconcile_laps(replay_store)
	preview_car = CarCatalog.get_car(profile.car_id)
	profile.car_id = preview_car.id
	# Leave headroom when music and race effects peak together.
	var limiter := AudioEffectHardLimiter.new()
	limiter.ceiling_db = -1.0
	AudioServer.add_bus_effect(0, limiter)
	_apply_volume()
	_apply_quality()
	if profile.fullscreen and DisplayServer.get_name() != "headless":
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
	network = RaceLan.new()
	network.name = "LAN"
	add_child(network)
	network.lobby_changed.connect(_lobby_changed)
	network.notice.connect(_notice)
	network.race_opened.connect(_launch_online)
	network.countdown_started.connect(func() -> void:
		if race: race.begin_countdown()
	)
	network.player_left.connect(func(id: int) -> void:
		if race: race.remove_driver(id)
	)
	network.input_received.connect(func(id: int, seq: int, frame: Array) -> void:
		if race: race.accept_input(id, seq, frame)
	)
	network.snapshot_received.connect(func(frame: Dictionary) -> void:
		if race: race.accept_snapshot(frame)
	)
	network.race_finished.connect(func(ranking: Array) -> void:
		if race: race.show_results(ranking)
	)
	network.back_to_room.connect(_back_to_room)
	_notice_timer = Timer.new()
	_notice_timer.one_shot = true
	_notice_timer.wait_time = 9.0
	_notice_timer.timeout.connect(_clear_notice)
	add_child(_notice_timer)
	canvas = CanvasLayer.new()
	add_child(canvas)
	if OS.has_feature("android"):
		get_viewport().size_changed.connect(_fit_menu)
		get_viewport().size_changed.connect(_fit_tutorial)
	_show_page("home")

func _render_replay_video(path: String) -> void:
	var request: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not request is Dictionary or not request.get("spec") is Dictionary \
			or not request.get("movie") is Dictionary or str(request.get("store", "")).is_empty():
		push_error("Invalid replay video request.")
		get_tree().quit(1)
		return
	replay_store.set_root(str(request["store"]))
	replay_store.set_read_only(true)
	profile.quality = int(request.get("quality", 0))
	profile.volume = float(request.get("volume", 1.0))
	profile.music_volume = float(request.get("music_volume", DriverProfile.MUSIC_VOLUME_DEFAULT))
	profile.music_enabled = bool(request.get("music", true))
	_apply_volume()
	var player := ReplayPlayer.new()
	add_child(player)
	player.open(replay_store, profile, request["spec"], null, request["movie"])
	if player._tracks.is_empty():
		get_tree().quit(1)
		return
	var ready := FileAccess.open(path.get_base_dir().path_join("ready"), FileAccess.WRITE)
	if ready == null:
		get_tree().quit(1)
	else:
		ready.store_string("ready")
		ready.close()

func _show_page(where: String) -> void:
	_discard_analysis()
	page = where
	_apply_quality()
	get_viewport().msaa_3d = Viewport.MSAA_2X if profile.quality > 0 else Viewport.MSAA_DISABLED
	_discard_race()
	if not showroom:
		showroom = CarShowroom.new()
		add_child(showroom)
		showroom.setup(CarCatalog.get_car(profile.car_id), profile.quality, profile.paint_for(profile.car_id))
	if not menu:
		menu = GameMenu.new()
		menu.mouse_filter = Control.MOUSE_FILTER_IGNORE
		canvas.add_child(menu)
		_fit_menu()
		menu.action.connect(choose)
	showroom.set_garage(where == "garage")
	menu.show_page(where, {
		"car": CarCatalog.get_car(profile.car_id),
		"preview_car": preview_car,
		"roster": network.roster,
		"host": network.mode == RaceLan.Mode.HOST,
		"bot_levels": network.bot_levels,
		"default_bot_level": network.default_bot_level,
		"room_track": TrackCatalog.get_track(network.track_id),
		"room_laps": network.race_laps,
		"room_damage": network.body_damage,
		"can_start": network.can_start(),
		"me": network.local_id(),
		"quality": profile.quality,
		"volume": profile.volume,
		"profile": profile,
		"fullscreen": profile.fullscreen,
		"notice": message,
		"replay_store": replay_store,
		"replay_settings": replay_settings,
		"record_practice": pending_record_practice,
		"practice_track_id": profile.practice_track_id,
		"record_room": pending_record_room,
		"shadow_lap_id": shadow_lap_id,
		"challenge_recent_id": challenge_recent_id,
	})
	menu.show()

func choose(event: String, value: Variant = null) -> void:
	match event:
		"match":
			message = ""
			pending_record_room = false
			network.quick_match(profile.car_id, profile.paint_for(profile.car_id))
		"host":
			message = ""
			pending_record_room = false
			network.open_room(profile.car_id, profile.paint_for(profile.car_id), profile.body_damage)
		"practice":
			message = ""
			_validate_shadow()
			_show_page("practice_tracks")
		"challenge_tracks":
			_show_page("challenge_tracks")
		"challenge_recent":
			var course := TrackCatalog.find_track(str(value))
			if course and course.has_challenge() and profile.challenge_history(course).has("recent"):
				challenge_recent_id = course.id
				_show_page("challenge_recent")
		"challenge_start":
			_launch_challenge(TrackCatalog.find_track(str(value)))
		"practice_record_toggle":
			pending_record_practice = bool(value)
		"practice_select_track":
			profile.practice_track_id = str(value)
			profile.save_local()
			_show_page("practice_tracks")
		"practice_car":
			if CarCatalog.has_car(str(value)):
				profile.car_id = str(value)
				profile.save_local()
				_show_page("practice_tracks")
		"practice_shadow":
			shadow_lap_id = str(value)
			replay_settings.shadow_lap_id = shadow_lap_id
			replay_settings.save_local()
			message = ""
			if menu:
				menu.refresh_shadow(shadow_lap_id)
				menu.clear_toast()
		"room_record_toggle":
			pending_record_room = bool(value)
		"analysis":
			_open_analysis({})
		"analyze_last", "export_last":
			_open_analysis_from_race(event == "export_last")
		"analysis_back":
			_back()
		"restart_race":
			_restart_local_race()
		"practice_start", "free_flight":
			var course := TrackCatalog.find_track(str(value))
			if course:
				var free := event == "free_flight"
				if free and (not course.free_flight or not CarCatalog.get_car(profile.car_id).aero):
					return
				profile.practice_track_id = course.id
				profile.save_local()
				var chosen_shadow := ""
				if not free and not shadow_lap_id.is_empty():
					var shadow_lap := replay_store.lap(shadow_lap_id)
					if not shadow_lap.is_empty():
						var shadow_rec := replay_store.recording(
							str(shadow_lap.get("recording_id", "")))
						if str(shadow_rec.get("track_id", "")) == course.id \
								and int(shadow_rec.get("layout_revision", 1)) == course.layout_revision \
								and CarCatalog.has_car(str(shadow_rec.get("car_id", ""))):
							chosen_shadow = shadow_lap_id
				_launch({1: {"slot": 0, "name": "车手 01", "car": profile.car_id,
					"paint": profile.paint_for(profile.car_id)}}, null, course, free,
					pending_record_practice, chosen_shadow)
		"garage":
			garage_from = page
			preview_car = CarCatalog.get_car(profile.car_id)
			showroom.show_car(preview_car, profile.paint_for(preview_car.id))
			garage_lamps = true
			garage_brake = false
			_show_page("garage")
		"cycle_car":
			var i := CarCatalog.CARS.find(preview_car)
			preview_car = CarCatalog.CARS[posmod(i + int(value), CarCatalog.CARS.size())]
			showroom.show_car(preview_car, profile.paint_for(preview_car.id))
			garage_lamps = true
			garage_brake = false
			_show_page("garage")
		"garage_wings":
			showroom.set_wings(bool(value))
		"garage_lights":
			garage_lamps = not garage_lamps
			if showroom.car:
				showroom.car.apply_lights(garage_lamps, garage_brake)
		"garage_brakes":
			garage_brake = not garage_brake
			if showroom.car:
				showroom.car.apply_lights(garage_lamps, garage_brake)
			if garage_brake:
				showroom.rear_view()
		"garage_paint":
			if page == "garage" and CarCatalog.has_paint(str(value)):
				var paint := str(value)
				profile.set_paint(preview_car.id, paint)
				showroom.change_paint(paint)
				if preview_car.id == profile.car_id:
					network.select_car(profile.car_id, paint)
				menu.refresh_paint(paint)
		"confirm_car":
			if not network.can_select_car(str(value)):
				_notice("房间里有车手缺少这辆车，请换车或使用同一版本。")
				return
			profile.car_id = str(value)
			profile.save_local()
			network.select_car(profile.car_id, profile.paint_for(profile.car_id))
			_back()
		"back":
			_back()
		"settings":
			_show_page("settings")
		"drift_help":
			_show_drift_tutorial()
		"key_settings":
			_show_page("key_settings")
		"keyboard_steering":
			_show_page("keyboard_steering")
		"quality":
			profile.quality = int(value)
			profile.save_local()
			_apply_quality()
			_show_page("settings")
		"volume":
			profile.volume = float(value)
			profile.save_local()
			_apply_volume()
		"fullscreen":
			profile.fullscreen = not profile.fullscreen
			if DisplayServer.get_name() != "headless":
				DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN if profile.fullscreen else DisplayServer.WINDOW_MODE_WINDOWED)
			profile.save_local()
			_show_page("settings")
		"ready":
			network.toggle_ready()
		"start":
			network.start_race()
		"room_track":
			network.select_track(str(value))
		"room_laps":
			network.set_race_laps(int(value))
		"body_damage":
			profile.set_body_damage(bool(value))
		"show_lap_rank":
			profile.set_show_lap_rank(bool(value))
		"room_damage":
			if network.mode == RaceLan.Mode.HOST:
				profile.set_body_damage(bool(value))
				network.set_body_damage(bool(value))
		"bots":
			network.adjust_bots(int(value))
		"difficulty":
			network.set_difficulty(int(value))
		"bot_difficulty":
			var selection: Vector2i = value
			network.set_bot_difficulty(selection.x, selection.y)
		"leave":
			message = ""
			pending_record_room = false
			network.close_room(false)
			_show_page("home")
		"quit":
			network.close_room(false)
			get_tree().quit()

func _validate_shadow() -> void:
	if shadow_lap_id.is_empty():
		return
	var lap := replay_store.lap(shadow_lap_id)
	if lap.is_empty() or bool(lap.get("trace_deleted", false)):
		shadow_lap_id = ""
		replay_settings.shadow_lap_id = ""
		replay_settings.save_local()
		_notice("所选影子已删除，请重新选择。")

func _open_analysis(scope: Dictionary) -> void:
	if analysis_ui:
		return
	_discard_race()
	_discard_showroom()
	page = "analysis"
	_apply_quality()
	analysis_ui = DrivingAnalysis.new()
	canvas.add_child(analysis_ui)
	analysis_ui.closed.connect(_close_analysis)
	analysis_ui.shadow_chosen.connect(func(lap_id: String) -> void:
		shadow_lap_id = lap_id)
	_fit_menu()
	if menu:
		menu.hide()
	analysis_ui.open_with(profile, replay_store, replay_settings, scope)

func _open_analysis_from_race(export_first := false) -> void:
	var scope: Dictionary = race.last_replay_scope.duplicate() if race else {}
	if race and not race.is_practice:
		network.close_room(false)
	_open_analysis(scope)
	if export_first and analysis_ui:
		analysis_ui.focus_recording_for_export(scope)

func _close_analysis() -> void:
	_show_page("home")

func _discard_analysis() -> void:
	if not analysis_ui:
		return
	var old := analysis_ui
	analysis_ui = null
	canvas.remove_child(old)
	old.queue_free()

func _discard_race() -> void:
	if race:
		remove_child(race)
		race.queue_free()
		race = null

func _discard_showroom() -> void:
	if showroom:
		remove_child(showroom)
		showroom.queue_free()
		showroom = null

func _back() -> void:
	match page:
		"analysis":
			analysis_ui.go_back()
		"garage":
			showroom.show_car(CarCatalog.get_car(profile.car_id), profile.paint_for(profile.car_id))
			_show_page(garage_from)
		"settings", "practice_tracks", "challenge_tracks":
			_show_page("home")
		"challenge_recent":
			_show_page("challenge_tracks")
		"key_settings", "keyboard_steering":
			_show_page("settings")
		"room", "find":
			choose("leave")

func _lobby_changed() -> void:
	if page == "analysis":
		return
	match network.mode:
		RaceLan.Mode.IDLE:
			_show_page("home")
		RaceLan.Mode.HOST, RaceLan.Mode.CLIENT:
			if not race and page != "garage":
				_show_page("room")
		RaceLan.Mode.SCANNING, RaceLan.Mode.CONNECTING:
			_show_page("find")

func _notice(reason: String) -> void:
	message = reason
	if page != "analysis":
		_show_page(page if network.mode in [RaceLan.Mode.HOST, RaceLan.Mode.CLIENT] else "home")
	_notice_timer.start()

func _clear_notice() -> void:
	message = ""
	if is_instance_valid(menu):
		menu.clear_toast()
	if not race and page in ["home", "room", "garage"]:
		_show_page(page)

func _launch_online(entries: Dictionary, track_id: String) -> void:
	_launch(entries, network, TrackCatalog.find_track(track_id), false, pending_record_room)

func _restart_local_race() -> void:
	if not race or not race.is_practice or not race.ready_to_render:
		return
	if race.challenge:
		if race.stage == RoadRace.Stage.RESULTS:
			_launch_challenge(race.track_spec)
		return
	_launch(race.roster.duplicate(true), null, race.track_spec, race.track.free_flight,
		race._record_enabled, race._shadow_wanted_lap_id)

func _launch_challenge(course: TrackSpec) -> void:
	if not course or not course.has_challenge() or not CarCatalog.has_car(ChallengeScore.CAR_ID):
		return
	_launch({1: {"slot": 0, "name": "车手 01", "car": ChallengeScore.CAR_ID,
		"paint": profile.paint_for(ChallengeScore.CAR_ID)}}, null, course, false, false, "", true)

func _launch(entries: Dictionary, lan: RaceLan, course: TrackSpec, free := false,
		record_enabled := false, shadow_lap := "", challenge_mode := false) -> void:
	_close_drift_tutorial()
	_discard_analysis()
	_discard_race()
	page = "race"
	_apply_quality()
	if menu:
		canvas.remove_child(menu)
		menu.queue_free()
		menu = null
	_discard_showroom()
	race = RoadRace.new()
	add_child(race)
	race.action.connect(choose)
	race.setup(entries, lan, profile, canvas, course, free, record_enabled, shadow_lap,
		replay_store, challenge_mode, replay_settings)

func _back_to_room() -> void:
	pending_record_room = false
	_show_page("room")

func _apply_volume() -> void:
	AudioServer.set_bus_volume_db(0, linear_to_db(maxf(0.001, profile.volume)))
	AudioServer.set_bus_mute(0, profile.volume <= 0.001)

func _apply_quality() -> void:
	var viewport := get_viewport()
	viewport.msaa_3d = Viewport.MSAA_DISABLED
	viewport.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
	viewport.scaling_3d_scale = 1.0 if page != "race" or profile.quality > 0 else 0.75

func _input(event: InputEvent) -> void:
	if _drift_tutorial:
		if event is InputEventKey and event.pressed and not event.echo \
				and RaceKeyBindings.event_code(event) == KEY_ESCAPE:
			get_viewport().set_input_as_handled()
			_close_drift_tutorial()
		return
	if race and event is InputEventKey and race.key(event):
		get_viewport().set_input_as_handled()

func _unhandled_key_input(event: InputEvent) -> void:
	if page != "analysis" and not _drift_tutorial and not race \
			and event is InputEventKey and event.pressed and not event.echo \
			and RaceKeyBindings.event_code(event) == KEY_ESCAPE:
		_back()

func _fit_menu() -> void:
	if is_instance_valid(menu):
		RaceUI.fit_android_safe_area(menu)
	if is_instance_valid(analysis_ui):
		RaceUI.fit_android_safe_area(analysis_ui)

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST and OS.has_feature("android"):
		if _drift_tutorial:
			_close_drift_tutorial()
		elif race:
			race.toggle_pause()
		else:
			_back()

func _show_drift_tutorial() -> void:
	if _drift_tutorial or (race and (not race.is_practice or not race.ready_to_render)):
		return
	if race:
		_paused_before_tutorial = race.paused_menu
		race.paused_menu = true
		race.hud.hide()
	elif menu:
		menu.hide()
	_drift_tutorial = DriftTutorial.new()
	canvas.add_child(_drift_tutorial)
	_fit_tutorial()
	var car := preview_car if page == "garage" else CarCatalog.get_car(profile.car_id)
	if race:
		car = race.cars[race.id].spec
	_drift_tutorial.setup(profile.keys, car.uses_overdrive())
	_drift_tutorial.closed.connect(_close_drift_tutorial)

func _fit_tutorial() -> void:
	if _drift_tutorial:
		RaceUI.fit_android_safe_area(_drift_tutorial)

func _close_drift_tutorial() -> void:
	if not _drift_tutorial:
		return
	canvas.remove_child(_drift_tutorial)
	_drift_tutorial.queue_free()
	_drift_tutorial = null
	if race and race.is_practice:
		race.paused_menu = _paused_before_tutorial
		race.hud.show()
	elif menu:
		menu.show()
