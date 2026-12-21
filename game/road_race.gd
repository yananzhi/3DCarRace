class_name RoadRace
extends Node3D

signal action(name: String)

enum Stage { WAITING, COUNTDOWN, RUNNING, RESULTS }
enum View { FOLLOW, BUMPER, CABIN }
const START_DELAY := 3.0
const SELF_DESTRUCT_TAP_MS := 400
const KEYBOARD_STEER_RETURN_TIME := 0.12
const KEYBOARD_DRIFT_STEER_RETURN_MULTIPLIER := 1.5
const SNAPSHOT_TICKS := 2
const REMOTE_CONTACT_HORIZON := 0.05
const REMOTE_VISUAL_HORIZON := 0.12
const VISUAL_SNAP_DISTANCE := 12.0
const BUMPER_EYE_HEIGHT := 1.0
const CABIN_PITCH := 4.2
const CABIN_MIN_HORIZONTAL_FOV := 98.0
const DAMAGE_EFFECT_RANGE := 88.0
const NIGHT_WARMUP_AHEAD := 120.0
const WARMUP_SECTIONS := 5
const GRID_APPROACH_WARMUP_DISTANCES := [50.0, 42.0, 34.0, 24.0]
const TRACE_LONG_FRAME_US := 50_000
const LOCAL_BODY_LAYER := RaceCockpit.Mirrors.LOCAL_BODY_LAYER
const VIEW_NAMES := ["跟车视角", "车头视角", "车内视角"]
const WreckBurst := preload("res://game/wreck_burst.gd")
const AILapHistory := preload("res://game/ai_lap_history.gd")

var track: RaceTrack
var track_spec: TrackSpec
var sim: RacerSim
var pickups: NitroPickups
var roster: Dictionary
var cars: Dictionary = {}
var ai: Dictionary = {}
var _ai_lap_history: AILapHistory
var _lap_recorders: Dictionary = {}
var visuals: Dictionary = {}
var _wreck_bursts: Dictionary = {}
var _seen_wrecks: Dictionary = {}
var paints: Dictionary
var _contact_proxies: Dictionary = {}
var _commands: Dictionary = {}
var _step_origins: Dictionary = {}
var driving_input: Dictionary = {}
var latest_sequence: Dictionary = {}
var last_input: Dictionary = {}
var input_history: Array = []
var prediction_offset := Vector3.ZERO
var server_time := 0.0
var _remote_visual_ahead := 0.0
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
var paused_menu := false:
	set(value):
		paused_menu = value
		if value:
			_first_destruct_key = 0
			_keyboard_steer_time = 0.0
var ready_to_render := false
var lamps := true
var reset_token := 0
var _wing_token := 0
var _dash_token := 0
var _tap_code := 0
var _tap_time := 0
var _shadows := {}
var _first_destruct_key := 0
var _destruct_key_released := false
var _destruct_deadline_ms := 0
var profile: DriverProfile
var connection: RaceLan
var hud: RaceHUD
var camera: Camera3D
var view := View.FOLLOW
var effects: DriveEffects
var audio: RaceSound
var _prev_stage := Stage.WAITING
var _prev_seconds := 0
var _hud_delay := 0.0
var _saved_best := 0.0
var _camera_boom := Vector3.ZERO
var _camera_facing := Vector3.FORWARD
var _boost_camera_weight := 0.0
var _cockpit: RaceCockpit
var _local_shadow: MeshInstance3D
var _frame_sample_seconds := 0.0
var _frame_sample_count := 0
var _keyboard_steer_time := 0.0
var _server_impact_count := 0
var _server_impact_strength := 0.0
var _server_impact_kick := Vector3.ZERO
var _camera_tremor := 0.0
var _camera_hit_direction := Vector3.ZERO
var _tremor_phase := 0.0
var _loading: CanvasLayer
var _trace_race := false
var _trace_frame_start_us := 0
var _trace_frame_tick := 0
var _trace_frame_time := 0.0
var _trace_frame_phase := Stage.WAITING
var _trace_frame_station := 0.0
var _trace_update_end_us := 0
var _trace_draw_start_us := 0
var _trace_draw_end_us := 0
var _trace_render_detail := ""
var _trace_next_render_sample_us := 0
var _warm_opponents := true
var _hide_opponents := false

