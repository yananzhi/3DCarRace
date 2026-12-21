extends RefCounted

const Kit := preload("res://world/tracks/solana_strait/strait_mesh.gd")
const IVORY := Color("#e8dec8")
const GRAPHITE := Color("#2a3c4c")
const GLASS := Color("#405d75")
const STEEL := Color("#81929b")
const SAFETY := Color("#e85a33")
const LIGHT := Color("#ffd194")
var _kit: Kit

func build(kit: Kit) -> void:
	_kit = kit
	# From the grid, +X is the runway heading and the terminal is on the left.
	var apron := Vector3(-902, 11.87, 1100)
	_kit.box(apron - Vector3.UP * 6.5, Vector3(610, 13, 193), Color("#797c82"))
	for side: float in [-1, 1]:
		for i in 4:
			var base := apron + Vector3((i - 1.5) * 152.5, -7, side * 96.8)
			_kit.box(base, Vector3(152.5, 13.5, 1.0), Color("#656472"))
			_kit.box(base + Vector3.UP * 6.8, Vector3(152.5, 0.62, 1.12), IVORY)
		for i in 72:
			var ground := apron + Vector3(-295 + i * 8, 0.02, 13.5 * side)
			_kit.box(ground, Vector3(6.8, 0.025, 0.36), LIGHT if i % 5 == 0 else IVORY)
			_kit.box(ground + Vector3(0, 0.18, side * 2.4), Vector3(0.34, 0.32, 0.34), LIGHT, Basis.IDENTITY, "lamp")
		for i in 18:
			var pole := apron + Vector3(-286 + i * 32, 0.0, side * 18.8)
			_kit.beam(pole, pole + Vector3.UP * 5.1, 0.107, 0.107, STEEL)
			_kit.box(pole + Vector3(0, 3.52, 0.58 * side), Vector3(0.046, 3.1, 1.05), SAFETY if i % 2 == 0 else GRAPHITE)
			_kit.box(pole + Vector3(0, 4.66, 0.58 * side), Vector3(0.055, 0.24, 1.05), IVORY)
		for i in 14:
			_kit.box(apron + Vector3(-290 + i * 45, 0.01, side * 53), Vector3(0.093, 0.015, 83), GRAPHITE)
		_kit.box(apron + Vector3(0, 0.02, side * 24), Vector3(602, 0.026, 0.18), LIGHT)
	_tower(Vector3(-1019, 11.88, 1064))
	for i in 4:
		_hangar(Vector3(-1149 + i * 108, 11.88, 1033), i)
	for i in 3:
		_jet(Vector3(-1080 + i * 109, 11.88, 1150), 0.12 + 0.22 * i)
	_gate()

func _gate() -> void:
	var origin := _kit.point(0)
	for side: float in [-1, 1]:
		var post := origin + Vector3(0, 0, 10.75 * side)
		_kit.box(post + Vector3.UP * 4.5, Vector3(1.4, 9.35, 1.6), GRAPHITE)
		_kit.box(post + Vector3(-0.72, 4.25, side * 0.54), Vector3(0.14, 8.9, 0.32), SAFETY)
		_kit.box(post + Vector3(-0.73, 4.25, -side * 0.71), Vector3(0.12, 8.8, 0.10), LIGHT, Basis.IDENTITY, "lamp")
		_kit.beam(post + Vector3(0, 0, 3.4 * side), post + Vector3.UP * 8.8, 0.85, 0.58, IVORY)
		for i in 13:
			for j in 2:
				_kit.box(post + Vector3(-0.74, 1.16 + i * 0.42, (j * 0.42 - 0.27) * side),
					Vector3(0.05, 0.42, 0.42), IVORY if (j+i)%2 == 0 else GRAPHITE)
	_kit.box(origin + Vector3.UP * 8.72, Vector3(1.51, 1.94, 23.1), GRAPHITE)
	_kit.box(origin + Vector3.UP * 9.73, Vector3(1.59, 0.23, 23.3), SAFETY)
	_kit.box(origin + Vector3.UP * 7.73, Vector3(1.52, 0.068, 23.1), LIGHT, Basis.IDENTITY, "lamp")
	_title("C L O U D     I S L E S", origin + Vector3(-0.79, 8.69, 0), 0.0156, -PI * 0.5)
	for i in 6:
		var slot := _kit.track.grid_position(i)
		for side: float in [-1,1]:
			_kit.box(_kit.point(slot.x - 0.53, slot.y + side * 1.35, 0.018), Vector3(5.58, 0.013, 0.09), IVORY)
		_kit.box(_kit.point(slot.x + 2.25, slot.y, 0.018), Vector3(0.14, 0.013, 2.8), IVORY)

