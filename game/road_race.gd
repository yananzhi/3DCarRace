class_name RoadRace
extends Node3D

signal action(name: String)

enum Stage { WAITING, COUNTDOWN, RUNNING, RESULTS }
const START_DELAY := 3.0
const SNAPSHOT_TICKS := 3

var track: TwilightTrack
var sim: RacerSim
var roster: Dictionary
var cars: Dictionary = {}
var ai: Dictionary = {}
var visuals: Dictionary = {}
var driving_input: Dictionary = {}
var latest_sequence: Dictionary = {}
var last_input: Dictionary = {}
var input_history: Array = []
var prediction_offset := Vector3.ZERO
var server_time := 0.0
var snap_age := 0.0
var last_snapshot_tick := -1
var local_sequence := 0
var tick := 0
var id := 1
var stage := Stage.WAITING
var elapsed := 0.0
var starts_in := 0.0
var finish_deadline := 0.0
var result_remaining := 0.0
var is_practice := true
var authority_game := true
var paused_menu := false
var ready_to_render := false
var lamps := true
var reset_token := 0
var profile: DriverProfile
var connection: RaceLan
var hud: RaceHUD
var camera: Camera3D
var effects: DriveEffects
var audio: RaceSound
var _prev_stage := Stage.WAITING
var _prev_seconds := 0
var _hud_delay := 0.0
var _saved_best := 0.0
var _camera_boom := Vector3.ZERO
var _camera_facing := Vector3.FORWARD
var _frame_sample_seconds := 0.0
var _frame_sample_count := 0
var _steering_input := 0.0

func setup(entries: Dictionary, network: RaceLan, driver: DriverProfile, layer: CanvasLayer) -> void:
	roster = entries
	connection = network
	profile = driver
	is_practice = network == null
	authority_game = is_practice or connection.mode == RaceLan.Mode.HOST
	id = 1 if is_practice else connection.local_id()
	track = TwilightTrack.new()
	add_child(track)
	sim = RacerSim.new(track, 0 if is_practice else 3)
	var has_graphics := DisplayServer.get_name() != "headless"
	if has_graphics:
		DuskLighting.environment(self, false, profile.quality)
		track.build_visuals()
	for peer: int in entries:
		var row: Dictionary = roster[peer]
		var spec := CarCatalog.get_car(row["car"])
		var car := sim.spawn(spec, int(row["slot"]))
		cars[peer] = car
		latest_sequence[peer] = 0
		driving_input[peer] = RacerSim.neutral()
		last_input[peer] = -100.0
		if peer < 0 and authority_game:
			ai[peer] = RaceAI.new(int(row["difficulty"]), int(row["slot"]))
		if has_graphics:
			_spawn_visual(peer, car, int(row["slot"]))
	if has_graphics:
		camera = Camera3D.new()
		camera.current = true
		camera.fov = 65.0
		camera.near = 0.16
		camera.far = 1450.0
		add_child(camera)
		_update_camera(cars[id], 1.0, true)
		effects = DriveEffects.new()
		add_child(effects)
		effects.setup(profile.quality)
		audio = RaceSound.new()
		add_child(audio)
		audio.setup()
	hud = RaceHUD.new()
	layer.add_child(hud)
	hud.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hud.setup(track, is_practice)
	hud.action.connect(_hud_action)
	ready_to_render = true
	if is_practice:
		begin_countdown()
	else:
		connection.loaded_track()

func _spawn_visual(peer: int, car: RacerSim.Car, slot: int) -> void:
	var rig := RoadCarVisual.new()
	rig.name = "Driver_" + str(peer).replace("-", "AI")
	add_child(rig)
	rig.configure(car.spec, CarCatalog.paint(slot), peer == id and profile.quality > 0, peer == id, peer == id and profile.quality > 0)
	rig.position = car.position
	rig.rotation.y = car.yaw
	visuals[peer] = rig
	var shadow := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(3.2, 5.3)
	shadow.mesh = plane
	var ground_shadow := ShaderMaterial.new()
	ground_shadow.shader = preload("res://game/contact_shadow.gdshader")
	shadow.material_override = ground_shadow
	shadow.position.y = 0.017
	shadow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	rig.add_child(shadow)

