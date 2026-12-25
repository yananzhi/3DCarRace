extends Control
## Post-lap final rank card. Separate from the live LapRankReel so the reel
## keeps showing the next lap while this card holds the finished lap's rank
## and lap time for a few seconds before fading out.

const PAD_L := 12.0
const PAD_R := 12.0
const CARD_H := 116.0
const HOLD_SEC := 7.0
const FADE_SEC := 1.4
const IN_SEC := 0.18

const C_TEXT := Color("#fcf1e6")
const C_SUBTLE := Color("#c9bdc3")
const C_MUTED := Color("#9d929d")
const C_AMBER := Color("#ffc680")
const C_ICE := Color("#80e2fc")
const C_PANEL := Color("#1e1d29")
const C_PANEL_ALPHA := 0.62

var _view: Dictionary = {}
var _first_lap := false
var _lap_number := 0
var _elapsed := 0.0
var _sb_panel: StyleBoxFlat
var _sb_chip: StyleBoxFlat

func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_process(false)

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false

func setup(mobile: bool) -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	if mobile:
		RaceUI.anchors(self, Rect2(0.30, 0.33, 0.70, 0.0), Vector4(0, 0, 0, CARD_H))
	else:
		# Top-right slot between the notice area and the route card, above the
		# live lap-rank reel.
		RaceUI.anchors(self, Rect2(0.62, 0.052, 0.79, 0.0), Vector4(0, 0, 0, CARD_H))
	custom_minimum_size.y = CARD_H

func show_result(view: Dictionary, first_lap: bool, lap_number: int) -> void:
	if view.is_empty():
		return
	_view = view.duplicate(true)
	_first_lap = first_lap
	_lap_number = lap_number
	_elapsed = 0.0
	modulate.a = 0.0
	visible = true
	set_process(true)
	queue_redraw()

func hide_result() -> void:
	if not visible and not is_processing():
		return
	visible = false
	set_process(false)
	_view = {}
	_elapsed = 0.0
	modulate.a = 1.0
	queue_redraw()

func is_showing() -> bool:
	return visible and not _view.is_empty()

func _process(delta: float) -> void:
	if not visible or _view.is_empty():
		set_process(false)
		return
	_elapsed += delta
	if _elapsed >= HOLD_SEC + FADE_SEC:
		hide_result()
		return
	var alpha := 1.0
	if _elapsed < IN_SEC:
		alpha = smoothstep(0.0, 1.0, _elapsed / IN_SEC)
	elif _elapsed > HOLD_SEC:
		alpha = 1.0 - smoothstep(0.0, 1.0, (_elapsed - HOLD_SEC) / FADE_SEC)
	modulate.a = alpha