func setup(entries: Dictionary, network: RaceLan, driver: DriverProfile, layer: CanvasLayer, course: TrackSpec, free := false) -> void:
	roster = entries
	paints = CarCatalog.race_paints(roster)
	connection = network
	_trace_race = connection != null and connection.is_tracing()
	var args := OS.get_cmdline_user_args()
	_warm_opponents = not args.has("--skip-opponent-warmup")
	_hide_opponents = _trace_race and args.has("--trace-hide-opponents")
	var setup_us := Time.get_ticks_usec() if _trace_race else 0
	profile = driver
	is_practice = network == null
	authority_game = is_practice or connection.mode == RaceLan.Mode.HOST
	id = 1 if is_practice else connection.local_id()
	track_spec = course
	var has_graphics := DisplayServer.get_name() != "headless"
	if has_graphics:
		_show_loading()
		await RenderingServer.frame_post_draw
		if not is_inside_tree():
			return
	track = track_spec.course.instantiate() as RaceTrack
	track.free_flight = free and is_practice and course.free_flight
	add_child(track)
	sim = RacerSim.new(track, 0 if is_practice else connection.race_laps)
	var ai_references := {}
	if authority_game and not track.free_flight:
		_ai_lap_history = AILapHistory.new(track, track_spec.record_id())
		if not is_practice:
			ai_references = _ai_lap_history.select_by_level(RaceAI.LEVEL_NAMES.size())
	sim.authoritative_damage = authority_game
	sim.body_damage = profile.body_damage if is_practice else connection.body_damage
	if connection:
		connection.damage_rule_changed.connect(_apply_damage_rule)
		connection.self_destruct_requested.connect(_self_destruct)
	if has_graphics:
		track.build_visuals(profile.quality)
	var human_count := 0
	for peer: int in roster:
		if peer > 0:
			human_count += 1
	pickups = NitroPickups.new()
	add_child(pickups)
	if not track.free_flight and (is_practice or human_count != 2):
		pickups.setup(track, track_spec.nitro_pickups, has_graphics)
	var vortex_enabled := is_practice or RaceLan.supports_vortex(entries)
	for peer: int in entries:
		var row: Dictionary = roster[peer]
		var spec := CarCatalog.get_car(row["car"])
		var car := sim.spawn(spec, int(row["slot"]))
		car.vortex_enabled = vortex_enabled
		cars[peer] = car
		latest_sequence[peer] = 0
		driving_input[peer] = RacerSim.neutral()
		last_input[peer] = -100.0
		if peer < 0 and authority_game:
			var level := RaceAI.clamp_level(int(row["difficulty"]))
			var playback: AILapHistory.Playback
			if ai_references.has(level):
				playback = AILapHistory.Playback.new(_ai_lap_history.stations, ai_references[level])
			ai[peer] = RaceAI.new(level, int(row["slot"]), playback)
		elif peer > 0 and authority_game and not track.free_flight:
			_lap_recorders[peer] = AILapHistory.Recorder.new(track, _ai_lap_history.stations)
		if peer != id and not authority_game:
			_contact_proxies[peer] = sim.spawn(spec, int(row["slot"]))
		if has_graphics:
			_spawn_visual(peer, car)
	if has_graphics:
		camera = Camera3D.new()
		camera.current = true
		camera.fov = 65.0
		camera.near = 0.16
		camera.far = 3200.0 if track_spec.free_flight else 1450.0
		add_child(camera)
		var cockpit := RaceCockpit.new()
		cockpit.name = "DriverCockpit"
		var mirror_distance := 105.0 if profile.quality == 0 else 155.0
		if cockpit.setup(cars[id].spec, paints[id], roster[id].get("paint", CarCatalog.FACTORY_PAINT), mirror_distance):
			_cockpit = cockpit
			_cockpit.set_active(false)
			camera.add_child(_cockpit)
		else:
			cockpit.free()
		_update_camera(cars[id], 1.0, true)
		effects = DriveEffects.new()
		add_child(effects)
		effects.setup(profile.quality)
		audio = RaceSound.new()
		add_child(audio)
		audio.setup(track_spec.music, profile.music_volume, cars[id].spec.v8_sound, cars[id].spec.aero)
	hud = RaceHUD.new()
	layer.add_child(hud)
	RaceUI.fit_android_safe_area(hud)
	hud.setup(track, track_spec, sim.target_laps, profile.keys, cars[id].spec.uses_overdrive(), cars[id].spec.aero)
	hud.set_body_damage(sim.body_damage)
	hud.action.connect(_hud_action)
	var warmup_us := Time.get_ticks_usec() if _trace_race else 0
	if has_graphics:
		await _warm_race_graphics()
		if not is_inside_tree():
			return
		_loading.queue_free()
		if _trace_race:
			RenderingServer.frame_pre_draw.connect(_trace_draw_started)
			RenderingServer.frame_post_draw.connect(_trace_draw_finished)
	ready_to_render = true
	if hud.touch:
		hud.touch.show()
	if _trace_race:
		var ready_us := Time.get_ticks_usec()
		var engine: Dictionary = Engine.get_version_info()
		_trace_timing("race_ready", setup_us, ready_us, "track=%s app=%s engine=%s platform=%s quality=%d graphics=%s warmup_us=%d opponent_warmup=%s hide_opponents=%s track_warmup_stations=%d" % [
			track_spec.id, ProjectSettings.get_setting("application/config/version"), engine["string"],
			OS.get_name(), profile.quality, has_graphics, ready_us - warmup_us, _warm_opponents, _hide_opponents,
			track_spec.graphics_warmup_stations.size() if has_graphics else 0])
	if is_practice:
		begin_countdown()
	else:
		connection.loaded_track()

func _spawn_visual(peer: int, car: RacerSim.Car) -> void:
	var rig := RoadCarVisual.new()
	rig.name = "Driver_" + str(peer).replace("-", "AI")
	add_child(rig)
	var local_detail := peer == id and profile.quality > 0
	rig.configure(car.spec, paints[peer], local_detail, peer == id, local_detail,
		roster[peer].get("paint", CarCatalog.FACTORY_PAINT), track_spec.night_lighting)
	rig.prepare_damage_effects(profile.quality)
	if peer == id:
		rig.set_exterior_layers(LOCAL_BODY_LAYER)
	rig.position = car.position
	rig.rotation.y = car.yaw
	if track.has_elevation:
		rig.basis = track.surface_basis_at(car.track_s, car.yaw)
	visuals[peer] = rig
	if _hide_opponents and peer != id:
		rig.hide()
	var burst := WreckBurst.new()
	add_child(burst)
	burst.setup(profile.quality)
	_wreck_bursts[peer] = burst
	var shadow := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = car.spec.collision_half_size * Vector2(3.33, 2.32)
	shadow.mesh = plane
	var ground_shadow := ShaderMaterial.new()
	ground_shadow.shader = preload("res://game/contact_shadow.gdshader")
	shadow.material_override = ground_shadow
	shadow.position.y = 0.017
	shadow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	rig.add_child(shadow)
	_shadows[peer] = shadow
	if peer == id:
		_local_shadow = shadow

func _show_loading() -> void:
	_loading = CanvasLayer.new()
	_loading.layer = 2
	add_child(_loading)
	var cover := ColorRect.new()
	cover.color = RaceUI.INK
	_loading.add_child(cover)
	cover.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var label := RaceUI.label("正在准备赛道…", 29)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	cover.add_child(label)
	label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

