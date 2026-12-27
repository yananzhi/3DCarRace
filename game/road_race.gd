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
const REPLAY_CLIENT_LEAD_TICKS := 120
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
const ChallengeScore := preload("res://game/challenge/challenge_score.gd")
const ChallengeRun := preload("res://game/challenge/challenge_run.gd")
const ChallengeMarkers := preload("res://game/challenge/challenge_markers.gd")
const LapRankHistory := preload("res://game/lap_rank_history.gd")
const LAP_RANK_FINISH_HOLD_MS := 1000
const PracticeSegment := preload("res://ui/practice_segment.gd")

var track: RaceTrack
var track_spec: TrackSpec
var sim: RacerSim
var challenge: ChallengeRun
var _challenge_markers: ChallengeMarkers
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
# Driving-analysis recording (default off; spec §2) and shadow ghost (§5).
var _record_enabled := false
var _rec_store: ReplayStore
var _rec_settings: ReplaySettings
var _rec_session: RecordingSession
var _rec_store_override: ReplayStore
var _rec_begun := false
var _rec_practice_id := ""
var _rec_race_id := ""
var _rec_notice := ""
var _rec_notice_until := 0
var _last_rec_tick := -1
var _rec_client_frames := {}
var _rec_client_started := false
var _rec_client_laps := 0
var _rec_client_lap_start := 0.0
var _rec_client_command: Array = []
var _prev_frame: Dictionary = {}
var _prev_laps := 0
var _prev_started := false
var _prev_track_s := 0.0
var _prev_penalty := 0.0
var last_replay_scope: Dictionary = {}
var _shadow_lap: Dictionary = {}
var _shadow_track: PlaybackTrack
var _shadow_rig: RoadCarVisual
var _shadow_mats: Array = []
var _shadow_arrival_s := PackedFloat32Array()
var _shadow_arrival_t := PackedFloat32Array()
var _shadow_alpha := -1.0
var _shadow_hidden := false
var _shadow_active := false
var _shadow_player_lap_start_us := 0
var _shadow_frames: Array = []
var _shadow_roll := 0.0
var _shadow_wanted_lap_id := ""
# Live lap-rank reel: recorded top-50 pools loaded and split on a worker thread.
var _lap_rank_available := false
var _lap_rank_ready := false
var _lap_rank_first: Array = []
var _lap_rank_nonfirst: Array = []
var _lap_rank_task := -1
var _lap_rank_holder: LapRankHistory.LoadResult
var _lap_rank_retired: Array = []
var _lap_rank_force := true
var _lap_rank_last_lap := -1
var _lap_rank_last_second := -1
var _lap_rank_last_started := false
var _lap_rank_loading_shown := -1
var _lap_rank_hold_until_ms := 0
# Practice A/B state is local and deliberately absent from LAN snapshots.
var _ab_snapshot: Dictionary = {}
var _ab_b_station := -1.0
var _ab_ready_in := 0.0
var _ab_notice := ""
var _ab_notice_until := 0
var _ab_countdown_s := 3.0
var _ab_selection_a := -1.0
var _ab_selection_b := -1.0

func setup(entries: Dictionary, network: RaceLan, driver: DriverProfile, layer: CanvasLayer,
		course: TrackSpec, free := false, record_enabled := false, shadow_lap_id := "",
		shared_store: ReplayStore = null, challenge_mode := false, shared_settings: ReplaySettings = null) -> void:
	challenge_mode = challenge_mode and network == null and course.has_challenge()
	_record_enabled = record_enabled
	_shadow_wanted_lap_id = shadow_lap_id
	_rec_store_override = shared_store
	_rec_settings = shared_settings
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
	track.free_flight = free and is_practice and course.free_flight and not challenge_mode
	add_child(track)
	var lap_count := 1 if challenge_mode else (0 if is_practice else connection.race_laps)
	sim = RacerSim.new(track, lap_count)
	var ai_references := {}
	if authority_game and not track.free_flight and not challenge_mode:
		_ai_lap_history = AILapHistory.new(track, track_spec.record_id())
		if not is_practice:
			ai_references = _ai_lap_history.select_by_level(RaceAI.LEVEL_NAMES.size())
	sim.authoritative_damage = authority_game
	sim.body_damage = challenge_mode or (profile.body_damage if is_practice else connection.body_damage)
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
	if not track.free_flight and not challenge_mode and (is_practice or human_count != 2):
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
		elif peer > 0 and authority_game and not track.free_flight and not challenge_mode:
			_lap_recorders[peer] = AILapHistory.Recorder.new(track, _ai_lap_history.stations)
		if peer != id and not authority_game:
			_contact_proxies[peer] = sim.spawn(spec, int(row["slot"]))
		if has_graphics:
			_spawn_visual(peer, car)
	if challenge_mode:
		var driver_car: RacerSim.Car = cars[id]
		driver_car.nitro = ChallengeScore.START_NITRO
		challenge = ChallengeRun.new(track, track_spec, driver_car)
		if not challenge.valid:
			push_warning("Challenge targets fall outside the layout for %s." % track_spec.id)
			action.emit.call_deferred("challenge_tracks")
			return
		sim.challenge_observer = challenge.observe
		sim.challenge_reset_station = challenge.reset_station
		if has_graphics:
			_challenge_markers = ChallengeMarkers.new()
			add_child(_challenge_markers)
			_challenge_markers.setup(challenge, track)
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
	_lap_rank_available = not challenge_mode and not track.free_flight
	hud.setup(track, track_spec, sim.target_laps, profile.keys, cars[id].spec.uses_overdrive(),
		cars[id].spec.aero, challenge_mode, profile.show_lap_rank, _lap_rank_available)
	hud.set_body_damage(sim.body_damage)
	hud.action.connect(_hud_action)
	if not challenge_mode:
		await _init_recording(has_graphics)
	if _lap_rank_available:
		var car_spec: CarSpec = cars[id].spec
		hud.set_lap_rank_scope(car_spec.display_name, track_spec.display_name)
		if profile.show_lap_rank:
			_start_lap_rank_load()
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
	if _ab_ready_in > 0.0:
		_ab_ready_in = maxf(0.0, _ab_ready_in - RacerSim.STEP)
		if _ab_ready_in < 0.00001:
			_ab_ready_in = 0.0
		# Freeze the simulation clock as well as the car. No countdown frames
		# enter the recording, and the saved velocity is ready at the green light.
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
	if challenge:
		# Challenge progress uses the witnessed movement, rather than the regular lap counter.
		sim.step(cars[id], gather_input(), elapsed, false)
		challenge.end_step(elapsed)
		if _challenge_markers:
			_challenge_markers.update_targets(challenge)
		if not challenge.result.is_empty():
			_show_challenge_result()
		return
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
	var me: RacerSim.Car = cars[id]
	var before_station := me.track_s
	var before_laps := me.laps
	var before_best := me.best_lap
	var incomplete := me.lap_incomplete
	sim.step_field(cars, _commands, elapsed)
	pickups.collect(cars, _step_origins, elapsed)
	var at_b := _ab_crossed_b(before_station, me)
	var marker_ends_lap := at_b and fposmod(_ab_b_station - before_station, track.length) \
		<= fposmod(-before_station, track.length)
	if marker_ends_lap and me.laps != before_laps:
		me.last_lap = 0.0
		me.best_lap = before_best
	_record_local_sample(_commands[id], incomplete or marker_ends_lap)
	if at_b:
		_ab_return_to_a()
	if track.free_flight:
		return
	_record_ai_reference_laps()
	if is_practice:
		var best_ms := roundi(me.best_lap * 1000.0)
		var saved_best_ms := roundi(profile.best_lap(track_spec.record_id(), me.spec.id) * 1000.0)
		if best_ms > 0 and (saved_best_ms == 0 or best_ms < saved_best_ms):
			profile.record_lap(track_spec.record_id(), me.spec.id, float(best_ms) / 1000.0)
			_saved_best = float(best_ms) / 1000.0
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

