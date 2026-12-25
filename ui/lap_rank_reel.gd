extends Control
## Live lap-rank reel (圈速轮轴).
##
## A compact custom-drawn HUD card placed on the right (desktop) or under the
## durability card (touch). It shows the current lap's live position inside the
## recorded top-50 pool for the current car + track + lap kind.
##
## Rows are visual entries keyed by lap_id (or "__current__"). When live ranks
## change, shared rows slide to their new slots, leaving rows roll out and new
## rows roll in, so the order change reads as a reel instead of a hard cut.

const PAD_L := 13.0
const PAD_R := 11.0
const PAD_TOP := 7.0
const PAD_BOTTOM := 6.0
const TOP_ROW_H := 17.0
const GAP_TOP := 1.5
const RANK_ROW_H := 24.0
const TIME_ROW_H := 24.0
const GAP_TIME_BOARD := 4.0
const BOARD_PAD_Y := 1.0
const ROW_SLOT_H := 27.0
const GAP_BOARD_FOOT := 4.0
const FOOT_H := 17.0
const GAP_SCOPE := 1.0
const SCOPE_H := 12.0
const LOADING_H := 64.0
const BOARD_TOP := PAD_TOP + TOP_ROW_H + GAP_TOP + RANK_ROW_H + TIME_ROW_H + GAP_TIME_BOARD + BOARD_PAD_Y

const C_TEXT := Color("#fcf1e6")
const C_SUBTLE := Color("#c9bdc3")
const C_MUTED := Color("#9d929d")
const C_HOT := Color("#ef634a")
const C_AMBER := Color("#ffc680")
const C_ICE := Color("#80e2fc")
const C_WARM := Color("#e2ad7f")
const C_PANEL := Color("#1e1d29")
const C_PANEL_EDGE := Color("#5f5569")
const C_DIM_ROW := Color("#d8ccd2")
const C_INK := Color("#1a1110")
const C_SCOPE_DIM := Color("#7e7386")
const ROW_DURATION := 0.30
const LEAVE_DURATION := 0.18
const ENTER_DURATION := 0.28
const REVEAL_DURATION := 0.20
const PULSE_DURATION := 0.38

var _row_limit := 5
var _car_name := ""
var _track_name := ""
var _loading := false
var _loading_first := false
var _pool_first := false
var _view: Dictionary = {}
var _view_initialized := false
var _window_start := 0
var _rows: Array[Dictionary] = []
var _animating := false
var _reveal := 1.0
var _pulse_time := 0.0
var _rank_pulse := 0.0
var _last_rank := -1
var _last_out := false
var _card_height := 0.0
var _rows_snapshot := ""

var _sb_panel: StyleBoxFlat
var _sb_highlight: StyleBoxFlat

func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_process(false)

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false

## Call once after adding to the HUD tree. `mobile` picks the compact 3-row
## placement under the durability card, away from touch pedals on the right.
func setup(mobile: bool, practice: bool) -> void:
	_row_limit = 3 if mobile else 5
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var top_ratio := 0.375
	if not mobile:
		top_ratio = 0.39 if practice else 0.32
	var left := 0.032 if mobile else 0.735
	var right := 0.292 if mobile else 0.97
	RaceUI.anchors(self, Rect2(left, top_ratio, right - left, 0.0), Vector4(0, 0, 0, LOADING_H))
	_card_height = LOADING_H

func set_scope(car_name: String, track_name: String) -> void:
	if _car_name == car_name and _track_name == track_name:
		return
	_car_name = car_name
	_track_name = track_name
	queue_redraw()

func hide_reel() -> void:
	if not visible and not _loading and not _animating and _rows.is_empty():
		return
	_loading = false
	_animating = false
	_rows.clear()
	_view_initialized = false
	_rows_snapshot = ""
	visible = false
	set_process(false)

func show_loading(first_lap: bool) -> void:
	if _loading and _loading_first == first_lap and visible:
		return
	_loading = true
	_loading_first = first_lap
	_pool_first = first_lap
	_view_initialized = false
	_rows.clear()
	_rows_snapshot = ""
	_reveal = 0.0
	_apply_height(LOADING_H)
	visible = true
	_pulse_time = 0.0
	set_process(true)
	queue_redraw()