func _warm_race_graphics() -> void:
	var car: RacerSim.Car = cars[id]
	var rig: RoadCarVisual = visuals[id]
	var burst: WreckBurst = _wreck_bursts[id]
	# Compatibility compiles some shaders on the first draw, after setup.
	# Draw the real meshes and effects behind the loading cover.
	var grid_pose := rig.transform
	if track_spec.night_lighting:
		# The starting lanterns light different surfaces than the open road.
		_place_warmup_rig(rig, car.track_s + NIGHT_WARMUP_AHEAD)
		_update_camera(car, 0.0, true)
	var lamps_were_on := car.lamps
	for rival: RacerSim.Car in cars.values():
		if rival != car and rival.spec.uses_overdrive() and rival.vortex_enabled:
			hud.update_vortex_glare(true, 1.0)
			break
	car.lamps = false
	car.boost = true
	rig.set_wrecked(true)
	rig.apply_lights(car.lamps, car.brake, true)
	rig.animate_drive(0.0, car)
	rig.warm_damage_effects(profile.quality)
	burst.burst(rig.global_position, car.spec.collision_half_size.x, rig.basis.y)
	burst.set_process(false)
	for frame in 2:
		await RenderingServer.frame_post_draw
		if not is_inside_tree():
			return
	car.lamps = lamps_were_on
	hud.update_vortex_glare(false, 1.0)
	car.boost = false
	rig.set_wrecked(false)
	rig.apply_lights(car.lamps, car.brake, true)
	rig.animate_drive(0.0, car)
	rig.stop_damage_effects()
	burst.stop()

	await _warm_first_contact(rig)
	if not is_inside_tree():
		return
	_set_view(View.BUMPER)
	await RenderingServer.frame_post_draw
	if not is_inside_tree():
		return
	if _cockpit:
		await _warm_cockpit_view()
		if not is_inside_tree():
			return

	# Draw from around the course so resources outside the grid's view get used too.
	var stations := PackedFloat32Array()
	for section in range(1, WARMUP_SECTIONS):
		stations.append(track.length * float(section) / WARMUP_SECTIONS)
	stations.append_array(track_spec.graphics_warmup_stations)
	var opponent_poses: Dictionary = {}
	if _warm_opponents and not _hide_opponents:
		for peer: int in visuals:
			if peer != id:
				opponent_poses[peer] = (visuals[peer] as RoadCarVisual).transform
	if not opponent_poses.is_empty():
		stations.insert(0, fposmod(car.track_s, track.length))
		# Draw the actual grid from the chase camera as the headlights move into range.
		# Compatibility drivers can compile a new variant even after the car was visible farther away.
		for distance: float in GRID_APPROACH_WARMUP_DISTANCES:
			_place_warmup_rig(rig, car.track_s - distance)
			rig.position += rig.basis.x * car.lateral
			_set_view(View.FOLLOW)
			await RenderingServer.frame_post_draw
			if not is_inside_tree():
				return
	for station in stations:
		_place_warmup_rig(rig, station)
		var slot := 0
		for peer: int in opponent_poses:
			var opponent: RoadCarVisual = visuals[peer]
			_place_warmup_rig(opponent, station + 16.0 + slot * 7.0)
			opponent.position += opponent.basis.x * (2.0 if slot % 2 == 0 else -2.0)
			slot += 1
		_set_view(View.FOLLOW)
		await RenderingServer.frame_post_draw
		if not is_inside_tree():
			return
		if not opponent_poses.is_empty():
			# Draw the front and side materials from the approaching camera too.
			for peer: int in opponent_poses:
				var opponent: RoadCarVisual = visuals[peer]
				opponent.basis = opponent.basis.rotated(opponent.basis.y, PI * 0.75)
			await RenderingServer.frame_post_draw
			if not is_inside_tree():
				return
		if _cockpit and track_spec.night_lighting:
			await _warm_cockpit_view()
			if not is_inside_tree():
				return
	for peer: int in opponent_poses:
		(visuals[peer] as RoadCarVisual).transform = opponent_poses[peer]
	rig.transform = grid_pose
	_set_view(View.FOLLOW)
	await RenderingServer.frame_post_draw

func _warm_first_contact(rig: RoadCarVisual) -> void:
	var poses := {}
	for peer: int in visuals:
		if peer != id and (not _warm_opponents or _hide_opponents):
			continue
		var vehicle: RoadCarVisual = visuals[peer]
		poses[peer] = vehicle.transform
		if peer != id:
			# Put the other body in the player's headlights at collision distance.
			var gap := rig.spec.collision_half_size.y + vehicle.spec.collision_half_size.y
			var offset := Vector3((poses.size() % 3 - 1) * 2.0, 0, -gap)
			vehicle.transform = rig.transform.translated_local(offset)
		vehicle.apply_lights(true, true, true)
		if vehicle.spec.uses_overdrive():
			vehicle.set_jets(true)
		vehicle.warm_damage_effects(profile.quality, RacerSim.Condition.DAMAGED)
	effects.warm_road_contact(rig.global_transform)
	await audio.warm_collision_sounds()
	if not is_inside_tree():
		return
	for frame in 2:
		await RenderingServer.frame_post_draw
		if not is_inside_tree():
			return
	for peer: int in poses:
		var vehicle: RoadCarVisual = visuals[peer]
		var car: RacerSim.Car = cars[peer]
		vehicle.stop_damage_effects()
		vehicle.set_jets(false)
		vehicle.transform = poses[peer]
		vehicle.apply_lights(car.lamps, car.brake, true)
	effects.finish_contact_warmup()

func _place_warmup_rig(rig: RoadCarVisual, station: float) -> void:
	var tangent := track.forward_at(station)
	var yaw := atan2(-tangent.x, -tangent.z)
	rig.position = track.position_at(station)
	rig.basis = track.surface_basis_at(station, yaw)

func _warm_cockpit_view() -> void:
	_set_view(View.CABIN)
	var mirror_count := RaceCockpit.Mirrors.NAMES.size()
	for index in mirror_count:
		await RenderingServer.frame_post_draw
		if not is_inside_tree():
			return
		if index + 1 < mirror_count:
			_cockpit.update_mirrors(camera.global_position, RaceCockpit.Mirrors.REFRESH_INTERVAL)

func begin_countdown() -> void:
	if stage == Stage.WAITING:
		stage = Stage.COUNTDOWN
		starts_in = START_DELAY

