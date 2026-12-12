extends RefCounted
## Salt grass holds the back of the dunes; inland, windbreaks divide the
## turbine pastures. Both thin out towards the eastern mountain road.

const Kit := preload("res://world/tracks/solana_strait/strait_mesh.gd")
const Rocks := preload("res://world/tracks/solana_strait/strait_breakers.gd")
const Hedges := preload("res://world/tracks/solana_strait/strait_woodland.gd")
const Geo := preload("res://world/tracks/dawn_coast/geography.gd")
var rng := RandomNumberGenerator.new()


func build(kit: Kit, ground: Callable, quality: int, stone: Texture2D, grain: Texture2D) -> void:
	rng.seed = 8162003
	var rock := ShaderMaterial.new()
	rock.shader = preload("res://world/tracks/solana_strait/tidal_rock.gdshader")
	rock.set_shader_parameter("rock_face", stone)
	rock.set_shader_parameter("grain", grain)
	kit.materials["rock"] = rock
	var reef := Rocks.new()
	for cove: Vector3 in [Vector3(-1235, 19, 0.7), Vector3(-576, 31, 1.15), Vector3(-374, 8, 0.62),
			Vector3(233, 22, 0.83), Vector3(726, 39, 1.38), Vector3(1188, 13, 0.74)]:
		for i in 14:
			var x := cove.x + (i - 7) * 3.9 + rng.randf_range(-6.0, 6.0)
			var z := Geo.shore_z(x) - cove.y + (i - 7) * 2.1 + rng.randf_range(-7.0, 7.0)
			var scale_factor := rng.randf_range(0.6, 1.7) * cove.z
			var foot := Vector3(x, maxf(-0.42, float(ground.call(x, z)) - 0.2), z)
			var direction := Vector3(0.4, 0, -1.0).rotated(Vector3.UP, rng.randf_range(-0.25, 0.25)).normalized()
			reef.rock(kit, foot, direction, 3.3 * scale_factor, 1.8 * scale_factor, 1.6 * scale_factor)
	_dune_grass(kit, ground, quality)
	_pastures(kit, ground)


func _dune_grass(kit: Kit, ground: Callable, quality: int) -> void:
	var mesh := SurfaceTool.new()
	mesh.begin(Mesh.PRIMITIVE_TRIANGLES)
	var grass := StandardMaterial3D.new()
	grass.cull_mode = BaseMaterial3D.CULL_DISABLED
	grass.vertex_color_use_as_albedo = true
	grass.vertex_color_is_srgb = true
	grass.roughness = 0.97
	mesh.set_material(grass)
	for i in 55:
		var phi := rng.randf() * TAU
		var out := Vector3(cos(phi), 0.0, sin(phi))
		var base := out * rng.randf_range(0.04, 0.71) - Vector3.UP * 0.035
		var tip := base + out * rng.randf_range(0.17, 0.46) + Vector3.UP * rng.randf_range(0.29, 0.98)
		var middle := base.lerp(tip, 0.62) + Vector3.UP * 0.08
		var width := out.cross(Vector3.UP) * rng.randf_range(0.016, 0.043)
		var ink := Color("#968755").lerp(Color("#bbc090"), rng.randf())
		mesh.set_normal((out + Vector3.UP * 0.45).normalized())
		for v: Vector3 in [base - width, base + width, middle + width * 0.5,
				base - width, middle + width * 0.5, middle - width * 0.5,
				middle - width * 0.5, middle + width * 0.5, tip]:
			mesh.set_color(ink.darkened(0.22) if v.y < 0.0 else ink)
			mesh.add_vertex(v)
	mesh.index()
	var tussock := mesh.commit()
	# Irregular islands of marram, separated by exposed pale sand.
	for block in range(0, 2680, 95):
		var poses: Array[Transform3D] = []
		for patch in (11 if quality > 0 else 6):
			var s := block + rng.randf_range(0.0, 95.0)
			if absf(s - 461) < 15 or absf(s - 1452) < 17 or absf(s - 2245) < 14:
				continue
			var setback := rng.randf_range(12.8, 35.0)
			for j in rng.randi_range(3, 10):
				var p := kit.point(s + rng.randf_range(-4, 4), -setback + rng.randf_range(-2.2, 2.2))
				p.y = ground.call(p.x, p.z)
				var scale_factor := rng.randf_range(0.42, 1.17)
				poses.append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled_local(Vector3.ONE * scale_factor), p))
		if poses.is_empty():
			continue
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = tussock
		mm.instance_count = poses.size()
		for i in poses.size():
			mm.set_instance_transform(i, poses[i])
		var batch := MultiMeshInstance3D.new()
		batch.name = "Marram_%d" % block
		batch.multimesh = mm
		batch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		batch.visibility_range_end = 180.0 if quality > 0 else 105.0
		kit.track.add_child(batch)


func _pastures(kit: Kit, ground: Callable) -> void:
	var hedges := Hedges.new()
	# Broken, wind-pruned field boundaries leave open sightlines to the hubs.
	for site: Vector3 in [Vector3(25, 168, 30), Vector3(214, 425, 62), Vector3(520, 628, 31),
			Vector3(764, 935, 65), Vector3(1124, 1346, 28), Vector3(1570, 1745, 37),
			Vector3(1990, 2152, 30), Vector3(2390, 2550, 42)]:
		var last := Vector3.ZERO
		var count := ceili((site.y - site.x) / 4.2)
		for j in range(count + 1):
			var s := lerpf(site.x, site.y, float(j) / count)
			var across := site.z + 5.1 * sin(s * 0.009)
			var p := kit.point(s, across)
			p.y = ground.call(p.x, p.z)
			kit.box(p + Vector3.UP * 0.63, Vector3(0.12, 1.46, 0.14), Color("#827765"), kit.frame(s))
			if j > 0:
				for level: float in [0.47, 0.98]:
					kit.beam(last + Vector3.UP * level, p + Vector3.UP * level, 0.05, 0.086,
						Color("#928975"), Vector3.UP, "stone")
			last = p
			if sin(j * 0.41 + site.x) + sin(j * 0.15) > -0.62:
				var bush := kit.point(s, across + rng.randf_range(2.4, 4.6))
				bush.y = ground.call(bush.x, bush.z)
				hedges.plant(bush, rng.randf_range(1.65, 3.75), rng.randf() * TAU)
		# The cross-field hedge outlines the undulations behind the towers.
		for j in 31:
			if rng.randf() < 0.15:
				continue
			var bush := kit.point(site.y + 0.62 * j, site.z + 6.2 + j * 3.6)
			bush.y = ground.call(bush.x, bush.z)
			hedges.plant(bush, rng.randf_range(2.05, 4.9), rng.randf() * TAU)
	hedges.flush(kit.track)
