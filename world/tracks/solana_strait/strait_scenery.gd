extends RefCounted

const MeshKit := preload("res://world/tracks/solana_strait/strait_mesh.gd")
const Layout := preload("res://world/tracks/solana_strait/strait_layout.gd")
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


func build(course: RaceTrack, quality: int, portals: Vector2, outbound: Vector2, inbound: Vector2) -> void:
	var kit := MeshKit.new(course)
	var wind := MeshKit.tiled_texture(WIND)
	var road := ShaderMaterial.new()
	road.shader = RoadShader
	road.set_shader_parameter("aggregate", wind)
	road.set_shader_parameter("portals", portals)
	road.set_shader_parameter("rim", Vector2(outbound.y, inbound.x))
	road.set_shader_parameter("highway", Vector2(Layout.ROAD_HALF, Layout.SHOULDER))
	road.set_shader_parameter("coastal", Vector2(Layout.ISLAND_HALF, Layout.ISLAND_SHOULDER))
	kit.materials["road"] = road
	var lining := ShaderMaterial.new()
	lining.shader = LiningShader
	lining.set_shader_parameter("aggregate", wind)
	lining.set_shader_parameter("entry", portals.x)
	kit.materials["lining"] = lining

	_daylight(course, quality)
	Crossing.new().build(kit, portals, outbound, inbound)
	var coast := Coast.new()
	coast.build(kit, quality, portals, outbound, inbound, SUN)
	_sea(kit, coast.shoals, wind)
	kit.flush()
	var birds := Seabirds.new()
	course.add_child(birds)
	birds.populate(course, quality, outbound, inbound)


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
	sun.shadow_enabled = true
	# Keep the first cascade around the car; the outer cascades cover the approach to the next tower.
	if quality > 0:
		sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
		sun.directional_shadow_max_distance = 480.0
		sun.directional_shadow_split_1 = 0.055
		sun.directional_shadow_split_2 = 0.16
		sun.directional_shadow_split_3 = 0.42
	else:
		sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
		sun.directional_shadow_max_distance = 260.0
		sun.directional_shadow_split_1 = 0.10
	sun.directional_shadow_blend_splits = true
	sun.directional_shadow_fade_start = 0.65
	course.add_child(sun)


func _sea(kit: MeshKit, chart: Image, wind: Texture2D) -> void:
	var water := ShaderMaterial.new()
	water.shader = WaterShader
	water.set_shader_parameter("wind_map", wind)
	water.set_shader_parameter("shoals", ImageTexture.create_from_image(chart))
	water.set_shader_parameter("sun_direction", SUN.normalized())
	water.set_shader_parameter("chart_center", Layout.CHART_CENTER)
	water.set_shader_parameter("chart_size", Layout.CHART_SIZE)
	var sea := MeshInstance3D.new()
	sea.name = "StraitWater"
	var plane := PlaneMesh.new()
	plane.size = Vector2(7400, 6400)
	sea.mesh = plane
	sea.material_override = water
	sea.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	kit.track.add_child(sea)
