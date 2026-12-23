extends SceneTree
## Run with Godot 4.6.3 --headless --script res://tools/verify_four_lane_tracks.gd.

const MAPS := [
	["red_salt_basin", 3889.7, 5, 16.8, 18.6],
	["stonegate_canyon", 3764.4, 6, 16.0, 18.8],
	["ochre_wind_ridge", 3730.3, 6, 16.4, 18.4],
	["iron_sand_quarry", 3389.5, 5, 16.2, 18.2],
]

var _failed := false


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var spec := CarSpec.new()
	spec.wheelbase = 2.9
	spec.collision_half_size = Vector2(1.0145, 2.46)
	spec.top_speed = 305.0 / 3.6
	spec.nitro_extra_speed = 20.0 / 3.6
	spec.acceleration = 13.65
	spec.braking = 16.8
	spec.grip = 11.95
	spec.mass_kg = 2480.0
	for map: Array in MAPS:
		var script := load("res://world/tracks/%s/track.gd" % map[0]) as GDScript
		if script == null or not script.can_instantiate():
			_expect(false, "cannot load track %s" % map[0])
			continue
		var track: FourLaneTrack = script.new()
		_test_geometry(track, map)
		if map[0] == "red_salt_basin":
			_test_single_tire(track, spec)
			_test_contacts_and_reset(track, spec)
		if map[0] == "iron_sand_quarry":
			_test_quarry(track)
		track.free()

	var legacy_script := load("res://world/tracks/twilight_ridge/twilight_track.gd") as GDScript
	if legacy_script != null and legacy_script.can_instantiate():
		var legacy: RaceTrack = legacy_script.new()
		_test_legacy(legacy, spec)
		legacy.free()
	else:
		_expect(false, "cannot load Twilight Ridge")
	if not _failed:
		print("Four-lane geometry, wheel contact, challenge events and legacy sand checks passed.")
	quit(1 if _failed else 0)


func _test_geometry(track: FourLaneTrack, map: Array) -> void:
	var title: String = map[0]
	_expect(absf(track.length - float(map[1])) < 0.16, title + " centerline length")
	_expect(track.forward_at(0.0).dot(Vector3.RIGHT) > 0.999, title + " starting direction")
	_expect(track.position_at(0.0).distance_to(track.position_at(track.length - 0.01)) < 0.015,
		title + " closing seam")
	_expect(absf(2.0 * track.half_width_at(130.0) - float(map[3])) < 0.01, title + " regular width")
	var curve := track.curve_at(map[2])
	var apex: float = curve["apex"]
	_expect(absf(2.0 * track.half_width_at(apex) - float(map[4])) < 0.001, title + " expanded width")
	var before: float = curve["start"] - 32.0
	_expect(track.half_width_at(before) > float(map[3]) * 0.5
		and track.half_width_at(before) < float(map[4]) * 0.5, title + " smooth width transition")
	var previous := 0.0
	for station in track.checkpoints:
		_expect(station > previous and station < track.length, title + " checkpoint order")
		previous = station
	print("%s: %.2f m, regular %.1f m, widened %.1f m" % [title, track.length, map[3], map[4]])


func _test_quarry(track: FourLaneTrack) -> void:
	var right := track.curve_at(5)
	var left := track.curve_at(6)
	var gap := float(left["start"]) - float(right["end"])
	_expect(gap > 1.95 and gap < 2.05, "quarry 2 m transition")
	_expect(absf(track.shoulder_width_at_side(right["apex"], 1.0) - 0.85) < 0.01,
		"quarry D05 inner right shoulder")
	_expect(track.shoulder_width_at_side(right["apex"], -1.0) >= 12.9,
		"quarry D05 outer recovery shoulder")
	_expect(absf(track.shoulder_width_at_side(left["apex"], -1.0) - 1.0) < 0.01,
		"quarry D06 inner left shoulder")
	var station := float(right["start"]) - 10.0
	var hint := station
	while station < float(left["end"]) + 10.0:
		for side: float in [-1.0, 1.0]:
			var offset := track.edge_offset(station, side, true) * 0.95
			var projected := track.project(track.road_at(station, offset), hint, 6)
			_expect(absf(projected.x - station) < 0.27 and absf(projected.y - offset) < 0.04,
				"quarry projection along a neighboring rail at %.2f (%s)" % [station, side])
		hint = station
		station += 0.23


