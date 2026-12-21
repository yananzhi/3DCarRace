extends RefCounted
## The two exterior LODs share the same pivots. Drive them from simulation
## progress so a snapshot correction can reverse a partial deployment.

const COLD_JET := preload("res://game/cold_jet.gdshader")
const QUAD := [0, 1, 2, 2, 1, 3]
static var _jet_mesh: ArrayMesh

class Wing:
	var side: float
	var root: Node3D
	var tip: Node3D
	var fin: Node3D
	var flap: Node3D
	var fan: Node3D
	var root_home: Vector3
	var tip_home: Vector3
	var trail: Node3D
	var jet: MeshInstance3D
	var nose_jet: MeshInstance3D
	var mist: CPUParticles3D
	var force := 0.0

	func _init(model: Node3D, key: String) -> void:
		side = -1.0 if key == "L" else 1.0
		root = model.find_child("WingRoot_" + key, true, false)
		tip = model.find_child("WingTip_" + key, true, false)
		fin = model.find_child("Fin_" + key, true, false)
		flap = model.find_child("Flap_" + key, true, false)
		fan = model.find_child("Fan_" + key, true, false)
		trail = model.find_child("WingTrail_" + key, true, false)
		root_home = root.position
		tip_home = tip.position

	func deploy(amount: float) -> void:
		fin.rotation.z = -side * deg_to_rad(112.0) * smoothstep(0.0, 0.4, amount)
		root.position = root_home + Vector3.UP * 0.115 * smoothstep(0.12, 0.38, amount)
		root.rotation.y = side * deg_to_rad(75.0) * smoothstep(0.22, 0.82, amount)
		tip.position = tip_home + Vector3.BACK * 1.12 * smoothstep(0.48, 1.0, amount)

	func follow_load(lift: float, lateral: float, pitch: float, stopping: float, weight: float) -> void:
		# Bend the outer panel upwards under load and bank on opposite ailerons.
		tip.rotation.x = lerpf(tip.rotation.x, -deg_to_rad(3.4) * lift, weight)
		var deflection := clampf(lateral * side * 21.0 + stopping * 13.0 - pitch * 29.0, -26.0, 26.0)
		flap.rotation.z = lerpf(flap.rotation.z, -side * deg_to_rad(deflection), weight)

var _wings: Array[Wing] = []
var _hubs: Array[Node3D] = []
var _hub_heights := PackedFloat32Array()
var _rear: Array[MeshInstance3D] = []
var _lift: Array[MeshInstance3D] = []
var _shell: Node3D
var _shell_height: float
var _brake: Node3D
var _brake_amount := 0.0
var _suction := 0.0
var _fan_angle := 0.0
var _deployment := -1.0
var _trails: MeshInstance3D
var _ribbons := ImmediateMesh.new()
var _path: Array[Vector3] = []
var _jet_light: OmniLight3D
var _wash: MeshInstance3D
var _wash_material := ShaderMaterial.new()
var _wash_age := 1.0
var _above_ground := false
var _previous_position := Vector3.ZERO
var _lift_load := 0.0

func _init(model: Node3D, night: bool) -> void:
	if _jet_mesh == null:
		_jet_mesh = _make_jet()
	_shell = model.find_child("Shell", true, false)
	_shell_height = _shell.position.y
	_brake = model.find_child("AirBrake", true, false)
	for side in ["L", "R"]:
		var wing := Wing.new(model, side)
		var socket := model.find_child("JetSide_" + side, true, false) as Node3D
		wing.jet = _jet(socket)
		wing.nose_jet = _jet(model.find_child("JetFront_" + side, true, false))
		wing.mist = _mist(socket)
		_wings.append(wing)
	for corner in ["FL", "FR", "RL", "RR"]:
		var gear := model.find_child("Gear_" + corner, true, false) as Node3D
		_hubs.append(gear)
		_hub_heights.append(gear.position.y)
		_lift.append(_jet(model.find_child("JetDown_" + corner, true, false)))
	for i in range(1, 5):
		_rear.append(_jet(model.find_child("JetRear_%d" % i, true, false)))
	_trails = MeshInstance3D.new()
	_trails.mesh = _ribbons
	_trails.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var vapor := StandardMaterial3D.new()
	vapor.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	vapor.cull_mode = BaseMaterial3D.CULL_DISABLED
	vapor.vertex_color_use_as_albedo = true
	vapor.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_trails.material_override = vapor
	model.add_child(_trails)
	_wash = MeshInstance3D.new()
	var apron := PlaneMesh.new()
	apron.size = Vector2(10.0, 10.0)
	_wash.mesh = apron
	_wash_material.shader = preload("res://game/air_wash.gdshader")
	_wash.material_override = _wash_material
	_wash.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_wash.top_level = true
	_wash.hide()
	model.add_child(_wash)
	if night:
		_jet_light = OmniLight3D.new()
		_jet_light.omni_range = 3.4
		_jet_light.light_color = Color("#92ddff")
		_jet_light.light_specular = 0.32
		_jet_light.hide()
		model.add_child(_jet_light)

