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
var _flight_display: ShaderMaterial
var _pressure: Label3D
var _altitude: Label3D
var _mode: Label3D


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
	if spec.aero:
		_setup_flight_display(model.find_child("AeroDisplay", true, false))
	return true


func _setup_flight_display(panel: Node3D) -> void:
	_flight_display = ShaderMaterial.new()
	_flight_display.shader = preload("res://game/flight_display.gdshader")
	var screen := MeshInstance3D.new()
	var quad := QuadMesh.new()
	quad.size = Vector2(0.268, 0.117)
	screen.mesh = quad
	screen.material_override = _flight_display
	screen.layers = Mirrors.CABIN_LAYER
	screen.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	panel.add_child(screen)
	# The driver's right forearm crosses the left edge during a hard turn.
	# Stack both numeric readouts on the unobstructed side of the horizon.
	_panel_text(panel, "ALT / M", 0.091, 0.043, 0.014, Color("#9ebacc"))
	_altitude = _panel_text(panel, "0", 0.091, 0.023, 0.023, Color.WHITE)
	_panel_text(panel, "AIR", 0.091, -0.001, 0.014, Color("#9ebacc"))
	_pressure = _panel_text(panel, "50%", 0.091, -0.021, 0.023, Color("#7defff"))
	_mode = _panel_text(panel, "ROAD", -0.091, 0.036, 0.017, Color("#7defff"))


func _panel_text(panel: Node3D, caption: String, x: float, y: float, height: float, tint: Color) -> Label3D:
	var label := Label3D.new()
	label.font = GAUGE_FONT
	label.font_size = 64
	label.pixel_size = height / label.font_size
	label.text = caption
	label.modulate = tint
	label.outline_size = 0
	label.layers = Mirrors.CABIN_LAYER
	label.position = Vector3(x, y, 0.0015)
	panel.add_child(label)
	return label


func _update_flight_display(car: RacerSim.Car) -> void:
	var state := car.aero
	var caution := state.stall or state.pressure < 15.0
	_flight_display.set_shader_parameter("attitude", Vector2(state.roll, state.pitch))
	_flight_display.set_shader_parameter("pressure", state.pressure / 100.0)
	_flight_display.set_shader_parameter("wings", state.wings)
	_pressure.text = "%d%%" % roundi(state.pressure)
	_pressure.modulate = Color("#ffad54") if caution else Color("#7defff")
	_altitude.text = str(maxi(0, roundi(state.altitude)))
	_mode.modulate = _pressure.modulate
	if state.airborne:
		_mode.text = "STALL" if state.stall else ("GLIDE" if state.glide else "FLIGHT")
	else:
		_mode.text = "GRIP" if state.suction else ("CHARGE" if state.charging else "ROAD")


func set_active(active: bool) -> void:
	visible = active
	_mirrors.set_active(active)


func update_mirrors(eye: Vector3, delta: float) -> void:
	_mirrors.update_views(eye, delta)


func update_instruments(speed_kph: float, steering: float, delta: float, engine_revs: float,
		car: RacerSim.Car = null) -> void:
	if _flight_display and car:
		_update_flight_display(car)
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
