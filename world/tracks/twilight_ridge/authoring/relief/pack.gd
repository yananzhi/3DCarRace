extends SceneTree
## Convert the baked, indexed geometry to engine-native resources with mipmaps.
const IN_DIR := "res://builds/Temp/twilight/relief/"
const OUT_DIR := "res://world/tracks/twilight_ridge/assets/relief/"


func _initialize() -> void:
	if OS.get_cmdline_user_args().has("sample"):
		_sample_road()
		return
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT_DIR))
	for kind: String in ["Ridges", "Mesas", "Floor"]:
		var mesh := _read(kind)
		if not mesh:
			push_error("Missing or incomplete terrain bake: " + kind)
			quit(1)
			return
		var err := ResourceSaver.save(mesh, OUT_DIR + kind.to_lower() + ".res", ResourceSaver.FLAG_COMPRESS)
		if err != OK:
			push_error(error_string(err))
			quit(1)
			return
	quit()


func _sample_road() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(IN_DIR))
	var file := FileAccess.open(IN_DIR + "line.bin", FileAccess.WRITE)
	if not file:
		push_error(error_string(FileAccess.get_open_error()))
		quit(1)
		return
	var track: RaceTrack = load("res://world/tracks/twilight_ridge/course.tscn").instantiate()
	var line := PackedVector3Array()
	for i in ceili(track.length * 8):
		var s := i / 8.0
		var point := track.position_at(s)
		point.y = track.half_width_at(s) + track.shoulder_width_at(s)
		line.append(point)
	file.store_buffer(line.to_byte_array())
	file.close()
	track.free()
	quit()


func _read(kind: String) -> ArrayMesh:
	var prefix := IN_DIR + kind
	var soil := kind == "Floor"
	var pixels := Image.load_from_file(prefix + ".png")
	if not pixels or pixels.is_empty():
		return null
	pixels.generate_mipmaps()
	var texture := PortableCompressedTexture2D.new()
	texture.keep_compressed_buffer = true
	texture.create_from_image(pixels, PortableCompressedTexture2D.COMPRESSION_MODE_LOSSY, false, 0.92)
	var raw := FileAccess.get_file_as_bytes(prefix + ".vertices").to_float32_array()
	var indices := FileAccess.get_file_as_bytes(prefix + ".faces").to_int32_array()
	var stride := 4 if soil else 5
	if raw.is_empty() or raw.size() % stride or indices.is_empty() or indices.size() % 3:
		return null
	if soil and (raw.size() != 154 * 115 * stride or pixels.get_size() != Vector2i(1225, 913)):
		return null
	var points := PackedVector3Array()
	var uv := PackedVector2Array()
	var colors := PackedColorArray()
	var normals := PackedVector3Array()
	for i in range(0, raw.size(), stride):
		points.append(Vector3(raw[i], raw[i+1], raw[i+2]))
		if soil:
			colors.append(Color("#a17162").lerp(Color("#765862"), raw[i+3] * 0.9))
			normals.append(Vector3.UP)
		else:
			uv.append(Vector2(raw[i+3], raw[i+4]))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_INDEX] = indices
	if soil:
		arrays[Mesh.ARRAY_COLOR] = colors
		arrays[Mesh.ARRAY_NORMAL] = normals
	else:
		arrays[Mesh.ARRAY_TEX_UV] = uv
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	if soil:
		var material := ShaderMaterial.new()
		material.shader = preload("res://world/tracks/twilight_ridge/twilight_dirt.gdshader")
		material.set_shader_parameter("relief", texture)
		mesh.surface_set_material(0, material)
	else:
		var material := StandardMaterial3D.new()
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		material.cull_mode = BaseMaterial3D.CULL_DISABLED
		material.texture_repeat = false
		material.albedo_texture = texture
		mesh.surface_set_material(0, material)
	print(kind, ": ", points.size(), " vertices, ", indices.size() / 3, " faces")
	return mesh