func set_layers(layers: int) -> void:
	for wing in _wings:
		wing.mist.layers = layers

func deploy(amount: float) -> void:
	if is_equal_approx(_deployment, amount):
		return
	_deployment = amount
	for wing in _wings:
		wing.deploy(amount)

func animate(delta: float, car: RacerSim.Car) -> void:
	var state := car.aero
	var active := not car.wrecked() and not car.retired
	var speed := car.velocity.length()
	var airborne := active and state.airborne
	deploy(state.wings if active else 0.0)
	var response := 1.0 - exp(-delta * 16.0)
	_suction = lerpf(_suction, 1.0 if active and state.suction else 0.0, response)
	_shell.position.y = _shell_height - 0.04 * _suction
	_brake_amount = lerpf(_brake_amount, 1.0 if active and car.brake else 0.0, response)
	_brake.rotation.x = -deg_to_rad(35.0) * _brake_amount
	var fan_speed := 28.0 if state.charging else 0.0
	_fan_angle = fposmod(_fan_angle + delta * (fan_speed + 66.0 * _suction), TAU)
	var raised := smoothstep(0.0, 1.5, state.altitude) if airborne else 0.0
	var panel := smoothstep(0.8, 1.0, _deployment) if airborne else 0.0
	var lift := clampf(speed * speed / 5700.0 + 0.46 * absf(state.roll), 0.0, 1.35)
	_lift_load = lerpf(_lift_load, lift * panel, response)
	var jet_length := minf(2.2, state.altitude + 0.18) if airborne and (state.landing or state.pressure > 0.0) else 0.0
	for i in _hubs.size():
		_hubs[i].position.y = _hub_heights[i] + 0.095 * raised
		_show_jet(_lift[i], 0.29, jet_length * (1.0 - smoothstep(2.0, 5.0, state.altitude)))
	set_rear(car.boost and active)
	for wing in _wings:
		wing.fan.rotation.y = _fan_angle * wing.side
		wing.follow_load(_lift_load, state.thrust * panel, state.pitch * panel, _brake_amount * panel, response)
		# Thrust right throws a jet out of the left side and vice versa.
		var target := maxf(0.0, -wing.side * state.thrust) if active and state.pressure > 0.0 else 0.0
		if active and state.dash * wing.side < 0.0:
			target = 1.5
		wing.force = move_toward(wing.force, target, delta * (18.0 if target > wing.force else 6.0))
		# During a dash both valves translate the car. Turn-in favours the
		# nose, with the aft nozzle taking more of the load as the bank settles.
		var bank := smoothstep(0.0, 0.62, absf(state.roll))
		var front := 0.92 if state.dash != 0 else lerpf(0.83, 0.41, bank)
		var reach := sqrt(wing.force) * 3.6
		_show_jet(wing.nose_jet, 0.22 + wing.force * 0.11, reach * front)
		_show_jet(wing.jet, 0.27 + wing.force * 0.17, reach * (0.89 + bank * 0.16))
		wing.mist.emitting = wing.force > 0.13
	if _jet_light:
		var side := _wings[1].force - _wings[0].force
		_jet_light.position = Vector3(signf(side)*1.38,0.61,0.4) if absf(side) > 0.12 else Vector3(0,0.52,2.89)
		_jet_light.light_energy = 1.55 * maxf(absf(side),float(car.boost))
		_jet_light.visible = active and _jet_light.light_energy > 0.1
	_landing_wash(delta, airborne, active)
	_update_wakes(airborne and _deployment > 0.88 and speed > 38.0, state.roll)

