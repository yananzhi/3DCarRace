extends RefCounted

const SIGN_FONT := preload("res://art/fonts/BarlowCondensed-BoldItalic.ttf")
const CONCRETE_GRAIN := preload("res://world/tracks/moonlit_pass/hillside_grain.png")
const STATION := 26.0
const LOOKOUT := 865.0
const FLASHER := 1575.0
const TIMBER := Color("#4b3831")
const TRIM := Color("#827264")
const IRON := Color("#484c54")
const CONCRETE := Color("#797672")

var _track: RaceTrack
var _height_at: Callable
var _origin: Vector3
var _frame: Basis


func build(track: RaceTrack, quality: int, ground_height: Callable) -> void:
	_track = track
	_height_at = ground_height
	_build_station(quality)
	_build_lookout(quality)
	_build_hairpin_retaining_wall()


func _build_station(quality: int) -> void:
	_set_site(STATION, -14.0, -0.18, 0.16)
	var masonry := _surface()
	var siding := _surface()
	var roof := _surface()
	var panes := _surface()
	_foundation(masonry, Vector2(0.32, 0.05), Vector2(10.66, 18.0), 0.0, CONCRETE.darkened(0.18))
	_box(masonry, Vector3(0.0, 0.22, 0.0), Vector3(6.22, 0.44, 11.75), CONCRETE)
	_box(siding, Vector3(0.0, 1.84, 0.0), Vector3(6.0, 2.82, 11.4), Color("#b2a48f"))
	var seams := 38 if quality > 0 else 24
	for i in seams:
		var z := lerpf(-5.64, 5.64, float(i) / float(seams - 1))
		var plank := TIMBER.lerp(TRIM, 0.22 + float((i * 7) % 13) / 44.0)
		for side: float in [-1.0, 1.0]:
			_box(siding, Vector3(side * 3.028, 0.96, z), Vector3(0.070, 1.10, 10.96 / float(seams)), plank)
	for side: float in [-1.0, 1.0]:
		for x: float in [-2.96, 2.96]:
			_box(siding, Vector3(x, 1.84, side * 5.69), Vector3(0.145, 2.81, 0.15), TRIM)
		_box(siding, Vector3(side * 3.036, 1.50, 0.0), Vector3(0.11, 0.12, 11.58), TRIM)
		_box(siding, Vector3(side * 3.066, 3.14, 0.0), Vector3(0.18, 0.26, 11.55), TRIM)
	_box(siding, Vector3(0.0, 1.48, 5.722), Vector3(5.96, 0.11, 0.12), TRIM)
	_gabled_roof(roof, 3.64, 6.42, 3.27, 4.79, Color("#58616a"), quality)
	# The door, illuminated windows and porch face the approaching cars.
	for z: float in [-3.75, -1.73, 3.60]:
		_window(siding, panes, Vector3(3.060, 2.12, z), false, 1.61, 0.96)
	_window(siding, panes, Vector3(1.31, 2.13, 5.730), true, 2.43, 0.94)
	_box(siding, Vector3(3.054, 1.59, 0.85), Vector3(0.115, 2.26, 1.25), TRIM.darkened(0.2))
	_box(siding, Vector3(3.121, 1.50, 0.85), Vector3(0.04, 1.98, 0.98), Color("#536061"))
	_box(siding, Vector3(3.148, 1.43, 0.51), Vector3(0.061, 0.052, 0.15), IRON.lightened(0.20))
	_window(siding, panes, Vector3(3.157, 2.13, 0.85), false, 0.75, 0.46)
	_box(masonry, Vector3(3.52, 0.155, 0.85), Vector3(0.83, 0.31, 1.73), CONCRETE)
	_box(masonry, Vector3(3.98, 0.079, 0.85), Vector3(0.18, 0.158, 1.73), CONCRETE.darkened(0.10))
	_segment(roof, Vector3(3.14, 2.93, -3.18), Vector3(4.82, 2.64, -3.18), 0.10, Color("#4d5860"))
	_segment(roof, Vector3(3.14, 2.93, 4.92), Vector3(4.82, 2.64, 4.92), 0.10, Color("#4d5860"))
	_quad(roof, Vector3(3.05, 2.97, -3.25), Vector3(3.05, 2.97, 5.00),
		Vector3(4.89, 2.65, -3.25), Vector3(4.89, 2.65, 5.00), Color("#3c4c59"), Vector3.UP)
	_box(roof, Vector3(4.86, 2.64, 0.88), Vector3(0.13, 0.15, 8.3), Color("#64717b"))
	for z: float in [-2.97, 4.71]:
		_box(siding, Vector3(4.68, 1.29, z), Vector3(0.15, 2.58, 0.15), TRIM)
		_segment(siding, Vector3(4.68, 2.29, z), Vector3(3.8, 2.82, z), 0.12, TRIM)
		_box(masonry, Vector3(4.68, 0.085, z), Vector3(0.33, 0.17, 0.33), CONCRETE)
	# A shutter box, downspouts and utility fixtures break the roof and walls.
	for z: float in [-5.52, 5.64]:
		_segment(roof, Vector3(3.52, 3.19, z), Vector3(3.22, 2.94, z), 0.087, IRON)
		_box(roof, Vector3(3.22, 1.66, z), Vector3(0.09, 2.60, 0.088), IRON)
	_box(siding, Vector3(-1.37, 1.49, 5.734), Vector3(2.74, 2.13, 0.13), IRON.darkened(0.18))
	for slat in (18 if quality > 0 else 11):
		var y := lerpf(0.52, 2.49, float(slat) / float(17 if quality > 0 else 10))
		_box(siding, Vector3(-1.37, y, 5.821), Vector3(2.56, 0.066, 0.059), IRON.lightened(0.07))
	_box(siding, Vector3(3.16, 0.91, -5.02), Vector3(0.18, 0.59, 0.61), Color("#777c79"))
	_box(roof, Vector3(-1.03, 4.5, -3.15), Vector3(0.33, 0.76, 0.39), IRON)
	_box(roof, Vector3(-1.03, 4.91, -3.15), Vector3(0.48, 0.099, 0.50), IRON.lightened(0.08))
	_box(siding, Vector3(3.45, 2.72, 0.81), Vector3(0.40, 0.108, 0.36), IRON)
	_box(panes, Vector3(3.45, 2.66, 0.81), Vector3(0.32, 0.068, 0.27), Color("#ffc386"))
	_box(siding, Vector3(1.19, 2.89, 5.774), Vector3(2.85, 0.40, 0.076), Color("#33454a"))
	_label("ROAD MAINTENANCE", Vector3(1.19, 2.90, 5.824), Basis.IDENTITY, 0.20, Color("#dfcbb5"))
	var light := SpotLight3D.new()
	light.name = "StationPorchLight"
	light.position = _world(Vector3(3.48, 2.60, 0.81))
	light.basis = Basis.looking_at(_frame * Vector3(0.45, -1.0, 0.0), _frame.z)
	light.light_color = Color("#ffbd7e")
	light.light_energy = 1.8
	light.spot_range = 9.0
	light.spot_angle = 59.0
	light.spot_angle_attenuation = 1.1
	_track.add_child(light)
	# Concrete parking stops, fence posts and weathered drawer boxes define the forecourt.
	for z: float in [-6.8, 7.5]:
		_box(masonry, Vector3(2.73, 0.09, z), Vector3(1.92, 0.18, 0.32), CONCRETE.lightened(0.12))
		_box(siding, Vector3(-4.1, 0.36, z), Vector3(0.75, 0.72, 1.13), Color("#676558"))
		_box(roof, Vector3(-4.1, 0.74, z), Vector3(0.81, 0.085, 1.29), IRON)
		for i in 3:
			_box(siding, Vector3(-2.55 + float(i) * 2.13, 0.37, z + 1.04), Vector3(0.11, 0.76, 0.11), IRON)
			_box(panes, Vector3(-2.55 + float(i) * 2.13, 0.61, z + 1.104), Vector3(0.10, 0.060, 0.018), Color("#c89148"))
	_commit("MaintenanceStationMasonry", masonry, 0.95, 0.0, false, false)
	_commit("MaintenanceStationSiding", siding, 0.82, 0.0, false, quality > 0)
	_commit("MaintenanceStationMetal", roof, 0.57, 0.25, false, false)
	_commit("MaintenanceStationGlass", panes, 0.7, 0.0, true, false)

	_set_site(13.5, -8.10, -0.36, 0.0)
	var sign := _surface()
	for x: float in [-1.10, 1.10]:
		_box(sign, Vector3(x, 0.5, 0.0), Vector3(0.115, 2.38, 0.12), TRIM)
	_box(sign, Vector3(0.0, 1.30, 0.0), Vector3(2.53, 0.75, 0.13), Color("#63847d"))
	_box(sign, Vector3(0.0, 1.30, 0.076), Vector3(2.40, 0.64, 0.039), Color("#36544f"))
	_label("MOONLIT PASS", Vector3(0.0, 1.33, 0.101), Basis.IDENTITY, 0.35, Color("#efe0c5"))
	_commit("MoonlitPassEntrance", sign, 0.77, 0.0, false, false)