func begin_countdown() -> void:
	if stage == Stage.WAITING:
		stage = Stage.COUNTDOWN
		starts_in = START_DELAY

func remove_driver(peer: int) -> void:
	if cars.has(peer):
		var car: RacerSim.Car = cars[peer]
		if car.finished_at == 0.0:
			car.retired = true
			car.velocity = Vector3.ZERO
		if visuals.has(peer):
			visuals[peer].visible = false

func _physics_process(_delta: float) -> void:
	if not ready_to_render or stage == Stage.WAITING:
		return
	if stage == Stage.RESULTS:
		if not is_practice and authority_game:
			result_remaining -= RacerSim.STEP
			if result_remaining <= 0:
				connection.reopen_room()
		return
	if paused_menu and is_practice:
		return
	tick += 1
	if stage == Stage.COUNTDOWN:
		starts_in = maxf(0.0, starts_in - RacerSim.STEP)
		if starts_in <= 0.0:
			stage = Stage.RUNNING
			elapsed = 0.0
			server_time = 0.0
	if stage == Stage.RUNNING:
		elapsed += RacerSim.STEP
		if authority_game:
			_step_authority()
		else:
			_predict()
	if authority_game and not is_practice and tick % SNAPSHOT_TICKS == 0:
		_push_state()

func _step_authority() -> void:
	for peer: int in cars:
		var cmd: Array
		if ai.has(peer):
			cmd = ai[peer].command(track, cars[peer], cars, elapsed)
		elif peer == id:
			cmd = gather_input()
		elif elapsed - float(last_input[peer]) <= 0.25:
			cmd = driving_input[peer]
		else:
			cmd = RacerSim.neutral(cars[peer].lamps, cars[peer].reset_seen)
		sim.step(cars[peer], cmd, elapsed)
	sim.resolve_contacts(cars)
	if is_practice:
		var me: RacerSim.Car = cars[id]
		if me.best_lap > 0.0 and me.best_lap != _saved_best:
			_saved_best = me.best_lap
			profile.record_lap(me.spec.id, me.best_lap)
	else:
		_advance_finish()

func gather_input() -> Array:
	if paused_menu:
		_steering_input = 0.0
		return RacerSim.neutral(lamps, reset_token)
	var left := Input.is_physical_key_pressed(KEY_A) or Input.is_physical_key_pressed(KEY_LEFT)
	var right := Input.is_physical_key_pressed(KEY_D) or Input.is_physical_key_pressed(KEY_RIGHT)
	var throttle := Input.is_physical_key_pressed(KEY_W) or Input.is_physical_key_pressed(KEY_UP)
	var brake := Input.is_physical_key_pressed(KEY_S) or Input.is_physical_key_pressed(KEY_DOWN)
	var drift := Input.is_physical_key_pressed(KEY_SHIFT)
	var nos := Input.is_physical_key_pressed(KEY_SPACE)
	var service_brake := Input.is_physical_key_pressed(KEY_K)
	var sensitivity := profile.steering_sensitivity
	var steering_target := (float(right) - float(left)) * sensitivity
	_steering_input = move_toward(_steering_input, steering_target, 7.0 * sensitivity * RacerSim.STEP)
	return [_steering_input, throttle, brake, drift, nos, lamps, reset_token, service_brake]

func _predict() -> void:
	local_sequence += 1
	snap_age += RacerSim.STEP
	var cmd := gather_input()
	var car: RacerSim.Car = cars[id]
	sim.step(car, cmd, elapsed)
	input_history.append([local_sequence, cmd])
	if input_history.size() > 90:
		input_history.pop_front()
	connection.report_input(local_sequence, cmd)

func accept_input(peer: int, sequence: int, command: Array) -> void:
	if not cars.has(peer) or sequence <= int(latest_sequence[peer]):
		return
	latest_sequence[peer] = sequence
	driving_input[peer] = command
	last_input[peer] = elapsed

