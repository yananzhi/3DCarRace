class_name DriveEffects
extends Node3D

const MARK_LIMIT := 320
const VISIBLE_MARK_LIMIT := 112
const MARK_RANGE := 78.0
const MARK_LIFETIME := 24.0
const MARK_REFRESH := 0.09
var marks: MultiMesh
var _mark_transforms: Array[Transform3D] = []
var _mark_dates := PackedFloat32Array()
var _next_mark := 0
var _mark_count := 0
var _clock := 0.0
var _refresh_at := 0.0
var _previous := Vector3(INF, 0, 0)
var _puffs: CPUParticles3D
var _puff_material: ShaderMaterial
var _dusty := false

func setup(quality: int) -> void:
	var tire_patch := PlaneMesh.new()
	tire_patch.size = Vector2(0.21, 1.0)
	var marks_node := MultiMeshInstance3D.new()
	marks_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	marks = MultiMesh.new()
	marks.transform_format = MultiMesh.TRANSFORM_3D
	marks.mesh = tire_patch
	marks.instance_count = VISIBLE_MARK_LIMIT
	marks.visible_instance_count = 0
	marks_node.multimesh = marks
	marks_node.material_override = DuskLighting.material(Color("#27222b"), 0, 0.92)
	add_child(marks_node)
	_mark_transforms.resize(MARK_LIMIT)
	_mark_dates.resize(MARK_LIMIT)

	_puffs = CPUParticles3D.new()
	_puffs.amount = 29 if quality > 0 else 15
	_puffs.lifetime = 0.58
	_puffs.randomness = 0.7
	_puffs.emitting = false
	_puffs.local_coords = false
	_puffs.gravity = Vector3(0, 1.55, 0)
	_puffs.direction = Vector3.UP
	_puffs.spread = 82.0
	_puffs.initial_velocity_min = 0.8
	_puffs.initial_velocity_max = 3.0
	_puffs.scale_amount_min = 0.48
	_puffs.scale_amount_max = 1.1
	_puffs.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	_puffs.emission_box_extents = Vector3(0.9, 0.04, 0.15)
	var smoke_quad := QuadMesh.new()
	smoke_quad.size = Vector2(1.25, 1.25)
	_puff_material = ShaderMaterial.new()
	_puff_material.shader = preload("res://game/tire_smoke.gdshader")
	smoke_quad.material = _puff_material
	_puffs.mesh = smoke_quad
	_puffs.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_puffs)

func warm_road_contact(pose: Transform3D) -> void:
	# A guardrail hit reaches the shoulder first. Draw a real tire mark and
	# dust emitter in the chase camera without recording either in the race.
	pose.origin += pose.basis.z * 3.0 + pose.basis.y * 0.035
	marks.set_instance_transform(0, pose)
	marks.visible_instance_count = 1
	_puffs.global_position = pose.origin + pose.basis.y * 0.16
	_puffs.preprocess = 0.12
	_puffs.restart()
	_puffs.emitting = true

func finish_contact_warmup() -> void:
	marks.visible_instance_count = 0
	_puffs.preprocess = 0.0
	_puffs.restart()
	_puffs.emitting = false

func update_drive(delta: float, car: RacerSim.Car, road_basis: Basis) -> void:
	_clock += delta
	var rear := car.position + road_basis.z * car.spec.wheelbase * 0.5
	_puffs.position = rear + road_basis.y * 0.14
	_puffs.rotation.y = car.yaw
	var speed_squared := car.velocity.length_squared()
	var skidding := not car.flying() and ((car.drifting and speed_squared > 170.0) or (car.dirt and speed_squared > 9.0))
	_puffs.emitting = skidding
	if skidding and car.dirt != _dusty:
		_dusty = car.dirt
		_puff_material.set_shader_parameter("puff_color",
			Vector3(0.69, 0.47, 0.31) if _dusty else Vector3(0.51, 0.39, 0.41))
	if skidding:
		_record_marks(car, road_basis, rear)
	else:
		_previous.x = INF
	if _clock >= _refresh_at:
		_refresh_at = _clock + MARK_REFRESH
		_refresh_visible_marks(car.position)


func _record_marks(car: RacerSim.Car, road_basis: Basis, rear: Vector3) -> void:
	if not is_finite(_previous.x) or rear.distance_squared_to(_previous) > 20.0:
		_previous = rear
		return
	var difference := rear - _previous
	var distance := difference.length()
	if distance < 0.57:
		return
	var right := road_basis.x * car.spec.collision_half_size.x * 0.84
	var midpoint := (rear + _previous) * 0.5
	var forward_axis := difference.normalized()
	var side_axis := road_basis.y.cross(forward_axis).normalized()
	var mark_basis := Basis(side_axis, forward_axis.cross(side_axis), forward_axis)
	for side: float in [-1.0, 1.0]:
		_mark_transforms[_next_mark] = Transform3D(
			mark_basis.scaled_local(Vector3(1.0, 1.0, distance + 0.10)),
			midpoint + right * side + road_basis.y * 0.028)
		_mark_dates[_next_mark] = _clock
		_next_mark = (_next_mark + 1) % MARK_LIMIT
		_mark_count = mini(_mark_count + 1, MARK_LIMIT)
	_previous = rear


func _refresh_visible_marks(position: Vector3) -> void:
	# A MultiMesh culls the batch as a whole. Upload only nearby, recent marks.
	var visible_count := 0
	for age in _mark_count:
		var index := posmod(_next_mark - 1 - age, MARK_LIMIT)
		if _clock - _mark_dates[index] >= MARK_LIFETIME:
			_mark_count = age
			break
		var transform := _mark_transforms[index]
		if transform.origin.distance_squared_to(position) > MARK_RANGE * MARK_RANGE:
			continue
		marks.set_instance_transform(visible_count, transform)
		visible_count += 1
		if visible_count == VISIBLE_MARK_LIMIT:
			break
	marks.visible_instance_count = visible_count
