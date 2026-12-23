extends RefCounted

const Score := preload("res://game/challenge/challenge_score.gd")
const TARGET_HALF_WIDTH := 1.50
const TARGET_HEIGHT := 0.50
const MAX_TICK_STATION_CHANGE := 8.0
const STATION_TOLERANCE := 1.5
const EVENT_EPSILON := 0.0000001
const SEPARATION_FAST := 0.35
const SEPARATION_SLOW := 0.10
const SEPARATION_SECONDS := 0.12

enum TargetState { AVAILABLE, COLLECTED, MISSED }

class Gate extends RefCounted:
	var station: float
	var offset: float
	var position: Vector3
	var forward: Vector3
	var right: Vector3
	var half_width: float
	var points := 0
	var section := 0
	var state := TargetState.AVAILABLE

	func crossing(a: Vector3, b: Vector3, height: float) -> float:
		var before := (a - position).dot(forward)
		var after := (b - position).dot(forward)
		if before > 0.0 or after < 0.0 or after <= before:
			return -1.0
		var fraction := -before / (after - before)
		var hit := a.lerp(b, fraction) - position
		return fraction if absf(hit.y) <= height else -1.0

	func contains(a: Vector3, b: Vector3, fraction: float) -> bool:
		return absf((a.lerp(b, fraction) - position).dot(right)) <= half_width

var targets: Array[Gate] = []
var result: Dictionary = {}
var reference_ms: int
var limit_seconds: int
var valid := true

var _track: RaceTrack
var _car: RacerSim.Car
var _checkpoints: Array[Gate] = []
var _next_checkpoint := 0
var _furthest := 0.0
var _last_station := 0.0
var _events: Array[Dictionary] = []
var _terminal_time := -1.0
var _terminal_reason: StringName = &""
var _latched := [false, false]
var _separated_since := [-1.0, -1.0]
var _medals := [0, 0, 0]
var _rings := 0
var _impacts := 0
var _resets := 0
var _notice := ""
var _notice_until := 0.0

func _init(track: RaceTrack, course: TrackSpec, car: RacerSim.Car) -> void:
	_track = track
	_car = car
	_last_station = car.track_s
	reference_ms = Score.reference_ms(course)
	limit_seconds = Score.limit_seconds(reference_ms)
	_checkpoints.append(_new_gate(0.0, 0.0, 0))
	for station in track.checkpoints:
		if station > 0.0 and station < track.length:
			_checkpoints.append(_new_gate(station, 0.0, 0))
	_checkpoints.append(_new_gate(track.length, 0.0, 0))
	for ring in course.challenge_rings:
		_add_target(ring.x, ring.y, Score.RING_POINTS)
	for medal in course.challenge_medals:
		_add_target(medal.x, medal.y, int(medal.z))

func _new_gate(station: float, offset: float, points: int) -> Gate:
	var gate := Gate.new()
	gate.station = station
	gate.offset = offset
	gate.points = points
	gate.forward = _track.forward_at(station)
	gate.right = gate.forward.cross(Vector3.UP)
	gate.position = _track.position_at(station) + gate.right * offset
	gate.half_width = TARGET_HALF_WIDTH if points > 0 else (_track.half_width_at(station) + maxf(
		_track.shoulder_width_at_side(station, -1), _track.shoulder_width_at_side(station, 1)))
	return gate

func _add_target(station: float, offset: float, points: int) -> void:
	if not is_finite(station) or not is_finite(offset) or station <= 0.0 or station >= _track.length:
		valid = false
		return
	var target := _new_gate(station, offset, points)
	for i in range(1, _checkpoints.size() - 1):
		if _checkpoints[i].station <= station:
			target.section = i
	targets.append(target)

func reset_station(_reset_car: RacerSim.Car) -> Vector2:
	if _next_checkpoint == 0:
		return _track.grid_position(0)
	return Vector2(minf(_checkpoints[_next_checkpoint - 1].station + 4.0, _furthest), 0.0)

func observe(kind: StringName, car: RacerSim.Car, data: Dictionary) -> void:
	if car == _car and result.is_empty():
		_events.append({"kind": kind, "data": data})

