class_name RacerSim
extends RefCounted

const AeroState := preload("res://game/aero_state.gd")
const STEP := 1.0 / 60.0
const MAX_REVERSE := 7.5
const INPUT_SIZE := 8
const CONTACT_STEPS := 3
const CONTACT_STEP := STEP / CONTACT_STEPS
const CONTACT_SKIN := 0.005
const TREAD_HALF_WIDTH := 0.14
const SAND_CRAWL_SPEED := 12.0 / 3.6
const LOCAL_ROAD_REACH := 6.0 * RaceTrack.SAMPLE_STEP
const NO_OBSERVATION: Dictionary = {}
const NITRO_MIN := 0.01
const NITRO_CAPACITY := 3.0
const VORTEX_CHARGE_RATE := 0.75
const VORTEX_LENGTH := 14.0
const VORTEX_RADIUS := 0.52
const VORTEX_DAMAGE_TICKS := 6 # 0.1 seconds at 60 Hz
const ENGINE_HEAT_CAPACITY := 2.0
const CORNER_HEAT_SCALE := 0.5
const DERATE_HEAT := 0.5
const ENGINE_STAGES := 6
const DRIFT_MIN := 55.0 / 3.6
const DRIFT_STEER_GRACE := 0.50
const DRIFT_SWITCH_TIME := 0.16
const DRIFT_COAST_STEER := 0.04
const DRIFT_TURN_SCALE := 0.78
const RESPAWN_PENALTY := 1.0
const RESPAWN_COOLDOWN := 1.2
const WRECK_RECOVERY_SECONDS := 3.0
const DAMAGE_SPEED_THRESHOLD := 3.5

enum Condition { HEALTHY, DAMAGED, CRITICAL, WRECKED }

class Car extends RefCounted:
	var spec: CarSpec
	var aero: AeroState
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
	var slide_amount := 0.0
	var drift_direction := 0.0
	var drift_hold := 0.0
	var drift_steer := 0.0
	var drift_reverse_time := 0.0
	var impact_spin := 0.0
	var impact_strength := 0.0
	var impact_count := 0
	var impact_kick := Vector3.ZERO
	var tire_yaw_rate := 0.0
	var nitro_pickups_collected := 0
	var refill_retry_until := 0.0
	var health := 100.0
	var wreck_seconds_left := 0.0
	var wreck_count := 0
	var self_destructed := false
	var overdrive_charge := 0.0
	var overdrive_active := false
	var vortex_enabled := true
	var in_vortex := false
	var vortex_ticks := 0
	var vortex_wreck := false
	var engine_heat := 0.0
	var engine_failed := false
	# Local practice markers never change the network snapshot format.
	var lap_incomplete := false

	func practice_snapshot() -> Dictionary:
		var values := {}
		for property in get_property_list():
			var key: String = property["name"]
			if int(property["usage"]) & PROPERTY_USAGE_SCRIPT_VARIABLE and key not in ["spec", "aero"]:
				values[key] = get(key)
		return {"values": values, "aero": aero.snapshot().duplicate(true) if aero else []}

	func restore_practice_snapshot(snapshot: Dictionary) -> void:
		for key in snapshot["values"]:
			set(key, snapshot["values"][key])
		if aero:
			aero.restore(snapshot["aero"].duplicate(true))

	func flying() -> bool:
		return aero != null and aero.airborne

	func away_from_road() -> bool:
		return aero != null and (aero.route >= 0 or aero.altitude > 3.0)

	func footprint() -> Vector2:
		var size := spec.collision_half_size
		if aero:
			size.x = maxf(size.x, aero.half_span())
		return size

	func overdriven() -> bool:
		return overdrive_active

	func vortex_unlocked() -> bool:
		return overdrive_active and vortex_enabled

	func max_health() -> float:
		return spec.overdrive_health if overdriven() else spec.max_health

	func add_charge(amount: float) -> void:
		if wrecked() or aero:
			return
		if not spec.uses_overdrive():
			nitro = minf(NITRO_CAPACITY, nitro + amount)
		elif vortex_unlocked():
			nitro = minf(NITRO_CAPACITY, nitro + amount * VORTEX_CHARGE_RATE)
		elif not overdriven():
			overdrive_charge = minf(NITRO_CAPACITY, overdrive_charge + amount)
			if overdrive_charge >= NITRO_CAPACITY:
				overdrive_active = true
				overdrive_charge = 0.0
				nitro = 0.0
				# Retain damage already sustained when the extra capacity comes online.
				health += spec.overdrive_health - spec.max_health

	func overdrive_gain() -> float:
		if not overdriven():
			return 0.0
		if engine_heat < DERATE_HEAT:
			return 1.0
		return lerpf(0.9, 0.30, inverse_lerp(DERATE_HEAT, 1.0, engine_heat))

	func engine_stage() -> int:
		return ENGINE_STAGES if engine_failed else mini(ENGINE_STAGES - 1, floori(engine_heat * ENGINE_STAGES))

	func rated_speed() -> float:
		return lerpf(spec.top_speed, spec.overdrive_speed, overdrive_gain())

	func steering_limit(speed: float) -> float:
		var fraction := clampf(speed / rated_speed(), 0.0, 1.0)
		return spec.steer_lock * (1.0 + 0.09 * overdrive_gain()) * lerpf(1.0, 0.20, pow(fraction, 0.78))

	func health_ratio() -> float:
		return clampf(health / max_health(), 0.0, 1.0)

	func condition() -> Condition:
		var ratio := health_ratio()
		if ratio <= 0.0:
			return Condition.WRECKED
		if ratio < 0.34:
			return Condition.CRITICAL
		if ratio < 0.72:
			return Condition.DAMAGED
		return Condition.HEALTHY

	func power_factor() -> float:
		match condition():
			Condition.WRECKED:
				return 0.0
			Condition.CRITICAL:
				return 0.59
			Condition.DAMAGED:
				return 0.82
		return 1.0

	func speed_limit() -> float:
		return rated_speed() * power_factor()

	func wrecked() -> bool:
		return health <= 0.0

	func serialize() -> Array:
		var flags := (1 if drifting else 0) | (2 if boost else 0) | (4 if brake else 0) \
			| (8 if lamps else 0) | (16 if dirt else 0) | (32 if wrong_way else 0) \
			| (64 if retired else 0) | (128 if started_lap else 0) | (256 if self_destructed else 0) \
			| (512 if in_vortex else 0) | (1024 if vortex_wreck else 0)
		var state := [position, velocity, yaw, turn, wheel_speed, nitro, flags, track_s, lateral,
			progress, laps, next_gate, safe_s, safe_lane, lap_started_at, last_lap, best_lap,
			finished_at, reset_seen, reset_until, penalty, slide_amount, impact_spin, impact_strength, impact_count,
			tire_yaw_rate, drift_direction, drift_hold, drift_steer, drift_reverse_time, nitro_pickups_collected,
			health, wreck_seconds_left, wreck_count, impact_kick]
		# Keep the existing wire format for all cars shared with older peers.
		if aero:
			state.append(aero.snapshot())
		if spec.uses_overdrive():
			# The full charge value still denotes a latched overdrive on the wire.
			state.append_array([NITRO_CAPACITY if overdriven() else overdrive_charge, engine_heat, engine_failed])
		return state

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
		self_destructed = bool(flags & 256)
		in_vortex = bool(flags & 512)
		vortex_wreck = bool(flags & 1024)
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
		slide_amount = data[21]
		impact_spin = data[22]
		impact_strength = data[23]
		impact_count = data[24]
		tire_yaw_rate = data[25]
		drift_direction = data[26]
		drift_hold = data[27]
		drift_steer = data[28]
		drift_reverse_time = data[29]
		nitro_pickups_collected = data[30]
		health = data[31]
		wreck_seconds_left = data[32]
		wreck_count = data[33]
		impact_kick = data[34]
		if aero:
			aero.restore(data[35])
		if spec.uses_overdrive():
			overdrive_active = data[35] >= NITRO_CAPACITY
			overdrive_charge = 0.0 if overdriven() else data[35]
			engine_heat = data[36]
			engine_failed = data[37]

