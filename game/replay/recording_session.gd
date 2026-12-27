class_name RecordingSession
extends RefCounted
## Local-car recording session (spec §2). RoadRace feeds one sample per physics
## step through on_physics_sample and lap boundaries through on_lap_boundary.
## Frames seal into independent <=2s blocks; sealed blocks commit in batches
## (default every 10s, configurable 2-30s, effective for the next recording).
## Practice keeps encoded blocks in memory and commits only after a timed lap finishes.
## Pending data is capped (default 1 MiB): when a commit keeps failing and the
## buffer stays over the cap, recording stops and keeps committed coverage.

signal state_changed(text: String)
signal saved_notice(text: String)

const CHUNK_FRAMES := 120
const MAX_PRACTICE_LAP_BYTES := 16 * 1024 * 1024
const TELEPORT_METERS := 12.0

## Frame status bits. Inputs are kept apart from vehicle state so the replay
# UI can show exactly what the driver pressed.
const STATUS_HANDBRAKE := 1
const STATUS_REVERSE := 2
const STATUS_NITRO := 4
const STATUS_SERVICE_BRAKE := 8
const STATUS_DRIFT := 16
const STATUS_FLYING := 32
const STATUS_WRECKED := 64
const STATUS_RESET := 128
const STATUS_LAMPS := 256

enum State { OFF, WAITING_START, RECORDING }

var store: ReplayStore
var state := State.OFF
var stop_at_lap_end := false
var last_commit_us := 0
var last_error := ""

var _ctx: Dictionary = {}
var _commit_interval_s := 10.0
var _buffer_cap := 1024 * 1024
var _started_at_tick := 0

var _recording: Dictionary = {}
var _last_saved_practice_id := ""
var _current_lap: Dictionary = {}
var _phase := ""  # runup | lap | trip
var _timed_lap_number := 0
var _next_chunk_no := 0
var _current_frames: Array = []
var _current_lap_id := ""
var _pending_chunks: Array = []  # {meta, bytes, frames} frames dropped after commit
var _pending_events: Array = []
var _pending_lap_upserts: Array = []
var _seconds_since_commit := 0.0
var _pending_bytes := 0
var _last_tick := -1
var _last_pos := Vector3.ZERO
var _has_last_pos := false
var _lap_anchor_start: Dictionary = {}
var _revision_overflow := false
var _awaiting_next_lap: Dictionary = {}  # {anchor, lap_number} created lazily on first sample
var _marked_lap := false
var _practice_run_id := ""

func _init(p_store: ReplayStore = null, p_ctx: Dictionary = {}, commit_interval_s := 10.0,
		buffer_cap_bytes := 1024 * 1024) -> void:
	store = p_store
	_ctx = p_ctx
	_commit_interval_s = clampf(commit_interval_s, 2.0, 30.0)
	_buffer_cap = buffer_cap_bytes

func configure_next(commit_interval_s: float, buffer_cap_bytes: int) -> void:
	# Applies from the next recording start; a running recording keeps its batching.
	if state == State.OFF:
		_commit_interval_s = clampf(commit_interval_s, 2.0, 30.0)
		_buffer_cap = buffer_cap_bytes

func mode() -> String:
	return str(_ctx.get("mode", "practice"))

func is_recording() -> bool:
	return state == State.RECORDING

func is_waiting() -> bool:
	return state == State.WAITING_START

## Practice records one lap per recording; after a completed lap the next
## recording starts lazily on the next physics sample.
func is_awaiting_next_lap() -> bool:
	return state != State.RECORDING and not _awaiting_next_lap.is_empty()

func status_text() -> String:
	match state:
		State.WAITING_START:
			return "等待过线开始录制"
		State.RECORDING:
			if stop_at_lap_end:
				return "录制中 · 本圈结束后停止"
			return "录制中"
		_:
			return ""

func coverage_text() -> String:
	if _recording.is_empty():
		return ""
	return "已保存到 " + _clock(last_commit_us)

static func _clock(us: int) -> String:
	var s := us / 1000000
	return "%d:%02d" % [s / 60, s % 60]

# ---- lifecycle --------------------------------------------------------------

