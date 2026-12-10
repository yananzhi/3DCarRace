extends MultiMeshInstance3D

class Gull:
	var home: Vector3
	var at: Vector3
	var velocity: Vector3
	var goal: Vector3
	var speed: float
	var turn_in := 0.0
	var wing_in := 0.0
	var flapping := false
	var beat: float
	var phase: float
	var wing := 0.0
	var bank := 0.0
	var size: float

var _birds: Array[Gull] = []
var _rng := RandomNumberGenerator.new()


func populate(track: RaceTrack, quality: int, outbound: Vector2, inbound: Vector2) -> void:
	name = "TradeWindGulls"
	_rng.seed = 731011
	var flock := MultiMesh.new()
	flock.transform_format = MultiMesh.TRANSFORM_3D
	flock.use_custom_data = true
	flock.mesh = _gull_mesh()
	var stations := PackedFloat32Array([41, outbound.x + 30, outbound.x + 360, outbound.x + 715])
	for i in 11:
		stations.append(lerpf(outbound.y, inbound.x, (i + 0.35) / 11.0))
	stations.append(inbound.y + 180)
	for station: float in stations:
		var count := _rng.randi_range(2, 4) if quality > 0 else _rng.randi_range(1, 2)
		var side := 1.0 if station > outbound.y and station < inbound.x else signf(_rng.randf() - 0.5)
		for i in count:
			var g := Gull.new()
			var s := station + _rng.randf_range(-15, 17)
			g.home = track.position_at(s) + track.forward_at(s).cross(Vector3.UP) * side * _rng.randf_range(15, 41)
			g.home.y += _rng.randf_range(6, 21)
			g.at = g.home + Vector3(_rng.randf_range(-16, 16), 0, _rng.randf_range(-12, 12))
			g.speed = _rng.randf_range(4.1, 8.3)
			g.velocity = Vector3.FORWARD.rotated(Vector3.UP, _rng.randf() * TAU) * g.speed
			g.beat = _rng.randf_range(8.1, 13.7)
			g.phase = _rng.randf() * TAU
			g.size = _rng.randf_range(0.85, 1.24)
			g.wing_in = _rng.randf_range(0.2, 5.8)
			_birds.append(g)
	flock.instance_count = _birds.size()
	multimesh = flock
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_process(0.0)


func _process(delta: float) -> void:
	for i in _birds.size():
		var g := _birds[i]
		g.turn_in -= delta
		if g.turn_in <= 0.0 or g.at.distance_squared_to(g.goal) < 20.0:
			g.goal = g.home + Vector3(_rng.randf_range(-42, 42), _rng.randf_range(-4, 10), _rng.randf_range(-42, 42))
			g.turn_in = _rng.randf_range(3.8, 9.5)
		var heading := g.velocity.normalized()
		var aim := g.at.direction_to(g.goal)
		var turn := clampf(atan2(heading.cross(aim).y, heading.dot(aim)), -0.72, 0.72)
		var next := heading.rotated(Vector3.UP, turn * delta)
		next.y = move_toward(next.y, clampf(aim.y, -0.25, 0.27), 0.28 * delta)
		g.velocity = next.normalized() * g.speed
		g.at += g.velocity * delta
		g.bank = lerpf(g.bank, turn * -0.56, 1.0 - exp(-2.1 * delta))
		g.wing_in -= delta
		if g.wing_in <= 0:
			g.flapping = not g.flapping
			g.wing_in = _rng.randf_range(0.65, 1.8) if g.flapping else _rng.randf_range(2.3, 6.6)
		g.phase += delta * g.beat
		g.wing = lerpf(g.wing, sin(g.phase) * 0.63 if g.flapping else 0.08, 1.0 - exp(-16.0 * delta))
		var pose := Basis.looking_at(g.velocity.normalized()).rotated(g.velocity.normalized(), g.bank)
		multimesh.set_instance_transform(i, Transform3D(pose.scaled_local(Vector3.ONE * g.size), g.at))
		multimesh.set_instance_custom_data(i, Color(g.wing * 0.5 + 0.5, 0, 0))


func _gull_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var material := ShaderMaterial.new()
	material.shader = preload("res://world/tracks/solana_strait/gull_wings.gdshader")
	st.set_material(material)
	var chest := Vector3(0, -0.12, -0.06)
	var back := Vector3(0, 0.1, -0.13)
	var tail := Vector3(0, 0, 0.51)
	var face := Vector3(0, 0.065, -0.39)
	for side: float in [-1, 1]:
		var root := Vector3(side * 0.115, 0, -0.05)
		_feather(st, root, face, chest, Color("#d0d7d4"))
		_feather(st, root, back, face, Color("#f9f4e5"))
		_feather(st, root, back, tail, Color("#f2eddb"))
		_feather(st, root, tail, chest, Color("#c2cacf"))
		_feather(st, root, face, Vector3(0, 0.042, -0.53), Color("#d2a254"))
		var elbow := Vector3(side * 0.56, 0.13, -0.14)
		var trailing := Vector3(side * 0.51, 0.09, 0.19)
		var outer := Vector3(side * 0.81, 0.07, -0.008)
		_feather(st, root, elbow, trailing, Color("#e4e8e5"))
		_feather(st, root, trailing, tail * 0.78, Color("#c8d2d4"))
		_feather(st, elbow, outer, trailing, Color("#cdd5d7"))
		_feather(st, outer, Vector3(side * 1.08, -0.04, 0.17), trailing, Color("#3b4956"))
	return st.commit()


func _feather(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, ink: Color) -> void:
	st.set_color(ink)
	for v: Vector3 in [a, b, c]:
		st.add_vertex(v)