var track: RaceTrack
var target_laps := 3
var authoritative_damage := true
var body_damage := true
## Local driving challenges can observe motion and contacts without changing race snapshots.
var challenge_observer: Callable
## Returns (station, lateral offset) for a successful manual reset.
var challenge_reset_station: Callable
var _step_time := 0.0

func _init(course: RaceTrack = null, lap_count := 3) -> void:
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

static func _gas_acceleration(spec: CarSpec, speed: float, gain := 0.0) -> float:
	var ceiling := lerpf(spec.top_speed, spec.overdrive_speed, gain)
	var fraction := clampf(speed / ceiling, 0.0, 1.0)
	var thrust := spec.acceleration * (1.0 + spec.overdrive_acceleration_bonus * gain)
	return thrust * (1.0 - 0.68 * pow(fraction, 1.3)) - 0.45 - 0.00045 * speed * speed

static func _turn_rate(spec: CarSpec, speed: float, wheel_angle: float) -> float:
	return clampf(speed * tan(wheel_angle) / spec.wheelbase * 0.87, -2.15, 2.15)

func spawn(spec: CarSpec, slot: int) -> Car:
	var car := Car.new()
	car.spec = spec
	if spec.aero:
		car.aero = AeroState.new()
		car.nitro = 0.0
	if spec.uses_overdrive():
		car.nitro = 0.0
	car.health = spec.max_health
	var start := track.grid_position(slot)
	_place(car, start.x, start.y)
	car.safe_s = start.x
	car.safe_lane = start.y
	car.progress = start.x
	return car

func _place(car: Car, distance: float, lane: float) -> void:
	if car.aero:
		car.aero.reset()
	var tangent := track.forward_at(distance)
	car.position = track.position_at(distance) + tangent.cross(Vector3.UP) * lane
	car.yaw = atan2(-tangent.x, -tangent.z)
	car.velocity = Vector3.ZERO
	car.wheel_speed = 0.0
	car.track_s = fposmod(distance, track.length)
	car.refill_retry_until = 0.0
	car.lateral = lane
	car.turn = 0.0
	car.drifting = false
	car.dirt = false
	car.boost = false
	car.in_vortex = false
	car.vortex_ticks = 0
	car.brake = false
	car.wrong_way = false
	car.slide_amount = 0.0
	car.drift_direction = 0.0
	car.drift_hold = 0.0
	car.drift_steer = 0.0
	car.drift_reverse_time = 0.0
	car.impact_spin = 0.0
	car.impact_strength = 0.0
	car.impact_kick = Vector3.ZERO
	car.tire_yaw_rate = 0.0

func step(car: Car, command: Array, elapsed: float, count_gates := true, nearby: Array[Car] = []) -> void:
	_step_time = elapsed
	var previous := car.track_s
	var previous_lane := car.lateral
	if not _drive(car, command, elapsed):
		return
	for substep in CONTACT_STEPS:
		var start_time := elapsed - STEP + float(substep) * CONTACT_STEP
		_travel(car, start_time)
		for other in nearby:
			_travel(other, start_time)
			_contact(car, other)
	_finish_step(car, previous, elapsed, count_gates, previous_lane)

func step_field(cars: Dictionary, commands: Dictionary, elapsed: float) -> void:
	_step_time = elapsed
	var moving: Array[Car] = []
	var previous := PackedVector2Array()
	for peer: int in cars:
		var car: Car = cars[peer]
		car.in_vortex = false
		var start := Vector2(car.track_s, car.lateral)
		if _drive(car, commands[peer], elapsed):
			moving.append(car)
			previous.append(start)
	for substep in CONTACT_STEPS:
		var start_time := elapsed - STEP + float(substep) * CONTACT_STEP
		for car in moving:
			_travel(car, start_time)
		if _solve_contacts(moving):
			_solve_contacts(moving)
	for i in moving.size():
		_finish_step(moving[i], previous[i].x, elapsed, true, previous[i].y)
	if authoritative_damage:
		_update_vortex(moving)