# ---- driving-analysis recording ----------------------------------------------
# Local car only, one sample per physics step after pickups settle (spec §2).
# Client prediction revises pending frames until the host confirms their time and lap.

func _init_recording(has_graphics: bool) -> void:
	_rec_store = _rec_store_override if _rec_store_override != null else ReplayStore.new()
	if _rec_settings == null:
		_rec_settings = ReplaySettings.new()
		_rec_settings.load_local()
	_ab_countdown_s = _rec_settings.practice_countdown_s
	var ctx := _recording_context()
	_rec_practice_id = str(ctx.get("practice_id", ""))
	_rec_race_id = str(ctx.get("race_id", ""))
	_rec_session = RecordingSession.new(_rec_store, ctx,
		_rec_settings.commit_interval_s, _rec_settings.buffer_cap_bytes)
	_rec_session.saved_notice.connect(func(text: String) -> void:
		_rec_notice = text
		_rec_notice_until = Time.get_ticks_msec() + 6000
		_update_replay_scope())
	_prev_laps = cars[id].laps
	_prev_started = cars[id].started_lap
	_prev_track_s = cars[id].track_s
	_prev_penalty = cars[id].penalty
	if _shadow_wanted_lap_id != "":
		_init_ghost(has_graphics)
	if has_graphics and _shadow_rig != null:
		await _warm_shadow_ghost()

func _recording_context() -> Dictionary:
	var rec_mode := "free_flight" if track.free_flight else ("practice" if is_practice else "race")
	var race_id := ""
	var time_base := "local"
	if connection:
		var rc := connection.replay_context()
		race_id = str(rc.get("race_id", ""))
		if not race_id.is_empty():
			time_base = str(rc.get("time_base", "race_elapsed_60hz_v1"))
		elif authority_game:
			time_base = "race_elapsed_60hz_v1"
	var polyline: Array = []
	for d in range(0, ceili(track.length), 8):
		var p := track.position_at(float(d))
		polyline.append([p.x, p.z])
	var p0 := track.position_at(0.0)
	var race_roster: Array = []
	if not is_practice:
		for peer in roster:
			var row: Dictionary = roster[peer]
			race_roster.append({"slot": int(row.get("slot", 0)),
				"name": str(row.get("name", "")), "car": str(row.get("car", "")),
				"paint": str(row.get("paint", "")), "is_ai": peer < 0})
		race_roster.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
			return int(a.get("slot", 0)) < int(b.get("slot", 0)))
	return {
		"mode": rec_mode,
		"track_id": track_spec.id,
		"layout_revision": track_spec.layout_revision,
		"track_length_m": track.length,
		"route_polyline": polyline,
		"start_position": [p0.x, p0.y, p0.z],
		"car_id": cars[id].spec.id,
		"driver_name": str(roster[id].get("name", "我")),
		"slot": int(roster[id].get("slot", 0)),
		"race_id": race_id,
		"time_base": time_base,
		"practice_id": ReplayStore.new_id("practice") if is_practice else "",
		"paint_id": str(roster[id].get("paint", CarCatalog.FACTORY_PAINT)),
		"lap_count_planned": sim.target_laps,
		"rules": {"damage": sim.body_damage, "laps": sim.target_laps,
			"free_flight": track.free_flight, "mode": rec_mode},
		"race_roster": race_roster,
	}

func _update_replay_scope() -> void:
	if _rec_session == null:
		return
	var recording_id := _rec_session.playable_recording_id()
	if recording_id.is_empty():
		return
	last_replay_scope = {"practice_id": _rec_practice_id, "race_id": _rec_race_id,
		"recording_id": recording_id}

func _maybe_begin_recording() -> void:
	if _record_enabled and not _rec_begun and stage == Stage.RUNNING and _rec_session:
		_rec_session.begin()
		_rec_begun = true
		_update_replay_scope()

func _record_local_sample(command: Array, incomplete := false) -> void:
	if _rec_session == null or stage != Stage.RUNNING:
		return
	_maybe_begin_recording()
	var car: RacerSim.Car = cars[id]
	var frame := RecordingSession.make_frame(car, command, track, elapsed)
	if not authority_game:
		_queue_client_recording_frame(frame)
		return
	var crossed := car.laps != _prev_laps or (car.started_lap and not _prev_started)
	if crossed:
		var anchor := _boundary_anchor(frame)
		if _rec_session.is_recording() or _rec_session.is_waiting():
			_rec_session.on_lap_boundary(anchor, {
				"completed_laps": car.laps,
				"last_lap_s": car.last_lap if car.laps != _prev_laps else 0.0,
				"penalty_s": _prev_penalty,
				"finished_at_s": car.finished_at,
				"incomplete": incomplete,
			})
			_update_replay_scope()
		_on_player_lap_crossed(anchor)
	if _rec_session.is_awaiting_next_lap():
		# Practice stores one recording per lap; start the next lap lazily on
		# the boundary sample instead of waiting for is_recording().
		_rec_session.on_physics_sample(frame)
		_last_rec_tick = maxi(_last_rec_tick, int(frame["tick"]))
	elif _rec_session.is_recording():
		_rec_session.on_physics_sample(frame)
		_last_rec_tick = maxi(_last_rec_tick, int(frame["tick"]))
	_update_replay_scope()
	_prev_frame = frame
	_prev_laps = car.laps
	_prev_started = car.started_lap
	_prev_track_s = car.track_s
	_prev_penalty = car.penalty

func _queue_client_recording_frame(frame: Dictionary) -> void:
	if not _rec_session.is_recording():
		return
	var frame_tick := int(frame["tick"])
	var host_tick := roundi(server_time / RacerSim.STEP)
	if frame_tick > _last_rec_tick and frame_tick <= host_tick + REPLAY_CLIENT_LEAD_TICKS:
		_rec_client_frames[frame_tick] = frame