func begin() -> void:
	# Start now. Practice begins with the run-up (start lap), race/free-flight
	# begin at the green light. Call once when RUNNING starts.
	if state == State.RECORDING or not _retry_pending_tail():
		return
	_awaiting_next_lap = {}
	stop_at_lap_end = false
	_seconds_since_commit = 0.0
	_pending_bytes = 0
	_pending_chunks.clear()
	_pending_events.clear()
	_pending_lap_upserts.clear()
	_next_chunk_no = 0
	_current_frames.clear()
	_current_lap_id = ""
	_timed_lap_number = 0
	_last_tick = -1
	_has_last_pos = false
	_revision_overflow = false
	_marked_lap = false
	_practice_run_id = ""
	match mode():
		"practice":
			_phase = "runup"
			_new_recording("practice_lap")
		"race":
			_phase = "trip"
			_new_recording("race")
		_:
			_phase = "trip"
			_new_recording("free_flight")
	state = State.RECORDING
	state_changed.emit(status_text())

func reserve_next_lap() -> void:
	# Practice only: start recording at the next formal start/finish crossing.
	if mode() != "practice" or state == State.RECORDING or not _retry_pending_tail():
		return
	state = State.WAITING_START
	state_changed.emit(status_text())

func cancel_reservation() -> void:
	if state == State.WAITING_START:
		state = State.OFF
		state_changed.emit("")

func request_stop_at_lap_end() -> void:
	if state == State.RECORDING and mode() == "practice":
		stop_at_lap_end = true
		state_changed.emit(status_text())

func request_immediate_stop() -> void:
	_awaiting_next_lap = {}
	if state == State.WAITING_START:
		cancel_reservation()
		return
	if state != State.RECORDING:
		return
	_finish_current("stopped_early", "")

## A marker seals the current fragment. Each rewind starts a separate timeline
## so a segment query can never join B -> A, even when the points are close.
func end_practice_section(anchor: Dictionary, lap_number: int) -> bool:
	if mode() != "practice":
		return false
	if is_awaiting_next_lap():
		_start_awaited_lap()
	if is_waiting():
		return true
	if not is_recording():
		return false
	var keep_recording := not stop_at_lap_end
	_marked_lap = true
	anchor = anchor.duplicate(true)
	anchor["practice_marker"] = true
	if _current_lap.is_empty():
		_new_lap(lap_number, false, _frames_head_anchor())
		# Run-up blocks were recorded without a formal lap id.
		for entry in _pending_chunks:
			entry["meta"]["lap_id"] = _current_lap_id
	_seal_chunk(true, "")
	_complete_lap(anchor, {}, "incomplete")
	var ok := _finish_current("incomplete", "")
	return keep_recording and ok

func begin_practice_section(anchor: Dictionary, lap_number: int) -> void:
	if mode() != "practice" or is_recording() or not _retry_pending_tail():
		return
	_awaiting_next_lap = {}
	stop_at_lap_end = false
	_marked_lap = true
	_practice_run_id = ReplayStore.new_id("practice_run")
	_timed_lap_number = lap_number
	_phase = "lap"
	_next_chunk_no = 0
	_last_tick = -1
	_has_last_pos = false
	_new_recording("practice_lap")
	anchor = anchor.duplicate(true)
	anchor["practice_marker"] = true
	_new_lap(lap_number, false, anchor)
	state = State.RECORDING
	state_changed.emit(status_text())

func _frames_head_anchor() -> Dictionary:
	var frames: Array = _current_frames
	if not _pending_chunks.is_empty():
		var entry: Dictionary = _pending_chunks.front()
		frames = entry["frames"]
		if frames.is_empty():
			frames = ReplayChunkCodec.decode(entry["bytes"]).get("frames", [])
	if frames.is_empty():
		return _frames_tail_anchor()
	var first: Dictionary = frames.front()
	return {"t_us": ReplayChunkCodec.tick_to_us(int(first["tick"])), "tick": float(first["tick"]),
		"pos": first["pos"], "quat": first["quat"], "vel": first["vel"],
		"speed_kph": (first["vel"] as Vector3).length() * 3.6}