func _update_vortex(moving: Array[Car]) -> void:
	# Resolve all overlapping jets first so a car takes at most one hit per interval.
	for source in moving:
		if not source.boost or not source.vortex_unlocked() or source.finished_at > 0.0:
			continue
		var pose := track.surface_basis_at(source.track_s, source.yaw)
		var exhaust := source.spec.exhaust_offset
		var origin := source.position + pose.z * exhaust.z + pose.y * exhaust.y
		var offset := pose.x * exhaust.x
		var trail := pose.z * VORTEX_LENGTH + pose.y * 0.24
		for target in moving:
			if target == source or target.in_vortex or target.wrecked() or target.finished_at > 0.0:
				continue
			var relative := origin - target.position
			if relative.length_squared() > (VORTEX_LENGTH + 5.0) ** 2:
				continue
			# Test both exhaust paths against the actual footprint in the target's road plane.
			var local := track.surface_basis_at(target.track_s, target.yaw).transposed()
			var half_size := target.footprint()
			var body := AABB(Vector3(-half_size.x, 0.0, -half_size.y),
				Vector3(2.0 * half_size.x, target.spec.driver_eye.y, 2.0 * half_size.y)).grow(VORTEX_RADIUS)
			var left := local * (relative - offset)
			var right := local * (relative + offset)
			var span := local * trail
			target.in_vortex = body.intersects_segment(left, left + span) != null \
				or body.intersects_segment(right, right + span) != null
	for car in moving:
		if not body_damage or not car.in_vortex:
			car.vortex_ticks = 0
			continue
		car.vortex_ticks += 1
		if car.vortex_ticks >= VORTEX_DAMAGE_TICKS:
			car.vortex_ticks = 0
			car.health = maxf(0.0, car.health - (1.0 if car.spec.id == "bastion_apc" else 3.0))
			if car.wrecked():
				car.vortex_wreck = true
				_wreck(car, false)

