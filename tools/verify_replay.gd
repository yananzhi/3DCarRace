extends SceneTree
## Run with Godot --headless --path . --script res://tools/verify_replay.gd
## Covers spec acceptance: chunk codec, store commit/recovery, recording
## sessions (practice/race/stop modes), segment query, packages and merge keys.

var _failures := 0
var _root := "user://verify_replay_scratch"

func _expect(ok: bool, reason: String) -> void:
	if not ok:
		_failures += 1
		push_error("REPLAY CHECK FAILED: " + reason)

func _initialize() -> void:
	ReplayStore.root_override = _root
	_wipe()
	_codec_checks()
	_input_frame_checks()
	_store_checks()
	_session_checks()
	_session_extra_checks()
	_delete_and_annotation_checks()
	_playback_checks()
	_segment_checks()
	_segment_extra_checks()
	_package_checks()
	_package_extra_checks()
	call_deferred("_race_integration")

func _finish() -> void:
	print("REPLAY checks: %d failure(s)" % _failures)
	quit(1 if _failures else 0)

func _wipe() -> void:
	var dir := DirAccess.open(_root)
	if dir:
		dir.list_dir_begin()
		var name := dir.get_next()
		while name != "":
			if not dir.current_is_dir():
				DirAccess.remove_absolute(ProjectSettings.globalize_path(_root + "/" + name))
			name = dir.get_next()
		dir.list_dir_end()
	var rec := _root + "/recordings"
	var rdir := DirAccess.open(rec)
	if rdir:
		rdir.list_dir_begin()
		var rname := rdir.get_next()
		while rname != "":
			if not rdir.current_is_dir():
				DirAccess.remove_absolute(ProjectSettings.globalize_path(rec + "/" + rname))
			rname = rdir.get_next()
		rdir.list_dir_end()

func _new_store() -> ReplayStore:
	var store := ReplayStore.new()
	store.set_root_for_test(_root)
	return store

func _frame(tick: int, pos: Vector3, vel := Vector3.ZERO, prog_m := -1.0) -> Dictionary:
	return {"tick": tick, "pos": pos, "quat": Quaternion.IDENTITY, "vel": vel,
		"prog_cm": ReplayChunkCodec.PROGRESS_UNKNOWN if prog_m < 0.0 else int(round(prog_m * 100.0)),
		"steer": 0.0, "thr": 1.0, "brk": 0.0, "status": 0, "rpm": 3000, "appear": 1}

# ---- chunk codec ------------------------------------------------------------

func _codec_checks() -> void:
	var frames: Array = []
	var pos := Vector3.ZERO
	for i in 120:
		pos += Vector3(0.81, 0.0, 0.02)
		frames.append(_frame(i, pos, Vector3(48.6, 0, 1.2), float(i) * 0.81))
	var block := ReplayChunkCodec.encode(frames)
	_expect(block.size() >= 30, "block too small")
	_expect(int(block.decode_u16(16)) == 120, "frame_count header")
	var decoded := ReplayChunkCodec.decode(block)
	_expect(bool(decoded["ok"]), "block decodes")
	var got: Array = decoded["frames"]
	_expect(got.size() == 120, "decoded frame count")
	if got.size() == 120:
		_expect(absf((got[119]["pos"] as Vector3).x - pos.x) < 0.02, "delta positions survive")
		_expect(int(got[0]["tick"]) == 0, "first tick")
		_expect(absf(float(got[50]["thr"]) - 1.0) < 0.01, "throttle survives")
	# Progress-only fast decode (lap-rank splits) matches the full frame decode.
	var prog := ReplayChunkCodec.decode_progress(block)
	_expect(bool(prog["ok"]) and (prog["progress"] as PackedInt32Array).size() == 120,
		"progress decode ok")
	if bool(prog["ok"]) and got.size() == 120:
		var prog_ok := true
		var prog_values: PackedInt32Array = prog["progress"]
		for i in 120:
			if prog_values[i] != int((got[i] as Dictionary)["prog_cm"]):
				prog_ok = false
		_expect(prog_ok and int(prog["first_tick"]) == 0, "progress decode matches frame progress")
	# Corrupting a payload byte must fail CRC, not produce wrong frames.
	var corrupt := block.duplicate()
	corrupt[corrupt.size() - 1] ^= 0xFF
	_expect(not bool(ReplayChunkCodec.decode(corrupt)["ok"]), "corrupt block rejected")
	# Truncated block rejected.
	_expect(not bool(ReplayChunkCodec.decode(block.slice(0, 20))["ok"]), "truncated block rejected")
	# Wild frames (teleport) still round-trip through some codec.
	var wild: Array = []
	for i in 10:
		wild.append(_frame(1000 + i, Vector3(float(i * i * 37 % 500), float(i), 0.0)))
	var wblock := ReplayChunkCodec.encode(wild)
	var wdec := ReplayChunkCodec.decode(wblock)
	_expect(bool(wdec["ok"]) and (wdec["frames"] as Array).size() == 10, "wild frames round-trip")
	var wprog := ReplayChunkCodec.decode_progress(wblock)
	_expect(bool(wprog["ok"]) and (wprog["progress"] as PackedInt32Array).size() == 10
		and (wprog["progress"] as PackedInt32Array)[9] == int((wdec["frames"][9] as Dictionary)["prog_cm"]),
		"wild frames progress decode matches")
	# Identical frames make the delta stream highly compressible; codec 2 must
	# be the smallest and its payload must be a bare Zstd stream (no length prefix).
	var same: Array = []
	for i in 120:
		same.append(_frame(i, Vector3(1, 2, 3), Vector3(4, 5, 6), 1.0))
	var cblock := ReplayChunkCodec.encode(same)
	_expect(int(cblock.decode_u8(5)) == 2, "identical frames choose codec 2, got %d" % int(cblock.decode_u8(5)))
	if int(cblock.decode_u8(5)) == 2:
		var payload_len := int(cblock.decode_u32(22))
		_expect(payload_len >= 4 and cblock[30] == 0x28 and cblock[31] == 0xB5
			and cblock[32] == 0x2F and cblock[33] == 0xFD,
			"codec 2 payload starts with the Zstd frame magic")
		var cdec := ReplayChunkCodec.decode(cblock)
		_expect(bool(cdec["ok"]) and (cdec["frames"] as Array).size() == 120,
			"codec 2 round-trips without a length prefix")
		var cqdec := ReplayChunkCodec.decode_query(cblock)
		_expect(bool(cqdec.get("ok", false)) and (cqdec["frames"] as Array).size() == 120,
			"codec 2 query decode round-trips")
	# Numeric control columns are ZigZag deltas; status/appearance are XOR bits.
	var varied: Array = []
	for i in 120:
		var f := _frame(i, Vector3(float(i) * 0.5, 1.0, -float(i) * 0.25),
			Vector3(10.0 + float(i % 7), 0.0, -2.0), float(i) * 0.5)
		f["steer"] = 1.0 if i % 3 == 0 else (-1.0 if i % 3 == 1 else 0.0)
		f["thr"] = 1.0 if i % 2 == 0 else 0.0
		f["brk"] = 0.0 if i % 2 == 0 else 1.0
		f["rpm"] = 800 + (i * 397) % 60000
		f["status"] = (i * 37) & 0xFFFF
		f["appear"] = (i * 17) & 0xFFFF
		varied.append(f)
	var vblock := ReplayChunkCodec.encode(varied)
	var vdec := ReplayChunkCodec.decode(vblock)
	_expect(bool(vdec["ok"]) and (vdec["frames"] as Array).size() == 120,
		"varied numeric/flags block round-trips")
	if bool(vdec["ok"]) and (vdec["frames"] as Array).size() == 120:
		var vf: Array = vdec["frames"]
		for idx in [0, 1, 50, 119]:
			var src: Dictionary = varied[idx]
			var vframe: Dictionary = vf[idx]
			_expect(absf((vframe["pos"] as Vector3).distance_to(src["pos"])) < 0.02,
				"varied position survives at %d" % idx)
			_expect(absf(float(vframe["thr"]) - float(src["thr"])) < 0.01
				and absf(float(vframe["brk"]) - float(src["brk"])) < 0.01,
				"throttle/brake deltas survive at %d" % idx)
			_expect(int(vframe["rpm"]) == int(src["rpm"]),
				"rpm numeric delta survives at %d" % idx)
			_expect(int(vframe["status"]) == int(src["status"])
				and int(vframe["appear"]) == int(src["appear"]),
				"status/appearance XOR survives at %d" % idx)
	# Query-only decode returns the same tick/pos/vel as the full decoder.
	var qdec := ReplayChunkCodec.decode_query(vblock)
	_expect(bool(qdec.get("ok", false)) and (qdec["frames"] as Array).size() == 120,
		"query decode round-trips")
	if bool(qdec.get("ok", false)) and (qdec["frames"] as Array).size() == 120:
		for idx in [0, 1, 50, 119]:
			var qf: Dictionary = (qdec["frames"] as Array)[idx]
			var fullf: Dictionary = (vdec["frames"] as Array)[idx]
			_expect(int(qf["tick"]) == int(fullf["tick"])
				and (qf["pos"] as Vector3).distance_to(fullf["pos"]) < 0.001
				and (qf["vel"] as Vector3).distance_to(fullf["vel"]) < 0.001,
				"query decode matches full decode at %d" % idx)

# ---- store ------------------------------------------------------------------