func _flush_client_recording(max_tick: int) -> void:
	var ticks := _rec_client_frames.keys()
	ticks.sort()
	for sample_tick: int in ticks:
		if sample_tick > max_tick:
			break
		if sample_tick > _last_rec_tick and _rec_session.is_recording():
			_rec_session.on_physics_sample(_rec_client_frames[sample_tick])
			_last_rec_tick = sample_tick
		_rec_client_frames.erase(sample_tick)

func _record_client_snapshot(car: RacerSim.Car) -> void:
	if not _rec_session:
		return
	_maybe_begin_recording()
	if not _rec_session.is_recording():
		_rec_client_frames.clear()
		return
	var frame := RecordingSession.make_frame(car, _rec_client_command, track, server_time)
	var host_tick := int(frame["tick"])
	_queue_client_recording_frame(frame)
	if car.started_lap and (not _rec_client_started or car.laps > _rec_client_laps):
		var crossing := clampf(car.lap_started_at, 0.0, server_time)
		var crossing_us := roundi(crossing * 1000000.0)
		var boundary_tick := roundi(crossing / RacerSim.STEP)
		var anchor_frame: Dictionary = _rec_client_frames.get(boundary_tick, frame)
		# Flush pre-line samples into the old lap before processing the host's line.
		var last_before := boundary_tick - int(ReplayChunkCodec.tick_to_us(boundary_tick) >= crossing_us)
		_flush_client_recording(last_before)
		var official_s := car.last_lap if _rec_client_started and car.laps == _rec_client_laps + 1 else 0.0
		_rec_session.on_lap_boundary({
			"t_us": crossing_us, "tick": crossing / RacerSim.STEP,
			"pos": anchor_frame["pos"], "quat": anchor_frame["quat"], "vel": anchor_frame["vel"],
			"prog_cm": anchor_frame["prog_cm"], "speed_kph": (anchor_frame["vel"] as Vector3).length() * 3.6,
		}, {
			"completed_laps": car.laps, "last_lap_s": official_s,
			"penalty_s": maxf(0.0, official_s - (crossing - _rec_client_lap_start)),
			"finished_at_s": car.finished_at,
		})
		_rec_client_started = true
		_rec_client_laps = car.laps
		_rec_client_lap_start = crossing
	_flush_client_recording(host_tick)
	# Rollback rebuilds everything still ahead of the host from input_history.
	_rec_client_frames.clear()
	_update_replay_scope()

func _boundary_anchor(frame: Dictionary) -> Dictionary:
	var speed_kph := (frame["vel"] as Vector3).length() * 3.6
	if _prev_frame.is_empty():
		return {"t_us": ReplayChunkCodec.tick_to_us(int(frame["tick"])),
			"tick": float(frame["tick"]), "pos": frame["pos"], "quat": frame["quat"],
			"vel": frame["vel"], "prog_cm": int(frame.get("prog_cm", ReplayChunkCodec.PROGRESS_UNKNOWN)),
			"speed_kph": speed_kph}
	var length := track.length
	var cur_s: float = cars[id].track_s
	var advance := wrapf(cur_s - _prev_track_s, -length * 0.5, length * 0.5)
	var to_gate := fposmod(-_prev_track_s, length)
	var alpha := clampf(to_gate / advance, 0.0, 1.0) if advance > 0.01 else 0.0
	var tickf := lerpf(float(_prev_frame["tick"]), float(frame["tick"]), alpha)
	return {
		"t_us": int(round(tickf * 1000000.0 / 60.0)),
		"tick": tickf,
		"pos": (_prev_frame["pos"] as Vector3).lerp(frame["pos"], alpha),
		"quat": (_prev_frame["quat"] as Quaternion).slerp(frame["quat"], alpha).normalized(),
		"vel": (_prev_frame["vel"] as Vector3).lerp(frame["vel"], alpha),
		"prog_cm": int(frame.get("prog_cm", ReplayChunkCodec.PROGRESS_UNKNOWN)),
		"speed_kph": speed_kph,
	}

func _recording_hud_text() -> String:
	if _rec_session == null:
		return ""
	if _rec_session.is_recording() or _rec_session.is_waiting():
		var text := _rec_session.status_text()
		if not authority_game:
			text += " · 本机记录"
		return text
	if Time.get_ticks_msec() < _rec_notice_until:
		return _rec_notice
	return ""

# ---- shadow ghost ------------------------------------------------------------

func _init_ghost(has_graphics: bool) -> void:
	if not is_practice or track.free_flight:
		return
	var lap := _rec_store.lap(_shadow_wanted_lap_id)
	if lap.is_empty():
		_rec_notice = "影子不可用：记录已删除"
		_rec_notice_until = Time.get_ticks_msec() + 6000
		return
	var rec := _rec_store.recording(str(lap.get("recording_id", "")))
	var elig := ReplayPackage.shadow_eligibility(_rec_store, _shadow_wanted_lap_id)
	var reason := str(elig.get("reason", ""))
	if reason.is_empty() and (str(rec.get("track_id", "")) != track_spec.id \
			or int(rec.get("layout_revision", 1)) != track_spec.layout_revision):
		reason = "影子赛道布局与当前比赛不匹配"
	elif reason.is_empty() and not CarCatalog.has_car(str(rec.get("car_id", ""))):
		reason = "本机没有影子车型资源"
	if not bool(elig.get("ok", false)) or not reason.is_empty():
		_rec_notice = "影子不可用：" + reason
		_rec_notice_until = Time.get_ticks_msec() + 6000
		return
	_shadow_lap = lap
	_shadow_track = PlaybackTrack.new(_rec_store, str(rec["recording_id"]))
	var start_us := int(lap["lap_start_us"])
	var end_us := int(lap["lap_end_us"])
	var range_frames := _shadow_track.cache_time_range(start_us, end_us)
	for f in range_frames:
		var t := ReplayChunkCodec.tick_to_us(int(f["tick"]))
		if t >= start_us and t <= end_us:
			_shadow_frames.append(f)
	_build_shadow_arrival_index(start_us)
	if has_graphics:
		_spawn_ghost_rig(CarCatalog.get_car(str(rec["car_id"])),
			CarCatalog.paint_color(CarCatalog.get_car(str(rec["car_id"])), str(rec.get("paint_id", ""))))