func _drive(car: Car, command: Array, elapsed: float) -> bool:
	car.lamps = bool(command[5]) and not car.wrecked()
	car.impact_spin *= exp(-4.5 * STEP)
	car.impact_strength = move_toward(car.impact_strength, 0.0, 2.9 * STEP)
	if car.retired:
		return false
	if car.wrecked():
		car.reset_seen = maxi(car.reset_seen, int(command[6]))
		if authoritative_damage:
			car.wreck_seconds_left = maxf(0.0, car.wreck_seconds_left - STEP)
			if car.wreck_seconds_left == 0.0:
				var origin := car.position
				_place(car, car.safe_s, car.safe_lane)
				car.health = car.spec.max_health
				car.self_destructed = false
				car.engine_failed = false
				car.vortex_wreck = false
				car.nitro = 0.0 if car.spec.uses_overdrive() or car.aero else 0.32
				if car.aero:
					car.aero.pressure = 50.0
				car.reset_until = elapsed + RESPAWN_COOLDOWN
				_notify_reset(car, &"wreck_recovery", origin, elapsed)
		return false
	if car.finished_at > 0.0:
		car.velocity = car.velocity.move_toward(Vector3.ZERO, 8.0 * STEP)
		var coast := track.forward_at(car.track_s)
		car.velocity = car.velocity.lerp(coast * car.velocity.length(), 0.08)
		if car.velocity.length_squared() > 1.0:
			car.yaw = lerp_angle(car.yaw, atan2(-coast.x, -coast.z), 0.06)
		car.boost = false
		car.drifting = false
		car.slide_amount = 0.0
		car.drift_direction = 0.0
		car.drift_hold = 0.0
		car.drift_steer = 0.0
		car.drift_reverse_time = 0.0
		car.tire_yaw_rate = 0.0
		car.brake = true
		return true
	var reset_token: int = command[6]
	if reset_token > car.reset_seen:
		car.reset_seen = reset_token
		if elapsed >= car.reset_until:
			var origin := car.position
			var restart := Vector2(car.safe_s, car.safe_lane)
			if challenge_reset_station.is_valid():
				restart = challenge_reset_station.call(car)
			_place(car, restart.x, restart.y)
			car.reset_until = elapsed + RESPAWN_COOLDOWN
			car.penalty += RESPAWN_PENALTY
			_notify_reset(car, &"manual", origin, elapsed)
			return false

	var spec := car.spec
	if car.aero:
		car.aero.read_controls(car, command, track, STEP)
		if car.flying():
			car.aero.fly(car, command, track, STEP)
			return true
		if car.aero.route >= 0:
			track.air_routes[car.aero.route].runway_drive(car, command, STEP)
			return true
	var old_s := car.track_s
	var speed := car.velocity.length()
	var steer := clampf(float(command[0]), -1.0, 1.0)
	var gas: bool = command[1]
	var reverse_brake: bool = command[2]
	var service_brake: bool = command[7]
	var foot_brake := reverse_brake or service_brake
	var facing := forward(car.yaw)
	var lateral_axis := facing.cross(Vector3.UP)
	var initial_longitudinal := car.velocity.dot(facing)
	var longitudinal := initial_longitudinal
	var initial_lateral := car.velocity.dot(lateral_axis)
	if track.tire_contact_enabled:
		car.dirt = _tire_on_sand(car)
	else:
		car.dirt = absf(car.lateral) > track.half_width_at(old_s) - 0.25
	car.boost = bool(command[4]) and (not spec.uses_overdrive() or car.vortex_unlocked()) and longitudinal >= -0.3 and not foot_brake \
		and not car.dirt and car.nitro > NITRO_MIN
	var gripping := car.aero != null and car.aero.suction
	if car.aero:
		car.boost = command[4] and not gripping and not foot_brake and not car.dirt \
			and longitudinal >= -0.3 and car.aero.can_boost()
	var hand := bool(command[3]) and not car.boost and not gripping
	var can_drift := not car.boost and not car.dirt and not gripping \
		and car.impact_strength < 0.36 and longitudinal > DRIFT_MIN - 3.0
	var drift_entry := not reverse_brake and (hand or service_brake) and longitudinal > DRIFT_MIN and absf(steer) > 0.035
	_update_slide(car, steer, can_drift, drift_entry)
	var brake_drift := service_brake and car.drift_hold > 0.0 and not hand

	var gain := car.overdrive_gain()
	var speed_factor := clampf(speed / car.rated_speed(), 0.0, 1.0)
	var steering_limit := car.steering_limit(speed)
	var response := lerpf(4.1, 2.4, speed_factor) if car.slide_amount < 0.2 else 5.15
	car.turn = move_toward(car.turn, steer * steering_limit, response * (1.0 + 0.15 * gain) * STEP)
	var steering_yaw := _turn_rate(spec, initial_longitudinal, car.turn)
	if gripping:
		steering_yaw *= 1.333333

	car.brake = service_brake or (reverse_brake and longitudinal > 0.7) or hand
	if car.boost and not car.aero:
		car.nitro = maxf(0.0, car.nitro - STEP / spec.nitro_seconds)
	var force := 0.0
	var performance_factor := car.power_factor()
	var brake_force := spec.braking * (1.0 + 0.26 * gain)
	if gripping:
		brake_force *= 1.25
	if service_brake:
		var braking := brake_force * (0.68 if brake_drift else 1.0)
		longitudinal = move_toward(longitudinal, 0.0, braking * STEP)
	elif reverse_brake:
		if longitudinal > 0.7:
			longitudinal = move_toward(longitudinal, 0.0, brake_force * STEP)
		elif not gas:
			force = -5.1
	elif gas:
		force = _gas_acceleration(spec, maxf(0.0, longitudinal), gain) * performance_factor
	else:
		var rolling_drag := 0.48 + speed * speed * 0.00035 if track.has_elevation else 1.22 + speed * speed * 0.0007
		longitudinal = move_toward(longitudinal, 0.0, rolling_drag * STEP)
	if hand and not foot_brake:
		force = -4.6 if car.drift_hold > 0.0 else minf(force, 0.0) - 3.0
	if car.dirt:
		var sand_drag := _sand_drag(speed)
		if not track.tire_contact_enabled:
			longitudinal = move_toward(longitudinal, 0.0, sand_drag * STEP)
		elif force > 0.0:
			var crawl := 1.0 - smoothstep(2.6, SAND_CRAWL_SPEED, absf(longitudinal))
			force = minf(force, lerpf(sand_drag * 0.25, sand_drag + 2.0, crawl))
	if car.boost:
		force += spec.nitro_force
	elif gripping:
		force -= maxf(0, longitudinal) * 0.036
	if track.has_elevation and (not foot_brake or absf(longitudinal) > 0.15):
		force -= 9.81 * track.surface_forward_at(old_s).y * facing.dot(track.forward_at(old_s))
	var limit := (car.rated_speed() + (spec.nitro_extra_speed if car.boost else 0.0)) * performance_factor
	if longitudinal > limit:
		longitudinal = move_toward(longitudinal, limit, 10.0 * STEP)
	elif longitudinal < -MAX_REVERSE:
		longitudinal = move_toward(longitudinal, -MAX_REVERSE, 7.0 * STEP)
	else:
		longitudinal = clampf(longitudinal + force * STEP, -MAX_REVERSE, limit)

	var grip := spec.grip * (1.0 + 0.22 * gain) * lerpf(1.0, 0.52, car.impact_strength)
	if car.aero:
		car.aero.ground_pressure(car, initial_longitudinal, longitudinal, STEP)
		if gripping:
			grip *= 1.45
	if car.dirt:
		grip *= 0.6
	else:
		var fast_turn := smoothstep(14.0, 30.0, speed) * smoothstep(0.035, 0.16, absf(car.turn))
		grip *= 1.0 - 0.25 * fast_turn
	var side_speed := initial_lateral * exp(-grip * STEP)
	if car.aero and car.aero.dash == 0.0:
		side_speed += car.aero.thrust * STEP * 12.0
	var travel_turn := 0.0
	if car.slide_amount > 0.0 and initial_longitudinal > 8.0 and not car.dirt:
		var slip_angle := atan2(-initial_lateral, initial_longitudinal)
		var rear_slide_grip := clampf(0.36 + spec.slide_grip * 0.065, 0.44, 0.62)
		var rear_grip := lerpf(1.0, rear_slide_grip, car.slide_amount)
		var tire_acceleration := DriftDynamics.acceleration(spec, initial_longitudinal, initial_lateral,
			car.tire_yaw_rate, car.turn, (longitudinal - initial_longitudinal) / STEP, rear_grip)
		longitudinal = lerpf(longitudinal, initial_longitudinal + tire_acceleration.x * STEP, car.slide_amount)
		side_speed = lerpf(side_speed, initial_lateral + tire_acceleration.y * STEP, car.slide_amount)
		# Steer the path of the car, then set the angle of the body relative to that path.
		var tire_path_rate := (atan2(side_speed, longitudinal) + slip_angle) / STEP
		var drift_path_rate := _turn_rate(spec, speed, car.drift_steer * steering_limit) * DRIFT_TURN_SCALE
		var path_rate := lerpf(tire_path_rate, drift_path_rate, car.slide_amount)
		travel_turn = (tire_path_rate - path_rate) * STEP
		var wanted_angle := 0.0
		if car.drift_hold > 0.0:
			var turn_into_slide := steer * car.drift_direction
			wanted_angle = car.drift_direction * clampf(0.26 + turn_into_slide * 0.36, 0.035, 0.52)
		var slip_correction := clampf((wanted_angle - slip_angle) * 7.0, -1.8, 1.8)
		var drift_yaw := path_rate + slip_correction
		var next_yaw_rate := clampf(lerpf(steering_yaw, drift_yaw, car.slide_amount), -2.7, 2.7)
		car.tire_yaw_rate = move_toward(car.tire_yaw_rate, next_yaw_rate, 22.0 * STEP)
	else:
		car.tire_yaw_rate = steering_yaw
	car.yaw = wrapf(car.yaw + (car.impact_spin - car.tire_yaw_rate) * STEP, -PI, PI)
	car.velocity = facing * longitudinal + lateral_axis * side_speed
	if travel_turn != 0.0:
		car.velocity = car.velocity.rotated(Vector3.UP, travel_turn)
	car.drifting = false
	if car.slide_amount > 0.18 and not car.dirt:
		var slip := absf(car.velocity.normalized().dot(forward(car.yaw).cross(Vector3.UP)))
		car.drifting = slip > 0.10 or (car.drift_hold > 0.0 and car.slide_amount >= 0.55)
		if car.drifting and car.drift_hold > 0.0:
			car.add_charge((0.14 + minf(slip, 0.6) * 0.23) * STEP)
	if car.overdriven():
		_update_engine(car)
		if car.wrecked():
			return false
	return true