func _new_recording(kind: String) -> void:
	var rec_id := ReplayStore.new_id("rec")
	_recording = {
		"recording_id": rec_id,
		"mode": kind,
		"practice_id": str(_ctx.get("practice_id", "")),
		"race_id": str(_ctx.get("race_id", "")),
		"time_base": str(_ctx.get("time_base", "race_elapsed_60hz_v1" if kind == "race" else "local")),
		"participant_slot": int(_ctx.get("slot", 0)),
		"driver_name": str(_ctx.get("driver_name", "我")),
		"driver_is_local": true,
		"origin": "local",
		"source_recording_id": "",
		"track_id": str(_ctx.get("track_id", "")),
		"layout_revision": int(_ctx.get("layout_revision", 1)),
		"track_length_m": float(_ctx.get("track_length_m", 0.0)),
		"route_polyline": _ctx.get("route_polyline", []),
		"start_position": _ctx.get("start_position", []),
		"car_id": str(_ctx.get("car_id", "")),
		"car_perf_revision": int(_ctx.get("car_perf_revision", 1)),
		"sim_revision": int(_ctx.get("sim_revision", 1)),
		"rules": (_ctx.get("rules", {}) as Dictionary).duplicate(true),
		"race_roster": (_ctx.get("race_roster", []) as Array).duplicate(true),
		"paint_id": str(_ctx.get("paint_id", "")),
		"recorded_at_ms": int(Time.get_unix_time_from_system() * 1000.0),
		"status": "open",
		"first_tick": -1,
		"last_tick": -1,
		"byte_len": 0,
		"first_lap_number": _timed_lap_number,
		"lap_count_planned": int(_ctx.get("lap_count_planned", 0)),
		"favorite": false,
		"name_local": "",
		"note_local": "",
		"content_rev": 0,
	}
	if not _practice_run_id.is_empty():
		_recording["rules"]["practice_run_id"] = _practice_run_id
	if kind != "practice_lap":
		store.commit_batch({"recording": _recording, "laps": [], "chunks": [], "events": []})

func _new_lap(lap_number: int, has_prefix: bool, start_anchor: Dictionary) -> Dictionary:
	var lap_id := ReplayStore.new_id("lap")
	_current_lap = {
		"lap_id": lap_id,
		"recording_id": str(_recording.get("recording_id", "")),
		"lap_number": lap_number,
		"is_start_lap": has_prefix,
		"has_prefix": has_prefix,
		"lap_start_us": int(start_anchor.get("t_us", 0)),
		"lap_end_us": 0,
		"raw_us": 0,
		"penalty_us": 0,
		"official_us": 0,
		"finished_at_us": 0,
		"status": "open",
		"trace_deleted": false,
		"hidden": false,
		"favorite": false,
		"name_local": "",
		"note_local": "",
		"crossing_speed_kph": float(start_anchor.get("speed_kph", 0.0)),
		"start_anchor": json_anchor(start_anchor),
		"end_anchor": {},
	}
	_current_lap_id = lap_id
	_lap_anchor_start = start_anchor.duplicate(true)
	_pending_lap_upserts.append(_current_lap.duplicate(true))
	return _current_lap

# ---- sampling ---------------------------------------------------------------

