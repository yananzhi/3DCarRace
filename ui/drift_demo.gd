class_name DriftDemo
extends Control

enum Lesson { START, SUSTAIN, END }
enum Pedal { NONE, BRAKE, BOOST }

const DURATIONS := [5.4, 5.0, 8.5]
const ENTRY_STEER := 1.3
const ENTRY_TAP := 2.55
const ENTRY_RELEASE := 2.95
const BOOST_CLIP := 4.25
const BOOST_TAP := 5.65
const BOARD := Vector2(1000.0, 286.0)
const PANEL := Color("#211c2a")
const EDGE := Color("#604657")

var lesson: int = Lesson.START
var seconds := 0.0
var overdrive := false
var _road := PackedVector2Array()
var _panel := RaceUI.flat(PANEL, EDGE, 14)
var _rail := RaceUI.flat(Color("#0e1019"), Color("#716578"), 7)
var _screen := RaceUI.flat(Color("#151420"), EDGE, 16)

func _ready() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	clip_contents = true
	resized.connect(queue_redraw)
	for i in range(51):
		_road.append(_position(i / 50.0))

func set_frame(clip: int, at: float) -> void:
	lesson = clip
	seconds = at
	queue_redraw()

func duration() -> float:
	return DURATIONS[lesson]

func instruction() -> String:
	match lesson:
		Lesson.START:
			if seconds < ENTRY_STEER:
				return "先加速到 55 km/h 以上。"
			if seconds < ENTRY_TAP - 0.40:
				return "入弯时先给方向。"
			if seconds < ENTRY_RELEASE + 0.48:
				return "保持方向，轻点脚刹。"
			return "松开脚刹，保持方向。"
		Lesson.SUSTAIN:
			return "漂移中每隔不到半秒轻拨一次方向，松手再拨。"
		_:
			if overdrive:
				if seconds < BOOST_CLIP:
					return "松开方向约半秒收漂。漂移或拾取 3 瓶，蓄满后自动超频。"
				return "超频后继续漂移，按普通氮气的 75% 蓄能。对准出弯方向，按超涡旋喷射。"
			if seconds < BOOST_CLIP:
				return "方法一　松开方向，保持回正约半秒，等车身摆正。"
			return "方法二　车头对准出弯方向，有氮气时按一下氮气。"

func _position(t: float) -> Vector2:
	return Vector2(94, 244).bezier_interpolate(Vector2(111, 106), Vector2(247, 81), Vector2(452, 81), t)

func _heading(t: float) -> float:
	return (_position(minf(1.0, t + 0.01)) - _position(maxf(0.0, t - 0.01))).angle()

func _progress(at: float) -> float:
	var from := 0.0
	var to: float = DURATIONS[lesson]
	if lesson == Lesson.END:
		from = BOOST_CLIP if seconds >= BOOST_CLIP else 0.0
		to = DURATIONS[lesson] if from > 0.0 else BOOST_CLIP
	return lerpf(0.05, 0.97, clampf((at - from) / (to - from), 0.0, 1.0))

func _steer() -> float:
	match lesson:
		Lesson.START:
			return 0.65 * smoothstep(ENTRY_STEER, ENTRY_TAP - 0.14, seconds)
		Lesson.SUSTAIN:
			var pulse := fposmod(seconds, 0.86)
			return 0.33 * smoothstep(0.0, 0.16, pulse) * (1.0 - smoothstep(0.26, 0.46, pulse))
		_:
			var release_at := BOOST_CLIP + 0.46 if seconds >= BOOST_CLIP else 0.85
			return 0.56 * (1.0 - smoothstep(release_at, release_at + 0.44, seconds))

func _slide(at: float) -> float:
	match lesson:
		Lesson.START:
			return smoothstep(ENTRY_TAP, ENTRY_TAP + 0.55, at)
		Lesson.SUSTAIN:
			return 0.92
		_:
			if at >= BOOST_CLIP:
				return 1.0 - smoothstep(BOOST_TAP, BOOST_TAP + 0.48, at)
			return 1.0 - smoothstep(2.28, 3.05, at)

func _pedal() -> int:
	if lesson == Lesson.START and seconds >= ENTRY_TAP and seconds < ENTRY_RELEASE:
		return Pedal.BRAKE
	if lesson == Lesson.END and seconds >= BOOST_TAP and seconds < BOOST_TAP + 0.62:
		return Pedal.BOOST
	return Pedal.NONE

func _draw() -> void:
	var scale_to_fit := minf(size.x / BOARD.x, size.y / BOARD.y)
	if scale_to_fit <= 0.0:
		return
	var offset := (size - BOARD * scale_to_fit) * 0.5
	var zoom := Vector2.ONE * scale_to_fit
	draw_set_transform(offset, 0.0, zoom)
	_draw_track()
	var point := _progress(seconds)
	var heading := _heading(point) + _slide(seconds) * 0.64
	draw_set_transform(offset + _position(point) * zoom, heading, zoom)
	_draw_car()
	draw_set_transform(offset, 0.0, zoom)
	_draw_controls()

