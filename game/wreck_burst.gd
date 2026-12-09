extends Node3D

const FLASH_TIME := 0.28
const EFFECT_TIME := 2.5
const SMOKE := preload("res://game/tire_smoke.gdshader")

var _flash: MeshInstance3D
var _flash_material: StandardMaterial3D
var _road_glow: MeshInstance3D
var _glow_material: StandardMaterial3D
var _sparks: CPUParticles3D
var _smoke: CPUParticles3D
var _age := 0.0
var _size := 1.0


func setup(quality: int) -> void:
	var gradient := Gradient.new()
	gradient.offsets = PackedFloat32Array([0.0, 0.25, 0.52, 1.0])
	gradient.colors = PackedColorArray([Color("#fff7df"), Color("#ffd589"), Color("#ec632087"), Color("#ee310000")])
	var sprite := GradientTexture2D.new()
	sprite.gradient = gradient
	sprite.width = 64
	sprite.height = 64
	sprite.fill = GradientTexture2D.FILL_RADIAL
	sprite.fill_from = Vector2(0.5, 0.5)
	sprite.fill_to = Vector2(1.0, 0.5)
	_flash_material = StandardMaterial3D.new()
	_flash_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_flash_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_flash_material.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_flash_material.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	_flash_material.albedo_texture = sprite
	var flash_mesh := QuadMesh.new()
	flash_mesh.material = _flash_material
	_flash = MeshInstance3D.new()
	_flash.mesh = flash_mesh
	_flash.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_flash)

	# Additive light on the road avoids switching every nearby material to a
	# new positional-light shader when an explosion starts.
	_glow_material = _flash_material.duplicate() as StandardMaterial3D
	_glow_material.billboard_mode = BaseMaterial3D.BILLBOARD_DISABLED
	var glow_mesh := PlaneMesh.new()
	glow_mesh.size = Vector2(9.0, 9.0)
	_road_glow = MeshInstance3D.new()
	_road_glow.mesh = glow_mesh
	_road_glow.material_override = _glow_material
	_road_glow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_road_glow)

	var spark_mesh := QuadMesh.new()
	var spark_material := _flash_material.duplicate() as StandardMaterial3D
	spark_material.billboard_keep_scale = true
	spark_material.albedo_color = Color("#ffe196")
	spark_mesh.material = spark_material
	_sparks = _emitter(spark_mesh, 26 if quality > 0 else 16, 0.72)
	_sparks.direction = Vector3.UP
	_sparks.spread = 132.0
	_sparks.gravity = Vector3.DOWN * 8.5
	_sparks.initial_velocity_min = 4.0
	_sparks.initial_velocity_max = 13.0
	_sparks.scale_amount_min = 0.08
	_sparks.scale_amount_max = 0.24

	var smoke_mesh := QuadMesh.new()
	var smoke_material := ShaderMaterial.new()
	smoke_material.shader = SMOKE
	smoke_material.set_shader_parameter("puff_color", Vector3(0.19, 0.16, 0.15))
	smoke_material.set_shader_parameter("puff_opacity", 0.34)
	smoke_mesh.material = smoke_material
	_smoke = _emitter(smoke_mesh, 31 if quality > 0 else 18, 1.85)
	_smoke.explosiveness = 0.70
	_smoke.gravity = Vector3.UP * 1.25
	_smoke.direction = Vector3.UP
	_smoke.spread = 76.0
	_smoke.initial_velocity_min = 1.2
	_smoke.initial_velocity_max = 4.2
	_smoke.scale_amount_min = 1.25
	_smoke.scale_amount_max = 2.85
	stop()


func _emitter(mesh: Mesh, amount: int, lifetime: float) -> CPUParticles3D:
	var particles := CPUParticles3D.new()
	particles.mesh = mesh
	particles.amount = amount
	particles.lifetime = lifetime
	particles.one_shot = true
	particles.explosiveness = 0.96
	particles.emitting = false
	particles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(particles)
	return particles


func burst(at: Vector3, size: float, up: Vector3) -> void:
	global_position = at
	_size = size
	_age = 0.0
	show()
	_flash.show()
	_flash.position = Vector3.UP * (_size * 0.8)
	_flash.scale = Vector3.ONE * (_size * 2.6)
	_flash_material.albedo_color = Color.WHITE
	_road_glow.position = up * 0.065
	_road_glow.basis = Basis(Quaternion(Vector3.UP, up))
	_road_glow.show()
	_glow_material.albedo_color = Color(1.0, 0.71, 0.38, 0.65)
	_sparks.position = _flash.position
	_smoke.position = _flash.position
	_sparks.restart()
	_sparks.emitting = true
	_smoke.restart()
	_smoke.emitting = true
	set_process(true)

func stop() -> void:
	_sparks.emitting = false
	_smoke.emitting = false
	hide()
	set_process(false)

func _process(delta: float) -> void:
	_age += delta
	if _age >= EFFECT_TIME:
		stop()
	elif _age < FLASH_TIME:
		var progress := _age / FLASH_TIME
		_flash.scale = Vector3.ONE * (_size * lerpf(2.6, 7.0, progress))
		_flash_material.albedo_color = Color(1.0, 1.0, 1.0, (1.0 - progress) * (1.0 - progress))
		_glow_material.albedo_color.a = 0.65 * (1.0 - progress)
	else:
		_flash.hide()
		_road_glow.hide()
