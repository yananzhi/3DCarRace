extends RefCounted

const STEEL := Color("#384b55")
const CONCRETE := Color("#777a78")
const CREAM := Color("#c7c3a7")

var _track: RaceTrack
var _basis: Basis
var _origin: Vector3
var _stone: SurfaceTool
var _lit: SurfaceTool
var _sector := -1


func build(track: RaceTrack, quality: int) -> void:
	_track = track
	# The props are grouped by the part of town that uses them.
	for station: float in [21.0, 93.0, 163.0, 241.0, 307.0, 386.0, 461.0, 529.0, 638.0, 737.0,
			808.0, 876.0, 953.0, 1105.0, 1184.0, 1285.0, 1384.0, 1469.0, 1558.0]:
		var sector := floori(station / 290.0)
		if sector != _sector:
			_flush()
			_stone = _surface()
			_lit = _surface()
			_sector = sector
		var side := -1.0 if int(station) % 3 == 0 else 1.0
		# Keep the district and side of the stop while shifting its footprint
		# clear of the lamp foundations (24 m on the left, 48 m on the right).
		var pitch := 24.0 if side < 0 else 48.0
		var first := 12.0 if side < 0 else 20.0
		var gap := wrapf(station - first, -pitch * 0.5, pitch * 0.5)
		var shift := 0.0
		if absf(gap) < 3.1:
			shift = (-3.1 if gap < 0 else 3.1) - gap
		_site(station + shift, side)
		if station < 465.0:
			if station in [93.0, 307.0, 386.0]:
				_shelter(side, quality)
			else:
				_seating(quality)
		elif station < 1030.0:
			if station in [529.0, 737.0, 953.0]:
				_delivery(side, station < 850.0)
			else:
				_dock_furniture(quality)
		elif station in [1105.0, 1285.0, 1469.0]:
			_street_stall(side, quality)
		else:
			_seating(quality)
	_flush()


func _site(station: float, side: float) -> void:
	var forward := _track.forward_at(station)
	var right := forward.cross(Vector3.UP)
	var margin := _track.half_width_at(station) + _track.shoulder_width_at(station) + 2.0
	_origin = _track.position_at(station) + right * side * margin + Vector3.UP * 0.123
	_basis = Basis(right, Vector3.UP, -forward)


func _shelter(side: float, quality: int) -> void:
	for z: float in [-2.22, 2.22]:
		_box(_stone, Vector3(0.68 * side, 1.22, z), Vector3(0.11, 2.44, 0.12), STEEL)
		_box(_stone, Vector3(-0.50 * side, 1.20, z), Vector3(0.073, 2.4, 0.081), STEEL)
	_box(_stone, Vector3(0.05, 2.47, 0), Vector3(1.81, 0.11, 5.0), Color("#41666a"))
	_box(_stone, Vector3(-0.84 * side, 2.38, 0), Vector3(0.055, 0.19, 5.0), CREAM)
	_box(_lit, Vector3(0.25, 2.40, 0), Vector3(0.13, 0.025, 3.7), Color("#f4dcbc"))
	_box(_stone, Vector3(0.65 * side, 0.48, 0), Vector3(0.47, 0.10, 2.82), Color("#9b7050"))
	for z: float in [-0.96, 0.96]:
		_box(_stone, Vector3(0.65 * side, 0.23, z), Vector3(0.25, 0.46, 0.10), STEEL)
	_box(_stone, Vector3(0.38 * side, 1.28, 1.77), Vector3(0.11, 1.22, 0.75), STEEL)
	_box(_stone, Vector3(0.45 * side, 1.20, 1.77), Vector3(0.083, 2.4, 0.11), STEEL)
	_box(_stone, Vector3(0.69 * side, 0.84, 0), Vector3(0.083, 0.18, 4.44), STEEL)
	_box(_lit, Vector3(0.31 * side, 1.29, 1.77), Vector3(0.035, 1.07, 0.62), Color("#c2d4c7"))
	if quality > 0:
		for i in 4:
			_box(_stone, Vector3(0.286 * side, 1.60 - float(i) * 0.16, 1.77 + float(i % 2) * 0.04),
				Vector3(0.016, 0.028, 0.44 - float(i) * 0.05), Color("#4d7472").lerp(Color("#95584b"), float(i % 3) * 0.38))


