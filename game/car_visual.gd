class_name RoadCarVisual
extends Node3D

const NITRO_FLAME := preload("res://game/nitro_flame.gdshader")
const DAMAGE_SMOKE := preload("res://game/tire_smoke.gdshader")
const Driver := preload("res://game/driver/race_driver.gd")
const CabinOpenings := preload("res://game/driver/cabin_openings.gd")
const AeroVisual := preload("res://game/aero_visual.gd")
const FLAME_LENGTH := 2.15
const FLAME_SCALE := 1.5
const NORMAL_STEER_GAIN := 1.25
const COUNTERSTEER_GAIN := 0.80
const STEERING_RESPONSE := 18.0
static var _flame_mesh: ArrayMesh
static var _vortex_mesh: ArrayMesh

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
var fog: Array[StandardMaterial3D] = []
var shell: Node3D
var beam: SpotLight3D
var jets: Array[MeshInstance3D] = []
var _exhaust_mounts: Array[Vector3] = []
var _jet_power := 0.0
var _headlights: Array[SpotLight3D] = []
var _fog_lights: Array[SpotLight3D] = []
var _popups: Array[Node3D] = []
var _popup_rest: Array[Basis] = []
var _popup_tween: Tween
var _popup_open := 1.0
var _paired_beams := false
var _beam_target := 0.0
var _beam_weight := 0.0
var _lamp_vertices := PackedVector3Array()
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
var _paint_color := Color.WHITE
var _paint_id := CarCatalog.FACTORY_PAINT
var _wrecked := false
var _seen_impact := 0
var _body_jolt := Vector2.ZERO
var _jolt_age := 1.0
var _impact_sparks: CPUParticles3D
var _damage_smoke: CPUParticles3D
var _smoke_condition := RacerSim.Condition.HEALTHY
var _driver: Driver
var _aero: AeroVisual

func configure(car: CarSpec, paint: Color, close_view := true, with_beam := false, casts_shadow := true,
		paint_id := CarCatalog.FACTORY_PAINT, night_lighting := false) -> void:
	spec = car
	_casts_shadow = casts_shadow
	_paired_beams = night_lighting
	model = (car.model if close_view or car.race_model == null else car.race_model).instantiate()
	add_child(model)
	shell = model.find_child("Shell", true, false) as Node3D
	if shell:
		_shell_rest = shell.basis
		var into_parent := shell.get_parent_node_3d().global_basis.inverse() * global_basis
		_shell_roll_axis = (into_parent * Vector3.FORWARD).normalized()
		_shell_pitch_axis = (into_parent * Vector3.RIGHT).normalized()
	for corner in ["FL", "FR", "ML", "MR", "RL", "RR"]:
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
	CabinOpenings.prepare(model, spec.id, global_transform)
	_customize_materials(model)
	set_paint(paint, paint_id)
	_driver = Driver.new()
	_driver.name = "RaceDriver"
	(shell if shell else model).add_child(_driver)
	_driver.fit_exterior(spec, global_transform, model, casts_shadow)
	for side in ["L", "R"]:
		var lid := model.find_child("PopUp_" + side, true, false) as Node3D
		if lid:
			_popups.append(lid)
			_popup_rest.append(lid.basis)
	if night_lighting:
		_beam_target = 1.0 if with_beam else 0.0
		_beam_weight = _beam_target
		_build_night_beams(with_beam)
	elif with_beam:
		beam = SpotLight3D.new()
		beam.position = car.lamp_offset
		beam.rotation.x = deg_to_rad(-6.0)
		beam.light_color = Color("#d2e9ff")
		beam.light_energy = 6.0
		beam.spot_range = 34.0
		beam.spot_angle = 35.0
		beam.spot_angle_attenuation = 1.1
		add_child(beam)
	if car.aero:
		_aero = AeroVisual.new(model, night_lighting)
	else:
		_make_exhaust(car)
	apply_lights(true, false)
	_update_night_beams(0.0)