static func make_frame(car: RacerSim.Car, command: Array, track: RaceTrack, elapsed: float) -> Dictionary:
	var basis: Basis
	if track.free_flight and car.flying():
		basis = Basis.from_euler(Vector3(car.aero.pitch, car.yaw, car.aero.roll))
	elif car.aero and car.aero.airborne:
		basis = Basis.from_euler(Vector3(car.aero.pitch, car.yaw, car.aero.roll))
	elif track.has_elevation:
		basis = track.surface_basis_at(car.track_s, car.yaw)
	else:
		basis = Basis(Vector3.UP, car.yaw)
	var status := 0
	if command.size() > 3 and bool(command[3]):
		status |= STATUS_HANDBRAKE
	if command.size() > 2 and bool(command[2]):
		status |= STATUS_REVERSE
	if command.size() > 4 and bool(command[4]):
		status |= STATUS_NITRO
	if command.size() > 7 and bool(command[7]):
		status |= STATUS_SERVICE_BRAKE
	if command.size() > 5 and bool(command[5]):
		status |= STATUS_LAMPS
	# A reset token stays in later commands. The simulation stamps the frame that actually resets.
	if command.size() > 6 and int(command[6]) > 0 \
			and is_equal_approx(car.reset_until - elapsed, RacerSim.RESPAWN_COOLDOWN):
		status |= STATUS_RESET
	if car.drifting:
		status |= STATUS_DRIFT
	if car.flying():
		status |= STATUS_FLYING
	if car.wrecked() or car.retired:
		status |= STATUS_WRECKED
	var appear := 0
	if car.lamps:
		appear |= 1
	if car.brake:
		appear |= 2
	if car.boost:
		appear |= 4
	if car.aero and car.aero.wings > 0.5:
		appear |= 8
	if car.aero and car.aero.suction:
		appear |= 16
	var top := maxf(car.spec.top_speed, 1.0)
	var frac := clampf(absf(car.velocity.length()) / top, 0.0, 1.0)
	var prog := ReplayChunkCodec.PROGRESS_UNKNOWN
	var route_known := not track.free_flight
	if car.aero and car.aero.route >= 0:
		route_known = false
	if track.free_flight and car.flying():
		route_known = false
	if route_known:
		prog = int(round(car.progress * 100.0))
	var throttle := 0.0
	if command.size() > 1 and bool(command[1]):
		throttle = 1.0
	elif car.aero and car.flying() and command.size() > 1 and bool(command[1]):
		throttle = 1.0
	var brake := 0.0
	if command.size() > 7 and bool(command[7]):
		brake = 1.0
	elif command.size() > 2 and bool(command[2]) and car.velocity.dot(RacerSim.forward(car.yaw)) > 0.7:
		brake = 1.0
	return {
		"tick": int(round(elapsed / RacerSim.STEP)),
		"pos": car.position,
		"quat": basis.get_rotation_quaternion(),
		"vel": car.velocity,
		"prog_cm": prog,
		"steer": clampf(float(command[0]) if command.size() > 0 else 0.0, -1.0, 1.0),
		"thr": throttle,
		"brk": brake,
		"status": status,
		"rpm": int(800.0 + frac * 5200.0),
		"appear": appear,
	}

## Anchors travel through JSON (index / .drr manifest). Keep them JSON-friendly
## arrays instead of Vector3/Quaternion strings, so an imported anchor still has
## its pose values.
static func json_anchor(anchor: Dictionary) -> Dictionary:
	var out := anchor.duplicate(true)
	if out.get("pos") is Vector3:
		var pos: Vector3 = out["pos"]
		out["pos"] = [pos.x, pos.y, pos.z]
	if out.get("quat") is Quaternion:
		var quat: Quaternion = out["quat"]
		out["quat"] = [quat.x, quat.y, quat.z, quat.w]
	if out.get("vel") is Vector3:
		var vel: Vector3 = out["vel"]
		out["vel"] = [vel.x, vel.y, vel.z]
	return out

func on_physics_sample(frame: Dictionary) -> void:
	if state != State.RECORDING and not _awaiting_next_lap.is_empty():
		_start_awaited_lap()
	if state != State.RECORDING:
		return
	var tick := int(frame["tick"])
	if _current_frames.is_empty():
		if _last_tick >= 0 and tick > _last_tick + 1:
			_add_event(tick, "gap", {"reason": "missing_ticks", "from_tick": _last_tick, "to_tick": tick})
			_seal_chunk(true, "gap")
	elif tick != _last_tick + 1:
		_seal_chunk(true, "gap")
		_add_event(tick, "gap", {"reason": "tick_jump", "from_tick": _last_tick, "to_tick": tick})
	var pos: Vector3 = frame["pos"]
	if _has_last_pos and not _current_frames.is_empty() and pos.distance_to(_last_pos) > TELEPORT_METERS:
		_seal_chunk(true, "reset")
		_add_event(tick, "reset", {})
	_current_frames.append(frame)
	_pending_bytes += ReplayChunkCodec.STRIDE
	if int(_recording.get("first_tick", -1)) < 0:
		_recording["first_tick"] = tick
	_recording["last_tick"] = tick
	_last_tick = tick
	_last_pos = pos
	_has_last_pos = true
	if _current_frames.size() >= CHUNK_FRAMES:
		_seal_chunk(false, "")
	if mode() == "practice":
		if _pending_bytes > MAX_PRACTICE_LAP_BYTES:
			_finish_current("interrupted", "录制过长，未保存本圈。")
		return
	_seconds_since_commit += RacerSim.STEP
	if _seconds_since_commit >= _commit_interval_s:
		_commit_pending()
	if _pending_bytes > _buffer_cap:
		# One immediate retry; if still over the cap the write path is failing.
		_commit_pending(true)
		if _pending_bytes > _buffer_cap:
			_stop_for_buffer()

