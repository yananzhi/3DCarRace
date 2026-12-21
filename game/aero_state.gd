extends RefCounted
## One state per AERO car. Distances in metres, pressure in percentage points.
## Inputs 8..10 are wing press serial, grip held, signed dash press serial.
const DEPLOY := 0.8
const TAKEOFF := 180.0 / 3.6
const STALL := 150.0 / 3.6
const DASH_TIME := 0.20
const RESERVE := 30.0
const REARM := 1.0
const INPUT_SIZE := 11
const GRAVITY := 9.81
const TOUCHDOWN_SPEED := 1.8
const FLARE_DECEL := 18.0

var pressure := 50.0
var wings := 0.0
var opening := false
var airborne := false
var glide := false
var landing := false
var boost_latched := false
var stall := false
var suction := false
var charging := false
var altitude := 0.0
var pitch := 0.0
var roll := 0.0
var thrust := 0.0
var dash := 0.0
var dash_wait := 0.0
var flight_time := 0.0
var cooldown := 0.0
var wing_seen := 0
var dash_seen := 0
var route := -1
var gate := 0
var station := 0.0
var on_pad := false
var pad_seconds := 0.0
var pad_lap := -1
var burn := 0.75
var drift_angle := 0.0
var wait_release := false
var hint := ""
var hint_time := 0.0

# Append only to this model's snapshot. Reconciliation also needs the command
# serials: replaying an acknowledged wing press must not fold the wings again.
func snapshot() -> Array:
	return [pressure, wings, opening, airborne, glide, stall, suction, charging,
		altitude, pitch, roll, thrust, dash, dash_wait, flight_time, cooldown,
		wing_seen, dash_seen, route, gate, station, on_pad, pad_seconds, pad_lap,
		burn, drift_angle, wait_release, hint, hint_time, landing, boost_latched]

func restore(data: Array) -> void:
	pressure = data[0]
	wings = data[1]
	opening = data[2]
	airborne = data[3]
	glide = data[4]
	stall = data[5]
	suction = data[6]
	charging = data[7]
	altitude = data[8]
	pitch = data[9]
	roll = data[10]
	thrust = data[11]
	dash = data[12]
	dash_wait = data[13]
	flight_time = data[14]
	cooldown = data[15]
	wing_seen = data[16]
	dash_seen = data[17]
	route = data[18]
	gate = data[19]
	station = data[20]
	on_pad = data[21]
	pad_seconds = data[22]
	pad_lap = data[23]
	burn = data[24]
	drift_angle = data[25]
	wait_release = data[26]
	hint = data[27]
	hint_time = data[28]
	landing = data.size() > 29 and data[29]
	boost_latched = data.size() > 30 and data[30]

func notify(message: String, duration := 1.3) -> void:
	hint = message
	hint_time = duration

func reset() -> void:
	airborne = false
	landing = false
	boost_latched = false
	opening = false
	glide = false
	stall = false
	suction = false
	charging = false
	wait_release = false
	wings = 0.0
	altitude = 0.0
	pitch = 0.0
	roll = 0.0
	thrust = 0.0
	dash = 0.0
	drift_angle = 0.0
	flight_time = 0.0
	route = -1
	gate = 0
	station = 0.0
	on_pad = false
	pad_seconds = 0.0
	hint_time = 0.0

func horizontal_speed(car) -> float:
	return Vector2(car.velocity.x, car.velocity.z).length()

func _join_route(car, track: RaceTrack, selected: int) -> void:
	var leg = track.air_routes[selected]
	var heading: Vector3 = leg.axis
	route = selected
	station = maxf(0.0, (car.position - leg.origin).dot(heading))
	gate = 0
	car.yaw = atan2(-heading.x, -heading.z)
	car.velocity = heading * horizontal_speed(car) + Vector3.UP * car.velocity.y
	car.tire_yaw_rate = 0.0
	drift_angle = 0.0
	altitude = maxf(0.0, car.position.y - leg.origin.y)
	hint_time = 0.0

func _launch(car, pressed: bool) -> void:
	airborne = true
	landing = false
	pressure -= 10.0
	flight_time = 0.0
	altitude = 0.1
	car.position.y += altitude
	car.velocity.y = 7.0
	car.slide_amount = 0.0
	car.drift_hold = 0.0
	car.drifting = false
	wait_release = pressed
	on_pad = false
	hint_time = 0.0

func land(car, height: float, delay: float) -> void:
	airborne = false
	boost_latched = boost_latched or car.boost
	landing = false
	cooldown = delay
	car.position.y = height
	car.velocity.y = 0.0
	# Point the wheels down the actual flight path before tyre grip resumes.
	# An air drift may have left the body facing across the direction of travel.
	if car.velocity.length_squared() > 1.0:
		car.yaw = atan2(-car.velocity.x, -car.velocity.z)
	car.wheel_speed = car.velocity.length()
	car.tire_yaw_rate = 0.0
	car.drifting = false
	car.boost = false
	car.turn = 0.0
	pitch = 0.0
	roll = 0.0
	altitude = 0.0
	drift_angle = 0.0
	flight_time = 0.0
	glide = false
	stall = false
	opening = false
	wait_release = false