func _make_exhaust(car: CarSpec) -> void:
	var vortex := car.uses_overdrive()
	if vortex and _vortex_mesh == null:
		_vortex_mesh = _make_vortex()
	elif not vortex and _flame_mesh == null:
		_flame_mesh = _make_flame()
	for side: float in [-1.0, 1.0]:
		var glow := ShaderMaterial.new()
		glow.shader = NITRO_FLAME
		glow.set_shader_parameter("vortex", vortex)
		var jet := MeshInstance3D.new()
		jet.mesh = _vortex_mesh if vortex else _flame_mesh
		jet.position = Vector3(side * spec.exhaust_offset.x, spec.exhaust_offset.y, spec.exhaust_offset.z)
		if not vortex:
			glow.set_shader_parameter("flame_scale", FLAME_SCALE)
			glow.set_shader_parameter("phase", float(jet.get_instance_id() % 997) * 0.17)
			if shell:
				_exhaust_mounts.append(shell.to_local(to_global(jet.position)))
			# The shader projects the spill below and slightly ahead of the tip.
			jet.extra_cull_margin = maxf(0.7 * FLAME_SCALE, spec.exhaust_offset.y + 0.08)
		jet.material_override = glow
		jet.visible = false
		jet.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(jet)
		jets.append(jet)


func preview_wings(amount: float) -> void:
	if _aero:
		_aero.deploy(amount)


func _build_night_beams(local_car: bool) -> void:
	var warm := Color("#fff0d7") if not _popups.is_empty() else Color("#e7efff")
	for index in 2:
		var side := "L" if index == 0 else "R"
		var socket := model.find_child("Headlamp_" + side, true, false) as Node3D
		var offset := Vector3.ZERO if socket else _lens_center(index)
		var light := _spot(socket if socket else self, offset, warm, 78.0 if local_car else 54.0, 33.0, -3.8)
		_headlights.append(light)
		if local_car:
			var yellow := model.find_child("FogLamp_" + side, true, false) as Node3D
			if yellow:
				_fog_lights.append(_spot(yellow, Vector3.ZERO, Color("#ffd367"), 19.0, 49.0, -9.0))
	_lamp_vertices.clear()


func _lens_center(index: int) -> Vector3:
	var sign_x := -1.0 if index == 0 else 1.0
	var lo := Vector3(INF, INF, INF)
	var hi := -lo
	for point in _lamp_vertices:
		if point.x * sign_x <= 0.16:
			continue
		lo = lo.min(point)
		hi = hi.max(point)
	if is_finite(lo.x):
		return (lo + hi) * 0.5 + Vector3(0.0, 0.015, -0.08)
	return spec.lamp_offset + Vector3(sign_x * spec.collision_half_size.x * 0.77, 0.0, 0.0)


func _spot(parent: Node3D, offset: Vector3, tint: Color, reach: float, angle: float, pitch: float) -> SpotLight3D:
	var light := SpotLight3D.new()
	light.position = offset
	light.rotation_degrees.x = pitch
	light.light_color = tint
	light.spot_range = reach
	light.spot_angle = angle
	light.spot_angle_attenuation = 1.28
	light.spot_attenuation = 0.62
	light.light_specular = 0.25
	parent.add_child(light)
	return light


func prioritize_road_lights(weight: float) -> void:
	_beam_target = weight


func _update_night_beams(delta: float) -> void:
	if not _paired_beams:
		return
	_beam_weight = lerpf(_beam_weight, _beam_target, 1.0 - exp(-12.0 * delta))
	var level := _beam_weight * smoothstep(0.70, 1.0, _popup_open) if bool(_lamp_cache & 1) else 0.0
	var power := 15.0 if _lamp_cache & 4 else 4.6
	for light in _headlights:
		light.visible = level > 0.012
		light.light_energy = power * level
	for light in _fog_lights:
		light.visible = level > 0.012
		light.light_energy = 0.78 * level


func _set_popup_open(amount: float) -> void:
	_popup_open = amount
	for index in _popups.size():
		_popups[index].basis = _popup_rest[index] * Basis(Vector3.RIGHT, deg_to_rad(-62.0) * (1.0 - amount))

static func _make_flame() -> ArrayMesh:
	# One draw per pipe: axial flame, glow at the mouth and spill on the road.
	# UV2.x identifies the layer; the shader faces the first two to the camera.
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for layer in 3:
		for corner in [0, 1, 2, 2, 1, 3]:
			var uv := Vector2(corner & 1, corner >> 1)
			surface.set_uv(uv)
			surface.set_uv2(Vector2(layer, 0.0))
			surface.add_vertex(Vector3(uv.x - 0.5, 0.0, uv.y * FLAME_LENGTH) * FLAME_SCALE)
	surface.index()
	return surface.commit()