func replace_sample(frame: Dictionary) -> bool:
	# Client rollback revision within the pending window (spec §6: 120 steps).
	if state != State.RECORDING:
		return false
	var tick := int(frame["tick"])
	for i in _current_frames.size():
		if int(_current_frames[i]["tick"]) == tick:
			_current_frames[i] = frame
			if tick == _last_tick:
				_last_pos = frame["pos"]
				_has_last_pos = true
			return true
	for entry in _pending_chunks:
		var frames: Array = entry["frames"]
		var old_meta: Dictionary = entry["meta"]
		if frames.is_empty():
			var first := int(old_meta["first_tick"])
			if tick < first or tick >= first + int(old_meta["frame_count"]):
				continue
			frames = ReplayChunkCodec.decode(entry["bytes"]).get("frames", [])
		for i in frames.size():
			if int(frames[i]["tick"]) == tick:
				frames[i] = frame
				# Chunk is uncommitted: refresh its encoded bytes/bbox.
				var encoded := ReplayChunkCodec.encode(frames)
				_pending_bytes += encoded.size() - (entry["bytes"] as PackedByteArray).size()
				entry["bytes"] = encoded
				entry["meta"] = _chunk_meta(frames, str(old_meta.get("gap_reason", "")),
					str(old_meta.get("lap_id", "")), int(old_meta["chunk_no"]),
					encoded.decode_u32(ReplayChunkCodec.HEADER_CRC_OFFSET))
				if tick == _last_tick:
					_last_pos = frame["pos"]
					_has_last_pos = true
				return true
	_revision_overflow = true
	return false

# ---- boundaries -------------------------------------------------------------

## anchor: {t_us, tick(float), pos, quat, vel, prog_cm, speed_kph}
## info: {completed_laps:int, last_lap_s:float, penalty_s:float, finished_at_s:float}
func on_lap_boundary(anchor: Dictionary, info: Dictionary) -> void:
	if state == State.WAITING_START:
		_begin_waiting_recording(anchor, info)
		return
	if state != State.RECORDING or mode() == "free_flight":
		return
	_add_event(int(round(float(anchor.get("tick", 0.0)))), "lap_boundary",
		{"lap_number": _timed_lap_number})
	if mode() == "practice":
		_practice_boundary(anchor, info)
	else:
		_race_boundary(anchor, info)

func _start_awaited_lap() -> void:
	var anchor: Dictionary = _awaiting_next_lap.get("anchor", {})
	var lap_number := int(_awaiting_next_lap.get("lap_number", 0))
	_awaiting_next_lap = {}
	_marked_lap = false
	_new_recording("practice_lap")
	_recording["first_lap_number"] = lap_number
	_new_lap(lap_number, false, anchor)
	state = State.RECORDING
	state_changed.emit(status_text())

func _begin_waiting_recording(anchor: Dictionary, info: Dictionary) -> void:
	stop_at_lap_end = false
	_pending_bytes = 0
	_pending_chunks.clear()
	_pending_events.clear()
	_pending_lap_upserts.clear()
	_next_chunk_no = 0
	_current_frames.clear()
	_current_lap_id = ""
	_last_tick = -1
	_has_last_pos = false
	_seconds_since_commit = 0.0
	_timed_lap_number = int(info.get("completed_laps", 0))
	_marked_lap = false
	_new_recording("practice_lap")
	_phase = "lap"
	_recording["first_lap_number"] = _timed_lap_number
	_new_lap(_timed_lap_number, _timed_lap_number == 0, anchor)
	state = State.RECORDING
	state_changed.emit(status_text())

