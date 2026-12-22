class_name InputMeter
extends Control
## Compact live input meter used by the replay "驾驶操作" card.

var caption := ""
var value := 0.0
var centered := false
var color := RaceUI.AMBER
var value_text := ""

func _init() -> void:
	custom_minimum_size = Vector2(0, 36)
	mouse_filter = Control.MOUSE_FILTER_IGNORE

func set_value(v: float, text: String) -> void:
	value = clampf(v, -1.0, 1.0) if centered else clampf(v, 0.0, 1.0)
	value_text = text
	queue_redraw()

func _draw() -> void:
	var font := RaceUI.body_font()
	var bar := Rect2(0, 21, maxf(size.x, 1.0), 11)
	draw_rect(bar, Color("#17141d"), true)
	if centered:
		var half := bar.size.x * 0.5
		var x := half + value * half
		draw_rect(Rect2(minf(half, x), bar.position.y, absf(x - half), bar.size.y), color, true)
		draw_line(Vector2(half, bar.position.y - 2), Vector2(half, bar.position.y + bar.size.y + 2),
			RaceUI.MUTED, 1.0)
	else:
		draw_rect(Rect2(bar.position.x, bar.position.y, bar.size.x * value, bar.size.y), color, true)
	draw_string(font, Vector2(0, 15), caption, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, RaceUI.SUBTLE)
	draw_string(font, Vector2(0, 15), value_text, HORIZONTAL_ALIGNMENT_RIGHT, size.x, 14, RaceUI.TEXT)
