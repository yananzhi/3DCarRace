class_name RaceAI
extends RefCounted
## A host-side driver that sends the same inputs as a player.

enum Level { EASY, STANDARD, EXPERT, PROFESSIONAL, WORLD_RECORD }
const LEVEL_NAMES := ["轻松", "标准", "高手", "职业选手", "世界纪录选手"]
const TOP_SPEED := [35.5, 52.0, 67.7, 77.1, 84.0] # m/s
const CORNER_ACCELERATION := [10.5, 16.0, 61.0, 84.0, 113.0] # m/s²
const PLANNING_BRAKE := [7.8, 10.0, 15.2, 15.2, 15.2] # m/s²
const RECORDED_CORNER_MARGIN := 1.35
const RECORDED_BOOST_STEER_LIMIT := 0.62
const PASSING_LANES := [-2.7, 0.0, 2.7]
const FAST_PASSING_LANES := [-4.8, -2.7, 0.0, 2.7, 4.8]
const CAR_CLEARANCE := 2.28
const AILapHistory := preload("res://game/ai_lap_history.gd")

var difficulty: int
var _playback: AILapHistory.Playback
var _preferred_lane: float
var _lane_goal: float
var _lane: float
var _next_lane_choice := 0.0
var _next_speed_plan := 0.0
var _corner_speed := 40.0
var _open_straight := false
var _stalled_since := -1.0
var _reset_token := 0
var _last_drift_s := -1.0
var _drift_until := 0.0


static func clamp_level(level: int) -> int:
	return clampi(level, Level.EASY, Level.WORLD_RECORD)


func _init(level: int = Level.STANDARD, slot: int = 0, playback: AILapHistory.Playback = null) -> void:
	difficulty = clamp_level(level)
	_playback = playback
	_preferred_lane = -2.0 if slot % 2 == 0 else 2.0
	_lane_goal = _preferred_lane
	_lane = _preferred_lane