func _practice_boundary(anchor: Dictionary, info: Dictionary) -> void:
	if _phase == "runup":
		# First formal crossing: run-up prefix seals into the start-lap recording;
		# the start lap itself continues past the anchor in the same recording.
		_seal_chunk(true, "")
		_new_lap(0, true, anchor)
		_phase = "lap"
		return
	# Completing a timed lap: close this lap's recording; the next lap's
	# recording is created lazily on its first sample so exiting exactly on
	# the line never leaves an empty recording behind.
	_seal_chunk(true, "")
	var status := "incomplete" if _marked_lap or bool(info.get("incomplete", false)) else "complete"
	_marked_lap = status == "incomplete"
	_complete_lap(anchor, info, status)
	var stop := stop_at_lap_end
	var saved := _finish_current(status, "")
	if stop or not saved:
		return
	_timed_lap_number = int(info.get("completed_laps", _timed_lap_number + 1))
	_phase = "lap"
	_awaiting_next_lap = {"anchor": anchor.duplicate(true), "lap_number": _timed_lap_number}

func _race_boundary(anchor: Dictionary, info: Dictionary) -> void:
	_seal_chunk(true, "")
	var completed := int(info.get("completed_laps", 0))
	var finished := float(info.get("finished_at_s", 0.0)) > 0.0
	if _phase == "trip" and _current_lap_id.is_empty():
		if finished:
			_finish_current("complete", "")
			return
		# A late client may first see a later official crossing.
		_timed_lap_number = completed
		_new_lap(completed, completed == 0, anchor)
		_phase = "lap"
		return
	var status := "complete" if completed == _timed_lap_number + 1 else "incomplete"
	_complete_lap(anchor, info, status)
	if finished:
		_finish_current("complete", "")
		return
	_timed_lap_number = completed
	_new_lap(_timed_lap_number, false, anchor)

func _complete_lap(anchor: Dictionary, info: Dictionary, status: String) -> void:
	if _current_lap.is_empty():
		return
	_current_lap["lap_end_us"] = int(anchor.get("t_us", 0))
	_current_lap["end_anchor"] = json_anchor(anchor)
	_current_lap["status"] = status
	var penalty_us := int(round(float(info.get("penalty_s", 0.0)) * 1000000.0))
	var last_lap_s := float(info.get("last_lap_s", 0.0))
	if last_lap_s > 0.0 and status == "complete":
		_current_lap["official_us"] = int(round(last_lap_s * 1000000.0))
		_current_lap["penalty_us"] = penalty_us
		_current_lap["raw_us"] = maxi(0, _current_lap["official_us"] - penalty_us)
	var fin := float(info.get("finished_at_s", 0.0))
	if fin > 0.0:
		_current_lap["finished_at_us"] = int(round(fin * 1000000.0))
	var idx := -1
	for i in _pending_lap_upserts.size():
		if str(_pending_lap_upserts[i].get("lap_id", "")) == str(_current_lap["lap_id"]):
			idx = i
			break
	if idx >= 0:
		_pending_lap_upserts[idx] = _current_lap.duplicate(true)
	else:
		_pending_lap_upserts.append(_current_lap.duplicate(true))
	_current_lap = {}
	_current_lap_id = ""

func finish(info: Dictionary = {}) -> void:
	# Race over / player finished or retired: tail-commit everything pending.
	_awaiting_next_lap = {}
	if state != State.RECORDING:
		_retry_pending_tail()
		return
	if mode() == "race":
		var finish_time := float(info.get("finished_at_s", 0.0))
		_seal_chunk(true, "")
		if not _current_lap.is_empty():
			var anchor := _frames_tail_anchor()
			var complete := finish_time > 0.0 and int(info.get("completed_laps", _timed_lap_number + 1)) == _timed_lap_number + 1
			if finish_time > 0.0:
				anchor["t_us"] = roundi(finish_time * 1000000.0)
				anchor["tick"] = finish_time / RacerSim.STEP
			_complete_lap(anchor, info, "complete" if complete else "incomplete")
		var finished := finish_time > 0.0 or str(info.get("status", "")) == "complete"
		_finish_current("complete" if finished else "stopped_early", "")
	else:
		_finish_current("incomplete", "")

