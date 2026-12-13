class_name RaceCockpit
extends Node3D

const HOOD_MATERIAL := "Cockpit Hood Paint"
const GAUGE_FONT := preload("res://art/fonts/BarlowCondensed-BoldItalic.ttf")
const NEEDLE_SWEEP := -PI * 4.0 / 3.0
const Mirrors := preload("res://game/cockpit_mirrors.gd")
const Driver := preload("res://game/driver/race_driver.gd")

var _wheel: Node3D
var _driver: Driver
var _wheel_rest: Basis
var _wheel_angle := 0.0
var _tach: Node3D
var _tach_rest: Basis
var _tach_angle := 0.0
var _speed_needle: Node3D
var _speed_needle_rest: Basis
var _speed_needle_angle := 0.0
var _speedometer_kph := 240.0
var _speed: Label3D
var _instrument_speed := -1
var _mirrors: Mirrors


func setup(spec: CarSpec, paint: Color, paint_id: String, mirror_distance := 280.0) -> bool:
	if spec.cockpit_model == null:
		push_error("Missing cockpit.glb for %s" % spec.id)
		return false
	var model := spec.cockpit_model.instantiate()
	add_child(model)
	_wheel = model.find_child("SteeringWheel", true, false) as Node3D
	var display := model.find_child("SpeedDisplay", true, false) as Node3D
	if _wheel == null or display == null:
		push_error("Cockpit for %s needs SteeringWheel and SpeedDisplay" % spec.id)
		return false
	if not _prepare_surfaces(model, paint, paint_id):
		push_error("Cockpit for %s needs the %s material" % [spec.id, HOOD_MATERIAL])
		return false
	_mirrors = Mirrors.new()
	_mirrors.name = "LiveMirrors"
	add_child(_mirrors)
	if not _mirrors.setup(model, spec.id, mirror_distance):
		return false

	_wheel_rest = _wheel.basis
	_driver = Driver.new()
	_driver.name = "DriverArms"
	add_child(_driver)
	_driver.fit_cockpit(_wheel, Mirrors.CABIN_LAYER)
	_tach = model.find_child("TachNeedle", true, false) as Node3D
	if _tach:
		_tach_rest = _tach.basis
	_speed_needle = model.find_child("SpeedNeedle", true, false) as Node3D
	if _speed_needle:
		_speed_needle_rest = _speed_needle.basis
		_speedometer_kph = spec.speedometer_kph
	_speed = Label3D.new()
	_speed.name = "LiveSpeed"
	_speed.text = "000"
	_speed.font = GAUGE_FONT
	_speed.font_size = 52
	_speed.pixel_size = 0.00065
	_speed.modulate = Color("#dce6ed")
	_speed.outline_size = 0
	_speed.layers = Mirrors.CABIN_LAYER
	display.add_child(_speed)
	return true


func set_active(active: bool) -> void:
	visible = active
	_mirrors.set_active(active)


func update_mirrors(eye: Vector3, delta: float) -> void:
	_mirrors.update_views(eye, delta)


func update_instruments(speed_kph: float, steering: float, delta: float, engine_revs: float) -> void:
	var weight := 1.0 - exp(-delta * 12.0)
	_wheel_angle = lerpf(_wheel_angle, -steering * Driver.WHEEL_GAIN, weight)
	_wheel.basis = _wheel_rest * Basis(Vector3.BACK, _wheel_angle)
	_driver.pose_hands(_wheel_angle)
	if _tach:
		_tach_angle = lerpf(_tach_angle, NEEDLE_SWEEP * engine_revs, weight)
		_tach.basis = _tach_rest * Basis(Vector3.BACK, _tach_angle)
	if _speed_needle:
		var fraction := clampf(speed_kph / _speedometer_kph, 0.0, 1.0)
		_speed_needle_angle = lerpf(_speed_needle_angle, NEEDLE_SWEEP * fraction, weight)
		_speed_needle.basis = _speed_needle_rest * Basis(Vector3.BACK, _speed_needle_angle)
	var current := roundi(speed_kph)
	if current != _instrument_speed:
		_instrument_speed = current
		_speed.text = "%03d" % current


func _prepare_surfaces(model: Node, paint: Color, paint_id: String) -> bool:
	var finish: Dictionary = CarCatalog.GARAGE_PAINTS.get(paint_id, {})
	var has_hood := false
	for mesh: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		mesh.layers = Mirrors.CABIN_LAYER
		mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mesh.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		for index in mesh.get_surface_override_material_count():
			var source := mesh.get_active_material(index) as StandardMaterial3D
			if source == null or source.resource_name != HOOD_MATERIAL:
				continue
			var colored := source.duplicate() as StandardMaterial3D
			CarCatalog.apply_paint_finish(colored, source, paint, finish)
			mesh.set_surface_override_material(index, colored)
			has_hood = true
	return has_hood
