extends RefCounted
## A shortcut joins two gates of the ground race. Its centreline never changes
## the main road's projection, spawn points or the trajectories used by AI.
var kind: int
var title: String
var recommended: int
var cruise_speed: float
var entry: float
var exit_s: float
var checkpoint: int
var origin: Vector3
var axis: Vector3
var right: Vector3
var length: float
var gates: Array[Vector3] = []
var gwidth: Array[float] = []
var gheight: Array[float] = []
var pad_start := 0.0
var pad_end := 0.0

func _init(index: int, a: Vector3, b: Vector3, start: float, finish: float, cp: int) -> void:
	kind = index
	title = ["飞越海湾", "针眼峡谷", "海上接力"][kind]
	recommended = [35, 50, 65][kind]
	# Hold a little less speed through the narrow pass and into the sun.
	cruise_speed = (225.0 if index != 2 else 240.0) / 3.6
	origin = a
	length = a.distance_to(b)
	axis = a.direction_to(b)
	right = axis.cross(Vector3.UP)
	entry = start
	exit_s = finish
	checkpoint = cp
	match kind:
		0:
			_gate(275, 0, 24, 62, 42)
			_gate(602, 0, 24, 62, 42)
		1:
			_gate(255, 0, 27, 44, 32)
			_gate(485, 0, 21, 4.5, 28)
			_gate(740, 24, 20, 38, 34)
		2:
			pad_start = 560.0
			pad_end = 985.0
			_gate(300, 0, 23, 52, 36)
			_gate(1230, 0, 23, 52, 36)

func _gate(s: float, x: float, y: float, width: float, height: float) -> void:
	gates.append(point(s, x, y))
	gwidth.append(width)
	gheight.append(height)

func point(distance: float, side := 0.0, rise := 0.0) -> Vector3:
	return origin + axis * distance + right * side + Vector3.UP * rise

func touchdown_time(a, car) -> float:
	var pad: bool = kind == 2 and a.pad_seconds < 1.5
	if a.gate < (1 if pad else gates.size()):
		return INF
	var threshold := pad_start + 55.0 if pad else length - 25.0
	return (threshold - a.station) / maxf(1.0, car.velocity.dot(axis))

func approach_heading(car, heading: float, dt: float) -> float:
	# Steer back toward the runway before touching down, rather than testing a
	# narrower strip again after the wheels are already rolling.
	var side: float = (car.position - origin).dot(right)
	var aim := axis - right * clampf(side / 78.0, -0.35, 0.35)
	return lerp_angle(heading, atan2(-aim.x, -aim.z), minf(1.0, dt * 4.0))

func guide(car, elevator: float, target: float) -> float:
	if absf(elevator) > 0.05:
		return target
	var cruise := 26.0 if kind == 1 else 22.0
	return clampf((cruise - (car.position.y - origin.y)) * 1.4, -16, 16)

func runway_drive(car, command: Array, dt: float) -> void:
	var a = car.aero
	var speed: float = a.horizontal_speed(car)
	car.brake = command[2] or command[7]
	car.boost = command[4] and not car.brake and a.can_boost()
	var before := speed
	if car.brake:
		speed = maxf(0, speed - car.spec.braking * dt)
	elif car.boost:
		speed = move_toward(speed, 365.0 / 3.6, 21 * dt)
	elif command[1] and a.on_pad:
		speed = move_toward(speed, 300.0 / 3.6, 7 * dt)
	else:
		speed = maxf(0, speed - 1.4 * dt)
	a.ground_pressure(car, before, speed, dt)
	car.turn = clampf(command[0], -1, 1) * 0.13
	car.velocity = (axis + right * car.turn).normalized() * speed
	if a.on_pad and a.opening and a.wings >= 1.0 and speed >= 50.0 and a.pressure >= 30 and a.pad_seconds >= 1.5:
		a._launch(car, command[1])

func _through(car, idx: int) -> bool:
	var delta: Vector3 = car.position - gates[idx]
	var span: float = car.aero.half_span()
	return absf(delta.dot(right)) + span <= gwidth[idx] * 0.5 \
		and absf(delta.y + 0.7) + 0.75 <= gheight[idx] * 0.5

func cave_clear(at: Vector3, span: float) -> bool:
	var d := at - gates[1]
	var taper := clampf((absf(d.dot(axis)) - 4.9) / 60.0, 0, 1)
	return absf(d.dot(right)) + span <= gwidth[1] * 0.5 + taper * 15.7 \
		and absf(d.y + 0.7) + 0.75 <= gheight[1] * 0.5 + taper * 8