## Feed one computed live view (LapRankHistory.compare_at result).
## `first_lap` selects which pool label is shown; a pool change resets rows.
func show_view(view: Dictionary, first_lap: bool, row_limit: int) -> void:
	if view.is_empty():
		return
	if row_limit > 0 and row_limit != _row_limit:
		_row_limit = row_limit
	var pool_changed := _loading or not _view_initialized or _pool_first != first_lap
	_loading = false
	_pool_first = first_lap
	_view = view
	_view_initialized = true
	var window: Dictionary = view.get("window", {})
	var window_rows: Array = window.get("rows", [])
	var count := window_rows.size()
	if count <= 0:
		hide_reel()
		return
	_apply_height(_height_for_rows(count))

	var new_start := int(window.get("start", 0))
	var snapshot := _snapshot_key(view)
	if not pool_changed and snapshot == _rows_snapshot:
		visible = true
		return
	_rows_snapshot = snapshot

	var target: Array[Dictionary] = []
	for i in count:
		target.append(_make_row(window_rows[i], view, i))
	var old_start := _window_start
	_window_start = new_start

	var previous_rank := _last_rank
	var previous_out := _last_out
	_last_rank = int(view.get("rank", 1))
	_last_out = bool(view.get("out_of_top50", false))
	if previous_rank != _last_rank or previous_out != _last_out:
		_rank_pulse = 1.0

	if pool_changed:
		_rows.clear()
		for i in target.size():
			var row: Dictionary = target[i]
			row["from_y"] = float(row["to_y"]) + 9.0
			row["y"] = row["from_y"]
			row["from_alpha"] = 0.0
			row["alpha"] = 0.0
			row["delay"] = 0.05 + float(i) * 0.03
			row["dur"] = 0.24
			row["t"] = 0.0
			_rows.append(row)
		_reveal = 0.0
		_animating = true
		_pulse_time = 0.0
		visible = true
		set_process(true)
		queue_redraw()
		return

	# Same pool: retarget shared entries, roll leaving entries out and new
	# entries in from the side the window moved toward.
	var target_by_key := {}
	for i in target.size():
		target_by_key[str(target[i]["key"])] = i
	var old_by_key := {}
	for row: Dictionary in _rows:
		if not bool(row.get("leaving", false)):
			old_by_key[str(row["key"])] = row
	var moved := new_start - old_start
	var direction := 1.0 if moved > 0 else (-1.0 if moved < 0 else 0.0)
	var next_rows: Array[Dictionary] = []
	for row: Dictionary in _rows:
		if bool(row.get("leaving", false)):
			# In-flight departures keep their remaining animation.
			next_rows.append(row)
			continue
		var key := str(row["key"])
		if target_by_key.has(key):
			var index := int(target_by_key[key])
			var fresh: Dictionary = target[index]
			row["rank"] = fresh["rank"]
			row["rank_label"] = fresh["rank_label"]
			row["rank_out"] = fresh["rank_out"]
			row["time_text"] = fresh["time_text"]
			row["delta_kind"] = fresh["delta_kind"]
			row["delta_text"] = fresh["delta_text"]
			row["current"] = fresh["current"]
			row["slot"] = index
			row["from_y"] = float(row["y"])
			row["to_y"] = fresh["to_y"]
			row["from_alpha"] = float(row["alpha"])
			row["to_alpha"] = 1.0
			row["delay"] = 0.0
			row["dur"] = ROW_DURATION
			row["t"] = 0.0
			row["leaving"] = false
			next_rows.append(row)
		else:
			row["from_y"] = float(row["y"])
			# Leaving rows continue out the side opposite incoming rows.
			var exit_dir := -direction
			if exit_dir == 0.0:
				exit_dir = -1.0 if int(row.get("slot", 0)) <= (_row_limit >> 1) else 1.0
			row["to_y"] = float(row["y"]) + exit_dir * ROW_SLOT_H * 0.85
			row["from_alpha"] = float(row["alpha"])
			row["to_alpha"] = 0.0
			row["delay"] = 0.0
			row["dur"] = LEAVE_DURATION
			row["t"] = 0.0
			row["leaving"] = true
			next_rows.append(row)
	for i in target.size():
		var fresh: Dictionary = target[i]
		var key := str(fresh["key"])
		if old_by_key.has(key):
			continue
		var enter_dir := direction
		if enter_dir == 0.0:
			enter_dir = 1.0
		fresh["from_y"] = float(fresh["to_y"]) + enter_dir * ROW_SLOT_H * 0.9
		fresh["y"] = fresh["from_y"]
		fresh["from_alpha"] = 0.0
		fresh["alpha"] = 0.0
		fresh["delay"] = 0.035 + float(i) * 0.015
		fresh["dur"] = ENTER_DURATION
		fresh["t"] = 0.0
		fresh["leaving"] = false
		next_rows.append(fresh)
	_rows = next_rows
	_animating = true
	visible = true
	set_process(true)
	queue_redraw()

