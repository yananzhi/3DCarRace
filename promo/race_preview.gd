extends SceneTree
## Renders a still of the midpoint of each planned race shot for framing checks.
## usage: --script res://promo/race_preview.gd -- <sunset|coast> <timeline.bin> <out_dir> [shot_index...]

const Roster := preload("res://promo/promo_roster.gd")
const Setup := preload("res://promo/promo_race_setup.gd")
const Timeline := preload("res://promo/promo_timeline.gd")
const Shots := preload("res://promo/promo_shots.gd")
const FPS := 30.0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var track_key := args[0] if args.size() > 0 else "sunset"
	var timeline_path := args[1]
	var out_dir := args[2]
	var only: Array = []
	for i in range(3, args.size()):
		only.append(int(args[i]))
	var data := Timeline.load_timeline(timeline_path)
	if data.is_empty():
		quit(1)
		return
	var track_id := str(data["track"])
	var peers: Array = data["peers"]
	var frames: Array = data["frames"]
	var entries := Roster.grid(track_key)
	var built: Array = await Setup.build(self, entries, track_id, 1, true)
	var race: RoadRace = built[1]
	if race == null:
		quit(1)
		return
	root.size = Vector2i(1280, 720)
	var camera := Camera3D.new()
	camera.name = "PreviewCamera"
	camera.near = 0.08
	camera.far = 900.0
	camera.current = true
	race.add_child(camera)
	var cars := Timeline.create_cars(race, peers)
	var all_shots: Array = (JSON.parse_string(
		FileAccess.get_file_as_string("res://promo/shots.json")) as Dictionary)[track_key]
	for index in all_shots.size():
		if not only.is_empty() and not only.has(index):
			continue
		var shot: Dictionary = all_shots[index]
		var start := int(shot["start"])
		var length := int(shot["length"])
		var mid := mini(start + length / 2, frames.size() - 1)
		for f in range(maxi(0, mid - 8), mid + 1):
			Timeline.apply_frame(race, cars, peers, frames[f], 1.0 / FPS, f == mid - 8)
		var start_snapshot: Array = frames[start]
		var pose: Dictionary = Shots.pose(race, cars, peers, shot, length / (2.0 * FPS), start_snapshot)
		camera.fov = float(pose["fov"])
		camera.position = pose["position"]
		camera.look_at(pose["target"], Vector3.UP)
		for frame in 3:
			await RenderingServer.frame_post_draw
			await process_frame
		var image := root.get_texture().get_image()
		var path := out_dir.path_join("%s_%02d_%s_%d.png" % [track_key, index, str(shot["type"]), mid])
		image.save_png(path)
		print("PREVIEW ", path)
	quit()