func _build_lookout(quality: int) -> void:
	_set_site(LOOKOUT, 15.70, 0.15, 0.04)
	var stone := _surface()
	var frame := _surface()
	var roof := _surface()
	var lamps := _surface()
	_box(stone, Vector3(0.0, -0.20, 0.0), Vector3(10.7, 0.38, 13.9), CONCRETE.darkened(0.05))
	for z: float in [-5.2, 0.0, 5.2]:
		for x: float in [-4.6, -0.20, 4.37]:
			var grade := _ground_local(x, z)
			var bottom := minf(grade - 0.42, -0.40)
			var pier_top := -0.37
			_box(stone, Vector3(x, (pier_top + bottom) * 0.5, z),
				Vector3(0.53, pier_top - bottom, 0.53), CONCRETE.darkened(0.17))
			_box(stone, Vector3(x, bottom + 0.37, z), Vector3(0.85, 0.53, 0.85), CONCRETE.darkened(0.26))
			_box(stone, Vector3(x, -0.44, z), Vector3(0.72, 0.22, 0.65), CONCRETE.darkened(0.12))
		_box(stone, Vector3(0.0, -0.48, z), Vector3(10.20, 0.27, 0.38), CONCRETE.darkened(0.16))
	for x: float in [-5.19, 5.19]:
		_box(stone, Vector3(x, -0.15, 0.0), Vector3(0.27, 0.44, 13.99), CONCRETE.lightened(0.07))
	var surface := _surface()
	for j in 9:
		_box(surface, Vector3(1.39, 0.052, (float(j) - 4.0) * 0.63),
			Vector3(4.76, 0.12, 0.61), TIMBER.lerp(TRIM, 0.25 + float((j * 7) % 5) * 0.071))
	for x: float in [-0.88, 3.56]:
		for z: float in [-2.49, 2.49]:
			_box(stone, Vector3(x, 0.10, z), Vector3(0.46, 0.26, 0.46), CONCRETE)
			_box(frame, Vector3(x, 1.51, z), Vector3(0.215, 2.68, 0.21), TIMBER.lightened(0.15))
			_segment(frame, Vector3(x, 2.27, z), Vector3(1.39 + (x - 1.39) * 0.72, 2.84, z), 0.115, TRIM)
		_box(frame, Vector3(x, 2.82, 0.0), Vector3(0.224, 0.22, 5.32), TRIM)
	_box(frame, Vector3(1.34, 2.82, -2.49), Vector3(4.75, 0.22, 0.20), TRIM)
	_box(frame, Vector3(1.34, 2.82, 2.49), Vector3(4.75, 0.22, 0.20), TRIM)
	var deck_origin := _origin
	_origin += _frame.x * 1.34
	_gabled_roof(roof, 2.72, 2.98, 2.91, 4.22, Color("#4b535b"), quality, false)
	_origin = deck_origin
	for j in 12:
		var z := float(j) / 11.0 * 12.9 - 6.45
		_box(stone, Vector3(5.12, 0.096, z), Vector3(0.45, 0.27, 0.96), CONCRETE.darkened(0.17))
		_box(frame, Vector3(5.12, 0.51, z), Vector3(0.12, 0.62, 0.13), TIMBER)
	_box(frame, Vector3(5.12, 0.86, 0.0), Vector3(0.19, 0.15, 13.37), TRIM)
	for z: float in [-5.54, 4.5]:
		_box(frame, Vector3(1.31, 0.44, z), Vector3(2.06, 0.12, 0.54), TRIM)
		for x: float in [0.52, 2.1]:
			_box(stone, Vector3(x, 0.18, z), Vector3(0.21, 0.46, 0.49), CONCRETE)
	_box(frame, Vector3(1.16, 2.81, 2.66), Vector3(2.26, 0.37, 0.079), TIMBER.lightened(0.12))
	_label("RIDGE LOOKOUT", Vector3(1.16, 2.806, 2.709), Basis.IDENTITY, 0.24, Color("#ddcbb2"))
	for x: float in [-0.72, 2.74]:
		_box(roof, Vector3(x, 2.51, 2.60), Vector3(0.17, 0.29, 0.16), IRON)
		_box(lamps, Vector3(x, 2.52, 2.694), Vector3(0.115, 0.17, 0.041), Color("#f3bb77"))
	_commit("LookoutFootings", stone, 0.95, 0.0, false, false)
	_commit("LookoutDeck", surface, 0.83, 0.0, false, false)
	_commit("LookoutTimber", frame, 0.84, 0.0, false, quality > 0)
	_commit("LookoutCanopy", roof, 0.59, 0.19, false, false)
	_commit("LookoutLanterns", lamps, 0.65, 0.0, true, false)


