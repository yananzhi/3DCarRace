class_name RacerSim
extends RefCounted

const STEP := 1.0 / 60.0
const MAX_REVERSE := 7.5
const INPUT_SIZE := 8
const NITRO_MIN := 0.01
const DRIFT_MIN := 55.0 / 3.6
const RESPAWN_PENALTY := 1.0

class Car extends RefCounted:
	var spec: CarSpec
	var position := Vector3.ZERO
	var velocity := Vector3.ZERO
	var yaw := 0.0
	var turn := 0.0
	var wheel_speed := 0.0
	var nitro := 0.32
	var drifting := false
	var boost := false
	var brake := false
	var lamps := true
	var dirt := false
	var wrong_way := false
	var track_s := 0.0
	var lateral := 0.0
	var progress := 0.0
	var laps := 0
	var started_lap := false
	var next_gate := 0
	var safe_s := -5.0
	var safe_lane := 0.0
	var lap_started_at := 0.0
	var last_lap := 0.0
	var best_lap := 0.0
	var finished_at := 0.0
	var retired := false
	var reset_seen := 0
	var reset_until := 0.0
	var penalty := 0.0

	func serialize() -> Array:
		var flags := (1 if drifting else 0) | (2 if boost else 0) | (4 if brake else 0) \
			| (8 if lamps else 0) | (16 if dirt else 0) | (32 if wrong_way else 0) \
			| (64 if retired else 0) | (128 if started_lap else 0)
		return [position, velocity, yaw, turn, wheel_speed, nitro, flags, track_s, lateral,
			progress, laps, next_gate, safe_s, safe_lane, lap_started_at, last_lap, best_lap,
			finished_at, reset_seen, reset_until, penalty]

	func apply_snapshot(data: Array) -> void:
		position = data[0]
		velocity = data[1]
		yaw = data[2]
		turn = data[3]
		wheel_speed = data[4]
		nitro = data[5]
		var flags: int = data[6]
		drifting = bool(flags & 1)
		boost = bool(flags & 2)
		brake = bool(flags & 4)
		lamps = bool(flags & 8)
		dirt = bool(flags & 16)
		wrong_way = bool(flags & 32)
		retired = bool(flags & 64)
		started_lap = bool(flags & 128)
		track_s = data[7]
		lateral = data[8]
		progress = data[9]
		laps = data[10]
		next_gate = data[11]
		safe_s = data[12]
		safe_lane = data[13]
		lap_started_at = data[14]
		last_lap = data[15]
		best_lap = data[16]
		finished_at = data[17]
		reset_seen = data[18]
		reset_until = data[19]
		penalty = data[20]

var track: TwilightTrack
var target_laps := 3

func _init(course: TwilightTrack = null, lap_count := 3) -> void:
	track = course
	target_laps = lap_count

# Input order: steering, gas, brake/reverse, handbrake, boost, lamps, reset, service brake.
static func neutral(lamps := true, reset_token := 0) -> Array:
	return [0.0, false, false, false, false, lamps, reset_token, false]

static func forward(yaw: float) -> Vector3:
	return Vector3(-sin(yaw), 0.0, -cos(yaw))

static func top_speed_kph(spec: CarSpec) -> int:
	return roundi(spec.top_speed * 3.6)

static func bench_acceleration(spec: CarSpec) -> float:
	var speed := 0.0
	for i in range(3600):
		speed = minf(speed + _gas_acceleration(spec, speed) * STEP, spec.top_speed)
		if speed >= 100.0 / 3.6:
			return (i + 1) * STEP
	return 0.0

static func _gas_acceleration(spec: CarSpec, speed: float) -> float:
	var fraction := clampf(speed / spec.top_speed, 0.0, 1.0)
	return spec.acceleration * (1.0 - 0.68 * pow(fraction, 1.3)) - 0.45 - 0.00045 * speed * speed

func spawn(spec: CarSpec, slot: int) -> Car:
	var car := Car.new()
	car.spec = spec
	var start := track.grid_position(slot)
	_place(car, start.x, start.y)
	car.safe_s = start.x
	car.safe_lane = start.y
	car.progress = start.x
	return car

func _place(car: Car, distance: float, lane: float) -> void:
	var tangent := track.forward_at(distance)
	car.position = track.position_at(distance) + tangent.cross(Vector3.UP) * lane
	car.yaw = atan2(-tangent.x, -tangent.z)
	car.velocity = Vector3.ZERO
	car.wheel_speed = 0.0
	car.track_s = fposmod(distance, track.length)
	car.lateral = lane
	car.turn = 0.0
	car.drifting = false
	car.dirt = false
	car.boost = false
	car.brake = false
	car.wrong_way = false

