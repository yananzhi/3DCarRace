class_name DriverProfile
extends RefCounted

const PATH := "user://driver.cfg"
const MUSIC_VOLUME_DEFAULT := 0.65
const STEERING_MIN := 0.40
const STEERING_MAX := 1.0
const STEERING_DEFAULT := 0.65

var car_id := "luce_spider"
var paints: Dictionary = {}
var practice_track_id := TrackCatalog.DEFAULT_ID
var volume := 0.72
var music_enabled := true
var body_damage := true
var music_volume := MUSIC_VOLUME_DEFAULT
var steering_sensitivity := STEERING_DEFAULT
var quality := 0
var fullscreen := false
var laps: Dictionary = {}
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
	music_volume = _clamp_music_volume(float(config.get_value("settings", "music_volume", MUSIC_VOLUME_DEFAULT)))
	steering_sensitivity = _clamp_steering(float(config.get_value("settings", "steering", STEERING_DEFAULT)))
	quality = clampi(int(config.get_value("settings", "quality", quality)), 0, 1)
	fullscreen = bool(config.get_value("settings", "fullscreen", fullscreen))
	laps = config.get_value("records", "laps", {})
	keys.load_config(config)

func save_local() -> void:
	var config := ConfigFile.new()
	config.set_value("garage", "car", car_id)
	config.set_value("garage", "paints", paints)
	config.set_value("practice", "track", practice_track_id)
	config.set_value("settings", "volume", volume)
	config.set_value("settings", "music_enabled", music_enabled)
	config.set_value("settings", "body_damage", body_damage)
	config.set_value("settings", "music_volume", music_volume)
	config.set_value("settings", "steering", steering_sensitivity)
	config.set_value("settings", "quality", quality)
	config.set_value("settings", "fullscreen", fullscreen)
	config.set_value("records", "laps", laps)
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

static func _clamp_steering(value: float) -> float:
	return clampf(value, STEERING_MIN, STEERING_MAX) if is_finite(value) else STEERING_DEFAULT

func set_steering_sensitivity(value: float) -> void:
	steering_sensitivity = _clamp_steering(value)
	save_local()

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

static func _lap_key(track_id: String, car: String) -> String:
	# Old profiles stored records for Twilight Ridge under the car id alone.
	return car if track_id == TrackCatalog.DEFAULT_ID else "%s/%s" % [track_id, car]