func _spawn_ghost_rig(spec: CarSpec, paint: Color) -> void:
	var rig := RoadCarVisual.new()
	rig.name = "ShadowGhost"
	add_child(rig)
	rig.configure(spec, paint, profile.quality > 0, false, false)
	rig.visible = false
	for node in rig.find_children("*", "MeshInstance3D", true, false):
		var mesh := node as MeshInstance3D
		mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var src: Material = mesh.material_override
		var base: StandardMaterial3D = src as StandardMaterial3D
		if base == null and mesh.mesh:
			base = mesh.mesh.surface_get_material(0) as StandardMaterial3D
		if base:
			var ghost := base.duplicate() as StandardMaterial3D
			ghost.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			var col := ghost.albedo_color
			col.a = 0.38
			ghost.albedo_color = col
			mesh.material_override = ghost
			_shadow_mats.append(ghost)
	_shadow_rig = rig
	_shadow_alpha = 0.38

func _set_shadow_alpha(alpha: float) -> void:
	if is_equal_approx(alpha, _shadow_alpha):
		return
	for mat in _shadow_mats:
		var material := mat as StandardMaterial3D
		var color := material.albedo_color
		color.a = alpha
		material.albedo_color = color
	_shadow_alpha = alpha

func _warm_shadow_ghost() -> void:
	# The ordinary race warm-up only visits `visuals`; this separate, translucent
	# rig needs its own light/material variants compiled under the loading cover.
	var initial_pose := _shadow_track.pose_at(int(_shadow_lap.get("lap_start_us", 0)))
	if not bool(initial_pose.get("ok", false)):
		return
	var player_rig: RoadCarVisual = visuals[id]
	var appearances := [Vector2i(0, 0), Vector2i(0, 1), Vector2i(1, 0), Vector2i(1, 1)]
	for appearance in appearances:
		_shadow_rig.apply_lights(bool(appearance.x), bool(appearance.y), true)
		_shadow_rig.set_jets(false)
		for distance: float in [6.0, 18.0, 42.0]:
			_set_shadow_alpha(0.14 if distance < 7.0 else 0.38)
			for angle: float in [0.0, PI * 0.5, PI]:
				_shadow_rig.global_transform = player_rig.global_transform.translated_local(
					Vector3(0.0, 0.0, -distance))
				_shadow_rig.rotate_y(angle)
				_shadow_rig.visible = true
				await RenderingServer.frame_post_draw
				if not is_inside_tree():
					return
	_shadow_rig.position = initial_pose["pos"]
	_shadow_rig.basis = initial_pose["basis"]
	_shadow_rig.apply_lights(bool(int(initial_pose.get("appear", 0)) & 1),
		bool(int(initial_pose.get("appear", 0)) & 2), true)
	_shadow_rig.set_jets(bool(int(initial_pose.get("status", 0)) & 4))
	_set_shadow_alpha(0.38)
	_shadow_rig.visible = false

func _build_shadow_arrival_index(start_us: int) -> void:
	_shadow_arrival_s = PackedFloat32Array()
	_shadow_arrival_t = PackedFloat32Array()
	var points: Array[Vector2] = []
	for frame in _shadow_frames:
		var pc := int(frame.get("prog_cm", ReplayChunkCodec.PROGRESS_UNKNOWN))
		if pc == ReplayChunkCodec.PROGRESS_UNKNOWN:
			continue
		var progress := fposmod(float(pc) * 0.01, track.length)
		var arrival := float(ReplayChunkCodec.tick_to_us(int(frame["tick"])) - start_us) / 1000000.0
		points.append(Vector2(progress, arrival))
	points.sort_custom(func(a: Vector2, b: Vector2) -> bool:
		if is_equal_approx(a.x, b.x):
			return a.y < b.y
		return a.x < b.x)
	for point in points:
		_shadow_arrival_s.append(point.x)
		_shadow_arrival_t.append(point.y)

func _on_player_lap_crossed(anchor: Dictionary) -> void:
	if _shadow_lap.is_empty():
		return
	# A flying-lap ghost must not run against the player's standing-start first
	# lap; a first-lap ghost runs on the first lap as before.
	var shadow_first := bool(_shadow_lap.get("is_start_lap", false))
	var player_first := int(cars[id].laps) == 0
	if player_first and not shadow_first:
		_shadow_active = false
		_shadow_player_lap_start_us = 0
		if _shadow_rig != null:
			_shadow_rig.visible = false
		if hud != null:
			hud.set_shadow_gap("")
		return
	_shadow_player_lap_start_us = int(anchor.get("t_us", 0))
	_shadow_active = true

func _shadow_arrival_us(at_s_m: float) -> float:
	# Ghost lap time (s within the lap) at which the ghost was at route s.
	if _shadow_arrival_s.is_empty() or track.length <= 0.0:
		return -1.0
	var at := fposmod(at_s_m, track.length)
	var next := _shadow_progress_lower_bound(at)
	var next_index := next % _shadow_arrival_s.size()
	var previous_index := (next_index - 1 + _shadow_arrival_s.size()) % _shadow_arrival_s.size()
	var best := -1.0
	var best_err := INF
	for index in [previous_index, next_index]:
		var err := absf(wrapf(_shadow_arrival_s[index] - at,
			-track.length * 0.5, track.length * 0.5))
		var arrival := _shadow_arrival_t[index]
		if err < best_err or (is_equal_approx(err, best_err) and arrival < best):
			best_err = err
			best = arrival
	if best_err > 25.0:
		return -1.0
	return best

func _shadow_progress_lower_bound(progress: float) -> int:
	var lo := 0
	var hi := _shadow_arrival_s.size()
	while lo < hi:
		var mid := (lo + hi) >> 1
		if _shadow_arrival_s[mid] < progress:
			lo = mid + 1
		else:
			hi = mid
	return lo

func _update_ghost(delta: float) -> void:
	if _shadow_lap.is_empty() or _shadow_rig == null:
		return
	var hide := _shadow_hidden or not _shadow_active or paused_menu or _ab_ready_in > 0.0
	if hide:
		_shadow_rig.visible = false
		hud.set_shadow_gap("")
		return
	var rec_start := int(_shadow_lap.get("lap_start_us", 0))
	var rec_end := int(_shadow_lap.get("lap_end_us", 0))
	var player_t := float(elapsed) - float(_shadow_player_lap_start_us) / 1000000.0
	if player_t < 0.0:
		_shadow_rig.visible = false
		return
	var target := rec_start + int(round(player_t * 1000000.0))
	if target > rec_end:
		_shadow_rig.visible = false
		hud.set_shadow_gap("")
		return
	var pose := _shadow_track.pose_at(target)
	if not bool(pose.get("ok", false)):
		_shadow_rig.visible = false
		hud.set_shadow_gap("")
		return
	_shadow_rig.visible = true
	_shadow_rig.position = pose["pos"]
	_shadow_rig.basis = pose["basis"]
	var speed := (pose["vel"] as Vector3).length()
	_shadow_roll = wrapf(_shadow_roll - speed * delta / _shadow_rig.spec.wheel_radius, -PI, PI)
	var spin := Basis(_shadow_rig.spec.wheel_spin_axis.normalized(), _shadow_roll)
	for i in range(_shadow_rig.wheels.size()):
		_shadow_rig.wheels[i].basis = _shadow_rig.wheel_rest[i] * spin
	var appear := int(pose.get("appear", 0))
	_shadow_rig.apply_lights(bool(appear & 1), bool(appear & 2))
	_shadow_rig.set_jets(bool(int(pose.get("status", 0)) & 4))
	# Fade when close to the player so overlap never blocks the view.
	var me_pos: Vector3 = cars[id].position
	var alpha := 0.38
	if _shadow_rig.position.distance_to(me_pos) < 7.0:
		alpha = 0.14
	_set_shadow_alpha(alpha)
	# Gap readout only once both cars have passed the same route position.
	if cars[id].started_lap:
		var ghost_arrival := _shadow_arrival_us(cars[id].track_s)
		if ghost_arrival >= 0.0 and player_t >= 0.05:
			var diff := player_t - ghost_arrival
			if diff > 0.005:
				hud.set_shadow_gap("影子 · 落后 %.3f s" % diff)
			elif diff < -0.005:
				hud.set_shadow_gap("影子 · 领先 %.3f s" % -diff)
			else:
				hud.set_shadow_gap("影子 · 并驾齐驱")
			return
	hud.set_shadow_gap("")

