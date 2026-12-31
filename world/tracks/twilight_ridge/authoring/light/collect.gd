extends SceneTree
## Feed bake.py the same world-space triangles the race actually uses.

const COURSE := preload("res://world/tracks/twilight_ridge/course.tscn")
const SUN := preload("res://world/tracks/twilight_ridge/twilight_sunset.gd").SUN_DIRECTION
const OUTPUT := "res://builds/Temp/twilight/"
const SKIP := [&"DesertFloor", &"GradedRoadbed", &"RoadShoulders", &"TownPaving",
		&"Asphalt", &"BendCurbs", &"RoadPaint", &"DistantRidges", &"DistantMesas", &"PumpDetails"]


func _initialize() -> void:
	call_deferred("_collect")


func _collect() -> void:
	# The dummy renderer returns identity transforms for MultiMesh instances.
	# Refuse a bad bake before opening (and truncating) the previous sun.bin.
	if DisplayServer.get_name() == "headless":
		push_error("Use the graphical Godot editor without --headless to collect foliage shadows.")
		quit(1)
		return
	var course: RaceTrack = COURSE.instantiate()
	root.add_child(course)
	# Bake only scenery shared with the smooth tier. Standard-only outcrops
	# cast real shadows up close; they must not leave shadows on empty sand.
	course.build_visuals(0)
	await RenderingServer.frame_post_draw
	for path in ["ShopPickup", "GaragePickup", "TownSkyline", "TownLitWindows", "TownPaving", "Spires548"]:
		if not course.has_node(path):
			push_error("Cannot bake incomplete scenery: " + path)
			quit(1)
			return
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUTPUT))
	var out := FileAccess.open(OUTPUT + "sun.bin", FileAccess.WRITE)
	if not out:
		push_error("Cannot write sunlight geometry: " + error_string(FileAccess.get_open_error()))
		quit(1)
		return
	out.store_buffer(PackedVector3Array([SUN]).to_byte_array())
	for node in course.find_children("*", "MeshInstance3D", true, false):
		if node.name in SKIP:
			continue
		var points: PackedVector3Array = node.global_transform * node.mesh.get_faces()
		var data := points.to_byte_array()
		out.store_32(1 if node.name in [&"LightsAndReflectors", &"TownLitWindows"] else 0)
		out.store_32(data.size())
		out.store_buffer(data)
	var instances := 0
	for node in course.find_children("*", "MultiMeshInstance3D", true, false):
		var multi: MultiMesh = node.multimesh
		if multi.mesh.get_aabb().size.y < 1.0:
			continue
		var points := multi.mesh.get_faces()
		for i in multi.instance_count:
			var pose: Transform3D = node.global_transform * multi.get_instance_transform(i)
			if pose.origin.is_zero_approx():
				push_error("Missing plant transform: " + multi.mesh.resource_name)
				quit(1)
				return
			instances += 1
			var data := (pose * points).to_byte_array()
			out.store_32(0)
			out.store_32(data.size())
			out.store_buffer(data)
	print("Static lighting geometry: ", out.get_position(), " bytes; tall plants: ", instances)
	out.close()
	course.free()
	await RenderingServer.frame_post_draw
	quit()
