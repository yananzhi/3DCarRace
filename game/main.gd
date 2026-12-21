class_name DuskGame
extends Node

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

func _ready() -> void:
	profile.load_local()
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

func _show_page(where: String) -> void:
	page = where
	_apply_quality()
	get_viewport().msaa_3d = Viewport.MSAA_2X if profile.quality > 0 else Viewport.MSAA_DISABLED
	if race:
		remove_child(race)
		race.queue_free()
		race = null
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
	})

func choose(event: String, value: Variant = null) -> void:
	match event:
		"match":
			message = ""
			network.quick_match(profile.car_id, profile.paint_for(profile.car_id))
		"host":
			message = ""
			network.open_room(profile.car_id, profile.paint_for(profile.car_id), profile.body_damage)
		"practice":
			message = ""
			_show_page("practice_tracks")
		"practice_start", "free_flight":
			var course := TrackCatalog.find_track(str(value))
			if course:
				var free := event == "free_flight"
				if free and (not course.free_flight or not CarCatalog.get_car(profile.car_id).aero):
					return
				profile.practice_track_id = course.id
				profile.save_local()
				_launch({1: {"slot": 0, "name": "车手 01", "car": profile.car_id,
					"paint": profile.paint_for(profile.car_id)}}, null, course, free)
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
			network.close_room(false)
			_show_page("home")
		"quit":
			network.close_room(false)
			get_tree().quit()

func _back() -> void:
	match page:
		"garage":
			showroom.show_car(CarCatalog.get_car(profile.car_id), profile.paint_for(profile.car_id))
			_show_page(garage_from)
		"settings", "practice_tracks":
			_show_page("home")
		"key_settings", "keyboard_steering":
			_show_page("settings")
		"room", "find":
			choose("leave")

func _lobby_changed() -> void:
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
	_show_page(page if network.mode in [RaceLan.Mode.HOST, RaceLan.Mode.CLIENT] else "home")
	_notice_timer.start()

func _clear_notice() -> void:
	message = ""
	if not race and page in ["home", "room", "garage"]:
		_show_page(page)

func _launch_online(entries: Dictionary, track_id: String) -> void:
	_launch(entries, network, TrackCatalog.find_track(track_id))

func _launch(entries: Dictionary, lan: RaceLan, course: TrackSpec, free := false) -> void:
	_close_drift_tutorial()
	page = "race"
	_apply_quality()
	if menu:
		canvas.remove_child(menu)
		menu.queue_free()
		menu = null
	if showroom:
		remove_child(showroom)
		showroom.queue_free()
		showroom = null
	race = RoadRace.new()
	add_child(race)
	race.action.connect(choose)
	race.setup(entries, lan, profile, canvas, course, free)

func _back_to_room() -> void:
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
	if not _drift_tutorial and not race and event is InputEventKey and event.pressed and not event.echo \
			and RaceKeyBindings.event_code(event) == KEY_ESCAPE:
		_back()

func _fit_menu() -> void:
	if is_instance_valid(menu):
		RaceUI.fit_android_safe_area(menu)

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