# ---- local practice A/B loop -------------------------------------------------

func _ab_available() -> bool:
	return is_practice and authority_game and challenge == null and track != null and not track.free_flight

func _ab_hint(text: String) -> void:
	_ab_notice = text
	_ab_notice_until = Time.get_ticks_msec() + 4000

func _ab_hud_text() -> String:
	if not _ab_available():
		return ""
	if _ab_ready_in > 0.0:
		return "A/B · 准备 %d" % maxi(1, ceili(_ab_ready_in))
	if Time.get_ticks_msec() < _ab_notice_until:
		return _ab_notice
	if _ab_snapshot.is_empty():
		return ""
	return "赛段循环练习中 · %s 返回 A · ESC 调整 / 结束" % profile.keys.main_label(RaceKeyBindings.Action.RESET)

func _show_ab_editor() -> void:
	if not _ab_available() or stage != Stage.RUNNING:
		return
	paused_menu = true
	hud.clear_overlay()
	var editor := PracticeSegment.new()
	hud.add_child(editor)
	hud.overlay = editor
	if hud.touch:
		hud.touch.hide()
	var a := _ab_selection_a if _ab_selection_a >= 0.0 else fposmod(cars[id].track_s, track.length)
	var b := _ab_selection_b if _ab_selection_b >= 0.0 else fposmod(a + 150.0, track.length)
	editor.setup(track, track_spec, profile.quality, a, b, _ab_countdown_s, not _ab_snapshot.is_empty())
	editor.back_requested.connect(_show_pause)
	editor.end_requested.connect(func() -> void:
		_ab_clear()
		_show_pause())
	editor.start_requested.connect(_ab_start_selection)

func _ab_start_selection(a: float, b: float, seconds: float) -> void:
	if not _ab_available() or stage != Stage.RUNNING or not paused_menu:
		return
	if not is_finite(a) or not is_finite(b) or not is_finite(seconds):
		return
	a = fposmod(a, track.length)
	b = fposmod(b, track.length)
	var span := fposmod(b - a, track.length)
	if span < 5.0 or track.length - span < 5.0:
		return
	_ab_selection_a = a
	_ab_selection_b = b
	_ab_countdown_s = clampf(roundf(seconds), 0.0, 30.0)
	_rec_settings.practice_countdown_s = _ab_countdown_s
	_rec_settings.save_local()
	var recording := _ab_end_section()
	var car: RacerSim.Car = cars[id]
	# Start from rest on the chosen road position, retaining the current car's
	# energy and damage. A wreck is repaired so the practice can actually start.
	if car.wrecked():
		car.health = car.max_health()
		car.wreck_seconds_left = 0.0
		car.self_destructed = false
		car.engine_failed = false
		car.engine_heat = 0.0
		car.vortex_wreck = false
	sim._place(car, a, 0.0)
	car.safe_s = a
	car.safe_lane = 0.0
	car.started_lap = true
	car.lap_started_at = elapsed
	car.penalty = 0.0
	car.reset_until = elapsed
	car.next_gate = 0
	while car.next_gate < track.checkpoints.size() and track.checkpoints[car.next_gate] <= a:
		car.next_gate += 1
	car.progress = car.laps * track.length + a
	_ab_capture_start()
	_ab_b_station = b
	paused_menu = false
	hud.clear_overlay()
	_ab_return_to_a(recording)

func _ab_anchor() -> Dictionary:
	var car: RacerSim.Car = cars[id]
	var frame := RecordingSession.make_frame(car, RacerSim.neutral(lamps, reset_token), track, elapsed)
	return {"tick": float(frame["tick"]), "t_us": ReplayChunkCodec.tick_to_us(int(frame["tick"])),
		"pos": frame["pos"], "quat": frame["quat"], "vel": frame["vel"],
		"prog_cm": frame["prog_cm"], "speed_kph": car.velocity.length() * 3.6}

func _ab_end_section() -> bool:
	if not _rec_session:
		return false
	_maybe_begin_recording()
	return _rec_session.end_practice_section(_ab_anchor(), cars[id].laps)

func _ab_begin_section() -> void:
	_rec_session.begin_practice_section(_ab_anchor(), cars[id].laps)
	_rec_begun = true
	# Include the exact marker pose so the whole A -> B fragment is playable.
	_rec_session.on_physics_sample(RecordingSession.make_frame(cars[id], gather_input(), track, elapsed))
	_update_replay_scope()

func _ab_capture_start() -> void:
	var car: RacerSim.Car = cars[id]
	car.lap_incomplete = true
	_ab_snapshot = {"car": car.practice_snapshot(), "elapsed": elapsed, "view": view,
		"pickups": pickups.respawns.duplicate(), "wing_token": _wing_token, "dash_token": _dash_token}
	if visuals.has(id):
		_ab_snapshot["visual"] = (visuals[id] as RoadCarVisual).practice_snapshot()
	_lap_rank_hold_until_ms = 0

func _ab_crossed_b(previous: float, car: RacerSim.Car) -> bool:
	if _ab_snapshot.is_empty() or _ab_b_station < 0.0 or not _ab_available():
		return false
	var advance := wrapf(car.track_s - previous, -track.length * 0.5, track.length * 0.5)
	var to_b := fposmod(_ab_b_station - previous, track.length)
	return advance > 0.0 and advance < 8.0 and to_b <= advance \
		and car.velocity.dot(track.forward_at(_ab_b_station)) > 0.0

