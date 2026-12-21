class_name CarShowroom
extends Node3D

const STUDIO_CAMERA_CLEARANCE := 0.35

var camera: Camera3D
var car: RoadCarVisual
var orbit_yaw := -0.64
var orbit_elevation := 0.22
var orbit_zoom := 7.65
var garage := false
var _target_yaw := -0.64
var _target_elevation := 0.22
var _target_zoom := 7.65
var _anchor := Vector3(-1.46, 0.69, 0.1)
var _dragging := false
var _idle := 0.0
var _spec: CarSpec
var _contact_plane: PlaneMesh
var _rear_wall: Node3D
var _side_wall: Node3D
var _light_rig: Node3D
var _studio_inner_edge: Vector3
var _wing_amount := 0.0
var _wing_target := 0.0

func setup(spec: CarSpec, quality: int, paint_id := CarCatalog.FACTORY_PAINT) -> void:
	if DisplayServer.get_name() == "headless":
		return
	DuskLighting.environment(self, true, quality)
	_build_studio()
	camera = Camera3D.new()
	camera.fov = 38.0
	camera.near = 0.12
	camera.current = true
	add_child(camera)
	show_car(spec, paint_id)
	_place_camera(1.0)

func show_car(spec: CarSpec, paint_id := CarCatalog.FACTORY_PAINT) -> void:
	if not camera:
		return
	_wing_amount = 0.0
	_wing_target = 0.0
	if car:
		remove_child(car)
		car.queue_free()
	car = RoadCarVisual.new()
	add_child(car)
	car.configure(spec, CarCatalog.paint_color(spec, paint_id), true, false, true, paint_id)
	_spec = spec
	_contact_plane.size = spec.showroom_shadow_size

func change_paint(paint_id: String) -> void:
	if car:
		car.set_paint(CarCatalog.paint_color(_spec, paint_id), paint_id)

func set_garage(is_garage: bool) -> void:
	if garage == is_garage:
		return
	garage = is_garage
	set_wings(false)
	_target_yaw = -0.65
	_target_zoom = 7.65
	_target_elevation = 0.22
	_idle = 0.0
	_dragging = false

func set_wings(open: bool) -> void:
	if not car or not _spec.aero:
		return
	_wing_target = 1.0 if open else 0.0
	if open:
		# High rear three-quarter view shows both telescoping panels.
		_target_yaw = -2.70
		_target_elevation = 0.48

func rear_view() -> void:
	_target_yaw = -2.42

func _process(delta: float) -> void:
	if not camera:
		return
	_idle += delta
	if _wing_amount != _wing_target:
		_wing_amount = move_toward(_wing_amount, _wing_target, delta / 0.8)
		car.preview_wings(_wing_amount)
	_place_camera(minf(1.0, delta * 6.0))

func _place_camera(weight: float) -> void:
	orbit_zoom = lerpf(orbit_zoom, _target_zoom, weight)
	orbit_elevation = lerpf(orbit_elevation, _target_elevation, weight)
	var sway := sin(_idle * 0.22) * 0.10 if not garage else 0.0
	orbit_yaw = lerp_angle(orbit_yaw, _target_yaw + sway, weight)
	var distance := orbit_zoom * _spec.showroom_camera_scale
	var framing := _spec.showroom_framing.y if garage else _spec.showroom_framing.x
	if _wing_amount > 0.0:
		# Frame a 6.5 m wing span inside the free area left of the garage card.
		var span := tan(deg_to_rad(camera.fov * 0.5)) * get_viewport().get_visible_rect().size.aspect()
		var blend := smoothstep(0.0, 0.85, _wing_amount)
		var fit := maxf(distance, 3.65 / (0.58 * span))
		distance = lerpf(distance, fit, blend)
		framing = lerpf(framing, 0.35 * fit * span, blend)
	var offset := Vector3(sin(orbit_yaw) * cos(orbit_elevation), sin(orbit_elevation),
		-cos(orbit_yaw) * cos(orbit_elevation)) * distance
	var horizontal_right := Vector3(-cos(orbit_yaw), 0.0, -sin(orbit_yaw))
	_anchor = _anchor.lerp(Vector3(0, 0.62, 0) + horizontal_right * framing, weight)
	camera.position = _anchor + offset
	camera.look_at(_anchor)
	# Hide the scenery on the camera side before it can block the view of the car.
	var eye := camera.position
	_rear_wall.visible = eye.z < _studio_inner_edge.z - STUDIO_CAMERA_CLEARANCE
	_side_wall.visible = eye.x < _studio_inner_edge.x - STUDIO_CAMERA_CLEARANCE
	_light_rig.visible = eye.y < _studio_inner_edge.y - STUDIO_CAMERA_CLEARANCE

func _unhandled_input(event: InputEvent) -> void:
	if not garage or not camera:
		return
	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_LEFT:
			_dragging = event.pressed
		elif event.pressed and event.button_index == MOUSE_BUTTON_WHEEL_UP:
			_target_zoom = maxf(4.9, _target_zoom - 0.65)
		elif event.pressed and event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_target_zoom = minf(10.5, _target_zoom + 0.65)
	elif event is InputEventMouseMotion and _dragging and Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		# Keep the near side of the car moving with the drag.
		_target_yaw += event.relative.x * 0.007
		_target_elevation = clampf(_target_elevation + event.relative.y * 0.006, 0.08, 0.94)

