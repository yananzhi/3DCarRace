extends RefCounted

const SKY_SHADER := preload("res://world/tracks/twilight_ridge/twilight_sunset.gdshader")
const SUN_DIRECTION := Vector3(0.817, 0.127, -0.562)


static func build(track: Node3D, quality: int) -> void:
	var sky_material := ShaderMaterial.new()
	sky_material.shader = SKY_SHADER
	sky_material.set_shader_parameter("sun_direction", SUN_DIRECTION.normalized())
	var sky := Sky.new()
	sky.sky_material = sky_material
	var scene_light := Environment.new()
	scene_light.sky = sky
	scene_light.background_mode = Environment.BG_SKY
	scene_light.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	scene_light.ambient_light_color = Color("#c3bddf")
	scene_light.ambient_light_energy = 0.60
	scene_light.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	scene_light.fog_enabled = true
	scene_light.fog_density = 0.00142
	scene_light.fog_light_color = Color("#b4879b")
	scene_light.fog_sun_scatter = 0.22
	scene_light.fog_sky_affect = 0.07
	var atmosphere := WorldEnvironment.new()
	atmosphere.environment = scene_light
	track.add_child(atmosphere)

	var sun := DirectionalLight3D.new()
	sun.basis = Basis.looking_at(-SUN_DIRECTION, Vector3.UP)
	sun.light_color = Color("#ffd39b")
	sun.light_energy = 1.25
	sun.shadow_enabled = quality > 0
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.directional_shadow_max_distance = 101.0
	track.add_child(sun)
