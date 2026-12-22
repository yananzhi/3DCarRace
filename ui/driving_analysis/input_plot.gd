class_name InputPlot
extends Control
## Throttle/brake/nitro history and steering trace for the followed replay car.

var samples: Array = []  # {t, steer, thr, brk, nitro}
var range_min := 0.0
var range_max := 1.0
var playhead := 0.0

func _init() -> void:
	custom_minimum_size = Vector2(0, 64)
	mouse_filter = Control.MOUSE_FILTER_IGNORE

func set_data(data: Array, t_min: float, t_max: float, t_now: float) -> void:
	samples = data
	range_min = t_min
	range_max = maxf(t_max, t_min + 1.0)
	playhead = t_now
	queue_redraw()

func _draw() -> void:
	var font := RaceUI.body_font()
	draw_rect(Rect2(Vector2.ZERO, size), Color("#17141d"), true)
	draw_rect(Rect2(Vector2.ZERO, size), Color("#584956"), false, 1.0)
	var plot := Rect2(8, 20, maxf(size.x - 16, 1.0), maxf(size.y - 26, 1.0))
	# Legend.
	var lx := 8.0
	for item in [["油门", Color("#7fd6a4")], ["刹车", RaceUI.HOT], ["转向", RaceUI.AMBER],
			["氮气", RaceUI.ICE]]:
		draw_string(font, Vector2(lx, 15), str(item[0]), HORIZONTAL_ALIGNMENT_LEFT, -1, 13,
			item[1] as Color)
		lx += font.get_string_size(str(item[0]), HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x + 12.0
	if samples.is_empty():
		draw_string(font, Vector2(plot.position.x, plot.position.y + plot.size.y * 0.6),
			"无操作记录", HORIZONTAL_ALIGNMENT_CENTER, plot.size.x, 14, RaceUI.MUTED)
		return
	var span := maxf(range_max - range_min, 1.0)
	var bar_w := maxf(1.0, plot.size.x / float(maxi(samples.size(), 1)))
	var steer_pts := PackedVector2Array()
	for s in samples:
		var sample: Dictionary = s
		var t := float(sample.get("t", 0.0))
		var x := plot.position.x + clampf((t - range_min) / span, 0.0, 1.0) * plot.size.x
		var thr := clampf(float(sample.get("thr", 0.0)), 0.0, 1.0)
		if thr > 0.01:
			draw_rect(Rect2(x, plot.position.y + plot.size.y * (1.0 - thr), bar_w,
				plot.size.y * thr), Color(0.498, 0.839, 0.643, 0.36), true)
		var brk := clampf(float(sample.get("brk", 0.0)), 0.0, 1.0)
		if brk > 0.01:
			draw_rect(Rect2(x, plot.position.y + plot.size.y * (1.0 - brk), bar_w,
				plot.size.y * brk), Color(RaceUI.HOT.r, RaceUI.HOT.g, RaceUI.HOT.b, 0.40), true)
		if bool(sample.get("nitro", false)):
			draw_rect(Rect2(x, plot.position.y, bar_w, 3.0), RaceUI.ICE, true)
		var steer := clampf(float(sample.get("steer", 0.0)), -1.0, 1.0)
		steer_pts.append(Vector2(x, plot.position.y + plot.size.y * 0.5
			- steer * plot.size.y * 0.44))
	if steer_pts.size() >= 2:
		draw_polyline(steer_pts, RaceUI.AMBER, 2.0, true)
	if playhead >= range_min and playhead <= range_max:
		var px := plot.position.x + (playhead - range_min) / span * plot.size.x
		draw_line(Vector2(px, plot.position.y), Vector2(px, plot.position.y + plot.size.y),
			Color("#f2f2f2"), 1.5, true)
