class_name RoadCarVisual
extends Node3D

const NITRO_FLAME := preload("res://game/nitro_flame.gdshader")
const FLAME_LENGTH := 2.30
const NORMAL_STEER_GAIN := 1.25
const COUNTERSTEER_GAIN := 0.80
const STEERING_RESPONSE := 18.0
static var _flame_mesh: ArrayMesh

var spec: CarSpec
var model: Node3D
var wheels: Array[Node3D] = []
var wheel_rest: Array[Basis] = []
var steering: Array[Node3D] = []
var _steering_rest: Array[Basis] = []
var _steering_axes: Array[Vector3] = []
var _front_track := 0.0
var tail: Array[StandardMaterial3D] = []
var head: Array[StandardMaterial3D] = []
var shell: Node3D
var beam: SpotLight3D
var jets: Array[MeshInstance3D] = []
var _roll := 0.0
var _wheel_turn := 0.0
var _casts_shadow := true
var _lean := 0.0
var _pitch := 0.0
var _lamp_cache := -1
var _shell_rest := Basis.IDENTITY
var _shell_roll_axis := Vector3.FORWARD
var _shell_pitch_axis := Vector3.RIGHT
var _paint_materials: Array[StandardMaterial3D] = []
var _paint_sources: Array[StandardMaterial3D] = []

func configure(car: CarSpec, paint: Color, close_view := true, with_beam := false, casts_shadow := true,
		paint_id := CarCatalog.FACTORY_PAINT) -> void:
	spec = car
	_casts_shadow = casts_shadow
	model = (car.model if close_view or car.race_model == null else car.race_model).instantiate()
	add_child(model)
	shell = model.find_child("Shell", true, false) as Node3D
	if shell:
		_shell_rest = shell.basis
		var into_parent := shell.get_parent_node_3d().global_basis.inverse() * global_basis
		_shell_roll_axis = (into_parent * Vector3.FORWARD).normalized()
		_shell_pitch_axis = (into_parent * Vector3.RIGHT).normalized()
	for corner in ["FL", "FR", "RL", "RR"]:
		var hub := model.find_child("Steer_" + corner, true, false) as Node3D
		var wheel := model.find_child("Wheel_" + corner, true, false) as Node3D
		if hub and corner.begins_with("F"):
			steering.append(hub)
			_steering_rest.append(hub.basis)
			var into_parent := hub.get_parent_node_3d().global_basis.inverse()
			_steering_axes.append((into_parent * global_basis.y).normalized())
		if wheel:
			wheels.append(wheel)
			wheel_rest.append(wheel.basis)
	if steering.size() == 2:
		_front_track = absf(to_local(steering[1].global_position).x - to_local(steering[0].global_position).x)
	_customize_materials(model)
	set_paint(paint, paint_id)
	if with_beam:
		beam = SpotLight3D.new()
		beam.position = car.lamp_offset
		beam.rotation.x = deg_to_rad(-6.0)
		beam.light_color = Color("#d2e9ff")
		beam.light_energy = 6.0
		beam.spot_range = 34.0
		beam.spot_angle = 35.0
		beam.spot_angle_attenuation = 1.1
		add_child(beam)
	if _flame_mesh == null:
		_flame_mesh = _make_flame()
	var glow := ShaderMaterial.new()
	glow.shader = NITRO_FLAME
	for side: float in [-1.0, 1.0]:
		var jet := MeshInstance3D.new()
		jet.mesh = _flame_mesh
		jet.position = Vector3(side * spec.exhaust_offset.x, spec.exhaust_offset.y, spec.exhaust_offset.z)
		jet.material_override = glow
		jet.visible = false
		jet.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(jet)
		jets.append(jet)
	apply_lights(true, false)

static func _make_flame() -> ArrayMesh:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	const RINGS := [
		Vector2(0.0, 0.062), Vector2(0.06, 0.092), Vector2(0.16, 0.132),
		Vector2(0.32, 0.176), Vector2(0.47, 0.150), Vector2(0.65, 0.112),
		Vector2(0.83, 0.075), Vector2(1.0, 0.005),
	]
	const SIDES := 14
	for row in RINGS.size() - 1:
		for side in SIDES:
			for corner: Vector2i in [
				Vector2i(side, row), Vector2i(side, row + 1), Vector2i(side + 1, row),
				Vector2i(side + 1, row), Vector2i(side, row + 1), Vector2i(side + 1, row + 1),
			]:
				var fraction := float(corner.x) / SIDES
				var ring: Vector2 = RINGS[corner.y]
				var radial := Vector3(cos(fraction * TAU), sin(fraction * TAU), 0.0)
				surface.set_normal(radial)
				surface.set_uv(Vector2(fraction, ring.x))
				surface.add_vertex(radial * ring.y + Vector3.BACK * (ring.x * FLAME_LENGTH))
	surface.index()
	return surface.commit()

