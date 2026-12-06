class_name RaceAI
extends RefCounted
## A host-side driver that sends the same inputs as a player.

const TOP_SPEED := [35.5, 52.0, 60.0] # m/s
const CORNER_ACCELERATION := [10.5, 16.0, 21.5] # m/s²
const PLANNING_BRAKE := [7.8, 10.0, 11.0] # m/s²
const PASSING_LANES := [-2.7, 0.0, 2.7]
const CAR_CLEARANCE := 2.28

var difficulty: int
var _preferred_lane: float
var _lane_goal: float
var _lane: float
var _next_lane_choice := 0.0
var _next_speed_plan := 0.0
var _corner_speed := 40.0
var _open_straight := false
var _stalled_since := -1.0
var _reset_token := 0


func _init(level: int = 1, slot: int = 0) -> void:
	difficulty = clampi(level, 0, 2)
	_preferred_lane = -2.0 if slot % 2 == 0 else 2.0
	_lane_goal = _preferred_lane
	_lane = _preferred_lane


func command(track: TwilightTrack, car: RacerSim.Car, cars: Dictionary, elapsed: float) -> Array:
	if car.retired or car.finished_at > 0.0:
		return RacerSim.neutral(true, _reset_token)

	var speed := car.velocity.length()
	if elapsed >= _next_speed_plan:
		_plan_speed(track, car.track_s, car.spec)
		_next_speed_plan = elapsed + 0.075
	if elapsed >= _next_lane_choice:
		_choose_lane(track, car, cars, speed)
		_next_lane_choice = elapsed + 0.17

	var sight := 5.6 + speed * 0.24
	var lane_limit := track.half_width_at(car.track_s + sight) - 1.5
	_lane = move_toward(_lane, clampf(_lane_goal, -lane_limit, lane_limit), 2.65 * RacerSim.STEP)
	var aim_right := track.forward_at(car.track_s + sight).cross(Vector3.UP)
	var aim := track.position_at(car.track_s + sight) + aim_right * _lane
	var heading := RacerSim.forward(car.yaw)
	var right := heading.cross(Vector3.UP)
	var delta := aim - car.position
	var angle := atan2(delta.dot(right), delta.dot(heading))
	if speed > 4.0:
		angle -= atan2(car.velocity.dot(right), car.velocity.dot(heading)) * 0.63
	var curve := 2.0 * sin(clampf(angle, -PI * 0.5, PI * 0.5)) / sight
	var speed_fraction := clampf(speed / car.spec.top_speed, 0.0, 1.0)
	var steer_limit := car.spec.steer_lock * lerpf(1.0, 0.20, pow(speed_fraction, 0.78))
	var steer := clampf(atan(curve * car.spec.wheelbase / 0.87) / steer_limit, -1.0, 1.0)

	var target_speed := _traffic_speed(track, car, cars)
	var foot_brake := speed > target_speed + 0.23
	var gas := speed < target_speed - 0.02
	var nitro := difficulty == 2 and _open_straight and speed > 25.0 		and target_speed >= _corner_speed - 0.1 and car.nitro > 0.06 and absf(steer) < 0.10

	if speed < 1.45 and gas and elapsed > 3.0:
		if _stalled_since < 0.0:
			_stalled_since = elapsed
		elif elapsed - _stalled_since > 4.0:
			_reset_token += 1
			_stalled_since = -1.0
	else:
		_stalled_since = -1.0
	return [steer, gas, foot_brake, false, nitro, true, _reset_token, false]


func _plan_speed(track: TwilightTrack, distance: float, spec: CarSpec) -> void:
	var top := minf(TOP_SPEED[difficulty], spec.top_speed)
	_corner_speed = top
	_open_straight = true
	for look in range(4, 125, 4):
		var sample := distance + float(look)
		var before := track.forward_at(sample - 5.0)
		var after := track.forward_at(sample + 5.0)
		var curvature := absf(before.signed_angle_to(after, Vector3.UP)) / 10.0
		var local_speed := sqrt(CORNER_ACCELERATION[difficulty] / maxf(curvature, 0.001))
		var brake_distance := float(maxi(0, look - 7))
		var approach_speed := sqrt(local_speed * local_speed + 2.0 * PLANNING_BRAKE[difficulty] * brake_distance)
		_corner_speed = minf(_corner_speed, approach_speed)
		if look < 96 and curvature > 0.0045:
			_open_straight = false


func _choose_lane(track: TwilightTrack, car: RacerSim.Car, cars: Dictionary, speed: float) -> void:
	var before := track.forward_at(car.track_s + 3.0)
	var after := track.forward_at(car.track_s + 24.0)
	var inside := clampf(-before.cross(after).y * 4.2, -1.65, 1.65)
	var clear_lane := clampf(_preferred_lane * 0.56 + inside, -2.35, 2.35)
	var look := maxf(25.0, speed * 1.10)
	var best_cost := INF
	var best_lane := _lane_goal
	var opponents := cars.values()
	for candidate in [clear_lane, PASSING_LANES[0], PASSING_LANES[1], PASSING_LANES[2]]:
		var cost := absf(candidate - clear_lane) * 0.31 + absf(candidate - _lane_goal) * 0.23
		for other: RacerSim.Car in opponents:
			if other == car or other.retired or other.finished_at > 0.0:
				continue
			var separation := _gap(track, car, other)
			if separation < -6.0 or separation > look:
				continue
			var clearance := absf(candidate - other.lateral)
			if clearance < CAR_CLEARANCE:
				var proximity := 1.0 - clampf(maxf(separation, 0.0) / look, 0.0, 1.0)
				var closing := clampf((speed - other.velocity.length()) / 12.0, 0.0, 1.0)
				cost += (1.0 - clearance / CAR_CLEARANCE) * (4.0 + closing * 7.0) * proximity
		if cost < best_cost:
			best_cost = cost
			best_lane = candidate
	_lane_goal = best_lane


func _traffic_speed(track: TwilightTrack, car: RacerSim.Car, cars: Dictionary) -> float:
	var target_speed := _corner_speed
	for other: RacerSim.Car in cars.values():
		if other == car or other.retired or other.finished_at > 0.0:
			continue
		var separation := _gap(track, car, other)
		if separation <= 0.0 or separation > 60.0:
			continue
		var clearance := minf(absf(car.lateral - other.lateral), absf(_lane - other.lateral))
		if clearance < CAR_CLEARANCE:
			var other_speed := other.velocity.dot(track.forward_at(other.track_s))
			var usable_gap := maxf(0.0, separation - 5.1)
			target_speed = minf(target_speed, maxf(2.2, other_speed + usable_gap * 1.25))
	return target_speed


func _gap(track: TwilightTrack, car: RacerSim.Car, other: RacerSim.Car) -> float:
	return wrapf(other.track_s - car.track_s, -track.length * 0.5, track.length * 0.5)
