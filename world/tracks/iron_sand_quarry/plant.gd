extends RefCounted
## Steelwork is batched per yard and material so each yard can be culled separately.

const FONT := preload("res://art/fonts/BarlowCondensed-BoldItalic.ttf")
const PALETTE := [
	Color("#38464e"), Color("#85949c"), Color("#aa6551"), Color("#c68a29"),
	Color("#817975"), Color("#293941"), Color("#ffe3a6"),
]
enum { STEEL, ZINC, OXIDE, SAFETY, CONCRETE, GLASS, LAMP }

var _yard: Node3D
var _quality: int
var _ore: ShaderMaterial
var _materials: Array[StandardMaterial3D] = []
var _boxes: Array[Array] = []


func _setup(yard: Node3D, quality: int, earth: ShaderMaterial = null) -> void:
	_yard = yard
	_quality = quality
	_ore = earth
	for i in PALETTE.size():
		var material := DuskLighting.material(PALETTE[i], 0.0, 0.38 if i == GLASS else 0.83, i == LAMP)
		_materials.append(material)
		_boxes.append([])


func build(yard: Node3D, kind: int, quality: int, earth: ShaderMaterial) -> void:
	_setup(yard, quality, earth)
	match kind:
		0:
			_mill()
		1:
			_tip()
		2:
			_loadout()
		3:
			_scale()
		4:
			_hauler()
	_flush()


func gallery(yard: Node3D, quality: int, height: float) -> void:
	_setup(yard, quality)
	var start := Vector3(-32, height, 0)
	var end := Vector3(32, height + 2.5, 0)
	_conveyor(start, end, 4.8, false)
	_railing(start + Vector3(0, 2, 2.22), end + Vector3(0, 2, 2.22), 24)
	for side: float in [-1.0, 1.0]:
		var p := start if side < 0 else end
		_box(CONCRETE, Vector3(p.x, -2, 0), Vector3(9, 6, 9))
		for x: float in [-3, 3]:
			for z: float in [-3, 3]:
				var foot := Vector3(p.x + x, 0, z)
				_beam(STEEL, foot, foot + Vector3.UP * p.y, 0.66)
				_beam(ZINC, foot, p + Vector3(x, -1, -z), 0.27)
			_beam(STEEL, Vector3(p.x + x, 0, 3), p + Vector3(-x, -1, 3), 0.34)
		_box(OXIDE, p + Vector3.UP * 1.4, Vector3(8.5, 5.4, 8.5))
		_box(STEEL, p + Vector3.UP * 4.32, Vector3(9, 0.5, 9))
		_box(GLASS, p + Vector3(0, 2.6, 4.3), Vector3(6.5, 1.0, 0.16))
		_box(SAFETY, p + Vector3(0, -0.97, 0), Vector3(9.2, 0.32, 9.2))
		_ladder(p + Vector3(1.8, -p.y, 4.35), p.y + 4.4)
		_silo(Vector3(p.x + side * 7, 0, -1), 3.8, p.y + 3.8)
		_conveyor(p + Vector3(side * 2, 0, -1), Vector3(p.x + side * 16, 1.2, -31), 3.3)
	for x: float in [-14, 0, 14]:
		_work_light(start.lerp(end, (x + 32) / 64) + Vector3(0, -0.37, 1.8), Vector3(2.3, 0.17, 0.6))
	_flush()


