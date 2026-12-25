class_name DriverProfile
extends RefCounted

const PATH := "user://driver.cfg"
const ChallengeScore := preload("res://game/challenge/challenge_score.gd")
const MUSIC_VOLUME_DEFAULT := 0.65
const STEERING_MIN := 0.40
const STEERING_MAX := 1.0
const STEERING_DEFAULT := 0.65
const KEYBOARD_STEER_INTERVAL := 0.02
const KEYBOARD_STEER_POINTS_PER_TENTH := 5
const LEGACY_KEYBOARD_STEER_POINTS := 11
const KEYBOARD_STEER_POINTS := LEGACY_KEYBOARD_STEER_POINTS * KEYBOARD_STEER_POINTS_PER_TENTH
# Preset values are anchored every 0.1 seconds.
const KEYBOARD_STEER_PRESETS := [
	[15, 35, 65, 100],
	[30, 100],
	[45, 100],
]

var car_id := "luce_spider"
var paints: Dictionary = {}
var practice_track_id := TrackCatalog.DEFAULT_ID
var volume := 0.72
var music_enabled := true
var body_damage := true
var show_lap_rank := true
var music_volume := MUSIC_VOLUME_DEFAULT
var steering_sensitivity := STEERING_DEFAULT
var keyboard_steer_curve := keyboard_steer_preset(1)
var quality := 0
var fullscreen := false
var laps: Dictionary = {}
var challenges: Dictionary = {}
var keys := RaceKeyBindings.new()

func load_local() -> void:
	var config := ConfigFile.new()
	if config.load(PATH) != OK:
		return
	car_id = str(config.get_value("garage", "car", car_id))
	paints.clear()
	var saved_paints: Variant = config.get_value("garage", "paints", {})
	if saved_paints is Dictionary:
		for model in CarCatalog.CARS:
			var paint_id := str(saved_paints.get(model.id, CarCatalog.FACTORY_PAINT))
			if CarCatalog.has_paint(paint_id) and paint_id != CarCatalog.FACTORY_PAINT:
				paints[model.id] = paint_id
	practice_track_id = TrackCatalog.get_track(str(config.get_value("practice", "track", practice_track_id))).id
	volume = clampf(float(config.get_value("settings", "volume", volume)), 0, 1)
	music_enabled = bool(config.get_value("settings", "music_enabled", true))
	body_damage = bool(config.get_value("settings", "body_damage", true))
	show_lap_rank = bool(config.get_value("settings", "show_lap_rank", true))
	music_volume = _clamp_music_volume(float(config.get_value("settings", "music_volume", MUSIC_VOLUME_DEFAULT)))
	steering_sensitivity = _clamp_steering(float(config.get_value("settings", "steering", STEERING_DEFAULT)))
	var saved_curve: Variant = config.get_value("settings", "keyboard_steer_curve", null)
	if saved_curve is PackedFloat64Array and not saved_curve.is_empty():
		keyboard_steer_curve = _normalize_keyboard_steer_curve(saved_curve)
	elif saved_curve is PackedInt32Array and not saved_curve.is_empty():
		keyboard_steer_curve = _expand_legacy_keyboard_steer_curve(PackedFloat64Array(Array(saved_curve)))
	else:
		keyboard_steer_curve = _legacy_keyboard_steer_curve(steering_sensitivity)
	quality = clampi(int(config.get_value("settings", "quality", quality)), 0, 1)
	fullscreen = bool(config.get_value("settings", "fullscreen", fullscreen))
	laps = config.get_value("records", "laps", {})
	var saved_challenges: Variant = config.get_value("records", "challenges", {})
	challenges = saved_challenges if saved_challenges is Dictionary else {}
	keys.load_config(config)

func save_local() -> void:
	var config := ConfigFile.new()
	config.set_value("garage", "car", car_id)
	config.set_value("garage", "paints", paints)
	config.set_value("practice", "track", practice_track_id)
	config.set_value("settings", "volume", volume)
	config.set_value("settings", "music_enabled", music_enabled)
	config.set_value("settings", "body_damage", body_damage)
	config.set_value("settings", "show_lap_rank", show_lap_rank)
	config.set_value("settings", "music_volume", music_volume)
	config.set_value("settings", "steering", steering_sensitivity)
	config.set_value("settings", "keyboard_steer_curve", keyboard_steer_curve)
	config.set_value("settings", "quality", quality)
	config.set_value("settings", "fullscreen", fullscreen)
	config.set_value("records", "laps", laps)
	config.set_value("records", "challenges", challenges)
	keys.write_config(config)
	config.save(PATH)

static func _clamp_music_volume(value: float) -> float:
	return clampf(value, 0.0, 1.0) if is_finite(value) else MUSIC_VOLUME_DEFAULT

func set_music_volume(value: float) -> void:
	music_volume = _clamp_music_volume(value)
	save_local()

func set_body_damage(enabled: bool) -> void:
	body_damage = enabled
	save_local()

func set_show_lap_rank(enabled: bool) -> void:
	if show_lap_rank == enabled:
		return
	show_lap_rank = enabled
	save_local()