func read_controls(car, cmd: Array, track: RaceTrack, dt: float) -> void:
	var extended := cmd.size() == INPUT_SIZE
	var steer := clampf(cmd[0], -1.0, 1.0)
	hint_time = maxf(0, hint_time - dt)
	dash_wait = maxf(0, dash_wait - dt)
	cooldown = maxf(0, cooldown - dt)
	dash = move_toward(dash, 0, dt)
	if absf(dash) < 0.00001:
		dash = 0.0
	if not cmd[4]:
		boost_latched = false
	if extended and cmd[8] > wing_seen:
		wing_seen = cmd[8]
		if not landing and (airborne or route < 0 or on_pad):
			opening = not opening
	if extended and absi(cmd[10]) > dash_seen:
		dash_seen = absi(cmd[10])
		if pressure >= 12.0 and dash_wait == 0.0 and not car.drifting and not on_pad and not landing:
			dash = signf(cmd[10]) * DASH_TIME
			dash_wait = 2.0
			pressure -= 12.0
	var speed := horizontal_speed(car)
	var forward := track.forward_at(car.track_s)
	var eligible := track.free_flight or track.has_takeoff_room(car.track_s, speed)
	# F arms the next safe departure, even before clearing a tunnel or reaching
	# rotation speed. A second press cancels it. No gas is spent while waiting.
	var deploy := opening and (airborne or on_pad or (eligible and cooldown <= 0 and pressure >= RESERVE))
	wings = move_toward(wings, float(deploy), dt / DEPLOY)
	if route < 0 and deploy and wings >= 1.0 and not landing:
		var clearance := track.half_width_at(car.track_s) + track.shoulder_width_at(car.track_s) - half_span()
		if not airborne and not car.drifting and absf(car.lateral) <= clearance \
				and car.velocity.dot(forward) >= TAKEOFF:
			_launch(car, cmd[1])
			car.velocity.y += _ground_rate(car, track, car.track_s)
		if airborne and not track.free_flight and car.started_lap and pressure > 0 and car.velocity.dot(forward) > 0:
			var selected := track.air_route_at(car.track_s, car.next_gate)
			if selected >= 0:
				_join_route(car, track, selected)
	charging = false
	suction = not airborne and not on_pad and extended and cmd[9] and pressure > 0.0 and speed > 2.0
	if not airborne:
		thrust = signf(dash) if dash != 0 else steer * smoothstep(12.0, 50.0, speed) * (1.0 if suction else 0.42)
		if pressure <= 0.0:
			thrust = 0.0

func ground_pressure(car, before: float, after: float, dt: float) -> void:
	var rate := 0.0
	if suction:
		rate = -8.0
	elif car.boost:
		rate = -12.0
	elif dash == 0.0 and not car.dirt and before >= 80.0 / 3.6:
		var kmh := before * 3.6
		if car.brake:
			rate = clampf((before - after) / dt * 0.48, 0, 8)
		else:
			rate = 5.0 if kmh >= 280 else (4.0 if kmh >= 220 else (3.0 if kmh >= 150 else 2.0))
	charging = rate > 0 and pressure < 100
	pressure = clampf(pressure + rate * dt, 0, 100)

func dash_offset(yaw: float) -> Vector3:
	return Vector3(cos(yaw), 0, -sin(yaw)) * signf(dash) * (2.5 / DASH_TIME) if dash != 0.0 else Vector3.ZERO

func half_span() -> float:
	return 1.0 + smoothstep(0.2, 1.0, wings) * 2.25

func can_boost() -> bool:
	return pressure > 0.0 and not landing and not boost_latched and (airborne or route < 0 or on_pad)

# Horizontal speed gives the small wings only a fraction of the lift needed
# for level flight. Folding them removes even that fraction.
func _coast_vertical(vertical: float, speed: float, dt: float) -> float:
	var lift := minf(0.20, 0.14 * pow(speed / (240.0 / 3.6), 2)) * wings * cos(roll)
	return maxf(-42.0, vertical - GRAVITY * (1.0 - lift) * dt)

# Follow a continuous descent ending with a shallow flare. Only the vertical
# component is assisted, in the frame of the local surface (including hills).
func _approach_vertical(v: float, height: float, seconds: float, dt: float) -> float:
	var t := maxf(seconds, 0.12)
	var accel := (-6.0 * height / t - 4.0 * v + 2.0 * TOUCHDOWN_SPEED) / t
	var next := v + clampf(accel, -28.0, FLARE_DECEL) * dt
	if seconds < 0.12:
		next = move_toward(v, -TOUCHDOWN_SPEED, FLARE_DECEL * dt)
	return _flare(next, height)

