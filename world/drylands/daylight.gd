extends RefCounted

const HORIZON := preload("res://world/drylands/horizon.gdshader")


static func light(track: Node3D, panorama: Texture2D, sun: Vector3, direct: Color,
		energy: float, skylight: Color, haze: Color, density: float) -> void:
	var sky := ShaderMaterial.new()
	sky.shader = HORIZON
	sky.set_shader_parameter(&"panorama", panorama)
	sky.set_shader_parameter(&"sun", sun.normalized())
	# The solar meridian is 60% along each panoramic strip.
	sky.set_shader_parameter(&"heading", 0.60 - atan2(sun.z, sun.x) / TAU)
	sky.set_shader_parameter(&"earth", haze.darkened(0.55))
	for child in track.get_children():
		if child is WorldEnvironment:
			var air: Environment = child.environment
			air.sky.sky_material = sky
			air.ambient_light_color = skylight
			air.ambient_light_energy = 0.49
			air.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
			air.fog_light_color = haze
			air.fog_density = density
			air.fog_sun_scatter = 0.07
			air.fog_sky_affect = 0.0
		elif child is DirectionalLight3D:
			child.basis = Basis.looking_at(-sun.normalized(), Vector3.UP)
			child.light_color = direct
			child.light_energy = energy
			child.directional_shadow_max_distance = 166.0
			child.directional_shadow_blend_splits = true