func _ab_return_to_a(resume_recording := false) -> void:
	var recording := resume_recording or _ab_end_section()
	var car: RacerSim.Car = cars[id]
	var best := car.best_lap
	car.restore_practice_snapshot(_ab_snapshot["car"])
	if best > 0.0 and (car.best_lap == 0.0 or best < car.best_lap):
		car.best_lap = best
	var shift := elapsed - float(_ab_snapshot["elapsed"])
	car.lap_started_at += shift
	car.reset_until += shift
	car.refill_retry_until += shift
	car.lap_incomplete = true
	var respawns: PackedFloat32Array = _ab_snapshot["pickups"].duplicate()
	for i in respawns.size():
		respawns[i] += shift
	pickups.apply_snapshot(respawns)
	lamps = car.lamps
	reset_token = car.reset_seen
	_wing_token = int(_ab_snapshot["wing_token"])
	_dash_token = int(_ab_snapshot["dash_token"])
	_first_destruct_key = 0
	_tap_code = 0
	_keyboard_steer_time = 0.0
	prediction_offset = Vector3.ZERO
	_camera_tremor = 0.0
	_prev_laps = car.laps
	_prev_started = car.started_lap
	_prev_track_s = car.track_s
	_prev_penalty = car.penalty
	_prev_frame = RecordingSession.make_frame(car, RacerSim.neutral(lamps, reset_token), track, elapsed)
	_shadow_player_lap_start_us = roundi(car.lap_started_at * 1000000.0)
	_shadow_active = car.started_lap
	_lap_rank_hold_until_ms = 0
	_ab_ready_in = _ab_countdown_s
	if visuals.has(id):
		var rig: RoadCarVisual = visuals[id]
		rig.restore_practice_snapshot(_ab_snapshot["visual"], car)
		rig.position = car.position
		rig.basis = Basis.from_euler(Vector3(car.aero.pitch, car.yaw, car.aero.roll)) if car.flying() else track.surface_basis_at(car.track_s, car.yaw)
		_seen_wrecks[id] = car.wreck_count
		if _wreck_bursts.has(id):
			_wreck_bursts[id].stop()
	if effects:
		effects.finish_contact_warmup()
	_set_view(int(_ab_snapshot["view"]) as View)
	if recording:
		_ab_begin_section()
	_ab_hint("赛段循环练习中 · ESC 调整 / 结束")
	if _ab_ready_in > 0.0:
		hud.show_practice_countdown(ceili(_ab_ready_in))

func _ab_clear() -> void:
	_ab_snapshot = {}
	_ab_b_station = -1.0
	_ab_ready_in = 0.0
	# Clearing markers cannot make the current partial lap eligible again.
	_ab_hint("已结束赛段练习 · 当前未完成圈不计整圈排名")

func gather_input() -> Array:
	var command := _driving_controls()
	if cars[id].aero:
		var grip := not paused_menu and _ab_ready_in <= 0.0 and (hud.touch.grip if hud.touch else profile.keys.held(RaceKeyBindings.Action.GRIP))
		command.append_array([_wing_token, grip, _dash_token])
	return command

func _driving_controls() -> Array:
	if paused_menu or _ab_ready_in > 0.0:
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
	_record_local_sample(cmd)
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
		var confirmed: Array = input_history.pop_front()
		_rec_client_command = confirmed[1]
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
			if not authority_game and stage in [Stage.RUNNING, Stage.RESULTS]:
				_record_client_snapshot(car)
	if cars.has(id) and stage == Stage.RUNNING:
		elapsed = server_time
		var me: RacerSim.Car = cars[id]
		var before_replay := me.position
		for frame: Array in input_history:
			elapsed += RacerSim.STEP
			_simulate_local(frame[1], elapsed)
			if _rec_session and _rec_session.is_recording():
				_queue_client_recording_frame(RecordingSession.make_frame(me, frame[1], track, elapsed))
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
		_push_state()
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
	if _rec_session and _rec_session.is_recording():
		var finish_time: float = cars[id].finished_at
		if not authority_game:
			for row: Dictionary in order:
				if int(row["id"]) == id:
					finish_time = float(row["time"])
					break
			if finish_time > 0.0:
				_flush_client_recording(ceili(finish_time / RacerSim.STEP) - 1)
			_rec_client_frames.clear()
		_rec_session.finish({"finished_at_s": finish_time, "completed_laps": sim.target_laps})
	_update_replay_scope()
	hud.show_results(order, id, authority_game, not last_replay_scope.is_empty(), is_practice)

func _show_challenge_result() -> void:
	stage = Stage.RESULTS
	paused_menu = false
	var new_best := profile.record_challenge(track_spec, challenge.result)
	hud.update_challenge(challenge.result, challenge.limit_seconds, "")
	hud.show_challenge_result(track_spec.display_name, challenge.result, new_best)

func _update_vehicle_visuals(delta: float) -> void:
	prediction_offset = prediction_offset.lerp(Vector3.ZERO, 1.0 - exp(-delta * 11.5))
	var moving := stage == Stage.RUNNING and not (is_practice and paused_menu) and _ab_ready_in <= 0.0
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
		rig.animate_drive(0.0 if _ab_ready_in > 0.0 else delta, car)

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
		audio.drive(me, delta, stage == Stage.RUNNING and not (is_practice and paused_menu) and _ab_ready_in <= 0.0)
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
	_update_ghost(delta)
	_service_lap_rank()
	_update_lap_rank(me)
	_hud_delay -= delta
	if _hud_delay > 0.0:
		return
	_hud_delay = 0.047
	var marks: Array = []
	for peer: int in cars:
		if not cars[peer].retired:
			marks.append([cars[peer].position, paints[peer], peer == id])
	if _shadow_rig != null and _shadow_rig.visible:
		marks.append([_shadow_rig.position, RaceUI.ICE, false, true])
	var remaining := maxf(0.0, finish_deadline - elapsed)
	hud.update_hud(me, elapsed, starts_in, stage, _ranking().find(id) + 1, cars.size(),
		marks, profile.best_lap(track_spec.record_id(), me.spec.id) if is_practice and not challenge else 0.0, remaining)
	if challenge:
		var scoring := challenge.result if not challenge.result.is_empty() else challenge.snapshot(elapsed)
		var active := stage == Stage.RUNNING
		hud.update_challenge(scoring, challenge.limit_seconds, challenge.feedback(elapsed) if active else "",
			challenge.upcoming() if active else "")
	hud.set_recording_status(_recording_hud_text())
	hud.set_practice_loop_status(_ab_hud_text())
	hud.update_practice_countdown(ceili(_ab_ready_in))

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
	if _ab_ready_in > 0.0:
		return true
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
	if challenge or stage != Stage.RUNNING or paused_menu or _ab_ready_in > 0.0 or car.retired or car.finished_at > 0.0 or car.wrecked():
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
	if not challenge and authority_game and stage == Stage.RUNNING and cars.has(peer):
		sim.self_destruct(cars[peer], expected_wreck_count)