static func _heat_from_load(overspeed: float, corner: float) -> float:
	if maxf(overspeed, corner) <= 0.0001:
		return 0.0
	return 0.018 + 0.066 * clampf(maxf(overspeed, 0.0) + maxf(corner, 0.0), 0.0, 1.6)

func _update_engine(car: Car) -> void:
	# Use the fixed, unmodified thresholds, even during thermal derating.
	# Actual lateral acceleration prevents steering at rest from adding heat.
	var speed := car.velocity.length()
	var base := car.spec.top_speed
	var overspeed := (speed - base) / (car.spec.overdrive_speed - base)
	var corner := (absf(car.tire_yaw_rate) * speed - 28.0) / 62.0
	var total_heat := _heat_from_load(overspeed, corner)
	var heat_rate: float
	if total_heat > 0.0:
		# Scale only the extra heat from turning, even at the combined load cap.
		var straight_heat := _heat_from_load(overspeed, 0.0)
		var corner_heat := total_heat - straight_heat
		heat_rate = (straight_heat + corner_heat * CORNER_HEAT_SCALE) / ENGINE_HEAT_CAPACITY
	else:
		var relief := minf(1.0 - speed / base, -corner * 62.0 / 28.0)
		heat_rate = -0.014 - 0.235 * maxf(0.0, relief)
	car.engine_heat = clampf(car.engine_heat + heat_rate * STEP, 0.0, 1.0)
	if authoritative_damage and car.engine_heat >= 1.0:
		car.engine_failed = true
		_wreck(car, false)

func _update_slide(car: Car, steer: float, can_drift: bool, drift_entry: bool) -> void:
	if not can_drift:
		car.drift_hold = 0.0
	elif drift_entry and car.drift_hold == 0.0:
		car.drift_direction = signf(steer)
		car.drift_hold = DRIFT_STEER_GRACE
	elif car.drift_hold > 0.0:
		if absf(steer) > 0.075:
			car.drift_hold = DRIFT_STEER_GRACE
		else:
			car.drift_hold = move_toward(car.drift_hold, 0.0, STEP)
	if car.drift_hold > 0.0:
		if steer * car.drift_direction < -0.26:
			car.drift_reverse_time += STEP
			if car.drift_reverse_time >= DRIFT_SWITCH_TIME:
				car.drift_direction = signf(steer)
				car.drift_reverse_time = 0.0
		else:
			car.drift_reverse_time = 0.0
		var coasting_steer := DRIFT_COAST_STEER * (0.5 if steer * car.drift_direction < -0.075 else 1.0)
		var path_steer := car.drift_direction * maxf(coasting_steer, steer * car.drift_direction)
		car.drift_steer = move_toward(car.drift_steer, path_steer, 4.2 * STEP)
		car.slide_amount = move_toward(car.slide_amount, 1.0, 6.0 * STEP)
	else:
		car.drift_reverse_time = 0.0
		car.drift_steer = move_toward(car.drift_steer, 0.0, 5.5 * STEP)
		car.slide_amount = move_toward(car.slide_amount, 0.0, 3.8 * STEP)
		if car.slide_amount == 0.0:
			car.drift_direction = 0.0

func _travel(car: Car, start_time: float) -> void:
	if car.wrecked():
		return
	var motion := car.velocity
	if car.aero:
		motion += car.aero.dash_offset(car.yaw)
	var observation := NO_OBSERVATION
	if challenge_observer.is_valid():
		observation = {
			"from": car.position, "from_s": car.track_s, "from_lateral": car.lateral,
			"forward": forward(car.yaw), "start_time": maxf(0.0, start_time),
			"end_time": maxf(0.0, start_time + CONTACT_STEP),
		}
	car.position += motion * CONTACT_STEP
	_keep_on_course(car, observation)
	if track.tire_contact_enabled and not car.flying() and not car.wrecked():
		_apply_sand_contact(car)


func _tire_on_sand(car: Car) -> bool:
	var axle := car.spec.wheelbase * 0.5
	# Fit the track of cars without tire dimensions to their body width. For the
	# U9X this puts the tire centers at 0.842 m, within 2 mm of the modeled hubs.
	var half_track := car.spec.collision_half_size.x * 0.83
	var reach := Vector2(axle, half_track + TREAD_HALF_WIDTH).length()
	if track.half_width_at(car.track_s) - absf(car.lateral) > reach + 0.65:
		return false
	var heading := forward(car.yaw)
	var right := heading.cross(Vector3.UP)
	for end: float in [-1.0, 1.0]:
		var tread_axis := right.rotated(Vector3.UP, -car.turn) if end > 0.0 else right
		for side: float in [-1.0, 1.0]:
			var hub := car.position + heading * (end * axle) + right * (side * half_track)
			for edge: float in [-1.0, 1.0]:
				var point := hub + tread_axis * (edge * TREAD_HALF_WIDTH)
				var road := track.project_near(point, car.track_s, LOCAL_ROAD_REACH)
				if absf(road.y) > track.half_width_at(road.x):
					return true
	return false


static func _sand_drag(speed: float) -> float:
	return 4.0 + speed * 0.24


