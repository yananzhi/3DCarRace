extends SceneTree
## godot --headless --path . --script res://tools/verify_challenge.gd

const Score := preload("res://game/challenge/challenge_score.gd")
const Run := preload("res://game/challenge/challenge_run.gd")
const Markers := preload("res://game/challenge/challenge_markers.gd")

class TestProfile extends DriverProfile:
	var saves := 0

	func load_local() -> void:
		pass

	func save_local() -> void:
		saves += 1

var _failures := 0

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	_test_scoring()
	_test_catalogued_layouts()
	var spec := TrackCatalog.get_track(TrackCatalog.DEFAULT_ID)
	var original := [spec.challenge_reference_seconds, spec.challenge_rings, spec.challenge_medals]
	spec.challenge_reference_seconds = 100.0
	spec.challenge_rings = PackedVector2Array([Vector2(20, 0), Vector2(210, 0), Vector2(720, 0), Vector2(1600, 0)])
	spec.challenge_medals = PackedVector3Array([
		Vector3(30, 0, 10), Vector3(220, 0, 20), Vector3(440, 0, 10), Vector3(605, 0, 20),
		Vector3(810, 0, 45), Vector3(1100, 0, 10), Vector3(1450, 0, 20), Vector3(1650, 0, 45)])
	_test_race_entry(spec)
	_test_challenge_physics(spec)
	_test_finish_boundary(spec)
	spec.challenge_reference_seconds = original[0]
	spec.challenge_rings = original[1]
	spec.challenge_medals = original[2]
	print("CHALLENGE_VERIFY failures=%d" % _failures)
	await process_frame
	quit(0 if _failures == 0 else 1)

func _test_catalogued_layouts() -> void:
	for id: String in ["red_salt_basin", "stonegate_canyon", "ochre_wind_ridge", "iron_sand_quarry"]:
		var course := TrackCatalog.find_track(id)
		if not _expect(course != null and course.has_challenge(), "calibrated challenge in catalog: " + id):
			continue
		var track := course.course.instantiate() as RaceTrack
		var sim := RacerSim.new(track, 1)
		var car := sim.spawn(CarCatalog.get_car(Score.CAR_ID), 0)
		var run := Run.new(track, course, car)
		var first_half := 0
		var last_quarter := 0
		for target in run.targets:
			if target.station <= track.length * 0.5:
				first_half += target.points
			if target.station >= track.length * 0.75:
				last_quarter += target.points
		_expect(run.valid and first_half <= 150 and last_quarter >= 60, "route and target distribution: " + id)
		track.free()

func _test_scoring() -> void:
	var examples := [
		[94_000, 1_000_000, 2, 2, 1, 2, 2, 741, "B"],
		[109_000, 1_000_000, 3, 3, 2, 4, 0, 795, "A"],
		[50_000, 500_000, 2, 1, 1, 2, 1, 401, "C"],
		[76_000, 850_000, 3, 3, 1, 3, 0, 820, "A"],
		[93_000, 1_000_000, 3, 3, 1, 4, 0, 922, "S"],
		[95_000, 1_000_000, 3, 3, 1, 4, 1, 861, "A"],
		[170_000, 800_000, 3, 3, 1, 3, 1, 185, "D"],
	]
	for row: Array in examples:
		var result := Score.evaluate(100_000, row[0], row[1], row[2], row[3], row[4],
			row[5], row[6], 0)
		_expect(result["score"] == row[7] and result["grade"] == row[8], "design score %d" % row[7])
	var capped := Score.evaluate(100_000, 45_000, 500_000, 3, 3, 2, 4, 1, 0)
	_expect(capped["score"] == 460 and capped["cap_reduction"] == 150, "progress cap before collision penalty")
	_expect(Score.limit_seconds(100_001) == 171 and Score.limit_seconds(100_000) == 170, "ceiling of deadline")
	var finish := Score.evaluate(100_000, 95_000, 1_000_000, 3, 3, 1, 4, 1, 1, Score.FINISHED)
	var faster := Score.evaluate(100_000, 95_000, 1_000_000, 3, 3, 1, 4, 1, 0, Score.FINISHED)
	var stopped := Score.evaluate(100_000, 90_000, 999_999, 3, 3, 2, 4, 0, 0, Score.STOPPED)
	_expect(finish["pace_ms"] == 96_000 and Score.better(faster, finish), "reset penalty and best order")
	_expect(not Score.better(stopped, faster) and not Score.better(faster, faster), "DNF and exact ties keep the current best")