func toggle_pause() -> bool:
	if not ready_to_render or stage == Stage.RESULTS:
		return false
	if hud.settings_open:
		_show_pause()
		return true
	if hud.overlay is PracticeSegment:
		_show_pause()
		return true
	paused_menu = not paused_menu
	if paused_menu:
		_show_pause()
	else:
		hud.clear_overlay()
		if _ab_ready_in > 0.0:
			hud.show_practice_countdown(ceili(_ab_ready_in))
	return true

func _camera_action() -> bool:
	if stage == Stage.RESULTS or _ab_ready_in > 0.0:
		return false
	_cycle_view()
	return true

func _toggle_lights() -> void:
	if _ab_ready_in > 0.0:
		return
	lamps = not lamps
	if stage != Stage.RUNNING:
		cars[id].lamps = lamps

func _reset_action() -> bool:
	if stage != Stage.RUNNING or paused_menu or _ab_ready_in > 0.0:
		return false
	if _ab_available() and not _ab_snapshot.is_empty() and _ab_b_station >= 0.0:
		_ab_return_to_a()
		return true
	reset_token += 1
	return true

func _show_pause() -> void:
	hud.update_key_labels(profile.keys)
	var extras: Array = []
	if _ab_available() and stage == Stage.RUNNING:
		extras.append({"text": "调整练习赛段" if not _ab_snapshot.is_empty() else "赛段循环练习", "event": "ab_edit"})
		if not _ab_snapshot.is_empty():
			extras.append({"text": "结束赛段练习", "event": "ab_end"})
	if challenge:
		if stage == Stage.RUNNING:
			extras.append({"text": "结束并结算", "event": "challenge_stop"})
		else:
			extras.append({"text": "返回挑战列表", "event": "challenge_tracks"})
		hud.show_pause(false, profile, extras, true)
		return
	if is_practice and _rec_session:
		if track.free_flight:
			if _rec_session.is_recording():
				extras.append({"text": "立即停止并保存", "event": "rec_stop_now"})
			elif _rec_session.is_waiting():
				extras.append({"text": "取消预约录制", "event": "rec_reserve"})
			else:
				extras.append({"text": "从现在开始录制", "event": "rec_start_now"})
		else:
			if _rec_session.is_waiting():
				extras.append({"text": "取消预约录制", "event": "rec_reserve"})
			elif _rec_session.is_recording():
				if not _rec_session.stop_at_lap_end:
					extras.append({"text": "本圈 / 循环结束后停止记录" if not _ab_snapshot.is_empty() else "本圈结束后停止记录", "event": "rec_stop_end"})
				extras.append({"text": "立即停止并保存未完成圈" if cars[id].lap_incomplete else "立即停止（丢弃本圈）", "event": "rec_stop_now"})
			else:
				extras.append({"text": "从下一圈 / 循环开始录制" if not _ab_snapshot.is_empty() else "从下一圈开始录制", "event": "rec_reserve"})
	if _rec_session and not is_practice and _rec_session.is_recording():
		extras.append({"text": "停止记录我的驾驶", "event": "rec_stop_race"})
	if not _shadow_lap.is_empty():
		extras.append({"text": "显示虚影" if _shadow_hidden else "隐藏虚影", "event": "rec_hide_ghost"})
	if not last_replay_scope.is_empty():
		extras.append({"text": "分析本次", "event": "analyze_last"})
	hud.show_pause(not is_practice, profile, extras)

func _set_music_enabled(enabled: bool) -> void:
	profile.music_enabled = enabled
	profile.save_local()
	if audio:
		audio.update_music(stage == Stage.RUNNING, enabled)

func _set_music_volume(value: float) -> void:
	profile.set_music_volume(value)
	if audio:
		audio.set_music_volume(profile.music_volume)

func _set_show_lap_rank(enabled: bool) -> void:
	profile.set_show_lap_rank(enabled)
	if not _lap_rank_available or hud == null:
		return
	hud.set_lap_rank_enabled(enabled)
	_lap_rank_force = true
	_lap_rank_last_lap = -1
	_lap_rank_last_started = false
	_lap_rank_loading_shown = -1
	_lap_rank_hold_until_ms = 0
	if enabled:
		if not _lap_rank_ready:
			_start_lap_rank_load()
	elif not _lap_rank_ready:
		_cancel_lap_rank_load()

func _start_lap_rank_load() -> void:
	if _lap_rank_ready or _lap_rank_task >= 0 or not _lap_rank_available or _rec_store == null:
		return
	var holder := LapRankHistory.LoadResult.new()
	var root_path := _rec_store.root_path()
	var track_id := track_spec.id
	var layout_revision := track_spec.layout_revision
	var track_length_m := track.length
	var local_car: RacerSim.Car = cars[id]
	var car_id := local_car.spec.id
	var callable := func() -> void:
		holder.result = LapRankHistory.load_from_root(root_path, track_id, layout_revision,
			track_length_m, car_id, holder.cancel_token)
	var task_id := WorkerThreadPool.add_task(callable)
	if task_id < 0:
		holder.result = LapRankHistory.load_from_root(root_path, track_id, layout_revision,
			track_length_m, car_id)
		_apply_lap_rank_result(holder.result)
		return
	_lap_rank_task = task_id
	_lap_rank_holder = holder
	_lap_rank_loading_shown = -1

func _apply_lap_rank_result(result: Dictionary) -> void:
	_lap_rank_first = result.get("first", [])
	_lap_rank_nonfirst = result.get("nonfirst", [])
	_lap_rank_ready = true
	_lap_rank_force = true
	_lap_rank_last_lap = -1
	_lap_rank_loading_shown = -1
	var error := str(result.get("error", ""))
	if not error.is_empty() and error != "cancelled":
		push_warning("Lap rank history unavailable: " + error)

func _cancel_lap_rank_load(immediate := false) -> void:
	if _lap_rank_holder != null:
		_lap_rank_holder.cancel_token["cancelled"] = true
	if _lap_rank_task >= 0:
		if immediate or WorkerThreadPool.is_task_completed(_lap_rank_task):
			WorkerThreadPool.wait_for_task_completion(_lap_rank_task)
		else:
			_lap_rank_retired.append({"id": _lap_rank_task, "holder": _lap_rank_holder})
		_lap_rank_task = -1
		_lap_rank_holder = null

func _service_lap_rank() -> void:
	var i := 0
	while i < _lap_rank_retired.size():
		var retired: Dictionary = _lap_rank_retired[i]
		if WorkerThreadPool.is_task_completed(int(retired["id"])):
			WorkerThreadPool.wait_for_task_completion(int(retired["id"]))
			_lap_rank_retired.remove_at(i)
		else:
			i += 1
	if _lap_rank_task >= 0 and WorkerThreadPool.is_task_completed(_lap_rank_task):
		WorkerThreadPool.wait_for_task_completion(_lap_rank_task)
		var holder := _lap_rank_holder
		_lap_rank_task = -1
		_lap_rank_holder = null
		if holder != null and not bool(holder.cancel_token.get("cancelled", false)):
			_apply_lap_rank_result(holder.result)

