extends SceneTree
## Godot --headless --path . --script res://tools/verify_practice_loop.gd
## Uses an isolated recording store and never writes the player's profile.

const History := preload("res://game/lap_rank_history.gd")
const AIHistory := preload("res://game/ai_lap_history.gd")
const Aero := preload("res://game/aero_state.gd")
const Challenge := preload("res://game/challenge/challenge_run.gd")
var _failures := 0
var _checks := 0
var _store: ReplayStore

class TestProfile extends DriverProfile:
	var writes := 0
	func record_lap(_track_id: String, _car: String, _time: float) -> void:
		writes += 1
	func save_local() -> void:
		pass

class TestSettings extends ReplaySettings:
	var writes := 0
	func save_local() -> void:
		writes += 1

func _initialize() -> void:
	call_deferred("_run")

func _expect(ok: bool, reason: String) -> void:
	_checks += 1
	if not ok:
		_failures += 1
		push_error("PRACTICE LOOP: " + reason)

func _run() -> void:
	ReplayStore.root_override = "user://practice_loop_verify_%d" % OS.get_process_id()
	_store = ReplayStore.new()
	_store.set_root_for_test(ReplayStore.root_override)
	_snapshot_checks()
	_session_checks()
	await _race_checks()
	print("PRACTICE LOOP checks: %d checked, %d failure(s)" % [_checks, _failures])
	quit(1 if _failures else 0)

func _snapshot_checks() -> void:
	for spec in CarCatalog.CARS:
		var car := RacerSim.Car.new()
		car.spec = spec
		if spec.aero:
			car.aero = Aero.new()
			car.aero.wings = 0.7
			car.aero.pressure = 53.0
			car.aero.suction = true
		car.position = Vector3(2, 3, 4)
		car.velocity = Vector3(1, 2, 30)
		car.laps = 4
		car.lap_started_at = 12.5
		car.refill_retry_until = 19.0
		car.reset_until = 20.0
		car.nitro = 2.7
		car.health = 55.0
		car.vortex_ticks = 5
		car.vortex_enabled = false
		car.overdrive_charge = 1.2
		car.overdrive_active = true
		car.engine_heat = 0.6
		car.drift_reverse_time = 0.12
		var saved := car.practice_snapshot()
		var wire := car.serialize().duplicate(true)
		car.position = Vector3.ZERO
		car.velocity = Vector3.ZERO
		car.laps = 0
		car.refill_retry_until = 0
		car.vortex_ticks = 0
		car.vortex_enabled = true
		car.nitro = 0
		car.health = 1
		car.overdrive_active = false
		if car.aero:
			car.aero.reset()
			car.aero.pressure = 0
		car.restore_practice_snapshot(saved)
		_expect(car.practice_snapshot() == saved, "%s restores all local fields and aero" % spec.id)
		_expect(car.serialize() == wire, "%s leaves wire format unchanged" % spec.id)
		car.position += Vector3.ONE
		car.restore_practice_snapshot(saved)
		_expect(car.position == Vector3(2, 3, 4), "%s snapshot survives repeated restores" % spec.id)

func _ctx() -> Dictionary:
	return {"mode": "practice", "practice_id": "loop_test", "track_id": "loop_test",
		"layout_revision": 1, "track_length_m": 1000.0, "car_id": "luce_spider", "rules": {}}

func _frame(tick: int, x: float) -> Dictionary:
	return {"tick": tick, "pos": Vector3(x, 0, 0), "quat": Quaternion.IDENTITY,
		"vel": Vector3(6, 0, 0), "prog_cm": roundi(x * 100), "steer": 0.0,
		"thr": 1.0, "brk": 0.0, "status": 0, "rpm": 2000, "appear": 1}

func _anchor(tick: int, x: float) -> Dictionary:
	var frame := _frame(tick, x)
	frame["t_us"] = ReplayChunkCodec.tick_to_us(tick)
	frame["speed_kph"] = 21.6
	return frame