func step(car: Car, command: Array, elapsed: float, count_gates := true) -> void:
	car.lamps = command[5]
	if car.retired or car.finished_at > 0.0:
		car.velocity = car.velocity.move_toward(Vector3.ZERO, 8.0 * STEP)
		var coast := track.forward_at(car.track_s)
		car.velocity = car.velocity.lerp(coast * car.velocity.length(), 0.08)
		if car.velocity.length_squared() > 1.0:
			car.yaw = lerp_angle(car.yaw, atan2(-coast.x, -coast.z), 0.06)
		car.position += car.velocity * STEP
		car.wheel_speed = car.velocity.dot(forward(car.yaw))
		car.boost = false
		car.drifting = false
		car.brake = true
		if not car.retired:
			_keep_on_course(car)
		return
	var reset_token: int = command[6]
	if reset_token > car.reset_seen:
		car.reset_seen = reset_token
		if elapsed >= car.reset_until:
			_place(car, car.safe_s, car.safe_lane)
			car.reset_until = elapsed + 1.2
			car.penalty += RESPAWN_PENALTY
			return

	var spec := car.spec
	var old_s := car.track_s
	var speed := car.velocity.length()
	var steer := clampf(float(command[0]), -1.0, 1.0)
	var gas: bool = command[1]
	var reverse_brake: bool = command[2]
	var hand: bool = command[3]
	var service_brake: bool = command[7]
	var foot_brake := reverse_brake or service_brake
	var was_drifting := car.drifting

	var facing := forward(car.yaw)
	var lateral_axis := facing.cross(Vector3.UP)
	var longitudinal := car.velocity.dot(facing)
	var side_speed := car.velocity.dot(lateral_axis)
	car.dirt = absf(car.lateral) > track.half_width_at(old_s) - 0.25
	car.drifting = (hand or service_brake) and not car.dirt \
		and longitudinal > (DRIFT_MIN - (3.0 if was_drifting else 0.0)) \
		and absf(steer) > (0.06 if was_drifting else 0.18)
	var brake_drift := service_brake and car.drifting and not reverse_brake and not hand
	var speed_factor := clampf(speed / spec.top_speed, 0.0, 1.0)
	var steering_limit := spec.steer_lock * lerpf(1.0, 0.20, pow(speed_factor, 0.78))
	var response := 3.8 if not car.drifting else 5.6
	car.turn = move_toward(car.turn, steer * steering_limit, response * STEP)
	var yaw_rate := longitudinal * tan(car.turn) / spec.wheelbase
	yaw_rate = clampf(yaw_rate * (1.20 if car.drifting else 0.87), -2.15, 2.15)
	car.yaw = wrapf(car.yaw - yaw_rate * STEP, -PI, PI)

	car.brake = service_brake or (reverse_brake and longitudinal > 0.7) or hand
	car.boost = bool(command[4]) and longitudinal >= -0.3 and not foot_brake and not car.dirt and car.nitro > NITRO_MIN
	var slip := absf(side_speed) / maxf(speed, 1.0)
	if car.boost:
		car.nitro = maxf(0.0, car.nitro - STEP / spec.nitro_seconds)
	elif car.drifting and slip > 0.13 and longitudinal > DRIFT_MIN - 4.0:
		car.nitro = minf(1.0, car.nitro + (0.14 + minf(slip, 0.6) * 0.23) * STEP)

	var force := 0.0
	if service_brake:
		var braking := spec.braking * (0.68 if brake_drift else 1.0)
		longitudinal = move_toward(longitudinal, 0.0, braking * STEP)
	elif reverse_brake:
		if longitudinal > 0.7:
			longitudinal = move_toward(longitudinal, 0.0, spec.braking * STEP)
		elif not gas:
			force = -5.1
	elif gas:
		force = _gas_acceleration(spec, maxf(0.0, longitudinal))
	else:
		longitudinal = move_toward(longitudinal, 0.0, (1.22 + speed * speed * 0.0007) * STEP)
	if hand and not foot_brake:
		force -= 1.4 if car.drifting else 3.0
	if car.dirt:
		longitudinal = move_toward(longitudinal, 0.0, (4.0 + speed * 0.24) * STEP)
	if car.boost:
		force += spec.nitro_force
	var limit := spec.top_speed + (spec.nitro_extra_speed if car.boost else 0.0)
	if longitudinal > limit:
		longitudinal = move_toward(longitudinal, limit, 10.0 * STEP)
	else:
		longitudinal = clampf(longitudinal + force * STEP, -MAX_REVERSE, limit)

	var grip := spec.slide_grip if car.drifting else spec.grip
	if brake_drift:
		grip = lerpf(grip, spec.grip, 0.09)
	if car.dirt:
		grip *= 0.6
	side_speed *= exp(-grip * STEP)
	side_speed = clampf(side_speed, -maxf(2.0, absf(longitudinal) * 0.78), maxf(2.0, absf(longitudinal) * 0.78))
	car.velocity = facing * longitudinal + lateral_axis * side_speed
	car.position += car.velocity * STEP
	car.wheel_speed = longitudinal
	_keep_on_course(car)
	car.wrong_way = car.velocity.dot(track.forward_at(car.track_s)) < -5.0
	if count_gates:
		_update_progress(car, old_s, elapsed)