func _test_race_entry(spec: TrackSpec) -> void:
	var game: DuskGame = preload("res://main.tscn").instantiate()
	var profile := TestProfile.new()
	profile.body_damage = false
	game.profile = profile
	root.add_child(game)
	_press(game.menu, "技巧挑战赛")
	_expect(game.page == "challenge_tracks", "home entry opens track list")
	_press(game.menu, "开始挑战")
	var race := game.race
	if not _expect(race != null and race.challenge != null, "track card launches a challenge"):
		game.queue_free()
		return
	race.set_physics_process(false)
	race.set_process(false)
	var car: RacerSim.Car = race.cars[race.id]
	_expect(car.spec.id == Score.CAR_ID and race.cars.size() == 1 and race.sim.target_laps == 1,
		"fixed single-car one-lap roster")
	_expect(is_equal_approx(car.nitro, 1.50) and race.sim.body_damage and race.pickups.positions.is_empty(),
		"challenge start charge, fixed damage, no refill bottles")
	_expect(not profile.body_damage and profile.car_id != Score.CAR_ID and not race._rec_session,
		"challenge leaves garage settings and replay session alone")
	_expect(race.stage == RoadRace.Stage.COUNTDOWN and race.elapsed == 0.0, "countdown starts before timer")
	race.starts_in = RacerSim.STEP
	race._physics_process(0.0)
	for i in 4000:
		if Score.progress_percent(race.challenge.snapshot(race.elapsed)) >= 50:
			break
		_drive_tick(race, car)
	var driving := race.challenge.snapshot(race.elapsed)
	_expect(Score.progress_percent(driving) == 50, "real motion reaches half route")
	_expect(driving["copper"] > 0 and driving["rings"] > 0, "real motion crosses a medal and skill ring")
	var frozen := race.elapsed
	race.toggle_pause()
	race._physics_process(0.0)
	_expect(race.elapsed == frozen, "challenge pause freezes the running clock")
	_press(race.hud.overlay, "结束并结算")
	_press(race.hud.overlay, "确认结算")
	_expect(race.stage == RoadRace.Stage.RESULTS and race.challenge.result["reason"] == Score.STOPPED,
		"pause action settles partial result")
	_expect(not profile.challenge_history(spec).has("best")
		and profile.challenge_history(spec)["recent"] == race.challenge.result, "partial result saved as recent")
	_press(race.hud.overlay, "返回挑战列表")
	_press(game.menu, "最近一次")
	_expect(game.page == "challenge_recent", "recent result card can be opened")
	_press(game.menu, "开始挑战")
	race = game.race
	race.set_physics_process(false)
	race.set_process(false)
	car = race.cars[race.id]
	race.starts_in = RacerSim.STEP
	race._physics_process(0.0)
	for i in 8000:
		if race.stage == RoadRace.Stage.RESULTS:
			break
		_drive_tick(race, car)
	_expect(race.challenge.result.get("reason") == Score.FINISHED
		and Score.progress_percent(race.challenge.result) == 100, "real lap crosses every checkpoint and finishes")
	_expect(profile.challenge_history(spec).has("best") and profile.laps.is_empty(),
		"best finish saved independently from the time trial")
	game.queue_free()

func _drive_tick(race: RoadRace, car: RacerSim.Car) -> void:
	var tangent := race.track.forward_at(car.track_s)
	var right := tangent.cross(Vector3.UP)
	car.velocity = tangent * 42.0 - right * (car.lateral * 2.0)
	car.yaw = atan2(-tangent.x, -tangent.z)
	race._physics_process(0.0)

