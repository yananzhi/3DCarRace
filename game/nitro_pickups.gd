class_name NitroPickups
extends Node3D

const RESPAWN_SECONDS := 9.0
const RADIUS := 1.68
const MAX_TICK_TRAVEL := 4.0
const NUMBER_FONT := preload("res://art/fonts/BarlowCondensed-BoldItalic.ttf")

var positions := PackedVector3Array()
var respawns := PackedFloat32Array()
var _models: Array[Node3D] = []
var _bottles: Array[Node3D] = []
var _phase := 0.0


func setup(track: RaceTrack, slots: PackedVector2Array, graphics: bool) -> void:
	for slot in slots:
		var right := track.forward_at(slot.x).cross(Vector3.UP)
		positions.append(track.position_at(slot.x) + right * slot.y)
		respawns.append(0.0)
	if graphics:
		_build_models()


func collect(cars: Dictionary, origins: Dictionary, elapsed: float) -> void:
	for i in positions.size():
		if elapsed < respawns[i]:
			continue
		var closest := RADIUS * RADIUS
		var winner: RacerSim.Car
		for peer: int in cars:
			var car: RacerSim.Car = cars[peer]
			if car.spec.aero or car.retired or car.finished_at > 0.0 or car.wrecked() or car.overdriven() or car.nitro >= RacerSim.NITRO_CAPACITY:
				continue
			var before: Vector3 = origins[peer]
			var travel := car.position - before
			var length_sq := travel.length_squared()
			if length_sq > MAX_TICK_TRAVEL * MAX_TICK_TRAVEL:
				continue # A checkpoint reset does not drive across the intervening road.
			var nearest := before
			if length_sq > 0.0001:
				nearest += travel * clampf((positions[i] - before).dot(travel) / length_sq, 0.0, 1.0)
			var distance_sq := positions[i].distance_squared_to(nearest)
			if distance_sq < closest:
				closest = distance_sq
				winner = car
		if winner:
			winner.add_charge(RacerSim.NITRO_CAPACITY / 3.0 if winner.spec.uses_overdrive() else RacerSim.NITRO_CAPACITY)
			winner.nitro_pickups_collected += 1
			respawns[i] = elapsed + RESPAWN_SECONDS


func apply_snapshot(times: PackedFloat32Array) -> void:
	if times.size() == positions.size():
		respawns = times


func update_visuals(delta: float, elapsed: float) -> void:
	_phase = fposmod(_phase + delta, TAU * 4.0)
	for i in _models.size():
		_models[i].visible = elapsed >= respawns[i]
		_bottles[i].position.y = 0.87 + 0.11 * sin(_phase * 2.0 + i * 0.83)
		_bottles[i].rotation.y = _phase * 1.25 + i


func _build_models() -> void:
	var cyan := DuskLighting.material(Color("#239bb9"), 0.23, 0.32)
	var collar := DuskLighting.material(Color("#153443"), 0.42)
	var white := DuskLighting.material(Color("#d4f8ff"), 0.14, 0.36, true)
	var valve := DuskLighting.material(Color("#ffb164"), 0.25, 0.44)
	var glow := DuskLighting.material(Color("#65e6ff"), 0.0, 0.6, true)
	var ring := TorusMesh.new()
	ring.inner_radius = 0.69
	ring.outer_radius = 0.76
	ring.rings = 32
	ring.ring_segments = 8
	for point in positions:
		var model := Node3D.new()
		model.position = point
		add_child(model)
		_models.append(model)
		_mesh(model, ring, Vector3.UP * 0.047, glow)
		var bottle := Node3D.new()
		bottle.position.y = 0.87
		model.add_child(bottle)
		_bottles.append(bottle)
		var flask := Node3D.new()
		flask.rotation.z = -0.24
		bottle.add_child(flask)
		_cylinder(flask, 0.26, 0.26, 0.64, 0.0, cyan)
		_cylinder(flask, 0.14, 0.26, 0.17, 0.395, cyan)
		_cylinder(flask, 0.26, 0.19, 0.12, -0.37, cyan)
		_cylinder(flask, 0.265, 0.265, 0.14, -0.075, white)
		_cylinder(flask, 0.145, 0.145, 0.09, 0.51, collar)
		_cylinder(flask, 0.094, 0.094, 0.12, 0.605, valve)
		_cylinder(flask, 0.136, 0.136, 0.053, 0.68, valve)
		var label := Label3D.new()
		label.text = "N2O"
		label.font = NUMBER_FONT
		label.font_size = 40
		label.pixel_size = 0.008
		label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		label.outline_size = 8
		label.modulate = Color("#a7f1ff")
		label.position.y = 1.86
		model.add_child(label)


func _cylinder(parent: Node3D, top: float, bottom: float, height: float, y: float, material: Material) -> void:
	var cylinder := CylinderMesh.new()
	cylinder.top_radius = top
	cylinder.bottom_radius = bottom
	cylinder.height = height
	cylinder.radial_segments = 16
	cylinder.rings = 0
	_mesh(parent, cylinder, Vector3.UP * y, material)


func _mesh(parent: Node3D, mesh: Mesh, at: Vector3, material: Material) -> void:
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	instance.position = at
	instance.material_override = material
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(instance)