func _push_state() -> void:
	var states := {}
	for peer: int in cars:
		states[peer] = cars[peer].serialize()
	connection.broadcast_snapshot({
		"tick": tick, "phase": stage, "countdown": starts_in, "time": elapsed,
		"deadline": finish_deadline, "cars": states, "ack": latest_sequence
	})

func accept_snapshot(state: Dictionary) -> void:
	if state["tick"] <= last_snapshot_tick or stage == Stage.RESULTS:
		return
	last_snapshot_tick = state["tick"]
	stage = state["phase"]
	starts_in = state["countdown"]
	server_time = state["time"]
	finish_deadline = state["deadline"]
	snap_age = 0.0
	var ack: int = state["ack"].get(id, 0)
	while not input_history.is_empty() and int(input_history.front()[0]) <= ack:
		input_history.pop_front()
	for peer: int in state["cars"]:
		if not cars.has(peer):
			continue
		var car: RacerSim.Car = cars[peer]
		var before := car.position
		car.apply_snapshot(state["cars"][peer])
		if peer == id and stage == Stage.RUNNING:
			var sample_at := server_time
			for frame: Array in input_history:
				sample_at += RacerSim.STEP
				sim.step(car, frame[1], sample_at)
			elapsed = sample_at
			var correction := before - car.position
			prediction_offset = (prediction_offset + correction).limit_length(1.25) if correction.length() < 4.0 else Vector3.ZERO

func _advance_finish() -> void:
	var all_done := true
	for car: RacerSim.Car in cars.values():
		if car.finished_at > 0.0 and finish_deadline == 0.0:
			finish_deadline = car.finished_at + 60.0
		if car.finished_at == 0.0 and not car.retired:
			all_done = false
	if all_done or (finish_deadline > 0.0 and elapsed >= finish_deadline):
		var result: Array = []
		for peer: int in _ranking():
			var car: RacerSim.Car = cars[peer]
			result.append({"id": peer, "name": roster[peer]["name"], "time": car.finished_at})
		connection.finish_race(result)

func _ranking() -> Array:
	var order := cars.keys()
	order.sort_custom(func(a: int, b: int) -> bool:
		var first: RacerSim.Car = cars[a]
		var second: RacerSim.Car = cars[b]
		if first.finished_at > 0.0 or second.finished_at > 0.0:
			if first.finished_at == 0.0:
				return false
			if second.finished_at == 0.0:
				return true
			return first.finished_at < second.finished_at
		if first.retired != second.retired:
			return not first.retired
		if is_equal_approx(first.progress, second.progress):
			return int(roster[a]["slot"]) < int(roster[b]["slot"])
		return first.progress > second.progress
	)
	return order

func show_results(order: Array) -> void:
	stage = Stage.RESULTS
	result_remaining = 14.0
	hud.show_results(order, id, authority_game)

func _process(delta: float) -> void:
	if not ready_to_render:
		return
	var me: RacerSim.Car = cars[id]
	prediction_offset = prediction_offset.lerp(Vector3.ZERO, 1.0 - exp(-delta * 11.5))
	for peer: int in visuals:
		var car: RacerSim.Car = cars[peer]
		var rig: RoadCarVisual = visuals[peer]
		if car.retired:
			rig.visible = false
			continue
		var goal := car.position
		if peer == id:
			goal += prediction_offset
		elif not authority_game:
			goal += car.velocity * minf(snap_age, 0.055)
		var weight := 1.0 - exp(-delta * (28.0 if peer == id else 17.0))
		if goal.distance_squared_to(rig.position) > 30.0:
			weight = 1.0
		rig.position = rig.position.lerp(goal, weight)
		rig.rotation.y = lerp_angle(rig.rotation.y, car.yaw, weight)
		rig.animate_drive(delta, car.wheel_speed, car.turn, car.brake, car.lamps, car.boost)
	if camera:
		_update_camera(me, delta)
		_adjust_render_scale(delta)
		effects.update_drive(delta, me)
		audio.drive(me, delta, stage == Stage.RUNNING)
		var seconds := ceili(starts_in)
		if stage == Stage.COUNTDOWN and seconds != _prev_seconds:
			audio.countdown(false)
			_prev_seconds = seconds
		elif stage == Stage.RUNNING and _prev_stage == Stage.COUNTDOWN:
			audio.countdown(true)
		_prev_stage = stage
	_hud_delay -= delta
	if _hud_delay > 0.0:
		return
	_hud_delay = 0.047
	var marks: Array = []
	for peer: int in cars:
		if not cars[peer].retired:
			marks.append([cars[peer].position, CarCatalog.paint(roster[peer]["slot"]), peer == id])
	var remaining := maxf(0.0, finish_deadline - elapsed)
	hud.update_hud(me, elapsed, starts_in, stage, _ranking().find(id) + 1, cars.size(),
		marks, profile.best_lap(me.spec.id) if is_practice else 0.0, remaining)