func _flare(v: float, height: float) -> float:
	var max_sink := sqrt(TOUCHDOWN_SPEED ** 2 + 2 * FLARE_DECEL * maxf(0, height - 0.12))
	return maxf(-max_sink, v)

func _ground_rate(car, track: RaceTrack, s: float) -> float:
	var tangent := track.surface_forward_at(s)
	var grade := tangent.y / maxf(0.01, Vector2(tangent.x, tangent.z).length())
	return grade * car.velocity.dot(track.forward_at(s))

# Free flight has no designated runway. Never brake the fall over open water
# or pull a car up to the deck of a bridge it is passing underneath.
func _practice_surface(car, track: RaceTrack) -> Vector2:
	for leg in track.air_routes:
		if leg.pad_end <= 0.0:
			continue
		var d: Vector3 = car.position - leg.origin
		var along := d.dot(leg.axis)
		if along >= leg.pad_start and along <= leg.pad_end and absf(d.dot(leg.right)) < 15.0 and d.y >= 0.0:
			return Vector2(d.y, 0.0)
	var p := track.landing_surface(car.position)
	if p.x >= 0 and absf(p.y) <= track.half_width_at(p.x):
		return Vector2(car.position.y - track.position_at(p.x).y, _ground_rate(car, track, p.x))
	return Vector2(-1.0, 0.0)

func fly(car, cmd: Array, track: RaceTrack, dt: float) -> void:
	flight_time += dt
	var speed := horizontal_speed(car)
	var steer := clampf(cmd[0], -1, 1)
	var low := not track.free_flight and route < 0
	var brake: bool = cmd[7] or (cmd.size() == INPUT_SIZE and cmd[9])
	if not cmd[1]:
		wait_release = false
	var elevator := (1.0 if cmd[1] and not wait_release else 0.0) - float(cmd[2])
	var vertical: float = car.velocity.y
	var height := altitude
	var surface_rate := 0.0
	var to_touch := INF
	var auto_approach := false
	if low:
		surface_rate = _ground_rate(car, track, car.track_s)
		var left := minf(track.flight_seconds - flight_time, track.flight_left(car.track_s) / maxf(speed, 1))
		to_touch = left - 0.16
		auto_approach = to_touch <= 1.6
	elif route >= 0:
		var leg = track.air_routes[route]
		to_touch = leg.touchdown_time(self, car)
		auto_approach = landing or to_touch <= maxf(2.2, 7.5 * height / maxf(speed, 35))
	else:
		var surface := _practice_surface(car, track)
		height = surface.x
		surface_rate = surface.y
		if height < 0:
			landing = false
	var relative := vertical - surface_rate
	var near_surface := height >= 0 and relative < -0.1 and height < maxf(3.0, relative * relative / (2 * FLARE_DECEL) + 0.5)
	if auto_approach or (near_surface and (low or track.free_flight)):
		landing = true
	if landing and cmd[4]:
		boost_latched = true
	stall = speed < STALL and not landing
	car.boost = cmd[4] and can_boost() and not brake and opening
	# The initial lift pulse is paid for at launch. In free flight releasing
	# both power controls then relinquishes the duct fan's altitude hold.
	var coasting: bool = track.free_flight and flight_time > 1.0 and not cmd[1] and not car.boost
	glide = not landing and (not opening or pressure <= 0 or stall or coasting)
	car.brake = brake
	car.drifting = cmd[3] and not glide and not landing
	car.dirt = false
	car.turn = move_toward(car.turn, steer * 0.28, dt * 1.6)
	var load := maxf(absf(steer), maxf(float(car.boost), absf(elevator) * 0.55))
	var flow := 0.0 if landing else (0.0 if glide else 0.75) + 8.25 * load
	pressure = maxf(0, pressure - flow * dt)
	if pressure <= 0.0:
		car.boost = false
		glide = not landing
	burn = lerpf(burn, maxf(0.75, flow), dt * 1.3)
	var authority := 1.0 if pressure > 0 else 0.20
	thrust = 0.0 if landing else (signf(dash) if dash != 0 else steer * authority)
	var target_roll := -steer * (0.28 if low else 0.68) * wings
	roll = move_toward(roll, target_roll, 1.9 * dt)
	var travel_yaw: float = car.yaw - drift_angle
	drift_angle = move_toward(drift_angle, -steer * 0.72 if car.drifting else 0.0, dt * 2.7)
	var target_rate := steer * authority * lerpf(1.06, 0.62, speed / 105.6)
	if car.drifting:
		target_rate *= 0.65
	car.tire_yaw_rate = move_toward(car.tire_yaw_rate, target_rate, dt * 4.2)
	travel_yaw += (car.impact_spin - car.tire_yaw_rate) * dt
	if low:
		# Follow the road's change of bearing while preserving the pilot's
		# steering across it. This also keeps a bend from becoming a wall hit.
		var tangent := track.forward_at(car.track_s)
		var ahead := track.forward_at(car.track_s + speed * dt)
		var turn := tangent.signed_angle_to(ahead, Vector3.UP)
		var offset := wrapf(travel_yaw - atan2(-tangent.x, -tangent.z), -PI, PI)
		travel_yaw += turn - offset * minf(1, dt * 4.0)
	elif route >= 0 and landing:
		travel_yaw = track.air_routes[route].approach_heading(car, travel_yaw, dt)
	car.yaw = wrapf(travel_yaw + drift_angle, -PI, PI)

	# A powered duct fan holds cruise; diving trades height for airspeed.
	var limit: float = (340.0 if low else 380.0) / 3.6 * car.power_factor()
	# A boosted car can lift off faster than the low-flight speed limit.
	limit = maxf(limit, speed - 10.0 * dt)
	if brake:
		speed = move_toward(speed, minf(speed, 20.0), dt * 22)
	elif car.boost:
		speed += dt * 21
	elif not glide and not landing:
		var cruise: float = track.air_routes[route].cruise_speed if route >= 0 else 240.0 / 3.6
		var drag := 3.3 if route >= 0 else 0.85
		speed = move_toward(speed, cruise, dt * (5.0 if speed < cruise else drag))
	else:
		speed = move_toward(speed, minf(speed, 20.0), dt * 1.5)
	if not landing:
		speed -= dt * GRAVITY * sin(pitch)
	speed = minf(limit, speed)
	var target := elevator * speed * 0.44
	if flight_time < 1.0 and opening:
		target = maxf(target, 14.0)
	if landing:
		if auto_approach:
			relative = _approach_vertical(relative, height, to_touch, dt)
		else:
			relative = _flare(relative - GRAVITY * dt, height)
		vertical = surface_rate + relative
	elif glide:
		vertical = _coast_vertical(vertical, speed, dt)
	else:
		if low:
			if absf(elevator) < 0.05:
				target = (track.flight_ceiling * 0.8 - altitude) * 2.0
			target = surface_rate + clampf(target, -10, (track.flight_ceiling - altitude) * 3.0)
		elif route >= 0:
			target = track.air_routes[route].guide(car, elevator, target)
		var lift := smoothstep(0.1, 1.0, wings)
		vertical = move_toward(vertical, target, dt * (38.0 if low else 26.0) * lift)
		vertical -= (1.0 - lift) * GRAVITY * dt
	var motion := Vector3(-sin(travel_yaw) * speed, vertical, -cos(travel_yaw) * speed)
	car.velocity = motion.limit_length(limit)
	var nose := atan2(vertical, maxf(speed, 1))
	if landing:
		nose = lerpf(atan2(surface_rate, maxf(speed, 1)), nose, smoothstep(0.0, 5.0, height))
	pitch = move_toward(pitch, clampf(nose, -0.55, 0.55), 1.15 * dt)