func _customize_materials(node: Node) -> void:
	if node is MeshInstance3D:
		var mesh_node := node as MeshInstance3D
		if not _casts_shadow:
			mesh_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		for i in range(mesh_node.get_surface_override_material_count()):
			var base := mesh_node.mesh.surface_get_material(i) as StandardMaterial3D
			if base == null:
				continue
			var name_hint := base.resource_name.to_lower()
			if not spec.paint_material_key.is_empty() and spec.paint_material_key.to_lower() in name_hint:
				var colored := base.duplicate() as StandardMaterial3D
				_paint_materials.append(colored)
				_paint_sources.append(base)
				mesh_node.set_surface_override_material(i, colored)
			else:
				_assign_lamp(mesh_node, i, base, name_hint)
	for child in node.get_children():
		_customize_materials(child)

func set_paint(color: Color, id: String) -> void:
	var finish: Dictionary = CarCatalog.GARAGE_PAINTS.get(id, {})
	for i in _paint_materials.size():
		CarCatalog.apply_paint_finish(_paint_materials[i], _paint_sources[i], color, finish)

func set_exterior_layers(layers: int) -> void:
	for mesh: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		mesh.layers = layers
	for jet in jets:
		jet.layers = layers

func _assign_lamp(mesh_node: MeshInstance3D, index: int, base: StandardMaterial3D, name_hint: String) -> void:
	var is_front := not spec.headlight_material_key.is_empty() and spec.headlight_material_key.to_lower() in name_hint
	var is_rear := not spec.taillight_material_key.is_empty() and spec.taillight_material_key.to_lower() in name_hint
	if not is_front and not is_rear:
		return
	var lamp := base.duplicate() as StandardMaterial3D
	lamp.emission_enabled = true
	mesh_node.set_surface_override_material(index, lamp)
	if is_front:
		head.append(lamp)
	else:
		tail.append(lamp)

func apply_lights(lamps: bool, brake: bool) -> void:
	var lamp_flags := int(lamps) | (int(brake) << 1)
	if _lamp_cache == lamp_flags:
		return
	_lamp_cache = lamp_flags
	for lamp in head:
		lamp.emission_energy_multiplier = 2.5 if lamps else 0.03
		lamp.albedo_color = Color("#f0ffff") if lamps else Color("#779598")
	for lamp in tail:
		lamp.emission_energy_multiplier = 4.0 if brake else (0.8 if lamps else 0.04)
		lamp.albedo_color = Color("#ff3a23") if brake else Color("#c22a26")
	if beam != null:
		beam.visible = lamps

func _steering_target(car: RacerSim.Car) -> float:
	var normal_turn := clampf(car.turn * NORMAL_STEER_GAIN, -spec.steer_lock, spec.steer_lock)
	if car.slide_amount <= 0.0:
		return normal_turn
	var facing := RacerSim.forward(car.yaw)
	var longitudinal := car.velocity.dot(facing)
	var drift_weight := car.slide_amount * smoothstep(0.0, RacerSim.DRIFT_MIN, longitudinal)
	if drift_weight <= 0.0:
		return normal_turn
	var lateral := car.velocity.dot(facing.cross(Vector3.UP))
	var yaw_rate := car.tire_yaw_rate - car.impact_spin
	var travel_angle := DriftDynamics.front_travel_angle(spec.wheelbase * 0.5, longitudinal, lateral, yaw_rate)
	var countersteer := clampf(travel_angle * COUNTERSTEER_GAIN, -spec.steer_lock, spec.steer_lock)
	return lerpf(normal_turn, countersteer, drift_weight)

func animate_drive(delta: float, car: RacerSim.Car) -> void:
	var speed := car.wheel_speed
	_roll = wrapf(_roll - speed * delta / spec.wheel_radius, -PI, PI)
	var spin := Basis(spec.wheel_spin_axis.normalized(), _roll)
	for i in range(wheels.size()):
		wheels[i].basis = wheel_rest[i] * spin
	# Each front tire points along its own turning circle.
	_wheel_turn = lerpf(_wheel_turn, _steering_target(car), 1.0 - exp(-delta * STEERING_RESPONSE))
	var tangent := tan(_wheel_turn)
	var turn_offset := _front_track * tangent / (2.0 * spec.wheelbase)
	for i in steering.size():
		var radius_scale := 1.0 + turn_offset if i == 0 else 1.0 - turn_offset
		var angle := clampf(atan2(tangent, radius_scale), -spec.steer_lock, spec.steer_lock)
		steering[i].basis = Basis(_steering_axes[i], -angle) * _steering_rest[i]
	_lean = lerpf(_lean, clampf(car.turn * absf(speed) * 0.005, -0.08, 0.08), minf(delta * 8.0, 1.0))
	_pitch = lerpf(_pitch, -0.03 if car.brake else (0.025 if car.boost else 0.0), minf(delta * 7.0, 1.0))
	if shell:
		shell.basis = Basis(_shell_roll_axis, _lean) * Basis(_shell_pitch_axis, _pitch) * _shell_rest
	for i in range(jets.size()):
		jets[i].visible = car.boost
		jets[i].scale.y = 0.85 + sin(Time.get_ticks_msec() * 0.047 + i) * 0.19
	apply_lights(car.lamps, car.brake)
