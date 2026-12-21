extends SceneTree
## Run with Godot --headless --path . --script res://tools/verify_aero.gd
## Exercises production inputs, contact substeps, gate counting and reconciliation.

var _failures := 0
var _spec := CarCatalog.get_car("tesla_roadster_rocket")

func _expect(ok: bool, reason: String) -> void:
	if not ok:
		_failures += 1
		push_error(reason)

func _initialize() -> void:
	_expect(_spec.aero, "AERO must not fall back to the first car")
	if not _spec.aero:
		quit(1)
		return
	for course in TrackCatalog.TRACKS:
		var track: RaceTrack = course.course.instantiate()
		var sim := RacerSim.new(track, 1)
		if course.free_flight:
			_ground(sim)
			_grid_to_runway(sim)
			for path in track.air_routes:
				_shortcut(sim, path, true)
				_shortcut(sim, path, false)
			_practice(sim)
			_glide_and_flare(sim)
		else:
			_low_altitude(sim)
		track.free()
	print("AERO checks: %d failure(s)" % _failures)
	quit(1 if _failures else 0)

func _ground(sim: RacerSim) -> void:
	var car := sim.spawn(_spec, 0)
	var old := sim.spawn(CarCatalog.CARS[0], 1)
	var pickup := NitroPickups.new()
	pickup.setup(sim.track, PackedVector2Array([Vector2(car.track_s, car.lateral)]), false)
	pickup.collect({1: car}, {1: car.position}, 0.1)
	_expect(pickup.respawns[0] == 0 and car.aero.pressure == 50, "AERO collected a nitrogen bottle")
	pickup.free()
	_expect(old.serialize().size() == 35, "Legacy car snapshot changed")
	sim._place(car, 220, 0)
	car.velocity = sim.track.forward_at(220) * 50
	var normal := sim.spawn(_spec, 1)
	normal.apply_snapshot(car.serialize())
	for i in 15:
		var cmd := [0.35, true, false, false, false, true, 0, false, 0, false, 0]
		sim.step(normal, cmd, i * RacerSim.STEP)
		cmd[9] = true
		sim.step(car, cmd, i * RacerSim.STEP)
	var ratio := normal.tire_yaw_rate / car.tire_yaw_rate
	_expect(ratio > 0.70 and ratio < 0.8 and car.aero.pressure < 50, "Grip did not tighten the turn")
	_expect(normal.aero.pressure > 50, "Driving did not compress air")
	sim._place(car, 270, 0)
	var start := car.position
	for i in 24:
		sim.step(car, [0.0,false,false,false,false,true,0,false,0,false,1], i * RacerSim.STEP)
	_expect(absf(start.distance_to(car.position) - 2.5) < 0.02, "Dash was lost or repeated")
	print("Grip radius ratio %.3f, dash %.2f m" % [ratio, start.distance_to(car.position)])

func _grid_to_runway(sim: RacerSim) -> void:
	# Arm before crossing the start line. The front row must be able to lift
	# off before the blue approach, pass both gates and merge without a reset.
	var path = sim.track.air_routes[0]
	for slot in 3:
		var car := sim.spawn(_spec, slot)
		var took_off := false
		var entered := false
		var merged := false
		var charge_at_entry := 0.0
		for i in 2100:
			var previous_speed := car.aero.horizontal_speed(car)
			var pressure := car.aero.pressure
			sim.step(car, [0.0,true,false,false,false,true,0,false,1,false,0], i * RacerSim.STEP)
			if car.flying() and car.track_s < path.entry - 270:
				took_off = true
			if car.aero.route == 0 and not entered:
				entered = true
				charge_at_entry = pressure - car.aero.pressure
			if entered and car.aero.route < 0:
				merged = car.penalty == 0 and car.track_s >= path.exit_s and car.wheel_speed > 45.0 \
					and absf(previous_speed - car.velocity.length()) < 1.0
				break
		_expect(took_off and entered and charge_at_entry < 1, "Failed to join shortcut from low flight")
		_expect(merged, "Lost momentum or reset at runway merge, grid slot %d" % slot)

func _low_altitude(sim: RacerSim) -> void:
	var track := sim.track
	var start := 45.0 if track.flight_zones.is_empty() else track.flight_zones[0].x + 5.0
	var car := sim.spawn(_spec, 0)
	sim._place(car, start, 0)
	car.velocity = track.forward_at(start) * 60
	var peak := 0.0
	for i in 720:
		var right := RacerSim.forward(car.yaw).cross(Vector3.UP)
		var steer := clampf(-car.lateral * 0.08 + track.forward_at(car.track_s + 15).dot(right) * 2.5, -1, 1)
		sim.step(car, [steer,true,false,false,false,true,0,false,1,false,0], i * RacerSim.STEP)
		peak = maxf(peak, car.aero.altitude)
		if peak > 0 and not car.flying():
			break
	_expect(peak <= track.flight_ceiling + 0.001 and not car.flying(), "Low flight exceeded the track limits")
	_expect((peak > 2.0) == (track.flight_ceiling > 0), "Unexpected takeoff eligibility on " + track.name)

