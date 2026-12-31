extends RefCounted

const SKY_SHADER := preload("res://world/tracks/twilight_ridge/twilight_sunset.gdshader")
const SUN_DIRECTION := Vector3(0.817, 0.127, -0.562)


static func build(track: Node3D, quality: int) -> void:
	var sky_material := ShaderMaterial.new()
	sky_material.shader = SKY_SHADER
	sky_material.set_shader_parameter("sun_direction", SUN_DIRECTION.normalized())
	sky_material.set_shader_parameter("cloud_sky", preload("res://world/tracks/twilight_ridge/assets/sky/evening.jpg"))
	var sky := Sky.new()
	sky.sky_material = sky_material
	var scene_light := Environment.new()
	scene_light.sky = sky
	scene_light.background_mode = Environment.BG_SKY
	scene_light.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	# Cool skylight keeps the shaded road neutral under warm grazing light.
	scene_light.ambient_light_color = Color("#91b0dd")
	scene_light.ambient_light_energy = 0.67
	scene_light.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	scene_light.fog_enabled = true
	scene_light.fog_density = 0.00164
	scene_light.fog_light_color = Color("#b49791")
	# Keep the sunward slopes out of town from washing out against the baked mesas.
	scene_light.fog_sun_scatter = 0.055
	scene_light.fog_sky_affect = 0.035
	var atmosphere := WorldEnvironment.new()
	atmosphere.environment = scene_light
	track.add_child(atmosphere)

	var sun := DirectionalLight3D.new()
	sun.basis = Basis.looking_at(-SUN_DIRECTION, Vector3.UP)
	sun.light_color = Color("#ffca8a")
	sun.light_energy = 1.32
	sun.shadow_enabled = quality > 0
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.directional_shadow_split_1 = 0.24
	sun.directional_shadow_blend_splits = true
	sun.directional_shadow_fade_start = 0.72
	sun.directional_shadow_max_distance = 138.0
	track.add_child(sun)