func _frames_tail_anchor() -> Dictionary:
	if _current_frames.is_empty() and _pending_chunks.is_empty():
		return {"t_us": ReplayChunkCodec.tick_to_us(maxi(_last_tick, 0)),
			"tick": float(_last_tick), "pos": _last_pos, "speed_kph": 0.0}
	var frames: Array = _current_frames
	if frames.is_empty():
		frames = _pending_chunks.back()["frames"]
		if frames.is_empty():
			frames = ReplayChunkCodec.decode(_pending_chunks.back()["bytes"]).get("frames", [])
	var last: Dictionary = frames.back()
	return {"t_us": ReplayChunkCodec.tick_to_us(int(last["tick"])), "tick": float(last["tick"]),
		"pos": last["pos"], "quat": last["quat"], "vel": last["vel"],
		"prog_cm": int(last.get("prog_cm", ReplayChunkCodec.PROGRESS_UNKNOWN)),
		"speed_kph": 0.0}

func _finish_current(status: String, notice: String) -> bool:
	if mode() == "practice" and ((status != "complete" and not _marked_lap) or int(_recording.get("first_tick", -1)) < 0):
		_recording.clear()
		_current_lap.clear()
		_current_lap_id = ""
		_current_frames.clear()
		_pending_chunks.clear()
		_pending_lap_upserts.clear()
		_pending_events.clear()
		_pending_bytes = 0
		state = State.OFF
		stop_at_lap_end = false
		saved_notice.emit(notice if not notice.is_empty() else "本圈未完成，未保存。")
		state_changed.emit("")
		return true
	_seal_chunk(true, "")
	# Keep the whole timeline when a race recording is stopped mid-lap.
	if not _current_lap.is_empty():
		_complete_lap(_frames_tail_anchor(), {}, "incomplete")
	_recording["status"] = status
	var ok := _commit_pending(true)
	state = State.OFF
	stop_at_lap_end = false
	_current_frames.clear()
	_current_lap_id = ""
	if ok:
		if not notice.is_empty():
			saved_notice.emit(notice)
		elif status in ["complete"] or (mode() == "practice" and _marked_lap):
			saved_notice.emit(_saved_text(status))
		else:
			saved_notice.emit("录制已停止 · 已保存到 " + _clock(last_commit_us))
	else:
		saved_notice.emit("仅保存到 " + _clock(last_commit_us))
	state_changed.emit("")
	return ok

func _retry_pending_tail() -> bool:
	return last_error.is_empty() or _commit_pending(true)

func _saved_text(status: String) -> String:
	if mode() == "free_flight":
		return "已保存 1 趟" if status == "complete" else "已保存到 " + _clock(last_commit_us)
	if mode() == "practice":
		return "已保存 1 圈" if status == "complete" else "已保存未完成圈 · 可参与赛段排名"
	var complete := 0
	var incomplete := 0
	for row in store.laps_of_recording(current_recording_id()):
		match str(row.get("status", "")):
			"complete":
				complete += 1
			"incomplete":
				incomplete += 1
	if incomplete > 0:
		if complete > 0:
			return "已保存 %d 圈和 %d 段未完成轨迹" % [complete, incomplete]
		return "已保存 %d 段未完成轨迹" % incomplete
	if complete > 0:
		return "已保存 %d 圈" % complete
	return "已保存到 " + _clock(last_commit_us)

func _stop_for_buffer() -> void:
	_recording["status"] = "interrupted"
	_finish_current("interrupted", "")

# ---- chunking / commit ------------------------------------------------------

func _add_event(tick: int, kind: String, data: Dictionary) -> void:
	var id := ReplayStore.new_id("evt")
	_pending_events.append({"event_id": id,
		"recording_id": str(_recording.get("recording_id", "")),
		"tick": tick, "t_us": ReplayChunkCodec.tick_to_us(tick), "type": kind, "data": data})