func remove_driver(peer: int) -> void:
	_lap_recorders.erase(peer)
	if cars.has(peer):
		var car: RacerSim.Car = cars[peer]
		# Remove the car from the simulation while keeping any recorded finish time.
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
			var start_us := Time.get_ticks_usec() if _trace_race else 0
			_step_authority()
			_trace_slow_span("authority_step", start_us)
		else:
			_predict()
	if authority_game and not is_practice and tick % SNAPSHOT_TICKS == 0:
		_push_state()

func _step_authority() -> void:
	for peer: int in cars:
		_step_origins[peer] = cars[peer].position
		var cmd: Array
		if ai.has(peer):
			cmd = ai[peer].command(track, cars[peer], cars, elapsed)
		elif peer == id:
			cmd = gather_input()
		elif elapsed - float(last_input[peer]) <= 0.25:
			cmd = driving_input[peer]
		else:
			cmd = RacerSim.neutral(cars[peer].lamps, cars[peer].reset_seen)
		_commands[peer] = cmd
	sim.step_field(cars, _commands, elapsed)
	pickups.collect(cars, _step_origins, elapsed)
	if track.free_flight:
		return
	_record_ai_reference_laps()
	if is_practice:
		var me: RacerSim.Car = cars[id]
		if me.best_lap > 0.0 and me.best_lap != _saved_best:
			_saved_best = me.best_lap
			profile.record_lap(track_spec.record_id(), me.spec.id, me.best_lap)
	else:
		_advance_finish()

func _record_ai_reference_laps() -> void:
	var updated := false
	for peer: int in _lap_recorders:
		var recorder: AILapHistory.Recorder = _lap_recorders[peer]
		var record := recorder.observe(cars[peer], elapsed)
		if not record.is_empty():
			_ai_lap_history.add_record(record)
			updated = true
	if updated:
		_ai_lap_history.save()

func gather_input() -> Array:
	var command := _driving_controls()
	if cars[id].aero:
		var grip := not paused_menu and (hud.touch.grip if hud.touch else profile.keys.held(RaceKeyBindings.Action.GRIP))
		command.append_array([_wing_token, grip, _dash_token])
	return command

func _driving_controls() -> Array:
	if paused_menu:
		return RacerSim.neutral(lamps, reset_token)
	if hud.touch:
		if not hud.touch.can_drive():
			return RacerSim.neutral(lamps, reset_token)
		var pedal := hud.touch.pedal
		var brake := pedal == RaceTouchDrive.Pedal.BRAKE
		var steering := hud.touch.steering * profile.steering_sensitivity
		var coast := pedal == RaceTouchDrive.Pedal.COAST
		if cars[id].flying():
			return [steering, hud.touch.pitch > 0.18, hud.touch.pitch < -0.18,
				hud.touch.drift, pedal == RaceTouchDrive.Pedal.BOOST, lamps, reset_token, brake]
		return [steering, not brake and not coast,
			false, hud.touch.drift, pedal == RaceTouchDrive.Pedal.BOOST,
			lamps, reset_token, brake]
	var keys := profile.keys
	var left := keys.held(RaceKeyBindings.Action.LEFT)
	var right := keys.held(RaceKeyBindings.Action.RIGHT)
	var throttle := keys.held(RaceKeyBindings.Action.THROTTLE)
	var brake := keys.held(RaceKeyBindings.Action.REVERSE)
	var drift := keys.held(RaceKeyBindings.Action.HANDBRAKE)
	var nos := keys.held(RaceKeyBindings.Action.BOOST)
	var service_brake := keys.held(RaceKeyBindings.Action.BRAKE)
	var direction := float(right) - float(left)
	var full_time := profile.keyboard_steer_full_time()
	if direction == 0.0 or direction * _keyboard_steer_time < 0.0:
		var return_step := full_time * RacerSim.STEP / KEYBOARD_STEER_RETURN_TIME
		if cars[id].slide_amount > 0.22:
			return_step *= KEYBOARD_DRIFT_STEER_RETURN_MULTIPLIER
		_keyboard_steer_time = move_toward(_keyboard_steer_time, 0.0, return_step)
	else:
		_keyboard_steer_time = move_toward(_keyboard_steer_time, direction * full_time, RacerSim.STEP)
	var steering := signf(_keyboard_steer_time) * profile.keyboard_steer_at(absf(_keyboard_steer_time))
	return [steering, throttle, brake, drift, nos, lamps, reset_token, service_brake]

func _predict() -> void:
	local_sequence += 1
	var cmd := gather_input()
	_simulate_local(cmd, elapsed)
	input_history.append([local_sequence, cmd])
	if input_history.size() > 90:
		input_history.pop_front()
	connection.report_input(local_sequence, cmd)

func _simulate_local(command: Array, at_time: float) -> void:
	var car: RacerSim.Car = cars[id]
	var ahead := maxf(at_time - server_time - RacerSim.STEP, 0.0)
	if ahead > REMOTE_CONTACT_HORIZON:
		# Leave contacts with an out-of-date opponent to the host.
		sim.step(car, command, at_time)
		return
	var nearby: Array[RacerSim.Car] = []
	for peer: int in _contact_proxies:
		var remote: RacerSim.Car = cars[peer]
		if remote.retired or remote.wrecked():
			continue
		var forecast := remote.position + remote.velocity * ahead
		if forecast.distance_squared_to(car.position) > 64.0:
			continue
		var proxy: RacerSim.Car = _contact_proxies[peer]
		proxy.position = forecast
		proxy.velocity = remote.velocity
		proxy.yaw = remote.yaw + (remote.impact_spin - remote.tire_yaw_rate) * ahead
		proxy.track_s = remote.track_s
		proxy.impact_spin = remote.impact_spin
		proxy.impact_strength = 0.0
		if proxy.aero:
			proxy.aero.restore(remote.aero.snapshot())
		nearby.append(proxy)
	sim.step(car, command, at_time, true, nearby)

func accept_input(peer: int, sequence: int, command: Array) -> void:
	if not cars.has(peer) or sequence <= int(latest_sequence[peer]):
		return
	latest_sequence[peer] = sequence
	driving_input[peer] = command
	last_input[peer] = elapsed