func _seating(quality: int) -> void:
	for z: float in [-1.57, 1.57]:
		_box(_stone, Vector3(0.0, 0.25, z), Vector3(1.25, 0.5, 0.81), CONCRETE)
		_box(_stone, Vector3(0.0, 0.49, z), Vector3(1.31, 0.105, 0.87), Color("#565b52"))
		_shrub(Vector3(0, 0.71, z), 0.31)
		if quality > 0:
			_shrub(Vector3(0.22, 0.65, z + 0.16), 0.22)
	for slat in range(-1, 2):
		_box(_stone, Vector3(slat * 0.153, 0.51, 0), Vector3(0.135, 0.11, 2.55), Color("#aa7659"))
	for z: float in [-0.87, 0.87]:
		_box(_stone, Vector3(0, 0.23, z), Vector3(0.39, 0.46, 0.087), STEEL)


func _dock_furniture(quality: int) -> void:
	var red := Color("#855547")
	for z: float in [-1.44, 1.44]:
		_box(_stone, Vector3(0.32, 0.46, z), Vector3(0.88, 0.92, 1.24), red)
		_box(_stone, Vector3(0.32, 0.93, z), Vector3(0.94, 0.13, 1.29), STEEL)
		if quality > 0:
			for rib in 4:
				_box(_stone, Vector3(-0.14, 0.45, z + (float(rib) - 1.5) * 0.29), Vector3(0.045, 0.81, 0.06), red.lightened(0.19))
	_box(_stone, Vector3(-0.45, 0.52, 0), Vector3(0.10, 1.04, 0.17), STEEL)
	_box(_lit, Vector3(-0.45, 0.91, 0), Vector3(0.105, 0.18, 0.174), Color("#db944b"))


func _delivery(side: float, blue: bool) -> void:
	var paint := Color("#537987") if blue else Color("#8f8673")
	var glass := Color("#253d49")
	_box(_stone, Vector3(0.18, 0.60, 0), Vector3(1.60, 0.47, 4.30), paint)
	_box(_stone, Vector3(0.18, 1.16, -1.24), Vector3(1.57, 1.21, 1.54), paint)
	_box(_stone, Vector3(0.18, 1.24, -2.022), Vector3(1.21, 0.44, 0.028), glass)
	for x: float in [-0.62, 0.98]:
		_box(_stone, Vector3(x, 1.24, -1.24), Vector3(0.027, 0.45, 1.20), glass)
		for z: float in [-1.23, 1.42]:
			_wheel(Vector3(x, 0.31, z))
	_box(_stone, Vector3(0.18, 1.25, 0.89), Vector3(1.65, 1.21, 2.41), CREAM.darkened(0.17))
	_box(_stone, Vector3(0.18, 1.30, 2.11), Vector3(0.033, 1.08, 0.044), STEEL)
	_box(_stone, Vector3(0.18, 0.42, 2.15), Vector3(1.71, 0.14, 0.14), STEEL)
	for x: float in [-0.44, 0.80]:
		_box(_lit, Vector3(x, 0.68, 2.16), Vector3(0.16, 0.13, 0.028), Color("#ad5345"))
	_box(_lit, Vector3(0.18 - side * 0.83, 1.25, 0.82), Vector3(0.019, 0.36, 1.27), paint)


