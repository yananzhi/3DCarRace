extends SceneTree
## Run with the GL Compatibility editor, --disable-vsync --script res://tools/verify_twilight.gd -- tag [frames] [4x3] [race].
## Use "inspect" to step around the rendered track with arrows; Q toggles the tier.

const COURSE := preload("res://world/tracks/twilight_ridge/course.tscn")
# Keep the original 55 and 540 m cameras at 2.65 m for direct comparisons.
const LOW_VIEWS := [54.0, 539.0]
const PARKING_VIEWS := [5.0, 1630.0]
# Side looks for the storefronts, both cactus generators and the start of the W-beam.
# Key: camera station. Values: camera lateral offset, target station, lateral offset and height.
const DETAILS := {
	12: Vector4(-12.0, 19.0, -24.0, 2.0),
	48: Vector4(11.0, 61.0, 22.0, 3.4),
	157: Vector4(13.0, 161.85, 21.83, 1.9),
	230: Vector4(-13.0, 236.64, -27.36, 2.9),
	407: Vector4(-11.0, 412.0, -14.3, 0.73),
	518: Vector4(-6.0, 548.0, -17.0, 6.0),
	532: Vector4(10.7, 536.0, 12.45, 0.8),
}
const VIEWS := [-18, 5, 9, 12, 48, 54, 55, 116, 150, 157, 223, 230, 380, 407, 484, 518,
		532, 539, 540, 718, 957, 1185, 1350, 1475, 1630, 1640]
const ROUTE_HASH := 1547564117 # Original 72b035d, Godot 4.6.3.
var track: RaceTrack
var camera: Camera3D
var failed := false

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var tag := args[0] if args.size() else "check"
	if not tag.is_valid_filename() or tag in [".", ".."] or DisplayServer.get_name() == "headless":
		push_error("Pass a simple capture name and use a graphical renderer.")
		quit(1)
		return
	var output := "res://builds/Temp/twilight/" + tag
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(output))
	var samples := maxi(0, int(args[1])) if args.size() > 1 else 180
	root.size = Vector2i(960 if args.has("4x3") else 1280, 720)
	root.msaa_3d = Viewport.MSAA_DISABLED
	camera = Camera3D.new()
	camera.fov = 64
	camera.far = 1450
	root.add_child(camera)
	print("Adapter ", RenderingServer.get_video_adapter_name(), " ", root.size)
	if args.has("inspect"):
		await _inspect()
		quit()
		return
	if args.has("race"):
		camera.free()
		for quality in 2:
			await _drive(output, quality)
		quit(1 if failed else 0)
		return
	for quality in 2:
		root.scaling_3d_scale = 0.75 if quality == 0 else 1.0
		track = COURSE.instantiate()
		root.add_child(track)
		var start := Time.get_ticks_usec()
		track.build_visuals(quality)
		var build_ms := (Time.get_ticks_usec() - start) / 1000.0
		var route := [track.length, track.points, track.checkpoints, track.flight_zones]
		for slot in 6:
			route.append(track.grid_position(slot))
		for i in ceili(track.length):
			route.append(Vector2(track.half_width_at(i), track.shoulder_width_at(i)))
		var route_hash := hash(route)
		print("Q", quality, " build_ms=", build_ms, " length=", track.length, " route=", route_hash)
		if route_hash != ROUTE_HASH or not _complete(track, quality):
			push_error("Route changed or Twilight scenery is incomplete.")
			quit(1)
			return
		for station: float in VIEWS:
			_pose(station, true)
			if station in LOW_VIEWS or station in PARKING_VIEWS:
				print("Q", quality, " station=", station, " camera=", camera.position - track.position_at(station))
			for frame in 3:
				await RenderingServer.frame_post_draw
			var shot := root.get_texture().get_image()
			if shot.save_jpg("%s/q%d_%d.jpg" % [output, quality, station], 0.96) != OK:
				failed = true
		if samples:
			await _measure(samples)
		track.free()
	quit(1 if failed else 0)


