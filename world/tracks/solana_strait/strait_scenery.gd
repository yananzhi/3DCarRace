extends RefCounted

const MeshKit := preload("res://world/tracks/solana_strait/strait_mesh.gd")
const Crossing := preload("res://world/tracks/solana_strait/strait_crossing.gd")
const Coast := preload("res://world/tracks/solana_strait/strait_coast.gd")
const Seabirds := preload("res://world/tracks/solana_strait/strait_seabirds.gd")
const SkyShader := preload("res://world/tracks/solana_strait/trade_sky.gdshader")
const WaterShader := preload("res://world/tracks/solana_strait/strait_water.gdshader")
const RoadShader := preload("res://world/tracks/solana_strait/strait_road.gdshader")
const LiningShader := preload("res://world/tracks/solana_strait/strait_lining.gdshader")
const WIND := preload("res://world/tracks/solana_strait/surface_detail.png")
const CLOUDS := preload("res://world/tracks/solana_strait/trade_clouds.png")
const SUN := Vector3(0.81, 0.55, -0.29)


func build(course: RaceTrack, quality: int, portals: Vector2, bridge: Vector2) -> void:
	var kit := MeshKit.new(course)
	var wind := MeshKit.tiled_texture(WIND)
	var road := ShaderMaterial.new()
	road.shader = RoadShader
	road.set_shader_parameter("aggregate", wind)
	road.set_shader_parameter("portals", portals)
	road.set_shader_parameter("road_half", course.half_width_at(0))
	kit.materials["road"] = road
	var lining := ShaderMaterial.new()
	lining.shader = LiningShader
	lining.set_shader_parameter("aggregate", wind)
	lining.set_shader_parameter("entry", portals.x)
	kit.materials["lining"] = lining

	_daylight(course, quality)
	Crossing.new().build(kit, portals, bridge)
	var coast := Coast.new()
	coast.build(kit, quality, portals, bridge, SUN)
	_sea(kit, coast.shoals, wind)
	kit.flush()
	var birds := Seabirds.new()
	course.add_child(birds)
	birds.populate(course, quality)


func _daylight(course: RaceTrack, quality: int) -> void:
	var sky_material := ShaderMaterial.new()
	sky_material.shader = SkyShader
	sky_material.set_shader_parameter("cloud_bank", CLOUDS)
	sky_material.set_shader_parameter("sun_direction", SUN.normalized())
	var sky := Sky.new()
	sky.sky_material = sky_material
	var env := Environment.new()
	env.sky = sky
	env.background_mode = Environment.BG_SKY
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("#cadce6")
	env.ambient_light_energy = 0.43
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	env.fog_enabled = true
	env.fog_light_color = Color("#a8d4e0")
	env.fog_density = 0.00036
	env.fog_sun_scatter = 0.08
	env.fog_sky_affect = 0.0
	var world := WorldEnvironment.new()
	world.environment = env
	course.add_child(world)
	var sun := DirectionalLight3D.new()
	sun.basis = Basis.looking_at(-SUN.normalized(), Vector3.UP)
	sun.light_color = Color("#fff3da")
	sun.light_energy = 0.85
	# Even the short low-quality shadow covers the player's car under the tunnel roof.
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS if quality > 0 else DirectionalLight3D.SHADOW_ORTHOGONAL
	sun.directional_shadow_max_distance = 105.0 if quality > 0 else 24.0
	course.add_child(sun)


func _sea(kit: MeshKit, chart: Image, wind: Texture2D) -> void:
	var water := ShaderMaterial.new()
	water.shader = WaterShader
	water.set_shader_parameter("wind_map", wind)
	water.set_shader_parameter("shoals", ImageTexture.create_from_image(chart))
	water.set_shader_parameter("sun_direction", SUN.normalized())
	for cut: Array in [["entry_cut", 126.0, 242.0], ["exit_cut", 462.0, 596.0]]:
		var a := kit.point(cut[1])
		var b := kit.point(cut[2])
		water.set_shader_parameter(cut[0], Vector4(a.x, a.z, b.x, b.z))
	var sea := MeshInstance3D.new()
	sea.name = "StraitWater"
	var plane := PlaneMesh.new()
	plane.size = Vector2(4200, 4200)
	sea.mesh = plane
	sea.material_override = water
	sea.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	kit.track.add_child(sea)
