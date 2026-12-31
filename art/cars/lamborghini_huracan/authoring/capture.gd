extends SceneTree

const CAR := "lamborghini_huracan"
const SHOTS := "res://art/cars/lamborghini_huracan/authoring/previews/"

func _initialize() -> void:
	call_deferred("_run")


func _capture(tag: String) -> void:
	for i in 4:
		await RenderingServer.frame_post_draw
		await process_frame
	var picture := root.get_texture().get_image()
	var status := picture.save_png(SHOTS + tag + ".png")
	print("Capture ", tag, " ", picture.get_size(), " status=", status)


func _run() -> void:
	assert(CarCatalog.has_car(CAR))
	var game := (load("res://main.tscn") as PackedScene).instantiate() as DuskGame
	root.add_child(game)
	root.mode = Window.MODE_WINDOWED
	root.size = Vector2i(1280,720)
	await process_frame
	game.profile.quality = 1
	game.profile.music_enabled = false
	game.profile.car_id = "luce_spider"
	game.profile.paints.clear()
	game.choose("garage")
	game.choose("cycle_car", -1)
	assert(game.preview_car.id == CAR)
	game.choose("cycle_car", 1)
	assert(game.preview_car.id == "luce_spider")
	game.choose("cycle_car", -1)
	game.showroom._place_camera(1)
	await _capture("garage")
	for l: Label in game.menu.find_children("*","Label",true,false):
		if "HURAC" in l.text:
			print(l.text, " lines=", l.get_line_count(), " available=", l.max_lines_visible)
	var entries := {1: {"slot":0, "name":"V10", "car":CAR, "paint":"factory"},
		2: {"slot":1, "name":"Luce", "car":"luce_spider", "paint":"electric_cyan"},
		3: {"slot":2, "name":"QV", "car":"lamborghini_countach", "paint":"pearl_white"}}
	game._launch(entries,null,TrackCatalog.find_track("solana_strait"))
	var race := game.race
	while not race.ready_to_render:
		await process_frame
	race.set_process(false)
	race.set_physics_process(false)
	race.hud.hide()
	var rig: RoadCarVisual = race.visuals[1]
	var car: RacerSim.Car = race.cars[1]
	assert(car.spec.id == CAR)
	var event := InputEventKey.new()
	event.keycode = KEY_C
	event.physical_keycode = KEY_C
	event.pressed = true
	race.profile.keys = RaceKeyBindings.new()
	race._set_view(RoadRace.View.FOLLOW)
	race.key(event)
	race.key(event)
	assert(race.view == RoadRace.View.CABIN)
	var mirrors := race._cockpit._mirrors
	var previous := Vector3.ZERO
	for aspect in ["16x9","4x3"]:
		if aspect == "4x3":
			root.size = Vector2i(960,720)
			await process_frame
		var distance := 1140.0 if aspect == "16x9" else 2440.0
		race._place_warmup_rig(rig,distance)
		for peer in [2,3]:
			var other: RoadCarVisual = race.visuals[peer]
			other.basis = rig.basis
			other.position = rig.to_global(Vector3(-3.8 if peer==2 else 3.8,0,11.5))
			other.apply_lights(true,false)
		car.velocity = -rig.basis.z * 55
		car.wheel_speed = 55
		car.turn = .105 if aspect=="16x9" else -.16
		rig.animate_drive(.15,car)
		for i in 7:
			race._update_camera(car,.04,true)
			await RenderingServer.frame_post_draw
			await process_frame
		race._cockpit.update_instruments(198,car.turn,.15,.8,car)
		for i in 3:
			var glass := mirrors._glass[i]
			var local := rig.basis.inverse() * -mirrors._cameras[i].global_basis.z
			print(aspect, " ",glass.name," dir=",local, " center=",race.camera.unproject_position(glass.global_position))
			assert(local.z>.8 and local.y<-.03 and absf(local.x - [0,-.43,.43][i])<.05)
			for vertex: Vector3 in glass.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
				assert(root.get_visible_rect().has_point(race.camera.unproject_position(glass.to_global(vertex))))
		if previous != Vector3.ZERO:
			assert(previous.distance_to(rig.basis.z) > .05)
		previous = rig.basis.z
		await _capture("cockpit-" + aspect)
	race.key(event)
	assert(race.view == RoadRace.View.FOLLOW)
	for vp in mirrors._views:
		assert(vp.render_target_update_mode == SubViewport.UPDATE_DISABLED)
	root.size = Vector2i(1280,720)
	await process_frame
	car.velocity = -rig.basis.z * 19
	car.turn = 0
	rig.animate_drive(0.18,car)
	race._update_camera(car,.02,true)
	await _capture("chase")
	print("HURACAN_GAME_OK")
	quit()