func _apply_sand_contact(car: Car) -> void:
	# Sample both ends of a contact substep. A single wheel can cut boost and
	# lose speed in the same tick that it crosses an edge.
	var on_sand := _tire_on_sand(car)
	var portion := (float(car.dirt) + float(on_sand)) * 0.5
	if portion > 0.0:
		var heading := forward(car.yaw)
		var speed := car.velocity.dot(heading)
		var slower := move_toward(speed, 0.0, _sand_drag(car.velocity.length()) * CONTACT_STEP * portion)
		car.velocity += heading * (slower - speed)
	car.dirt = on_sand
	if on_sand:
		car.boost = false
		car.drifting = false

func _finish_step(car: Car, previous: float, elapsed: float, count_gates: bool, previous_lane: float) -> void:
	if car.wrecked():
		return
	car.wheel_speed = car.velocity.dot(forward(car.yaw))
	if car.aero and (car.aero.route >= 0 or (track.free_flight and car.flying())):
		car.wrong_way = false
		var valid: bool
		if track.free_flight and car.flying():
			car.aero.route = -1
			valid = car.aero.practice_flight(car, track)
		else:
			valid = track.air_routes[car.aero.route].advance(car, track, STEP)
		if not valid:
			# An automatic recovery still forfeits shortcut progress and time,
			# but unlike a manual reset or wreck it is a rolling return.
			var carry := car.aero.horizontal_speed(car)
			var origin := car.position
			_place(car, car.safe_s, car.safe_lane)
			car.velocity = track.forward_at(car.safe_s) * carry
			car.wheel_speed = carry
			car.aero.cooldown = AeroState.REARM
			car.aero.boost_latched = true
			car.penalty += RESPAWN_PENALTY
			car.progress = car.laps * track.length + car.track_s
			car.aero.notify("已返回安全位置" if track.free_flight else "偏离航路  ·  已返回起飞点", 2.0)
			_notify_reset(car, &"air_recovery", origin, elapsed)
		return
	if car.flying():
		car.aero.low_flight(car, track)
	car.wrong_way = car.velocity.dot(track.forward_at(car.track_s)) < -5.0
	if count_gates and car.finished_at == 0.0 and not track.free_flight:
		_update_progress(car, previous, elapsed, previous_lane)

func _keep_on_course(car: Car, observation := NO_OBSERVATION) -> void:
	if car.aero and (car.aero.route >= 0 or (track.free_flight and car.flying())):
		return
	var ground := car.position
	if car.flying():
		ground.y = track.position_at(car.track_s).y
	var projection := track.project(ground, car.track_s, 6)
	car.track_s = projection.x
	car.lateral = projection.y
	if track.has_elevation and not car.flying():
		car.position.y = track.position_at(car.track_s).y
	var road_right := track.forward_at(car.track_s).cross(Vector3.UP)
	var car_forward := forward(car.yaw)
	var car_right := car_forward.cross(Vector3.UP)
	var half_size := car.footprint()
	var side := signf(car.lateral)
	var boundary := track.half_width_at(car.track_s) + track.shoulder_width_at_side(car.track_s, side) \
		- _extent(half_size, car_forward, car_right, road_right)
	var attempted := car.position
	var clearance := boundary - absf(car.lateral)
	var contact_time := _step_time
	if clearance >= 0.0:
		if not observation.is_empty():
			_notify_motion(car, observation, attempted, projection, 0.0)
		return
	var outside := road_right * side
	car.position += outside * clearance
	car.lateral = clampf(car.lateral, -boundary, boundary)
	if not observation.is_empty():
		contact_time = _notify_motion(car, observation, attempted, projection, side)
	# The edge of a low-flight corridor is a guide, not a concrete wall.
	# Slide along it instead of repeatedly colliding on every contact substep.
	if car.flying():
		if car.velocity.dot(outside) > 0.0:
			var tangent := track.forward_at(car.track_s)
			car.velocity = tangent * car.aero.horizontal_speed(car) + Vector3.UP * car.velocity.y
			car.yaw = atan2(-tangent.x, -tangent.z)
			car.aero.drift_angle = 0.0
			car.impact_spin = 0.0
			car.tire_yaw_rate = 0.0
		return
	if track.tire_contact_enabled:
		var edge := _barrier_at(car.track_s + 0.45, side) - _barrier_at(car.track_s - 0.45, side)
		outside = edge.cross(Vector3.UP).normalized() * side
	var arm := car_right * (half_size.x * clampf(car_right.dot(outside) * 5.0, -1.0, 1.0)) \
		+ car_forward * (half_size.y * clampf(car_forward.dot(outside) * 5.0, -1.0, 1.0))
	var contact_velocity := _contact_velocity(car, arm)
	var closing := contact_velocity.dot(outside)
	if closing <= 0.0:
		return
	var restitution := 0.14 * smoothstep(0.7, 14.0, closing)
	var impulse := (1.0 + restitution) * closing / _impulse_denominator(car, arm, outside)
	_apply_impulse(car, -outside * impulse, arm)
	var tangent := outside.cross(Vector3.UP) if track.tire_contact_enabled else road_right.cross(Vector3.UP)
	_apply_friction(car, arm, null, Vector3.ZERO, tangent, impulse * 0.095)
	if challenge_observer.is_valid():
		challenge_observer.call(&"boundary", car, {
			"time": contact_time, "side": int(side), "impulse": impulse, "closing_speed": closing,
			"clearance": clearance, "position": observation.get("to", car.position),
		})
	_record_impact(car, -outside * impulse, contact_time)


func _barrier_at(station: float, side: float) -> Vector3:
	var width := track.half_width_at(station) + track.shoulder_width_at_side(station, side)
	return track.position_at(station) + track.forward_at(station).cross(Vector3.UP) * (side * width)


