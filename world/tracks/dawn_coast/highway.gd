extends RefCounted

const MeshKit := preload("res://world/tracks/solana_strait/strait_mesh.gd")
const DISPLAY := preload("res://art/fonts/BarlowCondensed-BoldItalic.ttf")


func build(kit: MeshKit, ground: Callable, material: Material) -> void:
	var track := kit.track
	var total := ceili(track.length / 3.5)
	for first in range(0, total, 64):
		var vertices := PackedVector3Array()
		var normals := PackedVector3Array()
		var uv := PackedVector2Array()
		var uv2 := PackedVector2Array()
		var triangles := PackedInt32Array()
		for i in range(first, mini(first + 64, total) + 1):
			var s := track.length * i / total
			var half := track.half_width_at(s)
			var paved := half + track.shoulder_width_at(s)
			var outside := paved + 1.85
			var right := track.forward_at(s).cross(Vector3.UP)
			var up := right.cross(track.surface_forward_at(s)).normalized()
			for x: float in [-outside, -paved, paved, outside]:
				var p := track.position_at(s) + right * x
				if absf(x) > paved + 0.1:
					p.y = ground.call(p.x, p.z) - 0.09
				vertices.append(p)
				normals.append(up)
				uv.append(Vector2(x, s))
				uv2.append(Vector2(half, 0))
			if i > first:
				var row := (i - first - 1) * 4
				for j in 3:
					var a := row + j
					triangles.append_array(PackedInt32Array([a, a + 4, a + 5, a, a + 5, a + 1]))
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = vertices
		arrays[Mesh.ARRAY_NORMAL] = normals
		arrays[Mesh.ARRAY_TEX_UV] = uv
		arrays[Mesh.ARRAY_TEX_UV2] = uv2
		arrays[Mesh.ARRAY_INDEX] = triangles
		var ribbon := ArrayMesh.new()
		ribbon.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		var pavement := MeshInstance3D.new()
		pavement.name = "Highway_%d" % first
		pavement.mesh = ribbon
		pavement.material_override = material
		track.add_child(pavement)

	# Open lengths of verge along the beach alternate with protected cuttings
	# and the exposed side of the mountain traverse.
	for reach: Vector3 in [Vector3(570, 738, -1), Vector3(1025, 1282, -1),
			Vector3(1880, 2060, -1), Vector3(2515, 2724, -1), Vector3(2940, 3195, -1),
			Vector3(3340, 3610, 1), Vector3(3760, 4155, -1), Vector3(4360, 4735, 1),
			Vector3(4860, 5120, -1), Vector3(5210, 5545, 1), Vector3(5810, 6090, -1),
			Vector3(6230, 6650, 1), Vector3(6920, 7270, -1), Vector3(7470, 7750, -1),
			Vector3(7930, 8260, 1), Vector3(8358, 8468, -1)]:
		_guardrail(kit, reach.x, reach.y, reach.z)
	var station := 18.0
	while station < track.length:
		for side: float in [-1.0, 1.0]:
			var s := station + (10.0 if side > 0 else 0.0)
			var offset := side * (track.half_width_at(s) + track.shoulder_width_at(s) + 2.15)
			var at := kit.point(s, offset)
			at.y = ground.call(at.x, at.z)
			var frame := kit.frame(s)
			kit.box(at + Vector3.UP * 0.50, Vector3(0.14, 1.0, 0.17), Color("#e4dfcb"), frame)
			kit.box(at + Vector3.UP * 0.78, Vector3(0.15, 0.21, 0.18), Color("#394347"), frame)
			kit.box(at + Vector3.UP * 0.79 + frame.z * 0.092, Vector3(0.086, 0.11, 0.012),
				Color("#ebad46") if side > 0 else Color("#fff2c6"), frame, "lamp")
		station += 52.0
	_chevrons(kit)
	_waymark(kit, ground, 110.0, "C 17", "NORTH BEACH")
	_waymark(kit, ground, 1790.0, "C 17", "WIND FARM")
	_waymark(kit, ground, 2940.0, "C 17", "RIDGE PASS")
	_waymark(kit, ground, 5155.0, "134 m", "SUMMIT")
	_waymark(kit, ground, 8170.0, "C 17", "BEACH ROAD")