func _build_hairpin_retaining_wall() -> void:
	var wall := _surface()
	var cabinet := _surface()
	var lights := _surface()
	var turn := _track.forward_at(1597.0).cross(_track.forward_at(1617.0)).y
	var inner := -signf(turn)
	for i in 26:
		var dist := 1550.0 + float(i) * 1.73
		var offset := _track.half_width_at(dist) + _track.shoulder_width_at(dist) + 2.3
		_set_site(dist, inner * offset, 0.0, -0.34)
		var top := 0.72 + sin(PI * float(i) / 25.0) * 2.20
		var bottom := minf(_ground_local(0.0, 0.0) - 0.33, -0.45)
		_box(wall, Vector3(0.0, (top + bottom) * 0.5, 0.0), Vector3(0.63, top - bottom, 1.80), CONCRETE.darkened(0.11))
		var face := -inner * 0.34
		for row in range(ceili((top - bottom) / 0.42)):
			var y := bottom + 0.28 + float(row) * 0.42
			if y + 0.15 >= top:
				break
			var stagger := 0.25 if row % 2 == 0 else -0.19
			for block in 2:
				var shade := float((i * 11 + row * 7 + block * 13) % 17) / 265.0
				var stain := Color("#59605e").lerp(CONCRETE, smoothstep(bottom, top, y + 0.3) * 0.70 + 0.23)
				var z := -0.42 + float(block) * 0.84 + stagger * 0.33
				# Inset seams reveal the backing concrete between the visible block faces.
				_quad(wall, Vector3(face, y - 0.195, z - 0.409), Vector3(face, y + 0.195, z - 0.409),
					Vector3(face, y - 0.195, z + 0.409), Vector3(face, y + 0.195, z + 0.409),
					stain.darkened(shade), Vector3.RIGHT * -inner)
		_box(wall, Vector3(-inner * 0.045, top, 0.0), Vector3(0.82, 0.13, 1.82), CONCRETE.lightened(0.08))
	var edge := _track.half_width_at(FLASHER) + _track.shoulder_width_at(FLASHER)
	_set_site(FLASHER, inner * (edge + 1.28), 0.0, -0.14)
	_box(cabinet, Vector3(0.0, 1.25, 0.0), Vector3(0.117, 3.31, 0.12), IRON)
	for x: float in [-0.31, 0.31]:
		_box(cabinet, Vector3(x, 2.70, 0.0), Vector3(0.48, 0.48, 0.18), IRON.darkened(0.19))
		_box(cabinet, Vector3(x, 2.94, 0.11), Vector3(0.47, 0.095, 0.31), IRON.darkened(0.21))
		_box(lights, Vector3(x, 2.70, 0.101), Vector3(0.34, 0.33, 0.052), Color("#cb7333"))
		_box(lights, Vector3(x, 2.73, 0.134), Vector3(0.24, 0.19, 0.024), Color("#ffba58"))
	_commit("LowerSwitchbackMasonry", wall, 0.97, 0.0, false, false, CONCRETE_GRAIN)
	_commit("LowerSwitchbackWarningCabinet", cabinet, 0.58, 0.08, false, false)
	_commit("LowerSwitchbackWarningLamps", lights, 0.73, 0.0, true, false)


