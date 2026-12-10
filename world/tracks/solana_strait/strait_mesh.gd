extends RefCounted
## Track-local geometry builder. Small spans are batched by area so mirrors can cull them.

var track: RaceTrack
var materials: Dictionary
var _panels := {}
var _props := {}
var _box_mesh := BoxMesh.new()
var _round_mesh := CylinderMesh.new()


static func tiled_texture(source: Texture2D) -> Texture2D:
	# These small detail maps are also used in low-resolution cockpit mirrors.
	var data := source.get_image()
	if not data or data.has_mipmaps():
		return source
	if data.is_compressed() and data.decompress() != OK:
		return source
	if data.generate_mipmaps() != OK:
		return source
	return ImageTexture.create_from_image(data)


func _init(course: RaceTrack) -> void:
	track = course
	_round_mesh.height = 1.0
	_round_mesh.top_radius = 0.5
	_round_mesh.bottom_radius = 0.5
	_round_mesh.radial_segments = 10
	_round_mesh.rings = 0
	for key: String in ["stone", "metal", "leaf", "lamp"]:
		var material := StandardMaterial3D.new()
		material.vertex_color_use_as_albedo = true
		material.roughness = 0.56 if key == "metal" else 0.93
		if key == "leaf":
			material.cull_mode = BaseMaterial3D.CULL_DISABLED
		if key == "lamp":
			material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		materials[key] = material


func point(station: float, across := 0.0, rise := 0.0) -> Vector3:
	return track.position_at(station) + track.forward_at(station).cross(Vector3.UP) * across + Vector3.UP * rise


func frame(station: float) -> Basis:
	return Basis.looking_at(track.forward_at(station), Vector3.UP)


func _cell(group: String, at: Vector3) -> String:
	return "%s_%d_%d" % [group, floori(at.x / 180.0), floori(at.z / 180.0)]


func tri(group: String, a: Vector3, b: Vector3, c: Vector3, tint: Color, outward := Vector3.UP,
		uv_a := Vector2.ZERO, uv_b := Vector2.ZERO, uv_c := Vector2.ZERO) -> void:
	var normal := (c - a).cross(b - a)
	if normal.length_squared() < 0.00000001:
		return
	var key := _cell(group, a)
	if not _panels.has(key):
		var tool := SurfaceTool.new()
		tool.begin(Mesh.PRIMITIVE_TRIANGLES)
		tool.set_material(materials[group])
		_panels[key] = tool
	var surface: SurfaceTool = _panels[key]
	if normal.dot(outward) >= 0.0:
		surface.set_normal(normal.normalized())
		_vertex(surface, a, tint, uv_a)
		_vertex(surface, b, tint, uv_b)
		_vertex(surface, c, tint, uv_c)
	else:
		surface.set_normal(-normal.normalized())
		_vertex(surface, a, tint, uv_a)
		_vertex(surface, c, tint, uv_c)
		_vertex(surface, b, tint, uv_b)


func _vertex(surface: SurfaceTool, at: Vector3, tint: Color, uv: Vector2) -> void:
	surface.set_color(tint)
	surface.set_uv(uv)
	surface.add_vertex(at)


func quad(group: String, a: Vector3, b: Vector3, c: Vector3, d: Vector3, tint: Color,
		outward := Vector3.UP, uv_min := Vector2.ZERO, uv_max := Vector2.ONE) -> void:
	tri(group, a, b, c, tint, outward, uv_min, Vector2(uv_max.x, uv_min.y), uv_max)
	tri(group, a, c, d, tint, outward, uv_min, uv_max, Vector2(uv_min.x, uv_max.y))


func box(at: Vector3, size: Vector3, tint: Color, basis := Basis.IDENTITY, group := "stone") -> void:
	_instance(group, at, basis.scaled_local(size), tint, false)


func beam(a: Vector3, b: Vector3, width: float, depth: float, tint: Color, side := Vector3.RIGHT,
		group := "metal", round_section := false) -> void:
	var direction := b - a
	var axis := direction.normalized()
	var across := side - axis * side.dot(axis)
	if across.length_squared() < 0.001:
		across = Vector3.BACK - axis * axis.z
	var x := across.normalized()
	var alignment := Basis(x, axis, x.cross(axis)).scaled_local(Vector3(width, direction.length(), depth))
	_instance(group, (a + b) * 0.5, alignment, tint, round_section)


func _instance(group: String, at: Vector3, basis: Basis, tint: Color, round_section: bool) -> void:
	var key := _cell(group, at) + ("_round" if round_section else "_box")
	if not _props.has(key):
		_props[key] = [group, round_section, [], []]
	var batch: Array = _props[key]
	batch[2].append(Transform3D(basis, at))
	batch[3].append(tint)


func flush() -> void:
	for key: String in _panels:
		var surface: SurfaceTool = _panels[key]
		var instance := MeshInstance3D.new()
		surface.index()
		instance.mesh = surface.commit()
		instance.name = key
		if key.begins_with("surf_"):
			instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		track.add_child(instance)
	for key: String in _props:
		var batch: Array = _props[key]
		var multi := MultiMesh.new()
		multi.transform_format = MultiMesh.TRANSFORM_3D
		multi.use_colors = true
		multi.mesh = _round_mesh if batch[1] else _box_mesh
		multi.instance_count = batch[2].size()
		for i in multi.instance_count:
			multi.set_instance_transform(i, batch[2][i])
			multi.set_instance_color(i, batch[3][i])
		var instance := MultiMeshInstance3D.new()
		instance.name = key
		instance.multimesh = multi
		instance.material_override = materials[batch[0]]
		if batch[0] == "lamp":
			instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		track.add_child(instance)
