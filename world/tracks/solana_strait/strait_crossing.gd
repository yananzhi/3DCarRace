extends RefCounted

const MeshKit := preload("res://world/tracks/solana_strait/strait_mesh.gd")
const Layout := preload("res://world/tracks/solana_strait/strait_layout.gd")
const CORAL := Color("#c54f33")
const SUNWARD := Color("#f58b58")
const IVORY := Color("#e6dfc9")
const STEEL := Color("#457481")
const TEAL := Color("#176567")
const DARK := Color("#283f48")
const PIER := Color("#b3b9ae")
const WARM := Color("#ffedb3")
const TOWERS := [Vector2(316, 65), Vector2(550, 80), Vector2(784, 71)]
const CABLE_OFFSET := Layout.LANE_OFFSET + 11.1
const SECTION := [
	Vector2(-8.92, -0.55), Vector2(-8.92, 3.50), Vector2(-8.38, 5.22), Vector2(-7.02, 6.75),
	Vector2(-4.90, 7.85), Vector2(-2.30, 8.32), Vector2(2.30, 8.32), Vector2(4.90, 7.85),
	Vector2(7.02, 6.75), Vector2(8.38, 5.22), Vector2(8.92, 3.50), Vector2(8.92, -0.55),
]

var _geometry: MeshKit
var portals: Vector2
var outbound: Vector2
var inbound: Vector2
var edge: float


func build(kit: MeshKit, tunnel: Vector2, outward: Vector2, homeward: Vector2) -> void:
	_geometry = kit
	portals = tunnel
	outbound = outward
	inbound = homeward
	edge = _geometry.track.half_width_at(0) + _geometry.track.shoulder_width_at(0)
	var hangers := ShaderMaterial.new()
	hangers.shader = preload("res://world/tracks/solana_strait/strait_hangers.gdshader")
	_geometry.materials["hangers"] = hangers
	_road()
	_tunnel()
	_bridge_deck()
	var spans := [Vector2(Layout.WEST_ANCHOR, 2.2)]
	for tower: Vector2 in TOWERS:
		spans.append(tower)
		_tower(tower.x, tower.y)
	spans.append(Vector2(Layout.EAST_ANCHOR, 2.2))
	for i in spans.size() - 1:
		_suspension_span(spans[i], spans[i + 1], i == 0, i == spans.size() - 2)
	for anchor: Vector2 in [spans.front(), spans.back()]:
		for side: float in [-1, 1]:
			_anchor(anchor.x, side, 1 if anchor == spans.front() else -1)
	_start_line()


func _road() -> void:
	var count := ceili(_geometry.track.length / 3.8)
	for i in count:
		var a := _geometry.track.length * i / count
		var b := _geometry.track.length * (i + 1) / count
		var start_edge := _geometry.track.half_width_at(a) + _geometry.track.shoulder_width_at(a)
		var end_edge := _geometry.track.half_width_at(b) + _geometry.track.shoulder_width_at(b)
		_geometry.quad("road", _geometry.point(a, -start_edge), _geometry.point(a, start_edge),
			_geometry.point(b, end_edge), _geometry.point(b, -end_edge), Color.WHITE, Vector3.UP, Vector2(-1, a), Vector2(1, b))
	for interval: Vector2 in [Vector2(0, portals.x), Vector2(portals.y, outbound.x), outbound,
			Vector2(outbound.y, inbound.x), inbound, Vector2(inbound.y, _geometry.track.length)]:
		var segments := ceili((interval.y - interval.x) / 5.6)
		var on_bridge := interval == outbound or interval == inbound
		for i in segments:
			var a := lerpf(interval.x, interval.y, float(i) / segments)
			var b := lerpf(interval.x, interval.y, float(i + 1) / segments)
			for side: float in [-1, 1]:
				if on_bridge and side < 0:
					continue
				var x := side * (_geometry.track.half_width_at(a) + _geometry.track.shoulder_width_at(a) + 0.15)
				var next_x := side * (_geometry.track.half_width_at(b) + _geometry.track.shoulder_width_at(b) + 0.15)
				var right := _geometry.frame(a).x
				_geometry.beam(_geometry.point(a, x, 0.16), _geometry.point(b, next_x, 0.16), 0.34, 0.38, PIER, right)
				_geometry.beam(_geometry.point(a, x, 0.31), _geometry.point(a, x, 1.04), 0.13, 0.17, STEEL, right)
				_geometry.beam(_geometry.point(a, x, 0.98), _geometry.point(b, next_x, 0.98), 0.14, 0.13, IVORY, right)
				if on_bridge:
					_geometry.beam(_geometry.point(a, x, 0.63), _geometry.point(b, next_x, 0.63), 0.09, 0.09, STEEL, right)
				if i % 3 == 0:
					_geometry.box(_geometry.point(a, x - side * 0.09, 0.76), Vector3(0.04, 0.115, 0.23), WARM, _geometry.frame(a), "lamp")


