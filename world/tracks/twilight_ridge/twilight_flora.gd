extends RefCounted

const MOJAVE := preload("res://world/tracks/twilight_ridge/assets/flora/mojave.glb")
const TREE := &"Joshua"
const CACTUS := &"Saguaro"
const CACTI := [CACTUS, &"SaguaroYoung", &"SaguaroFork"]
const GRASS := &"Grama"


static func build(s: RefCounted, detailed: bool) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 310276
	var groups := {}
	var track: RaceTrack = s._track
	var station := 153.0
	while station < 1390.0:
		var canyon := station >= 389.0 and station <= 725.0
		for side: float in [-1.0, 1.0]:
			var verge: Vector3 = s._at(station, side * 17.0)
			# Follow the same alternating wet and dry swales as the alluvial fan.
			var wash := sin(verge.z * 0.042 + verge.x * 0.021 + 1.6 * sin(verge.x / 68.0))
			var cover := 1.0 - smoothstep(0.13, 0.76, absf(wash))
			if rng.randf() > 0.41 + cover * 0.51:
				continue
			if not canyon and rng.randf() < 0.24:
				var species := TREE if rng.randf() < 0.52 else CACTUS
				_place(s, groups, rng, species, station, side, rng.randf_range(4.6, 8.8),
					rng.randf_range(0.76, 1.24))
			var gap := rng.randf_range(2.2, 4.0)
			for index in rng.randi_range(2, 4 + roundi(cover * 3.0)):
				# Draw all random numbers in both tiers so the trees stay in the same places.
				var at := station + rng.randf_range(-3.1, 3.1)
				var offset := gap + rng.randf_range(-0.65, 1.2)
				var scale := rng.randf_range(0.54, 1.33)
				_place(s, groups, rng, GRASS, at, side, offset, scale, detailed or index < 2)
		station += rng.randf_range(7.0, 13.5)

	var kit := MOJAVE.instantiate()
	var surface := StandardMaterial3D.new()
	surface.vertex_color_use_as_albedo = true
	surface.cull_mode = BaseMaterial3D.CULL_DISABLED
	surface.roughness = 0.94
	var blades := ShaderMaterial.new()
	blades.shader = preload("res://world/tracks/twilight_ridge/twilight_grass.gdshader")
	for kind: StringName in groups:
		var model := kit.find_child(kind) as MeshInstance3D
		var material: Material = blades if kind == GRASS else surface
		for cell: Vector2i in groups[kind]:
			_batch(track, model, material, groups[kind][cell], detailed)
	kit.free()


static func _place(s: RefCounted, groups: Dictionary, rng: RandomNumberGenerator, kind: StringName,
		station: float, side: float, gap: float, size: float, visible := true) -> void:
	var basis := Basis(Vector3.UP, rng.randf() * TAU)
	var height := size * rng.randf_range(0.83, 1.18)
	if not visible:
		return
	var track: RaceTrack = s._track
	var shoulder := track.shoulder_width_at(station)
	var lateral := track.half_width_at(station) + shoulder + gap
	var point: Vector3 = s._ground(s._at(station, side * lateral), 0.0)
	# The road apron runs over the terrain from the shoulder to 12 m outside the asphalt.
	point.y = maxf(point.y, lerpf(-0.105, -0.32, clampf(gap / (12.0 - shoulder), 0.0, 1.0)))
	if kind != GRASS:
		var projected := track.project(point)
		var edge := track.half_width_at(projected.x) + track.shoulder_width_at(projected.x)
		if absf(projected.y) < edge + 3.8:
			return
	var pose := Transform3D(basis.scaled_local(Vector3(size, height, size)), point)
	if kind == CACTUS:
		# Pick a silhouette without consuming the layout RNG or moving a single root.
		kind = CACTI[posmod(roundi(station) + int(side), CACTI.size())]
	var cell_size := 104.0 if kind == GRASS else 190.0
	var cell := Vector2i((Vector2(point.x, point.z) / cell_size).floor())
	if not groups.has(kind):
		groups[kind] = {}
	if not groups[kind].has(cell):
		groups[kind][cell] = []
	groups[kind][cell].append(pose)


static func _batch(track: RaceTrack, model: MeshInstance3D, surface: Material,
		poses: Array, detailed: bool) -> void:
	var grass := model.name == GRASS
	var multi := MultiMesh.new()
	multi.transform_format = MultiMesh.TRANSFORM_3D
	multi.mesh = model.mesh
	multi.instance_count = poses.size()
	for i in poses.size():
		multi.set_instance_transform(i, poses[i])
	var patch := MultiMeshInstance3D.new()
	patch.multimesh = multi
	patch.material_override = surface
	patch.visibility_range_end = (125.0 if detailed else 100.0) if grass else (255.0 if detailed else 200.0)
	patch.visibility_range_end_margin = 12.0
	if grass or not detailed:
		patch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	track.add_child(patch)