static func _clamp_steering(value: float) -> float:
	return clampf(value, STEERING_MIN, STEERING_MAX) if is_finite(value) else STEERING_DEFAULT

func set_steering_sensitivity(value: float) -> void:
	steering_sensitivity = _clamp_steering(value)
	save_local()

static func keyboard_steer_preset(index: int) -> PackedFloat64Array:
	return _expand_legacy_keyboard_steer_curve(PackedFloat64Array(KEYBOARD_STEER_PRESETS[index]))

func use_keyboard_steer_preset(index: int) -> void:
	keyboard_steer_curve = keyboard_steer_preset(index)
	save_local()

func set_keyboard_steer_point(index: int, percent: float) -> void:
	if index < 0 or index >= KEYBOARD_STEER_POINTS - 1:
		return
	var value := clampf(percent, 0.0, 100.0)
	# Preserve a nondecreasing curve when a handle crosses neighboring values.
	for i in index:
		keyboard_steer_curve[i] = minf(keyboard_steer_curve[i], value)
	keyboard_steer_curve[index] = value
	for i in range(index + 1, KEYBOARD_STEER_POINTS - 1):
		keyboard_steer_curve[i] = maxf(keyboard_steer_curve[i], value)

func keyboard_steer_full_time() -> float:
	return (keyboard_steer_curve.find(100.0) + 1) * KEYBOARD_STEER_INTERVAL

func keyboard_steer_at(seconds: float) -> float:
	return _sample_keyboard_steer_curve(keyboard_steer_curve, seconds / KEYBOARD_STEER_INTERVAL) * 0.01

static func _sample_keyboard_steer_curve(curve: PackedFloat64Array, position: float) -> float:
	var point := clampf(position, 0.0, curve.size())
	var index := mini(floori(point), curve.size() - 1)
	var previous := curve[index - 1] if index > 0 else 0.0
	return lerpf(previous, curve[index], point - index)

static func _normalize_keyboard_steer_curve(values: PackedFloat64Array,
		count := KEYBOARD_STEER_POINTS) -> PackedFloat64Array:
	var curve := PackedFloat64Array()
	curve.resize(count)
	var previous := 0.0
	for i in count - 1:
		var next := values[i] if i < values.size() else 100.0
		if is_finite(next):
			previous = clampf(next, previous, 100.0)
		curve[i] = previous
	curve[-1] = 100.0
	return curve

static func _expand_legacy_keyboard_steer_curve(values: PackedFloat64Array) -> PackedFloat64Array:
	var anchors := _normalize_keyboard_steer_curve(values, LEGACY_KEYBOARD_STEER_POINTS)
	var curve := PackedFloat64Array()
	curve.resize(KEYBOARD_STEER_POINTS)
	for i in curve.size():
		curve[i] = _sample_keyboard_steer_curve(anchors, float(i + 1) / KEYBOARD_STEER_POINTS_PER_TENTH)
	return curve

static func _legacy_keyboard_steer_curve(sensitivity: float) -> PackedFloat64Array:
	# Sample the previous keyboard ramp for profiles with a saved sensitivity slider.
	var interval := KEYBOARD_STEER_INTERVAL * KEYBOARD_STEER_POINTS_PER_TENTH
	var full_time := 0.216 / (1.0 + sensitivity - STEERING_DEFAULT)
	var full_point := roundi(full_time / interval)
	var curve := PackedFloat64Array()
	for i in range(1, full_point):
		var progress := i * interval / full_time
		curve.append(roundi(100.0 * progress * lerpf(0.35, 1.0, progress)))
	return _expand_legacy_keyboard_steer_curve(curve)

func paint_for(model: String) -> String:
	return paints.get(model, CarCatalog.FACTORY_PAINT)

func set_paint(model: String, paint: String) -> void:
	if not CarCatalog.has_car(model) or not CarCatalog.has_paint(paint):
		return
	if paint == CarCatalog.FACTORY_PAINT:
		paints.erase(model)
	else:
		paints[model] = paint
	save_local()

func best_lap(track_id: String, car: String) -> float:
	return float(laps.get(_lap_key(track_id, car), 0.0))

func record_lap(track_id: String, car: String, time: float) -> void:
	var best := best_lap(track_id, car)
	if time > 0.0 and (best == 0.0 or time < best):
		laps[_lap_key(track_id, car)] = time
		save_local()

func challenge_history(course: TrackSpec) -> Dictionary:
	return challenges.get(ChallengeScore.history_key(course), {})

func record_challenge(course: TrackSpec, result: Dictionary) -> bool:
	var key := ChallengeScore.history_key(course)
	var history: Dictionary = challenges.get(key, {})
	var best: Dictionary = history.get("best", {})
	var new_best := ChallengeScore.better(result, best)
	history["recent"] = result.duplicate()
	if new_best:
		history["best"] = result.duplicate()
	challenges[key] = history
	save_local()
	return new_best

static func _lap_key(track_id: String, car: String) -> String:
	# Old profiles stored records for Twilight Ridge under the car id alone.
	return car if track_id == TrackCatalog.DEFAULT_ID else "%s/%s" % [track_id, car]
