class_name CarSpec
extends Resource

@export var id := "luce_spider"
@export var display_name := "Luce Spider"
@export var display_name_local := ""

@export var model: PackedScene
@export var race_model: PackedScene
@export var cockpit_model: PackedScene
@export var top_speed := 69.44
@export var acceleration := 11.7
@export var braking := 15.5
@export var grip := 11.0
@export var slide_grip := 2.4
@export var steer_lock := 0.54
@export var wheelbase := 2.72
@export var wheel_radius := 0.355
@export var collision_half_size := Vector2(0.96, 2.28)
@export var mass_kg := 1450.0
@export_range(1.0, 500.0, 1.0) var max_health := 100.0
@export_range(0.5, 4.0, 0.05) var damage_resistance := 1.0
@export var engine_pitch := 1.0
@export var v8_sound := false
@export var aero := false
@export var nitro_seconds := 4.0
@export var nitro_force := 9.0
@export var nitro_extra_speed := 12.5
@export var overdrive_speed := 0.0
@export var overdrive_acceleration_bonus := 0.36
@export var overdrive_health := 0.0
@export var speedometer_kph := 240.0
@export var default_paint := Color("#c93736")
@export var exhaust_offset := Vector3(0.59, 0.36, 2.54)
@export var showroom_framing := Vector2(-1.68, 1.22)
@export var showroom_shadow_size := Vector2(4.7, 7.0)
@export var showroom_camera_scale := 1.0
@export var paint_material_key := "rosso lacca"
@export var headlight_material_key := "porcelain led"
@export var foglight_material_key := ""
@export var taillight_material_key := "ruby light guide"
@export var wheel_spin_axis := Vector3.BACK
@export var lamp_offset := Vector3(0, 0.62, -1.93)
@export var driver_eye := Vector3(-0.29, 1.06, -0.29)
@export_range(0, 5) var handling_rating := 4
@export_range(0, 5) var drift_rating := 4

func uses_overdrive() -> bool:
	return overdrive_speed > top_speed