func _wall_clearance(car: Car, station: float, lateral: float, heading: Vector3) -> Vector2:
	var right := track.forward_at(station).cross(Vector3.UP)
	var extent := _extent(car.footprint(), heading, heading.cross(Vector3.UP), right)
	var room := track.half_width_at(station) - extent
	return Vector2(room + track.shoulder_width_at_side(station, -1.0) + lateral,
		room + track.shoulder_width_at_side(station, 1.0) - lateral)


func _notify_motion(car: Car, observation: Dictionary, attempted: Vector3,
		attempted_projection: Vector2, hit_side: float) -> float:
	# The swept motion ends at the wall. The solver's correction back from the
	# attempted endpoint is useful for diagnostics but cannot cross a scoring gate.
	var ending := attempted
	var projection := attempted_projection
	var heading: Vector3 = observation["forward"]
	var from: Vector3 = observation["from"]
	var from_s: float = observation["from_s"]
	var clearances := _wall_clearance(car, projection.x, projection.y, heading)
	var end_time: float = observation["end_time"]
	if hit_side != 0.0:
		var side_index := 0 if hit_side < 0.0 else 1
		var start_space := _wall_clearance(car, from_s, observation["from_lateral"], heading)[side_index]
		var traveled := clampf(start_space / maxf(0.00001, start_space - clearances[side_index]), 0.0, 1.0)
		ending = from.lerp(ending, traveled)
		projection = track.project_near(ending, from_s, LOCAL_ROAD_REACH)
		end_time = lerpf(observation["start_time"], end_time, traveled)
		clearances = _wall_clearance(car, projection.x, projection.y, heading)
		clearances[side_index] = minf(0.0, clearances[side_index])
	observation["to"] = ending
	observation["to_s"] = projection.x
	observation["to_lateral"] = projection.y
	observation["end_time"] = end_time
	observation["attempted_to"] = attempted
	observation["resolved"] = car.position
	observation["left_clearance"] = clearances.x
	observation["right_clearance"] = clearances.y
	challenge_observer.call(&"motion", car, observation)
	return end_time


func _notify_reset(car: Car, kind: StringName, origin: Vector3, elapsed: float) -> void:
	if challenge_observer.is_valid():
		challenge_observer.call(&"reset", car, {
			"time": elapsed, "kind": kind, "from": origin, "to": car.position,
		})

# These bottles are personal checkpoint targets. Charge level, other drivers
# and the respawn timers of ordinary pickups cannot disqualify a crossing.
func _collect_refill(car: Car, station: float, lateral: float, elapsed: float) -> bool:
	for lane: float in RaceTrack.REFILL_LANES:
		if absf(lateral - lane) > NitroPickups.RADIUS:
			continue
		if car.aero:
			car.aero.pressure = 100.0
		else:
			car.add_charge(1.0 if car.spec.uses_overdrive() else NITRO_CAPACITY)
		car.nitro_pickups_collected += 1
		car.refill_retry_until = 0.0
		return true
	var origin := car.position
	var retry := maxf(car.safe_s, station - 65.0)
	_place(car, retry, 0.0)
	car.velocity = track.forward_at(retry) * 16.0
	car.wheel_speed = 16.0
	car.penalty += RESPAWN_PENALTY
	car.refill_retry_until = elapsed + 1.65
	car.progress = car.laps * track.length + retry
	_notify_reset(car, &"missed_refill", origin, elapsed)
	return false


func _update_progress(car: Car, previous: float, elapsed: float, previous_lane: float) -> void:
	var checkpoints := track.checkpoints
	var gate_s := 0.0
	if car.started_lap and car.next_gate < checkpoints.size():
		gate_s = checkpoints[car.next_gate]
	var advance := wrapf(car.track_s - previous, -track.length * 0.5, track.length * 0.5)
	var to_gate := fposmod(gate_s - previous, track.length)
	if advance > 0.0 and advance < 8.0 and to_gate <= advance \
		and car.velocity.dot(track.forward_at(gate_s)) > 0.0:
		var crossed_at := maxf(0.0001, elapsed - STEP * (1.0 - to_gate / advance))
		if gate_s in track.nitro_gates:
			# Interpolate at the bottle line, so sliding across it at speed counts.
			var lane := lerpf(previous_lane, car.lateral, to_gate / advance)
			if not _collect_refill(car, gate_s, lane, elapsed):
				return
		if gate_s > 0.0:
			car.next_gate += 1
			car.safe_s = gate_s + 4.0
		else:
			if car.started_lap:
				car.laps += 1
				car.last_lap = 0.0 if car.lap_incomplete else crossed_at - car.lap_started_at + car.penalty
				if car.last_lap > 0.0 and (car.best_lap == 0.0 or car.last_lap < car.best_lap):
					car.best_lap = car.last_lap
				if target_laps > 0 and car.laps >= target_laps:
					car.finished_at = crossed_at
			car.started_lap = true
			car.lap_incomplete = false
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

func _solve_contacts(active: Array[Car]) -> bool:
	# Finishers still coast and can be hit while the race is running.
	var found := false
	for i in active.size():
		var a := active[i]
		for j in range(i + 1, active.size()):
			var b := active[j]
			if _contact(a, b):
				found = true
	return found