func _height_for_rows(count: int) -> float:
	var board_bottom := BOARD_TOP + float(count) * ROW_SLOT_H + BOARD_PAD_Y
	var foot_top := board_bottom + GAP_BOARD_FOOT
	var scope_top := foot_top + FOOT_H + GAP_SCOPE
	return scope_top + SCOPE_H + PAD_BOTTOM

func _apply_height(height: float) -> void:
	_card_height = height
	offset_top = 0.0
	offset_bottom = height
	custom_minimum_size.y = height

func _make_row(entry: Dictionary, view: Dictionary, index: int) -> Dictionary:
	var cur_ms := int(view.get("current_ms", 0))
	var out := bool(view.get("out_of_top50", false))
	var is_current := bool(entry.get("current", false))
	var rank := int(entry.get("rank", 0))
	var rank_out := is_current and out
	var rank_label := "50+" if rank_out else "%02d" % rank
	var delta_kind := "current"
	var delta_text := ""
	if not is_current:
		var diff := int(entry.get("ms", 0)) - cur_ms
		if diff == 0:
			delta_kind = "tie"
			delta_text = "持平"
		elif diff < 0:
			delta_kind = "faster"
			delta_text = "−" + _fmt_delta(-diff)
		else:
			delta_kind = "slower"
			delta_text = "+" + _fmt_delta(diff)
	var center_y := BOARD_TOP + float(index) * ROW_SLOT_H + ROW_SLOT_H * 0.5
	return {
		"key": str(entry.get("key", "")), "rank": rank, "rank_label": rank_label,
		"rank_out": rank_out, "time_text": _clock(int(entry.get("ms", 0))),
		"delta_kind": delta_kind, "delta_text": delta_text, "current": is_current,
		"slot": index, "y": center_y, "alpha": 1.0, "from_y": center_y, "to_y": center_y,
		"from_alpha": 1.0, "to_alpha": 1.0, "delay": 0.0, "dur": 0.25, "t": 0.25,
		"leaving": false,
	}

func _snapshot_key(view: Dictionary) -> String:
	var parts: Array = []
	parts.append(str(view.get("current_ms", 0)))
	parts.append(str(view.get("rank", 0)))
	parts.append("1" if bool(view.get("out_of_top50", false)) else "0")
	var window: Dictionary = view.get("window", {})
	parts.append(str(window.get("start", 0)))
	parts.append(str(window.get("hidden_above", 0)))
	parts.append(str(window.get("hidden_below", 0)))
	for row: Dictionary in window.get("rows", []):
		parts.append("%s:%d:%d" % [str(row.get("key", "")), int(row.get("rank", 0)), int(row.get("ms", 0))])
	return "|".join(parts)

func _process(delta: float) -> void:
	var busy := false
	_pulse_time += delta
	if _reveal < 1.0:
		_reveal = minf(1.0, _reveal + delta / REVEAL_DURATION)
		busy = true
	if _rank_pulse > 0.0:
		_rank_pulse = maxf(0.0, _rank_pulse - delta / PULSE_DURATION)
		busy = true
	if _animating:
		var still := false
		for row: Dictionary in _rows:
			var delay := float(row["delay"])
			var dur := float(row["dur"])
			row["t"] = minf(float(row["t"]) + delta, delay + dur)
			var local := clampf((float(row["t"]) - delay) / maxf(dur, 0.001), 0.0, 1.0)
			var eased := _ease_out_cubic(local)
			row["y"] = lerpf(float(row["from_y"]), float(row["to_y"]), eased)
			row["alpha"] = lerpf(float(row["from_alpha"]), float(row["to_alpha"]), smoothstep(0.0, 1.0, local))
			if float(row["t"]) < delay + dur - 0.0001:
				still = true
		var kept: Array[Dictionary] = []
		for row: Dictionary in _rows:
			if bool(row.get("leaving", false)) and not still:
				continue
			if bool(row.get("leaving", false)) and float(row["t"]) >= float(row["delay"]) + float(row["dur"]) - 0.0001:
				continue
			kept.append(row)
		_rows = kept
		if not still:
			for row: Dictionary in _rows:
				row["y"] = row["to_y"]
				row["alpha"] = row["to_alpha"]
			_rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
				return float(a["to_y"]) < float(b["to_y"]))
			_animating = false
		busy = true
	if _loading:
		busy = true
	if busy or _animating:
		queue_redraw()
	if not _animating and _reveal >= 1.0 and _rank_pulse <= 0.0 and not _loading:
		set_process(false)

