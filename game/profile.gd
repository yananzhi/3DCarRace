class_name DriverProfile
extends RefCounted

const PATH := "user://driver.cfg"
const STEERING_MIN := 0.40
const STEERING_MAX := 1.0
const STEERING_DEFAULT := 0.65

var car_id := "luce_spider"
var volume := 0.72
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
	volume = clampf(float(config.get_value("settings", "volume", volume)), 0, 1)
	steering_sensitivity = _clamp_steering(float(config.get_value("settings", "steering", STEERING_DEFAULT)))
	quality = clampi(int(config.get_value("settings", "quality", quality)), 0, 1)
	fullscreen = bool(config.get_value("settings", "fullscreen", fullscreen))
	laps = config.get_value("records", "laps", {})
	keys.load_config(config)

func save_local() -> void:
	var config := ConfigFile.new()
	config.set_value("garage", "car", car_id)
	config.set_value("settings", "volume", volume)
	config.set_value("settings", "steering", steering_sensitivity)
	config.set_value("settings", "quality", quality)
	config.set_value("settings", "fullscreen", fullscreen)
	config.set_value("records", "laps", laps)
	keys.write_config(config)
	config.save(PATH)

static func _clamp_steering(value: float) -> float:
	return clampf(value, STEERING_MIN, STEERING_MAX) if is_finite(value) else STEERING_DEFAULT

func set_steering_sensitivity(value: float) -> void:
	steering_sensitivity = _clamp_steering(value)
	save_local()

func best_lap(id: String) -> float:
	return float(laps.get(id, 0.0))

func record_lap(id: String, time: float) -> void:
	if time > 0.0 and (best_lap(id) == 0.0 or time < best_lap(id)):
		laps[id] = time
		save_local()