func _adjust_render_scale(delta: float) -> void:
	if stage != Stage.RUNNING or paused_menu:
		return
	_frame_sample_seconds += delta
	_frame_sample_count += 1
	if _frame_sample_seconds < 1.6:
		return
	var average_fps := _frame_sample_count / _frame_sample_seconds
	_frame_sample_seconds = 0.0
	_frame_sample_count = 0
	var viewport := get_viewport()
	var floor_scale := 0.68 if profile.quality > 0 else 0.55
	if average_fps < 53.0 and viewport.scaling_3d_scale > floor_scale:
		var step := 0.15 if average_fps < 43.0 else 0.10
		viewport.scaling_3d_scale = maxf(floor_scale, viewport.scaling_3d_scale - step)

func _update_camera(car: RacerSim.Car, delta: float, snap := false) -> void:
	var velocity := car.velocity
	var speed := velocity.length()
	var facing := RacerSim.forward(car.yaw)
	if speed > 4.0 and velocity.dot(facing) > 2.0:
		facing = facing.lerp(velocity.normalized(), 0.54 if car.drifting else 0.24).normalized()
	var pivot := car.position
	if visuals.has(id):
		pivot = visuals[id].position
	var fov := 64.0 + minf(speed * 0.19, 10.0) + (4.5 if car.boost else 0.0)
	var camera_lerp := 1.0 if snap else (1.0 - exp(-delta * 10.0))
	camera.fov = lerpf(camera.fov, fov, camera_lerp)
	var heading := facing if snap else _camera_facing.slerp(facing, camera_lerp)
	_camera_facing = heading.normalized()
	var distance := 6.5 + minf(speed * 0.033, 1.75)
	var boom := -_camera_facing * distance + Vector3.UP * (2.8 + speed * 0.009)
	_camera_boom = boom if snap else _camera_boom.lerp(boom, camera_lerp)
	camera.position = pivot + _camera_boom
	camera.look_at(pivot + _camera_facing * (3.8 + minf(speed * 0.075, 4.0)) + Vector3.UP * 1.05)

func key(event: InputEventKey) -> void:
	if not event.pressed or event.echo or not ready_to_render:
		return
	match event.physical_keycode:
		KEY_ESCAPE:
			if stage != Stage.RESULTS:
				paused_menu = not paused_menu
				if paused_menu:
					hud.show_pause(not is_practice, profile.steering_sensitivity, profile.set_steering_sensitivity)
				else:
					hud.clear_overlay()
		KEY_L:
			if not paused_menu:
				lamps = not lamps
				if stage != Stage.RUNNING:
					cars[id].lamps = lamps
		KEY_R:
			if not paused_menu and stage == Stage.RUNNING:
				reset_token += 1

func _hud_action(event: String) -> void:
	match event:
		"continue":
			paused_menu = false
			hud.clear_overlay()
		"room":
			if not is_practice:
				connection.reopen_room()
		"leave":
			action.emit("leave")

func _exit_tree() -> void:
	if is_instance_valid(hud):
		hud.queue_free()
