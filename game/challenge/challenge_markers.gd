extends Node3D

const Run := preload("res://game/challenge/challenge_run.gd")
const Score := preload("res://game/challenge/challenge_score.gd")
const COPPER := Color("#e39d7f")
const SILVER := Color("#c9e3f4")
const GOLD := Color("#ffcb55")
const RING := Color("#7fe9ff")

var _nodes: Array[Node3D] = []

func setup(run: Run, track: RaceTrack) -> void:
	for target in run.targets:
		var marker := Node3D.new()
		add_child(marker)
		var yaw := atan2(-target.forward.x, -target.forward.z)
		marker.transform = Transform3D(Basis(Vector3.UP, yaw), target.position)
		var color := RING
		match target.points:
			10: color = COPPER
			20: color = SILVER
			45: color = GOLD
		var material := StandardMaterial3D.new()
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		material.albedo_color = color
		var band := BoxMesh.new()
		band.size = Vector3(2.0 * Run.TARGET_HALF_WIDTH, 0.035, 0.19)
		var strip := _put_mesh(marker, band, material, Vector3(0.0, 0.040, 0.0))
		strip.basis = marker.basis.inverse() * track.surface_basis_at(target.station, yaw)
		if target.points == Score.RING_POINTS:
			var hoop := TorusMesh.new()
			hoop.inner_radius = 2.50
			hoop.outer_radius = 2.64
			hoop.rings = 32
			hoop.ring_segments = 12
			_put_mesh(marker, hoop, material, Vector3.UP * 1.52).rotation.x = PI * 0.5
			var edge := BoxMesh.new()
			edge.size = Vector3(0.15, 0.055, 3.0)
			for side in [-1.0, 1.0]:
				var guide := _put_mesh(marker, edge, material,
					Vector3(side * Run.TARGET_HALF_WIDTH, 0.05, 1.50))
				guide.basis = strip.basis
		else:
			var token := CylinderMesh.new()
			token.top_radius = 0.68
			token.bottom_radius = 0.68
			token.height = 0.20
			token.rings = 1
			token.radial_segments = 4 if target.points == 10 else (6 if target.points == 20 else 12)
			var coin := _put_mesh(marker, token, material, Vector3.UP * 1.22)
			coin.rotation.x = PI * 0.5
			var label := Label3D.new()
			label.text = "+%d" % target.points
			label.font = RaceUI.DISPLAY_FONT
			label.font_size = 56
			label.pixel_size = 0.0085
			label.modulate = color
			label.outline_size = 11
			label.position.y = 2.14
			label.visibility_range_end = 320.0
			label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
			marker.add_child(label)
		_nodes.append(marker)

func update_targets(run: Run) -> void:
	for i in _nodes.size():
		if _nodes[i].visible and run.targets[i].state != Run.TargetState.AVAILABLE:
			_nodes[i].hide()

func _put_mesh(parent: Node3D, shape: Mesh, material: Material, offset: Vector3) -> MeshInstance3D:
	var mesh := MeshInstance3D.new()
	mesh.mesh = shape
	mesh.material_override = material
	mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mesh.visibility_range_end = 320.0
	mesh.position = offset
	parent.add_child(mesh)
	return mesh