func end_step(elapsed: float) -> void:
	var station_change := 0.0
	for event in _events:
		if event["kind"] == &"motion":
			var motion: Dictionary = event["data"]
			station_change += absf(_station_delta(float(motion["to_s"]), float(motion["from_s"])))
	# The simulator emits travel up to contact, then the impact and any wreck at that time.
	# Keep processing events at the finish timestamp so a simultaneous contact still costs points.
	for event in _events:
		var data: Dictionary = event["data"]
		var cutoff := minf(float(limit_seconds), _terminal_time) if _terminal_time >= 0.0 else float(limit_seconds)
		if event["kind"] == &"motion":
			if float(data["start_time"]) <= cutoff + EVENT_EPSILON:
				_release_contacts(data)
				if station_change < MAX_TICK_STATION_CHANGE:
					_travel(data, cutoff)
			continue
		var event_time := float(data["time"])
		if event_time > cutoff + EVENT_EPSILON:
			continue
		match event["kind"]:
			&"boundary":
				_impact(int(data["side"]), float(data["impulse"]), event_time)
			&"reset":
				if data["kind"] == &"manual":
					_record_reset(event_time)
			&"wreck":
				_terminal(event_time, Score.WRECKED)
	_events.clear()
	if _terminal_time >= 0.0:
		result = snapshot(_terminal_time, _terminal_reason)
	elif elapsed + EVENT_EPSILON >= limit_seconds:
		result = snapshot(float(limit_seconds), Score.TIMEOUT)

func stop(elapsed: float) -> void:
	if result.is_empty():
		result = snapshot(elapsed, Score.STOPPED)

func snapshot(elapsed: float, reason: StringName = &"") -> Dictionary:
	var progress := Score.PROGRESS_SCALE if reason == Score.FINISHED else clampi(
		floori(_furthest / _track.length * Score.PROGRESS_SCALE), 0, Score.PROGRESS_SCALE - 1)
	return Score.evaluate(reference_ms, roundi(elapsed * 1000.0), progress,
		_medals[0], _medals[1], _medals[2], _rings, _impacts, _resets, reason)

func feedback(elapsed: float) -> String:
	return _notice if elapsed <= _notice_until else ""

func upcoming() -> String:
	if _next_checkpoint == 0:
		return ""
	var next: Gate
	var lookahead := maxf(24.0, _car.velocity.length() * 2.25)
	for target in targets:
		var distance := target.station - _car.track_s
		if target.state != TargetState.AVAILABLE or distance < 0.0 or distance > lookahead:
			continue
		if next == null or target.station < next.station:
			next = target
	if next == null:
		return ""
	var lane := "左侧" if next.offset < -1.0 else ("右侧" if next.offset > 1.0 else "中间")
	return "前方 %d m  %s · %s" % [ceili(next.station - _car.track_s), _target_name(next.points), lane]

func _message(text: String, at: float) -> void:
	_notice = text
	_notice_until = at + 1.60

func _terminal(at: float, reason: StringName) -> void:
	if _terminal_time < 0.0 or at < _terminal_time - EVENT_EPSILON or (
			absf(at - _terminal_time) <= EVENT_EPSILON and reason == Score.FINISHED):
		_terminal_time = at
		_terminal_reason = reason

func _station_delta(station: float, previous: float) -> float:
	return wrapf(station - previous, -_track.length * 0.5, _track.length * 0.5)