func _keep_on_course(car: Car) -> void:
	var projection := track.project(car.position, car.track_s)
	car.track_s = projection.x
	car.lateral = projection.y
	var boundary := track.half_width_at(car.track_s) + track.shoulder_width_at(car.track_s) - 0.85
	if absf(car.lateral) > boundary:
		var tangent := track.forward_at(car.track_s)
		var outside := tangent.cross(Vector3.UP) * signf(car.lateral)
		car.position -= outside * (absf(car.lateral) - boundary)
		var outward_speed := car.velocity.dot(outside)
		if outward_speed > 0.0:
			car.velocity -= outside * outward_speed * 1.12
			car.velocity *= 0.88
		car.lateral = clampf(car.lateral, -boundary, boundary)

func _update_progress(car: Car, previous: float, elapsed: float) -> void:
	var checkpoints := track.checkpoints
	var gate_s := 0.0
	if car.started_lap and car.next_gate < checkpoints.size():
		gate_s = checkpoints[car.next_gate]
	var advance := wrapf(car.track_s - previous, -track.length * 0.5, track.length * 0.5)
	var to_gate := fposmod(gate_s - previous, track.length)
	if advance > 0.0 and advance < 8.0 and to_gate <= advance \
		and car.velocity.dot(track.forward_at(gate_s)) > 0.0:
		var crossed_at := maxf(0.0001, elapsed - STEP * (1.0 - to_gate / advance))
		if gate_s > 0.0:
			car.next_gate += 1
			car.safe_s = gate_s + 4.0
		else:
			if car.started_lap:
				car.laps += 1
				car.last_lap = crossed_at - car.lap_started_at + car.penalty
				if car.best_lap == 0.0 or car.last_lap < car.best_lap:
					car.best_lap = car.last_lap
				if target_laps > 0 and car.laps >= target_laps:
					car.finished_at = crossed_at
			car.started_lap = true
			car.lap_started_at = crossed_at
			car.penalty = 0.0
			car.next_gate = 0
			car.safe_s = 4.0
		car.safe_lane = 0.0
	if not car.started_lap:
		car.progress = minf(0.0, wrapf(car.track_s, -track.length * 0.5, track.length * 0.5))
		return
	var previous_gate := checkpoints[car.next_gate - 1] if car.next_gate > 0 else 0.0
	var next_gate := checkpoints[car.next_gate] if car.next_gate < checkpoints.size() else track.length
	var actual_s := car.track_s
	if next_gate == track.length and actual_s < 30.0:
		actual_s += track.length
	if previous_gate == 0.0 and actual_s > track.length - 30.0:
		actual_s -= track.length
	car.progress = car.laps * track.length + clampf(actual_s, previous_gate, next_gate - 0.001)

func resolve_contacts(cars: Dictionary) -> void:
	var active := cars.values()
	for i in range(active.size()):
		var a: Car = active[i]
		if a.retired or a.finished_at > 0.0:
			continue
		for j in range(i + 1, active.size()):
			var b: Car = active[j]
			if b.retired or b.finished_at > 0.0:
				continue
			_contact(a, b)

func _contact(a: Car, b: Car) -> void:
	if a.position.distance_squared_to(b.position) > 21.0:
		return
	var a_axis := forward(a.yaw) * 1.18
	var b_axis := forward(b.yaw) * 1.18
	var minimum := 1.9
	var normal := Vector3.ZERO
	for a_end: float in [-1.0, 1.0]:
		for b_end: float in [-1.0, 1.0]:
			var offset := b.position + b_axis * b_end - a.position - a_axis * a_end
			var distance := offset.length()
			if distance < minimum:
				minimum = distance
				normal = offset.normalized() if distance > 0.01 else a_axis.cross(Vector3.UP).normalized()
	if normal == Vector3.ZERO:
		return
	var separation := normal * ((1.9 - minimum) * 0.52)
	a.position -= separation
	b.position += separation
	var relative := (a.velocity - b.velocity).dot(normal)
	if relative > 0.0:
		var impulse := normal * relative * 0.57
		a.velocity -= impulse
		b.velocity += impulse
	_keep_on_course(a)
	_keep_on_course(b)