func _tower(base: Vector3) -> void:
	_kit.box(base + Vector3.UP * 13, Vector3(6.0, 26.0, 6.0), IVORY)
	for x: float in [-1,1]:
		_kit.box(base + Vector3(x * 3, 13, 0), Vector3(0.3, 26, 2), GRAPHITE)
	for level in [5, 10, 15, 20, 24]:
		_kit.box(base + Vector3.UP * level, Vector3(6.18, 0.45, 6.18), SAFETY)
	for segment in 12:
		var angle := segment * TAU / 12
		var axis := Vector3(sin(angle), 0, cos(angle))
		var frame := Basis(Vector3.UP, angle)
		_kit.box(base + axis * 5.45 + Vector3.UP * 29, Vector3(3.08, 5.45, 0.26), GLASS, frame)
		_kit.box(base + axis * 5.62 + Vector3.UP * 30.7, Vector3(2.7, 0.24, 0.14), LIGHT, frame, "lamp")
		_kit.box(base + axis * 5.73 + Vector3.UP * 29, Vector3(0.18, 5.45, 0.22), IVORY, frame)
	for h: float in [26.3, 31.5]:
		_kit.beam(base + Vector3.UP * h, base + Vector3.UP * (h + 0.8), 14.4, 14.4, IVORY, Vector3.RIGHT, "metal", true)
	_kit.beam(base + Vector3.UP * 32, base + Vector3.UP * 44, 0.28, 0.28, GRAPHITE)
	_kit.box(base + Vector3.UP * 38, Vector3(8.5, 1.75, 0.32), SAFETY)
	_kit.box(base + Vector3.UP * 44, Vector3.ONE * 0.52, Color("#ff6c3a"), Basis.IDENTITY, "lamp")

func _hangar(base: Vector3, number: int) -> void:
	_kit.box(base + Vector3.UP * 6.6, Vector3(82,13.2,47), STEEL)
	_kit.box(base + Vector3(0,6,24), Vector3(74,12,1.4), GRAPHITE)
	for i in 16:
		var x := (i - 7.5) * 4.5
		_kit.box(base + Vector3(x,5.8,24.8), Vector3(4.33, 11.6, 0.21), GLASS)
		_kit.box(base + Vector3(x,10.2,24.94), Vector3(4.15, 1.25, 0.07), LIGHT, Basis.IDENTITY, "lamp")
	_kit.box(base + Vector3.UP * 13.2, Vector3(86,0.85,52), IVORY)
	_kit.box(base + Vector3(0,13.45,25.5), Vector3(86,0.77,1.45), SAFETY)
	_kit.box(base + Vector3(0,13.6,26.3), Vector3(24,3.98,0.44), GRAPHITE)
	_title("AERO    /    0%d" % (number+1), base + Vector3(0,13.58,26.57), 0.032, 0.0)

func _title(text: String, point: Vector3, scale_px: float, yaw: float) -> void:
	var label := Label3D.new()
	label.text = text
	label.font = preload("res://art/fonts/BarlowCondensed-BoldItalic.ttf")
	label.font_size = 96
	label.pixel_size = scale_px
	label.outline_size = 0
	label.modulate = IVORY
	label.position = point
	label.rotation.y = yaw
	label.visibility_range_end = 450
	_kit.track.add_child(label)

# Parked twin-engine island shuttles, for scale on approach.
func _jet(base: Vector3, yaw: float) -> void:
	var frame := Basis(Vector3.UP, yaw)
	var p := base + Vector3.UP * 2.4
	var tail := frame.z
	_kit.beam(p - tail * 8, p + tail * 9, 2.44, 2.65, IVORY, frame.x, "metal", true)
	_kit.beam(p - tail * 10, p - tail * 7.98, 2, 1.67, IVORY, frame.x, "metal", true)
	_kit.box(p - tail * 8.1 + Vector3.UP * 0.52, Vector3(2.12,0.59,2.5), GLASS, frame)
	for side: float in [-1,1]:
		var wing := frame.x * side
		var tip := p + wing * 11.6 + tail * 3 + Vector3.UP * 0.37
		_kit.quad("metal", p - tail * 2.0, tip - tail * 0.52, tip + tail * 0.81, p + tail * 2.8, IVORY)
		_kit.beam(tip, tip + Vector3.UP * 1.11 + tail * 0.3, 0.13, 0.68, SAFETY)
		_kit.beam(p + wing * 1.7 + tail * 4, p + wing * 1.7 + tail * 7, 1.1, 1.1, STEEL, frame.x, "metal", true)
		_kit.beam(p + tail * 7, p + tail * 8 + wing * 4, 2, 0.21, IVORY, tail)
		_kit.box(base + wing * 2.12 + tail, Vector3(0.4,2.3,0.55), GRAPHITE, frame)
		for j in 8:
			_kit.box(p + wing * 1.21 + tail * (j * 1.12 - 5) + Vector3.UP * 0.29,
				Vector3(0.16,0.42,0.58), GLASS, frame)
	_kit.beam(p + tail * 6, p + tail * 8.2 + Vector3.UP * 4.5, 0.34, 2.6, SAFETY, frame.x)
	_kit.box(base - tail * 7, Vector3(0.3,2.3,0.55), GRAPHITE, frame)