func _chunk_meta(frames: Array, gap_reason: String, lap_id: String, chunk_no: int, crc: int) -> Dictionary:
	var lo := Vector3(INF, INF, INF)
	var hi := Vector3(-INF, -INF, -INF)
	var prog_lo := 0
	var prog_hi := 0
	var first := true
	for f in frames:
		var p: Vector3 = f["pos"]
		lo = lo.min(p)
		hi = hi.max(p)
		var pc := int(f.get("prog_cm", ReplayChunkCodec.PROGRESS_UNKNOWN))
		if pc != ReplayChunkCodec.PROGRESS_UNKNOWN:
			if first:
				prog_lo = pc
				prog_hi = pc
				first = false
			else:
				prog_lo = mini(prog_lo, pc)
				prog_hi = maxi(prog_hi, pc)
	return {
		"recording_id": str(_recording.get("recording_id", "")),
		"chunk_no": chunk_no,
		"first_tick": int(frames[0]["tick"]),
		"frame_count": frames.size(),
		"t0_us": ReplayChunkCodec.tick_to_us(int(frames[0]["tick"])),
		"t1_us": ReplayChunkCodec.tick_to_us(int(frames.back()["tick"])),
		"bbox_min": [lo.x, lo.y, lo.z],
		"bbox_max": [hi.x, hi.y, hi.z],
		"prog_min_cm": prog_lo,
		"prog_max_cm": prog_hi,
		"lap_id": lap_id,
		"gap_reason": gap_reason,
		"gap_before": gap_reason != "",
		"crc": crc,
	}

func _seal_chunk(force: bool, gap_reason: String) -> void:
	if _current_frames.is_empty():
		return
	var frames := _current_frames.duplicate()
	_current_frames.clear()
	var encoded := ReplayChunkCodec.encode(frames)
	if encoded.size() < ReplayChunkCodec.HEADER_BYTES + 2:
		return
	var meta := _chunk_meta(frames, gap_reason, _current_lap_id, _next_chunk_no,
		encoded.decode_u32(ReplayChunkCodec.HEADER_CRC_OFFSET))
	_pending_bytes -= frames.size() * ReplayChunkCodec.STRIDE
	_pending_bytes += encoded.size()
	_pending_chunks.append({"meta": meta, "bytes": encoded, "frames": [] if mode() == "practice" else frames})
	_next_chunk_no += 1

func _commit_pending(force := false) -> bool:
	if _pending_chunks.is_empty() and _pending_lap_upserts.is_empty() and _pending_events.is_empty() and not force:
		return true
	if _pending_chunks.is_empty() and _pending_lap_upserts.is_empty() and _pending_events.is_empty():
		# Still persist a status-only update (e.g. recording registration/finish).
		if _recording.is_empty():
			return true
	var chunks_out: Array = []
	for entry in _pending_chunks:
		chunks_out.append({"meta": entry["meta"], "bytes": entry["bytes"]})
	var batch := {"recording": _recording.duplicate(true),
		"laps": _pending_lap_upserts.duplicate(true),
		"chunks": chunks_out,
		"events": _pending_events.duplicate(true)}
	var ok := store.commit_batch(batch)
	if not ok:
		last_error = "write failed"
		return false
	# Frames are durable: drop memory copies and account the buffer.
	for entry in _pending_chunks:
		var meta: Dictionary = entry["meta"]
		_pending_bytes -= int(entry["bytes"].size())
		last_commit_us = maxi(last_commit_us, int(meta["t1_us"]))
	_pending_chunks.clear()
	_pending_lap_upserts.clear()
	_pending_events.clear()
	_seconds_since_commit = 0.0
	last_error = ""
	_recording["content_rev"] = int(_recording.get("content_rev", 0)) + 1
	if mode() == "practice":
		_last_saved_practice_id = current_recording_id()
	return true

func pending_bytes() -> int:
	return _pending_bytes

func current_recording_id() -> String:
	return str(_recording.get("recording_id", ""))

func playable_recording_id() -> String:
	return _last_saved_practice_id if mode() == "practice" else current_recording_id()
