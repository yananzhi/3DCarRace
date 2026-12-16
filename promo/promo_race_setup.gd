class_name PromoRaceSetup
extends RefCounted
## Boots the real race scene for promotional replay without touching gameplay code.


static func build(tree: SceneTree, entries: Dictionary, track_id: String,
		quality := 1, promote := false) -> Array:
	var game := (load("res://main.tscn") as PackedScene).instantiate() as DuskGame
	tree.root.add_child(game)
	await tree.process_frame
	game.profile.quality = quality
	game.profile.music_volume = 0.0
	game.profile.volume = 0.0
	var track := TrackCatalog.find_track(track_id)
	game._launch(entries, null, track)
	var race := game.race
	var waited := 0
	while is_instance_valid(race) and not race.ready_to_render and waited < 1200:
		await tree.process_frame
		waited += 1
	if not is_instance_valid(race) or not race.ready_to_render:
		push_error("promo race did not become ready")
		return [game, null]
	race.set_process(false)
	race.set_physics_process(false)
	race.hud.hide()
	race.stage = RoadRace.Stage.RUNNING
	race.elapsed = 0.0
	race.sim.body_damage = false
	race.sim.target_laps = 99
	for peer: int in race.cars:
		var level := int(entries[peer].get("difficulty", 3))
		race.ai[peer] = RaceAI.new(level, int(race.roster[peer]["slot"]))
	if promote:
		_promote_opponents(race)
	return [game, race]


## Opponent rigs normally use the low-detail race models. The promo needs the
## full bodywork in close-up shots, so swap every rig to the showroom model.
static func _promote_opponents(race: RoadRace) -> void:
	for peer: int in race.visuals.keys():
		if peer == race.id:
			continue
		var old: RoadCarVisual = race.visuals[peer]
		var spec: CarSpec = old.spec
		var paint: Color = race.paints[peer]
		var paint_id := str(race.roster[peer].get("paint", CarCatalog.FACTORY_PAINT))
		var rig := RoadCarVisual.new()
		rig.name = old.name
		rig.transform = old.transform
		old.get_parent().remove_child(old)
		old.queue_free()
		race.add_child(rig)
		rig.configure(spec, paint, true, false, true, paint_id, race.track_spec.night_lighting)
		rig.prepare_damage_effects(race.profile.quality)
		var shadow := MeshInstance3D.new()
		var plane := PlaneMesh.new()
		plane.size = spec.collision_half_size * Vector2(3.33, 2.32)
		shadow.mesh = plane
		var mat := ShaderMaterial.new()
		mat.shader = preload("res://game/contact_shadow.gdshader")
		shadow.material_override = mat
		shadow.position.y = 0.017
		shadow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		rig.add_child(shadow)
		rig.position = old.position
		rig.basis = old.basis
		race.visuals[peer] = rig