func _build_studio() -> void:
	var floor_material := ShaderMaterial.new()
	floor_material.shader = preload("res://game/showroom_floor.gdshader")
	DuskLighting.box(self, Vector3(100, 0.15, 100), Vector3(0, -0.126, 0), floor_material)
	var charcoal := DuskLighting.material(Color("#201d22"), 0.2, 0.87)
	var concrete := DuskLighting.material(Color("#393039"), 0.15, 0.9)
	var steel := DuskLighting.material(Color("#211f25"), 0.49, 0.58)
	var warm_white := DuskLighting.material(Color("#ffbb80"), 0, 0.5, true)
	var led := DuskLighting.material(Color("#e8dbe0"), 0, 0.5, true)
	var dark_edge := DuskLighting.material(Color("#5a454c"), 0, 0.5, true)

	_rear_wall = Node3D.new()
	_side_wall = Node3D.new()
	_light_rig = Node3D.new()
	add_child(_rear_wall)
	add_child(_side_wall)
	add_child(_light_rig)
	DuskLighting.box(_rear_wall, Vector3(45, 8, 0.16), Vector3(0, 4, 8.4), concrete)
	DuskLighting.box(_side_wall, Vector3(0.18, 8, 19), Vector3(10.2, 4, 0.8), concrete)
	DuskLighting.box(_rear_wall, Vector3(45, 0.4, 0.26), Vector3(0, 0.2, 8.23), charcoal)
	DuskLighting.box(_rear_wall, Vector3(45, 0.75, 0.3), Vector3(0, 6.45, 8.24), charcoal)
	for x: float in [-12.0, -5.6, 0.8, 7.2, 13.6]:
		DuskLighting.box(_rear_wall, Vector3(0.26, 6.3, 0.36), Vector3(x, 3.15, 8.08), steel)
		DuskLighting.box(_rear_wall, Vector3(6.08, 0.095, 0.13), Vector3(x - 3.2, 3.6, 8.2), dark_edge)
		DuskLighting.box(_rear_wall, Vector3(3.2, 0.055, 0.18), Vector3(x - 3.2, 3.59, 8.08), warm_white)
		DuskLighting.box(_rear_wall, Vector3(5.8, 1.65, 0.08), Vector3(x - 3.2, 2.66, 8.3), charcoal)
		for rib in range(7):
			DuskLighting.box(_rear_wall, Vector3(0.085, 1.6, 0.08), Vector3(x - 5.5 + rib * 0.76, 2.66, 8.23), steel)
	for x: float in [-4.3, 4.3]:
		DuskLighting.box(_light_rig, Vector3(0.16, 0.1, 14.0), Vector3(x, 4.68, 0.4), steel)
		DuskLighting.box(_light_rig, Vector3(0.095, 0.045, 10.5), Vector3(x, 4.60, -0.3), led)
	for z: float in [-2.4, 3.6]:
		DuskLighting.box(_light_rig, Vector3(17, 0.27, 0.20), Vector3(0, 5.1, z), steel)
	_studio_inner_edge = Vector3(_inside_edge(_side_wall, 0), _inside_edge(_light_rig, 1), _inside_edge(_rear_wall, 2))
	for side: float in [-1.0, 1.0]:
		for z: float in [-3.5, 3.2]:
			DuskLighting.box(self, Vector3(0.035, 0.006, 1.12), Vector3(side * 2.23, -0.047, z), warm_white)
			DuskLighting.box(self, Vector3(0.53, 0.006, 0.035), Vector3(side * 1.97, -0.047, z + signf(z) * 0.56), warm_white)
	# Broad dark mesh beneath the tires supplies contact shading in Compatibility.
	var shadow := MeshInstance3D.new()
	_contact_plane = PlaneMesh.new()
	shadow.mesh = _contact_plane
	shadow.position.y = -0.044
	var contact := ShaderMaterial.new()
	contact.shader = preload("res://game/contact_shadow.gdshader")
	shadow.material_override = contact
	shadow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(shadow)
	_light(Vector3(-3.4, 4.1, -4.2), Color("#fff0e1"), 1.9, 14.0)
	_light(Vector3(3.6, 4.5, -0.8), Color("#c9deff"), 1.45, 12.0)
	_light(Vector3(1.4, 3.6, 4.5), Color("#ffc49d"), 1.55, 14.0)
	_light(Vector3(-5.4, 2.9, 2.3), Color("#e9c6de"), 0.75, 11.0)
	var key := DirectionalLight3D.new()
	key.rotation_degrees = Vector3(-48, -30, 0)
	key.light_color = Color("#ffe0cd")
	key.light_energy = 0.55
	add_child(key)

func _inside_edge(group: Node3D, axis: int) -> float:
	var edge := INF
	for mesh: MeshInstance3D in group.get_children():
		var bounds := mesh.transform * mesh.get_aabb()
		edge = minf(edge, bounds.position[axis])
	return edge

func _light(point: Vector3, color: Color, energy: float, radius: float) -> void:
	var light := OmniLight3D.new()
	light.position = point
	light.light_color = color
	light.light_energy = energy
	light.omni_range = radius
	light.omni_attenuation = 1.13
	add_child(light)
