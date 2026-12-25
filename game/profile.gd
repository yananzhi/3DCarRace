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
const KEYBOARD_STEER_NAME_MAX := 24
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
var keyboard_steer_profiles: Array[Dictionary] = []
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
	keyboard_steer_profiles = _normalize_keyboard_steer_profiles(
		config.get_value("keyboard_steering", "profiles", []))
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
	config.set_value("keyboard_steering", "profiles", keyboard_steer_profiles)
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

static func normalize_keyboard_steer_name(value: String) -> String:
	var name := value.replace("\r", " ").replace("\n", " ").replace("\t", " ").strip_edges()
	return name.left(KEYBOARD_STEER_NAME_MAX).strip_edges()

static func keyboard_steer_curves_match(a: PackedFloat64Array, b: PackedFloat64Array,
		tolerance := 0.005) -> bool:
	if a.size() != b.size():
		return false
	for i in a.size():
		if absf(a[i] - b[i]) > tolerance:
			return false
	return true

static func keyboard_steer_curve_from_data(raw: Variant) -> PackedFloat64Array:
	var values := PackedFloat64Array()
	if raw is PackedFloat64Array:
		values = raw
	elif raw is Array:
		var items: Array = raw
		if items.size() != KEYBOARD_STEER_POINTS:
			return PackedFloat64Array()
		values.resize(items.size())
		for i in items.size():
			var item: Variant = items[i]
			var item_type := typeof(item)
			if item_type != TYPE_INT and item_type != TYPE_FLOAT:
				return PackedFloat64Array()
			values[i] = float(item)
	else:
		return PackedFloat64Array()
	if values.size() != KEYBOARD_STEER_POINTS:
		return PackedFloat64Array()
	for value in values:
		if not is_finite(value):
			return PackedFloat64Array()
	return _normalize_keyboard_steer_curve(values)

func keyboard_steer_profile_index(name: String) -> int:
	return _profile_index_in(keyboard_steer_profiles, name)

func keyboard_steer_profile(name: String) -> Dictionary:
	var index := _profile_index_in(keyboard_steer_profiles, name)
	return keyboard_steer_profiles[index] if index >= 0 else {}

func unique_keyboard_steer_name(base: String) -> String:
	return _unique_keyboard_steer_name(base, keyboard_steer_profiles)

func save_keyboard_steer_profile(name: String, overwrite := false) -> Dictionary:
	var normalized := normalize_keyboard_steer_name(name)
	if normalized.is_empty():
		return {"ok": false, "reason": "empty_name", "name": ""}
	var index := _profile_index_in(keyboard_steer_profiles, normalized)
	if index >= 0:
		var existing_name := str(keyboard_steer_profiles[index]["name"])
		if not overwrite:
			return {"ok": false, "reason": "duplicate", "name": existing_name,
				"suggested": _unique_keyboard_steer_name(existing_name, keyboard_steer_profiles)}
		keyboard_steer_profiles[index]["curve"] = keyboard_steer_curve.duplicate()
		save_local()
		return {"ok": true, "name": existing_name, "replaced": true}
	keyboard_steer_profiles.append({"name": normalized, "curve": keyboard_steer_curve.duplicate()})
	save_local()
	return {"ok": true, "name": normalized, "replaced": false}

func rename_keyboard_steer_profile(old_name: String, new_name: String) -> Dictionary:
	var index := _profile_index_in(keyboard_steer_profiles, old_name)
	if index < 0:
		return {"ok": false, "reason": "missing"}
	var normalized := normalize_keyboard_steer_name(new_name)
	if normalized.is_empty():
		return {"ok": false, "reason": "empty_name"}
	var existing := _profile_index_in(keyboard_steer_profiles, normalized)
	if existing >= 0 and existing != index:
		return {"ok": false, "reason": "duplicate", "name": normalized}
	var old_stored := str(keyboard_steer_profiles[index]["name"])
	if old_stored == normalized:
		return {"ok": true, "name": normalized, "changed": false}
	keyboard_steer_profiles[index]["name"] = normalized
	save_local()
	return {"ok": true, "name": normalized, "changed": true}

func delete_keyboard_steer_profile(name: String) -> bool:
	var index := _profile_index_in(keyboard_steer_profiles, name)
	if index < 0:
		return false
	keyboard_steer_profiles.remove_at(index)
	save_local()
	return true