# ---------- drawing ----------

func _draw() -> void:
	var w := size.x
	if w < 40.0:
		return
	var h := _card_height
	if _loading:
		_draw_loading(w, h)
		return
	if _view.is_empty() or _rows.is_empty():
		return
	var reveal := smoothstep(0.0, 1.0, _reveal)
	_panel_style(bool(_view.get("out_of_top50", false)), reveal)
	draw_style_box(_sb_panel, Rect2(0, 0, w, h))
	if reveal <= 0.01:
		return
	_draw_top_progress(w, reveal)
	draw_set_transform(Vector2(0, (1.0 - reveal) * 7.0))
	_draw_header(w, reveal)
	_draw_rank_line(w, reveal)
	_draw_time_line(w, reveal)
	_draw_board(w, reveal)
	# Soft top/bottom fades over the board hint at hidden faster/slower rows.
	_draw_edge_fades(w, reveal)
	_draw_footer(w, reveal)
	_draw_scope(w, reveal)
	draw_set_transform(Vector2.ZERO)

func _panel_style(out_state: bool, alpha: float) -> void:
	if _sb_panel == null:
		_sb_panel = StyleBoxFlat.new()
		_sb_panel.set_corner_radius_all(12)
		_sb_panel.set_border_width_all(1)
		_sb_panel.shadow_size = 11
		_sb_panel.shadow_offset = Vector2(0, 5)
	_sb_panel.bg_color = _a(C_PANEL, 0.96 * alpha)
	_sb_panel.border_color = _a(C_AMBER if out_state else C_PANEL_EDGE, (0.42 if out_state else 0.88) * alpha)
	_sb_panel.shadow_color = Color(0, 0, 0, 0.36 * alpha)

func _draw_top_progress(w: float, alpha: float) -> void:
	var left := PAD_L
	var right := w - PAD_R
	var y := 3.5
	draw_line(Vector2(left, y), Vector2(right, y), _a(Color(1, 1, 1), 0.075 * alpha), 2.0, true)
	var progress := clampf(float(_view.get("progress", 0.0)), 0.0, 1.0)
	if progress <= 0.005:
		return
	var end_x := lerpf(left, right, progress)
	draw_line(Vector2(left, y), Vector2(end_x, y), _a(C_AMBER, alpha), 2.0, true)
	draw_circle(Vector2(end_x, y), 2.1, _a(C_HOT, alpha))

func _draw_edge_fades(w: float, alpha: float) -> void:
	var window: Dictionary = _view.get("window", {})
	var hidden_above := int(window.get("hidden_above", 0))
	var hidden_below := int(window.get("hidden_below", 0))
	if hidden_above <= 0 and hidden_below <= 0:
		return
	var count := (window.get("rows", []) as Array).size()
	if count <= 0:
		return
	var board_top := BOARD_TOP
	var board_bottom := board_top + float(count) * ROW_SLOT_H
	var x0 := PAD_L - 3.0
	var x1 := w - PAD_R + 3.0
	var band := 9.0
	var solid := _a(C_PANEL, 0.96 * alpha)
	var clear := _a(C_PANEL, 0.0)
	if hidden_above > 0:
		draw_polygon(PackedVector2Array([Vector2(x0, board_top), Vector2(x1, board_top),
			Vector2(x1, board_top + band), Vector2(x0, board_top + band)]),
			PackedColorArray([solid, solid, clear, clear]))
	if hidden_below > 0:
		draw_polygon(PackedVector2Array([Vector2(x0, board_bottom - band), Vector2(x1, board_bottom - band),
			Vector2(x1, board_bottom), Vector2(x0, board_bottom)]),
			PackedColorArray([clear, clear, solid, solid]))