func _guardrail(kit: MeshKit, start: float, end: float, side: float) -> void:
	# Folded galvanized W-beam; recesses catch a different band of morning light.
	var steps := ceili((end - start) / 4.8)
	var previous := PackedVector3Array()
	for i in range(steps + 1):
		var s := lerpf(start, end, float(i) / steps)
		var edge := kit.track.half_width_at(s) + kit.track.shoulder_width_at(s)
		var terminal := 1.0 - smoothstep(0, 8, minf(s - start, end - s))
		var across := side * (edge + 0.82 + 0.35 * terminal)
		var h := 0.67 - terminal * 0.30
		var row := PackedVector3Array()
		for fold: Vector2 in [Vector2(0, -0.16), Vector2(-0.095, -0.085), Vector2(0.015, 0),
				Vector2(-0.095, 0.085), Vector2(0, 0.16)]:
			row.append(kit.point(s, across + side * fold.x, h + fold.y))
		var frame := kit.frame(s)
		if i > 0:
			for k in 4:
				kit.quad("metal", previous[k], row[k], row[k + 1], previous[k + 1],
					Color("#bac3bc") if k % 2 else Color("#929e9f"), -side * frame.x)
		previous = row
		kit.box(kit.point(s, across + 0.12 * side, -0.02), Vector3(0.16, 1.63, 0.17),
			Color("#899393"), frame, "metal")
		if i % 5 == 2:
			kit.box(kit.point(s, across - 0.04 * side, h + 0.19), Vector3(0.07, 0.10, 0.14),
				Color("#ffce78"), frame, "lamp")


func _chevrons(kit: MeshKit) -> void:
	var track := kit.track
	var since := -180.0
	for station in range(2960, ceili(track.length) - 110, 16):
		if station - since < 128:
			continue
		var before := track.forward_at(station - 37)
		var after := track.forward_at(station + 37)
		var bend := before.cross(Vector3.UP).dot(after)
		if absf(bend) < 0.69:
			continue
		since = station
		var turn := signf(bend)
		for s: float in [station - 11.0, station + 7.0, station + 25.0]:
			var at := kit.point(s, -turn * (track.half_width_at(s) + 3.1), 1.45)
			var face := Basis.looking_at(before, Vector3.UP)
			kit.box(at - Vector3.UP, Vector3(0.10, 2.8, 0.12), Color("#929c95"), face, "metal")
			kit.box(at, Vector3(1.32, 0.84, 0.07), Color("#ebca71"), face)
			for h in 2:
				var top := 0.38 if h == 0 else -0.38
				var a := at + face.z * 0.04
				kit.quad("stone", a + face.x * (-0.54 * turn) + face.y * top,
					a + face.x * (-0.01 * turn) + face.y * top, a + face.x * (0.52 * turn),
					a, Color("#202b2d"), face.z)


func _waymark(kit: MeshKit, ground: Callable, s: float, number: String, title: String) -> void:
	var frame := kit.frame(s)
	var at := kit.point(s, kit.track.half_width_at(s) + 4.1)
	at.y = ground.call(at.x, at.z)
	for dx: float in [-0.78, 0.78]:
		kit.box(at + frame.x * dx + Vector3.UP * 1.56, Vector3(0.105, 3.16, 0.10), Color("#9da89e"), frame, "metal")
	at.y += 2.72
	kit.box(at, Vector3(3.18, 1.21, 0.115), Color("#ebdfba"), frame, "metal")
	kit.box(at + frame.z * 0.062, Vector3(3.08, 1.10, 0.02), Color("#275d58"), frame)
	var sign := Label3D.new()
	sign.text = number + "\n" + title
	sign.font = DISPLAY
	sign.font_size = 70
	sign.pixel_size = 0.0050
	sign.line_spacing = -6
	sign.outline_size = 0
	sign.modulate = Color("#fff1c9")
	sign.double_sided = false
	sign.transform = Transform3D(frame, at + frame.z * 0.081)
	sign.visibility_range_end = 150.0
	kit.track.add_child(sign)
