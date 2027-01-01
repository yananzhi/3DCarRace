extends SceneTree
## Run with the graphical renderer: headless MultiMesh transforms are identities.
const COURSE := preload("res://world/tracks/harbor_city/course.tscn")
const SUN := preload("res://world/tracks/harbor_city/harbor_scenery.gd").SUN
const OUTPUT := "res://builds/Temp/harbor/"


func _initialize() -> void:
	call_deferred("_collect")


func _collect() -> void:
	if DisplayServer.get_name() == "headless":
		push_error("Collect Harbor shadows with a graphical renderer.")
		quit(1)
		return
	var course: RaceTrack = COURSE.instantiate()
	root.add_child(course)
	course.build_visuals(0)
	await RenderingServer.frame_post_draw
	var lamps := PackedVector3Array()
	var faces := PackedVector3Array()
	for node: MultiMeshInstance3D in course.find_children("*", "MultiMeshInstance3D", true, false):
		var multi := node.multimesh
		var local := multi.mesh.get_faces()
		var bounds := multi.mesh.get_aabb()
		var mat := node.material_override as StandardMaterial3D
		var light := mat and mat.shading_mode == BaseMaterial3D.SHADING_MODE_UNSHADED
		for i in multi.instance_count:
			var pose := node.global_transform * multi.get_instance_transform(i)
			if light:
				# Street lamp panels and the larger recessed bridge soffit lights.
				var size := pose.basis.get_scale().abs()
				if is_equal_approx(pose.origin.y, 7.10) or (size.y < 0.06 and size.z > 1.0 and pose.origin.y > 10.0):
					lamps.append(pose.origin)
			elif (pose * bounds).end.y > 0.0:
				faces.append_array(pose * local)
	for node: MeshInstance3D in course.find_children("StreetFurniture*", "MeshInstance3D", true, false):
		if not node.name.ends_with("Lit"):
			faces.append_array(node.global_transform * node.mesh.get_faces())
	for building: MeshInstance3D in course.get_node("SunnyBay").find_children("*", "MeshInstance3D", true, false):
		faces.append_array(building.global_transform * building.mesh.get_faces())
	if lamps.size() < 100 or faces.is_empty() or not course.has_node("TidalBasin"):
		push_error("Incomplete Harbor geometry")
		quit(1)
		return
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUTPUT))
	var out := FileAccess.open(OUTPUT + "sun.bin", FileAccess.WRITE)
	if not out:
		push_error(error_string(FileAccess.get_open_error()))
		quit(1)
		return
	out.store_buffer(PackedVector3Array([SUN]).to_byte_array())
	out.store_32(lamps.size())
	out.store_buffer(lamps.to_byte_array())
	out.store_buffer(faces.to_byte_array())
	out.close()
	print("Harbor lamps=", lamps.size(), " vertices=", faces.size())
	course.free()
	quit()