func _hauler() -> void:
	# Local X points down the loading bay; the open box slopes up to a canopy above the cab.
	_box(CONCRETE, Vector3(0, -0.25, 0), Vector3(24, 0.52, 14))
	_box(STEEL, Vector3(0, 2.6, 0), Vector3(13.8, 1.8, 6.8))
	_box(SAFETY, Vector3(5.5, 3.9, 0), Vector3(4.3, 2.35, 7.8))
	_box(GLASS, Vector3(5.8, 6.0, 1.65), Vector3(3.3, 2.1, 3.6))
	_box(SAFETY, Vector3(5.8, 7.13, 1.65), Vector3(3.6, 0.24, 3.95))
	_box(STEEL, Vector3(7.76, 3.82, 0), Vector3(0.24, 1.78, 5.6))
	_box(SAFETY, Vector3(0, 4.8, 0), Vector3(10.5, 0.48, 8.6))
	_box(STEEL, Vector3(-1.6, 6.5, 0), Vector3(10.0, 1.5, 7.6))
	_box(SAFETY, Vector3(3.9, 6.36, 0), Vector3(0.42, 3.45, 8.6), Basis(Vector3.BACK, -0.22))
	_box(SAFETY, Vector3(6, 7.94, 0), Vector3(4, 0.4, 8.6))
	var rubber := DuskLighting.material(Color("#171619"), 0, 0.91)
	for side: float in [-1.0, 1.0]:
		var z := 4.18 * side
		_box(SAFETY, Vector3(-1.77, 6.05, z), Vector3(11.5, 2.56, 0.3))
		_box(STEEL, Vector3(-1.77, 7.35, z), Vector3(12, 0.21, 0.56))
		for rib in 7:
			_box(OXIDE, Vector3(-6.96 + 1.61 * rib, 6, z * 1.05), Vector3(0.17, 2.44, 0.18), Basis(Vector3.BACK, -0.32))
		_box(ZINC, Vector3(6.75, 6.05, 1.65 + side * 1.8), Vector3(0.15, 2.1, 0.12))
		_work_light(Vector3(7.8, 4.0, side * 3.32), Vector3(0.15, 0.52, 0.82))
		for x: float in [-4.1, 4.8]:
			for hub in 2:
				var wheel := CylinderMesh.new()
				wheel.radial_segments = 20
				wheel.rings = 0
				wheel.top_radius = 2.12 if hub == 0 else 1.12
				wheel.bottom_radius = wheel.top_radius
				wheel.height = 1.78 if hub == 0 else 0.19
				var part := MeshInstance3D.new()
				part.mesh = wheel
				part.material_override = rubber if hub == 0 else _materials[SAFETY]
				part.rotation.x = PI / 2.0
				part.position = Vector3(x, 2.13, side * (3.44 + 0.90 * hub))
				_yard.add_child(part)
	_ladder(Vector3(6.6, 0.5, 4.16), 4.55)
	_railing(Vector3(4.2, 5.05, 4.1), Vector3(7.37, 5.05, 4.1), 3)


func _mill() -> void:
	_box(CONCRETE, Vector3(4, -1.0, 6), Vector3(27, 2, 26))
	for x: float in [-5.5, 13.5]:
		for z: float in [-0.5, 13.5]:
			_box(CONCRETE, Vector3(x, 0.65, z), Vector3(2.3, 1.3, 2.3))
			_beam(STEEL, Vector3(x, 1.0, z), Vector3(x, 17.8, z), 0.76)
			_beam(ZINC, Vector3(x, 2.0, z), Vector3(x, 12.0, 13.0 - z), 0.31)
	for z: float in [-0.5, 13.5]:
		_beam(STEEL, Vector3(-5.5, 7.2, z), Vector3(13.5, 7.2, z), 0.69)
		_beam(STEEL, Vector3(-5.5, 16.2, z), Vector3(13.5, 16.2, z), 0.69)
		if z < 0.0:
			_beam(ZINC, Vector3(-5.5, 2.5, z), Vector3(13.5, 15.6, z), 0.38)
			_beam(ZINC, Vector3(13.5, 2.5, z), Vector3(-5.5, 15.6, z), 0.38)

	_hopper(Vector3(4, 10.2, 6.5), Vector2(5, 4), Vector2(21, 15), 8.1)
	_box(OXIDE, Vector3(4, 20.2, 6.5), Vector3(21, 4.0, 15))
	_box(ZINC, Vector3(4, 22.9, 6.5), Vector3(22, 1.4, 16))
	_box(STEEL, Vector3(-1, 24.8, 3.5), Vector3(10, 3.4, 8))
	_box(ZINC, Vector3(-1, 26.6, 3.5), Vector3(10.6, 0.53, 8.6))
	var ribs := 2 if _quality > 0 else 4
	for x in range(-6, 16, ribs):
		_box(ZINC, Vector3(x, 20.1, 14.04), Vector3(0.14, 4.4, 0.24))
	_box(STEEL, Vector3(4.0, 20.3, 14.22), Vector3(8.5, 2.5, 0.25))
	_label("ORE  /  05", Vector3(4.0, 20.24, 14.37), 0.027)
	_box(SAFETY, Vector3(4.0, 11.5, 15.2), Vector3(21.0, 0.34, 2.1))
	_railing(Vector3(-6.5, 11.68, 16.25), Vector3(14.5, 11.68, 16.25), 7)

	_conveyor(Vector3(-51, 3.2, -4), Vector3(-6.0, 24.0, 3.0), 4.8)
	_conveyor(Vector3(8, 24.8, 2), Vector3(38, 23.3, -11), 3.5)
	_stockpile(Vector3(-42, -0.12, -15), Vector2(11, 7.8), 7.7)
	_stockpile(Vector3(-23, -0.12, -17), Vector2(8.4, 6.3), 5.8)
	_silo(Vector3(24, 0, -11), 4.8, 20.2)
	_silo(Vector3(37.5, 0, -11), 4.4, 22.3)
	_shed(Vector3(35, 0, 11), Vector3(19, 6.0, 13))
	_box(SAFETY, Vector3(4.0, 8.5, 14.5), Vector3(13.0, 0.7, 8.0))
	_box(STEEL, Vector3(4.0, 8.1, 18.5), Vector3(13.0, 0.2, 0.3))
	for x: float in [-0.2, 8.2]:
		_work_light(Vector3(x, 7.95, 16.8), Vector3(1.5, 0.10, 0.45))
	if _quality > 0:
		var work_light := OmniLight3D.new()
		work_light.light_color = Color("#ffc785")
		work_light.light_energy = 1.80
		work_light.omni_range = 14.0
		work_light.position = Vector3(4.0, 7.7, 16.8)
		_yard.add_child(work_light)
	_light_pole(Vector3(-33, 0, 20), 10.5)
	_light_pole(Vector3(44, 0, 22), 10.5)
	if _quality > 0:
		_ladder(Vector3(14.5, 0.5, 13.45), 11.0)


