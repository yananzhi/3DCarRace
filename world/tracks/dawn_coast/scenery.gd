extends RefCounted

const Kit := preload("res://world/tracks/solana_strait/strait_mesh.gd")
const Geo := preload("res://world/tracks/dawn_coast/geography.gd")
const Terrain := preload("res://world/tracks/dawn_coast/terrain.gd")
const Highway := preload("res://world/tracks/dawn_coast/highway.gd")
const WindFarm := preload("res://world/tracks/dawn_coast/wind_farm.gd")
const Foreshore := preload("res://world/tracks/dawn_coast/foreshore.gd")
const Beach := preload("res://world/tracks/dawn_coast/beach_props.gd")
const Groves := preload("res://world/tracks/dawn_coast/groves.gd")
const SUN := Vector3(0.42, 0.40, -0.815)


func build(track: RaceTrack, quality: int) -> void:
	_morning(track, quality)
	var kit := Kit.new(track)
	var grains := Kit.tiled_texture(preload("res://world/tracks/solana_strait/surface_detail.png"))
	var terrain := Terrain.new()
	terrain.bake(track)
	var ground := ShaderMaterial.new()
	ground.shader = preload("res://world/tracks/dawn_coast/ground.gdshader")
	ground.set_shader_parameter("grass_tex", Kit.tiled_texture(preload("res://world/tracks/dawn_coast/leafy_grass.jpg")))
	ground.set_shader_parameter("sand_tex", Kit.tiled_texture(preload("res://world/tracks/dawn_coast/sand_02.jpg")))
	var stone := Kit.tiled_texture(preload("res://world/tracks/solana_strait/cliff_face.jpg"))
	ground.set_shader_parameter("cliff_tex", stone)
	ground.set_shader_parameter("grain", Kit.tiled_texture(preload("res://world/tracks/solana_strait/coast_grain.png")))
	terrain.draw(track, ground)
	_surf(track, grains)
	var asphalt := ShaderMaterial.new()
	asphalt.shader = preload("res://world/tracks/dawn_coast/surface.gdshader")
	asphalt.set_shader_parameter("grain", grains)
	asphalt.set_shader_parameter("circuit_length", track.length)
	Highway.new().build(kit, terrain.height_at, asphalt)
	var farm := WindFarm.new()
	farm.name = "WindFarm"
	track.add_child(farm)
	farm.build(kit, terrain.height_at)
	Foreshore.new().build(kit, terrain.height_at, quality, stone, grains)
	kit.flush()
	Beach.new().build(track, quality, terrain.height_at)
	Groves.new().build(track, quality, terrain.height_at)


func _morning(track: RaceTrack, quality: int) -> void:
	var morning := ShaderMaterial.new()
	morning.shader = preload("res://world/tracks/dawn_coast/morning.gdshader")
	morning.set_shader_parameter("clouds", preload("res://world/tracks/solana_strait/trade_clouds.png"))
	morning.set_shader_parameter("sun_direction", SUN.normalized())
	var sky := Sky.new()
	sky.sky_material = morning
	var air := Environment.new()
	air.sky = sky
	air.background_mode = Environment.BG_SKY
	air.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	air.ambient_light_color = Color("#d9e5ec")
	air.ambient_light_energy = 0.51
	air.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	air.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	air.fog_enabled = true
	air.fog_density = 0.00069
	air.fog_light_color = Color("#bfd2d4")
	air.fog_sun_scatter = 0.10
	air.fog_sky_affect = 0.0
	var world := WorldEnvironment.new()
	world.environment = air
	track.add_child(world)
	var sun := DirectionalLight3D.new()
	sun.basis = Basis.looking_at(-SUN.normalized(), Vector3.UP)
	sun.light_color = Color("#fff0d5")
	sun.light_energy = 0.84
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS if quality > 0 else DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.directional_shadow_max_distance = 300.0 if quality > 0 else 115.0
	sun.directional_shadow_split_1 = 0.09 if quality > 0 else 0.25
	sun.directional_shadow_split_2 = 0.23
	sun.directional_shadow_split_3 = 0.48
	sun.directional_shadow_blend_splits = true
	track.add_child(sun)


func _surf(track: RaceTrack, grains: Texture2D) -> void:
	# Surf coordinates are metres seaward of the actual curved waterline. All
	# swells break parallel to this beach, including around its three coves.
	var water := ShaderMaterial.new()
	water.shader = preload("res://world/tracks/dawn_coast/sea.gdshader")
	water.set_shader_parameter("ripples", grains)
	water.set_shader_parameter("sun_direction", SUN.normalized())
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	tool.set_material(water)
	const BANDS := [-18.0, 0.0, 35.0, 180.0, 700.0, 3600.0]
	for x in range(-3840, 3840, 12):
		var z0 := Geo.shore_z(x)
		var z1 := Geo.shore_z(x + 12)
		for row in range(BANDS.size() - 1):
			for corner: Vector2i in [Vector2i(0, 0), Vector2i(0, 1), Vector2i(1, 1),
					Vector2i(0, 0), Vector2i(1, 1), Vector2i(1, 0)]:
				var depth: float = BANDS[row + corner.y]
				var px := x + corner.x * 12
				var shore := z0 if corner.x == 0 else z1
				tool.set_uv(Vector2(depth, px))
				tool.set_normal(Vector3.UP)
				tool.add_vertex(Vector3(px, 0, shore - depth))
	tool.index()
	var sea := MeshInstance3D.new()
	sea.name = "BeachSurf"
	sea.mesh = tool.commit()
	sea.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	track.add_child(sea)
