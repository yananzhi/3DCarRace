class_name DuskLighting
extends RefCounted

static func environment(parent: Node3D, showroom := false, quality := 1) -> void:
	var world := WorldEnvironment.new()
	var env := Environment.new()
	var atmosphere := ProceduralSkyMaterial.new()
	if showroom:
		atmosphere.sky_top_color = Color("#485367")
		atmosphere.sky_horizon_color = Color("#eeafa1")
		atmosphere.ground_bottom_color = Color("#161521")
		atmosphere.ground_horizon_color = Color("#a67a78")
	else:
		atmosphere.sky_top_color = Color("#413a55")
		atmosphere.sky_horizon_color = Color("#e89d76")
		atmosphere.ground_bottom_color = Color("#39262c")
		atmosphere.ground_horizon_color = Color("#bd7a68")
	atmosphere.sky_curve = 0.28
	atmosphere.sun_angle_max = 18.0
	var sky := Sky.new()
	sky.sky_material = atmosphere
	env.sky = sky
	env.background_mode = Environment.BG_COLOR if showroom else Environment.BG_SKY
	env.background_color = Color("#211b22")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("#dfcbda") if showroom else Color("#bd9fae")
	env.ambient_light_energy = 0.65 if showroom else 0.63
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	if not showroom:
		env.fog_enabled = true
		env.fog_density = 0.00135
		env.fog_light_color = Color("#a77376")
		env.fog_sky_affect = 0.15
	world.environment = env
	parent.add_child(world)
	if not showroom:
		var sun := DirectionalLight3D.new()
		sun.rotation_degrees = Vector3(-22, -142, 0)
		sun.light_color = Color("#ffe2bd")
		sun.light_energy = 0.97
		sun.shadow_enabled = quality > 0
		sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
		sun.directional_shadow_max_distance = 68.0
		parent.add_child(sun)

static func material(color: Color, metal := 0.0, rough := 0.78, glowing := false) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = rough
	mat.metallic = metal
	if glowing:
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	return mat

static func box(parent: Node3D, dimensions: Vector3, point: Vector3, mat: Material) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = dimensions
	var prop := MeshInstance3D.new()
	prop.mesh = mesh
	prop.material_override = mat
	prop.position = point
	parent.add_child(prop)
	return prop