func _input_frame_checks() -> void:
	var course := TrackCatalog.TRACKS[0].course.instantiate() as RaceTrack
	var car := RacerSim.Car.new()
	car.spec = CarCatalog.get_car("luce_spider")
	car.velocity = Vector3(0, 0, -20)
	car.boost = true
	car.drifting = true
	car.reset_until = 2.2
	var command := [0.5, true, false, true, true, true, 1, true]
	var frame := RecordingSession.make_frame(car, command, course, 1.0)
	_expect(absf(float(frame["steer"]) - 0.5) < 0.01, "input frame steering angle")
	_expect(float(frame["thr"]) > 0.99, "input frame throttle")
	_expect(float(frame["brk"]) > 0.99, "input frame service brake")
	_expect(int(frame["status"]) & RecordingSession.STATUS_HANDBRAKE != 0, "input handbrake bit")
	_expect(int(frame["status"]) & RecordingSession.STATUS_NITRO != 0, "input nitro bit")
	_expect(int(frame["status"]) & RecordingSession.STATUS_SERVICE_BRAKE != 0,
		"input service brake bit")
	_expect(int(frame["status"]) & RecordingSession.STATUS_RESET != 0, "input reset bit")
	var next_frame := RecordingSession.make_frame(car, command, course, 1.0 + RacerSim.STEP)
	_expect(int(next_frame["status"]) & RecordingSession.STATUS_RESET == 0,
		"one reset does not light up subsequent frames carrying the same command token")
	_expect(int(frame["status"]) & RecordingSession.STATUS_LAMPS != 0, "input lamps bit")
	_expect(int(frame["status"]) & RecordingSession.STATUS_DRIFT != 0, "input drift state bit")
	_expect(int(frame["appear"]) & 1 != 0, "input lamps appearance bit")
	_expect(int(frame["appear"]) & 4 != 0, "input boost appearance bit")
	var block := ReplayChunkCodec.encode([frame])
	var decoded := ReplayChunkCodec.decode(block)
	var got: Array = decoded["frames"]
	_expect(got.size() == 1, "single input frame encodes")
	if got.size() == 1:
		_expect(int(got[0]["status"]) == int(frame["status"]),
			"input status bits survive the chunk codec")
	course.free()

func _store_checks() -> void:
	var store := _new_store()
	var session := _make_session(store, "practice")
	_feed_practice(session, 3)  # run-up + 3 timed laps (like spec stage-1 check)
	var recs := store.recordings()
	_expect(recs.size() == 3, "practice produced 3 lap recordings, got %d" % recs.size())
	var laps := store.laps()
	_expect(laps.size() == 3, "3 laps stored, got %d" % laps.size())
	if laps.size() == 3:
		_expect(bool(laps[0].get("is_start_lap", false)), "first timed lap marked start lap")
		_expect(int(laps[0].get("official_us", 0)) == 10000000, "lap1 official 10s")
		_expect(int(laps[1].get("official_us", 0)) == 10000000, "lap2 official 10s")
	# Recovery: a still-open recording becomes interrupted on next load.
	var orphan := RecordingSession.new(store, _ctx("race", "raceX"))
	orphan.begin()
	orphan.on_physics_sample(_frame(0, Vector3(1, 0, 0)))
	orphan.on_physics_sample(_frame(1, Vector3(2, 0, 0)))
	var store2 := _new_store()
	var recovered := store2.recording(orphan.current_recording_id())
	_expect(str(recovered.get("status", "")) == "interrupted", "open recording recovered as interrupted")
	# Committed practice laps survive the reload untouched.
	_expect(store2.laps().size() == 3, "committed laps survive reload")

func _ctx(mode: String, race_id := "", track_id := "twilight_ridge",
		practice_id := "practice_test_1") -> Dictionary:
	return {"mode": mode, "track_id": track_id, "layout_revision": 1,
		"car_id": "luce_spider", "driver_name": "我", "slot": 0, "race_id": race_id,
		"practice_id": practice_id, "time_base": "race_elapsed_60hz_v1",
		"rules": {"laps": 3, "damage": true}, "lap_count_planned": 3}

func _make_session(store: ReplayStore, mode: String, race_id := "") -> RecordingSession:
	var session := RecordingSession.new(store, _ctx(mode, race_id), 10.0)
	return session

## Feeds run-up of 2s, then N laps of 10s (600 frames each) at 60Hz.
func _feed_practice(session: RecordingSession, lap_count: int) -> void:
	session.begin()
	var tick := 0
	var x := 0.0
	for i in 120:  # run-up
		session.on_physics_sample(_frame(tick, Vector3(x, 0, 0), Vector3(20, 0, 0), x * 0.001))
		tick += 1
		x += 0.33
	for lap in lap_count:
		var start_us := ReplayChunkCodec.tick_to_us(tick - 1) + 8333
		session.on_lap_boundary({"t_us": start_us, "tick": float(tick - 1),
			"pos": Vector3(x, 0, 0), "speed_kph": 70.0},
			{"completed_laps": lap, "last_lap_s": 0.0, "penalty_s": 0.0, "finished_at_s": 0.0})
		for i in 600:
			session.on_physics_sample(_frame(tick, Vector3(x, 0, 0), Vector3(27, 0, 0), x * 0.01))
			tick += 1
			x += 0.45
		var end_us := ReplayChunkCodec.tick_to_us(tick - 1) + 8333
		session.on_lap_boundary({"t_us": end_us, "tick": float(tick - 1),
			"pos": Vector3(x, 0, 0), "speed_kph": 97.0},
			{"completed_laps": lap + 1, "last_lap_s": 10.0, "penalty_s": 0.0, "finished_at_s": 0.0})
	session.finish()

## Feeds a fixed-lap race: one continuous timeline, 3 timed laps by default.
func _feed_race(session: RecordingSession, lap_count: int, finish_at_end := true) -> String:
	session.begin()
	var tick := 0
	for i in 60:
		session.on_physics_sample(_frame(tick, Vector3(float(tick), 0, 0)))
		tick += 1
	session.on_lap_boundary({"t_us": ReplayChunkCodec.tick_to_us(tick), "tick": float(tick),
		"pos": Vector3(float(tick), 0, 0), "speed_kph": 60.0},
		{"completed_laps": 0, "last_lap_s": 0.0, "penalty_s": 0.0, "finished_at_s": 0.0})
	for lap in lap_count:
		for i in 600:
			session.on_physics_sample(_frame(tick, Vector3(float(tick), 0, 0)))
			tick += 1
		var fin := 31.0 if lap == lap_count - 1 and finish_at_end else 0.0
		session.on_lap_boundary({"t_us": ReplayChunkCodec.tick_to_us(tick), "tick": float(tick),
			"pos": Vector3(float(tick), 0, 0), "speed_kph": 60.0},
			{"completed_laps": lap + 1, "last_lap_s": 10.0, "penalty_s": 0.0,
				"finished_at_s": fin})
	if finish_at_end:
		session.finish({"finished_at_s": 31.0})
	return session.current_recording_id()

# ---- session modes ----------------------------------------------------------

func _session_checks() -> void:
	var store := _new_store()
	# A practice draft stays out of the recording database even after several
	# blocks are sealed. Stopping it drops the run-up and the unfinished lap.
	var s1 := _make_session(store, "practice")
	s1.begin()
	s1.on_lap_boundary({"t_us": 0, "tick": 0.0}, {"completed_laps": 0})
	var draft_id := s1.current_recording_id()
	for i in 720:
		s1.on_physics_sample(_frame(i, Vector3(float(i) * 0.4, 0, 0)))
	_expect(_new_store().recording(draft_id).is_empty(), "ongoing practice lap never reaches SQLite")
	s1.request_immediate_stop()
	_expect(not s1.is_recording() and s1.pending_bytes() == 0
		and store.recording(draft_id).is_empty() and store.laps_of_recording(draft_id).is_empty(),
		"immediate stop discards the unfinished lap")
	# Stop-at-lap-end keeps the full lap.
	var s2 := _make_session(store, "practice")
	s2.begin()
	for i in 60:
		s2.on_physics_sample(_frame(i, Vector3(float(i), 0, 0)))
	s2.on_lap_boundary({"t_us": ReplayChunkCodec.tick_to_us(60), "tick": 60.0,
		"pos": Vector3(60, 0, 0), "speed_kph": 60.0},
		{"completed_laps": 0, "last_lap_s": 0.0, "penalty_s": 0.0, "finished_at_s": 0.0})
	s2.request_stop_at_lap_end()
	for i in range(61, 661):
		s2.on_physics_sample(_frame(i, Vector3(float(i), 0, 0)))
	s2.on_lap_boundary({"t_us": ReplayChunkCodec.tick_to_us(660), "tick": 660.0,
		"pos": Vector3(660, 0, 0), "speed_kph": 60.0},
		{"completed_laps": 1, "last_lap_s": 10.0, "penalty_s": 0.0, "finished_at_s": 0.0})
	_expect(not s2.is_recording(), "stop-at-lap-end stops after the lap")
	# Race recording: one recording, whole timeline, laps inside, finished_at kept.
	var s3 := _make_session(store, "race", "race_test_1")
	s3.begin()
	var tick := 0
	for i in 60:
		s3.on_physics_sample(_frame(tick, Vector3(float(tick), 0, 0)))
		tick += 1
	s3.on_lap_boundary({"t_us": ReplayChunkCodec.tick_to_us(tick), "tick": float(tick),
		"pos": Vector3(60, 0, 0), "speed_kph": 60.0},
		{"completed_laps": 0, "last_lap_s": 0.0, "penalty_s": 0.0, "finished_at_s": 0.0})
	for lap in 3:
		for i in 600:
			s3.on_physics_sample(_frame(tick, Vector3(float(tick), 0, 0)))
			tick += 1
		var fin := 31.0 if lap == 2 else 0.0
		s3.on_lap_boundary({"t_us": ReplayChunkCodec.tick_to_us(tick), "tick": float(tick),
			"pos": Vector3(float(tick), 0, 0), "speed_kph": 60.0},
			{"completed_laps": lap + 1, "last_lap_s": 10.0, "penalty_s": 0.0, "finished_at_s": fin})
	s3.finish({"finished_at_s": 31.0})
	_expect(not s3.is_recording(), "race recording finishes")
	var race_recs: Array = []
	for rec in store.recordings():
		if str(rec.get("race_id", "")) == "race_test_1":
			race_recs.append(rec)
	_expect(race_recs.size() == 1, "race is one recording")
	if race_recs.size() == 1:
		var rlaps := store.laps_of_recording(str(race_recs[0]["recording_id"]))
		_expect(rlaps.size() == 3, "race holds 3 laps, got %d" % rlaps.size())
		if rlaps.size() == 3:
			_expect(int(rlaps[2].get("finished_at_us", 0)) == 31000000, "finished_at preserved")
	# OFF default: a fresh session records nothing until begin().
	var s4 := _make_session(store, "practice")
	s4.on_physics_sample(_frame(0, Vector3.ZERO))
	_expect(s4.current_recording_id().is_empty(), "recording default off")