func _draw() -> void:
	if _view.is_empty() or size.x < 120.0:
		return
	var w := size.x
	var h := CARD_H
	_ensure_styles()
	_sb_panel.bg_color = Color(C_PANEL.r, C_PANEL.g, C_PANEL.b, C_PANEL_ALPHA)
	_sb_panel.border_color = Color(C_AMBER.r, C_AMBER.g, C_AMBER.b, 0.36)
	draw_style_box(_sb_panel, Rect2(0, 0, w, h))
	var body := RaceUI.body_font()
	var display := RaceUI.DISPLAY_FONT

	# Header: completed lap number and which pool it belongs to.
	var head_top := 8.0
	var head_h := 16.0
	var cy := head_top + head_h * 0.5
	draw_circle(Vector2(PAD_L + 3.0, cy), 3.0, C_AMBER)
	var head_text := "已过线"
	if _lap_number > 0:
		head_text = "第 %d 圈 · 已过线" % _lap_number
	draw_string(body, Vector2(PAD_L + 11.0, _baseline(body, 11, head_top, head_h)),
		head_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, C_AMBER)
	var chip_text := "首圈榜" if _first_lap else "非首圈榜"
	var tint := C_AMBER if _first_lap else C_ICE
	var chip_w := body.get_string_size(chip_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 10).x + 12.0
	var chip_rect := Rect2(w - PAD_R - chip_w, cy - 8.5, chip_w, 17.0)
	_sb_chip.bg_color = Color(tint.r, tint.g, tint.b, 0.10)
	_sb_chip.border_color = Color(tint.r, tint.g, tint.b, 0.36)
	draw_style_box(_sb_chip, chip_rect)
	draw_string(body, Vector2(chip_rect.position.x + 6.0,
		_baseline(body, 10, chip_rect.position.y, chip_rect.size.y)),
		chip_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, tint)

	# Rank row: final position for the completed lap.
	var rank_top := 27.0
	var rank_h := 27.0
	var out := bool(_view.get("out_of_top50", false))
	if out:
		var x := PAD_L
		draw_string(body, Vector2(x, _baseline(body, 16, rank_top, rank_h)), "还未进",
			HORIZONTAL_ALIGNMENT_LEFT, -1, 16, C_TEXT)
		x += body.get_string_size("还未进", HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x + 4.0
		draw_string(body, Vector2(x, _baseline(body, 19, rank_top, rank_h)), "前 50",
			HORIZONTAL_ALIGNMENT_LEFT, -1, 19, C_AMBER)
	else:
		var x := PAD_L
		var prefix := "并列第" if bool(_view.get("tied", false)) else "第"
		var rank_text := str(int(_view.get("rank", 1)))
		var rank_size := 26
		draw_string(body, Vector2(x, _baseline(body, 13, rank_top, rank_h)), prefix,
			HORIZONTAL_ALIGNMENT_LEFT, -1, 13, C_TEXT)
		x += body.get_string_size(prefix, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x + 3.0
		draw_string(display, Vector2(x, _baseline(display, rank_size, rank_top, rank_h)),
			rank_text, HORIZONTAL_ALIGNMENT_LEFT, -1, rank_size, C_AMBER)
		x += display.get_string_size(rank_text, HORIZONTAL_ALIGNMENT_LEFT, -1, rank_size).x + 3.0
		draw_string(body, Vector2(x, _baseline(body, 13, rank_top, rank_h)), "名",
			HORIZONTAL_ALIGNMENT_LEFT, -1, 13, C_TEXT)

	# Time row: official lap time, plus pool total.
	var time_top := 54.0
	var time_h := 34.0
	var time_text := _clock(int(_view.get("current_ms", 0)))
	draw_string(display, Vector2(PAD_L, _baseline(display, 29, time_top, time_h)),
		time_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 29, C_TEXT)
	var total_text := "首条记录" if bool(_view.get("empty_pool", false)) \
		else "共 %d 条" % int(_view.get("total", 0))
	_draw_right(body, w - PAD_R, _baseline(body, 10, time_top, time_h),
		total_text, 10, C_MUTED)

	# Footer: gap to adjacent rank.
	var foot_top := 91.0
	var foot_h := 16.0
	var gap_text := _gap_text(_view)
	gap_text = _fit_text(body, gap_text, 11, maxf(40.0, w - PAD_L - PAD_R))
	draw_string(body, Vector2(PAD_L, _baseline(body, 11, foot_top, foot_h)), gap_text,
		HORIZONTAL_ALIGNMENT_LEFT, -1, 11, C_SUBTLE)

func _ensure_styles() -> void:
	if _sb_panel == null:
		_sb_panel = StyleBoxFlat.new()
		_sb_panel.set_corner_radius_all(12)
		_sb_panel.set_border_width_all(1)
		_sb_panel.shadow_color = Color(0, 0, 0, 0.42)
		_sb_panel.shadow_size = 8
	if _sb_chip == null:
		_sb_chip = StyleBoxFlat.new()
		_sb_chip.set_corner_radius_all(6)
		_sb_chip.set_border_width_all(1)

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

func _draw_right(font: Font, right_x: float, baseline_y: float, text: String,
		font_size: int, color: Color) -> void:
	if text.is_empty():
		return
	var width := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	draw_string(font, Vector2(right_x - width, baseline_y), text,
		HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)

func _fit_text(font: Font, text: String, font_size: int, max_width: float) -> String:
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

func _baseline(font: Font, font_size: int, top: float, height: float) -> float:
	return top + (height + font.get_ascent(font_size) - font.get_descent(font_size)) * 0.5

func _clock(ms: int) -> String:
	var total_centis := maxi(0, ms) / 10
	return "%02d:%02d.%02d" % [total_centis / 6000, (total_centis / 100) % 60, total_centis % 100]

func _fmt_sec(ms: int) -> String:
	return "%.2f" % (float(maxi(0, ms)) / 1000.0)
