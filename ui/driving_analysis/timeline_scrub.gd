class_name TimelineScrub
extends Control
## Player-style timeline with draggable A/B handles (spec §1: drag preview,
## touch targets >=44dp hits, keyboard arrows step one physics tick, Shift
## steps 1s). Emits scrubbed on release so queries run once per edit.

signal playhead_changed(us: int)
signal edited  # A or B moved (query should rerun)
signal drag_started(kind: String)
signal point_previewed(kind: String, us: int)

var range_min_us := 0
var range_max_us := 1000000
var playhead_us := 0
var a_us := 0
var b_us := 0
var has_a := false
var has_b := false

var _drag_kind := ""  # playhead | a | b
var _hover_kind := ""
var _touch_index := -1  # >= 0 while a touch gesture owns the drag

func _init() -> void:
	focus_mode = Control.FOCUS_ALL
	custom_minimum_size.y = 56

func _frac_to_us(f: float) -> int:
	return int(round(lerpf(float(range_min_us), float(range_max_us), clampf(f, 0.0, 1.0))))

func _us_to_frac(us: int) -> float:
	var span := float(range_max_us - range_min_us)
	return clampf(float(us - range_min_us) / span, 0.0, 1.0) if span > 0.0 else 0.0

func _track_rect() -> Rect2:
	return Rect2(16, size.y * 0.5 - 4, maxf(size.x - 32, 10), 8)

func _handle_x(us: int) -> float:
	var r := _track_rect()
	return r.position.x + _us_to_frac(us) * r.size.x

func _hit_kind(pos: Vector2) -> String:
	var best := ""
	var best_d := 26.0
	if has_a and absf(pos.x - _handle_x(a_us)) < best_d:
		best = "a"
		best_d = absf(pos.x - _handle_x(a_us))
	if has_b and absf(pos.x - _handle_x(b_us)) < best_d:
		best = "b"
		best_d = absf(pos.x - _handle_x(b_us))
	if absf(pos.x - _handle_x(playhead_us)) < best_d:
		best = "playhead"
	return best

func _draw() -> void:
	var r := _track_rect()
	draw_rect(r, Color("#3a3340"), true)
	if has_a and has_b:
		var lo := minf(_handle_x(a_us), _handle_x(b_us))
		var hi := maxf(_handle_x(a_us), _handle_x(b_us))
		draw_rect(Rect2(lo, r.position.y, hi - lo, r.size.y), RaceUI.AMBER, true)
	# Playhead first: the A/B handles are drawn on top so their letter stays
	# readable when a handle and the playhead share the same time.
	var px := _handle_x(playhead_us)
	draw_line(Vector2(px, 6), Vector2(px, size.y - 6), RaceUI.TEXT, 2.5, true)
	draw_circle(Vector2(px, size.y * 0.5), 7.0, RaceUI.TEXT)
	var order := ["b", "a"]
	if _drag_kind == "b":
		order = ["a", "b"]
	for kind in order:
		if kind == "a":
			_draw_handle(a_us, RaceUI.AMBER, "A", has_a)
		else:
			_draw_handle(b_us, RaceUI.ICE, "B", has_b)

func _draw_handle(us: int, color: Color, label: String, active: bool) -> void:
	if not active:
		return
	var x := _handle_x(us)
	var y := size.y * 0.5
	draw_circle(Vector2(x, y), 13.0, RaceUI.INK)
	draw_circle(Vector2(x, y), 11.0, color)
	draw_string(RaceUI.body_font(), Vector2(x - 4, y + 5), label,
		HORIZONTAL_ALIGNMENT_LEFT, -1, 16, RaceUI.INK)

func _is_emulated_mouse(event: InputEvent) -> bool:
	# Touches also produce emulated mouse events (device -1); screen touches
	# drive touch drags, so the copies are skipped to avoid double edits.
	return event is InputEventMouse and (event as InputEventMouse).device < 0

func cancel_drag() -> void:
	_drag_kind = ""
	_touch_index = -1

func _begin_drag(pos: Vector2) -> void:
	_drag_kind = _hit_kind(pos)
	if _drag_kind.is_empty():
		_drag_kind = "playhead"
	drag_started.emit(_drag_kind)
	_apply_drag(pos)

func _finish_drag() -> void:
	var kind := _drag_kind
	_drag_kind = ""
	_touch_index = -1
	if kind in ["a", "b"]:
		edited.emit()

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_WM_WINDOW_FOCUS_OUT:
		cancel_drag()
	elif what == NOTIFICATION_VISIBILITY_CHANGED and not is_visible_in_tree():
		cancel_drag()

func _gui_input(event: InputEvent) -> void:
	if _is_emulated_mouse(event):
		return
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				if _drag_kind != "":
					return
				_touch_index = -1
				_begin_drag(mb.position)
				accept_event()
			elif _drag_kind != "" and _touch_index == -1:
				_finish_drag()
				accept_event()
	elif event is InputEventMouseMotion:
		if _drag_kind != "" and _touch_index == -1:
			_apply_drag((event as InputEventMouseMotion).position)
			accept_event()
	elif event is InputEventScreenTouch:
		var st := event as InputEventScreenTouch
		if st.pressed:
			if _drag_kind != "":
				return  # a second finger must not steal the active drag
			_touch_index = st.index
			_begin_drag(st.position)
			accept_event()
		elif _drag_kind != "" and st.index == _touch_index:
			_finish_drag()
			accept_event()
	elif event is InputEventScreenDrag:
		var sd := event as InputEventScreenDrag
		if _drag_kind != "" and sd.index == _touch_index:
			_apply_drag(sd.position)
			accept_event()
	elif event is InputEventKey and event.pressed and not event.echo:
		var code := RaceKeyBindings.event_code(event)
		var step := 1000000 if (event.shift_pressed) else 16667
		var handled := true
		match code:
			KEY_A:
				_set_point("a", playhead_us)
				edited.emit()
			KEY_B:
				_set_point("b", playhead_us)
				edited.emit()
			KEY_LEFT:
				_nudge_playhead(-step)
			KEY_RIGHT:
				_nudge_playhead(step)
			_:
				handled = false
		if handled:
			accept_event()

func _apply_drag(pos: Vector2) -> void:
	var r := _track_rect()
	var f := clampf((pos.x - r.position.x) / r.size.x, 0.0, 1.0)
	var us := _frac_to_us(f)
	_set_point(_drag_kind, us)

func _set_point(kind: String, us: int) -> void:
	us = clampi(us, range_min_us, range_max_us)
	match kind:
		"a":
			a_us = us
			has_a = true
			# Dragging an A/B handle also previews that moment on the map.
			playhead_us = us
			point_previewed.emit("a", us)
			playhead_changed.emit(us)
		"b":
			b_us = us
			has_b = true
			playhead_us = us
			point_previewed.emit("b", us)
			playhead_changed.emit(us)
		"playhead":
			playhead_us = us
			playhead_changed.emit(us)
	queue_redraw()

func preview_set_point(kind: String, us: int) -> void:
	# Map-side gate drags update the matching handle/playhead without owning
	# the timeline's pointer gesture.
	if kind != "a" and kind != "b":
		return
	_set_point(kind, us)

func _nudge_playhead(delta: int) -> void:
	playhead_us = clampi(playhead_us + delta, range_min_us, range_max_us)
	playhead_changed.emit(playhead_us)
	queue_redraw()

func sync_from_values() -> void:
	queue_redraw()