func _street_stall(side: float, quality: int) -> void:
	var timber := Color("#775441")
	_box(_stone, Vector3(0.35 * side, 1.05, 0), Vector3(1.0, 2.10, 2.44), timber)
	_box(_stone, Vector3(-0.25 * side, 0.94, 0), Vector3(0.49, 0.10, 2.19), CREAM.darkened(0.13))
	_box(_lit, Vector3(-0.162 * side, 1.45, 0), Vector3(0.07, 0.82, 1.82), Color("#dda66e"))
	for strip in 12:
		var z := (float(strip) - 5.5) * 0.225
		var awning := Color("#8d5647") if strip % 2 == 0 else CREAM
		_box(_stone, Vector3(0.0, 2.25, z), Vector3(1.83, 0.09, 0.226), awning, Basis(Vector3.BACK, side * 0.16))
	if quality > 0:
		for z: float in [-1.46, 1.59]:
			_box(_stone, Vector3(0.3 * side, 0.24, z), Vector3(0.64, 0.48, 0.56), timber.lightened(0.15))
			_box(_stone, Vector3(0.3 * side, 0.48, z), Vector3(0.65, 0.064, 0.57), STEEL)


func _wheel(center: Vector3) -> void:
	var rubber := Color("#272932")
	for i in 10:
		var a := TAU * float(i) / 10.0
		var b := TAU * float(i + 1) / 10.0
		var left := Vector3(0, cos(a), sin(a)) * 0.30
		var right := Vector3(0, cos(b), sin(b)) * 0.30
		var depth := Vector3.RIGHT * 0.12
		_quad(_stone, center + left - depth, center + right - depth, center + left + depth, center + right + depth, rubber)
		for face in [-1.0, 1.0]:
			_triangle(_stone, center + depth * face, center + left + depth * face, center + right + depth * face, rubber)
	_box(_stone, center, Vector3(0.28, 0.21, 0.21), CONCRETE)


func _shrub(center: Vector3, radius: float) -> void:
	for i in 5:
		var yaw := TAU * float(i) / 5.0
		var u := Vector3(cos(yaw), 0, sin(yaw)) * radius
		var v := Vector3(cos(yaw + TAU / 5), 0, sin(yaw + TAU / 5)) * radius
		_triangle(_stone, center + u, center + v, center + Vector3.UP * radius * 0.77, Color("#52644c").lightened(float(i) * 0.036))


func _box(batch: SurfaceTool, center: Vector3, size: Vector3, tint: Color, frame := Basis.IDENTITY) -> void:
	var half := size * 0.5
	for axis in 3:
		for side: float in [-1.0, 1.0]:
			var p := center + frame[axis] * half[axis] * side
			var x := frame[(axis + 1) % 3] * half[(axis + 1) % 3] * side
			var y := frame[(axis + 2) % 3] * half[(axis + 2) % 3]
			_quad(batch, p - x - y, p - x + y, p + x - y, p + x + y, tint)


func _quad(batch: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, tint: Color) -> void:
	_triangle(batch, a, b, c, tint)
	_triangle(batch, c, b, d, tint)


func _triangle(batch: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, tint: Color) -> void:
	var normal := _basis * (c - a).cross(b - a).normalized()
	for p: Vector3 in [a, b, c]:
		batch.set_normal(normal)
		batch.set_color(tint)
		batch.add_vertex(_origin + _basis * p)


func _surface() -> SurfaceTool:
	var batch := SurfaceTool.new()
	batch.begin(Mesh.PRIMITIVE_TRIANGLES)
	return batch


func _flush() -> void:
	for batch: SurfaceTool in [_stone, _lit]:
		if not batch:
			continue
		var mesh := batch.commit()
		if not mesh or mesh.get_surface_count() == 0:
			continue
		var material := StandardMaterial3D.new()
		material.vertex_color_use_as_albedo = true
		material.vertex_color_is_srgb = true
		material.roughness = 0.82
		material.cull_mode = BaseMaterial3D.CULL_DISABLED
		if batch == _lit:
			material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		var node := MeshInstance3D.new()
		node.name = "StreetFurniture%d%s" % [_sector, "Lit" if batch == _lit else ""]
		node.mesh = mesh
		node.material_override = material
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_track.add_child(node)