func _contact(a: Car, b: Car) -> bool:
	if a.wrecked() or b.wrecked():
		return false
	var offset := b.position - a.position
	if a.flying() or b.flying():
		var lower := a if offset.y >= 0.0 else b
		var height := 2.8 if lower.spec.id == "bastion_apc" else 1.52
		if absf(offset.y) > height:
			return false
		offset.y = 0.0
	var size_a := a.footprint()
	var size_b := b.footprint()
	var reach := size_a.length() + size_b.length()
	if offset.length_squared() >= reach * reach:
		return false
	var forward_a := forward(a.yaw)
	var forward_b := forward(b.yaw)
	var right_a := forward_a.cross(Vector3.UP)
	var right_b := forward_b.cross(Vector3.UP)
	var depth := INF
	var normal := Vector3.ZERO
	for axis: Vector3 in [right_a, forward_a, right_b, forward_b]:
		var separation := offset.dot(axis)
		var overlap := _extent(size_a, forward_a, right_a, axis) \
			+ _extent(size_b, forward_b, right_b, axis) - absf(separation)
		if overlap <= 0.0:
			return false
		if overlap < depth:
			depth = overlap
			normal = axis if separation >= 0.0 else -axis

	# Use the middle of the overlap so a centered bumper hit does not add spin.
	var tangent := Vector3.UP.cross(normal)
	var a_edge := a.position.dot(normal) + _extent(size_a, forward_a, right_a, normal)
	var b_edge := b.position.dot(normal) - _extent(size_b, forward_b, right_b, normal)
	var a_span := _extent(size_a, forward_a, right_a, tangent)
	var b_span := _extent(size_b, forward_b, right_b, tangent)
	var a_center := a.position.dot(tangent)
	var b_center := b.position.dot(tangent)
	var patch_low := maxf(a_center - a_span, b_center - b_span)
	var patch_high := minf(a_center + a_span, b_center + b_span)
	var point := normal * ((a_edge + b_edge) * 0.5) + tangent * ((patch_low + patch_high) * 0.5)
	var arm_a := point - a.position
	var arm_b := point - b.position
	var inverse_a := 1.0 / a.spec.mass_kg
	var inverse_b := 1.0 / b.spec.mass_kg
	var correction := normal * maxf(depth - CONTACT_SKIN, 0.0) / (inverse_a + inverse_b)
	a.position -= correction * inverse_a
	b.position += correction * inverse_b

	var relative := _contact_velocity(a, arm_a) - _contact_velocity(b, arm_b)
	var closing := relative.dot(normal)
	if closing > 0.0:
		var denominator := _impulse_denominator(a, arm_a, normal) + _impulse_denominator(b, arm_b, normal)
		var restitution := 0.17 * smoothstep(0.6, 16.0, closing)
		var impulse := (1.0 + restitution) * closing / denominator
		_apply_impulse(a, -normal * impulse, arm_a)
		_apply_impulse(b, normal * impulse, arm_b)
		_apply_friction(a, arm_a, b, arm_b, tangent, impulse * 0.18)
		_record_impact(a, -normal * impulse)
		_record_impact(b, normal * impulse)
	_keep_on_course(a)
	_keep_on_course(b)
	return true

static func _extent(size: Vector2, heading: Vector3, right: Vector3, axis: Vector3) -> float:
	return absf(heading.dot(axis)) * size.y + absf(right.dot(axis)) * size.x

static func _contact_velocity(car: Car, arm: Vector3) -> Vector3:
	return car.velocity + Vector3.UP.cross(arm) * car.impact_spin

static func _inverse_inertia(car: Car) -> float:
	return 3.0 / (car.spec.mass_kg * car.spec.collision_half_size.length_squared())

static func _impulse_denominator(car: Car, arm: Vector3, axis: Vector3) -> float:
	var moment := arm.cross(axis).y
	return 1.0 / car.spec.mass_kg + moment * moment * _inverse_inertia(car)

static func _apply_impulse(car: Car, impulse: Vector3, arm: Vector3) -> void:
	car.velocity += impulse / car.spec.mass_kg
	car.impact_spin = clampf(car.impact_spin + arm.cross(impulse).y * _inverse_inertia(car), -2.15, 2.15)

static func _apply_friction(a: Car, arm_a: Vector3, b: Car, arm_b: Vector3, tangent: Vector3, cap: float) -> void:
	var relative := _contact_velocity(a, arm_a)
	var denominator := _impulse_denominator(a, arm_a, tangent)
	if b != null:
		relative -= _contact_velocity(b, arm_b)
		denominator += _impulse_denominator(b, arm_b, tangent)
	var friction := tangent * clampf(relative.dot(tangent) / denominator, -cap, cap)
	_apply_impulse(a, -friction, arm_a)
	if b != null:
		_apply_impulse(b, friction, arm_b)

func _record_impact(car: Car, normal_impulse: Vector3, time := -1.0) -> void:
	var change_in_speed := normal_impulse.length() / car.spec.mass_kg
	if change_in_speed >= 1.65:
		var strength := clampf(change_in_speed / 14.0, 0.0, 1.0)
		car.impact_strength = maxf(car.impact_strength, strength)
		car.impact_count += 1
		car.impact_kick = normal_impulse.normalized() * strength
	if not authoritative_damage or not body_damage or car.wrecked():
		return
	# The same impulse hurts the lighter car more. Grazing impacts stay below the damage threshold.
	var excess := change_in_speed - DAMAGE_SPEED_THRESHOLD
	if excess <= 0.0:
		return
	var damage := (0.9 * excess + 0.11 * excess * excess) / car.spec.damage_resistance
	car.health = maxf(0.0, car.health - damage)
	if car.wrecked():
		_wreck(car, false, time)

func self_destruct(car: Car, expected_wreck_count: int) -> void:
	# A late or repeated request must never wreck a car that has already respawned.
	if not authoritative_damage or car.wreck_count != expected_wreck_count:
		return
	if not car.retired and car.finished_at == 0.0 and not car.wrecked():
		_wreck(car, true)

func _wreck(car: Car, voluntary: bool, time := -1.0) -> void:
	if car.aero:
		car.aero.reset()
		car.aero.pressure = 0
	if car.spec.uses_overdrive():
		car.nitro = 0.0
	car.overdrive_active = false
	car.overdrive_charge = 0.0
	car.in_vortex = false
	car.vortex_ticks = 0
	car.engine_heat = 0.0
	car.health = 0.0
	car.self_destructed = voluntary
	car.wreck_count += 1
	car.wreck_seconds_left = WRECK_RECOVERY_SECONDS * (2.0 if voluntary else 1.0)
	car.velocity = Vector3.ZERO
	car.wheel_speed = 0.0
	car.wrong_way = false
	car.boost = false
	car.drifting = false
	car.slide_amount = 0.0
	car.lamps = false
	if challenge_observer.is_valid():
		challenge_observer.call(&"wreck", car, {
			"time": _step_time if time < 0.0 else time,
			"position": car.position, "voluntary": voluntary,
		})