func _session_extra_checks() -> void:
	_wipe()
	var store := _new_store()
	# Reservation: the next formal crossing starts the recording; the first
	# timed lap is marked as the start lap even though the recording has no run-up.
	var reserved := _make_session(store, "practice")
	reserved.reserve_next_lap()
	_expect(reserved.is_waiting(), "reservation waits for the next crossing")
	reserved.on_lap_boundary({"t_us": ReplayChunkCodec.tick_to_us(60), "tick": 60.0,
		"pos": Vector3(0, 0, 0), "speed_kph": 60.0},
		{"completed_laps": 0, "last_lap_s": 0.0, "penalty_s": 0.0, "finished_at_s": 0.0})
	_expect(reserved.is_recording(), "reservation starts at the crossing")
	var tick := 61
	for i in 600:
		reserved.on_physics_sample(_frame(tick, Vector3(float(tick) * 0.1, 0, 0),
			Vector3(10, 0, 0), float(tick) * 0.1))
		tick += 1
	reserved.on_lap_boundary({"t_us": ReplayChunkCodec.tick_to_us(tick), "tick": float(tick),
		"pos": Vector3(float(tick) * 0.1, 0, 0), "speed_kph": 60.0},
		{"completed_laps": 1, "last_lap_s": 10.0, "penalty_s": 0.0, "finished_at_s": 0.0})
	reserved.finish()
	var reserved_laps := store.laps()
	_expect(reserved_laps.size() == 1, "reserved recording has one lap")
	if reserved_laps.size() == 1:
		_expect(bool(reserved_laps[0].get("is_start_lap", false)),
			"reserved first timed lap is the start lap")
		_expect(int(reserved_laps[0].get("official_us", 0)) == 10000000,
			"reserved lap official time")
	# Cancelling a reservation leaves no recording.
	var cancelled := _make_session(store, "practice")
	cancelled.reserve_next_lap()
	cancelled.cancel_reservation()
	_expect(not cancelled.is_waiting(), "cancelled reservation clears waiting state")
	var before_cancel_laps := store.laps().size()
	cancelled.on_lap_boundary({"t_us": ReplayChunkCodec.tick_to_us(100), "tick": 100.0,
		"pos": Vector3.ZERO, "speed_kph": 0.0},
		{"completed_laps": 0, "last_lap_s": 0.0, "penalty_s": 0.0, "finished_at_s": 0.0})
	_expect(store.laps().size() == before_cancel_laps, "cancelled reservation records nothing")

	# Race stop mid-lap: whole timeline stays, completed lap stays, current lap
	# is incomplete with a real end anchor, and later samples are ignored.
	_wipe()
	store = _new_store()
	var race := _make_session(store, "race", "race_stop")
	race.begin()
	var rtick := 0
	for i in 60:
		race.on_physics_sample(_frame(rtick, Vector3(float(rtick), 0, 0)))
		rtick += 1
	race.on_lap_boundary({"t_us": ReplayChunkCodec.tick_to_us(rtick), "tick": float(rtick),
		"pos": Vector3(float(rtick), 0, 0), "speed_kph": 60.0},
		{"completed_laps": 0, "last_lap_s": 0.0, "penalty_s": 0.0, "finished_at_s": 0.0})
	for i in 600:
		race.on_physics_sample(_frame(rtick, Vector3(float(rtick), 0, 0)))
		rtick += 1
	race.on_lap_boundary({"t_us": ReplayChunkCodec.tick_to_us(rtick), "tick": float(rtick),
		"pos": Vector3(float(rtick), 0, 0), "speed_kph": 60.0},
		{"completed_laps": 1, "last_lap_s": 10.0, "penalty_s": 0.0, "finished_at_s": 0.0})
	for i in 100:
		race.on_physics_sample(_frame(rtick, Vector3(float(rtick), 0, 0)))
		rtick += 1
	var rec_id := race.current_recording_id()
	race.request_immediate_stop()
	_expect(not race.is_recording(), "race immediate stop ends the recorder")
	var stopped_rec := store.recording(rec_id)
	_expect(str(stopped_rec.get("status", "")) == "stopped_early",
		"race immediate stop marks the recording")
	var stopped_laps := store.laps_of_recording(rec_id)
	_expect(stopped_laps.size() == 2, "race stop keeps complete and partial laps")
	if stopped_laps.size() == 2:
		_expect(str(stopped_laps[0].get("status", "")) == "complete", "first race lap complete")
		_expect(str(stopped_laps[1].get("status", "")) == "incomplete", "partial race lap incomplete")
		_expect(int(stopped_laps[1].get("lap_end_us", 0)) > int(stopped_laps[1].get("lap_start_us", 0)),
			"partial race lap has playable end time")
		_expect(not (stopped_laps[1].get("end_anchor", {}) as Dictionary).is_empty(),
			"partial race lap has an end anchor")
	var chunks_after_stop := store.chunks_of_recording(rec_id).size()
	race.on_physics_sample(_frame(rtick, Vector3(float(rtick), 0, 0)))
	_expect(store.chunks_of_recording(rec_id).size() == chunks_after_stop,
		"samples after stop are not recorded")

	# Free flight: immediate start/stop leaves one trip with no lap rows.
	_wipe()
	store = _new_store()
	var flight := RecordingSession.new(store, _ctx("free_flight", ""), 10.0)
	flight.begin()
	for i in 90:
		flight.on_physics_sample(_frame(i, Vector3(float(i), 1.0, 0.0)))
	flight.request_immediate_stop()
	var flight_recs := store.recordings()
	_expect(flight_recs.size() == 1, "free flight creates one trip")
	if flight_recs.size() == 1:
		_expect(str(flight_recs[0].get("mode", "")) == "free_flight", "free flight mode stored")
		_expect(str(flight_recs[0].get("status", "")) == "stopped_early", "free flight stop status")
		_expect(store.laps().is_empty(), "free flight has no lap rows")
		_expect(not store.chunk_bytes(str(flight_recs[0]["recording_id"]), 0).is_empty(),
			"free flight tail batch persisted")

	# Failed writes retry with the same chunk keys once storage recovers; the
	# recorder keeps the pending window bounded and stops if it cannot recover.
	_wipe()
	store = _new_store()
	store.set_read_only(true)
	var flaky := RecordingSession.new(store, _ctx("race", "write_retry"), 2.0, 1024 * 1024)
	flaky.begin()
	var ftick := 0
	for i in 300:
		flaky.on_physics_sample(_frame(ftick, Vector3(float(ftick) * 0.1, 0, 0)))
		ftick += 1
	_expect(flaky.is_recording(), "recorder survives transient write failures")
	store.set_read_only(false)
	for i in 240:
		flaky.on_physics_sample(_frame(ftick, Vector3(float(ftick) * 0.1, 0, 0)))
		ftick += 1
	flaky.finish()
	var retried := store.recordings()
	_expect(retried.size() == 1, "recovered write creates exactly one recording")
	if retried.size() == 1:
		var rtrack := PlaybackTrack.new(store, str(retried[0]["recording_id"]))
		_expect(rtrack.end_us() > 0 and not store.chunks_of_recording(
			str(retried[0]["recording_id"])).is_empty(), "retried chunks are readable")
	# A permanently failing store stops at the pending-buffer cap.
	_wipe()
	store = _new_store()
	store.set_read_only(true)
	var capped := RecordingSession.new(store, _ctx("race", "write_cap"), 2.0, 1024)
	capped.begin()
	var notices: Array = []
	capped.saved_notice.connect(func(text: String) -> void: notices.append(text))
	for i in 400:
		capped.on_physics_sample(_frame(i, Vector3(float(i) * 0.1, 0, 0)))
		if not capped.is_recording():
			break
	_expect(not capped.is_recording(), "persistent failures stop recording at the cap")
	_expect(not notices.is_empty() and str(notices.back()).contains("保存到"),
		"buffer stop reports the last saved time")

	# Client rollback revisions: replace a sample in the current chunk, in a
	# sealed-but-uncommitted chunk, and reject a revision once it is committed.
	_wipe()
	store = _new_store()
	var current_rev := RecordingSession.new(store, _ctx("race", "current_revision"), 10.0)
	current_rev.begin()
	for i in 30:
		current_rev.on_physics_sample(_frame(i, Vector3(float(i), 0, 0)))
	_expect(current_rev.replace_sample(_frame(10, Vector3(999, 0, 0))),
		"current-chunk revision accepted")
	for i in range(30, 130):
		current_rev.on_physics_sample(_frame(i, Vector3(float(i), 0, 0)))
	current_rev.finish()
	var rev_recs := store.recordings()
	_expect(rev_recs.size() == 1, "revision fixture recording exists")
	if rev_recs.size() == 1:
		var rev_chunks := store.chunks_of_recording(str(rev_recs[0]["recording_id"]))
		_expect(rev_chunks.size() >= 1, "revision fixture has chunks")
		if rev_chunks.size() >= 1:
			var decoded := ReplayChunkCodec.decode(store.chunk_bytes_by_meta(rev_chunks[0]))
			var found_rev := false
			for f in decoded.get("frames", []):
				if int((f as Dictionary)["tick"]) == 10:
					found_rev = absf(((f as Dictionary)["pos"] as Vector3).x - 999.0) < 0.02
			_expect(found_rev, "current-chunk replacement reaches the encoded block")
	_wipe()
	store = _new_store()
	var pending_rev := RecordingSession.new(store, _ctx("race", "buffered_revision"), 10.0)
	pending_rev.begin()
	for i in 240:
		pending_rev.on_physics_sample(_frame(i, Vector3(float(i), 0, 0)))
	_expect(pending_rev.replace_sample(_frame(50, Vector3(555, 0, 0))),
		"pending-chunk revision accepted")
	for i in range(240, 360):
		pending_rev.on_physics_sample(_frame(i, Vector3(float(i), 0, 0)))
	pending_rev.finish()
	var rid := pending_rev.current_recording_id()
	var rev_chunks2 := store.chunks_of_recording(rid)
	var chunk_starts: Array = rev_chunks2.map(func(meta: Dictionary) -> int: return int(meta["first_tick"]))
	_expect(chunk_starts == [0, 120, 240], "pending revision preserves all three blocks in order")
	var decoded2 := ReplayChunkCodec.decode(store.chunk_bytes(rid, 0))
	var found_pending := false
	for f in decoded2.get("frames", []):
		if int((f as Dictionary)["tick"]) == 50:
			found_pending = absf(((f as Dictionary)["pos"] as Vector3).x - 555.0) < 0.02
	_expect(found_pending, "sealed-chunk replacement reaches its original encoded block")
	_expect(pending_rev.pending_bytes() == 0, "pending revision accounts for recompressed bytes")
	_wipe()
	store = _new_store()
	var committed_rev := RecordingSession.new(store, _ctx("race", "committed_revision"), 2.0)
	committed_rev.begin()
	for i in 130:
		committed_rev.on_physics_sample(_frame(i, Vector3(float(i), 0, 0)))
	_expect(not committed_rev.replace_sample(_frame(50, Vector3(777, 0, 0))),
		"committed-chunk revision rejected")
	committed_rev.finish()

	# A failed tail transaction must keep this lap's pending chunks under its original recording.
	_wipe()
	store = _new_store()
	var interrupted := RecordingSession.new(store, _ctx("practice"), 10.0)
	interrupted.begin()
	var first_rid := interrupted.current_recording_id()
	interrupted.on_physics_sample(_frame(0, Vector3.ZERO))
	interrupted.on_lap_boundary({"t_us": 16667, "tick": 1.0}, {"completed_laps": 0})
	for i in range(1, 151):
		interrupted.on_physics_sample(_frame(i, Vector3(float(i) * 0.25, 0, 0)))
	store.set_read_only(true)
	interrupted.on_lap_boundary({"t_us": ReplayChunkCodec.tick_to_us(151), "tick": 151.0},
		{"completed_laps": 1, "last_lap_s": 2.5})
	_expect(not interrupted.is_awaiting_next_lap(), "failed tail write stops automatic rollover")
	store.set_read_only(false)
	interrupted.on_physics_sample(_frame(151, Vector3(38, 0, 0)))
	interrupted.finish()
	var old := PlaybackTrack.new(store, first_rid)
	_expect(store.recordings().size() == 1 and old.end_us() == ReplayChunkCodec.tick_to_us(150),
		"after write recovery, the tail remains attached to its original lap")