func _push_state() -> void:
	var start_us := Time.get_ticks_usec() if _trace_race else 0
	var states := {}
	for peer: int in cars:
		states[peer] = cars[peer].serialize()
	var state := {
		"tick": tick, "phase": stage, "countdown": starts_in, "time": elapsed,
		"deadline": finish_deadline, "cars": states, "ack": latest_sequence,
		"pickups": pickups.respawns
	}
	_trace_slow_span("snapshot_build", start_us)
	connection.broadcast_snapshot(state)

func accept_snapshot(state: Dictionary) -> void:
	if not ready_to_render or state["tick"] <= last_snapshot_tick or stage == Stage.RESULTS:
		return
	last_snapshot_tick = state["tick"]
	stage = state["phase"]
	starts_in = state["countdown"]
	server_time = state["time"]
	_remote_visual_ahead = 0.0
	finish_deadline = state["deadline"]
	pickups.apply_snapshot(state["pickups"])
	var ack: int = state["ack"].get(id, 0)
	while not input_history.is_empty() and int(input_history.front()[0]) <= ack:
		input_history.pop_front()
	for peer: int in state["cars"]:
		if not cars.has(peer):
			continue
		var car: RacerSim.Car = cars[peer]
		var before := car.position
		car.apply_snapshot(state["cars"][peer])
		if not sim.body_damage and not car.self_destructed and not car.engine_failed:
			car.health = car.max_health()
			car.wreck_seconds_left = 0.0
		if peer == id:
			_server_impact_count = car.impact_count
			_server_impact_strength = car.impact_strength
			_server_impact_kick = car.impact_kick
			prediction_offset += before - car.position
	if cars.has(id) and stage == Stage.RUNNING:
		elapsed = server_time
		var me: RacerSim.Car = cars[id]
		var before_replay := me.position
		for frame: Array in input_history:
			elapsed += RacerSim.STEP
			_simulate_local(frame[1], elapsed)
		# Match the client's replay time while leaving room for the next draw frames.
		var max_lead := REMOTE_VISUAL_HORIZON - SNAPSHOT_TICKS * RacerSim.STEP
		_remote_visual_ahead = minf(elapsed - server_time, max_lead)
		prediction_offset -= me.position - before_replay
		if _server_impact_strength > 0.10:
			prediction_offset = prediction_offset.limit_length(0.16)
		else:
			prediction_offset = prediction_offset.limit_length(1.25) if prediction_offset.length() < 4.0 else Vector3.ZERO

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

func _update_vehicle_visuals(delta: float) -> void:
	prediction_offset = prediction_offset.lerp(Vector3.ZERO, 1.0 - exp(-delta * 11.5))
	var moving := stage == Stage.RUNNING and not (is_practice and paused_menu)
	var frame_time := delta if moving else 0.0
	var physics_phase := Engine.get_physics_interpolation_fraction() * RacerSim.STEP if moving else 0.0
	var remote_frame_time := minf(frame_time, maxf(0.0, REMOTE_VISUAL_HORIZON - _remote_visual_ahead))
	_remote_visual_ahead += remote_frame_time
	var player_position: Vector3 = cars[id].position
	for peer: int in visuals:
		var car: RacerSim.Car = cars[peer]
		var rig: RoadCarVisual = visuals[peer]
		if car.retired:
			rig.visible = false
			rig.update_damage_smoke(car.condition(), false, profile.quality)
			continue
		var wrecked := car.wrecked()
		rig.set_wrecked(wrecked)
		_update_wreck_burst(peer, car)
		var ahead := physics_phase
		var travel_time := frame_time
		if not authority_game and peer != id:
			ahead = _remote_visual_ahead if moving else 0.0
			travel_time = remote_frame_time
		var yaw_rate := car.impact_spin - car.tire_yaw_rate
		var goal := car.position + car.velocity * ahead
		var heading := car.yaw + yaw_rate * ahead
		if peer == id:
			goal += prediction_offset
		var follow_rate := 28.0 if peer == id else 22.0
		if car.impact_strength > 0.1:
			follow_rate = 50.0
		var weight := 1.0 - exp(-delta * follow_rate)
		# Advance the displayed pose each frame and ease in only the correction.
		var projected_position := rig.position + car.velocity * travel_time
		if goal.distance_squared_to(projected_position) > VISUAL_SNAP_DISTANCE * VISUAL_SNAP_DISTANCE:
			weight = 1.0
		rig.position = projected_position.lerp(goal, weight)
		if car.aero:
			_shadows[peer].visible = not car.flying() and not wrecked and (peer != id or view == View.FOLLOW)
		if car.flying():
			rig.basis = Basis.from_euler(Vector3(car.aero.pitch, heading, car.aero.roll))
		elif car.aero and car.aero.on_pad:
			rig.basis = Basis(Vector3.UP, heading)
		elif track.has_elevation:
			var station := track.project(rig.position, car.track_s, 8).x
			var yaw := atan2(rig.basis.z.x, rig.basis.z.z)
			rig.position.y = track.position_at(station).y
			rig.basis = track.surface_basis_at(station, lerp_angle(yaw + yaw_rate * travel_time, heading, weight))
		else:
			rig.rotation = Vector3(0, lerp_angle(rig.rotation.y + yaw_rate * travel_time, heading, weight), 0)
		var nearby := car.position.distance_squared_to(player_position) <= DAMAGE_EFFECT_RANGE * DAMAGE_EFFECT_RANGE
		var use_server_impact := peer == id and not authority_game
		var hit_sequence := _server_impact_count if use_server_impact else car.impact_count
		var hit_kick := _server_impact_kick if use_server_impact else car.impact_kick
		var new_impact := rig.react_to_impact(hit_sequence, hit_kick, nearby and not wrecked)
		if new_impact and peer == id and not wrecked:
			var strength := hit_kick.length()
			_kick_camera(hit_kick, strength)
			audio.bump(strength)
		var smoke := car.condition()
		if car.overdriven() and car.engine_stage() >= 4 and smoke < RacerSim.Condition.CRITICAL:
			smoke = RacerSim.Condition.CRITICAL if car.engine_stage() == 5 else RacerSim.Condition.DAMAGED
		rig.update_damage_smoke(smoke, nearby, profile.quality)
		rig.animate_drive(delta, car)