func _window(frame: SurfaceTool, panes: SurfaceTool, at: Vector3, front: bool, width: float, height: float) -> void:
	var outward := Vector3.BACK if front else Vector3.RIGHT
	var horizontal := Vector3.RIGHT if front else Vector3.BACK
	var dimensions := horizontal * width + Vector3.UP * height
	_box(frame, at, dimensions + outward * 0.11, Color("#312d29"))
	var face := at + outward * 0.063
	_box(panes, face + Vector3.UP * 0.10 * height, dimensions * Vector3(0.91, 0.69, 0.91) + outward * 0.028, Color("#d99459"))
	_box(panes, face + Vector3.UP * 0.29 * height + outward * 0.016,
		dimensions * Vector3(0.92, 0.30, 0.92) + outward * 0.026, Color("#ffbf84"))
	_box(frame, face - Vector3.UP * (height * 0.45), horizontal * (width + 0.11) + Vector3.UP * 0.095 + outward * 0.18, TRIM)
	_box(frame, face + outward * 0.022, horizontal * 0.048 + Vector3.UP * (height + 0.015) + outward * 0.064, TRIM)
	_box(frame, face + outward * 0.031 + Vector3.UP * 0.20 * height,
		horizontal * width + Vector3.UP * 0.045 + outward * 0.057, TRIM.darkened(0.16))