func _delete_and_annotation_checks() -> void:
	_wipe()
	var store := _new_store()
	_feed_practice(_make_session(store, "practice"), 3)
	var practice_laps := store.laps()
	_expect(practice_laps.size() == 3, "three practice laps for annotation checks")
	if practice_laps.size() == 3:
		var lap0_id := str(practice_laps[0]["lap_id"])
		var rec0_id := str(practice_laps[0]["recording_id"])
		_expect(store.update_lap_fields(lap0_id, {"name_local": "发卡弯晚松刹",
			"note_local": "第二次入弯时晚一点松刹"}), "lap annotation update")
		store.set_lap_favorite(lap0_id, true)
		store.set_recording_favorite(rec0_id, true)
		var reloaded := _new_store()
		var reloaded_lap := reloaded.lap(lap0_id)
		_expect(str(reloaded_lap.get("name_local", "")) == "发卡弯晚松刹",
			"lap name persists in SQLite")
		_expect(str(reloaded_lap.get("note_local", "")) == "第二次入弯时晚一点松刹",
			"lap note persists in SQLite")
		_expect(bool(reloaded_lap.get("favorite", false)), "lap favorite persists")
		_expect(bool(reloaded.recording(rec0_id).get("favorite", false)),
			"recording favorite persists")
		# A favorite lap (or its favorite recording) is skipped unless included.
		var plan := reloaded.delete_plan([lap0_id, str(practice_laps[1]["lap_id"]),
			str(practice_laps[2]["lap_id"])], [], false)
		_expect((plan["laps"] as Array).size() == 2, "favorite lap skipped by delete plan")
		_expect((plan["skipped_favorite_laps"] as Array).has(lap0_id),
			"delete plan lists the skipped favorite")
		reloaded.execute_delete(plan)
		_expect(not reloaded.lap(lap0_id).is_empty(), "favorite lap remains after delete")
		_expect(reloaded.lap(str(practice_laps[1]["lap_id"])).is_empty(),
			"non-favorite practice lap removed")
		_expect(reloaded.lap(str(practice_laps[2]["lap_id"])).is_empty(),
			"other non-favorite practice lap removed")
		var include_plan := reloaded.delete_plan([lap0_id], [], true)
		reloaded.execute_delete(include_plan)
		_expect(reloaded.lap(lap0_id).is_empty(), "explicit include deletes favorite lap")
	# Race: deleting one lap keeps official results and the rest of the timeline.
	_wipe()
	store = _new_store()
	var race := _make_session(store, "race", "race_delete")
	var race_rec_id := _feed_race(race, 3)
	var race_rec := store.recording(race_rec_id)
	var race_laps := store.laps_of_recording(race_rec_id)
	_expect(str(race_rec.get("mode", "")) == "race", "race delete fixture is a race")
	_expect(race_laps.size() == 3, "race delete fixture has 3 laps")
	if race_laps.size() == 3:
		var lap2_id := str(race_laps[1]["lap_id"])
		store.set_lap_favorite(lap2_id, true)
		var whole_plan := store.delete_plan([], [race_rec_id], false)
		_expect((whole_plan["recordings"] as Array).is_empty()
			and bool(whole_plan.get("blocked_favorite_inside", false)),
			"favorite lap protects its whole race from default deletion")
		var whole_plan_all := store.delete_plan([], [race_rec_id], true)
		_expect((whole_plan_all["recordings"] as Array).has(race_rec_id),
			"explicit include allows whole-race deletion")
		var lap_plan := store.delete_plan([lap2_id], [], true)
		store.execute_delete(lap_plan)
		var after_laps := store.laps_of_recording(race_rec_id)
		_expect(after_laps.size() == 3, "race keeps all official lap rows after trace delete")
		if after_laps.size() == 3:
			_expect(bool(after_laps[1].get("trace_deleted", false)),
				"deleted race lap is marked trace_deleted")
			_expect(int(after_laps[1].get("official_us", 0)) > 0,
				"deleted race lap keeps its official time")
			_expect(not bool(after_laps[0].get("trace_deleted", false))
				and not bool(after_laps[2].get("trace_deleted", false)),
				"other race laps remain replayable")
		var remaining_metas := store.chunks_of_recording(race_rec_id)
		var deleted_chunk_count := 0
		var other_chunk_count := 0
		for meta in remaining_metas:
			if str(meta.get("lap_id", "")) == lap2_id:
				deleted_chunk_count += 1
			elif str(meta.get("lap_id", "")) in [str(race_laps[0]["lap_id"]), str(race_laps[2]["lap_id"])]:
				other_chunk_count += 1
		_expect(deleted_chunk_count == 0, "deleted lap chunks removed")
		_expect(other_chunk_count > 0, "other lap chunks remain")
		var track := PlaybackTrack.new(store, race_rec_id)
		_expect(track.coverage().size() >= 2, "timeline keeps a gap where the lap was deleted")
		# Explicit whole-race delete removes recording and remaining chunks.
		store.execute_delete(store.delete_plan([], [race_rec_id], true))
		_expect(store.recording(race_rec_id).is_empty(), "whole-race delete removes recording")
		_expect(store.chunks_of_recording(race_rec_id).is_empty(), "whole-race delete removes chunks")

