extends SceneTree
## Renders the planned cinematic shot list from a pre-simulated race timeline.
## Each shot starts at an arbitrary frame of the timeline, so the montage can
## jump between corners without re-simulating anything.
##
## usage: --write-movie out.avi --fixed-fps 30 --resolution 1920x1080
##        --script res://promo/capture_race.gd -- <sunset|coast> <timeline.bin> [first] [last]

const Roster := preload("res://promo/promo_roster.gd")
const Setup := preload("res://promo/promo_race_setup.gd")
const Timeline := preload("res://promo/promo_timeline.gd")
const Shots := preload("res://promo/promo_shots.gd")
const FPS := 30.0


class RaceDirector extends Node:
	var race
	var frames: Array
	var peers: Array
	var cars: Dictionary
	var shots: Array
	var camera: Camera3D
	var cover: CanvasLayer
	var index := 0
	var local := 0
	var length := 0
	var start := 0
	var start_snapshot: Array = []
	var running := false

	func begin() -> void:
		if shots.is_empty():
			get_tree().quit()
			return
		print("CAPTURE_START ", Engine.get_frames_drawn())
		cover.hide()
		running = true
		_begin_shot()

	func _begin_shot() -> void:
		var shot: Dictionary = shots[index]
		start = int(shot["start"])
		length = int(shot["length"])
		local = 0
		if start >= frames.size():
			index += 1
			if index >= shots.size():
				_finish()
				return
			_begin_shot()
			return
		# Warm the wheel roll / steering / body lean up to the cut point.
		for f in range(maxi(0, start - 8), start):
			Timeline.apply_frame(race, cars, peers, frames[f], 1.0 / FPS, f == start - 8)
		start_snapshot = frames[start]
		print("SHOT ", index, " ", shot["type"], " start=", start, " len=", length)

	func _process(_delta: float) -> void:
		if not running:
			return
		if index >= shots.size():
			_finish()
			return
		var shot: Dictionary = shots[index]
		var frame := start + local
		if frame >= frames.size():
			_finish()
			return
		Timeline.apply_frame(race, cars, peers, frames[frame], 1.0 / FPS, local == 0)
		var pose: Dictionary = Shots.pose(race, cars, peers, shot, local / FPS, start_snapshot)
		camera.fov = float(pose["fov"])
		camera.position = pose["position"]
		camera.look_at(pose["target"], Vector3.UP)
		local += 1
		if local >= length:
			index += 1
			local = 0
			if index < shots.size():
				_begin_shot()

	func _finish() -> void:
		running = false
		print("CAPTURE_END ", Engine.get_frames_drawn())
		get_tree().quit()


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var track_key := args[0] if args.size() > 0 else "sunset"
	var timeline_path := args[1] if args.size() > 1 else ""
	var first := int(args[2]) if args.size() > 2 else 0
	var last := int(args[3]) if args.size() > 3 else 999
	var data := Timeline.load_timeline(timeline_path)
	if data.is_empty():
		quit(1)
		return
	var all_shots: Array = (JSON.parse_string(
		FileAccess.get_file_as_string("res://promo/shots.json")) as Dictionary)[track_key]
	var shots: Array = []
	for i in all_shots.size():
		if i >= first and i < last:
			shots.append(all_shots[i])
	if shots.is_empty():
		push_error("no shots selected")
		quit(1)
		return
	var track_id := str(data["track"])
	var entries := Roster.grid(track_key)
	var built: Array = await Setup.build(self, entries, track_id, 1, true)
	var race: RoadRace = built[1]
	if race == null:
		quit(1)
		return
	var camera := Camera3D.new()
	camera.name = "MovieCamera"
	camera.near = 0.08
	camera.far = 950.0
	camera.current = true
	race.add_child(camera)
	var cover_layer := CanvasLayer.new()
	cover_layer.layer = 100
	var cover := ColorRect.new()
	cover.color = Color.BLACK
	cover.set_anchors_preset(Control.PRESET_FULL_RECT)
	cover_layer.add_child(cover)
	race.add_child(cover_layer)
	var peers: Array = data["peers"]
	var cars := Timeline.create_cars(race, peers)
	var director := RaceDirector.new()
	director.race = race
	director.frames = data["frames"]
	director.peers = peers
	director.cars = cars
	director.shots = shots
	director.camera = camera
	director.cover = cover_layer
	race.add_child(director)
	for f in 3:
		await RenderingServer.frame_post_draw
		await process_frame
	director.begin()