func low_flight(car, track: RaceTrack) -> void:
	var floor_y := track.position_at(car.track_s).y
	altitude = clampf(car.position.y - floor_y, 0.0, track.flight_ceiling)
	car.position.y = floor_y + altitude
	if altitude <= 0.001 or flight_time >= track.flight_seconds or track.flight_left(car.track_s) <= 0.0:
		land(car, floor_y, REARM)

func practice_flight(car, track: RaceTrack) -> bool:
	if not track.flight_bounds.has_point(Vector2(car.position.x, car.position.z)):
		return false
	if track.flight_obstructed(car.position, half_span()):
		return false
	for i in track.air_routes.size():
		var leg = track.air_routes[i]
		if leg.pad_end > 0.0 and leg.practice_touchdown(car):
			route = i
			return true
	var projection := track.landing_surface(car.position)
	var above_road := projection.x >= 0 and absf(projection.y) <= track.half_width_at(projection.x)
	var surface := track.position_at(projection.x).y if above_road else 0.0
	altitude = maxf(0, car.position.y - surface)
	if car.position.y > 450.0:
		car.position.y = 450.0
		car.velocity.y = minf(0, car.velocity.y)
	var closing: float = _ground_rate(car, track, projection.x) - car.velocity.y if above_road else 0.0
	if above_road and closing > 0 and car.position.y <= surface and surface - car.position.y <= closing / 60.0 + 0.02:
		car.track_s = projection.x
		car.lateral = projection.y
		land(car, surface, 0.3)
		car.safe_s = projection.x
		car.safe_lane = projection.y
	return car.position.y > 0.0
