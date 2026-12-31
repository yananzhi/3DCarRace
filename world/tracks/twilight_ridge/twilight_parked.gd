extends RefCounted

const PICKUP := preload("res://world/tracks/twilight_ridge/assets/parked/pickup.glb")


static func build(s: RefCounted, detailed: bool) -> void:
	var kit := PICKUP.instantiate()
	var truck := kit.get_node("Pickup") as MeshInstance3D
	# Match the forecourt axes used in Town.build_plot. Offset X runs along the road,
	# offset Y is signed from the edge of the shoulder. Yaw turns the nose from +X.
	_park(s, truck.mesh, detailed, "ShopPickup", 19.0, Vector2(-4.8, -4.95), -159.0, Color.WHITE)
	_park(s, truck.mesh, detailed, "GaragePickup", -165.0, Vector2(4.88, 5.05), 95.0, Color("#ffb486"))
	kit.free()


static func _park(s: RefCounted, mesh: Mesh, detailed: bool, label: String, station: float,
		offset: Vector2, yaw: float, tint: Color) -> void:
	var edge: float = s._track.half_width_at(station) + s._track.shoulder_width_at(station)
	var frame: Basis = s._road_basis(station)
	var foot: Vector3 = s._at(station, signf(offset.y) * edge + offset.y, -0.12) + frame.x * offset.x
	var enamel := StandardMaterial3D.new()
	enamel.vertex_color_use_as_albedo = true
	enamel.albedo_color = tint
	enamel.roughness = 0.61
	var prop := MeshInstance3D.new()
	prop.name = label
	prop.mesh = mesh
	prop.material_override = enamel
	prop.transform = Transform3D(frame * Basis(Vector3.UP, deg_to_rad(yaw)), foot)
	prop.visibility_range_end = 155.0 if detailed else 102.0
	prop.visibility_range_end_margin = 8.0
	if not detailed:
		prop.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	s._track.add_child(prop)