func _landing_wash(delta: float, airborne: bool, active: bool) -> void:
	var pose := _shell.get_parent_node_3d().global_transform
	if _above_ground and not airborne and active and pose.origin.distance_squared_to(_previous_position) < 144.0:
		# Anchor the spreading cloud where the wheels touched, not on the car.
		_wash.global_transform = pose.translated_local(Vector3.UP * 0.075)
		_wash_age = 0.0
	_above_ground = airborne
	_previous_position = pose.origin
	if _wash_age < 1.0:
		_wash_age = minf(1.0, _wash_age + delta / 0.40)
		_wash_material.set_shader_parameter("age", _wash_age)
		_wash.visible = _wash_age < 1.0

func set_rear(on: bool) -> void:
	for plume in _rear:
		_show_jet(plume, 0.31, 3.8 if on else 0.0)

static func _show_jet(plume: MeshInstance3D, width: float, reach: float) -> void:
	plume.visible = reach > 0.05
	if plume.visible:
		plume.scale = Vector3(width, width, reach)

# Keep the wake in world space as the plane banks. Both ribbons share one draw.
func _update_wakes(on: bool, roll: float) -> void:
	if not on:
		_trails.hide()
		_path.clear()
		return
	var left := _wings[0].trail.global_position
	if not _path.is_empty() and left.distance_squared_to(_path[0]) > 225.0:
		_path.clear()
	if _path.size() < 4 or left.distance_squared_to(_path[2]) >= 1.0:
		_path.push_front(_wings[1].trail.global_position)
		_path.push_front(left)
		if _path.size() > 30:
			_path.resize(30)
	else:
		_path[0] = left
		_path[1] = _wings[1].trail.global_position
	if _path.size() < 4:
		return
	var local := _trails.global_transform.affine_inverse()
	var opacity := 0.25 + minf(absf(roll), 0.42)
	_ribbons.clear_surfaces()
	_ribbons.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	for index in 2:
		for i in range(0, _path.size() - 2, 2):
			if _path[i + index].distance_squared_to(_path[index]) > 81.0:
				break
			for offset: int in QUAD:
				var sample := _path[i + index + (offset & 2)]
				var point := local * sample
				var distance := sample.distance_to(_path[index])
				var fade := 1.0 - smoothstep(0.0, 9.0, distance)
				var width := 0.018 + 0.005 * distance
				_ribbons.surface_set_color(Color(0.80, 0.94, 1.0, opacity * fade))
				_ribbons.surface_add_vertex(point + Vector3.RIGHT * (width if offset & 1 else -width))
	_trails.show()
	_ribbons.surface_end()

static func _make_jet() -> ArrayMesh:
	var material := ShaderMaterial.new()
	material.shader = COLD_JET
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	surface.set_material(material)
	const SIDES := 12
	const RINGS := 10
	for ring in RINGS:
		for side in SIDES:
			for offset: int in QUAD:
				var u := float(side + (offset & 1)) / SIDES
				var v := float(ring + (offset >> 1)) / RINGS
				var radial := Vector3(cos(u * TAU), sin(u * TAU), 0.0)
				surface.set_normal((radial + Vector3.BACK * 0.15).normalized())
				surface.set_uv(Vector2(u, v))
				surface.add_vertex(radial + Vector3.FORWARD * v)
	surface.index()
	return surface.commit()

func _jet(socket: Node3D) -> MeshInstance3D:
	var plume := MeshInstance3D.new()
	plume.mesh = _jet_mesh
	plume.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	plume.hide()
	socket.add_child(plume)
	return plume

static func _mist(socket: Node3D) -> CPUParticles3D:
	var material := ShaderMaterial.new()
	material.shader = preload("res://game/tire_smoke.gdshader")
	material.set_shader_parameter("puff_color", Vector3(0.86, 0.96, 1.0))
	material.set_shader_parameter("puff_opacity", 0.22)
	var puff := QuadMesh.new()
	puff.size = Vector2(0.65, 0.65)
	puff.material = material
	var mist := CPUParticles3D.new()
	mist.mesh = puff
	mist.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mist.emitting = false
	mist.local_coords = false
	mist.amount = 20
	mist.lifetime = 0.11
	mist.randomness = 0.36
	mist.spread = 10.0
	mist.direction = Vector3.FORWARD
	mist.gravity = Vector3.UP
	mist.initial_velocity_min = 16.0
	mist.initial_velocity_max = 26.0
	socket.add_child(mist)
	return mist
