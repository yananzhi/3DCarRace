class_name RaceUI
extends RefCounted

const INK := Color("#121118")
const TEXT := Color("#fcf1e6")
const SUBTLE := Color("#c9bdc3")
const MUTED := Color("#9d929d")
const HOT := Color("#ef634a")
const AMBER := Color("#ffc680")
const ICE := Color("#80e2fc")
const PAGE := Color("#131219")
const SURFACE := Color("#1c1b24")
const FIELD := Color("#22212b")
const EDGE := Color("#393642")
const ACTIVE := Color("#393039")
const TOGGLE_ON := Color("#36a9ff")
const DISPLAY_FONT := preload("res://art/fonts/BarlowCondensed-BoldItalic.ttf")
static var _body: Font
static var _check_theme: Theme

static func body_font() -> Font:
	if _body == null:
		if ResourceLoader.exists("res://art/fonts/InterfaceSC.ttf"):
			_body = load("res://art/fonts/InterfaceSC.ttf") as Font
			_body.fallbacks = [preload("res://ui/controls_font.ttf"), preload("res://ui/ai_labels_font.woff2"),
				preload("res://art/fonts/TrackLabelsSC.woff2"), preload("res://art/fonts/DrivingLabelsSC.woff2"),
				preload("res://ui/music_labels_font.woff2"), preload("res://ui/touch_labels_font.woff2"),
				preload("res://ui/drift_labels_font.woff2"), preload("res://ui/strait_labels_font.woff2"),
				preload("res://ui/coast_labels_font.woff2"), preload("res://ui/steering_labels_font.woff2")]
		else:
			var os_font := SystemFont.new()
			os_font.font_names = PackedStringArray(["PingFang SC", "Microsoft YaHei UI", "Microsoft YaHei", "Noto Sans CJK SC", "Arial Unicode MS"])
			_body = os_font
	return _body

static func label(content: String, size_px := 18, color := TEXT, display := false) -> Label:
	var item := Label.new()
	item.text = content
	item.add_theme_font_override("font", DISPLAY_FONT if display else body_font())
	item.add_theme_font_size_override("font_size", size_px)
	item.add_theme_color_override("font_color", color)
	item.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return item

static func flat(fill: Color, line := Color.TRANSPARENT, corner := 4) -> StyleBoxFlat:
	var item := StyleBoxFlat.new()
	item.bg_color = fill
	item.border_color = line
	item.set_border_width_all(1 if line.a > 0 else 0)
	item.set_corner_radius_all(corner)
	item.content_margin_left = 15
	item.content_margin_right = 15
	item.content_margin_top = 10
	item.content_margin_bottom = 10
	return item

static func button(content: String, main := false, height := 49) -> Button:
	var item := Button.new()
	item.text = content
	item.custom_minimum_size.y = height
	item.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	item.add_theme_font_override("font", body_font())
	item.add_theme_font_size_override("font_size", 19)
	item.add_theme_color_override("font_color", INK if main else TEXT)
	item.add_theme_color_override("font_hover_color", INK if main else Color.WHITE)
	item.add_theme_color_override("font_pressed_color", INK)
	item.add_theme_color_override("font_focus_color", INK if main else TEXT)
	item.add_theme_color_override("font_disabled_color", MUTED)
	item.add_theme_stylebox_override("normal", flat(HOT if main else FIELD, Color.TRANSPARENT if main else EDGE, 8))
	item.add_theme_stylebox_override("hover", flat(Color("#ff8968") if main else ACTIVE,
		Color.TRANSPARENT if main else Color("#645060"), 8))
	item.add_theme_stylebox_override("pressed", flat(AMBER, Color.TRANSPARENT, 8))
	item.add_theme_stylebox_override("disabled", flat(SURFACE, EDGE, 8))
	var focus := flat(Color.TRANSPARENT, AMBER, 8)
	focus.set_border_width_all(2)
	item.add_theme_stylebox_override("focus", focus)
	return item

