extends SceneTree
## Runs the real car simulation headless and records a deterministic 30 fps
## timeline that the movie-capture pass can replay frame by frame.
##
## usage: --script res://promo/sim_race.gd -- <track> <sunset|coast> <seconds> <out.bin>

const FPS := 30.0
const MAGIC := 0x44525431  # DRT1
const Roster := preload("res://promo/promo_roster.gd")
const Setup := preload("res://promo/promo_race_setup.gd")


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var track_id := args[0] if args.size() > 0 else "twilight_ridge"
	var roster_key := args[1] if args.size() > 1 else "sunset"
	var seconds := float(args[2]) if args.size() > 2 else 40.0
	var out_path := args[3] if args.size() > 3 else "C:/Users/HONOR/AppData/Local/Temp/opencode/promo_sim.bin"
	var level := int(args[4]) if args.size() > 4 else RaceAI.Level.PROFESSIONAL
	var entries := Roster.grid(roster_key)
	var peers := Roster.peers(entries)
	var built: Array = await Setup.build(self, entries, track_id, 0)
	var race: RoadRace = built[1]
	if race == null:
		quit(1)
		return
	# The build helper installs a fixed AI level; keep every driver on the chosen one.
	for peer: int in race.cars:
		race.ai[peer] = RaceAI.new(level, int(race.roster[peer]["slot"]))

	var cars := race.cars
	var frames: Array = []
	var step := RacerSim.STEP
	var elapsed := 0.0
	var total_ticks := int(round(seconds * 60.0))
	frames.append(_snapshot(cars, peers))
	var drifts := 0
	for tick in range(total_ticks):
		elapsed += step
		race.elapsed = elapsed
		var commands := {}
		for peer: int in peers:
			commands[peer] = race.ai[peer].command(race.track, cars[peer], cars, elapsed)
		race.sim.step_field(cars, commands, elapsed)
		for peer: int in peers:
			var car: RacerSim.Car = cars[peer]
			if car.drifting:
				drifts += 1
		if tick % 2 == 1:
			frames.append(_snapshot(cars, peers))
		if tick % 30 == 29:
			_report(elapsed, cars, peers)

	print("SIM_TRACK ", track_id, " ROSTER ", roster_key, " FRAMES ", frames.size(),
		" DRIFT_TICKS ", drifts, " TRACK_LENGTH ", race.track.length)
	_write(out_path, track_id, peers, entries, frames)
	print("SIM_SAVED ", out_path, " BYTES ", FileAccess.get_file_as_bytes(out_path).size())
	quit()


func _snapshot(cars: Dictionary, peers: Array) -> Array:
	var frame: Array = []
	for peer: int in peers:
		frame.append(cars[peer].serialize())
	return frame


func _report(elapsed: float, cars: Dictionary, peers: Array) -> void:
	var hero: RacerSim.Car = cars[1]
	var parts := PackedStringArray()
	var near := 0
	for peer: int in peers:
		var car: RacerSim.Car = cars[peer]
		if peer != 1 and absf(car.progress - hero.progress) < 70.0:
			near += 1
		parts.append("%d:%s s=%.0f v=%.0f lat=%.1f%s" % [
			peer, car.spec.id.substr(0, 6), car.track_s, car.velocity.length() * 3.6,
			car.lateral, "*" if car.drifting else ""])
	print("%5.1f near=%d %s" % [elapsed, near, " | ".join(parts)])


func _write(path: String, track_id: String, peers: Array, entries: Dictionary, frames: Array) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		push_error("cannot write timeline: " + path)
		return
	file.store_32(MAGIC)
	file.store_32(1)
	file.store_32(int(FPS))
	file.store_pascal_string(track_id)
	file.store_32(peers.size())
	for peer: int in peers:
		file.store_32(peer)
		file.store_pascal_string(str(entries[peer]["car"]))
		file.store_pascal_string(str(entries[peer].get("paint", "factory")))
		file.store_pascal_string(str(entries[peer]["name"]))
	file.store_32(frames.size())
	for frame: Array in frames:
		var payload := var_to_bytes(frame)
		file.store_32(payload.size())
		file.store_buffer(payload)
	file.close()