func _update_lap_rank(me: RacerSim.Car) -> void:
	if not _lap_rank_available or hud == null:
		return
	if not profile.show_lap_rank or not hud.is_lap_rank_enabled():
		if is_instance_valid(hud) and hud.lap_rank != null and hud.lap_rank.visible:
			hud.hide_lap_rank()
		return
	var live := stage == Stage.RUNNING and me.started_lap and not me.retired and me.finished_at <= 0.0 \
		and not me.lap_incomplete and _ab_ready_in <= 0.0
	if not live:
		hud.hide_lap_rank()
		_lap_rank_last_lap = -1
		_lap_rank_last_started = false
		_lap_rank_loading_shown = -1
		_lap_rank_hold_until_ms = 0
		return
	var window_size := 3 if hud.touch != null else 5
	var now_ms := Time.get_ticks_msec()
	# The reel was watching the previous lap and the car just crossed the line:
	# freeze on that lap's final top-50 rank for one second before rolling into
	# the new lap. The pool and lap kind belong to the lap that just finished.
	if _lap_rank_last_started and _lap_rank_last_lap >= 0 and me.laps > _lap_rank_last_lap:
		var completed_first := _lap_rank_last_lap == 0
		if _lap_rank_ready and me.last_lap > 0.0:
			var finished_pool: Array = _lap_rank_first if completed_first else _lap_rank_nonfirst
			var final_view := LapRankHistory.compare_at(finished_pool,
				roundi(me.last_lap * 1000.0), 1.0, window_size)
			final_view["finished_lap"] = true
			hud.update_lap_rank(final_view, completed_first)
			hud.show_lap_rank_result(final_view, completed_first, _lap_rank_last_lap + 1)
			_lap_rank_hold_until_ms = now_ms + LAP_RANK_FINISH_HOLD_MS
		_lap_rank_last_lap = me.laps
		_lap_rank_last_second = -1
		_lap_rank_loading_shown = -1
		_lap_rank_force = false
	if now_ms < _lap_rank_hold_until_ms:
		return
	var first_lap := me.laps == 0
	if not _lap_rank_ready:
		if _lap_rank_task < 0:
			_start_lap_rank_load()
		var kind := 1 if first_lap else 0
		if _lap_rank_loading_shown != kind:
			hud.show_lap_rank_loading(first_lap)
			_lap_rank_loading_shown = kind
		return
	_lap_rank_loading_shown = -1
	var lap_ms := roundi((maxf(0.0, elapsed - me.lap_started_at) + maxf(0.0, me.penalty)) * 1000.0)
	var second := int(lap_ms / 1000.0)
	if not _lap_rank_force and _lap_rank_last_started and _lap_rank_last_lap == me.laps \
			and _lap_rank_last_second == second:
		return
	_lap_rank_force = false
	_lap_rank_last_started = true
	_lap_rank_last_lap = me.laps
	_lap_rank_last_second = second
	var pool: Array = _lap_rank_first if first_lap else _lap_rank_nonfirst
	var view := LapRankHistory.compare_at(pool, lap_ms, _lap_rank_progress(me), window_size)
	hud.update_lap_rank(view, first_lap)

func _lap_rank_progress(me: RacerSim.Car) -> float:
	if track.length <= 0.0:
		return LapRankHistory.MIN_PROGRESS
	var section := me.progress - float(me.laps) * track.length
	return clampf(section / track.length, LapRankHistory.MIN_PROGRESS, 1.0)

func _set_body_damage(enabled: bool) -> void:
	if not authority_game or challenge:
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
			if stage == Stage.RUNNING and not paused_menu and _ab_ready_in <= 0.0:
				_wing_token += 1
		"dash_left", "dash_right":
			if stage == Stage.RUNNING and not paused_menu and _ab_ready_in <= 0.0:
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
			if _ab_ready_in > 0.0:
				hud.show_practice_countdown(ceili(_ab_ready_in))
		"ab_edit":
			_show_ab_editor()
		"ab_end":
			if _ab_available() and paused_menu:
				_ab_clear()
				_show_pause()
		"ab_cancel_start":
			if _ab_available() and _ab_ready_in > 0.0:
				_ab_clear()
				_show_ab_editor()
		"key_settings":
			hud.show_key_settings(profile)
		"keyboard_steering":
			hud.show_keyboard_steering(profile)
		"settings":
			hud.show_settings(profile, _set_music_enabled, _set_music_volume, sim.body_damage,
				_set_body_damage if authority_game and not challenge else Callable(), challenge != null,
				_set_show_lap_rank)
		"challenge_stop":
			if challenge and stage == Stage.RUNNING and paused_menu:
				hud.show_challenge_stop(challenge.snapshot(elapsed))
		"challenge_confirm_stop":
			if challenge and stage == Stage.RUNNING and paused_menu:
				challenge.stop(elapsed)
				_show_challenge_result()
		"challenge_tracks":
			if challenge and stage != Stage.RUNNING:
				action.emit(event)
		"pause":
			_show_pause()
		"rec_reserve":
			if _rec_session.is_waiting():
				_rec_session.cancel_reservation()
			else:
				_rec_session.reserve_next_lap()
			_show_pause()
		"rec_stop_end":
			_rec_session.request_stop_at_lap_end()
			_show_pause()
		"rec_stop_now", "rec_stop_race":
			_rec_session.request_immediate_stop()
			_show_pause()
		"rec_start_now":
			if is_practice and track.free_flight and _rec_session \
					and not _rec_session.is_recording() and not _rec_session.is_waiting():
				_rec_session.begin()
				_rec_begun = true
				_update_replay_scope()
			_show_pause()
		"rec_hide_ghost":
			_shadow_hidden = not _shadow_hidden
			_show_pause()
		"analyze_last":
			action.emit("analyze_last")
		"export_last":
			action.emit("export_last")
		"room":
			if not is_practice:
				connection.reopen_room()
		"restart_race":
			if is_practice:
				action.emit(event)
		"leave", "quit", "drift_help":
			action.emit(event)

func _exit_tree() -> void:
	_cancel_lap_rank_load(true)
	for retired: Dictionary in _lap_rank_retired:
		WorkerThreadPool.wait_for_task_completion(int(retired["id"]))
	_lap_rank_retired.clear()
	if challenge and stage == Stage.RUNNING and challenge.result.is_empty():
		challenge.stop(elapsed)
		profile.record_challenge(track_spec, challenge.result)
	# Leaving the race tail-commits any pending recording (spec §2).
	if _rec_session:
		_rec_session.finish()
	if is_instance_valid(hud):
		hud.queue_free()