func _playback_checks() -> void:
	# Seam interpolation across two chunks, plus half-frame anchor slack.
	_wipe()
	var store := _new_store()
	var session := RecordingSession.new(store, _ctx("free_flight"), 10.0)
	session.begin()
	for i in 240:
		session.on_physics_sample(_frame(i, Vector3(float(i) * 0.5, 0, 0),
			Vector3(30, 0, 0), float(i) * 0.5))
	session.finish()
	var recs := store.recordings()
	_expect(recs.size() == 1, "free flight playback fixture")
	if recs.size() == 1:
		var rec_id := str(recs[0]["recording_id"])
		_expect(store.chunks_of_recording(rec_id).size() == 2, "two 2-second chunks stored")
		var track := PlaybackTrack.new(store, rec_id)
		_expect(track.coverage().size() == 1, "contiguous chunks form one coverage span")
		var seam_us := int(round(119.5 * 1000000.0 / 60.0))
		var seam := track.pose_at(seam_us)
		_expect(bool(seam.get("ok", false)), "seam time has a pose")
		if bool(seam.get("ok", false)):
			_expect(absf((seam["pos"] as Vector3).x - 59.75) < 0.06,
				"seam pose interpolates between adjacent chunks")
		_expect(not bool(track.pose_at(ReplayChunkCodec.tick_to_us(0) - 50000).get("ok", false)),
			"pre-roll before coverage is a gap")
		_expect(not bool(track.pose_at(ReplayChunkCodec.tick_to_us(239) + 50000).get("ok", false)),
			"time after coverage is a gap")
		_expect(bool(track.pose_at(ReplayChunkCodec.tick_to_us(0)).get("ok", false)),
			"first frame is playable")
		_expect(track.covers_span(ReplayChunkCodec.tick_to_us(0) - 8000,
			ReplayChunkCodec.tick_to_us(239) + 8000), "anchor slack is accepted at both ends")
		_expect(not track.covers_span(ReplayChunkCodec.tick_to_us(0) - 30000,
			ReplayChunkCodec.tick_to_us(239)), "missing head beyond slack is rejected")
	# Cross-lap chains: a practice passage may span two independently stored laps.
	_wipe()
	store = _new_store()
	_feed_practice(_make_session(store, "practice"), 2)
	var group := store.practice_group("practice_test_1")
	_expect(group.size() == 2, "two independent practice lap recordings")
	if group.size() == 2:
		var rec1 := str(group[0]["recording_id"])
		var rec2 := str(group[1]["recording_id"])
		var track1 := PlaybackTrack.new(store, rec1)
		var track2 := PlaybackTrack.new(store, rec2)
		var chains := [track1, track2]
		var lap2 := store.laps_of_recording(rec2)
		_expect(lap2.size() == 1, "second practice recording has one lap")
		if lap2.size() == 1:
			var boundary_us := int(lap2[0].get("lap_start_us", 0))
			var later_us := boundary_us + 1000000
			var chained := ReplayPlayer.pose_in_chain(chains, later_us)
			var direct := track2.pose_at(later_us)
			_expect(bool(chained.get("ok", false)) and bool(direct.get("ok", false)),
				"chain resolves a time after the lap boundary")
			if bool(chained.get("ok", false)) and bool(direct.get("ok", false)):
				_expect((chained["pos"] as Vector3).distance_to(direct["pos"]) < 0.01,
					"chain uses the next lap instead of holding the previous last frame")
			var first_lap := store.laps_of_recording(rec1)
			if first_lap.size() == 1:
				var early_us := int(first_lap[0].get("lap_start_us", 0)) + 1000000
				var early_chain := ReplayPlayer.pose_in_chain(chains, early_us)
				var early_direct := track1.pose_at(early_us)
				_expect(bool(early_chain.get("ok", false)) and bool(early_direct.get("ok", false))
					and (early_chain["pos"] as Vector3).distance_to(early_direct["pos"]) < 0.01,
					"chain uses the first lap before the boundary")

# ---- real race-loop integration ---------------------------------------------
# Drives the actual RoadRace sampling path headlessly: sim steps + recorder
# boundaries must produce one complete start lap in the store, and a second
# race with recording off must add nothing.

func _drive_steps(race: RoadRace, max_steps: int, until_laps: int) -> int:
	var car: RacerSim.Car = race.cars[race.id]
	var steps := 0
	while steps < max_steps:
		var target := race.track.position_at(car.track_s + 14.0)
		var to_t := (target - car.position)
		to_t.y = 0.0
		var desired_yaw := atan2(-to_t.x, -to_t.z) if to_t.length() > 0.1 else car.yaw
		var diff := wrapf(desired_yaw - car.yaw, -PI, PI)
		var steer := clampf(-diff * 2.0, -1.0, 1.0)
		var cmd := [steer, true, false, false, false, true, 0, false]
		race.elapsed += RacerSim.STEP
		race.sim.step(car, cmd, race.elapsed)
		race._record_local_sample(cmd)
		steps += 1
		if steps % 300 == 0:
			var done := 0
			for lap in race._rec_store.laps():
				if str(lap.get("status", "")) == "complete":
					done += 1
			if done >= until_laps:
				break
	return steps

func _race_integration() -> void:
	_client_lap_snapshot_checks(false)
	_client_lap_snapshot_checks(true)
	_wipe()
	var profile := DriverProfile.new()
	var main_store := _new_store()
	# Load the shared store before the race so the test proves the UI's store
	# observes recordings committed by the race through the same instance.
	_expect(main_store.recordings().is_empty(), "shared store starts empty")
	var layer := CanvasLayer.new()
	root.add_child(layer)
	var race := RoadRace.new()
	root.add_child(race)
	race.setup({1: {"slot": 0, "name": "车手 01", "car": "luce_spider", "paint": "factory"}},
		null, profile, layer, TrackCatalog.TRACKS[0], false, true, "", main_store)
	await process_frame
	await process_frame
	race.stage = RoadRace.Stage.RUNNING
	race.elapsed = 0.0
	var steps := _drive_steps(race, 60000, 3)
	var laps: Array = race._rec_store.laps()
	_expect(laps.size() >= 3, "race loop recorded three laps (steps=%d laps=%d)" % [steps, laps.size()])
	if laps.size() >= 1:
		_expect(str(laps[0].get("status", "")) == "complete", "race-loop lap complete")
		_expect(bool(laps[0].get("is_start_lap", false)), "race-loop first lap is start lap")
		_expect(int(laps[0].get("official_us", 0)) > 1000000, "race-loop lap has official time")
		var track := PlaybackTrack.new(race._rec_store, str(laps[0]["recording_id"]))
		_expect(track.end_us() > int(laps[0]["lap_start_us"]), "race-loop frames readable")
	if laps.size() >= 3:
		for i in 3:
			_expect(str((laps[i] as Dictionary).get("status", "")) == "complete",
				"practice lap %d complete" % i)
			_expect(bool((laps[i] as Dictionary).get("is_start_lap", false)) == (i == 0),
				"practice lap %d start flag" % i)
	root.remove_child(race)
	race.queue_free()
	await process_frame
	var before := main_store.recordings().size()
	_expect(before == 3, "shared store sees only the three completed practice laps after leaving (got %d)" % before)
	print("INTEG before=%d ids=%s" % [before, str(main_store.recordings().map(func(r: Dictionary) -> String: return str(r["recording_id"])))])
	# Default off: a second race without recording adds nothing.
	var race2 := RoadRace.new()
	root.add_child(race2)
	race2.setup({1: {"slot": 0, "name": "车手 01", "car": "luce_spider", "paint": "factory"}},
		null, profile, layer, TrackCatalog.TRACKS[0], false, false)
	await process_frame
	race2.stage = RoadRace.Stage.RUNNING
	race2.elapsed = 0.0
	_drive_steps(race2, 600, 99)
	root.remove_child(race2)
	race2.queue_free()
	layer.queue_free()
	await process_frame
	var fresh := _new_store()
	print("INTEG after=%d ids=%s" % [fresh.recordings().size(), str(fresh.recordings().map(func(r: Dictionary) -> String: return str(r["recording_id"])))])
	_expect(fresh.recordings().size() == before, "recording default off adds nothing")
	_finish()