func _tunnel() -> void:
	var count := ceili((portals.y - portals.x) / 4.0)
	for i in count:
		var a := lerpf(portals.x, portals.y, float(i) / count)
		var b := lerpf(portals.x, portals.y, float(i + 1) / count)
		for j in SECTION.size() - 1:
			var left: Vector2 = SECTION[j]
			var right: Vector2 = SECTION[j + 1]
			var inward := _geometry.frame(a).x * -(left.x + right.x) + Vector3.UP * (4.0 - left.y - right.y)
			_geometry.quad("lining", _geometry.point(a, left.x, left.y), _geometry.point(a, right.x, right.y),
				_geometry.point(b, right.x, right.y), _geometry.point(b, left.x, left.y), Color.WHITE, inward,
				Vector2(float(j) / (SECTION.size() - 1), a), Vector2(float(j + 1) / (SECTION.size() - 1), b))
		# The exterior roof receives direct sun and also casts on cars inside the tube.
		_geometry.quad("stone", _geometry.point(a, -8.95, 8.55), _geometry.point(a, 8.95, 8.55),
			_geometry.point(b, 8.95, 8.55), _geometry.point(b, -8.95, 8.55), PIER)
		for side: float in [-1, 1]:
			var x := side * (edge + 0.2)
			_geometry.beam(_geometry.point(a, x, 0.20), _geometry.point(b, x, 0.20), 0.42, 0.40, Color("#52626b"), _geometry.frame(a).x)
		# Seal both kerb-to-wall seams and the underside of the dry bore.
		_geometry.quad("stone", _geometry.point(a, -9.08, -0.24), _geometry.point(a, 9.08, -0.24),
			_geometry.point(b, 9.08, -0.24), _geometry.point(b, -9.08, -0.24), DARK)
		for side: float in [-1, 1]:
			_geometry.quad("stone", _geometry.point(a, side * (edge - 0.03), 0.18), _geometry.point(a, side * 9.04, 0.18),
				_geometry.point(b, side * 9.04, 0.18), _geometry.point(b, side * (edge - 0.03), 0.18), STEEL)
	for s in range(int(portals.x) + 6, int(portals.y) - 1, 14):
		var frame := _geometry.frame(s)
		for side: float in [-1, 1]:
			var x := side * 5.28
			_geometry.box(_geometry.point(s, x, 7.46), Vector3(0.48, 0.17, 4.2), DARK, frame)
			_geometry.box(_geometry.point(s, x, 7.35), Vector3(0.32, 0.07, 4.0), WARM, frame, "lamp")
			_geometry.box(_geometry.point(s, side * 8.75, 0.79), Vector3(0.09, 0.13, 0.50), Color("#8ddad2"), frame, "lamp")
		if (s - int(portals.x) - 6) % 84 == 28:
			_geometry.box(_geometry.point(s, -8.70, 1.46), Vector3(0.19, 2.76, 1.7), DARK, frame)
			_geometry.box(_geometry.point(s, -8.53, 2.84), Vector3(0.14, 0.28, 1.58), Color("#7cf1be"), frame, "lamp")
	for s: float in [portals.x, portals.y]:
		var frame := _geometry.frame(s)
		for j in SECTION.size() - 1:
			var a: Vector2 = SECTION[j]
			var b: Vector2 = SECTION[j + 1]
			_geometry.beam(_geometry.point(s, a.x, a.y), _geometry.point(s, b.x, b.y), 0.75, 1.8, IVORY, frame.z)
			if j > 0 and j < SECTION.size() - 2:
				var outward := frame.z if s == portals.x else -frame.z
				_geometry.quad("stone", _geometry.point(s, a.x, a.y), _geometry.point(s, b.x, b.y),
					_geometry.point(s, b.x, 9.6), _geometry.point(s, a.x, 9.6), PIER, outward)
		_geometry.box(_geometry.point(s, 0, 9.02), Vector3(25.8, 1.62, 2.8), IVORY, frame)
		_geometry.box(_geometry.point(s, 0, 9.12), Vector3(17.4, 1.20, 3.0), TEAL, frame)
		for side: float in [-1, 1]:
			_geometry.box(_geometry.point(s, side * 10.65, 4.48), Vector3(3.22, 9.2, 3.2), IVORY, frame)
			_geometry.box(_geometry.point(s, side * 10.65, 2.15), Vector3(3.30, 0.58, 3.3), CORAL, frame)
		var outside := -1.0 if s == portals.x else 1.0
		var facing := frame if outside < 0 else frame.rotated(Vector3.UP, PI)
		_label("REEF PASSAGE     /     %d m" % roundi(portals.y - portals.x), _geometry.point(s + outside * 1.54, 0, 9.12), facing, 0.015)
		for side: float in [-1, 1]:
			for fin in 6:
				var across := side * (12.55 + fin * 1.52)
				var height := 7.7 - fin * 0.62
				_geometry.box(_geometry.point(s + outside * 0.43, across, height * 0.5), Vector3(0.34, height, 0.88), PIER, frame)
			# Raised plant rooms mark the artificial island from the other side of the bay.
			var plant := _geometry.point(s - outside * 13.0, side * 14.3, 10.25)
			_geometry.box(plant, Vector3(4.4, 3.2, 7.6), IVORY, frame)
			_geometry.box(plant + Vector3.UP * 1.68, Vector3(4.74, 0.22, 7.94), TEAL, frame)
			for vent in 5:
				_geometry.box(plant + frame.x * side * 2.23 + Vector3.UP * (0.80 - 0.31 * vent),
					Vector3(0.10, 0.12, 5.8), DARK, frame)