func _tip() -> void:
	_box(CONCRETE, Vector3(0, 1.26, -6.0), Vector3(45, 2.6, 20))
	_box(STEEL, Vector3(0, 2.62, -6.0), Vector3(26, 0.14, 13))
	for x: float in [-14.0, 14.0]:
		for z: float in [-14.5, 1.5]:
			_beam(OXIDE, Vector3(x, 2, z), Vector3(x, 10, z), 0.61)
		_beam(ZINC, Vector3(x, 6.4, 1.5), Vector3(x * 0.70, 9.5, 1.5), 0.29)
	_box(STEEL, Vector3(0, 10.0, -6), Vector3(32, 1.0, 18.7))
	_box(ZINC, Vector3(0, 10.6, -6), Vector3(32, 0.27, 18.7))
	_box(SAFETY, Vector3(0, 9.8, 3.42), Vector3(31, 0.42, 0.18))
	_label("TIP FLOOR", Vector3(0, 10.11, 3.55), 0.022)
	_work_light(Vector3(-8, 9.4, 1.8), Vector3(1.7, 0.15, 0.5))
	_conveyor(Vector3(-24.5, 3.2, -3), Vector3(9.75, 8.4, -5), 3.3)
	_shed(Vector3(20, 0, 7), Vector3(10, 4, 7))


func _loadout() -> void:
	for x: float in [-11.0, 11.0]:
		for z: float in [-8.0, 8.0]:
			_box(CONCRETE, Vector3(x, 0.9, z), Vector3(2.5, 1.9, 2.5))
			_beam(STEEL, Vector3(x, 1.4, z), Vector3(x, 12, z), 0.64)
		_beam(ZINC, Vector3(x, 2.0, 8), Vector3(x, 11.0, -8), 0.31)
	_hopper(Vector3(0, 6.3, 0), Vector2(4, 5), Vector2(25.0, 16.0), 6.4)
	_box(OXIDE, Vector3(0, 14.3, 0), Vector3(25.0, 3.2, 16.0))
	_box(ZINC, Vector3(0, 16.1, 0), Vector3(25.5, 0.4, 16.5))
	_box(STEEL, Vector3(0, 14.3, 8.1), Vector3(11, 2.0, 0.26))
	_label("LOADOUT", Vector3(0, 14.25, 8.24), 0.024)
	_conveyor(Vector3(-32.0, 2.3, -12), Vector3(-8.5, 15.6, -3), 3.0)
	_stockpile(Vector3(-23, -0.12, -9.0), Vector2(9.0, 5.4), 4.8)
	_work_light(Vector3(0, 6.14, 3.0), Vector3(1.55, 0.12, 0.45))
	_shed(Vector3(21, 0, 8), Vector3(12, 4.6, 8))


func _scale() -> void:
	_shed(Vector3(0, 0, 0), Vector3(21, 5.3, 10))
	_box(CONCRETE, Vector3(0, 0.12, 9.5), Vector3(28, 0.32, 4.7))
	for x: float in [-11, 11]:
		_light_pole(Vector3(x, 0, 7), 7.0)