static func _make_vortex() -> ArrayMesh:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	const VORTEX_RINGS := [
		Vector2(0.0, 0.062), Vector2(0.024, 0.175), Vector2(0.077, 0.34),
		Vector2(0.15, 0.29), Vector2(0.26, 0.45), Vector2(0.36, 0.38),
		Vector2(0.47, RacerSim.VORTEX_RADIUS), Vector2(0.61, 0.44), Vector2(0.72, 0.36),
		Vector2(0.83, 0.32), Vector2(0.94, 0.18), Vector2(1.0, 0.01),
	]
	const SIDES := 14
	for row in VORTEX_RINGS.size() - 1:
		for side in SIDES:
			for corner: Vector2i in [
				Vector2i(side, row), Vector2i(side, row + 1), Vector2i(side + 1, row),
				Vector2i(side + 1, row), Vector2i(side, row + 1), Vector2i(side + 1, row + 1),
			]:
				var fraction := float(corner.x) / SIDES
				var ring: Vector2 = VORTEX_RINGS[corner.y]
				var radial := Vector3(cos(fraction * TAU), sin(fraction * TAU), 0.0)
				surface.set_normal(radial)
				surface.set_uv(Vector2(fraction, ring.x))
				var point := radial * ring.y + Vector3.BACK * (ring.x * RacerSim.VORTEX_LENGTH)
				point.y = point.y * 0.59 + 0.24 * ring.x
				surface.add_vertex(point)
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
	_paint_color = color
	_paint_id = id
	var finish: Dictionary = CarCatalog.GARAGE_PAINTS.get(id, {})
	for i in _paint_materials.size():
		CarCatalog.apply_paint_finish(_paint_materials[i], _paint_sources[i], color, finish)

func set_wrecked(wrecked: bool) -> void:
	if _wrecked == wrecked:
		return
	_wrecked = wrecked
	if wrecked:
		for material in _paint_materials:
			material.albedo_color = Color("#2a2525")
			material.roughness = 0.93
	else:
		set_paint(_paint_color, _paint_id)

func prepare_damage_effects(quality: int) -> void:
	var material := ShaderMaterial.new()
	material.shader = DAMAGE_SMOKE
	var puff := QuadMesh.new()
	puff.material = material
	_damage_smoke = CPUParticles3D.new()
	_damage_smoke.mesh = puff
	_damage_smoke.emitting = false
	_damage_smoke.hide()
	_damage_smoke.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_damage_smoke.local_coords = false
	_damage_smoke.direction = Vector3.UP
	_damage_smoke.spread = 32.0
	_damage_smoke.gravity = Vector3.UP * 0.55
	_damage_smoke.randomness = 0.48
	var passenger_side := -signf(spec.driver_eye.x)
	_damage_smoke.position = Vector3(passenger_side * spec.collision_half_size.x * 0.38,
		maxf(spec.lamp_offset.y + 0.16, spec.wheel_radius * 2.05), -spec.collision_half_size.y * 0.62)
	add_child(_damage_smoke)

	var glow := StandardMaterial3D.new()
	glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	glow.albedo_color = Color("#ffac4f")
	var shard := BoxMesh.new()
	shard.size = Vector3(0.035, 0.092, 0.035)
	shard.material = glow
	_impact_sparks = CPUParticles3D.new()
	_impact_sparks.mesh = shard
	_impact_sparks.emitting = false
	_impact_sparks.one_shot = true
	_impact_sparks.explosiveness = 0.96
	_impact_sparks.local_coords = false
	_impact_sparks.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_impact_sparks.amount = 14 if quality > 0 else 9
	_impact_sparks.lifetime = 0.29
	_impact_sparks.spread = 68.0
	_impact_sparks.gravity = Vector3.DOWN * 12.0
	_impact_sparks.initial_velocity_min = 3.0
	_impact_sparks.initial_velocity_max = 8.2
	add_child(_impact_sparks)

func warm_damage_effects(quality: int, condition := RacerSim.Condition.WRECKED) -> void:
	update_damage_smoke(condition, true, quality)
	_emit_contact_sparks(Vector3.RIGHT)

func stop_damage_effects() -> void:
	_damage_smoke.emitting = false
	_damage_smoke.hide()
	_impact_sparks.emitting = false
	_impact_sparks.hide()