func command(track: RaceTrack, car: RacerSim.Car, cars: Dictionary, elapsed: float) -> Array:
	if car.retired or car.finished_at > 0.0 or car.wrecked():
		_stalled_since = -1.0
		return RacerSim.neutral(true, _reset_token)

	var speed := car.velocity.length()
	var following_record := _playback != null and car.started_lap
	var tuning := Level.WORLD_RECORD if following_record else difficulty
	var fast := tuning >= Level.EXPERT
	var speed_limit := car.speed_limit()
	var pace_limit := minf(TOP_SPEED[tuning], speed_limit)
	if following_record:
		pace_limit = speed_limit
		if car.nitro > RacerSim.NITRO_MIN and not car.dirt:
			pace_limit += car.spec.nitro_extra_speed * car.power_factor()
	if elapsed >= _next_speed_plan:
		_plan_speed(track, car.track_s, pace_limit, tuning, following_record)
		_next_speed_plan = elapsed + 0.075
	var sight := 4.5 + speed * 0.25 if fast else 5.6 + speed * 0.24
	if elapsed >= _next_lane_choice:
		_choose_lane(track, car, cars, speed, fast, sight, following_record)
		_next_lane_choice = elapsed + 0.17

	# Stay in reach of a private bottle even when overtaking or following a recorded line.
	if not track.nitro_gates.is_empty() and car.next_gate < track.checkpoints.size():
		var gate := track.checkpoints[car.next_gate]
		if gate in track.nitro_gates and gate - car.track_s < 145.0:
			_lane_goal = clampf(_lane_goal, -2.7, 2.7)
	var lane_limit := maxf(0.0, track.half_width_at(car.track_s + sight) - maxf(1.5, car.spec.collision_half_size.x))
	_lane = move_toward(_lane, clampf(_lane_goal, -lane_limit, lane_limit), (3.5 if fast else 2.65) * RacerSim.STEP)
	var aim_right := track.forward_at(car.track_s + sight).cross(Vector3.UP)
	var aim := track.position_at(car.track_s + sight) + aim_right * _lane
	var heading := RacerSim.forward(car.yaw)
	var right := heading.cross(Vector3.UP)
	var delta := aim - car.position
	var angle := atan2(delta.dot(right), delta.dot(heading))
	if speed > 4.0:
		var follow_velocity := lerpf(0.82, 1.0, car.slide_amount) if fast else 0.63
		angle -= atan2(car.velocity.dot(right), car.velocity.dot(heading)) * follow_velocity
	var curve := 2.0 * sin(clampf(angle, -PI * 0.5, PI * 0.5)) / sight
	curve /= lerpf(1.0, RacerSim.DRIFT_TURN_SCALE, car.slide_amount)
	var steer_limit := car.steering_limit(speed)
	var steer := clampf(atan(curve * car.spec.wheelbase / 0.87) / steer_limit, -1.0, 1.0)

	var target_speed := _traffic_speed(track, car, cars, fast, pace_limit)
	if following_record:
		var distance := car.progress - car.laps * track.length
		target_speed = minf(target_speed, _playback.speed_at(distance, elapsed, car.lap_started_at))
	if car.overdriven() and car.engine_heat >= RacerSim.DERATE_HEAT:
		target_speed = minf(target_speed, car.spec.top_speed * 0.84)
	var foot_brake := speed > target_speed + (0.32 if fast else 0.23)
	if following_record and car.velocity.dot(heading) <= 0.7:
		foot_brake = false
	var gas := speed < target_speed - 0.02 or (fast and target_speed == speed_limit and not foot_brake)
	var nitro := fast and car.laps == 0 and car.progress < 150.0 and _open_straight and speed > 21.0 \
		and speed < target_speed - 6.0 and car.nitro > 0.06 and absf(steer) < 0.12
	var tap_brake := false
	if following_record:
		# The pace already accounts for traffic and braking ahead. Boost can sustain
		# recorded speeds through gentle bends and near the car's normal speed limit.
		nitro = speed < target_speed - 0.02 and not foot_brake and not car.dirt \
			and car.nitro > RacerSim.NITRO_MIN and absf(steer) < RECORDED_BOOST_STEER_LIMIT
	elif fast and car.drift_hold > 0.0:
		if elapsed >= _drift_until or foot_brake:
			nitro = not foot_brake and car.nitro > RacerSim.NITRO_MIN
			if not nitro and not foot_brake:
				steer = 0.0
		else:
			nitro = false
	elif fast and not foot_brake and not nitro and target_speed >= _corner_speed - 0.1 \
		and _can_drift(track, car, speed, steer):
		tap_brake = true
		_last_drift_s = car.track_s
		_drift_until = elapsed + 0.80

	if speed < 1.45 and gas and elapsed > 3.0:
		if _stalled_since < 0.0:
			_stalled_since = elapsed
		elif elapsed - _stalled_since > 4.0:
			_reset_token += 1
			_stalled_since = -1.0
	else:
		_stalled_since = -1.0
	return [steer, gas, foot_brake, false, nitro, true, _reset_token, tap_brake]


func _can_drift(track: RaceTrack, car: RacerSim.Car, speed: float, steer: float) -> bool:
	if car.dirt or car.slide_amount > 0.0 or speed < 25.0 or absf(steer) < 0.10 \
		or absf(car.lateral - _lane) > 1.4 or car.impact_strength > 0.08:
		return false
	if _corner_speed < minf(TOP_SPEED[difficulty], car.speed_limit()) - 1.0:
		return false
	if _last_drift_s >= 0.0 and fposmod(car.track_s - _last_drift_s, track.length) < 290.0:
		return false
	var entry := track.forward_at(car.track_s)
	var middle := track.forward_at(car.track_s + speed * 0.34)
	var exit := track.forward_at(car.track_s + speed * 0.94)
	var entry_turn := -entry.signed_angle_to(middle, Vector3.UP) / 0.34
	var exit_turn := -middle.signed_angle_to(exit, Vector3.UP) / 0.60
	# Use the brakes to initiate a slide only if the road keeps bending the same way.
	return signf(steer) * entry_turn > 0.24 and signf(steer) * exit_turn > 0.15 \
		and absf(entry_turn) < 0.95 and absf(exit_turn) < 1.0