func _conveyor(start: Vector3, finish: Vector3, width: float, support := true) -> void:
	var lateral := (finish - start).cross(Vector3.UP).normalized() * width * 0.5
	var panels := maxi(3, roundi(start.distance_to(finish) / 6.0))
	_beam(STEEL, start, finish, width, 0.50)
	_beam(ZINC, start + Vector3.UP * 1.65, finish + Vector3.UP * 1.65, width, 0.65)
	for side: float in [-1.0, 1.0]:
		var a := start + lateral * side
		var b := finish + lateral * side
		_beam(SAFETY, a, b, 0.28)
		for i in panels:
			var first := a.lerp(b, float(i) / panels)
			var next := a.lerp(b, float(i + 1) / panels)
			_beam(STEEL, first, next + Vector3.UP * 1.6, 0.23)
			_beam(ZINC, first, first + Vector3.UP * 1.65, 0.18)
	if support and start.distance_to(finish) > 22.0:
		var knee := start.lerp(finish, 0.61)
		var near := knee - lateral
		var far := knee + lateral
		_beam(STEEL, near, Vector3(near.x - lateral.x, 0.0, near.z - lateral.z), 0.56)
		_beam(STEEL, far, Vector3(far.x + lateral.x, 0.0, far.z + lateral.z), 0.56)
		_beam(ZINC, near, Vector3(far.x, 0.0, far.z), 0.26)


func _silo(base: Vector3, radius: float, top: float) -> void:
	for x: float in [-0.7, 0.7]:
		for z: float in [-0.7, 0.7]:
			var foot := base + Vector3(x * radius, 0, z * radius)
			_beam(STEEL, foot, foot + Vector3.UP * 9.0, 0.50)
	_round(base, 4.0, 9.0, radius * 0.32, radius, OXIDE)
	_round(base, 9.0, top, radius, radius, ZINC)
	for y: float in [9.7, top - 4.2, top - 0.32]:
		_round(base, y, y + 0.24, radius + 0.14, radius + 0.14, STEEL)
	_round(base, top, top + 1.8, radius, radius * 0.63, STEEL)
	_round(base, top + 1.8, top + 2.38, radius * 0.36, radius * 0.36, ZINC)


func _shed(center: Vector3, size: Vector3) -> void:
	_box(ZINC, center + Vector3.UP * size.y * 0.5, size)
	_box(STEEL, center + Vector3.UP * (size.y + 0.12), Vector3(size.x + 0.6, 0.48, size.z + 0.7))
	var front := center + Vector3(0.0, 0.0, (size.z + 0.18) * 0.5)
	_box(OXIDE, front + Vector3(-size.x * 0.22, 1.9, 0.0), Vector3(size.x * 0.31, 3.8, 0.23))
	for sign_x: float in [0.07, 0.29]:
		_box(GLASS, front + Vector3(size.x * sign_x, size.y * 0.63, 0.0), Vector3(size.x * 0.17, 1.15, 0.14))
	_work_light(front + Vector3(-size.x * 0.22, size.y * 0.84, 0.2), Vector3(0.96, 0.20, 0.35))


func _railing(start: Vector3, end: Vector3, sections: int) -> void:
	for height: float in [0.53, 1.06]:
		_beam(SAFETY, start + Vector3.UP * height, end + Vector3.UP * height, 0.087)
	for i in sections + 1:
		var post := start.lerp(end, float(i) / sections)
		_beam(SAFETY, post, post + Vector3.UP * 1.08, 0.10)


func _ladder(start: Vector3, height: float) -> void:
	for side: float in [-0.31, 0.31]:
		var edge := start + Vector3(side, 0, 0)
		_beam(SAFETY, edge, edge + Vector3.UP * (height + 1.03), 0.075)
	for i in int(height / 0.39):
		_box(SAFETY, start + Vector3.UP * (i * 0.39), Vector3(0.63, 0.061, 0.064))


func _work_light(p: Vector3, size: Vector3) -> void:
	_box(LAMP, p, size)


func _light_pole(p: Vector3, height: float) -> void:
	_beam(STEEL, p, p + Vector3.UP * height, 0.24)
	var tip := p + Vector3(0, height, 0.65)
	_box(STEEL, tip, Vector3(1.40, 0.35, 1.70))
	_work_light(tip - Vector3.UP * 0.18, Vector3(1.29, 0.05, 1.51))


