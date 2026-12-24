class_name CurvePlot
extends Control
## Aligned curve comparison (spec §5): series share a route-progress axis.
## Clicking reports the progress fraction so the player can seek the
## reference car to the matching moment.

signal picked(fraction: float)

var series: Array = []  # {points: PackedVector2Array (progress_m, value), color, label}
var x_label := "赛道进度 (m)"
var y_label := ""
var _picked_x := -1.0

func _init() -> void:
	custom_minimum_size = Vector2(320, 180)
	mouse_filter = Control.MOUSE_FILTER_STOP

func _bounds() -> Dictionary:
	var lo := Vector2(INF, INF)
	var hi := Vector2(-INF, -INF)
	for s in series:
		for p in (s["points"] as PackedVector2Array):
			lo = lo.min(p)
			hi = hi.max(p)
	if lo.x > hi.x:
		return {"lo": Vector2.ZERO, "hi": Vector2.ONE}
	if hi.x - lo.x < 0.001:
		hi.x = lo.x + 1.0
	if hi.y - lo.y < 0.001:
		hi.y = lo.y + 1.0
	return {"lo": lo, "hi": hi}

func _plot_rect() -> Rect2:
	return Rect2(52, 14, maxf(size.x - 66, 10), maxf(size.y - 44, 10))

func _to_screen(p: Vector2, b: Dictionary) -> Vector2:
	var r := _plot_rect()
	var lo: Vector2 = b["lo"]
	var hi: Vector2 = b["hi"]
	return Vector2(r.position.x + (p.x - lo.x) / (hi.x - lo.x) * r.size.x,
		r.position.y + r.size.y - (p.y - lo.y) / (hi.y - lo.y) * r.size.y)

func _draw() -> void:
	var r := _plot_rect()
	draw_rect(r, Color("#1d1a24"), true)
	draw_rect(r, Color("#584956"), false, 1.0)
	var b := _bounds()
	var lo: Vector2 = b["lo"]
	var font := RaceUI.body_font()
	draw_string(font, Vector2(r.position.x, r.position.y - 2),
		"%s  %s" % [y_label, ""], HORIZONTAL_ALIGNMENT_LEFT, -1, 14, RaceUI.SUBTLE)
	draw_string(font, Vector2(r.position.x, r.position.y + r.size.y + 18),
		"%s  %.0f → %.0f m" % [x_label, lo.x, (b["hi"] as Vector2).x],
		HORIZONTAL_ALIGNMENT_LEFT, -1, 14, RaceUI.SUBTLE)
	for s in series:
		var pts := PackedVector2Array()
		for p in (s["points"] as PackedVector2Array):
			pts.append(_to_screen(p, b))
		if pts.size() >= 2:
			draw_polyline(pts, s["color"], 2.2, true)
		elif pts.size() == 1:
			draw_circle(pts[0], 3.0, s["color"])
	if _picked_x >= 0.0:
		var x := r.position.x + clampf(_picked_x, 0.0, 1.0) * r.size.x
		draw_line(Vector2(x, r.position.y), Vector2(x, r.position.y + r.size.y), RaceUI.TEXT, 1.5, true)
	var legend_y := r.position.y + r.size.y + 30.0
	var count := series.size()
	if count > 0:
		var avail_w := maxf(size.x - r.position.x - 14.0, 40.0)
		var gap := 14.0
		var slot_w := maxf(30.0, (avail_w - gap * float(count - 1)) / float(count))
		var lx := r.position.x
		for s in series:
			draw_rect(Rect2(lx, legend_y - 10, 12, 4), s["color"], true)
			var label := _fit_label(font, str(s.get("label", "")), 14, slot_w - 16.0)
			draw_string(font, Vector2(lx + 16, legend_y), label,
				HORIZONTAL_ALIGNMENT_LEFT, -1, 14, RaceUI.SUBTLE)
			lx += slot_w + gap

func _fit_label(font: Font, text: String, font_size: int, max_width: float) -> String:
	if max_width <= 0.0:
		return "…"
	if font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x <= max_width:
		return text
	var ell := "…"
	var ell_w := font.get_string_size(ell, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	var lo := 0
	var hi := text.length()
	while lo < hi:
		var mid := (lo + hi + 1) / 2
		var w := font.get_string_size(text.substr(0, mid), HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
		if w + ell_w <= max_width:
			lo = mid
		else:
			hi = mid - 1
	return (text.substr(0, lo) + ell) if lo > 0 else ell

func _gui_input(event: InputEvent) -> void:
	var pos := Vector2.ZERO
	var hit := false
	if event is InputEventMouseButton and event.pressed and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
		pos = (event as InputEventMouseButton).position
		hit = true
	elif event is InputEventScreenTouch and (event as InputEventScreenTouch).pressed:
		pos = (event as InputEventScreenTouch).position
		hit = true
	if hit:
		var r := _plot_rect()
		_picked_x = clampf((pos.x - r.position.x) / r.size.x, 0.0, 1.0)
		queue_redraw()
		picked.emit(_picked_x)
		accept_event()