func _gabled_roof(batch: SurfaceTool, half_width: float, half_length: float, eaves: float, peak: float, color: Color, quality: int, close_gable := true) -> void:
	for side: float in [-1.0, 1.0]:
		var low := side * half_width
		var a := Vector3(0.0, peak, -half_length)
		var b := Vector3(0.0, peak, half_length)
		var c := Vector3(low, eaves, -half_length)
		var d := Vector3(low, eaves, half_length)
		var normal := Vector3(signf(side) * (peak - eaves), half_width, 0.0).normalized()
		_quad(batch, a, b, c, d, color.darkened(0.07 if side < 0.0 else 0.0), normal)
		_box(batch, Vector3(low, eaves - 0.065, 0.0), Vector3(0.22, 0.18, half_length * 2.0 + 0.1), color.lightened(0.09))
		var ribs := maxi(12, roundi(half_length * (7.8 if quality > 0 else 4.2)))
		for i in ribs:
			var z := lerpf(-half_length + 0.052, half_length - 0.052, float(i) / float(ribs - 1))
			var shade := color.lerp(Color("#74818a"), 0.1 + float((i * 7) % 8) * 0.036)
			_segment(batch, Vector3(low, eaves + 0.025, z), Vector3(0.0, peak + 0.025, z), 0.046, shade)
		for z: float in [-half_length, half_length]:
			_segment(batch, Vector3(low, eaves - 0.015, z), Vector3(0.0, peak, z), 0.175, color.darkened(0.19))
	_box(batch, Vector3(0.0, peak + 0.034, 0.0), Vector3(0.26, 0.12, half_length * 2.0 + 0.06), color.lightened(0.13))
	if close_gable:
		for side: float in [-1.0, 1.0]:
			var z := side * (half_length - 0.71)
			_triangle(batch, Vector3(-half_width + 0.32, eaves - 0.03, z), Vector3(0.0, peak - 0.07, z),
				Vector3(half_width - 0.32, eaves - 0.03, z), TRIM.darkened(0.25), Vector3.BACK * side)