func _client_lap_snapshot_checks(results_first: bool) -> void:
	_wipe()
	var store := _new_store()
	var race := RoadRace.new()
	race.process_mode = Node.PROCESS_MODE_DISABLED
	root.add_child(race)
	race.authority_game = false
	race.ready_to_render = true
	race.stage = RoadRace.Stage.RUNNING
	race.id = 2
	race.sim = RacerSim.new()
	race.sim.target_laps = 1
	race.pickups = NitroPickups.new()
	race.add_child(race.pickups)
	race.track = TrackCatalog.TRACKS[0].course.instantiate() as RaceTrack
	race.add_child(race.track)
	var local := RacerSim.Car.new()
	local.spec = CarCatalog.CARS[0]
	race.cars = {race.id: local}
	race._rec_session = _make_session(store, "race", "client_lap_test")
	race._record_enabled = true
	var authority := RacerSim.Car.new()
	authority.spec = local.spec
	authority.started_lap = true
	authority.lap_started_at = 4.5 * RacerSim.STEP
	var command := RacerSim.neutral()
	for sample_tick in range(1, 8):
		race.elapsed = sample_tick * RacerSim.STEP
		race._record_local_sample(command)
	_client_test_snapshot(race, authority, 6)
	for sample_tick in range(7, 22):
		race.elapsed = sample_tick * RacerSim.STEP
		race._record_local_sample(command)
	var start := authority.lap_started_at
	authority.laps = 1
	authority.lap_started_at = 18.25 * RacerSim.STEP
	authority.last_lap = authority.lap_started_at - start + 0.1
	authority.finished_at = authority.lap_started_at
	if results_first:
		race.hud = RaceHUD.new()
		race.add_child(race.hud)
		race.show_results([{"id": race.id, "name": "客机", "time": authority.finished_at}])
	_client_test_snapshot(race, authority, 20)
	_client_test_snapshot(race, authority, 22)
	race._rec_session.finish()
	var rec_id := race._rec_session.current_recording_id()
	var laps := store.laps_of_recording(rec_id)
	_expect(laps.size() == 1, "client records exactly one lap from two distinct confirmed crossings")
	if laps.size() == 1:
		var lap: Dictionary = laps[0]
		var official_us := 0 if results_first else roundi(authority.last_lap * 1000000.0)
		_expect(lap["status"] == "complete" and int(lap["official_us"]) == official_us,
			"client only publishes a lap time when the host provides it")
		_expect(int(lap["lap_start_us"]) == roundi(start * 1000000.0)
			and int(lap["lap_end_us"]) == roundi(authority.finished_at * 1000000.0),
			"client keeps the host's fractional start and finish times")
		var chunks := store.chunks_of_recording(rec_id)
		var timed_ticks: Array = []
		for meta: Dictionary in chunks:
			if meta.get("lap_id") == lap["lap_id"]:
				timed_ticks.append_array(range(int(meta["first_tick"]),
					int(meta["first_tick"]) + int(meta["frame_count"])))
		_expect(timed_ticks == range(5, 19), "client samples split at the host's lines and stop at the finish")
	var boundaries := store.events_of_recording(rec_id).filter(func(e: Dictionary) -> bool:
		return e["type"] == "lap_boundary")
	_expect(boundaries.size() == (1 if results_first else 2), "only observed host snapshots emit lap boundary events")
	root.remove_child(race)
	race.queue_free()

func _client_test_snapshot(race: RoadRace, car: RacerSim.Car, frame_tick: int) -> void:
	race.accept_snapshot({"tick": frame_tick, "phase": RoadRace.Stage.RUNNING,
		"countdown": 0.0, "time": frame_tick * RacerSim.STEP, "deadline": 0.0,
		"cars": {race.id: car.serialize()}, "ack": {}, "pickups": PackedFloat32Array()})

# ---- segment query ----------------------------------------------------------

func _straight_feed(store: ReplayStore, speeds: Array, with_reset_lap := -1,
		track_id := "twilight_ridge", practice_id := "practice_test_1",
		car_id := "luce_spider") -> void:
	# Practice session on a straight +X line. Lap length 60 m, planes at x=50/90
	# are only reached because x keeps running past the lap length in lap 1;
	# later laps restart x at 0 (boundary seam like a real loop wrap).
	var ctx := _ctx("practice", "", track_id, practice_id)
	ctx["car_id"] = car_id
	var s := RecordingSession.new(store, ctx, 10.0)
	s.begin()
	var tick := 0
	var x := 0.0
	for i in 120:
		x += 10.0 / 60.0
		s.on_physics_sample(_frame(tick, Vector3(x, 0, 0), Vector3(10, 0, 0), x))
		tick += 1
	s.on_lap_boundary({"t_us": ReplayChunkCodec.tick_to_us(tick), "tick": float(tick),
		"pos": Vector3(x, 0, 0), "speed_kph": 36.0},
		{"completed_laps": 0, "last_lap_s": 0.0, "penalty_s": 0.0, "finished_at_s": 0.0})
	for li in speeds.size():
		var v := float(speeds[li])
		x = 0.0
		var steps := int(15.0 * 60.0)
		for i in steps:
			x += v / 60.0
			if li == with_reset_lap and i == 400:
				x -= 14.0  # reset to a safe point still past A(50), before B(90)
			s.on_physics_sample(_frame(tick, Vector3(x, 0, 0), Vector3(v, 0, 0), x))
			tick += 1
		s.on_lap_boundary({"t_us": ReplayChunkCodec.tick_to_us(tick), "tick": float(tick),
			"pos": Vector3(x, 0, 0), "speed_kph": v * 3.6},
			{"completed_laps": li + 1, "last_lap_s": 15.0, "penalty_s": 0.0, "finished_at_s": 0.0})
	s.finish()

func _segment_checks() -> void:
	_wipe()
	var store := _new_store()
	_straight_feed(store, [10.0, 8.0])  # 40 m at 10 m/s = 4.0s; at 8 m/s = 5.0s
	var plane_a := SegmentQuery.make_plane(Vector3(50, 0, 0), Vector3.RIGHT, 20.0)
	var plane_b := SegmentQuery.make_plane(Vector3(90, 0, 0), Vector3.RIGHT, 20.0)
	var result := SegmentQuery.query(store, plane_a, plane_b)
	var passages: Array = result["passages"]
	for p in passages:
		print("PASSAGE dur=%d ta=%d tb=%d laps=%s reset=%s" % [int(p["duration_us"]), int(p["t_a_us"]), int(p["t_b_us"]), str(p["lap_ids"]), str(p["has_reset"])])
	print("SEGDBG excluded=%s scanned=%d recs=%d" % [str(result["excluded"]), int(result["scanned_streams"]), store.recordings().size()])
	_expect(passages.size() == 2, "two passages found, got %d" % passages.size())
	if passages.size() == 2:
		_expect(absi(int(passages[0]["duration_us"]) - 4000000) < 30000,
			"fastest passage 4.000s, got %d" % int(passages[0]["duration_us"]))
		_expect(absi(int(passages[1]["duration_us"]) - 5000000) < 30000,
			"slowest passage 5.000s, got %d" % int(passages[1]["duration_us"]))
		_expect(absf(float(passages[0]["speed_in_kph"]) - 36.0) < 2.0, "entry speed 36 km/h")
		_expect(int(passages[0].get("lap_official_us", 0)) == 15000000,
			"passage carries the whole-lap official time")
	var fast := SegmentQuery.rank(passages, true, 1)
	_expect(fast.size() == 1 and int(fast[0]["duration_us"]) < 4500000, "rank fastest Top1")
	var slow := SegmentQuery.rank(passages, false, 1)
	_expect(slow.size() == 1 and int(slow[0]["duration_us"]) > 4500000, "rank slowest Top1")
	# Swapped planes on a single lap (wrong direction): no passages. (With a
	# following lap the swapped pair legitimately forms a cross-lap passage.)
	_wipe()
	var store1 := _new_store()
	_straight_feed(store1, [10.0])
	var none := SegmentQuery.query(store1, plane_b, plane_a)
	_expect((none["passages"] as Array).is_empty(), "reverse direction yields no passages")
	# Reset inside the passage: hidden by default, visible when included.
	var store2 := _new_store()
	_wipe()
	store2 = _new_store()
	_straight_feed(store2, [10.0], 0)
	var with_reset := SegmentQuery.query(store2, plane_a, plane_b, {"include_resets": true})
	_expect((with_reset["passages"] as Array).size() == 1, "reset passage found when included")
	if (with_reset["passages"] as Array).size() == 1:
		_expect(bool((with_reset["passages"] as Array)[0].get("has_reset", false)), "passage flagged has_reset")
	var without := SegmentQuery.query(store2, plane_a, plane_b)
	_expect((without["passages"] as Array).is_empty(), "reset passage excluded by default")