func update_damage_smoke(condition: RacerSim.Condition, nearby: bool, quality: int) -> void:
	if not nearby or condition == RacerSim.Condition.HEALTHY:
		if _damage_smoke.emitting:
			_damage_smoke.emitting = false
			_damage_smoke.hide()
		return
	if _smoke_condition != condition:
		_smoke_condition = condition
		var light := condition == RacerSim.Condition.DAMAGED
		var wreck := condition == RacerSim.Condition.WRECKED
		_damage_smoke.amount = (9 if light else 19) + (5 if quality > 0 else 0)
		_damage_smoke.lifetime = 1.38 if light else 1.7
		_damage_smoke.initial_velocity_min = 1.05 if light else 1.25
		_damage_smoke.initial_velocity_max = 1.90 if light else 2.85
		var puff := _damage_smoke.mesh as QuadMesh
		var size := 1.05 if light else 1.65
		var color := Vector3(0.62, 0.65, 0.68) if light else Vector3(0.30, 0.30, 0.32)
		var opacity := 0.30 if light else 0.46
		if wreck:
			size = 2.05
			color = Vector3(0.18, 0.17, 0.17)
			opacity = 0.52
		puff.size = Vector2.ONE * size
		var material := puff.material as ShaderMaterial
		material.set_shader_parameter("puff_color", color)
		material.set_shader_parameter("puff_opacity", opacity)
	if not _damage_smoke.emitting:
		_damage_smoke.show()
		_damage_smoke.restart()
		_damage_smoke.emitting = true

func react_to_impact(sequence: int, kick: Vector3, show_sparks: bool) -> bool:
	if sequence <= _seen_impact:
		return false
	_seen_impact = sequence
	if kick.is_zero_approx():
		return false
	var local_kick := global_basis.inverse() * kick
	_body_jolt = -Vector2(local_kick.x, local_kick.z) * 0.10
	_jolt_age = 0.0
	if show_sparks and kick.length_squared() >= 0.32:
		_emit_contact_sparks(-local_kick)
	return true

func _emit_contact_sparks(toward_contact: Vector3) -> void:
	var edge := maxf(absf(toward_contact.x) / spec.collision_half_size.x,
		absf(toward_contact.z) / spec.collision_half_size.y)
	if edge <= 0.001:
		return
	_impact_sparks.position = toward_contact / edge
	_impact_sparks.position.y = spec.wheel_radius * 1.1
	_impact_sparks.direction = (Vector3.UP - toward_contact * 0.65).normalized()
	_impact_sparks.show()
	_impact_sparks.restart()
	_impact_sparks.emitting = true

func set_exterior_layers(layers: int) -> void:
	for mesh: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		mesh.layers = layers
	if _aero:
		_aero.set_layers(layers)
	for jet in jets:
		jet.layers = layers

func _assign_lamp(mesh_node: MeshInstance3D, index: int, base: StandardMaterial3D, name_hint: String) -> void:
	var is_front := not spec.headlight_material_key.is_empty() and spec.headlight_material_key.to_lower() in name_hint
	var is_rear := not spec.taillight_material_key.is_empty() and spec.taillight_material_key.to_lower() in name_hint
	var is_fog := not spec.foglight_material_key.is_empty() and spec.foglight_material_key.to_lower() in name_hint
	if not is_front and not is_rear and not is_fog:
		return
	var lamp := base.duplicate() as StandardMaterial3D
	lamp.emission_enabled = true
	mesh_node.set_surface_override_material(index, lamp)
	if is_fog:
		fog.append(lamp)
	elif is_front:
		head.append(lamp)
		if _paired_beams:
			var in_rig := global_transform.affine_inverse() * mesh_node.global_transform
			var vertices: PackedVector3Array = mesh_node.mesh.surface_get_arrays(index)[Mesh.ARRAY_VERTEX]
			for point in vertices:
				_lamp_vertices.append(in_rig * point)
	else:
		tail.append(lamp)

