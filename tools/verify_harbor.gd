extends SceneTree
## Run with a graphical GL Compatibility editor. See harbor_city/realism/ACCEPTANCE.md.
const COURSE := preload("res://world/tracks/harbor_city/course.tscn")
const ROUTE_HASH := 4201035742 # 4401dcf, Godot 4.6.3
const VIEWS := [-18, 12, 22, 90, 113, 183, 326, 458, 540, 630, 681, 741, 768, 832, 915, 997, 1100, 1279, 1420, 1550]
# lateral offset, target station, target offset, target height
const DETAILS := {
	22: Vector4(-6, 39, -19, 6),
	90: Vector4(8, 98, 11.5, 0.8),
	768: Vector4(6, 796, 56, 12),
	832: Vector4(-4, 820, -31, 13),
}
var track: RaceTrack
var camera: Camera3D
var failed := false
var offscreen_frames := 0

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var tag := args[0] if args.size() else "check"
	if not tag.is_valid_filename() or tag in [".", ".."] or DisplayServer.get_name() == "headless":
		push_error("Pass a simple capture name and use a graphical renderer.")
		quit(1)
		return
	var output := "res://builds/Temp/harbor/" + tag
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(output))
	var samples := maxi(0, int(args[1])) if args.size() > 1 else 180
	root.size = Vector2i(960 if args.has("4x3") else 1280, 720)
	root.msaa_3d = Viewport.MSAA_DISABLED
	camera = Camera3D.new()
	camera.fov = 64
	camera.far = 1450
	root.add_child(camera)
	print("Adapter ", RenderingServer.get_video_adapter_name(), " ", root.size)
	if args.has("race"):
		camera.free()
		process_frame.connect(_draw_hidden_race)
		for quality in 2:
			await _drive(output, quality)
		print("Race offscreen_frames=", offscreen_frames)
		quit(1 if failed else 0)
		return
	for quality in 2:
		root.scaling_3d_scale = 0.75 if quality == 0 else 1.0
		track = COURSE.instantiate()
		root.add_child(track)
		var start := Time.get_ticks_usec()
		track.build_visuals(quality)
		var build_ms := (Time.get_ticks_usec() - start) / 1000.0
		var route := [track.length, track.points, track.checkpoints, track.flight_zones, track.flight_ceiling, track.flight_seconds]
		for slot in 6:
			route.append(track.grid_position(slot))
		for i in ceili(track.length):
			route.append(Vector2(track.half_width_at(i), track.shoulder_width_at(i)))
		var route_hash := hash(route)
		print("Q", quality, " build_ms=", build_ms, " length=", track.length, " route=", route_hash)
		if route_hash != ROUTE_HASH or not _complete(track, quality):
			push_error("Route changed or Harbor scenery is incomplete.")
			quit(1)
			return
		for station: float in ([] if args.has("bench") else VIEWS):
			_pose(station, true)
			for frame in 3:
				await RenderingServer.frame_post_draw
			var shot := root.get_texture().get_image()
			if shot.save_jpg("%s/q%d_%d.jpg" % [output, quality, station], 0.96) != OK:
				failed = true
		if samples:
			await _measure(samples)
		track.free()
	quit(1 if failed else 0)


func _draw_hidden_race() -> void:
	# macOS can skip drawing a covered window. Both RoadRace.setup() and
	# the lap await frame_post_draw; keep them moving without swapping buffers.
	# Never use these offscreen draws for the performance measurements.
	if not DisplayServer.window_can_draw():
		offscreen_frames += 1
		RenderingServer.force_draw(false, RacerSim.STEP)


func _complete(course: RaceTrack, quality: int) -> bool:
	var suns := course.find_children("*", "DirectionalLight3D", true, false)
	if suns.size() != 1 or suns[0].shadow_enabled != (quality > 0):
		return false
	for key in ["Asphalt", "Stone", "Paint", "StreetFurniture0", "StreetFurniture3"]:
		var part := course.get_node_or_null(key) as MeshInstance3D
		if not part or not part.mesh or part.mesh.get_surface_count() == 0:
			push_error("Missing harbor mesh: " + key)
			return false
	return true


