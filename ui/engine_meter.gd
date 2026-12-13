extends Control
## The six running bands are followed by an instant red engine failure.
const COLORS := [
	Color("#139457"), Color("#88e786"), Color("#ffeb91"),
	Color("#e2ad16"), Color("#ffa15c"), Color("#ec5b16"), Color("#ff393b")]
const CAPTIONS := ["超频正常", "超频正常", "温度升高", "动力受限", "减速冷却", "过热危险"]
const OUTLINE := [
	Vector2(1,10), Vector2(8,10), Vector2(12,5), Vector2(30,5), Vector2(35,10),
	Vector2(39,10), Vector2(39,15), Vector2(44,15), Vector2(46,11), Vector2(49,11),
	Vector2(49,28), Vector2(46,28), Vector2(44,24), Vector2(39,24), Vector2(39,30),
	Vector2(17,30), Vector2(11,24), Vector2(1,24), Vector2(1,10)]
var _stage := 0
var _percent := 0
var _panel := RaceUI.flat(Color("#121118ed"), Color("#64545e"), 8)

func _ready() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	hide()
	var top := 87.0 if OS.has_feature("android") else 10.0
	RaceUI.anchors(self, Rect2(.5, 0, 0, 0), Vector4(-122, top, 122, top + 51))

func update_engine(car: RacerSim.Car) -> void:
	visible = car.overdriven() and not car.wrecked() and not car.retired and car.finished_at == 0.0
	if not visible:
		return
	var percent := mini(99, floori(car.engine_heat * 100.0))
	if _stage == car.engine_stage() and _percent == percent:
		return
	_stage = car.engine_stage()
	_percent = percent
	queue_redraw()

func _draw() -> void:
	var tint: Color = COLORS[_stage]
	_panel.border_color = Color(tint, .72)
	draw_style_box(_panel, Rect2(Vector2.ZERO, size))
	draw_set_transform(Vector2(15,10))
	draw_colored_polygon(OUTLINE, tint)
	draw_polyline(OUTLINE, tint.lightened(.14), 1.5, true)
	draw_line(Vector2(-3,9), Vector2(-3,25), tint, 3)
	draw_line(Vector2(11,1), Vector2(30,1), tint, 3)
	draw_line(Vector2(20,1), Vector2(20,6), tint, 4)
	draw_string(RaceUI.DISPLAY_FONT, Vector2(12,24), "V8", HORIZONTAL_ALIGNMENT_CENTER, 21, 18, RaceUI.INK)
	draw_set_transform(Vector2.ZERO)
	draw_string(RaceUI.body_font(), Vector2(78,24), CAPTIONS[_stage], HORIZONTAL_ALIGNMENT_LEFT,
		110, 16, RaceUI.TEXT if _stage < 3 else tint)
	draw_string(RaceUI.DISPLAY_FONT, Vector2(177,24), "%d%%" % _percent, HORIZONTAL_ALIGNMENT_RIGHT,
		52, 20, RaceUI.TEXT)
	for i in RacerSim.ENGINE_STAGES:
		var box := Rect2(78 + 26*i, 33, 23, 6)
		draw_rect(box, Color("#49424e"))
		box.size.x *= clampf(_percent * .01 * RacerSim.ENGINE_STAGES - i, 0.0, 1.0)
		if box.size.x > .0:
			draw_rect(box, COLORS[i])