func _bridge_deck() -> void:
	var count := ceili(Layout.SPAN / 7.0)
	for i in count:
		var a := lerpf(0, Layout.SPAN, float(i) / count)
		var b := lerpf(0, Layout.SPAN, float(i + 1) / count)
		var width := Layout.LANE_OFFSET + edge + 0.65
		var right := Layout.bridge_frame(a).x
		_geometry.quad("stone", Layout.on_bridge(a, -1.15, -0.09), Layout.on_bridge(a, 1.15, -0.09),
			Layout.on_bridge(b, 1.15, -0.09), Layout.on_bridge(b, -1.15, -0.09), PIER)
		_geometry.beam(Layout.on_bridge(a, 0, 0.46), Layout.on_bridge(b, 0, 0.46), 0.92, 0.98, PIER, right)
		if i % 3 == 0:
			_geometry.box(Layout.on_bridge(a, 0, 0.96), Vector3(0.80, 0.11, 0.30), WARM, Layout.bridge_frame(a), "lamp")
		for side: float in [-1, 1]:
			var x := side * width
			_geometry.quad("metal", Layout.on_bridge(a, x, -0.05), Layout.on_bridge(b, x, -0.05), Layout.on_bridge(b, x, -1.04),
				Layout.on_bridge(a, x, -1.04), IVORY, right * side)
			_geometry.quad("metal", Layout.on_bridge(a, x, -1.04), Layout.on_bridge(b, x, -1.04), Layout.on_bridge(b, x * 0.75, -2.42),
				Layout.on_bridge(a, x * 0.75, -2.42), STEEL, right * side)
			_geometry.beam(Layout.on_bridge(a, x, -0.15), Layout.on_bridge(b, x, -0.15), 0.32, 0.34, IVORY, right)
			_geometry.beam(Layout.on_bridge(a, x, -0.82), Layout.on_bridge(b, x * 0.80, -2.20), 0.28, 0.24, STEEL, right)
		_geometry.quad("metal", Layout.on_bridge(a, -width * 0.75, -2.42), Layout.on_bridge(a, width * 0.75, -2.42),
			Layout.on_bridge(b, width * 0.75, -2.42), Layout.on_bridge(b, -width * 0.75, -2.42), DARK, Vector3.DOWN)
		if i % 4 == 0:
			_geometry.box(Layout.on_bridge(a, 0, -1.28), Vector3(width * 2.0 + 0.5, 0.48, 0.64), STEEL, Layout.bridge_frame(a))
	for s: float in [14, 58, 103, 148, 190, Layout.WEST_ANCHOR, Layout.EAST_ANCHOR, 910, 952, 997, 1042, 1086]:
		var top := Layout.on_bridge(s, 0, -2.0)
		var base := Vector3(top.x, -1, top.z)
		_geometry.beam(base, top, 3.5, 5.1, PIER, Layout.bridge_frame(s).x, "stone")
		_geometry.box(base + Vector3.UP * 1.3, Vector3(7.6, 2.7, 8.4), STEEL, Layout.bridge_frame(s))
		for side: float in [-1, 1]:
			_geometry.beam(top - Vector3.UP * 7.4, Layout.on_bridge(s, side * 13.4, -1.65), 2.2, 3.6, PIER, Layout.bridge_frame(s).x)
	for i in 15:
		var s := 25.0 + 76.0 * i
		var side := -1.0 if i % 2 == 0 else 1.0
		var x := side * (Layout.LANE_OFFSET + edge + 0.44)
		var across := Layout.bridge_frame(s).x
		_geometry.beam(Layout.on_bridge(s, x), Layout.on_bridge(s, x, 6.35), 0.16, 0.16, STEEL, across, "metal", true)
		_geometry.beam(Layout.on_bridge(s, x, 6.35), Layout.on_bridge(s, x - side * 1.25, 7.10), 0.13, 0.13, STEEL, across)
		_geometry.box(Layout.on_bridge(s, x - side * 1.48, 7.08), Vector3(0.84, 0.16, 0.40), IVORY, Layout.bridge_frame(s))


