class_name DriveEffects
extends Node3D

const MARK_LIMIT := 320
var marks: MultiMesh
var mark_at := 0
var previous := Vector3(INF, 0, 0)
var puffs: CPUParticles3D
var puff_material: ShaderMaterial
var _dusty := false
var trail_y := 0.028

func setup(quality: int) -> void:
	var tire_patch := BoxMesh.new()
	tire_patch.size = Vector3(0.21, 0.004, 1.0)
	var marks_node := MultiMeshInstance3D.new()
	marks_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	marks = MultiMesh.new()
	marks.transform_format = MultiMesh.TRANSFORM_3D
	marks.mesh = tire_patch
	marks.instance_count = MARK_LIMIT
	marks.visible_instance_count = 0
	marks_node.multimesh = marks
	marks_node.material_override = DuskLighting.material(Color("#27222b"), 0, 0.92)
	add_child(marks_node)

	puffs = CPUParticles3D.new()
	puffs.amount = 29 if quality > 0 else 15
	puffs.lifetime = 0.58
	puffs.randomness = 0.7
	puffs.emitting = false
	puffs.local_coords = false
	puffs.gravity = Vector3(0, 1.55, 0)
	puffs.direction = Vector3.UP
	puffs.spread = 82.0
	puffs.initial_velocity_min = 0.8
	puffs.initial_velocity_max = 3.0
	puffs.scale_amount_min = 0.48
	puffs.scale_amount_max = 1.1
	puffs.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	puffs.emission_box_extents = Vector3(0.9, 0.04, 0.15)
	var smoke_quad := QuadMesh.new()
	smoke_quad.size = Vector2(1.25, 1.25)
	puff_material = ShaderMaterial.new()
	puff_material.shader = preload("res://game/tire_smoke.gdshader")
	smoke_quad.material = puff_material
	puffs.mesh = smoke_quad
	puffs.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(puffs)

func update_drive(_delta: float, car: RacerSim.Car, road_basis: Basis) -> void:
	var rear := car.position + road_basis.z * car.spec.wheelbase * 0.5
	puffs.position = rear + road_basis.y * 0.14
	puffs.rotation.y = car.yaw
	var speed_squared := car.velocity.length_squared()
	var skidding := (car.drifting and speed_squared > 170.0) or (car.dirt and speed_squared > 9.0)
	puffs.emitting = skidding
	if skidding and car.dirt != _dusty:
		_dusty = car.dirt
		puff_material.set_shader_parameter("puff_color",
			Vector3(0.69, 0.47, 0.31) if _dusty else Vector3(0.51, 0.39, 0.41))
	if not skidding:
		previous.x = INF
		return
	if not is_finite(previous.x) or rear.distance_squared_to(previous) > 20.0:
		previous = rear
		return
	var difference := rear - previous
	var distance := difference.length()
	if distance < 0.57:
		return
	var right := road_basis.x * car.spec.collision_half_size.x * 0.84
	var midpoint := (rear + previous) * 0.5
	var forward_axis := difference.normalized()
	var side_axis := road_basis.y.cross(forward_axis).normalized()
	var mark_basis := Basis(side_axis, forward_axis.cross(side_axis), forward_axis)
	for side: float in [-1.0, 1.0]:
		var t := Transform3D(mark_basis.scaled_local(Vector3(1.0, 1.0, distance + 0.10)), midpoint + right * side + road_basis.y * trail_y)
		marks.set_instance_transform(mark_at % MARK_LIMIT, t)
		mark_at += 1
	marks.visible_instance_count = mini(mark_at, MARK_LIMIT)
	previous = rear