func _shortcut(sim: RacerSim, path, succeed: bool) -> void:
	var car := sim.spawn(_spec, 0)
	sim._place(car, path.entry - 155.0, 0)
	car.velocity = path.axis * (240.0 / 3.6)
	car.started_lap = true
	car.next_gate = path.checkpoint
	car.aero.pressure = 80
	var token := 1
	var launched := false
	var shadow: RacerSim.Car
	for i in 2400:
		var steer := 0.0
		var a := car.aero
		if a.route >= 0:
			launched = true
			if path.kind == 0 and not succeed:
				steer = 0.6
			if path.kind == 1 and succeed:
				if a.station > 402 and token == 1:
					token += 1
				if a.station > 493 and token == 2:
					token += 1
				if a.station > 510:
					var side: float = (car.position - path.origin).dot(path.right)
					var aim := 24.0 if a.station < 740.0 else 0.0
					steer = clampf((aim - side) * 0.07 - car.velocity.dot(path.right) * 0.067, -0.65, 0.65)
			if path.kind == 2 and a.on_pad and a.pad_seconds >= 1.51 and succeed:
				token = 2
			if shadow == null and a.station > 215:
				shadow = sim.spawn(_spec, 0)
				shadow.apply_snapshot(car.serialize())
		var cmd := [steer,true,false,false,false,true,0,false,token,false,0]
		if a.landing or a.boost_latched:
			cmd[4] = true
		var last_height := a.altitude
		var was_airborne := a.airborne
		sim.step(car, cmd, i * RacerSim.STEP)
		if succeed and was_airborne and not a.airborne:
			_expect(last_height < 0.15 and car.velocity.dot(path.axis) > 40.0, "Abrupt landing on " + path.title)
		if cmd[4] and car.boost:
			_expect(false, "Forward boost during approach on " + path.title)
			return
		if shadow:
			sim.step(shadow, cmd, i * RacerSim.STEP)
			if shadow.position.distance_to(car.position) > 0.001:
				_expect(false, "Divergent replay on " + path.title)
				return
		if launched and a.route < 0:
			var crossed: bool = car.track_s >= path.exit_s - 0.1
			_expect(crossed == succeed and not car.flying(), "Invalid path result for " + path.title)
			_expect(car.next_gate == path.checkpoint + 1, "Skipped shared gate " + path.title)
			if succeed:
				_expect(car.penalty == 0, "Penalty for completing " + path.title)
				if path.kind == 2:
					_expect(a.pad_lap == car.laps, "Missing platform charge")
			else:
				_expect(car.penalty > 0 and is_equal_approx(car.track_s, car.safe_s), "Unsafe respawn")
				_expect(car.velocity.dot(sim.track.forward_at(car.track_s)) > 30.0, "Automatic recovery stopped the car")
			return
	_expect(false, "Did not return from " + path.title)

func _practice(sim: RacerSim) -> void:
	sim.track.free_flight = true
	var car := sim.spawn(_spec, 0)
	sim._place(car, 100, 0)
	car.velocity = sim.track.forward_at(100) * 62
	car.aero.pressure = 100
	for i in 175:
		sim.step(car, [0.0,true,false,false,false,true,0,false,1,false,0], i * RacerSim.STEP)
	_expect(car.flying() and not car.started_lap, "Practice entered lap timing or failed to fly")
	var route = sim.track.air_routes[2]
	car.position = route.point(route.pad_start + 5, 0, 0.3)
	car.velocity = route.axis * 63.0 + Vector3.DOWN
	car.yaw = atan2(-route.axis.x, -route.axis.z)
	for i in 250:
		sim.step(car, [0.0,true,false,false,false,true,0,false,1 if i < 105 else 2,false,0], 3 + i * RacerSim.STEP)
	_expect(car.flying() and car.aero.route == -1 and car.aero.altitude > 1, "Platform relaunch failed")
	sim.step(car, [0.0,false,false,false,false,true,1,false,2,false,0], 10)
	_expect(not car.flying() and not car.aero.opening and car.aero.wings == 0, "Reset left wings deployed")

func _glide_and_flare(sim: RacerSim) -> void:
	var drops: Array[float] = []
	for initial in [0.0, 70.0, 0.01, 0.0]:
		var car := sim.spawn(_spec, 0)
		sim._place(car, 100, 0)
		var a := car.aero
		a.airborne = true
		a.flight_time = 3.0
		a.pressure = initial
		a.opening = drops.size() < 3
		a.wings = float(a.opening)
		a.altitude = 100
		car.position.y += a.altitude
		car.velocity = Vector3.RIGHT * (240.0 / 3.6)
		var start := car.position
		for i in 120:
			sim.step(car, [0.0,false,false,false,initial == 0.01,true,0,false,0,false,0], i * RacerSim.STEP)
			if car.boost:
				_expect(false, "Empty tank kept firing")
				return
		drops.append(start.y - car.position.y)
		_expect(a.glide and car.position.x - start.x > 120, "Lost forward momentum")
	_expect(drops[0] > 16 and drops[0] < drops[3] and drops[3] < 20.0, "Glide should be just slower than falling")
	_expect(absf(drops[0] - drops[1]) < 0.1 and absf(drops[2] - drops[0]) < 0.1, "Unpowered flight held altitude")
	print("Drop in two seconds at 240 km/h: open %.2f m, folded %.2f m" % [drops[0], drops[3]])

	var pilot := sim.spawn(_spec, 0)
	sim._place(pilot, 140, 0)
	pilot.aero.airborne = true
	pilot.aero.opening = true
	pilot.aero.wings = 1.0
	pilot.aero.flight_time = 4.0
	pilot.position.y += 2.5
	pilot.velocity = Vector3(65, -7, 0)
	var held := [0.0,true,false,false,true,true,0,false,0,false,0]
	var last_sink := 0.0
	for i in 75:
		if pilot.flying():
			last_sink = -pilot.velocity.y
		sim.step(pilot, held, i * RacerSim.STEP)
		if pilot.boost:
			_expect(false, "Held boost leaked through touchdown")
			return
	_expect(not pilot.flying() and last_sink < 2.4 and pilot.velocity.x > 55, "Landing flare failed")
	held[4] = false
	sim.step(pilot, held, 1.3)
	held[4] = true
	sim.step(pilot, held, 1.32)
	_expect(pilot.boost, "Fresh press did not re-arm boost")