func _hopper(base: Vector3, bottom: Vector2, top: Vector2, height: float) -> void:
	var lower := _rectangle(base, bottom * 0.5)
	var upper := _rectangle(base + Vector3.UP * height, top * 0.5)
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 4:
		var j := (i + 1) % 4
		_triangle(surface, lower[i], lower[j], upper[i])
		_triangle(surface, upper[i], lower[j], upper[j])
		_beam(STEEL, lower[i], upper[i], 0.23)
	_triangle(surface, lower[0], lower[2], lower[1])
	_triangle(surface, lower[0], lower[3], lower[2])
	_mesh(surface.commit(), OXIDE, Vector3.ZERO)


func _stockpile(center: Vector3, radius: Vector2, height: float) -> void:
	var count := 11 if _quality > 0 else 7
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var foot := PackedVector3Array()
	var rim := PackedVector3Array()
	for i in count:
		var angle := TAU * float(i) / count
		var offset := Vector2.from_angle(angle) * radius * (0.92 + 0.08 * sin(angle * 7.0))
		foot.append(center + Vector3(offset.x, 0.0, offset.y))
		rim.append(center + Vector3(offset.x * 0.47 + 1.1, height * (0.51 + 0.08 * sin(angle * 4.0)),
			offset.y * 0.53 - 0.82))
	var crest := center + Vector3(1.5, height, -1.7)
	for i in count:
		var j := (i + 1) % count
		_triangle(surface, foot[i], foot[j], rim[i])
		_triangle(surface, rim[i], foot[j], rim[j])
		_triangle(surface, rim[i], rim[j], crest)
	var pile := MeshInstance3D.new()
	pile.name = "OreStockpile"
	pile.mesh = surface.commit()
	pile.material_override = _ore
	if _quality <= 0:
		pile.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_yard.add_child(pile)


static func _rectangle(p: Vector3, half: Vector2) -> PackedVector3Array:
	return PackedVector3Array([
		p + Vector3(-half.x, 0, -half.y), p + Vector3(half.x, 0, -half.y),
		p + Vector3(half.x, 0, half.y), p + Vector3(-half.x, 0, half.y),
	])


static func _triangle(surface: SurfaceTool, a: Vector3, b: Vector3, c: Vector3) -> void:
	surface.set_normal((c - a).cross(b - a).normalized())
	surface.add_vertex(a)
	surface.add_vertex(b)
	surface.add_vertex(c)


func _round(base: Vector3, low: float, high: float, bottom: float, top: float, material: int) -> void:
	var cylinder := CylinderMesh.new()
	cylinder.radial_segments = 16 if _quality > 0 else 10
	cylinder.rings = 0
	cylinder.height = high - low
	cylinder.top_radius = top
	cylinder.bottom_radius = bottom
	_mesh(cylinder, material, base + Vector3.UP * ((low + high) * 0.5))


func _mesh(mesh: Mesh, material: int, p: Vector3) -> void:
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	instance.material_override = _materials[material]
	instance.position = p
	if _quality <= 0:
		instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_yard.add_child(instance)


func _label(caption: String, p: Vector3, size: float) -> void:
	var label := Label3D.new()
	label.font = FONT
	label.text = caption
	label.font_size = 55
	label.pixel_size = size
	label.modulate = Color("#ddd4bf")
	label.outline_size = 0
	_yard.add_child(label)
	label.position = p


func _beam(material: int, a: Vector3, b: Vector3, width: float, depth := -1.0) -> void:
	var direction := (b - a).normalized()
	var hint := Vector3.UP if absf(direction.y) < 0.96 else Vector3.FORWARD
	var side := direction.cross(hint).normalized()
	var normal := side.cross(direction)
	var size := Vector3(width, a.distance_to(b), width if depth < 0.0 else depth)
	_box(material, (a + b) * 0.5, size, Basis(side, direction, normal))


func _box(material: int, p: Vector3, size: Vector3, basis := Basis.IDENTITY) -> void:
	var scaled := Basis(basis.x * size.x, basis.y * size.y, basis.z * size.z)
	_boxes[material].append(Transform3D(scaled, p))


func _flush() -> void:
	var unit := BoxMesh.new()
	for material in _boxes.size():
		var transforms := _boxes[material]
		if transforms.is_empty():
			continue
		var batch := MultiMesh.new()
		batch.transform_format = MultiMesh.TRANSFORM_3D
		batch.mesh = unit
		batch.instance_count = transforms.size()
		for i in transforms.size():
			batch.set_instance_transform(i, transforms[i])
		var instance := MultiMeshInstance3D.new()
		instance.multimesh = batch
		instance.material_override = _materials[material]
		if _quality <= 0 or material == LAMP:
			instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_yard.add_child(instance)