func _plan_speed(track: RaceTrack, distance: float, pace_limit: float, tuning: int, following_record: bool) -> void:
	var corner_acceleration: float = CORNER_ACCELERATION[tuning]
	if following_record:
		corner_acceleration *= RECORDED_CORNER_MARGIN
	var fast := tuning >= Level.EXPERT
	_corner_speed = pace_limit
	_open_straight = true
	for look in range(0 if fast else 4, 165 if fast else 125, 4):
		var sample := distance + float(look)
		var before := track.forward_at(sample - 5.0)
		var after := track.forward_at(sample + 5.0)
		var curvature := absf(before.signed_angle_to(after, Vector3.UP)) / 10.0
		var local_speed := sqrt(corner_acceleration / maxf(curvature, 0.001))
		var brake_distance := float(maxi(0, look - (6 if fast else 7)))
		var approach_speed := sqrt(local_speed * local_speed + 2.0 * PLANNING_BRAKE[tuning] * brake_distance)
		_corner_speed = minf(_corner_speed, approach_speed)
		if look < 76 and curvature > 0.0045:
			_open_straight = false


func _choose_lane(track: RaceTrack, car: RacerSim.Car, cars: Dictionary, speed: float,
		fast: bool, sight: float, following_record: bool) -> void:
	var before := track.forward_at(car.track_s + 3.0)
	var after := track.forward_at(car.track_s + 24.0)
	var inside := clampf(-before.cross(after).y * (2.2 if fast else 4.2), -1.65, 1.65)
	var clear_lane := clampf(_preferred_lane * (0.15 if fast else 0.56) + inside, -2.35, 2.35)
	if following_record:
		var lane_limit := maxf(0.0, track.half_width_at(car.track_s + sight) - maxf(1.5, car.spec.collision_half_size.x))
		clear_lane = clampf(_playback.lane_at(car.track_s + sight), -lane_limit, lane_limit)
	var look := maxf(25.0, speed * (1.70 if fast else 1.10))
	var best_cost := INF
	var best_lane := _lane_goal
	var opponents := cars.values()
	var lanes := FAST_PASSING_LANES if fast else PASSING_LANES
	for candidate in [clear_lane] + lanes:
		var cost := absf(candidate - clear_lane) * 0.31 + absf(candidate - _lane_goal) * 0.23
		for other: RacerSim.Car in opponents:
			if other == car or other.retired or other.wrecked() or other.away_from_road():
				continue
			var separation := _gap(track, car, other)
			if separation < -6.0 or separation > look:
				continue
			var clearance := absf(candidate - other.lateral)
			var required_clearance := _clearance(car, other)
			if clearance < required_clearance:
				var proximity := 1.0 - clampf(maxf(separation, 0.0) / look, 0.0, 1.0)
				var closing := clampf((speed - other.velocity.length()) / 12.0, 0.0, 1.0)
				cost += (1.0 - clearance / required_clearance) * (4.0 + closing * 7.0) * proximity
		if cost < best_cost:
			best_cost = cost
			best_lane = candidate
	_lane_goal = best_lane


func _traffic_speed(track: RaceTrack, car: RacerSim.Car, cars: Dictionary, fast: bool, pace_limit: float) -> float:
	var target_speed := minf(_corner_speed, pace_limit)
	var look := 120.0 if fast else 60.0
	for other: RacerSim.Car in cars.values():
		if other == car or other.retired or other.wrecked() or other.away_from_road():
			continue
		var separation := _gap(track, car, other)
		if separation <= 0.0 or separation > look:
			continue
		var clearance := minf(absf(car.lateral - other.lateral), absf(_lane - other.lateral))
		if clearance < _clearance(car, other):
			var other_speed := other.velocity.dot(track.forward_at(other.track_s))
			var vehicle_gap := car.spec.collision_half_size.y + other.spec.collision_half_size.y + 0.65
			var usable_gap := maxf(0.0, separation - maxf(5.1, vehicle_gap))
			target_speed = minf(target_speed, maxf(2.2, other_speed + usable_gap * 1.25))
	return target_speed


func _clearance(car: RacerSim.Car, other: RacerSim.Car) -> float:
	return maxf(CAR_CLEARANCE, car.spec.collision_half_size.x + other.spec.collision_half_size.x + 0.40)


func _gap(track: RaceTrack, car: RacerSim.Car, other: RacerSim.Car) -> float:
	return wrapf(other.track_s - car.track_s, -track.length * 0.5, track.length * 0.5)
