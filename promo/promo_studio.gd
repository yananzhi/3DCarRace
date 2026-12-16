class_name PromoStudio
extends Node3D
## Turntable studio used by the promotional capture scripts.
## Deliberately isolated from the game scenes so capture work cannot change gameplay.

var camera: Camera3D
var turntable: Node3D
var car: RoadCarVisual
var spec: CarSpec
var quality := 1
var _platform: MeshInstance3D
var _ring: MeshInstance3D
var _contact: MeshInstance3D
var _contact_mesh: PlaneMesh
var _environment: WorldEnvironment

func setup(car_spec: CarSpec, paint_id: String, render_quality := 1) -> void:
	quality = render_quality
	spec = car_spec
	_environment = _build_environment()
	_build_floor()
	_build_backdrop()
	_build_platform()
	_build_lights()
	turntable = Node3D.new()
	turntable.name = "Turntable"
	add_child(turntable)
	_show_car(car_spec, paint_id)
	camera = Camera3D.new()
	camera.name = "ShowcaseCamera"
	camera.fov = 32.0
	camera.near = 0.10
	camera.far = 260.0
	camera.current = true
	add_child(camera)
	_place_camera(0.0)

func _build_environment() -> WorldEnvironment:
	var world := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("#120f15")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("#d9c4d2")
	env.ambient_light_energy = 0.34
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = 1.06
	world.environment = env
	add_child(world)
	return world

func _build_floor() -> void:
	var floor_mesh := PlaneMesh.new()
	floor_mesh.size = Vector2(220.0, 220.0)
	var floor := MeshInstance3D.new()
	floor.name = "StudioFloor"
	floor.mesh = floor_mesh
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://promo/studio_floor.gdshader")
	floor.material_override = mat
	floor.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(floor)

func _build_backdrop() -> void:
	var drum := CylinderMesh.new()
	drum.top_radius = 44.0
	drum.bottom_radius = 44.0
	drum.height = 64.0
	drum.radial_segments = 96
	drum.rings = 1
	drum.cap_top = false
	drum.cap_bottom = false
	var backdrop := MeshInstance3D.new()
	backdrop.name = "Backdrop"
	backdrop.mesh = drum
	backdrop.position.y = 20.0
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://promo/backdrop.gdshader")
	backdrop.material_override = mat
	backdrop.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(backdrop)

func _build_platform() -> void:
	var disc := CylinderMesh.new()
	disc.top_radius = 3.52
	disc.bottom_radius = 3.64
	disc.height = 0.12
	disc.radial_segments = 96
	disc.rings = 1
	_platform = MeshInstance3D.new()
	_platform.name = "TurntableDisc"
	_platform.mesh = disc
	_platform.position.y = -0.06
	_platform.material_override = DuskLighting.material(Color("#121016"), 0.62, 0.30)
	add_child(_platform)

	var torus := TorusMesh.new()
	torus.inner_radius = 3.39
	torus.outer_radius = 3.47
	torus.rings = 96
	torus.ring_segments = 6
	_ring = MeshInstance3D.new()
	_ring.name = "TurntableRing"
	_ring.mesh = torus
	_ring.position.y = 0.008
	var ring_mat := StandardMaterial3D.new()
	ring_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ring_mat.albedo_color = Color("#d99a62")
	ring_mat.emission_enabled = true
	ring_mat.emission = Color("#c4743f")
	ring_mat.emission_energy_multiplier = 1.25
	_ring.material_override = ring_mat
	add_child(_ring)

	var inner := TorusMesh.new()
	inner.inner_radius = 2.55
	inner.outer_radius = 2.575
	inner.rings = 72
	inner.ring_segments = 5
	var inner_ring := MeshInstance3D.new()
	inner_ring.name = "TurntableInnerRing"
	inner_ring.mesh = inner
	inner_ring.position.y = 0.008
	var inner_mat := StandardMaterial3D.new()
	inner_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	inner_mat.albedo_color = Color("#55606f")
	inner_mat.emission_enabled = true
	inner_mat.emission = Color("#5f7594")
	inner_mat.emission_energy_multiplier = 0.45
	inner_ring.material_override = inner_mat
	add_child(inner_ring)