static func tab(content: String, height := 40) -> Button:
	var item := button(content, false, height)
	item.add_theme_font_size_override("font_size", 16)
	item.add_theme_color_override("font_pressed_color", AMBER)
	item.add_theme_stylebox_override("normal", flat(Color.TRANSPARENT, Color.TRANSPARENT, 8))
	item.add_theme_stylebox_override("pressed", flat(ACTIVE, Color("#6d5157"), 8))
	return item

static func style_toggle(item: Button) -> void:
	item.toggle_mode = true
	item.add_theme_color_override("font_pressed_color", INK)
	item.add_theme_color_override("font_hover_pressed_color", INK)
	item.add_theme_color_override("icon_pressed_color", INK)
	item.add_theme_color_override("icon_hover_pressed_color", INK)
	item.add_theme_stylebox_override("pressed", flat(TOGGLE_ON, Color.TRANSPARENT, 8))
	item.add_theme_stylebox_override("hover_pressed", flat(TOGGLE_ON.lightened(0.15), Color.TRANSPARENT, 8))
	var focus := flat(Color.TRANSPARENT, TOGGLE_ON, 8)
	focus.set_border_width_all(2)
	item.add_theme_stylebox_override("focus", focus)

static func check_button() -> CheckButton:
	var item := CheckButton.new()
	item.theme = _toggle_theme()
	item.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	return item

static func _toggle_theme() -> Theme:
	if _check_theme == null:
		_check_theme = Theme.new()
		_check_theme.set_color("button_checked_color", "CheckButton", Color.WHITE)
		_check_theme.set_color("button_unchecked_color", "CheckButton", Color.WHITE)
		_check_theme.set_color("font_color", "CheckButton", TEXT)
		_check_theme.set_color("font_hover_color", "CheckButton", Color.WHITE)
		_check_theme.set_color("font_pressed_color", "CheckButton", TEXT)
		_check_theme.set_color("font_hover_pressed_color", "CheckButton", Color.WHITE)
		_check_theme.set_color("font_disabled_color", "CheckButton", MUTED)
		for on in [false, true]:
			for disabled in [false, true]:
				for mirrored in [false, true]:
					var key := ("checked" if on else "unchecked") + ("_disabled" if disabled else "")
					if mirrored:
						key += "_mirrored"
					_check_theme.set_icon(key, "CheckButton", _toggle_icon(on, disabled, mirrored))
	return _check_theme

static func _toggle_icon(on: bool, disabled: bool, mirrored: bool) -> Texture2D:
	var fill := TOGGLE_ON if on else Color("#575360")
	var knob := Color.WHITE if on else Color("#ddd9e1")
	if disabled:
		fill = Color("#345e7a") if on else EDGE
		knob = Color("#8e9caa") if on else Color("#797380")
	var right := on != mirrored
	var svg := '<svg xmlns="http://www.w3.org/2000/svg" width="36" height="20" viewBox="0 0 36 20">'
	svg += '<rect x="1" y="1" width="34" height="18" rx="9" fill="#%s"/>' % fill.to_html(false)
	svg += '<circle cx="%d" cy="10" r="7" fill="#%s"/></svg>' % [26 if right else 10, knob.to_html(false)]
	var image := Image.new()
	image.load_svg_from_string(svg)
	return ImageTexture.create_from_image(image)

static func surface(fill := SURFACE, inset := 14, edge := EDGE) -> PanelContainer:
	var panel := PanelContainer.new()
	var style := flat(fill, edge, 10)
	for side in [SIDE_LEFT, SIDE_TOP, SIDE_RIGHT, SIDE_BOTTOM]:
		style.set_content_margin(side, inset)
	panel.add_theme_stylebox_override("panel", style)
	return panel