func practice_touchdown(car) -> bool:
	var delta: Vector3 = car.position - origin
	var distance := delta.dot(axis)
	if distance < pad_start or distance > pad_end or absf(delta.dot(right)) >= 15.0:
		return false
	if delta.y > 0.04 or delta.y < car.velocity.y / 60.0 - 0.01 or car.velocity.y > 0.0 or car.velocity.dot(axis) < 10.0:
		return false
	car.aero.land(car, origin.y, 0.0)
	car.aero.on_pad = true
	car.aero.station = distance
	car.aero.pad_seconds = 0.0
	car.yaw = atan2(-axis.x, -axis.z)
	return true

func advance(car, track: RaceTrack, dt: float) -> bool:
	var a = car.aero
	var delta: Vector3 = car.position - origin
	var s := delta.dot(axis)
	var side := delta.dot(right)
	if s < -5 or absf(side) > 105 or car.position.y < 0.1 or delta.y > 130:
		return false
	if not track.free_flight and a.gate < gates.size() and s >= (gates[a.gate] - origin).dot(axis):
		if not _through(car, a.gate):
			return false
		a.gate += 1
	if kind == 1 and absf(s - 485.0) < 62.5 and not cave_clear(car.position, a.half_span()):
		return false
	if kind == 2:
		if s >= pad_start and s <= pad_end:
			if a.on_pad:
				if absf(side) > 15.0:
					return false
				a.pad_seconds += dt
				if a.pad_seconds >= 1.5 and a.pad_lap != car.laps:
					a.pad_lap = car.laps
					a.pressure = minf(100.0, a.pressure + 20.0)
					a.notify("补气 +20%  ·  再次展翼", 1.0)
			elif delta.y <= 0.04 and a.pad_seconds < 1.5 and absf(side) < 15.0:
				if absf(a.roll) > 0.4 or absf(car.velocity.y) > 18 or car.velocity.dot(axis) <= 0.0:
					return false
				a.land(car, origin.y, 0.0)
				a.on_pad = true
				car.yaw = atan2(-axis.x, -axis.z)
		elif s > pad_end and (a.on_pad or a.pad_seconds < 1.5):
			return false
	if track.free_flight:
		a.station = s
		return true
	if not a.on_pad:
		# The exit runway begins before the merge. Stop descending on touchdown
		# while keeping shortcut progress until the common road actually rejoins.
		if a.airborne and s > length - 60.0 and delta.y <= 0.04 and absf(side) <= track.half_width_at(exit_s):
			a.land(car, origin.y, a.REARM)
			delta.y = 0.0
		a.altitude = maxf(0, delta.y)
		if delta.y < -1.0 or (a.altitude < 0.1 and s > 70 and s < length - 85 \
				and not (kind == 2 and absf(s - pad_start) < 140)):
			return false
	a.station = s
	# Only lateral input changes the pilot's line. Stop an accidental yaw drift
	# after releasing the stick, especially when lining up with the narrow gate.
	if a.airborne and not a.landing and absf(car.turn) < 0.015 and not car.drifting:
		car.yaw = lerp_angle(car.yaw, atan2(-axis.x, -axis.z), dt * 5)
	car.track_s = lerpf(entry, exit_s, clampf(s / length, 0, 1))
	car.progress = car.laps * track.length + car.track_s
	if s >= length:
		if a.gate != gates.size() or a.airborne:
			return false
		a.route = -1
		a.gate = 0
		a.pad_seconds = 0.0
		var margin: float = track.half_width_at(exit_s) - car.footprint().x
		car.lateral = clampf(side, -margin, margin)
		car.track_s = exit_s + (s - length)
		var tangent := track.forward_at(car.track_s)
		car.position = track.position_at(car.track_s) + tangent.cross(Vector3.UP) * car.lateral
		car.velocity = tangent * a.horizontal_speed(car)
		car.yaw = atan2(-tangent.x, -tangent.z)
		car.wheel_speed = car.velocity.length()
		a.notify("航路完成  ·  已汇入公路")
	return true

func guidance(a, car, key: String) -> String:
	var s: float = a.station
	var speed: float = car.velocity.length()
	if kind == 1:
		if s < 490 and s > 485 - speed * 1.35:
			return "%s 收翼  ·  石门 %d m" % [key, maxi(0, ceili(485 - s))]
		if s >= 490 and not a.opening:
			return "%s 立即展翼  ·  右侧出口" % key
		if s > 490 and a.gate == 2:
			return "向右穿过出口  ·  然后左转对准跑道"
	if kind == 2:
		if a.on_pad:
			return "接地补气 %.1f / 1.5 秒  ·  %s 展翼" % [minf(1.5, a.pad_seconds), key]
		if a.pad_seconds < 1.5 and s > pad_start - 250:
			return "平台  ·  松开升降，保持水平 180 km/h 以上"
	if a.gate < gates.size():
		return "%s  ·  航门 %d / %d   %d m" % [title, a.gate + 1, gates.size(), ceili((gates[a.gate] - origin).dot(axis) - s)]
	return "对准跑道  ·  剩余 %d m" % ceili(length - s)