func _test_single_tire(track: FourLaneTrack, spec: CarSpec) -> void:
	var sim := RacerSim.new(track)
	var car := sim.spawn(spec, 0)
	var throttle := RacerSim.neutral()
	throttle[1] = true
	throttle[4] = true
	var station := 32.0
	var half_width := track.half_width_at(station)
	sim._place(car, station, half_width - 1.05)
	car.velocity = track.forward_at(station) * (240.0 / 3.6)
	sim.step(car, throttle, RacerSim.STEP, false)
	_expect(not car.dirt and car.boost, "white line remains paved")
	for yaw_sign: float in [-1.0, 1.0]:
		sim._place(car, station, half_width - 1.06)
		car.yaw += yaw_sign * 0.15
		car.velocity = track.forward_at(station) * 20.0
		sim.step(car, throttle, RacerSim.STEP, false)
		_expect(car.dirt and not car.boost and absf(car.lateral) < half_width - 0.25,
			"single front or rear tire cuts boost with center on the road")
	for initial: float in [240.0, 300.0]:
		sim._place(car, station, half_width - 0.80)
		car.velocity = track.forward_at(station) * (initial / 3.6)
		for tick in range(1, 16):
			sim.step(car, throttle, float(tick) * RacerSim.STEP, false)
		var drop := initial - car.velocity.length() * 3.6
		var threshold := 13.0 if initial < 290.0 else 18.0
		_expect(drop >= threshold and car.dirt and not car.boost, "sand slowdown at %d km/h: %.2f" % [initial, drop])
		print("240/300 km/h sand test: %.0f km/h lost %.2f km/h in 250 ms" % [initial, drop])


func _test_contacts_and_reset(track: FourLaneTrack, spec: CarSpec) -> void:
	var sim := RacerSim.new(track)
	var car := sim.spawn(spec, 0)
	var events: Array[Array] = []
	sim.challenge_observer = func(event: StringName, _car: RacerSim.Car, data: Dictionary) -> void:
		events.append([event, data.duplicate()])
	var station := 35.0
	var side := -1.0
	var limit := track.edge_offset(station, side, true) - side * spec.collision_half_size.x
	sim._place(car, station, limit - side * 0.07)
	car.health = 1.0
	car.velocity = track.forward_at(station).cross(Vector3.UP) * side * 30.0
	sim.step(car, RacerSim.neutral(), RacerSim.STEP, false)
	_expect(events.size() == 3 and events[0][0] == &"motion" and events[1][0] == &"boundary"
		and events[2][0] == &"wreck", "swept motion then boundary then wreck")
	if events.size() == 3 and events[1][0] == &"boundary":
		var motion: Dictionary = events[0][1]
		var crash: Dictionary = events[1][1]
		_expect(crash["side"] == -1 and crash["impulse"] / spec.mass_kg > 3.5, "left wall impulse")
		_expect(is_equal_approx(crash["time"], motion["end_time"])
			and crash["time"] > motion["start_time"] and crash["time"] < RacerSim.CONTACT_STEP,
			"contact time truncates the first substep")
		_expect(motion["left_clearance"] <= 0.0 and motion["to"] != motion["attempted_to"],
			"motion excludes wall correction")

	events.clear()
	car = sim.spawn(spec, 0)
	var reset_origin := Vector2(18.0, -0.4)
	sim.challenge_reset_station = func(_car: RacerSim.Car) -> Vector2: return reset_origin
	sim.step(car, RacerSim.neutral(true, 1), 5.0, false)
	sim.step(car, RacerSim.neutral(true, 2), 5.1, false)
	var resets := 0
	for event in events:
		if event[0] == &"reset":
			resets += 1
	_expect(resets == 1 and events[0][1]["kind"] == &"manual", "one successful reset notification")
	_expect(absf(car.track_s - reset_origin.x) < 0.01 and absf(car.lateral - reset_origin.y) < 0.01,
		"successful reset goes to challenge station")


func _test_legacy(track: RaceTrack, spec: CarSpec) -> void:
	var sim := RacerSim.new(track)
	var car := sim.spawn(spec, 0)
	var drive := RacerSim.neutral()
	drive[1] = true
	drive[4] = true
	sim._place(car, 15.0, track.half_width_at(15.0) - 0.80)
	car.velocity = track.forward_at(15.0) * 35.0
	sim.step(car, drive, RacerSim.STEP, false)
	_expect(not car.dirt and car.boost and not track.tire_contact_enabled, "legacy center-based sand")
	_expect(is_equal_approx(track.shoulder_width_at_side(15.0, -1.0), track.shoulder_width_at(15.0)),
		"legacy shoulder remains symmetric")


func _expect(condition: bool, message: String) -> void:
	if not condition:
		_failed = true
		push_error(message)
