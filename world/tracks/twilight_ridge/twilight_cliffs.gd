extends RefCounted
## Road cuts and talus in front of the existing mesas. The open stretches between
## groups preserve the arch opening, corner sight lines and the sunlit dry lake.

const OUTCROPS := preload("res://world/tracks/twilight_ridge/assets/cliffs/dry_lake.glb")

# Station, signed distance from centre, scale, local yaw in degrees.
const SHELVES := [
	Vector4(253, 34, 1.15, -17),
	Vector4(432, -24, 1.14, 6),
	Vector4(492, 22, 0.92, -13),
	Vector4(567, -22, 1.07, 8),
	Vector4(625, 23, 1.18, 12),
	Vector4(692, -23, 0.84, -11),
	Vector4(1146, -23, 0.73, 19),
]
const SPIRES := [
	Vector4(457, -23, 0.80, -9),
	Vector4(548, -24, 1.13, -20),
	Vector4(638, 23, 0.92, -6),
	Vector4(849, -26, 1.10, 15),
	Vector4(1197, 26, 0.86, 17),
]


static func build(s: RefCounted, detailed: bool, material: ShaderMaterial) -> void:
	var source := OUTCROPS.instantiate()
	_place(s, source.get_node("Shelf"), SHELVES, material, detailed)
	_place(s, source.get_node("Spires"), SPIRES, material, detailed)
	source.free()


static func _place(s: RefCounted, prototype: MeshInstance3D, anchors: Array,
		material: ShaderMaterial, detailed: bool) -> void:
	for cut: Vector4 in anchors:
		if not detailed and cut.z < 0.85:
			continue
		var frame: Basis = s._road_basis(cut.x)
		var angle := deg_to_rad(cut.w) + (PI if cut.y < 0.0 else 0.0)
		var axes := frame.rotated(Vector3.UP, angle).scaled(Vector3.ONE * cut.z)
		var base: Vector3 = s._ground(s._at(cut.x, cut.y), -0.11)
		# Seat the detached rubble on the lowest part of the sloping apron.
		for x: float in [-7.0, 0.0, 7.0]:
			var foot: Vector3 = s._ground(base + axes * Vector3(x, 0.0, -4.0), -0.10)
			base.y = minf(base.y, foot.y)
		var rock := MeshInstance3D.new()
		rock.name = "%s%d" % [prototype.name, int(cut.x)]
		rock.mesh = prototype.mesh
		rock.material_override = material
		rock.transform = Transform3D(axes, base)
		# These foreground shelves are backed by the continuous mesa silhouette.
		rock.visibility_range_end = 275.0 if detailed else 205.0
		rock.visibility_range_end_margin = 16.0
		if not detailed:
			rock.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		s._track.add_child(rock)