func _travel(data: Dictionary, cutoff: float) -> void:
	if _next_checkpoint == _checkpoints.size():
		return
	var from_station := float(data["from_s"])
	# A projection jump recovers only when the trajectory returns to the last witnessed station.
	if absf(_station_delta(from_station, _last_station)) > STATION_TOLERANCE:
		return
	var from_time := float(data["start_time"])
	var full_end := float(data["end_time"])
	var end_time := minf(full_end, cutoff)
	if end_time <= from_time:
		return
	var portion := clampf(inverse_lerp(from_time, full_end, end_time), 0.0, 1.0)
	var advance := _station_delta(float(data["to_s"]), from_station) * portion
	_last_station = fposmod(from_station + advance, _track.length)
	if advance <= 0.0:
		return

	var expected := _checkpoints[_next_checkpoint]
	var previous := _checkpoints[maxi(0, _next_checkpoint - 1)].station
	var section_center := (expected.station + previous) * 0.5
	var along_start := section_center + _station_delta(from_station, section_center)
	var along_end := along_start + advance
	if along_end < previous - STATION_TOLERANCE or along_start > expected.station + STATION_TOLERANCE:
		return
	var origin: Vector3 = data["from"]
	var raw_end: Vector3 = data["to"]
	var destination := origin.lerp(raw_end, portion)
	var facing: Vector3 = data["forward"]
	var crossings: Array[Vector2] = []
	if absf(expected.station - along_end) <= advance + STATION_TOLERANCE:
		var fraction := expected.crossing(origin, destination, 1.30)
		if fraction >= 0.0 and expected.contains(origin, destination, fraction):
			crossings.append(Vector2(fraction, -1))
	for i in targets.size():
		var target := targets[i]
		if (target.state != TargetState.AVAILABLE or target.station < along_start - STATION_TOLERANCE
				or target.station > along_end + STATION_TOLERANCE):
			continue
		var fraction := target.crossing(origin, destination, TARGET_HEIGHT)
		if fraction >= 0.0:
			crossings.append(Vector2(fraction, i))
	crossings.sort_custom(func(a: Vector2, b: Vector2) -> bool:
		return a.y < b.y if a.x == b.x else a.x < b.x)
	for crossing in crossings:
		var index := int(crossing.y)
		var at := lerpf(from_time, end_time, crossing.x)
		if index < 0:
			_furthest = maxf(_furthest, expected.station)
			_next_checkpoint += 1
			if _next_checkpoint == _checkpoints.size():
				_terminal(at, Score.FINISHED)
				return
			continue
		var target := targets[index]
		if _next_checkpoint == 0 or target.section != _next_checkpoint - 1:
			continue
		if facing.dot(target.forward) > 0.0 and target.contains(origin, destination, crossing.x):
			_collect(target, at)
		else:
			target.state = TargetState.MISSED
	if _next_checkpoint > 0:
		_furthest = maxf(_furthest, minf(along_end, _checkpoints[_next_checkpoint].station - 0.001))
		for target in targets:
			if target.state == TargetState.AVAILABLE and target.station + STATION_TOLERANCE < _furthest:
				target.state = TargetState.MISSED

func _collect(target: Gate, at: float) -> void:
	target.state = TargetState.COLLECTED
	match target.points:
		10:
			_medals[0] += 1
		20:
			_medals[1] += 1
		45:
			_medals[2] += 1
		Score.RING_POINTS:
			_rings += 1
	_message("%s +%d" % [_target_name(target.points), target.points], at)

static func _target_name(points: int) -> String:
	match points:
		10: return "铜牌"
		20: return "银牌"
		45: return "金牌"
	return "技巧环"

func _release_contacts(data: Dictionary) -> void:
	var at := float(data["end_time"])
	for i in 2:
		var gap := float(data["left_clearance"] if i == 0 else data["right_clearance"])
		if gap < SEPARATION_SLOW:
			_separated_since[i] = -1.0
		elif _separated_since[i] < 0.0:
			_separated_since[i] = at
		var separated_long_enough: bool = (_separated_since[i] >= 0.0
			and at - _separated_since[i] + EVENT_EPSILON >= SEPARATION_SECONDS)
		if gap >= SEPARATION_FAST or separated_long_enough:
			_latched[i] = false

func _impact(side: int, impulse: float, at: float) -> void:
	var index := 0 if side < 0 else 1
	_separated_since[index] = -1.0
	if _latched[index] or impulse / _car.spec.mass_kg <= RacerSim.DAMAGE_SPEED_THRESHOLD:
		return
	_latched[index] = true
	_impacts += 1
	_message("碰撞 −40", at)

func _record_reset(at: float) -> void:
	_resets += 1
	_last_station = _car.track_s
	_latched = [false, false]
	_separated_since = [-1.0, -1.0]
	_message("复位 +1.00 秒", at)