func _anchor(s: float, side: float, towards_span: int) -> void:
	var frame := Layout.bridge_frame(s)
	var x := side * CABLE_OFFSET
	var seat := Layout.on_bridge(s, x, -0.3)
	var base := Vector3(seat.x, -2.4, seat.z)
	_geometry.beam(base, seat, 6.4, 11.0, PIER, frame.x, "stone")
	_geometry.box(base + Vector3.UP * 2.9, Vector3(8.6, 4.6, 13.6), STEEL, frame)
	_geometry.box(Layout.on_bridge(s, x, 0.05), Vector3(4.5, 1.18, 12.0), PIER, frame)
	var rear := Layout.on_bridge(s - 4 * towards_span, x, 0.65)
	var nose := Layout.on_bridge(s + 4 * towards_span, x, 2.68)
	_geometry.beam(rear, nose, 3.50, 2.24, IVORY, frame.x)
	_geometry.box(nose, Vector3(3.61, 0.75, 1.10), TEAL, frame)


func _tower(s: float, height: float) -> void:
	var frame := Layout.bridge_frame(s)
	var deck_y := Layout.on_bridge(s).y
	for side: float in [-1, 1]:
		var heel := Layout.on_bridge(s, side * (Layout.LANE_OFFSET + 15.4), -deck_y + 2.0)
		_geometry.box(heel, Vector3(11.2, 5.3, 14.6), STEEL, frame)
		_geometry.box(heel + Vector3.UP * 2.8, Vector3(9.6, 2.45, 13.0), IVORY, frame)
		var knee := Layout.on_bridge(s, side * (Layout.LANE_OFFSET + 14.0), -3.4)
		_geometry.beam(heel + Vector3.UP * 3, knee, 5.1, 7.2, PIER, frame.x)
		_geometry.box(knee, Vector3(6.3, 3.2, 8.0), IVORY, frame)
		_geometry.beam(heel + Vector3.UP * 5.6, heel + Vector3.UP * 6.0, 8.7, 11.4, STEEL, frame.x, "metal", true)
		var saddle := Layout.on_bridge(s, side * CABLE_OFFSET, height)
		_geometry.beam(knee, saddle, 3.18, 5.4, CORAL, frame.x)
		for face: float in [-1, 1]:
			_geometry.beam(knee + frame.z * 2.75 * face, saddle + frame.z * 2.75 * face,
				1.12, 0.22, SUNWARD, frame.x)
		for h: float in [2.1, 13.8, height * 0.50]:
			var x := side * (Layout.LANE_OFFSET + lerpf(14.0, 11.1, (h + 3.4) / (height + 3.4)))
			_geometry.box(Layout.on_bridge(s, x, h), Vector3(3.55, 0.51, 5.80), CORAL.darkened(0.23), frame)
		_geometry.box(saddle, Vector3(4.35, 3.3, 6.8), IVORY, frame)
		_geometry.box(saddle + Vector3.UP * 2.15, Vector3(2.95, 2.2, 4.4), CORAL, frame)
		_geometry.box(saddle + Vector3.UP * 3.44, Vector3(0.7, 0.5, 1.0), WARM, frame, "lamp")
		_geometry.beam(Layout.on_bridge(s, side * (Layout.LANE_OFFSET + 12.4), height * 0.57), Layout.on_bridge(s, side * (Layout.LANE_OFFSET + 7.4), height * 0.68),
			1.38, 3.45, CORAL, frame.x)
		_geometry.beam(Layout.on_bridge(s, side * (Layout.LANE_OFFSET + 10.9), height * 0.89), Layout.on_bridge(s, 0, height * 0.75),
			1.18, 2.90, SUNWARD, frame.x)
	for ratio: float in [0.68, 0.92]:
		_geometry.box(Layout.on_bridge(s, 0, height * ratio), Vector3(24.6 + 2 * Layout.LANE_OFFSET, 2.3, 4.9), CORAL, frame)
		_geometry.box(Layout.on_bridge(s, 0, height * ratio + 0.92), Vector3(25.1 + 2 * Layout.LANE_OFFSET, 0.48, 5.25), IVORY, frame)
	_geometry.box(Layout.on_bridge(s, 0, -3.1), Vector3(31.2 + 2 * Layout.LANE_OFFSET, 3.5, 6.9), PIER, frame)