func _draw_header(w: float, alpha: float) -> void:
	var body := RaceUI.body_font()
	var cy := PAD_TOP + TOP_ROW_H * 0.5
	var pulse := 0.5 + 0.5 * sin(_pulse_time * 4.2)
	var dot_x := PAD_L + 3.0
	draw_circle(Vector2(dot_x, cy), 4.2 + pulse * 1.2, _a(C_HOT, 0.22 * (1.0 - pulse * 0.55) * alpha))
	draw_circle(Vector2(dot_x, cy), 2.8, _a(C_HOT, alpha))
	var base := _baseline(body, 11, PAD_TOP, TOP_ROW_H)
	draw_string(body, Vector2(PAD_L + 11.0, base), "圈速排名", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, _a(C_AMBER, alpha))
	var pct_text := "已过线" if bool(_view.get("finished_lap", false)) else \
		"%d%% 路段" % roundi(clampf(float(_view.get("progress", 0.0)), 0.0, 1.0) * 100.0)
	var pct_w := body.get_string_size(pct_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 10).x
	var pct_x := PAD_L + 11.0 + body.get_string_size("圈速排名", HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x + 5.0
	_draw_pill(Rect2(pct_x, cy - 7.0, pct_w + 10.0, 14.0),
		_a(Color(1, 1, 1), 0.03 * alpha), _a(Color(1, 1, 1), 0.075 * alpha), 4.5)
	draw_string(body, Vector2(pct_x + 5.0, _baseline(body, 10, cy - 7.0, 14.0)), pct_text,
		HORIZONTAL_ALIGNMENT_LEFT, -1, 10, _a(C_SUBTLE, alpha))
	var chip_text := "首圈榜" if _pool_first else "非首圈榜"
	var tint := C_AMBER if _pool_first else C_ICE
	var chip_w := body.get_string_size(chip_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 10).x + 13.0
	var chip_rect := Rect2(w - PAD_R - chip_w, cy - 8.5, chip_w, 17.0)
	_draw_pill(chip_rect, _a(tint, 0.10 * alpha), _a(tint, 0.36 * alpha), 5.5)
	draw_string(body, Vector2(chip_rect.position.x + 6.5, _baseline(body, 10, chip_rect.position.y, chip_rect.size.y)),
		chip_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, _a(tint, alpha))

func _draw_rank_line(w: float, alpha: float) -> void:
	var body := RaceUI.body_font()
	var display := RaceUI.DISPLAY_FONT
	var top := PAD_TOP + TOP_ROW_H + GAP_TOP
	var view_out := bool(_view.get("out_of_top50", false))
	if view_out:
		var cy := top + RANK_ROW_H * 0.5
		var base := cy + (body.get_ascent(18) - body.get_descent(18)) * 0.5
		var x := PAD_L
		draw_string(body, Vector2(x, _baseline(body, 18, top, RANK_ROW_H)), "还未进",
			HORIZONTAL_ALIGNMENT_LEFT, -1, 18, _a(C_TEXT, alpha))
		x += body.get_string_size("还未进", HORIZONTAL_ALIGNMENT_LEFT, -1, 18).x + 3.0
		draw_string(body, Vector2(x, _baseline(body, 21, top, RANK_ROW_H)), "前 50",
			HORIZONTAL_ALIGNMENT_LEFT, -1, 21, _a(C_AMBER, alpha))
		return
	var rank_text := str(int(_view.get("rank", 1)))
	var total_text := "/ 共 %d 条" % int(_view.get("total", 1))
	var rank_size := 30
	var rank_base := _baseline(display, rank_size, top, RANK_ROW_H)
	var body_base := _baseline(body, 14, top, RANK_ROW_H)
	var prefix := "并列第" if bool(_view.get("tied", false)) else "第"
	var x := PAD_L
	draw_string(body, Vector2(x, body_base), prefix, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, _a(C_TEXT, alpha))
	x += body.get_string_size(prefix, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x + 3.0
	var pulse := _rank_pulse
	var number_color := C_AMBER.lerp(Color.WHITE, pulse * 0.55)
	draw_string(display, Vector2(x, rank_base), rank_text, HORIZONTAL_ALIGNMENT_LEFT, -1, rank_size, _a(number_color, alpha))
	x += display.get_string_size(rank_text, HORIZONTAL_ALIGNMENT_LEFT, -1, rank_size).x + 3.0
	draw_string(body, Vector2(x, body_base), "名", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, _a(C_TEXT, alpha))
	_draw_right(body, w - PAD_R, body_base, total_text, 11, _a(C_SUBTLE, alpha))

func _draw_time_line(w: float, alpha: float) -> void:
	var body := RaceUI.body_font()
	var display := RaceUI.DISPLAY_FONT
	var top := PAD_TOP + TOP_ROW_H + GAP_TOP + RANK_ROW_H
	var time_text := _clock(int(_view.get("current_ms", 0)))
	draw_string(display, Vector2(PAD_L, _baseline(display, 25, top, TIME_ROW_H)), time_text,
		HORIZONTAL_ALIGNMENT_LEFT, -1, 25, _a(C_TEXT, alpha))
	var gap_text := _gap_text(_view)
	_draw_right(body, w - PAD_R, _baseline(body, 11, top, TIME_ROW_H), gap_text, 11, _a(C_SUBTLE, alpha))

func _draw_board(w: float, alpha: float) -> void:
	var body := RaceUI.body_font()
	var display := RaceUI.DISPLAY_FONT
	var window: Dictionary = _view.get("window", {})
	var count := (window.get("rows", []) as Array).size()
	if count <= 0:
		return
	var board_bottom := BOARD_TOP + float(count) * ROW_SLOT_H + BOARD_PAD_Y
	var left := PAD_L
	var right := w - PAD_R
	var axle_x := left + 9.0
	draw_line(Vector2(axle_x, BOARD_TOP + 7.0), Vector2(axle_x, board_bottom - 7.0),
		_a(C_AMBER, 0.26 * alpha), 1.2, true)
	if _sb_highlight == null:
		_sb_highlight = StyleBoxFlat.new()
		_sb_highlight.set_corner_radius_all(7)
		_sb_highlight.set_border_width_all(1)
	# Current-row highlight moves with the current entry while rows swap.
	for row: Dictionary in _rows:
		if not bool(row.get("current", false)):
			continue
		var ra := float(row["alpha"]) * alpha
		if ra <= 0.01:
			continue
		var rect := Rect2(left + 1.0, float(row["y"]) - 12.5, right - left - 2.0, 25.0)
		_sb_highlight.bg_color = Color(C_AMBER.r, C_AMBER.g, C_AMBER.b, 0.18 * ra)
		_sb_highlight.border_color = Color(C_AMBER.r, C_AMBER.g, C_AMBER.b, 0.43 * ra)
		draw_style_box(_sb_highlight, rect)
	for row: Dictionary in _rows:
		var ra := float(row["alpha"]) * alpha
		if ra <= 0.01:
			continue
		var cy := float(row["y"])
		var current := bool(row.get("current", false))
		var dot_radius := 3.1 if not current else 5.0
		if current:
			draw_circle(Vector2(axle_x, cy), 8.0, _a(C_AMBER, 0.17 * ra))
			draw_circle(Vector2(axle_x, cy), 6.6, _a(Color("#262330"), ra))
			draw_circle(Vector2(axle_x, cy), dot_radius, _a(C_AMBER, ra))
		else:
			draw_circle(Vector2(axle_x, cy), 4.3, _a(_panel_color(), ra))
			draw_circle(Vector2(axle_x, cy), dot_radius, _a(Color("#575064"), ra))
		var rank_x := left + 22.0
		var rank_size := 18 if current else 16
		var rank_base := _baseline(display, rank_size, cy - ROW_SLOT_H * 0.5, ROW_SLOT_H)
		if bool(row.get("rank_out", false)):
			var mark_base := _baseline(body, 13, cy - ROW_SLOT_H * 0.5, ROW_SLOT_H)
			draw_string(body, Vector2(rank_x - 1.0, mark_base), str(row["rank_label"]),
				HORIZONTAL_ALIGNMENT_LEFT, -1, 13, _a(C_AMBER, ra))
		else:
			draw_string(display, Vector2(rank_x, rank_base), str(row["rank_label"]),
				HORIZONTAL_ALIGNMENT_LEFT, -1, rank_size, _a(C_AMBER if current else C_MUTED, ra))
		var time_size := 20 if current else 18
		var time_x := left + 50.0
		draw_string(display, Vector2(time_x, _baseline(display, time_size, cy - ROW_SLOT_H * 0.5, ROW_SLOT_H)),
			str(row["time_text"]), HORIZONTAL_ALIGNMENT_LEFT, -1, time_size,
			_a(C_TEXT if current else C_DIM_ROW, ra))
		var delta_right := right - 8.0
		if current:
			var pill_text := "本次"
			var pill_w := body.get_string_size(pill_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 10).x + 12.0
			var pill_rect := Rect2(delta_right - pill_w, cy - 7.5, pill_w, 15.0)
			_draw_pill(pill_rect, _a(C_AMBER, ra), Color(0, 0, 0, 0), 4.5)
			draw_string(body, Vector2(pill_rect.position.x + 6.0, _baseline(body, 10, pill_rect.position.y, pill_rect.size.y)),
				pill_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, _a(C_INK, ra))
		else:
			var kind := str(row.get("delta_kind", "tie"))
			var col := C_MUTED
			if kind == "faster":
				col = C_ICE
			elif kind == "slower":
				col = C_WARM
			_draw_right(body, delta_right, _baseline(body, 11, cy - ROW_SLOT_H * 0.5, ROW_SLOT_H),
				str(row.get("delta_text", "")), 11, _a(col, ra))

func _draw_footer(w: float, alpha: float) -> void:
	var body := RaceUI.body_font()
	var window: Dictionary = _view.get("window", {})
	var count := (window.get("rows", []) as Array).size()
	var board_bottom := BOARD_TOP + float(count) * ROW_SLOT_H + BOARD_PAD_Y
	var foot_top := board_bottom + GAP_BOARD_FOOT
	draw_line(Vector2(PAD_L, foot_top), Vector2(w - PAD_R, foot_top), _a(Color(1, 1, 1), 0.07 * alpha), 1.0)
	var base := _baseline(body, 11, foot_top, FOOT_H)
	var left_text := ""
	var left_color := C_AMBER
	var right_text := ""
	var right_color := C_MUTED
	if bool(_view.get("empty_pool", false)):
		left_text = "暂无录制记录"
		left_color = C_AMBER
		right_text = "当前为首条记录"
		right_color = C_MUTED
	elif bool(_view.get("out_of_top50", false)):
		left_text = "▲ %d 条更快" % int(_view.get("faster", 0))
		left_color = C_ICE
		right_text = "暂未进前 50"
		right_color = C_AMBER
	else:
		if int(_view.get("faster", 0)) == 0:
			left_text = "✦ 当前最快"
			left_color = C_AMBER
		else:
			left_text = "▲ %d 条更快" % int(_view.get("faster", 0))
			left_color = C_ICE
		if int(_view.get("slower", 0)) == 0:
			right_text = "身后暂无记录"
			right_color = C_MUTED
		else:
			right_text = "▼ %d 条更慢" % int(_view.get("slower", 0))
			right_color = C_WARM
	draw_string(body, Vector2(PAD_L, base), left_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, _a(left_color, alpha))
	_draw_right(body, w - PAD_R, base, right_text, 11, _a(right_color, alpha))

func _draw_scope(w: float, alpha: float) -> void:
	var board_bottom := BOARD_TOP + float((_view.get("window", {}) as Dictionary).get("rows", []).size()) * ROW_SLOT_H + BOARD_PAD_Y
	var scope_top := board_bottom + GAP_BOARD_FOOT + FOOT_H + GAP_SCOPE
	var body := RaceUI.body_font()
	var base := _baseline(body, 10, scope_top, SCOPE_H)
	var left_text := "%s · %s" % [_car_name, _track_name]
	draw_string(body, Vector2(PAD_L, base), left_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, _a(Color("#a89ca8"), alpha))
	_draw_right(body, w - PAD_R, base, "同车同图", 10, _a(C_SCOPE_DIM, alpha))

func _draw_loading(w: float, h: float) -> void:
	var reveal := smoothstep(0.0, 1.0, _reveal)
	_panel_style(false, reveal)
	draw_style_box(_sb_panel, Rect2(0, 0, w, h))
	if reveal <= 0.01:
		return
	var body := RaceUI.body_font()
	draw_set_transform(Vector2(0, (1.0 - reveal) * 6.0))
	var cy := PAD_TOP + TOP_ROW_H * 0.5
	var pulse := 0.5 + 0.5 * sin(_pulse_time * 3.6)
	draw_circle(Vector2(PAD_L + 3.0, cy), 4.0, _a(C_AMBER, 0.2 * (1.0 - pulse * 0.5) * reveal))
	draw_circle(Vector2(PAD_L + 3.0, cy), 2.8, _a(C_AMBER, reveal))
	draw_string(body, Vector2(PAD_L + 11.0, _baseline(body, 11, PAD_TOP, TOP_ROW_H)), "圈速排名",
		HORIZONTAL_ALIGNMENT_LEFT, -1, 11, _a(C_AMBER, reveal))
	var chip_text := "首圈榜" if _loading_first else "非首圈榜"
	var tint := C_AMBER if _loading_first else C_ICE
	var chip_w := body.get_string_size(chip_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 10).x + 13.0
	var chip_rect := Rect2(w - PAD_R - chip_w, cy - 8.5, chip_w, 17.0)
	_draw_pill(chip_rect, _a(tint, 0.10 * reveal), _a(tint, 0.36 * reveal), 5.5)
	draw_string(body, Vector2(chip_rect.position.x + 6.5, _baseline(body, 10, chip_rect.position.y, chip_rect.size.y)),
		chip_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, _a(tint, reveal))
	var text_top := PAD_TOP + TOP_ROW_H + 4.0
	var dots := ".".repeat(1 + int(_pulse_time * 2.5) % 3)
	draw_string(body, Vector2(PAD_L, _baseline(body, 12, text_top, 20.0)), "正在统计历史圈速" + dots,
		HORIZONTAL_ALIGNMENT_LEFT, -1, 12, _a(C_SUBTLE, reveal))
	draw_set_transform(Vector2.ZERO)

func _draw_pill(rect: Rect2, bg: Color, border: Color, radius: float) -> void:
	var style := StyleBoxFlat.new()
	style.bg_color = bg
	style.border_color = border
	style.set_border_width_all(1 if border.a > 0.001 else 0)
	style.set_corner_radius_all(int(ceil(radius)))
	draw_style_box(style, rect)

func _draw_right(font: Font, right_x: float, baseline_y: float, text: String, font_size: int, color: Color) -> void:
	if text.is_empty():
		return
	var width := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	draw_string(font, Vector2(right_x - width, baseline_y), text,
		HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)

func _baseline(font: Font, font_size: int, top: float, height: float) -> float:
	return top + (height + font.get_ascent(font_size) - font.get_descent(font_size)) * 0.5

func _panel_color() -> Color:
	return C_PANEL

func _gap_text(view: Dictionary) -> String:
	var kind := str(view.get("gap_kind", "empty"))
	var gap := int(view.get("gap_ms", 0))
	var rank := int(view.get("gap_rank", 0))
	match kind:
		"empty":
			return "暂无历史圈速"
		"out":
			if gap < 10:
				return "距前 50 门槛不到 0.01 秒"
			return "距前 50 门槛 +%s 秒" % _fmt_sec(gap)
		"tie_leader":
			return "并列第 %d 名" % rank
		"leader_almost":
			return "与第 %d 名几乎持平" % rank
		"leader":
			return "领先第 %d 名 %s 秒" % [rank, _fmt_sec(gap)]
		"tie":
			return "与第 %d 名持平" % rank
		"trailing_almost":
			return "与第 %d 名几乎持平" % rank
		"trailing":
			return "落后第 %d 名 %s 秒" % [rank, _fmt_sec(gap)]
	return ""

func _clock(ms: int) -> String:
	var total_centis := maxi(0, ms) / 10
	return "%02d:%02d.%02d" % [total_centis / 6000, (total_centis / 100) % 60, total_centis % 100]

func _fmt_sec(ms: int) -> String:
	return "%.2f" % (float(maxi(0, ms)) / 1000.0)

func _fmt_delta(ms: int) -> String:
	if ms > 0 and ms < 10:
		return "<0.01"
	return "%.2f" % (float(maxi(0, ms)) / 1000.0)

func _a(color: Color, alpha: float) -> Color:
	return Color(color.r, color.g, color.b, color.a * clampf(alpha, 0.0, 1.0))

func _ease_out_cubic(t: float) -> float:
	var u := 1.0 - clampf(t, 0.0, 1.0)
	return 1.0 - u * u * u