func _drive(output: String, quality: int) -> void:
	var profile := DriverProfile.new()
	profile.quality = quality
	profile.show_lap_rank = false
	profile.music_enabled = false
	var target_scale := 0.75 if quality == 0 else 1.0
	root.scaling_3d_scale = target_scale
	var layer := CanvasLayer.new()
	root.add_child(layer)
	var race := RoadRace.new()
	race.process_mode = Node.PROCESS_MODE_DISABLED
	root.add_child(race)
	await race.setup({1: {"slot": 0, "name": "Harbor", "car": "luce_spider"}},
			null, profile, layer, preload("res://world/tracks/harbor_city/track.tres"))
	if not race.ready_to_render or not race._cockpit or root.get_camera_3d() != race.camera \
			or not _complete(race.track, quality):
		push_error("Race or driver view did not initialize.")
		failed = true
		race.free()
		layer.free()
		return
	race.stage = RoadRace.Stage.RUNNING
	var ai := RaceAI.new()
	var car: RacerSim.Car = race.cars[1]
	var peak := 0.0
	var shots := [2, 42, 215, 453, 492, 560, 694, 795, 910, 1170, 1280, 1520]
	var next := 0
	# Render every physics step. A larger synthetic delta trips the race's adaptive
	# resolution even on fast hardware, silently lowering the quality of captures.
	for _tick in 7200:
		race.elapsed += RacerSim.STEP
		var cmd := ai.command(race.track, car, race.cars, race.elapsed)
		race.sim.step(car, cmd, race.elapsed)
		peak = maxf(peak, car.velocity.length() * 3.6)
		var s := car.track_s
		var view := RoadRace.View.FOLLOW
		if s >= 365 and s < 620 or s >= 1240 and s < 1370:
			view = RoadRace.View.CABIN
		elif s >= 195 and s < 290 or s >= 800 and s < 930:
			view = RoadRace.View.BUMPER
		if view != race.view:
			race._set_view(view)
		race._process(RacerSim.STEP)
		if not is_equal_approx(root.scaling_3d_scale, target_scale):
			push_error("Render scale changed during the Harbor lap.")
			failed = true
			break
		await RenderingServer.frame_post_draw
		if car.started_lap and next < shots.size() and s >= shots[next]:
			var path := "%s/q%d_%d.jpg" % [output, quality, shots[next]]
			if root.get_texture().get_image().save_jpg(path, 0.96) != OK:
				failed = true
			next += 1
		if car.laps > 0:
			break
	print("Race Q%d lap=%d elapsed=%.2f peak_kph=%.1f captures=%d scale=%.2f" % [
			quality, car.laps, race.elapsed, peak, next, root.scaling_3d_scale])
	if car.laps == 0 or next != shots.size():
		failed = true
	race.queue_free()
	layer.queue_free()
	await process_frame
	await process_frame
	await create_timer(0.15).timeout


func _pose(station: float, scenic := false) -> void:
	var f := track.forward_at(station)
	var right := f.cross(Vector3.UP)
	var p := track.position_at(station)
	camera.position = p + Vector3.UP * 2.65
	camera.look_at(p + f * 21.0 + Vector3.UP * 0.7)
	if scenic and DETAILS.has(int(station)):
		var view: Vector4 = DETAILS[int(station)]
		var across := track.forward_at(view.y).cross(Vector3.UP)
		camera.position = p + right * view.x + Vector3.UP * 1.35
		camera.look_at(track.position_at(view.y) + across * view.z + Vector3.UP * view.w)
	elif scenic and station in [113, 741]:
		camera.position = p + Vector3.UP * 1.12
		camera.look_at(p + f * 30.0 + Vector3.UP * 0.35)


func _measure(count: int) -> void:
	var elapsed: Array[float] = []
	var calls := 0
	var primitives := 0
	var last := Time.get_ticks_usec()
	for i in range(-36, count):
		_pose(track.length * i / (36.0 if i < 0 else float(count)))
		await RenderingServer.frame_post_draw
		var now := Time.get_ticks_usec()
		if i >= 0:
			elapsed.append((now - last) / 1000.0)
			calls += root.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE, Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME)
			primitives += root.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE, Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME)
		last = now
	elapsed.sort()
	print("n=%d median_ms=%.2f p95_ms=%.2f calls=%.1f primitives=%.1f" % [
		count, elapsed[count >> 1], elapsed[ceili(count * 0.95) - 1], float(calls) / count, float(primitives) / count])
