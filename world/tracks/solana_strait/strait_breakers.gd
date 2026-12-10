extends RefCounted
## Exposed coastal rock formations, built in the track’s static scenery batches.

const MeshKit := preload("res://world/tracks/solana_strait/strait_mesh.gd")
var _rng := RandomNumberGenerator.new()


func _init() -> void:
	_rng.seed = 135717


func rock(kit: MeshKit, foot: Vector3, outward: Vector3, width: float, depth: float, height: float) -> void:
	var axis := outward.cross(Vector3.UP).normalized()
	var rings: Array[PackedVector3Array] = []
	var offsets := PackedFloat32Array()
	var tips := PackedFloat32Array()
	for i in 10:
		offsets.append(_rng.randf_range(0.76, 1.23))
		tips.append(_rng.randf_range(0.62, 1.12))
	var lean := _rng.randf_range(-0.28, 0.28)
	for band in 4:
		var row := PackedVector3Array()
		for i in 10:
			var angle := i * TAU / 10
			var spread: float = [1.12, 1.0, 0.76, 0.34][band] * offsets[i]
			var rise: float = [-0.22, 0.12, 0.60, 1.0][band] * height * tips[i]
			row.append(foot + axis * (cos(angle) * spread + lean * band * 0.26) * width
				+ outward * sin(angle) * depth * spread + Vector3.UP * rise)
		rings.append(row)
	var tint := Color("#c6bdae").lerp(Color("#89959a"), _rng.randf_range(0.05, 0.75))
	for i in 10:
		var j := (i + 1) % 10
		for band in 3:
			var side := rings[1][i] - foot
			kit.quad("rock", rings[band][i], rings[band][j], rings[band + 1][j], rings[band + 1][i], tint, side)
		kit.tri("rock", rings[3][i], rings[3][j], foot + Vector3.UP * height * 1.03, tint)


func sea_arch(kit: MeshKit, foot: Vector3, axis: Vector3, scale_factor: float) -> void:
	var face := axis.cross(Vector3.UP)
	var last := PackedVector3Array()
	for i in 25:
		var a := PI * i / 24.0
		var rise := sin(a)
		var rough := 0.75 * sin(a * 8.0 + 0.3) + 0.42 * cos(a * 15.0)
		var inner := axis * (12.5 * cos(a) + 1.8 * rise) + Vector3.UP * (14.2 * rise + rough * rise - 1.4)
		var outer := axis * (21.0 * cos(a) + 0.7 * sin(a * 3.0)) + Vector3.UP * (21.7 * rise + rough * 1.8 - 1.4)
		var row := PackedVector3Array()
		for point: Vector3 in [inner + face * (3.8 + 0.7 * cos(3.0 * a)), outer + face * (4.5 + rough),
				outer + Vector3.UP * 1.7 - face * (1.4 + rough), outer - face * 4.8,
				inner - face * (3.5 - rough * 0.4)]:
			row.append(foot + point * scale_factor)
		if i > 0:
			var radial := (axis * cos(a) + Vector3.UP * rise).normalized()
			var sides := [face, radial, radial, -face, -radial]
			for j in row.size():
				var next := (j + 1) % row.size()
				kit.quad("rock", last[j], last[next], row[next], row[j], Color("#d1c4aa"), sides[j])
		last = row