static func picker(caption: String, width := 120, height := 40, font_size := 16) -> OptionButton:
	var item := OptionButton.new()
	item.accessibility_name = caption
	item.custom_minimum_size = Vector2(width, height)
	item.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	item.fit_to_longest_item = false
	item.clip_text = true
	item.add_theme_font_override("font", body_font())
	item.add_theme_font_size_override("font_size", font_size)
	item.add_theme_color_override("font_color", TEXT)
	item.add_theme_color_override("font_hover_color", TEXT)
	for key in ["normal", "hover", "pressed", "disabled"]:
		var style := flat(ACTIVE if key in ["hover", "pressed"] else FIELD, EDGE, 8)
		style.content_margin_top = 5
		style.content_margin_bottom = 5
		item.add_theme_stylebox_override(key, style)
	var focus := flat(Color.TRANSPARENT, AMBER, 8)
	focus.set_border_width_all(2)
	item.add_theme_stylebox_override("focus", focus)
	var popup := item.get_popup()
	popup.add_theme_font_override("font", body_font())
	popup.add_theme_font_size_override("font_size", font_size)
	popup.add_theme_stylebox_override("panel", flat(SURFACE, EDGE, 8))
	popup.add_theme_stylebox_override("hover", flat(ACTIVE, Color.TRANSPARENT, 6))
	return item

static func input_field(field: Control) -> void:
	field.add_theme_font_override("font", body_font())
	field.add_theme_font_size_override("font_size", 16)
	field.add_theme_color_override("font_color", TEXT)
	field.add_theme_color_override("font_placeholder_color", MUTED)
	field.add_theme_stylebox_override("normal", flat(FIELD, EDGE, 8))
	var focus := flat(Color.TRANSPARENT, AMBER, 8)
	focus.set_border_width_all(2)
	field.add_theme_stylebox_override("focus", focus)

static func flow(gap := 8) -> HFlowContainer:
	var row := HFlowContainer.new()
	row.add_theme_constant_override("h_separation", gap)
	row.add_theme_constant_override("v_separation", gap)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return row

static func disclosure(parent: Container, title: String) -> VBoxContainer:
	var toggle := tab("▸  " + title)
	toggle.alignment = HORIZONTAL_ALIGNMENT_LEFT
	style_toggle(toggle)
	parent.add_child(toggle)
	var content := box_vertical(8)
	parent.add_child(content)
	content.hide()
	toggle.toggled.connect(func(open: bool) -> void:
		content.visible = open
		toggle.text = ("▾  " if open else "▸  ") + title)
	return content

static func box_vertical(gap := 9) -> VBoxContainer:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", gap)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return v

static func box_horizontal(gap := 12) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", gap)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return row

static func space(parent: Container, amount := 1, horizontal := false, expand := false) -> void:
	var gap := Control.new()
	gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if horizontal:
		gap.custom_minimum_size.x = amount
		if expand:
			gap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	else:
		gap.custom_minimum_size.y = amount
		if expand:
			gap.size_flags_vertical = Control.SIZE_EXPAND_FILL
	parent.add_child(gap)

static func steering_slider(value: float, on_change: Callable) -> VBoxContainer:
	return percent_slider("转向灵敏度", value, on_change, DriverProfile.STEERING_MIN, DriverProfile.STEERING_MAX)

static func toggle(title: String, enabled: bool, on_change: Callable,
		height := 40, font_size := 19) -> CheckButton:
	var item := check_button()
	item.text = title
	item.button_pressed = enabled
	item.disabled = not on_change.is_valid()
	item.custom_minimum_size.y = height
	item.add_theme_font_override("font", body_font())
	item.add_theme_font_size_override("font_size", font_size)
	if not item.disabled:
		item.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		item.toggled.connect(on_change)
	return item

static func damage_toggle(enabled: bool, on_change: Callable) -> CheckButton:
	var toggle := check_button()
	toggle.text = "车身伤害" if on_change.is_valid() else "车身伤害（房主设置）"
	toggle.button_pressed = enabled
	toggle.disabled = not on_change.is_valid()
	toggle.custom_minimum_size.y = 40
	toggle.add_theme_font_override("font", body_font())
	toggle.add_theme_font_size_override("font_size", 19)
	if not toggle.disabled:
		toggle.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		toggle.toggled.connect(on_change)
	return toggle