func _suspension_span(a: Vector2, b: Vector2, approach: bool, departure: bool) -> void:
	var count := ceili((b.x - a.x) / 8.6)
	for side: float in [-1, 1]:
		var start := Layout.on_bridge(a.x, side * CABLE_OFFSET, a.y)
		var finish := Layout.on_bridge(b.x, side * CABLE_OFFSET, b.y)
		var sag := (start.y + finish.y) * 0.5 - (Layout.on_bridge((a.x + b.x) * 0.5).y + 11.0)
		if approach or departure:
			sag = absf(finish.y - start.y) * 0.18
		var previous := start
		for i in range(count + 1):
			var t := float(i) / count
			var s := lerpf(a.x, b.x, t)
			var cable := start.lerp(finish, t)
			cable.y -= 4.0 * sag * t * (1.0 - t)
			var right := Layout.bridge_frame(s).x
			if i > 0:
				_geometry.beam(previous, cable, 0.80, 0.80, CORAL, right, "metal", true)
			if i > 0 and i < count:
				var foot := Vector3(cable.x, Layout.on_bridge(s).y - 0.37, cable.z)
				var girder := Layout.on_bridge(s, side * (Layout.LANE_OFFSET + edge), -0.37)
				_geometry.beam(girder, foot, 0.48, 0.65, STEEL, Layout.bridge_frame(s).z)
				_geometry.beam(foot, cable, 0.19, 0.19, STEEL, right, "hangers", true)
				_geometry.box(cable, Vector3(0.94, 0.94, 0.42), IVORY, Layout.bridge_frame(s))
				_geometry.box(foot, Vector3(1.8, 0.55, 0.78), CORAL, Layout.bridge_frame(s))
			previous = cable


func _start_line() -> void:
	var frame := _geometry.frame(0)
	for side: float in [-1, 1]:
		_geometry.box(_geometry.point(0, side * 10.25, 3.3), Vector3(0.55, 6.6, 0.74), IVORY, frame)
	_geometry.box(_geometry.point(0, 0, 6.72), Vector3(21.7, 1.70, 0.68), TEAL, frame)
	_geometry.box(_geometry.point(0, 0, 7.65), Vector3(22.2, 0.16, 0.90), WARM, frame)
	_label("SOLANA   STRAIT", _geometry.point(-0.39, 0, 6.77), frame, 0.031)


func _label(caption: String, at: Vector3, basis: Basis, scale_px: float) -> void:
	var label := Label3D.new()
	label.text = caption
	label.font = preload("res://art/fonts/BarlowCondensed-BoldItalic.ttf")
	label.font_size = 48
	label.pixel_size = scale_px
	label.outline_size = 0
	label.modulate = IVORY
	label.transform = Transform3D(basis, at)
	_geometry.track.add_child(label)
