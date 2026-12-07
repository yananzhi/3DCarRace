class_name RoadCarVisual
extends Node3D

var spec: CarSpec
var model: Node3D
var wheels: Array[Node3D] = []
var wheel_rest: Array[Basis] = []
var steering: Array[Node3D] = []
var tail: Array[StandardMaterial3D] = []
var head: Array[StandardMaterial3D] = []
var shell: Node3D
var beam: SpotLight3D
var jets: Array[MeshInstance3D] = []
var _roll := 0.0
var _casts_shadow := true
var _lean := 0.0
var _pitch := 0.0
var _lamp_cache := -1
var _shell_rest := Basis.IDENTITY
var _shell_roll_axis := Vector3.FORWARD
var _shell_pitch_axis := Vector3.RIGHT

func configure(car: CarSpec, paint: Color, close_view := true, with_beam := false, casts_shadow := true) -> void:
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
		if wheel:
			wheels.append(wheel)
			wheel_rest.append(wheel.basis)
	_customize_materials(model, paint)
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
	for side: float in [-1.0, 1.0]:
		var jet := MeshInstance3D.new()
		var cone := CylinderMesh.new()
		cone.top_radius = 0.065
		cone.bottom_radius = 0.0
		cone.height = 0.75
		cone.radial_segments = 7
		cone.rings = 1
		jet.mesh = cone
		jet.position = Vector3(side * spec.exhaust_offset.x, spec.exhaust_offset.y, spec.exhaust_offset.z)
		jet.rotation.x = -PI / 2
		var glow := StandardMaterial3D.new()
		glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		glow.albedo_color = Color("#85dcff")
		jet.material_override = glow
		jet.visible = false
		jet.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(jet)
		jets.append(jet)
	apply_lights(true, false)

func _customize_materials(node: Node, paint: Color) -> void:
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
				colored.albedo_color = paint
				mesh_node.set_surface_override_material(i, colored)
			else:
				_assign_lamp(mesh_node, i, base, name_hint)
	for child in node.get_children():
		_customize_materials(child, paint)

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

func animate_drive(delta: float, speed: float, turn: float, braking: bool, lamps: bool, boost: bool) -> void:
	_roll = wrapf(_roll - speed * delta / spec.wheel_radius, -PI, PI)
	var spin := Basis(spec.wheel_spin_axis.normalized(), _roll)
	for i in range(wheels.size()):
		wheels[i].basis = wheel_rest[i] * spin
	for hub in steering:
		hub.rotation.y = -turn
	_lean = lerpf(_lean, clampf(turn * absf(speed) * 0.005, -0.08, 0.08), minf(delta * 8.0, 1.0))
	_pitch = lerpf(_pitch, -0.03 if braking else (0.025 if boost else 0.0), minf(delta * 7.0, 1.0))
	if shell:
		shell.basis = Basis(_shell_roll_axis, _lean) * Basis(_shell_pitch_axis, _pitch) * _shell_rest
	for i in range(jets.size()):
		jets[i].visible = boost
		jets[i].scale.y = 0.85 + sin(Time.get_ticks_msec() * 0.047 + i) * 0.19
	apply_lights(lamps, braking)