func _show_car(car_spec: CarSpec, paint_id: String) -> void:
	spec = car_spec
	if car:
		turntable.remove_child(car)
		car.queue_free()
		car = null
	turntable.rotation.y = 0.0
	car = RoadCarVisual.new()
	car.name = "ShowcaseCar"
	turntable.add_child(car)
	car.configure(car_spec, CarCatalog.paint_color(car_spec, paint_id), true, false, true, paint_id)
	if _contact:
		turntable.remove_child(_contact)
		_contact.queue_free()
	_contact = MeshInstance3D.new()
	_contact.name = "ContactShadow"
	_contact_mesh = PlaneMesh.new()
	_contact_mesh.size = car_spec.showroom_shadow_size
	_contact.mesh = _contact_mesh
	_contact.position.y = 0.012
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://game/contact_shadow.gdshader")
	_contact.material_override = mat
	_contact.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	turntable.add_child(_contact)

func set_turntable_yaw(degrees: float) -> void:
	turntable.rotation.y = deg_to_rad(degrees)

func set_car_paint(paint_id: String) -> void:
	if car:
		car.set_paint(CarCatalog.paint_color(spec, paint_id), paint_id)

func _place_camera(orbit: float) -> void:
	var scale := spec.showroom_camera_scale
	var angle := 0.62 + orbit
	var distance := 7.25 * scale
	camera.position = Vector3(sin(angle) * distance, (1.42 + 0.10 * scale) * maxf(1.0, sqrt(scale)),
		cos(angle) * distance)
	camera.look_at(Vector3(0.0, 0.60, 0.0))

func _build_lights() -> void:
	var key := SpotLight3D.new()
	key.name = "Key"
	key.position = Vector3(-5.6, 7.2, 5.0)
	key.light_color = Color("#ffd9b8")
	key.light_energy = 18.0
	key.spot_range = 32.0
	key.spot_angle = 30.0
	key.spot_angle_attenuation = 1.1
	key.spot_attenuation = 0.86
	key.shadow_enabled = quality > 0
	key.shadow_bias = 0.035
	add_child(key)
	key.look_at(Vector3(0.0, 0.55, 0.0))

	var rim := SpotLight3D.new()
	rim.name = "Rim"
	rim.position = Vector3(6.1, 5.1, -5.4)
	rim.light_color = Color("#93b8ff")
	rim.light_energy = 18.0
	rim.spot_range = 30.0
	rim.spot_angle = 34.0
	rim.spot_angle_attenuation = 1.2
	rim.spot_attenuation = 0.9
	add_child(rim)
	rim.look_at(Vector3(0.0, 0.9, 0.0))

	var top := SpotLight3D.new()
	top.name = "Top"
	top.position = Vector3(0.0, 9.0, 0.2)
	top.rotation_degrees.x = -90.0
	top.light_color = Color("#fff1df")
	top.light_energy = 9.0
	top.spot_range = 22.0
	top.spot_angle = 52.0
	top.spot_angle_attenuation = 1.35
	top.spot_attenuation = 1.0
	add_child(top)

	var fill := OmniLight3D.new()
	fill.name = "Fill"
	fill.position = Vector3(0.0, 2.4, 7.6)
	fill.light_color = Color("#ffb58a")
	fill.light_energy = 1.5
	fill.omni_range = 15.0
	fill.omni_attenuation = 1.15
	add_child(fill)

	var ember := OmniLight3D.new()
	ember.name = "Ember"
	ember.position = Vector3(0.0, 0.7, -6.4)
	ember.light_color = Color("#ff5b2a")
	ember.light_energy = 0.9
	ember.omni_range = 7.0
	ember.omni_attenuation = 1.45
	add_child(ember)

	var under := OmniLight3D.new()
	under.name = "Under"
	under.position = Vector3(0.0, 0.28, 0.0)
	under.light_color = Color("#ff8a4a")
	under.light_energy = 0.55
	under.omni_range = 4.2
	under.omni_attenuation = 1.6
	add_child(under)
