extends SceneTree

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var track_id := args[0] if args.size() > 0 else "twilight_ridge"
	var seconds := float(args[1]) if args.size() > 1 else 40.0
	var level := int(args[2]) if args.size() > 2 else RaceAI.Level.EXPERT
	var hero := args[3] if args.size() > 3 else "luce_spider"
	var game := (load("res://main.tscn") as PackedScene).instantiate() as DuskGame
	root.add_child(game)
	await process_frame
	game.profile.quality = 0
	game.profile.music_volume = 0.0
	var track := TrackCatalog.find_track(track_id)
	var entries := _entries(hero)
	game._launch(entries, null, track)
	var race := game.race
	var waited := 0
	while is_instance_valid(race) and not race.ready_to_render and waited < 600:
		await process_frame
		waited += 1
	if not is_instance_valid(race) or not race.ready_to_render:
		push_error("race did not load")
		quit(1)
		return
	race.set_process(false)
	race.set_physics_process(false)
	race.hud.hide()
	race.stage = RoadRace.Stage.RUNNING
	race.elapsed = 0.0
	race.sim.body_damage = false
	race.sim.target_laps = 99
	for peer: int in race.cars:
		if not race.ai.has(peer):
			race.ai[peer] = RaceAI.new(level, int(race.roster[peer]["slot"]))
	print("TRACK ", track.id, " LENGTH ", race.track.length, " HERO ", hero, " LEVEL ", level)
	print("TIME  SPREAD  HERO_S  HERO_KMH  DRIFTS  CARS")
	var dt := RacerSim.STEP
	var ticks := int(seconds / dt)
	var drift_events := 0
	for tick in ticks:
		race.elapsed += dt
		var commands := {}
		for peer: int in race.cars:
			commands[peer] = race.ai[peer].command(race.track, race.cars[peer], race.cars, race.elapsed)
		race.sim.step_field(race.cars, commands, race.elapsed)
		if tick % 30 == 29:
			var lo := INF
			var hi := -INF
			var drifting := 0
			var speeds := []
			for peer: int in race.cars:
				var car: RacerSim.Car = race.cars[peer]
				lo = minf(lo, car.progress)
				hi = maxf(hi, car.progress)
				if car.drifting or car.slide_amount > 0.25:
					drifting += 1
			var me: RacerSim.Car = race.cars[race.id]
			var places := []
			for peer: int in race.cars:
				var car: RacerSim.Car = race.cars[peer]
				places.append("%s s=%.0f v=%.0f lat=%.1f%s" % [
					car.spec.id.substr(0, 4), car.track_s, car.velocity.length() * 3.6, car.lateral,
					"*" if car.slide_amount > 0.25 else ""])
			print("%5.1f %6.1f %7.1f %8.1f %7d  %s" % [
				race.elapsed, hi - lo, me.track_s, me.velocity.length() * 3.6, drifting,
				" | ".join(places)])
	quit()
	return

func _entries(hero: String) -> Dictionary:
	var roster := {
		1: {"slot": 0, "name": "Hero", "car": hero, "paint": "factory"},
		-1: {"slot": 1, "name": "AI 1", "car": "lamborghini_countach", "paint": "sunburst_orange", "difficulty": 3},
		-2: {"slot": 2, "name": "AI 2", "car": "nissan_gtr_nismo", "paint": "factory", "difficulty": 3},
		-3: {"slot": 3, "name": "AI 3", "car": "toyota_ae86", "paint": "factory", "difficulty": 3},
		-4: {"slot": 4, "name": "AI 4", "car": "porsche_911", "paint": "pearl_white", "difficulty": 3},
		-5: {"slot": 5, "name": "AI 5", "car": "ford_mustang_boss_429", "paint": "factory", "difficulty": 3},
	}
	if hero == "luce_spider":
		roster[1]["paint"] = "factory"
	elif hero == "porsche_911":
		roster[1]["paint"] = "pearl_white"
	return roster