func _segment_extra_checks() -> void:
	# Track ID is part of the stream identity; two tracks with layout_revision 1
	# must not leak into each other's rankings.
	_wipe()
	var store := _new_store()
	_straight_feed(store, [10.0, 8.0], -1, "harbor_city", "practice_harbor")
	_straight_feed(store, [10.0], -1, "twilight_ridge", "practice_ridge")
	var plane_a := SegmentQuery.make_plane(Vector3(50, 0, 0), Vector3.RIGHT, 20.0)
	var plane_b := SegmentQuery.make_plane(Vector3(90, 0, 0), Vector3.RIGHT, 20.0)
	var harbor := SegmentQuery.query(store, plane_a, plane_b, {"track_id": "harbor_city"})
	var ridge := SegmentQuery.query(store, plane_a, plane_b, {"track_id": "twilight_ridge"})
	var all_tracks := SegmentQuery.query(store, plane_a, plane_b)
	_expect((harbor["passages"] as Array).size() == 2, "track filter keeps harbor passages")
	_expect((ridge["passages"] as Array).size() == 1, "track filter keeps ridge passages")
	_expect((all_tracks["passages"] as Array).size() == 3, "no track filter sees all streams")
	# Cross-lap A/B: A near the end of lap 1, B early in lap 2.
	_wipe()
	store = _new_store()
	_straight_feed(store, [10.0, 10.0], -1, "twilight_ridge", "practice_cross")
	var cross_a := SegmentQuery.make_plane(Vector3(140, 0, 0), Vector3.RIGHT, 20.0)
	var cross_b := SegmentQuery.make_plane(Vector3(20, 0, 0), Vector3.RIGHT, 20.0)
	var cross := SegmentQuery.query(store, cross_a, cross_b)
	var cross_passages: Array = cross["passages"]
	_expect(cross_passages.size() == 1, "cross-lap passage found")
	if cross_passages.size() == 1:
		var p: Dictionary = cross_passages[0]
		_expect((p["lap_ids"] as Array).size() == 2, "cross-lap passage references both laps")
		_expect(absi(int(p["duration_us"]) - 3000000) < 40000,
			"cross-lap duration is 3.0s, got %d" % int(p["duration_us"]))
		_expect(bool(p.get("is_start_lap", false)), "cross-lap passage includes the start lap")
		# The same passage must be found by a read-only worker shard.
		var rec_ids: Array = []
		for rec in store.recordings():
			rec_ids.append(str(rec["recording_id"]))
		var shard := SegmentQuery.query_shard(store.root_path(), rec_ids,
			cross_a, cross_b, {})
		_expect((shard["passages"] as Array).size() == 1,
			"read-only worker shard finds the cross-lap passage")
		if (shard["passages"] as Array).size() == 1:
			_expect(str((shard["passages"] as Array)[0]["passage_id"]) == str(p["passage_id"]),
				"worker shard passage ID matches the full query")
		# Hiding either lap removes it from the default ranking.
		var laps := store.laps()
		if laps.size() == 2:
			store.update_lap_fields(str(laps[0]["lap_id"]), {"hidden": true})
			var hidden_default := SegmentQuery.query(store, cross_a, cross_b)
			var hidden_included := SegmentQuery.query(store, cross_a, cross_b,
				{"include_hidden": true})
			_expect((hidden_default["passages"] as Array).is_empty(),
				"hidden lap is excluded by default")
			_expect((hidden_included["passages"] as Array).size() == 1,
				"include_hidden restores the passage")
	# Flying-only excludes the start lap and keeps the flying lap.
	_wipe()
	store = _new_store()
	_straight_feed(store, [10.0, 8.0])
	var flying_all := SegmentQuery.query(store, plane_a, plane_b)
	var flying := SegmentQuery.query(store, plane_a, plane_b, {"flying_only": true})
	_expect((flying_all["passages"] as Array).size() == 2, "start + flying passages found")
	_expect((flying["passages"] as Array).size() == 1, "flying-only keeps one passage")
	if (flying["passages"] as Array).size() == 1:
		_expect(not bool((flying["passages"] as Array)[0].get("is_start_lap", true)),
			"flying-only excludes the start lap")
	# Car filter narrows the ranking across car models.
	_wipe()
	store = _new_store()
	_straight_feed(store, [10.0], -1, "twilight_ridge", "practice_car_a", "luce_spider")
	_straight_feed(store, [10.0], -1, "twilight_ridge", "practice_car_b", "toyota_ae86")
	var both_cars := SegmentQuery.query(store, plane_a, plane_b)
	var only_ae86 := SegmentQuery.query(store, plane_a, plane_b,
		{"car_ids": ["toyota_ae86"]})
	_expect((both_cars["passages"] as Array).size() == 2, "both car models found")
	_expect((only_ae86["passages"] as Array).size() == 1, "car filter keeps one model")
	if (only_ae86["passages"] as Array).size() == 1:
		_expect(str((only_ae86["passages"] as Array)[0].get("car_id", "")) == "toyota_ae86",
			"car filter reports the selected model")
	# Imported/other-driver recordings are hidden unless explicitly included.
	_wipe()
	store = _new_store()
	_straight_feed(store, [10.0])
	var local_only := SegmentQuery.query(store, plane_a, plane_b)
	_expect((local_only["passages"] as Array).size() == 1, "local passage found")
	var rec: Dictionary = store.recordings()[0]
	rec["driver_is_local"] = false
	_expect(store.commit_batch({"recording": rec}), "foreign-driver recording update commits")
	var hidden_other := SegmentQuery.query(store, plane_a, plane_b)
	var shown_other := SegmentQuery.query(store, plane_a, plane_b, {"include_others": true})
	_expect((hidden_other["passages"] as Array).is_empty(),
		"other-driver recording hidden by default")
	_expect((shown_other["passages"] as Array).size() == 1,
		"include_others restores the other-driver passage")

# ---- packages ---------------------------------------------------------------

func _package_checks() -> void:
	var store := _new_store()
	_wipe()
	store = _new_store()
	_feed_practice(_make_session(store, "practice"), 2)
	var rec_ids: Array = []
	for rec in store.recordings():
		rec_ids.append(str(rec["recording_id"]))
	DirAccess.make_dir_recursive_absolute("user://verify_replay_pkg")
	var path := "user://verify_replay_pkg/export_test.drr"
	var exp := ReplayPackage.export_package(store, rec_ids, path)
	_expect(bool(exp.get("ok", false)), "export ok: %s" % str(exp.get("error", "")))
	var preview := ReplayPackage.preview(path, store)
	_expect(bool(preview.get("ok", false)), "preview ok")
	if bool(preview.get("ok", false)):
		var summary: Dictionary = preview["summary"]
		_expect(int(summary.get("duplicate_blocks", 0)) > 0, "own export previews as duplicates")
	# Fresh store: import brings recordings back; second import dedupes.
	_wipe()
	var store2 := _new_store()
	var imp := ReplayPackage.import_package(path, store2)
	_expect(bool(imp.get("ok", false)), "import ok: %s" % str(imp.get("error", "")))
	_expect(store2.recordings().size() == rec_ids.size(), "recordings restored after import")
	_expect(store2.laps().size() == 2, "laps restored after import")
	var imp2 := ReplayPackage.import_package(path, store2)
	_expect(bool(imp2.get("ok", false)) and int(imp2.get("added_blocks", -1)) == 0,
		"second import dedupes (added=%d)" % int(imp2.get("added_blocks", -1)))
	# Unsupported major: preview rejects and import writes nothing.
	var data := FileAccess.open(path, FileAccess.READ).get_buffer(1000000)
	var bad_path := "user://verify_replay_pkg/bad_major.drr"
	data.encode_u16(4, 99)
	var bf := FileAccess.open(bad_path, FileAccess.WRITE)
	bf.store_buffer(data)
	bf.close()
	var bad_preview := ReplayPackage.preview(bad_path, store2)
	_expect(not bool(bad_preview.get("ok", false)) and bool(bad_preview.get("unsupported_major", false)),
		"future major rejected at preview")
	# Merge keys: same race/layout/time-base + different slot merges; other race does not.
	var a := {"race_id": "r1", "track_id": "harbor_city", "layout_revision": 2,
		"time_base": "race_elapsed_60hz_v1", "participant_slot": 0}
	var b := a.duplicate()
	b["participant_slot"] = 1
	_expect(ReplayPackage.can_merge(a, b), "same race different slot merges")
	var c := a.duplicate()
	c["race_id"] = "r2"
	c["participant_slot"] = 1
	_expect(not ReplayPackage.can_merge(a, c), "different race never merges")
	var d := a.duplicate()
	d["time_base"] = "local"
	d["participant_slot"] = 1
	_expect(not ReplayPackage.can_merge(a, d), "different time base never merges")
	# Shadow eligibility: complete continuous lap ok; incomplete lap rejected.
	var complete_laps := store2.laps()
	if not complete_laps.is_empty():
		var dbg_track := PlaybackTrack.new(store2, str(complete_laps[0]["recording_id"]))
		print("SHADOWDBG lap_start=%d lap_end=%d coverage=%s chunks=%d" % [
			int(complete_laps[0]["lap_start_us"]), int(complete_laps[0]["lap_end_us"]),
			str(dbg_track.coverage()), store2.chunks_of_recording(str(complete_laps[0]["recording_id"])).size()])
		var elig := ReplayPackage.shadow_eligibility(store2, str(complete_laps[0]["lap_id"]))
		_expect(bool(elig.get("ok", false)), "complete lap is shadow eligible: %s" % str(elig.get("reason", "")))