func _test_challenge_physics(spec: TrackSpec) -> void:
	var track := spec.course.instantiate() as RaceTrack
	var sim := RacerSim.new(track, 1)
	var car := sim.spawn(CarCatalog.get_car(Score.CAR_ID), 0)
	var room := track.half_width_at(36) + track.shoulder_width_at(36)
	sim._place(car, 36.0, room - car.spec.collision_half_size.x - 0.03)
	var run := Run.new(track, spec, car)
	var markers := Markers.new()
	markers.setup(run, track)
	_expect(markers.get_child_count() == 12, "markers create four physical-looking rings and eight medals")
	markers.free()
	sim.challenge_observer = run.observe
	sim.challenge_reset_station = run.reset_station
	var right := track.forward_at(car.track_s).cross(Vector3.UP)
	for step in range(1, 4):
		car.velocity = right * 11.0
		sim.step(car, RacerSim.neutral(), step * RacerSim.STEP, false)
		run.end_step(step * RacerSim.STEP)
	_expect(run.snapshot(3 * RacerSim.STEP)["impacts"] == 1, "successive real impacts against the same rail count once")
	car.nitro = 1.1
	var health := car.health
	sim.step(car, RacerSim.neutral(true, 1), 4 * RacerSim.STEP, false)
	run.end_step(4 * RacerSim.STEP)
	_expect(car.health == health and is_equal_approx(car.nitro, 1.10), "real manual reset keeps damage and charge")
	_expect(run.snapshot(4 * RacerSim.STEP)["resets"] == 1, "real manual reset costs one second")
	var trace := Run.new(track, spec, car)
	for s in range(-6, 35):
		_feed(trace, track, car, s, s + 1, 1.0 + (s + 6) / 60.0, 1.0 + (s + 7) / 60.0, 3.5)
	for s in range(35, 16, -1):
		_feed(trace, track, car, s, s - 1, 2.0 + (35 - s) / 60.0, 2.0 + (36 - s) / 60.0)
	for s in range(16, 36):
		_feed(trace, track, car, s, s + 1, 3.0 + (s - 16) / 60.0, 3.0 + (s - 15) / 60.0)
	var passed := trace.snapshot(4.0)
	_expect(passed["rings"] == 0 and passed["copper"] == 0, "reverse and repeat passages cannot recover missed markers")
	_expect(Score.progress_percent(passed) > 0, "missed targets do not block route progress")
	var jump := Run.new(track, spec, car)
	for s in range(-6, 9):
		_feed(jump, track, car, s, s + 1, 1.0 + (s + 6) / 60.0, 1.0 + (s + 7) / 60.0)
	var before_jump := int(jump.snapshot(2.0)["progress"])
	_feed(jump, track, car, 9.0, 19.0, 2.0, 2.01)
	_feed(jump, track, car, 19.0, 21.0, 2.02, 2.03)
	_expect(jump.snapshot(2.04)["progress"] == before_jump and jump.snapshot(2.04)["rings"] == 0,
		"projection jump cannot credit a target or distance")
	var penalty := Run.new(track, spec, car)
	penalty.observe(&"boundary", car, {"time": 1.0, "side": 1, "impulse": car.spec.mass_kg * 4.0})
	penalty.end_step(1.0)
	_feed(penalty, track, car, 34, 35, 1.05, 1.06, 0.0, 0.40)
	penalty.observe(&"boundary", car, {"time": 1.1, "side": 1, "impulse": car.spec.mass_kg * 4.0})
	penalty.observe(&"boundary", car, {"time": 1.11, "side": -1, "impulse": car.spec.mass_kg * 4.0})
	penalty.end_step(1.11)
	_expect(penalty.snapshot(1.11)["impacts"] == 3, "quick separated same-side impact and opposite side both count")
	sim._place(car, 36.0, room - car.spec.collision_half_size.x - 0.03)
	car.health = 2.0
	var wreck := Run.new(track, spec, car)
	sim.challenge_observer = wreck.observe
	car.velocity = right * 12.0
	sim.step(car, RacerSim.neutral(), 2.0, false)
	wreck.end_step(2.0)
	_expect(wreck.result.get("reason") == Score.WRECKED and wreck.result.get("impacts") == 1,
		"lethal physical contact stops immediately and counts as a hit")
	track.free()

func _test_finish_boundary(spec: TrackSpec) -> void:
	var track := spec.course.instantiate() as RaceTrack
	var sim := RacerSim.new(track, 1)
	var car := sim.spawn(CarCatalog.get_car(Score.CAR_ID), 0)
	var on_time := Run.new(track, spec, car)
	var too_late := Run.new(track, spec, car)
	for s in range(-6, floori(track.length) - 1):
		_feed(on_time, track, car, s, s + 1, 1.0 + (s + 6) / 60.0, 1.0 + (s + 7) / 60.0)
		_feed(too_late, track, car, s, s + 1, 1.0 + (s + 6) / 60.0, 1.0 + (s + 7) / 60.0)
	var before := floorf(track.length) - 1.0
	on_time.observe(&"motion", car, _sample(track, before, track.length, 169.99, 170.0, 0.0))
	on_time.observe(&"boundary", car, {"time": 170.0, "side": 1, "impulse": car.spec.mass_kg * 8.0})
	on_time.observe(&"wreck", car, {"time": 170.0})
	on_time.end_step(170.0)
	var timely := on_time.result
	_expect(timely.get("reason") == Score.FINISHED and timely.get("impacts") == 1,
		"finish at deadline wins a simultaneous wreck and charges the collision")
	_feed(too_late, track, car, before, track.length, 169.99, 170.001)
	_expect(too_late.result.get("reason") == Score.TIMEOUT and Score.progress_percent(too_late.result) == 99,
		"finish after deadline gives partial time-out")
	track.free()

func _feed(run: Run, track: RaceTrack, car: RacerSim.Car, from: float, to: float,
		a: float, b: float, offset := 0.0, gap := 0.0) -> void:
	var data := _sample(track, from, to, a, b, offset)
	data["right_clearance"] = gap
	run.observe(&"motion", car, data)
	run.end_step(b)

func _sample(track: RaceTrack, from: float, to: float, a: float, b: float, offset: float) -> Dictionary:
	return {
		"from": track.position_at(from) + track.forward_at(from).cross(Vector3.UP) * offset,
		"to": track.position_at(to) + track.forward_at(to).cross(Vector3.UP) * offset,
		"from_s": fposmod(from, track.length), "to_s": fposmod(to, track.length), "start_time": a, "end_time": b,
		"forward": track.forward_at(from), "left_clearance": 0.0, "right_clearance": 0.0,
	}

func _press(scope: Node, caption: String) -> void:
	for candidate: Button in scope.find_children("*", "Button", true, false):
		if candidate.text == caption:
			candidate.pressed.emit()
			return
	_expect(false, "button %s exists" % caption)

func _expect(condition: bool, description: String) -> bool:
	if not condition:
		_failures += 1
		push_error("CHALLENGE_VERIFY %s" % description)
	return condition