func _complete(course: RaceTrack, quality: int) -> bool:
	var detailed := quality > 0
	var suns := course.find_children("*", "DirectionalLight3D", true, false)
	if suns.size() != 1 or suns[0].shadow_enabled != detailed:
		push_error("Incorrect sun or shadow tier.")
		return false
	for name in ["Asphalt", "RoadPaint", "DesertFloor", "DistantRidges", "DistantMesas",
			"GradedRoadbed", "GuardRails",
			"GuardRailsArch", "GuardRailsPass", "GuardRailsLake", "GuardRailsReturn",
			"TownPaving", "TownStructures", "TownSkyline", "TownLitWindows", "ShopPickup", "GaragePickup",
			"SandstoneArch", "Spires548", "Shelf253", "DryLakeFuel", "PumpDetails"]:
		var part := course.find_child(name, true, false) as MeshInstance3D
		if not part or not part.mesh or part.mesh.get_surface_count() == 0:
			push_error("Missing Twilight mesh: " + name)
			return false
		var mat := part.material_override as ShaderMaterial
		if name in ["DesertFloor", "DistantRidges", "DistantMesas"]:
			var key := "relief" if name == "DesertFloor" else "light_map"
			var atlas := mat.get_shader_parameter(key) as Texture2D if mat else null
			if not atlas or atlas.get_width() == 0 or atlas.get_height() == 0:
				push_error("Missing baked terrain texture: " + name)
				return false
		if name in ["Asphalt", "RoadPaint", "DesertFloor", "GradedRoadbed", "TownPaving"]:
			if not mat or not mat.get_shader_parameter("ground_light") \
					or mat.get_shader_parameter("realtime_shadows") != detailed:
				push_error("Incorrect ground lighting: " + name)
				return false
	var plants := {}
	for patch: MultiMeshInstance3D in course.find_children("*", "MultiMeshInstance3D", true, false):
		var multi := patch.multimesh
		if multi and multi.mesh and multi.instance_count > 0:
			var kind := multi.mesh.resource_name
			plants[kind] = plants.get(kind, 0) + multi.instance_count
	print("Q", quality, " plants=", plants)
	for kind in ["mojave_Grama", "mojave_Joshua", "mojave_Saguaro", "mojave_SaguaroYoung", "mojave_SaguaroFork"]:
		if not plants.has(kind):
			push_error("Missing Twilight plants: " + kind)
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
	await race.setup({1: {"slot": 0, "name": "Twilight", "car": "luce_spider"}},
			null, profile, layer, preload("res://world/tracks/twilight_ridge/track.tres"))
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
	var shots := [2, 42, 238, 400, 492, 548, 690, 845, 1170, 1460, 1630, 1760]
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
		if s >= 365 and s < 620 or s >= 1550 and s < 1710:
			view = RoadRace.View.CABIN
		elif s >= 195 and s < 290 or s >= 800 and s < 930:
			view = RoadRace.View.BUMPER
		if view != race.view:
			race._set_view(view)
		race._process(RacerSim.STEP)
		if not is_equal_approx(root.scaling_3d_scale, target_scale):
			push_error("Render scale changed during the Twilight lap.")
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


func _inspect() -> void:
	var index := VIEWS.find(9)
	var quality := 1
	var last := -1
	while true:
		if last != quality:
			if track:
				track.free()
			track = COURSE.instantiate()
			root.add_child(track)
			root.scaling_3d_scale = 0.75 if quality == 0 else 1.0
			track.build_visuals(quality)
			last = quality
		_pose(VIEWS[index], true)
		root.title = "Twilight inspection | Q%d | %d m" % [quality, VIEWS[index]]
		await process_frame
		var key := KEY_NONE
		while key == KEY_NONE:
			await process_frame
			for k in [KEY_LEFT, KEY_RIGHT, KEY_Q, KEY_ESCAPE]:
				if Input.is_key_pressed(k):
					key = k
		if key == KEY_ESCAPE:
			return
		if key == KEY_Q:
			quality = 1 - quality
		else:
			index = posmod(index + (1 if key == KEY_RIGHT else -1), VIEWS.size())
		while Input.is_key_pressed(key):
			await process_frame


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
	elif scenic and station in PARKING_VIEWS:
		var shop := station == 5
		var truck := track.get_node("ShopPickup" if shop else "GaragePickup") as MeshInstance3D
		camera.position = p + right * (-9.0 if shop else 9.0) + Vector3.UP * 1.6
		camera.look_at(truck.global_position + Vector3.UP)
	elif scenic and station == 9:
		camera.position = p + right * 6.0 + Vector3.UP * 1.65
		camera.look_at(p + f * 17.0 + right * 22.0 + Vector3.UP * 2.4)
	elif scenic and station == 223:
		camera.look_at(p + f * 55.0 + right * 35.0 + Vector3.UP * 8.0)
	elif scenic and station in LOW_VIEWS:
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