func _package_extra_checks() -> void:
	DirAccess.make_dir_recursive_absolute("user://verify_replay_pkg")
	# Single-lap export of a race keeps the lap's original time offset and only
	# its blocks; import restores it as one independent lap.
	_wipe()
	var store := _new_store()
	var target: ReplayStore
	var race := _make_session(store, "race", "race_pkg_lap")
	var rec_id := _feed_race(race, 3)
	var laps := store.laps_of_recording(rec_id)
	_expect(laps.size() == 3, "race package fixture has 3 laps")
	if laps.size() == 3:
		var lap2: Dictionary = laps[1]
		var lap2_id := str(lap2["lap_id"])
		var lap2_path := "user://verify_replay_pkg/lap2.drr"
		var lap_exp := ReplayPackage.export_package(store, [rec_id], lap2_path, false, [lap2_id])
		_expect(bool(lap_exp.get("ok", false)), "lap export succeeds: %s" % str(lap_exp.get("error", "")))
		var read := ReplayPackage._read_package(lap2_path)
		_expect(bool(read.get("ok", false)), "lap package parses")
		if bool(read.get("ok", false)):
			var manifest: Dictionary = read["manifest"]
			_expect((manifest["recordings"] as Array).size() == 1, "lap package has one recording")
			_expect((manifest["laps"] as Array).size() == 1, "lap package has one lap")
			if (manifest["laps"] as Array).size() == 1:
				_expect(str((manifest["laps"] as Array)[0]["lap_id"]) == lap2_id,
					"lap package selects the requested lap")
			var blocks: Array = manifest["blocks"]
			_expect(not blocks.is_empty(), "lap package has blocks")
			var only_lap2 := true
			for b in blocks:
				if str((b as Dictionary).get("lap_id", "")) != lap2_id:
					only_lap2 = false
			_expect(only_lap2, "lap package contains only the selected lap's blocks")
		_wipe()
		target = _new_store()
		var lap_imp := ReplayPackage.import_package(lap2_path, target)
		_expect(bool(lap_imp.get("ok", false)), "lap package imports")
		var target_laps := target.laps()
		_expect(target_laps.size() == 1, "lap import creates one lap")
		if target_laps.size() == 1:
			_expect(int(target_laps[0]["lap_start_us"]) == int(lap2["lap_start_us"]),
				"lap import preserves original race time offset")
			_expect(int(target_laps[0]["lap_end_us"]) == int(lap2["lap_end_us"]),
				"lap import preserves lap end offset")
			_expect(not bool(target.recording(rec_id).get("driver_is_local", true)),
				"imported opponent recording is marked non-local")
			var lap_track := PlaybackTrack.new(target, rec_id)
			_expect(bool(lap_track.pose_at(int(lap2["lap_start_us"])).get("ok", false)),
				"imported lap is playable at its start")
			_expect(lap_track.covers_span(int(lap2["lap_start_us"]), int(lap2["lap_end_us"])),
				"imported lap has continuous coverage")

	# Whole-race round trip, then re-import over local annotations.
	_wipe()
	store = _new_store()
	race = _make_session(store, "race", "race_pkg_merge")
	rec_id = _feed_race(race, 3)
	laps = store.laps_of_recording(rec_id)
	var whole_path := "user://verify_replay_pkg/whole_race.drr"
	var whole_exp := ReplayPackage.export_package(store, [rec_id], whole_path)
	_expect(bool(whole_exp.get("ok", false)), "whole race export succeeds")
	_wipe()
	target = _new_store()
	var whole_imp := ReplayPackage.import_package(whole_path, target)
	_expect(bool(whole_imp.get("ok", false)), "whole race imports")
	_expect(target.laps_of_recording(rec_id).size() == 3, "whole race restores 3 laps")
	if laps.size() == 3:
		var merge_lap2_id := str(laps[1]["lap_id"])
		target.update_recording_fields(rec_id, {"name_local": "周六晚",
			"note_local": "本地整场备注"})
		target.update_lap_fields(merge_lap2_id, {"name_local": "本地圈名",
			"note_local": "本地圈备注"})
		target.set_lap_favorite(merge_lap2_id, true)
		var again := ReplayPackage.import_package(whole_path, target)
		_expect(bool(again.get("ok", false)), "re-import over local annotations succeeds")
		_expect(target.recordings().size() == 1, "re-import does not duplicate the recording")
		_expect(str(target.recording(rec_id).get("name_local", "")) == "周六晚",
			"local recording name survives re-import")
		_expect(str(target.recording(rec_id).get("note_local", "")) == "本地整场备注",
			"local recording note survives re-import")
		_expect(str(target.lap(merge_lap2_id).get("name_local", "")) == "本地圈名",
			"local lap name survives re-import")
		_expect(str(target.lap(merge_lap2_id).get("note_local", "")) == "本地圈备注",
			"local lap note survives re-import")
		_expect(bool(target.lap(merge_lap2_id).get("favorite", false)),
			"local lap favorite survives re-import")

		var deleted_blocks := target.chunks_of_recording(rec_id).filter(func(meta: Dictionary) -> bool:
			return meta["lap_id"] == merge_lap2_id)
		_expect(not deleted_blocks.is_empty(), "re-import deletion fixture has original lap data")
		_expect(target.execute_delete(target.delete_plan([merge_lap2_id], [], true)),
			"delete the lap trace while retaining its official result")
		var preview := ReplayPackage.preview(whole_path, target)
		var summary: Dictionary = preview.get("summary", {})
		_expect(bool(preview.get("ok", false)) and summary.get("locally_deleted_blocks", 0) == deleted_blocks.size()
			and summary.get("new_blocks", -1) == 0, "backup preview acknowledges the locally deleted trace")
		var reimport := ReplayPackage.import_package(whole_path, target)
		_expect(bool(reimport.get("ok", false)) and reimport.get("added_blocks", -1) == 0,
			"re-import does not recreate locally deleted blocks")
		for meta: Dictionary in deleted_blocks:
			_expect(target.chunk_bytes(rec_id, int(meta["chunk_no"])).is_empty(),
				"the original deleted block remains absent on disk")
		var deleted_lap: Dictionary = target.lap(merge_lap2_id)
		var middle := (int(deleted_lap["lap_start_us"]) + int(deleted_lap["lap_end_us"])) / 2
		_expect(bool(deleted_lap["trace_deleted"]) and int(deleted_lap["official_us"]) > 0,
			"re-import preserves the local deletion and official time")
		_expect(not PlaybackTrack.new(target, rec_id).pose_at(middle).get("ok", false),
			"whole race still has a gap at the deleted lap")

	# Conflict preflight must be all-or-nothing; "keep as copy" keeps both sides.
	_wipe()
	store = _new_store()
	_feed_practice(_make_session(store, "practice"), 2)
	var group := store.practice_group("practice_test_1")
	_expect(group.size() == 2, "two-recording package fixture")
	if group.size() == 2:
		var rec_a := str(group[0]["recording_id"])
		var rec_b := str(group[1]["recording_id"])
		var two_path := "user://verify_replay_pkg/two.drr"
		var one_path := "user://verify_replay_pkg/one.drr"
		_expect(bool(ReplayPackage.export_package(store, [rec_a, rec_b], two_path).get("ok", false)),
			"two-recording package exported")
		_expect(bool(ReplayPackage.export_package(store, [rec_a], one_path).get("ok", false)),
			"one-recording package exported")
		_wipe()
		target = _new_store()
		_expect(bool(ReplayPackage.import_package(one_path, target).get("ok", false)),
			"seed recording imported")
		var metas := target.chunks_of_recording(rec_a)
		_expect(not metas.is_empty(), "seed recording has chunks")
		if not metas.is_empty():
			var meta: Dictionary = metas[0]
			var changed_frames: Array = []
			for i in int(meta["frame_count"]):
				changed_frames.append(_frame(int(meta["first_tick"]) + i,
					Vector3(float(i) * 0.25 + 7.0, 0, 0)))
			var changed_bytes := ReplayChunkCodec.encode(changed_frames)
			_expect(target.commit_batch({"recording": {}, "chunks": [
				{"meta": meta, "bytes": changed_bytes}], "laps": [], "events": []}),
				"seed chunk modified locally")
		var conflict_imp := ReplayPackage.import_package(two_path, target, false)
		_expect(not bool(conflict_imp.get("ok", false)), "conflict rejects the whole package")
		_expect(target.recordings().size() == 1 and target.recording(rec_b).is_empty(),
			"conflict import writes no other recording")
		var copy_imp := ReplayPackage.import_package(two_path, target, true)
		_expect(bool(copy_imp.get("ok", false)), "conflict-as-copy import succeeds")
		var all_recs := target.recordings()
		_expect(all_recs.size() == 3, "copy import leaves original, new recording and copy")
		var copy_rec := {}
		for row in all_recs:
			if str(row.get("source_recording_id", "")) == rec_a:
				copy_rec = row
		_expect(not copy_rec.is_empty(), "conflict copy keeps its source recording ID")
		if not copy_rec.is_empty():
			var copy_id := str(copy_rec["recording_id"])
			_expect(copy_id != rec_a, "conflict copy has a new recording ID")
			_expect(not bool(copy_rec.get("driver_is_local", true)),
				"conflict copy is marked non-local")
			_expect(target.chunk_bytes(copy_id, 0) != target.chunk_bytes(rec_a, 0),
				"conflict copy keeps the imported chunk bytes")
			var source_laps := target.laps_of_recording(rec_a)
			var copy_laps := target.laps_of_recording(copy_id)
			_expect(copy_laps.size() == source_laps.size(), "conflict copy keeps lap count")
			var source_lap_ids := {}
			for row in source_laps:
				source_lap_ids[str(row["lap_id"])] = true
			for row in copy_laps:
				_expect(not source_lap_ids.has(str(row["lap_id"])),
					"conflict copy remaps lap IDs")
				_expect(source_lap_ids.has(str(row.get("source_lap_id", ""))),
					"conflict copy remembers source lap ID")
			_expect(not target.recording(rec_b).is_empty(), "non-conflicting recording imported")

	# Merge keys: same participant slot is not a mergeable pair.
	var merge_a := {"race_id": "r1", "track_id": "harbor_city", "layout_revision": 1,
		"time_base": "race_elapsed_60hz_v1", "participant_slot": 0}
	_expect(not ReplayPackage.can_merge(merge_a, merge_a.duplicate()),
		"same slot never merges")

	# A later practice lap's recording starts between anchor frames; half-frame
	# anchor slack keeps it shadow-eligible.
	_wipe()
	store = _new_store()
	_feed_practice(_make_session(store, "practice"), 2)
	var practice_laps := store.laps()
	_expect(practice_laps.size() == 2, "two practice laps for shadow eligibility")
	if practice_laps.size() == 2:
		var elig2 := ReplayPackage.shadow_eligibility(store, str(practice_laps[1]["lap_id"]))
		_expect(bool(elig2.get("ok", false)),
			"second practice lap is shadow eligible: %s" % str(elig2.get("reason", "")))