func apply_keyboard_steer_profile(name: String) -> bool:
	var index := _profile_index_in(keyboard_steer_profiles, name)
	if index < 0:
		return false
	keyboard_steer_curve = (keyboard_steer_profiles[index]["curve"] as PackedFloat64Array).duplicate()
	save_local()
	return true

func import_keyboard_steer_profiles(entries: Array, overwrite := false) -> Dictionary:
	var added := 0
	var replaced := 0
	var renamed := 0
	var names: Array[String] = []
	for raw in entries:
		if not raw is Dictionary:
			continue
		var item: Dictionary = raw
		var raw_name: Variant = item.get("name", null)
		if not raw_name is String:
			continue
		var name := normalize_keyboard_steer_name(str(raw_name))
		var curve := keyboard_steer_curve_from_data(item.get("curve", null))
		if name.is_empty() or curve.is_empty():
			continue
		var index := _profile_index_in(keyboard_steer_profiles, name)
		if index >= 0:
			if overwrite:
				keyboard_steer_profiles[index]["curve"] = curve
				names.append(str(keyboard_steer_profiles[index]["name"]))
				replaced += 1
				continue
			name = _unique_keyboard_steer_name(name, keyboard_steer_profiles)
			renamed += 1
		keyboard_steer_profiles.append({"name": name, "curve": curve})
		names.append(name)
		added += 1
	if added + replaced > 0:
		save_local()
	return {"ok": added + replaced > 0, "added": added, "replaced": replaced,
		"renamed": renamed, "names": names}

static func _profile_index_in(profiles: Array[Dictionary], name: String) -> int:
	var key := normalize_keyboard_steer_name(name).to_lower()
	if key.is_empty():
		return -1
	for i in profiles.size():
		if str(profiles[i].get("name", "")).to_lower() == key:
			return i
	return -1

static func _unique_keyboard_steer_name(base: String, profiles: Array[Dictionary]) -> String:
	var name := normalize_keyboard_steer_name(base)
	if name.is_empty():
		name = "未命名配置"
	if _profile_index_in(profiles, name) < 0:
		return name
	for suffix in range(2, 100000):
		var tail := " (%d)" % suffix
		var candidate := name.left(maxi(1, KEYBOARD_STEER_NAME_MAX - tail.length())) + tail
		if _profile_index_in(profiles, candidate) < 0:
			return candidate
	return name

static func _normalize_keyboard_steer_profiles(saved: Variant) -> Array[Dictionary]:
	var profiles: Array[Dictionary] = []
	if not saved is Array:
		return profiles
	for raw in (saved as Array):
		if not raw is Dictionary:
			continue
		var item: Dictionary = raw
		var raw_name: Variant = item.get("name", null)
		if not raw_name is String:
			continue
		var name := normalize_keyboard_steer_name(str(raw_name))
		var curve := keyboard_steer_curve_from_data(item.get("curve", null))
		if name.is_empty() or curve.is_empty():
			continue
		if _profile_index_in(profiles, name) >= 0:
			name = _unique_keyboard_steer_name(name, profiles)
		profiles.append({"name": name, "curve": curve})
	return profiles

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
	var lap_ms := roundi(time * 1000.0) if is_finite(time) else 0
	var best_ms := roundi(best * 1000.0) if best > 0.0 else 0
	if lap_ms > 0 and (best_ms == 0 or lap_ms < best_ms):
		laps[_lap_key(track_id, car)] = float(lap_ms) / 1000.0
		save_local()

func reconcile_laps(store: ReplayStore) -> void:
	if store == null:
		return
	for lap in store.laps():
		if str(lap.get("status", "")) != "complete":
			continue
		var lap_us := int(lap.get("official_us", 0))
		if lap_us <= 0:
			continue
		var rec := store.recording(str(lap.get("recording_id", "")))
		if str(rec.get("mode", "")) != "practice_lap" or not bool(rec.get("driver_is_local", false)) or str(rec.get("origin", "")) != "local":
			continue
		var track := TrackCatalog.find_track(str(rec.get("track_id", "")))
		if track == null or int(rec.get("layout_revision", 1)) != track.layout_revision:
			continue
		var car := str(rec.get("car_id", ""))
		if CarCatalog.has_car(car):
			record_lap(track.record_id(), car, float(lap_us) / 1000000.0)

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
