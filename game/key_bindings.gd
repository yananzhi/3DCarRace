class_name RaceKeyBindings
extends RefCounted

enum Action { THROTTLE, REVERSE, LEFT, RIGHT, BRAKE, HANDBRAKE, BOOST, LIGHTS, RESET, PAUSE, CAMERA, SELF_DESTRUCT, WINGS, GRIP }

const NAMES := ["throttle", "reverse", "left", "right", "brake", "handbrake", "boost", "lights", "reset", "pause", "camera", "self_destruct", "wings", "grip"]
const LABELS := ["加速", "减速 / 倒车", "左转", "右转", "刹车", "手刹漂移", "氮气 / 喷气", "车灯", "回检查点", "比赛菜单", "切换视角", "主动自毁（双击）", "展翼 / 收翼", "吸附 / 空气制动"]
const DEFAULTS: Array[Vector2i] = [
	Vector2i(KEY_W, KEY_UP), Vector2i(KEY_S, KEY_DOWN), Vector2i(KEY_A, KEY_LEFT),
	Vector2i(KEY_D, KEY_RIGHT), Vector2i(KEY_K, 0), Vector2i(KEY_SHIFT, 0),
	Vector2i(KEY_SPACE, 0), Vector2i(KEY_L, 0), Vector2i(KEY_R, 0), Vector2i(KEY_ESCAPE, 0),
	Vector2i(KEY_C, 0), Vector2i(KEY_T, 0),
	Vector2i(KEY_F, 0), Vector2i(KEY_G, 0),
]

var _keys: Array[Vector2i] = DEFAULTS.duplicate()

func load_config(config: ConfigFile) -> void:
	restore_defaults()
	var loaded: Array[Vector2i] = []
	var seen := {}
	for action in NAMES.size():
		var fallback := DEFAULTS[action]
		if action >= Action.CAMERA and seen.has(fallback.x) and not config.has_section_key("keys", NAMES[action]):
			# Keep older profiles' custom bindings when adding a new action.
			var alternate := KEY_V if action == Action.CAMERA else KEY_Y
			for code: int in [alternate] + range(KEY_A, KEY_Z + 1):
				if not seen.has(code):
					fallback.x = code
					break
		var value: Variant = config.get_value("keys", NAMES[action], fallback)
		if not value is Vector2i or value == Vector2i.ZERO:
			return
		for code: int in [value.x, value.y]:
			if code == 0:
				continue
			if not is_key(code) or seen.has(code):
				return
			seen[code] = true
		loaded.append(value)
	_keys = loaded

func write_config(config: ConfigFile) -> void:
	for action in NAMES.size():
		config.set_value("keys", NAMES[action], _keys[action])

func restore_defaults() -> void:
	_keys = DEFAULTS.duplicate()

func key_at(action: int, slot: int) -> int:
	return _keys[action][slot]

func bound_action(code: int) -> int:
	if code > 0:
		for action in NAMES.size():
			if _keys[action].x == code or _keys[action].y == code:
				return action
	return -1

func assign(action: int, slot: int, code: int) -> bool:
	if not is_key(code):
		return false
	var previous := key_at(action, slot)
	if previous == code:
		return true
	var other_action := bound_action(code)
	if other_action >= 0:
		var other_slot := 0 if key_at(other_action, 0) == code else 1
		if previous == 0 and other_action != action and key_at(other_action, 1 - other_slot) == 0:
			return false
		_set_key(other_action, other_slot, previous)
	_set_key(action, slot, code)
	return true

func can_clear(action: int, slot: int) -> bool:
	return key_at(action, slot) > 0 and key_at(action, 1 - slot) > 0

func clear_key(action: int, slot: int) -> bool:
	if not can_clear(action, slot):
		return false
	_set_key(action, slot, 0)
	return true

func _set_key(action: int, slot: int, code: int) -> void:
	var slot_pair := _keys[action]
	slot_pair[slot] = code
	_keys[action] = slot_pair

func matches(action: int, code: int) -> bool:
	return code > 0 and (_keys[action].x == code or _keys[action].y == code)

func held(action: int) -> bool:
	var slot_pair := _keys[action]
	return (slot_pair.x > 0 and Input.is_physical_key_pressed(slot_pair.x)) \
		or (slot_pair.y > 0 and Input.is_physical_key_pressed(slot_pair.y))

func main_label(action: int) -> String:
	var slot_pair := _keys[action]
	return key_label(slot_pair.x if slot_pair.x > 0 else slot_pair.y)

static func is_key(code: int) -> bool:
	return code > 0 and code != KEY_UNKNOWN and not OS.get_keycode_string(code).is_empty()

static func event_code(event: InputEventKey) -> int:
	return event.physical_keycode if event.physical_keycode > 0 else event.keycode

static func key_label(code: int) -> String:
	match code:
		0: return "未设置"
		KEY_LEFT: return "←"
		KEY_RIGHT: return "→"
		KEY_UP: return "↑"
		KEY_DOWN: return "↓"
		KEY_ESCAPE: return "Esc"
	var display := code
	if DisplayServer.get_name() != "headless":
		var localized := DisplayServer.keyboard_get_keycode_from_physical(code)
		if is_key(localized):
			display = localized
	return OS.get_keycode_string(display)