func apply_lights(lamps: bool, brake: bool, snap := false, vortex := false) -> void:
	var high_beam := vortex and _paired_beams
	lamps = lamps or high_beam
	var lamp_flags := int(lamps) | (int(brake) << 1) | (int(high_beam) << 2)
	if _lamp_cache == lamp_flags and not snap:
		return
	if not _popups.is_empty() and (snap or _lamp_cache < 0 or bool(_lamp_cache & 1) != lamps):
		var target := 1.0 if lamps else 0.0
		if _popup_tween:
			_popup_tween.kill()
		if snap or _lamp_cache < 0:
			_set_popup_open(target)
		else:
			_popup_tween = create_tween()
			_popup_tween.tween_method(_set_popup_open, _popup_open, target, 0.32).set_trans(Tween.TRANS_SINE)
	_lamp_cache = lamp_flags
	for lamp in head:
		lamp.emission_energy_multiplier = 9.0 if high_beam else (2.5 if lamps else 0.03)
		lamp.albedo_color = (Color("#fff0d3") if not _popups.is_empty() else Color("#f0ffff")) if lamps else Color("#779598")
	for lamp in fog:
		lamp.emission = Color("#ffc84b")
		lamp.emission_energy_multiplier = 1.35 if lamps else 0.02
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

func practice_snapshot() -> Array:
	return [_roll, _wheel_turn, _lean, _pitch, _seen_impact, _body_jolt, _jolt_age]

func restore_practice_snapshot(saved: Array, car: RacerSim.Car) -> void:
	_roll = saved[0]
	_wheel_turn = saved[1]
	_lean = saved[2]
	_pitch = saved[3]
	_seen_impact = saved[4]
	_body_jolt = saved[5]
	_jolt_age = saved[6]
	set_wrecked(car.wrecked())
	animate_drive(0.0, car)

func animate_drive(delta: float, car: RacerSim.Car) -> void:
	_driver.steer(car.turn, delta)
	var flying := car.flying()
	var speed := 0.0 if flying else car.wheel_speed
	_roll = wrapf(_roll - speed * delta / spec.wheel_radius, -PI, PI)
	var spin := Basis(spec.wheel_spin_axis.normalized(), _roll)
	for i in range(wheels.size()):
		wheels[i].basis = wheel_rest[i] * spin
	# Each front tire points along its own turning circle.
	_wheel_turn = lerpf(_wheel_turn, 0.0 if flying else _steering_target(car), 1.0 - exp(-delta * STEERING_RESPONSE))
	var tangent := tan(_wheel_turn)
	var turn_offset := _front_track * tangent / (2.0 * spec.wheelbase)
	for i in steering.size():
		var radius_scale := 1.0 + turn_offset if i == 0 else 1.0 - turn_offset
		var angle := clampf(atan2(tangent, radius_scale), -spec.steer_lock, spec.steer_lock)
		steering[i].basis = Basis(_steering_axes[i], -angle) * _steering_rest[i]
	_lean = lerpf(_lean, clampf(car.turn * absf(speed) * 0.005, -0.08, 0.08), minf(delta * 8.0, 1.0))
	var pitch := -0.03 if car.brake else (0.025 if car.boost else 0.0)
	_pitch = lerpf(_pitch, 0.0 if flying else pitch, minf(delta * 7.0, 1.0))
	if shell:
		var jolt := Vector2.ZERO
		if _jolt_age < 0.45:
			jolt = _body_jolt * (cos(_jolt_age * 22.0) * exp(-_jolt_age * 10.0))
			_jolt_age += delta
		shell.basis = Basis(_shell_roll_axis, _lean + jolt.x) * Basis(_shell_pitch_axis, _pitch + jolt.y) * _shell_rest
	if _aero:
		_aero.animate(delta, car)
	else:
		set_jets(car.boost, delta, car.velocity.length())
	apply_lights(car.lamps, car.brake, false, car.boost and car.vortex_unlocked())
	_update_night_beams(delta)

func set_jets(firing: bool, delta := 0.0, speed := 45.0) -> void:
	if _aero:
		_aero.set_rear(firing)
		return
	if spec.uses_overdrive():
		for jet in jets:
			jet.visible = firing
		return
	if not firing and _jet_power == 0.0:
		return
	# Replay seeks, practice resets and shader warm-up set the state immediately.
	var target := 1.0 if firing else 0.0
	_jet_power = target if delta <= 0.0 else move_toward(_jet_power, target, delta * (16.0 if firing else 9.0))
	var reach := lerpf(0.64, 1.0, smoothstep(0.0, 60.0, speed))
	for i in jets.size():
		var jet := jets[i]
		jet.visible = _jet_power > 0.0
		if shell:
			jet.position = to_local(shell.to_global(_exhaust_mounts[i]))
		var glow := jet.material_override as ShaderMaterial
		glow.set_shader_parameter("nozzle_height", jet.position.y)
		glow.set_shader_parameter("power", _jet_power)
		glow.set_shader_parameter("reach", reach)