func _draw_track() -> void:
	draw_style_box(_panel, Rect2(0, 0, 514, 286))
	for x in range(24, 513, 24):
		draw_line(Vector2(x, 14), Vector2(x, 270), Color("#2c2536"), 1.0)
	for y in range(24, 286, 24):
		draw_line(Vector2(14, y), Vector2(500, y), Color("#2c2536"), 1.0)
	draw_polyline(_road, Color("#5c4c60"), 63.0, true)
	draw_polyline(_road, Color("#292736"), 58.0, true)
	for i in range(1, 48, 4):
		draw_line(_road[i], _road[i + 2], Color("#998c9c"), 2.0, true)
	for i in range(10, 0, -1):
		var at := seconds - i * 0.065
		# Omit the previous pass when the second way to end a drift starts.
		if at < 0.0 or (seconds >= BOOST_CLIP and at < BOOST_CLIP and lesson == Lesson.END):
			continue
		var amount := _slide(at)
		if amount <= 0.06:
			continue
		var t0 := _progress(at)
		var t1 := _progress(at + 0.065)
		var normal := Vector2.from_angle(_heading(t0) + PI * 0.5) * 8.0
		var ink := Color(RaceUI.AMBER, amount * (1.0 - i * 0.078))
		for side: float in [-1.0, 1.0]:
			draw_line(_position(t0) + normal * side, _position(t1) + normal * side, ink, 3.0, true)

func _draw_car() -> void:
	var boosting := _pedal() == Pedal.BOOST
	if boosting:
		var flame := 27.0 + sin(seconds * 53.0) * 6.0
		draw_colored_polygon(PackedVector2Array([Vector2(-18, -7), Vector2(-flame - 17, 0),
			Vector2(-18, 7)]), RaceUI.ICE)
	for x: float in [-12.0, 11.0]:
		for y: float in [-11.0, 7.0]:
			draw_rect(Rect2(x - 5.0, y, 10, 4), Color("#0f1017"))
	draw_style_box(_panel, Rect2(-21, -10, 42, 20))
	var body := PackedVector2Array([Vector2(-21, -8), Vector2(-15, -11), Vector2(15, -10),
		Vector2(22, -6), Vector2(22, 6), Vector2(15, 10), Vector2(-15, 11), Vector2(-21, 8)])
	draw_colored_polygon(body, RaceUI.AMBER)
	draw_colored_polygon(PackedVector2Array([Vector2(-11, -8), Vector2(5, -7), Vector2(11, -5),
		Vector2(11, 5), Vector2(5, 7), Vector2(-11, 8)]), Color("#414455"))
	draw_line(Vector2(19, -6), Vector2(19, 6), RaceUI.TEXT, 2.0, true)
	draw_line(Vector2(-19, -7), Vector2(-19, 7), RaceUI.HOT, 2.5 if _pedal() == Pedal.BRAKE else 1.5, true)

func _draw_controls() -> void:
	draw_style_box(_panel, Rect2(531, 0, 469, 286))
	draw_style_box(_screen, Rect2(549, 19, 433, 248))
	_caption("触屏操作", Vector2(570, 45), 18, RaceUI.SUBTLE)
	var steer := _steer()
	var rail_rect := Rect2(569, 190, 264, 23)
	var center := rail_rect.get_center()
	var ball := center + Vector2(steer * 111.0, 0.0)
	draw_style_box(_rail, rail_rect)
	if absf(steer) > 0.01:
		draw_line(center, ball, RaceUI.AMBER, 4.0, true)
	draw_circle(ball, 14.0, PANEL, true, -1.0, true)
	draw_circle(ball, 14.0, RaceUI.AMBER, false, 2.5, true)
	_caption("转向", Vector2(684, 243), 17, RaceUI.SUBTLE)
	var upper := "超涡旋" if lesson == Lesson.END and seconds >= BOOST_CLIP else "松油"
	_draw_button(upper if overdrive else "氮气", Rect2(862, 92, 100, 62), RaceUI.ICE, _pedal() == Pedal.BOOST)
	_draw_button("脚刹", Rect2(862, 177, 100, 62), RaceUI.AMBER, _pedal() == Pedal.BRAKE)
	if absf(steer) > 0.04:
		_draw_touch(ball + Vector2(0.0, -29.0), RaceUI.AMBER)
	if _pedal() != Pedal.NONE:
		var boost := _pedal() == Pedal.BOOST
		_draw_touch(Vector2(950, 123 if boost else 208), RaceUI.ICE if boost else RaceUI.AMBER)

func _draw_button(label: String, box: Rect2, accent: Color, pressed: bool) -> void:
	draw_style_box(_screen, box)
	if pressed:
		draw_rect(box.grow(-5.0), accent)
	var ink := RaceUI.INK if pressed else accent
	_caption(label, box.position + Vector2(15, 37), 19, ink)

func _draw_touch(point: Vector2, ink: Color) -> void:
	var ring := 21.0 + sin(seconds * 17.0) * 3.0
	draw_circle(point, ring, Color(ink, 0.70), false, 2.0, true)
	draw_line(point + Vector2(2.0, 4.0), point + Vector2(13.0, 25.0), Color("#f8ede6"), 10.0, true)
	draw_circle(point, 7.0, Color("#f8ede6"), true, -1.0, true)

func _caption(label: String, origin: Vector2, pixels: int, ink: Color) -> void:
	draw_string(RaceUI.body_font(), origin, label, HORIZONTAL_ALIGNMENT_LEFT, -1.0, pixels, ink)