func _session_checks() -> void:
	var session := RecordingSession.new(_store, _ctx())
	for run in 2:
		var start := 120 + run * 240
		session.begin_practice_section(_anchor(start, 0.0), 2)
		for i in 241:
			session.on_physics_sample(_frame(start + i, i * 0.1))
		_expect(session.end_practice_section(_anchor(start + 240, 24.0), 2), "marker saves and continues")
	_expect(_store.recordings().size() == 2 and _store.laps().size() == 2, "each loop saves a separate fragment")
	for lap in _store.laps():
		_expect(lap["status"] == "incomplete" and int(lap["official_us"]) == 0, "fragment has no official lap time")
		_expect(int(lap["lap_number"]) == 2, "fragment preserves the saved lap number")
		_expect(bool((lap["start_anchor"] as Dictionary).get("practice_marker", false)), "A anchor persisted")
		_expect(bool((lap["end_anchor"] as Dictionary).get("practice_marker", false)), "B anchor persisted")
		_expect(not bool(ReplayPackage.shadow_eligibility(_store, lap["lap_id"]).get("ok", false)), "partial lap cannot be a whole-lap ghost")
	var plane_a := SegmentQuery.make_plane(Vector3.ZERO, Vector3.RIGHT, 5.0)
	var plane_b := SegmentQuery.make_plane(Vector3(24, 0, 0), Vector3.RIGHT, 5.0)
	var passages: Array = SegmentQuery.query(_store, plane_a, plane_b, {})["passages"]
	_expect(passages.size() == 2, "exact marker endpoints qualify as two passages")
	for p in passages:
		_expect(absi(int(p["duration_us"]) - 4000000) < 2000, "marker passage duration excludes countdown")
	_expect((SegmentQuery.query(_store, plane_a, plane_b, {"include_incomplete": false})["passages"] as Array).is_empty(), "incomplete filter excludes partial laps")
	var interior_a := SegmentQuery.make_plane(Vector3(2, 0, 0), Vector3.RIGHT, 5.0)
	var interior_b := SegmentQuery.make_plane(Vector3(18, 0, 0), Vector3.RIGHT, 5.0)
	_expect((SegmentQuery.query(_store, interior_a, interior_b, {})["passages"] as Array).size() == 2, "interior segment crossings qualify")
	_expect(SegmentQuery.stream_groups(_store, {}).size() == 2, "rewind timelines never merge")
	var ids: Array = []
	for rec in _store.recordings():
		ids.append(rec["recording_id"])
	_expect((SegmentQuery.query_shard(_store.root_path(), ids, plane_a, plane_b, {})["passages"] as Array).size() == 2, "worker query finds the same fragments")
	var pools := History.load_from_store(_store, "loop_test", 1, 1000.0, "luce_spider")
	_expect((pools["first"] as Array).is_empty() and (pools["nonfirst"] as Array).is_empty(), "partial laps excluded from both whole-lap rank pools")
	var count := _store.recordings().size()
	var ordinary := RecordingSession.new(_store, _ctx())
	ordinary.begin()
	for i in 10:
		ordinary.on_physics_sample(_frame(i, i * 0.1))
	ordinary.finish()
	_expect(_store.recordings().size() == count, "ordinary interrupted practice retains its discard behavior")
	session.begin_practice_section(_anchor(1000, 0), 3)
	session.on_physics_sample(_frame(1000, 0))
	session.request_stop_at_lap_end()
	_expect(not session.end_practice_section(_anchor(1000, 0), 3), "stop-at-end applies to the next loop boundary")
	session.reserve_next_lap()
	_expect(session.end_practice_section(_anchor(1001, 0), 3), "recording reservation starts at a loop boundary")
	session.cancel_reservation()
	_expect(not session.end_practice_section(_anchor(1001, 0), 3), "disabled recording remains off at loop boundaries")
	# A -> B may span the finish line. Marker endpoints are not extra lap seams.
	session.begin_practice_section(_anchor(2000, 100), 4)
	for i in 301:
		if i == 150:
			session.on_lap_boundary(_anchor(2150, 115), {"completed_laps": 5, "incomplete": true})
		session.on_physics_sample(_frame(2000 + i, 100 + i * 0.1))
	session.end_practice_section(_anchor(2300, 130), 5)
	var cross_a := SegmentQuery.make_plane(Vector3(100, 0, 0), Vector3.RIGHT, 5.0)
	var cross_b := SegmentQuery.make_plane(Vector3(130, 0, 0), Vector3.RIGHT, 5.0)
	var cross: Array = SegmentQuery.query(_store, cross_a, cross_b, {})["passages"]
	_expect(cross.size() == 1, "marker-to-marker segment survives one actual lap seam")
	if cross.size() == 1:
		_expect((cross[0]["lap_ids"] as Array).size() == 2 and int(cross[0]["duration_us"]) == 5000000, "cross-lap fragment keeps both laps and exact duration")
	# Clearing markers lets the following full lap use the normal recording path.
	var resumed := RecordingSession.new(_store, _ctx())
	resumed.begin_practice_section(_anchor(3000, 0), 6)
	for i in 121:
		resumed.on_physics_sample(_frame(3000 + i, i * 0.1))
	resumed.on_lap_boundary(_anchor(3121, 12.1), {"completed_laps": 7, "incomplete": true})
	resumed.on_physics_sample(_frame(3121, 12.1))
	for i in range(3122, 3242):
		resumed.on_physics_sample(_frame(i, 12.1 + (i - 3121) * 0.1))
	resumed.on_lap_boundary(_anchor(3242, 24.2), {"completed_laps": 8, "last_lap_s": 2.016667})
	var recovered := _store.laps_of_recording(resumed.playable_recording_id())
	_expect(recovered.size() == 1 and recovered[0]["status"] == "complete", "recording recovers complete-lap eligibility after the next full lap")
	resumed.finish()