func _update_wreck_burst(peer: int, car: RacerSim.Car) -> void:
	if _hide_opponents and peer != id:
		return
	if car.wreck_count == _seen_wrecks.get(peer, 0):
		return
	_seen_wrecks[peer] = car.wreck_count
	if not car.wrecked():
		return
	var burst: WreckBurst = _wreck_bursts[peer]
	var up := track.surface_basis_at(car.track_s, car.yaw).y if track.has_elevation else Vector3.UP
	burst.burst(car.position, car.spec.collision_half_size.x, up)
	if peer == id:
		_kick_camera(car.impact_kick, 1.0)
		audio.wreck()

func _prioritize_night_beams(me: RacerSim.Car) -> void:
	var nearby: Array[int] = []
	var distances: Dictionary = {}
	for peer: int in visuals:
		if peer == id:
			continue
		var rig: RoadCarVisual = visuals[peer]
		rig.prioritize_road_lights(0.0)
		var other: RacerSim.Car = cars[peer]
		var distance := other.position.distance_to(me.position)
		if (other.lamps or (other.boost and other.vortex_unlocked())) and not other.retired and distance < 65.0:
			nearby.append(peer)
			distances[peer] = distance
	nearby.sort_custom(func(a: int, b: int) -> bool: return distances[a] < distances[b])
	# Reserve most of the Compatibility renderer's light budget for the player and the road.
	for i in mini(nearby.size(), 1 if profile.quality == 0 else 2):
		var rig: RoadCarVisual = visuals[nearby[i]]
		rig.prioritize_road_lights(0.74 * (1.0 - smoothstep(46.0, 65.0, distances[nearby[i]])))

func _process(delta: float) -> void:
	if not ready_to_render:
		return
	if _trace_race:
		var now_us := Time.get_ticks_usec()
		if _trace_frame_start_us > 0 and now_us - _trace_frame_start_us >= TRACE_LONG_FRAME_US:
			var draw_us := -1
			var before_draw_us := -1
			var after_draw_us := -1
			if _trace_draw_start_us >= _trace_update_end_us and _trace_draw_end_us >= _trace_draw_start_us:
				draw_us = _trace_draw_end_us - _trace_draw_start_us
				before_draw_us = _trace_draw_start_us - _trace_update_end_us
				after_draw_us = now_us - _trace_draw_end_us
			# Physics can catch up before this callback. Keep the location of the frame
			# whose drawing we measured so it still matches the corresponding snapshots.
			connection.trace_timing("long_frame", _trace_frame_tick, _trace_frame_time, _trace_frame_phase,
				_trace_frame_start_us, now_us, _trace_frame_station,
				"update_us=%d before_draw_us=%d draw_us=%d after_draw_us=%d %s" % [
					_trace_update_end_us - _trace_frame_start_us, before_draw_us, draw_us, after_draw_us, _trace_render_detail])
		_trace_frame_start_us = now_us
		_trace_frame_tick = tick
		_trace_frame_time = elapsed if authority_game else server_time
		_trace_frame_phase = stage
		_trace_frame_station = cars[id].track_s
		_trace_draw_start_us = 0
		_trace_draw_end_us = 0
		_trace_render_detail = ""
	_update_race_frame(delta)
	if _trace_race:
		_trace_update_end_us = Time.get_ticks_usec()

func _trace_draw_started() -> void:
	_trace_draw_start_us = Time.get_ticks_usec()

func _trace_draw_finished() -> void:
	_trace_draw_end_us = Time.get_ticks_usec()
	if _trace_draw_start_us == 0 or _trace_frame_start_us == 0:
		return
	var viewport := camera.get_viewport()
	var opponents_in_frustum := 0
	var nearest_m := INF
	for peer: int in visuals:
		var rig: RoadCarVisual = visuals[peer]
		if peer != id and rig.is_visible_in_tree():
			nearest_m = minf(nearest_m, camera.global_position.distance_to(rig.global_position))
			if camera.is_position_in_frustum(rig.global_position):
				opponents_in_frustum += 1
	_trace_render_detail = "view=%s opponents_in_frustum=%d nearest_opponent_camera_m=%.1f draw_calls=%d primitives=%d" % [
		View.keys()[view], opponents_in_frustum, nearest_m if is_finite(nearest_m) else -1.0,
		viewport.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE, Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME),
		viewport.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE, Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME)]
	if _trace_draw_end_us >= _trace_next_render_sample_us:
		_trace_next_render_sample_us = _trace_draw_end_us + 1_000_000
		_trace_timing("render_sample", _trace_draw_start_us, _trace_draw_end_us, _trace_render_detail)

func _trace_slow_span(event: String, start_us: int) -> void:
	if start_us > 0:
		var end_us := Time.get_ticks_usec()
		if end_us - start_us >= RaceLan.TRACE_SLOW_SPAN_US:
			_trace_timing(event, start_us, end_us)

func _trace_timing(event: String, start_us: int, end_us: int, detail := "") -> void:
	var me: RacerSim.Car = cars[id]
	connection.trace_timing(event, tick, elapsed if authority_game else server_time, stage,
		start_us, end_us, me.track_s, detail)