static func percent_slider(title: String, value: float, on_change: Callable,
		minimum := 0.0, maximum := 1.0) -> VBoxContainer:
	var box := box_vertical(4)
	var heading := box_horizontal()
	heading.add_child(label(title, 19))
	space(heading, 1, true, true)
	var percentage := label("%d%%" % roundi(value * 100.0), 18, AMBER)
	heading.add_child(percentage)
	box.add_child(heading)

	var slider := HSlider.new()
	slider.accessibility_name = title
	slider.min_value = minimum
	slider.max_value = maximum
	slider.step = 0.05
	slider.value = value
	slider.custom_minimum_size.y = 26
	slider.value_changed.connect(func(next: float) -> void:
		percentage.text = "%d%%" % roundi(next * 100.0)
		on_change.call(next)
	)
	box.add_child(slider)
	return box

static func line(parent: Container, color := EDGE) -> void:
	var stripe := ColorRect.new()
	stripe.color = color
	stripe.custom_minimum_size = Vector2(1, 1)
	stripe.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(stripe)

static func anchors(node: Control, rect: Rect2, edges: Vector4 = Vector4.ZERO) -> void:
	node.anchor_left = rect.position.x
	node.anchor_top = rect.position.y
	node.anchor_right = rect.end.x
	node.anchor_bottom = rect.end.y
	node.offset_left = edges.x
	node.offset_top = edges.y
	node.offset_right = edges.z
	node.offset_bottom = edges.w

static func fit_android_safe_area(node: Control) -> void:
	node.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	if not OS.has_feature("android"):
		return
	var safe_area := Rect2(DisplayServer.get_display_safe_area())
	var viewport := node.get_viewport()
	var visible_area := viewport.get_visible_rect()
	var safe_view := (viewport.get_screen_transform().affine_inverse() * safe_area).intersection(visible_area)
	if not safe_view.has_area():
		return
	node.offset_left = safe_view.position.x - visible_area.position.x
	node.offset_top = safe_view.position.y - visible_area.position.y
	node.offset_right = safe_view.end.x - visible_area.end.x
	node.offset_bottom = safe_view.end.y - visible_area.end.y

static func shade(parent: Control, direction := 0) -> void:
	var rect := ColorRect.new()
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rect.color = Color.WHITE
	parent.add_child(rect)
	rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var fade := ShaderMaterial.new()
	fade.shader = preload("res://ui/shade.gdshader")
	fade.set_shader_parameter("direction", direction)
	rect.material = fade

static func card(parent: Control, rect: Rect2, offsets: Vector4, alpha := 0.87, margin := 15) -> VBoxContainer:
	var panel := PanelContainer.new()
	var tint := SURFACE
	tint.a = alpha
	var style := flat(tint, EDGE, 12)
	for side in [SIDE_LEFT, SIDE_TOP, SIDE_RIGHT, SIDE_BOTTOM]:
		style.set_content_margin(side, 0)
	panel.add_theme_stylebox_override("panel", style)
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var padding := MarginContainer.new()
	for side in ["top", "bottom", "left", "right"]:
		padding.add_theme_constant_override("margin_" + side, margin)
	padding.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var content := box_vertical()
	parent.add_child(panel)
	panel.add_child(padding)
	padding.add_child(content)
	anchors(panel, rect, offsets)
	return content

static func clock_label(seconds: float) -> String:
	var hundredths := floori(seconds * 100)
	return "%02d:%02d.%02d" % [hundredths / 6000, (hundredths / 100) % 60, hundredths % 100]

## Godot's get_datetime_dict_from_unix_time returns UTC; add the system's
## current UTC bias so record timestamps match the player's local clock.
static func local_datetime_from_unix(unix_seconds: int) -> Dictionary:
	var bias := int(Time.get_time_zone_from_system().get("bias", 0))
	return Time.get_datetime_dict_from_unix_time(unix_seconds + bias * 60)