func _key(race: RoadRace, code: int, ctrl := false) -> bool:
	var event := InputEventKey.new()
	event.pressed = true
	event.physical_keycode = code
	event.ctrl_pressed = ctrl
	return race.key(event)

func _race_checks() -> void:
	var layer := CanvasLayer.new()
	root.add_child(layer)
	var profile := TestProfile.new()
	profile.show_lap_rank = false
	var race := RoadRace.new()
	var settings := TestSettings.new()
	race.process_mode = Node.PROCESS_MODE_DISABLED
	root.add_child(race)
	race.setup({1: {"slot": 0, "name": "loop test", "car": "luce_spider"}},
		null, profile, layer, TrackCatalog.TRACKS[0], false, true, "", _store, false, settings)
	await process_frame
	race._lap_recorders.clear()
	race.stage = RoadRace.Stage.RUNNING
	race._ab_countdown_s = 3.0
	race.elapsed = 10.0
	var car: RacerSim.Car = race.cars[1]
	race.sim._place(car, 100.0, 0.5)
	car.started_lap = true
	car.laps = 2
	car.lap_started_at = 6.0
	car.velocity = race.track.forward_at(100) * 20.0
	car.nitro = 1.7
	car.health = 55.0
	car.reset_until = 10.5
	car.refill_retry_until = 10.4
	race.view = RoadRace.View.BUMPER
	_expect(not _key(race, KEY_BRACKETRIGHT) and race._ab_snapshot.is_empty(), "old B shortcut removed")
	_expect(not _key(race, KEY_BRACKETLEFT) and not _key(race, KEY_BRACKETLEFT, true), "old A and clear shortcuts removed")
	_expect(race._ab_hud_text().is_empty(), "ordinary driving has no bracket-key hint")
	var recording := race._ab_end_section()
	race._ab_capture_start()
	if recording:
		race._ab_begin_section()
	var position := car.position
	var velocity := car.velocity
	var respawns := race.pickups.respawns.duplicate()
	race.elapsed = 14.0
	race.sim._place(car, 100.25, 0.5)
	car.velocity = velocity
	car.nitro = 0.0
	car.health = 1.0
	race.view = RoadRace.View.FOLLOW
	race._ab_b_station = car.track_s
	race._ab_return_to_a()
	_expect(car.position == position and car.velocity == velocity, "manual B immediately restores saved pose and velocity")
	_expect(car.nitro == 1.7 and car.health == 55.0 and car.laps == 2, "manual B restores energy, health and lap number")
	_expect(race.view == RoadRace.View.BUMPER, "camera view restored")
	_expect(is_equal_approx(race.elapsed - car.lap_started_at, 4.0), "A lap time restored without rewinding global ticks")
	_expect(is_equal_approx(car.reset_until - race.elapsed, 0.5) and is_equal_approx(car.refill_retry_until - race.elapsed, 0.4), "relative cooldowns restored")
	if not respawns.is_empty():
		_expect(is_equal_approx(race.pickups.respawns[0], respawns[0] + 4.0), "pickup refresh schedule restored relative to A")
	_expect(race._ab_ready_in == 3.0, "each rewind starts three-second preparation")
	race.paused_menu = true
	race._physics_process(RacerSim.STEP)
	_expect(race._ab_ready_in == 3.0, "pause menu freezes preparation")
	race.paused_menu = false
	var elapsed := race.elapsed
	var tick := race.tick
	for i in 179:
		race._physics_process(RacerSim.STEP)
	_expect(car.position == position and race.elapsed == elapsed and race.tick == tick, "preparation freezes car, lap clock and recording ticks")
	_expect(race._ab_ready_in > 0.0 and race._ab_hud_text().contains("1"), "countdown displays the final second")
	_expect(not race._reset_action() and not race._camera_action(), "preparation blocks vehicle mutations")
	race._physics_process(RacerSim.STEP)
	_expect(race._ab_ready_in == 0.0 and race.elapsed == elapsed, "exactly 180 physics steps finish preparation")
	race._physics_process(RacerSim.STEP)
	_expect(race._ab_ready_in == 3.0 and car.position == position, "forward B crossing automatically rewinds without another key")
	var b := race._ab_b_station
	car.track_s = b - 1.0
	car.velocity = -race.track.forward_at(b) * 20
	_expect(not race._ab_crossed_b(b + 1.0, car), "reverse B crossing ignored")
	car.track_s = b + 1.0
	_expect(not race._ab_crossed_b(b - 1.0, car), "wrong-way velocity ignored")
	car.velocity = race.track.forward_at(b) * 20
	_expect(race._ab_crossed_b(b - 1.0, car), "forward crossing accepted")
	_expect(not race._ab_crossed_b(b - 50.0, car), "teleport across B ignored")
	race._ab_b_station = 0.2
	car.track_s = 0.4
	car.velocity = race.track.forward_at(0.2) * 20
	_expect(race._ab_crossed_b(race.track.length - 0.2, car), "B crossing wraps around the track start correctly")
	race._ab_ready_in = 0.0
	race._ab_b_station = b
	race.sim._place(car, 102.0, 0.0)
	recording = race._ab_end_section()
	race._ab_capture_start()
	if recording:
		race._ab_begin_section()
	_expect(is_equal_approx(float(race._ab_snapshot["car"]["values"]["track_s"]), 102.0) and race._ab_b_station == b, "pressing A again updates A while retaining B")
	var updated_a := car.position
	race.sim._place(car, 106.0, 0.0)
	race._ab_b_station = car.track_s
	race._ab_return_to_a()
	_expect(is_equal_approx(race._ab_b_station, 106.0) and car.position == updated_a, "pressing B again updates B and returns to the new A")
	race.hud.set_practice_loop_status(race._ab_hud_text())
	_expect(race.hud._practice_loop_status.visible and race.hud._practice_loop_status.text.contains("准备"), "HUD displays the small preparation countdown")
	race._ab_clear()
	_expect(race._ab_ready_in == 0.0, "ending practice also cancels countdown")
	_expect(race._ab_snapshot.is_empty() and race._ab_b_station < 0 and car.lap_incomplete, "clear removes markers but preserves partial-lap exclusion")
	race._ab_ready_in = 0.0
	var best := car.best_lap
	car.track_s = 0.1
	car.velocity = race.track.forward_at(0) * 20
	car.next_gate = race.track.checkpoints.size()
	race.sim._update_progress(car, race.track.length - 0.1, race.elapsed, 0.0)
	_expect(car.last_lap == 0 and car.best_lap == best and not car.lap_incomplete, "partial lap crossing cannot update best and next lap is clean")
	car.track_s = 0.1
	car.next_gate = race.track.checkpoints.size()
	race.sim._update_progress(car, race.track.length - 0.1, race.elapsed + 80.0, 0.0)
	_expect(car.last_lap > 79 and car.best_lap > 0, "a subsequent complete lap is eligible again")
	_expect(profile.writes == 0, "partial loops never write personal records")
	race._rec_session.request_immediate_stop()
	race._record_enabled = false
	race._rec_begun = true
	var recorded := _store.recordings().size()
	race.paused_menu = true
	race._ab_start_selection(100.0, 150.0, 0.0)
	race.elapsed += 1.0
	race._ab_return_to_a()
	_expect(_store.recordings().size() == recorded and not race._rec_session.is_recording(), "A/B does not enable recording against the setting")
	race._ab_ready_in = 0.0
	race._ab_clear()
	race.paused_menu = true
	var before_select := car.practice_snapshot()
	race._hud_action("ab_edit")
	var editor := race.hud.overlay as RoadRace.PracticeSegment
	_expect(editor != null and race.paused_menu, "pause menu opens the A/B editor")
	editor._set_gate("a", 120.0)
	editor._set_gate("b", 220.0)
	_expect(car.practice_snapshot() == before_select, "dragging A/B never changes the live racing car")
	_expect(is_equal_approx(editor._preview_station, 220.0), "B drag updates road preview immediately")
	var camera_position := editor._preview._camera.position
	await process_frame
	_expect(editor._preview._camera.position == camera_position, "preview stays at selected pose when idle")
	editor._set_gate("b", 122.0)
	_expect(editor._start.disabled, "too-short practice segment is disabled")
	editor._set_gate("b", 220.0)
	editor._countdown.get_line_edit().text = "5"
	editor._start.pressed.emit()
	_expect(not race.paused_menu and race._ab_ready_in == 5.0, "start button applies five-second countdown")
	_expect(settings.practice_countdown_s == 5.0 and settings.writes > 0, "countdown is saved in the shared preferences")
	_expect(is_equal_approx(car.track_s, 120.0) and car.velocity == Vector3.ZERO, "selected A starts stationary at the correct position")
	_expect(race.hud.overlay != null and race.hud.overlay.has_meta("practice_countdown"), "countdown shows visible cancel button")
	race._hud_action("ab_cancel_start")
	_expect(race.paused_menu and race._ab_snapshot.is_empty() and race._ab_ready_in == 0.0 \
		and race.hud.overlay is RoadRace.PracticeSegment, "countdown cancel returns to selection with no active loop")
	editor = race.hud.overlay as RoadRace.PracticeSegment
	_expect(editor._a == 120.0 and editor._b == 220.0 and editor._countdown.value == 5.0, "cancel preserves selection and countdown setting")
	editor.back_requested.emit()
	_expect(race.paused_menu and not race.hud.overlay is RoadRace.PracticeSegment, "back returns to paused race menu")
	race._ab_start_selection(120.0, 220.0, 0.0)
	_expect(race._ab_ready_in == 0.0 and race.hud.overlay == null, "zero-second start enters practice immediately")
	var reset_token := race.reset_token
	var start_health := car.health
	race.sim._place(car, 170.0, 1.0)
	car.health = 1.0
	_expect(_key(race, KEY_R), "R is handled during segment practice")
	_expect(is_equal_approx(car.track_s, 120.0) and car.velocity == Vector3.ZERO \
		and car.health == start_health and race._ab_ready_in == 0.0, "R restores A state and respects zero-second countdown")
	_expect(race.reset_token == reset_token and race._ab_b_station == 220.0 \
		and not race._ab_snapshot.is_empty(), "R keeps the A/B loop without requesting checkpoint reset")
	profile.keys.assign(RaceKeyBindings.Action.RESET, 0, KEY_P)
	race.sim._place(car, 180.0, 0.0)
	_expect(not _key(race, KEY_R) and is_equal_approx(car.track_s, 180.0), "practice reset respects remapped keys")
	_expect(_key(race, KEY_P) and is_equal_approx(car.track_s, 120.0), "remapped reset key also returns to A")
	profile.keys.restore_defaults()
	race._ab_countdown_s = 2.0
	race.sim._place(car, 180.0, 0.0)
	_expect(_key(race, KEY_R) and race._ab_ready_in == 2.0, "R uses the configured countdown")
	race._physics_process(RacerSim.STEP)
	var remaining := race._ab_ready_in
	_key(race, KEY_R)
	_expect(race._ab_ready_in == remaining, "R does not restart an existing preparation countdown")
	race.toggle_pause()
	_expect(race.paused_menu, "ESC pauses during practice preparation")
	_expect(not _key(race, KEY_R) and not race._reset_action(), "pause menu blocks practice reset")
	race._hud_action("ab_end")
	_expect(race._ab_snapshot.is_empty() and race._ab_ready_in == 0.0 and race.paused_menu, "end practice from menu cancels all future rewinds")
	race._hud_action("continue")
	_expect(_key(race, KEY_R) and race.reset_token == reset_token + 1, "ending practice restores checkpoint reset behavior")
	race.paused_menu = true
	race._ab_start_selection(race.track.length - 50.0, 40.0, 0.0)
	_expect(not race._ab_snapshot.is_empty() and is_equal_approx(car.track_s, race.track.length - 50.0), "editor supports a segment across the lap line")
	race._ab_clear()
	race.is_practice = false
	_expect(not _key(race, KEY_BRACKETLEFT) and race._ab_snapshot.is_empty(), "online A/B shortcuts disabled")
	race.is_practice = true
	race.track.free_flight = true
	_expect(not _key(race, KEY_BRACKETLEFT), "free flight A/B shortcuts disabled")
	race.track.free_flight = false
	race.challenge = Challenge.new(race.track, race.track_spec, car)
	_expect(not race._ab_available(), "challenge A/B disabled")
	race.challenge = null
	race.stage = RoadRace.Stage.RESULTS
	_expect(not _key(race, KEY_BRACKETLEFT), "results cannot set markers")
	root.remove_child(race)
	race.queue_free()
	layer.queue_free()
	await process_frame