func _update_race_frame(delta: float) -> void:
	pickups.update_visuals(delta, elapsed if authority_game else server_time)
	var me: RacerSim.Car = cars[id]
	if track_spec.night_lighting:
		_prioritize_night_beams(me)
	_camera_tremor = move_toward(_camera_tremor, 0.0, delta * 2.8)
	_tremor_phase += delta * 48.0
	_update_vehicle_visuals(delta)
	if camera:
		hud.update_vortex_glare(me.in_vortex and stage == Stage.RUNNING and not paused_menu, delta)
		audio.drive(me, delta, stage == Stage.RUNNING and not (is_practice and paused_menu))
		_update_camera(me, delta)
		_adjust_render_scale(delta)
		effects.update_drive(delta, me, (visuals[id] as RoadCarVisual).basis)
		var seconds := ceili(starts_in)
		if stage == Stage.COUNTDOWN and seconds != _prev_seconds:
			audio.countdown(false)
			_prev_seconds = seconds
		elif stage == Stage.RUNNING and _prev_stage == Stage.COUNTDOWN:
			audio.countdown(true)
	if audio and stage != _prev_stage:
		audio.update_music(stage == Stage.RUNNING, profile.music_enabled)
	_prev_stage = stage
	_hud_delay -= delta
	if _hud_delay > 0.0:
		return
	_hud_delay = 0.047
	var marks: Array = []
	for peer: int in cars:
		if not cars[peer].retired:
			marks.append([cars[peer].position, paints[peer], peer == id])
	var remaining := maxf(0.0, finish_deadline - elapsed)
	hud.update_hud(me, elapsed, starts_in, stage, _ranking().find(id) + 1, cars.size(),
		marks, profile.best_lap(track_spec.record_id(), me.spec.id) if is_practice else 0.0, remaining)

func _kick_camera(kick: Vector3, strength: float) -> void:
	if strength < _camera_tremor:
		return
	_camera_tremor = strength
	_camera_hit_direction = kick.normalized()
	_tremor_phase = 0.0

func _camera_shake(right: Vector3, up: Vector3) -> Vector3:
	if _camera_tremor == 0.0:
		return Vector3.ZERO
	var kick := _camera_hit_direction * cos(_tremor_phase * 0.63) * 0.25
	var shudder := right * sin(_tremor_phase) * 0.17 + up * cos(_tremor_phase * 0.74) * 0.13
	return (kick + shudder) * _camera_tremor

func _tilt_camera_from_impact(right: Vector3, scale: float) -> void:
	if _camera_tremor > 0.0:
		var roll := _camera_hit_direction.dot(right) * cos(_tremor_phase * 0.65) * 0.045
		camera.rotate_object_local(Vector3.BACK, roll * _camera_tremor * scale)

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
	var boost_target := 1.0 if car.boost else 0.0
	var boost_response := 7.0 if car.boost else 5.0
	_boost_camera_weight = boost_target if snap else lerpf(
		_boost_camera_weight, boost_target, 1.0 - exp(-delta * boost_response))
	var camera_lerp := 1.0 if snap else (1.0 - exp(-delta * 10.0))
	var rig: RoadCarVisual = visuals[id]
	if view != View.FOLLOW:
		_drive_view(rig, car, speed, delta, camera_lerp)
		return
	var pivot := rig.position
	var facing := -rig.basis.z
	if speed > 4.0 and velocity.dot(facing) > 2.0:
		var road_motion := velocity
		if not car.flying():
			road_motion.y = -road_motion.dot(rig.basis.y) / rig.basis.y.y
		facing = facing.lerp(road_motion.normalized(), 0.54 if car.drifting else 0.24).normalized()
	var fov := 64.0 + minf(speed * 0.19, 10.0) + 7.0 * _boost_camera_weight
	camera.fov = lerpf(camera.fov, fov, camera_lerp)
	# Very small heading changes on the runway have an ill-conditioned
	# rotation axis. A normalized linear interpolation is stable there.
	var heading := facing
	if not snap:
		if _camera_facing.dot(facing) > 0.999:
			heading = _camera_facing.lerp(facing, camera_lerp)
		else:
			heading = _camera_facing.slerp(facing, camera_lerp)
	_camera_facing = heading.normalized()
	var distance := 6.5 + minf(speed * 0.033, 1.75) + 2.65 * _boost_camera_weight
	if car.aero:
		distance += car.aero.wings * 2.55
	var boom := -_camera_facing * distance + Vector3.UP * (2.8 + speed * 0.009)
	_camera_boom = boom if snap else _camera_boom.lerp(boom, camera_lerp)
	var right := _camera_facing.cross(Vector3.UP).normalized()
	camera.position = pivot + _camera_boom + _camera_shake(right, Vector3.UP)
	var look_ahead := _camera_facing * (3.8 + minf(speed * 0.075, 4.0))
	camera.look_at(pivot + look_ahead + Vector3.UP * 1.05)
	_tilt_camera_from_impact(right, 1.0)

func _drive_view(rig: RoadCarVisual, car: RacerSim.Car, speed: float, delta: float, camera_lerp: float) -> void:
	var from_cabin := view == View.CABIN
	var eye := car.spec.driver_eye if from_cabin else Vector3(0, BUMPER_EYE_HEIGHT, -car.spec.collision_half_size.y + 0.08)
	var facing := -rig.basis.z
	var eye_position := rig.position + rig.basis * eye
	var shake_scale := 0.42 if from_cabin else 0.54
	camera.position = eye_position + _camera_shake(rig.basis.x, rig.basis.y) * shake_scale
	var drop := tan(deg_to_rad(CABIN_PITCH)) * 26.0 if from_cabin else 0.7
	camera.look_at(eye_position + facing * 26.0 - rig.basis.y * drop)
	_tilt_camera_from_impact(rig.basis.x, shake_scale)
	var fov := 67.0 + minf(speed * 0.045, 2.8) + 3.5 * _boost_camera_weight
	if from_cabin:
		var size := camera.get_viewport().get_visible_rect().size
		var aspect := maxf(size.aspect(), 1.0)
		var fit_mirrors := rad_to_deg(2.0 * atan(tan(deg_to_rad(CABIN_MIN_HORIZONTAL_FOV * 0.5)) / aspect))
		fov = maxf(64.0, fit_mirrors) + 1.5 * _boost_camera_weight
	camera.fov = lerpf(camera.fov, fov, camera_lerp)
	if from_cabin:
		_cockpit.update_instruments(speed * 3.6, car.turn, delta, audio.engine_revs, car)
		_cockpit.update_mirrors(camera.global_position, delta)

func _cycle_view() -> void:
	var next_view := ((view + 1) % View.size()) as View
	if next_view == View.CABIN and not _cockpit:
		next_view = View.FOLLOW
	_set_view(next_view)
	hud.flash_view(VIEW_NAMES[view])