func _foundation(batch: SurfaceTool, center: Vector2, size: Vector2, top: float, color: Color) -> void:
	var half := size * 0.5
	var corners: Array[Vector2] = [center + Vector2(-half.x, -half.y), center + Vector2(-half.x, half.y),
		center + Vector2(half.x, half.y), center + Vector2(half.x, -half.y)]
	var bottom := top - 0.25
	for p in corners:
		bottom = minf(bottom, _ground_local(p.x, p.y) - 0.32)
	_box(batch, Vector3(center.x, (top + bottom) * 0.5, center.y), Vector3(size.x, top - bottom, size.y), color)


func _set_site(station: float, lateral: float, turn: float, raise: float) -> void:
	var tangent := _track.forward_at(station)
	_frame = Basis(tangent.cross(Vector3.UP), Vector3.UP, -tangent)
	_origin = _track.position_at(station) + _frame.x * lateral + Vector3.UP * raise
	_frame = _frame.rotated(Vector3.UP, turn)


func _ground_local(x: float, z: float) -> float:
	var point := _world(Vector3(x, 0.0, z))
	return float(_height_at.call(Vector2(point.x, point.z))) - _origin.y


func _world(point: Vector3) -> Vector3:
	return _origin + _frame * point


func _surface() -> SurfaceTool:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	return surface


func _commit(name: String, batch: SurfaceTool, roughness: float, metallic: float, luminous: bool, shadows: bool,
		grain: Texture2D = null) -> void:
	var material := StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	material.vertex_color_is_srgb = true
	material.roughness = roughness
	material.metallic = metallic
	if luminous:
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	if grain:
		material.albedo_texture = grain
		material.uv1_triplanar = true
		material.uv1_world_triplanar = true
		material.uv1_scale = Vector3(0.89, 0.88, 0.89)
	var mesh := MeshInstance3D.new()
	mesh.name = name
	mesh.mesh = batch.commit()
	mesh.material_override = material
	mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_track.add_child(mesh)


func _label(message: String, at: Vector3, direction: Basis, height: float, color: Color) -> void:
	var label := Label3D.new()
	label.text = message
	label.font = SIGN_FONT
	label.font_size = 72
	label.pixel_size = height / 72.0
	label.outline_size = 0
	label.modulate = color
	label.double_sided = false
	label.position = _world(at)
	label.basis = _frame * direction
	_track.add_child(label)


func _vertex(batch: SurfaceTool, p: Vector3, normal: Vector3, color: Color) -> void:
	batch.set_normal(_frame * normal)
	batch.set_color(color)
	batch.add_vertex(_world(p))


func _triangle(batch: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, color: Color, facing: Vector3) -> void:
	var normal := (c - a).cross(b - a).normalized()
	_vertex(batch, a, facing, color)
	_vertex(batch, b if normal.dot(facing) > 0.0 else c, facing, color)
	_vertex(batch, c if normal.dot(facing) > 0.0 else b, facing, color)


func _quad(batch: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, color: Color, facing: Vector3) -> void:
	_triangle(batch, a, b, c, color, facing)
	_triangle(batch, c, b, d, color, facing)


func _box(batch: SurfaceTool, center: Vector3, size: Vector3, color: Color, rotation := Basis.IDENTITY) -> void:
	var half := size * 0.50
	for axis in 3:
		var x := rotation[(axis + 1) % 3] * half[(axis + 1) % 3]
		var y := rotation[(axis + 2) % 3] * half[(axis + 2) % 3]
		for side: float in [-1.0, 1.0]:
			var normal := rotation[axis] * side
			var midpoint := center + normal * half[axis]
			_quad(batch, midpoint - x - y, midpoint - x + y, midpoint + x - y, midpoint + x + y, color, normal)


func _segment(batch: SurfaceTool, a: Vector3, b: Vector3, width: float, color: Color) -> void:
	var up := a.direction_to(b)
	var helper := Vector3.RIGHT if absf(up.dot(Vector3.FORWARD)) > 0.96 else Vector3.FORWARD
	var across := up.cross(helper).normalized()
	_box(batch, (a + b) * 0.5, Vector3(width, a.distance_to(b), width), color, Basis(across, up, across.cross(up)))