func _set_view(next_view: View) -> void:
	view = next_view
	if camera:
		var follow := view == View.FOLLOW
		if follow:
			camera.cull_mask |= LOCAL_BODY_LAYER
		else:
			camera.cull_mask &= ~LOCAL_BODY_LAYER
		_local_shadow.visible = follow
		if _cockpit:
			_cockpit.set_active(view == View.CABIN)
		camera.near = 0.16 if follow else 0.08
		_update_camera(cars[id], 1.0, true)

func key(event: InputEventKey) -> bool:
	if event.echo or not ready_to_render or hud.overlay is RaceKeyEditor:
		return false
	var code := RaceKeyBindings.event_code(event)
	if hud.overlay is RaceSteeringEditor:
		return event.pressed and code == KEY_ESCAPE and toggle_pause()
	var keys := profile.keys
	if keys.matches(RaceKeyBindings.Action.SELF_DESTRUCT, code):
		return _destruct_key_event(code, event.pressed)
	if not event.pressed:
		return false
	if keys.matches(RaceKeyBindings.Action.PAUSE, code):
		return toggle_pause()
	if paused_menu:
		return false
	if cars[id].aero and stage == Stage.RUNNING:
		if keys.matches(RaceKeyBindings.Action.WINGS, code):
			_wing_token += 1
			return true
		var left := keys.matches(RaceKeyBindings.Action.LEFT, code)
		if left or keys.matches(RaceKeyBindings.Action.RIGHT, code):
			var now := Time.get_ticks_msec()
			if code == _tap_code and now - _tap_time < 260:
				_dash_token = (absi(_dash_token) + 1) * (-1 if left else 1)
				_tap_code = 0
			else:
				_tap_time = now
				_tap_code = code
	if keys.matches(RaceKeyBindings.Action.CAMERA, code):
		return _camera_action()
	if keys.matches(RaceKeyBindings.Action.LIGHTS, code):
		_toggle_lights()
		return true
	if keys.matches(RaceKeyBindings.Action.RESET, code):
		return _reset_action()
	return false

func _destruct_key_event(code: int, pressed: bool) -> bool:
	var car: RacerSim.Car = cars[id]
	if stage != Stage.RUNNING or paused_menu or car.retired or car.finished_at > 0.0 or car.wrecked():
		_first_destruct_key = 0
		return false
	if not pressed:
		if code == _first_destruct_key:
			_destruct_key_released = true
		return false
	var now := Time.get_ticks_msec()
	if code == _first_destruct_key:
		if not _destruct_key_released:
			return true
		if now <= _destruct_deadline_ms:
			_first_destruct_key = 0
			if authority_game:
				_self_destruct(id, car.wreck_count)
			else:
				connection.request_self_destruct(car.wreck_count)
			return true
	_first_destruct_key = code
	_destruct_key_released = false
	_destruct_deadline_ms = now + SELF_DESTRUCT_TAP_MS
	return true

func _self_destruct(peer: int, expected_wreck_count: int) -> void:
	if authority_game and stage == Stage.RUNNING and cars.has(peer):
		sim.self_destruct(cars[peer], expected_wreck_count)

func toggle_pause() -> bool:
	if not ready_to_render or stage == Stage.RESULTS:
		return false
	if hud.settings_open:
		_show_pause()
		return true
	paused_menu = not paused_menu
	if paused_menu:
		_show_pause()
	else:
		hud.clear_overlay()
	return true

func _camera_action() -> bool:
	if stage == Stage.RESULTS:
		return false
	_cycle_view()
	return true

func _toggle_lights() -> void:
	lamps = not lamps
	if stage != Stage.RUNNING:
		cars[id].lamps = lamps

func _reset_action() -> bool:
	if stage != Stage.RUNNING:
		return false
	reset_token += 1
	return true

func _show_pause() -> void:
	hud.update_key_labels(profile.keys)
	hud.show_pause(not is_practice, profile)

func _set_music_enabled(enabled: bool) -> void:
	profile.music_enabled = enabled
	profile.save_local()
	if audio:
		audio.update_music(stage == Stage.RUNNING, enabled)

func _set_music_volume(value: float) -> void:
	profile.set_music_volume(value)
	if audio:
		audio.set_music_volume(profile.music_volume)

func _set_body_damage(enabled: bool) -> void:
	if not authority_game:
		return
	profile.set_body_damage(enabled)
	if connection:
		connection.set_body_damage(enabled)
	else:
		_apply_damage_rule(enabled)

func _apply_damage_rule(enabled: bool) -> void:
	sim.body_damage = enabled
	if not enabled:
		for car: RacerSim.Car in cars.values():
			car.vortex_ticks = 0
			if car.self_destructed or car.engine_failed:
				continue
			car.vortex_wreck = false
			car.health = car.max_health()
			car.wreck_seconds_left = 0.0
	if hud:
		hud.set_body_damage(enabled)

func _hud_action(event: String) -> void:
	match event:
		"wings":
			if stage == Stage.RUNNING and not paused_menu:
				_wing_token += 1
		"dash_left", "dash_right":
			if stage == Stage.RUNNING and not paused_menu:
				_dash_token = (absi(_dash_token) + 1) * (-1 if event == "dash_left" else 1)
		"toggle_pause":
			toggle_pause()
		"camera":
			_camera_action()
		"lights":
			_toggle_lights()
		"reset":
			_reset_action()
		"continue":
			paused_menu = false
			hud.clear_overlay()
		"key_settings":
			hud.show_key_settings(profile)
		"keyboard_steering":
			hud.show_keyboard_steering(profile)
		"settings":
			hud.show_settings(profile, _set_music_enabled, _set_music_volume, sim.body_damage,
				_set_body_damage if authority_game else Callable())
		"pause":
			_show_pause()
		"room":
			if not is_practice:
				connection.reopen_room()
		"leave", "quit", "drift_help":
			action.emit(event)

func _exit_tree() -> void:
	if is_instance_valid(hud):
		hud.queue_free()
